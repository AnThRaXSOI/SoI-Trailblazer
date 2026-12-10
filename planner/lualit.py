"""Parse Lua table *literals* as text, without running any Lua. Safe for untrusted data files.
Supports: nil/true/false, numbers, strings ('', "", [[ ]]), tables with [k]=v, name=v and list items,
dotted names (returned as Sym, e.g. Sym('zoneIDs.DUROTAR')), and a + b of numbers/Syms.
Comments are skipped. Anything else raises ValueError."""
import re

class Sym(str):
    pass

TOK = re.compile(r'''
  (?P<ws>\s+|--\[\[.*?\]\]|--[^\n]*)
 |(?P<lstr>\[(?P<eq>=*)\[.*?\](?P=eq)\])
 |(?P<num>-?0x[0-9a-fA-F]+|-?\d+\.?\d*(?:[eE][-+]?\d+)?|-?\.\d+)
 |(?P<str>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')
 |(?P<name>[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)
 |(?P<op>[{}\[\]=,;+():\-])
''', re.S | re.X)

ESC = {'n': '\n', 't': '\t', '\\': '\\', '"': '"', "'": "'", '\n': '\n'}

def _unq(s):
    body, out, i = s[1:-1], [], 0
    while i < len(body):
        c = body[i]
        if c == '\\' and i + 1 < len(body):
            n = body[i + 1]
            if n.isdigit():
                m = re.match(r'\d{1,3}', body[i + 1:]); out.append(chr(int(m.group()))); i += 1 + len(m.group()); continue
            out.append(ESC.get(n, n)); i += 2; continue
        out.append(c); i += 1
    return ''.join(out)

def tokens(src):
    pos = 0
    while pos < len(src):
        m = TOK.match(src, pos)
        if not m: raise ValueError(f"bad token at {pos}: {src[pos:pos+40]!r}")
        pos = m.end()
        k = m.lastgroup if m.lastgroup != 'eq' else 'lstr'
        if k == 'ws': continue
        if m.group('lstr'): k = 'lstr'
        yield k, m.group(0)

class Parser:
    def __init__(self, src):
        self.t = list(tokens(src)); self.i = 0
    def peek(self, o=0): return self.t[self.i + o] if self.i + o < len(self.t) else (None, None)
    def take(self, val=None):
        k, v = self.t[self.i]
        if val is not None and v != val: raise ValueError(f"expected {val!r} got {v!r} at token {self.i}")
        self.i += 1; return k, v
    def value(self):
        left = self.atom()
        while True:
            k, v = self.peek()
            if v in ('+', '-'): self.take(); sign = v; right = self.atom()
            elif k == 'num' and v.startswith('-'): self.take(); sign = '-'; right = self.atom_from('num', v[1:])
            else: break
            num = isinstance(left, (int, float)) and isinstance(right, (int, float))
            left = (left + right if sign == '+' else left - right) if num else Sym(f"{left}{sign}{right}")
        return left
    def atom(self):
        k, v = self.take()
        return self.atom_from(k, v)
    def atom_from(self, k, v):
        if v == '-':
            x = self.atom(); return -x if isinstance(x, (int, float)) else Sym('-' + x)
        if k == 'num': return int(v, 0) if re.fullmatch(r'-?(0x[0-9a-fA-F]+|\d+)', v) else float(v)
        if k == 'str': return _unq(v)
        if k == 'lstr': return v[v.index('[', 1) + 1: v.rindex(']', 0, -1)]
        if k == 'name':
            if v in ('nil', 'true', 'false'): return {'nil': None, 'true': True, 'false': False}[v]
            if self.peek()[1] == ':': self.take(':'); v = v + ':' + self.take()[1]
            if self.peek()[1] == '(':  # call, e.g. l10n("text"): keep the first argument
                self.take('('); args = []
                while self.peek()[1] != ')':
                    args.append(self.value())
                    if self.peek()[1] == ',': self.take(',')
                self.take(')')
                return args[0] if len(args) == 1 and isinstance(args[0], str) and v == 'l10n' else Sym(v + '()')
            return Sym(v)
        if v == '{': return self.table()
        raise ValueError(f"unexpected {v!r}")
    def table(self):
        t, n = {}, 1
        while self.peek()[1] != '}':
            if self.peek()[1] == '[':
                self.take('['); key = self.value(); self.take(']'); self.take('='); t[key] = self.value()
            elif self.peek()[0] == 'name' and self.peek(1)[1] == '=' and '.' not in self.peek()[1]:
                key = self.take()[1]; self.take('='); t[key] = self.value()
            else:
                val = self.value()
                if val is not None: t[n] = val
                n += 1
            if self.peek()[1] in (',', ';'): self.take()
        self.take('}')
        return t

def parse(src):
    p = Parser(src); v = p.value()
    if p.i != len(p.t): raise ValueError("trailing tokens")
    return v

def block(src, start_pat):
    """Return the parsed table that follows the first match of start_pat (a regex ending just before '{')."""
    m = re.search(start_pat, src)
    if not m: raise ValueError("pattern not found: " + start_pat)
    i, depth, j = m.end(), 0, m.end()
    in_str = None
    while j < len(src):  # find matching brace, skipping strings and comments
        c = src[j]
        if in_str:
            if c == '\\': j += 2; continue
            if c == in_str: in_str = None
        elif c in '"\'': in_str = c
        elif src.startswith('--', j): j = src.find('\n', j); continue
        elif c == '{': depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0: return parse(src[i:j + 1])
        j += 1
    raise ValueError("unbalanced")

if __name__ == "__main__":
    assert parse("{1,nil,3}") == {1: 1, 3: 3}
    assert parse("{[5]={'a',{{1,2}}}, x=true}") == {5: {1: 'a', 2: {1: {1: 1, 2: 2}}}, 'x': True}
    assert parse("{[questKeys.name] = \"Q\\\"x\", z = zoneIDs.DUROTAR + 1}")[Sym('questKeys.name')] == 'Q"x'
    assert parse("{ -- c\n 0x10, -2.5, [[raw]] }") == {1: 16, 2: -2.5, 3: 'raw'}
    assert parse('{l10n("Use it"), ZoneDB:Get(1, 2)}') == {1: "Use it", 2: Sym("ZoneDB:Get()")}
    assert parse("{-a.B, 5 - 2, 7-1, a.X - b.Y}") == {1: Sym("-a.B"), 2: 3, 3: 6, 4: Sym("a.X-b.Y")}
    print("lualit ok")
