"""Write CHANGELOG-LATEST.md: the CurseForge changelog for a release, the CHANGES.md sections newer than the last
version that went out on CurseForge (a version tagged but never released, like 0.9.0, rides along with the next).
Usage: python -I tools/changelog_latest.py <last CurseForge release, e.g. 0.8.0>"""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent
since = sys.argv[1]
text = (root / "CHANGES.md").read_text(encoding="utf-8").replace("\r\n", "\n")
parts = re.split(r"(?m)^(?=## )", text)
sections = [p.rstrip("\n") for p in parts if p.startswith("## ")]
versions = [re.match(r"## (\S+)", s).group(1) for s in sections]
assert since in versions, f"{since} isn't a version in CHANGES.md: {versions}"
keep = sections[:versions.index(since)]
assert keep, f"nothing newer than {since}"
out = f"# SoI - Trailblazer {versions[0]}\n\nWhat's new since {since}. The full history is in CHANGES.md on GitHub.\n\n" + "\n\n".join(keep) + "\n"
(root / "CHANGELOG-LATEST.md").write_text(out, encoding="utf-8", newline="\n")
print(f"CHANGELOG-LATEST.md: {', '.join(versions[:len(keep)])}")
