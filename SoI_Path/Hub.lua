local _, ns = ...
-- The hub: top bar (character, search), side navigation, and a scrolling page built from rows.
-- Rows are pooled frames: collapsible headers, quest rows with party chips, detail panels, tiles and toggles.
local C = ns.C
local WHITE = "Interface\\Buttons\\WHITE8x8"
local GREEN, GOLD, RED, GREY, ACCENT = { 0.37, 0.89, 0.54, 1 }, { 0.95, 0.76, 0.31, 1 }, { 1, 0.42, 0.42, 1 }, { 0.27, 0.22, 0.36, 1 }, C.accent

local hub = ns.Panel(UIParent, "SoIPathHub", 1060, 680)
hub:SetPoint("CENTER"); hub:SetFrameStrata("HIGH"); hub:Hide()
ns.Movable(hub)
hub:SetResizable(true)
if hub.SetResizeBounds then hub:SetResizeBounds(860, 540, 1600, 1100) else hub:SetMinResize(860, 540); hub:SetMaxResize(1600, 1100) end
tinsert(UISpecialFrames, "SoIPathHub") -- Escape closes it
ns.Shadow(hub)

-- Top bar -----------------------------------------------------------------------
local top = ns.Panel(hub, nil, nil, 56, { 0.07, 0.045, 0.115, 1 }, C.line)
top:SetPoint("TOPLEFT", 1, -1); top:SetPoint("TOPRIGHT", -1, -1)
ns.Sheen(top, 0.04, 56)
local logo = ns.Logo(top, 30); logo:SetPoint("LEFT", 14, 0)
local brand = ns.Text(top, 14, C.txt, nil, true); brand:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -1); brand:SetText("SoI - Trailblazer")
local tagline = ns.Text(top, 9, C.dim); tagline:SetPoint("TOPLEFT", brand, "BOTTOMLEFT", 0, -3); tagline:SetText("Leveling  ·  Dungeons  ·  Professions  ·  Talents")
local charchip = ns.Panel(top, nil, 230, 28, C.card, { 0.20, 0.14, 0.30, 1 }); charchip:SetPoint("LEFT", 262, 0)
local classIcon = charchip:CreateTexture(nil, "OVERLAY"); classIcon:SetSize(18, 18); classIcon:SetPoint("LEFT", 6, 0)
local charText = ns.Text(charchip, 11); charText:SetPoint("LEFT", classIcon, "RIGHT", 7, 0)
local close = ns.IconButton(top, "close", 26, "Close (Esc)", function() hub:Hide() end); close:SetPoint("RIGHT", -12, 0)

local search = CreateFrame("EditBox", nil, top, "BackdropTemplate")
search:SetSize(260, 28); search:SetPoint("RIGHT", close, "LEFT", -10, 0)
search:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
search:SetBackdropColor(0.04, 0.055, 0.08, 1); search:SetBackdropBorderColor(unpack(C.line))
search:SetFont(ns.FONT, 13, ""); search:SetTextInsets(28, 10, 0, 0); search:SetAutoFocus(false)
local glass = ns.Glyph(search, "search", 13, C.faint); glass:SetPoint("LEFT", 9, 0)
local hint = ns.Text(search, 11, C.faint); hint:SetPoint("LEFT", 28, 0); hint:SetText("Search quests, dungeons, NPCs...")
search:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(C.accent)); glass:SetVertexColor(unpack(C.accent)) end)
search:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(C.line)); glass:SetVertexColor(unpack(C.faint)) end)
search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
search:SetScript("OnTextChanged", function(self) hint:SetShown(self:GetText() == ""); ns.UpdateHub() end)
-- the search text, lowercased once per redraw (ns.UpdateHub sets it): matches() ran per quest, ~5000 times a keystroke
local curQuery = ""
local function query() return curQuery end
local function matches(...)
    local q = curQuery
    if q == "" then return true end
    for i = 1, select("#", ...) do
        local s = select(i, ...)
        if s and tostring(s):lower():find(q, 1, true) then return true end
    end
    return false
end

-- Navigation ----------------------------------------------------------------------
local nav = ns.Panel(hub, nil, 200, nil, { 0.04, 0.025, 0.07, 1 }, C.line)
nav:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 1); nav:SetPoint("BOTTOMLEFT", 1, 1)
local PAGES = { "Overview", "Leveling", "Class quests", "Dungeons", "Events", "Reputations", "Professions", "Party", "Settings", "Info" }
local PAGE_GLYPH = { Overview = "overview", Leveling = "leveling", ["Class quests"] = "class", Dungeons = "dungeons",
    Events = "events", Reputations = "reputations", Professions = "professions", Party = "party", Settings = "settings", Info = "info" }
local current = "Overview"
local navButtons = {}
for i, name in ipairs(PAGES) do
    local b = ns.Panel(nav, nil, 180, 34, { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
    b:SetPoint("TOPLEFT", 10, -14 - (i - 1) * 38 - ((name == "Settings" or name == "Info") and 22 or 0)); b:EnableMouse(true)
    b.icon = ns.Glyph(b, PAGE_GLYPH[name], 16, C.faint, "ARTWORK"); b.icon:SetPoint("LEFT", 12, 0)
    b.t = ns.Text(b, 12); b.t:SetPoint("LEFT", 38, 0); b.t:SetText(name)
    b.badge = ns.Panel(b, nil, 22, 16, { 1, 1, 1, 0.06 }, { 0, 0, 0, 0 }); b.badge:SetPoint("RIGHT", -8, 0)
    b.count = ns.Text(b.badge, 9, C.dim); b.count:SetPoint("CENTER")
    b.bar = b:CreateTexture(nil, "OVERLAY"); b.bar:SetTexture(WHITE); b.bar:SetSize(3, 34); b.bar:SetPoint("LEFT")
    b:SetScript("OnMouseUp", function() current = name; search:SetText(""); search:ClearFocus(); ns.HubToTop(); ns.UpdateHub() end)
    b:SetScript("OnEnter", function(self) if current ~= name then self:SetBackdropColor(1, 1, 1, 0.035); self.t:SetTextColor(unpack(C.txt)) end end)
    b:SetScript("OnLeave", function(self) if current ~= name then self:SetBackdropColor(0, 0, 0, 0); self.t:SetTextColor(unpack(C.dim)) end end)
    navButtons[name] = b
end

local RULE_Y = -14 - (#PAGES - 1) * 38 - 2 -- under the last page before Settings
local navRule = ns.Rule(nav); navRule:SetPoint("TOPLEFT", 18, RULE_Y); navRule:SetPoint("TOPRIGHT", -18, RULE_Y)
local version = ns.Text(nav, 9, C.faint); version:SetPoint("BOTTOMLEFT", 16, 12)
local meta = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
version:SetText(meta and ("v" .. (meta("SoI_Path", "Version") or "?")) or "")

-- Scrolling page --------------------------------------------------------------------
local scroll, body = ns.ScrollArea(hub)
function ns.HubToTop() scroll:ScrollToTop() end -- a new page opens at its top
scroll:SetPoint("TOPLEFT", nav, "TOPRIGHT", 24, -18); scroll:SetPoint("BOTTOMRIGHT", -32, 16)
body:SetSize(800, 10)
ns.Grip(hub, function() ns.UpdateHub() end)

local y = 0
local function width() return math.max(600, (scroll:GetWidth() or 800) - 4) end

-- Pools ----------------------------------------------------------------------------
local pools = {}
local function take(kind, make)
    local p = pools[kind] or { n = 0 }
    pools[kind] = p
    p.n = p.n + 1
    local f = p[p.n]
    if not f then f = make(); p[p.n] = f end
    f:ClearAllPoints(); f:Show()
    return f
end
local function resetPools()
    for _, p in pairs(pools) do
        for i = 1, #p do p[i]:Hide() end
        p.n = 0
    end
    y = 0
end

local function Text(text, size, color, indent, gap, head)
    local t = take("text", function()
        local f = CreateFrame("Frame", nil, body); f.t = ns.Text(f, 12); f.t:SetPoint("TOPLEFT"); f.t:SetPoint("RIGHT"); return f
    end)
    t.t:SetFont(head and ns.FONT_HEAD or ns.FONT, size or 12, ""); t.t:SetTextColor(unpack(color or C.txt)); t.t:SetText(text)
    t:SetPoint("TOPLEFT", indent or 0, -y); t:SetSize(width() - (indent or 0), (size or 12) + 4)
    local h = math.max((size or 12) + 4, (t.t:GetStringHeight() or 0) + 2)
    t:SetHeight(h)
    y = y + h + (gap or 4)
    return t
end
local function Gap(h) y = y + (h or 8) end
local function Title(text, subtitle)
    Text(text, 18, C.txt, 0, 4, true)
    if subtitle then Text(subtitle, 11, C.dim, 0, 14) else Gap(8) end
end
-- A section header: small caps label with a rule running to the right edge.
local function Section(label)
    Gap(8)
    local t = Text(label:upper(), 9, C.faint, 0, 8)
    local r = take("rule", function() local f = CreateFrame("Frame", nil, body); f.r = ns.Rule(f, 0.07); f.r:SetAllPoints(); return f end)
    local w = (t.t:GetStringWidth() or 80) + 10
    r:SetPoint("TOPLEFT", body, "TOPLEFT", w, -(y - 8 - 7)); r:SetSize(math.max(10, width() - w), 1)
end

local function newButton(parent)
    local b = ns.Button(parent or body, "", false, nil, 80, 26)
    b:SetScript("OnMouseUp", function(self, btn) if btn == "LeftButton" and self.fn then self.fn(self) end end)
    return b
end
local function styleButton(b, label, on)
    b.label:SetText(label)
    b:SetWidth(math.max(64, (b.label:GetStringWidth() or 40) + 28))
    b:SetPrimary(on)
end

-- A row of pill buttons (filters, segmented controls). opts = {{label, on, fn}}; align "right" puts them on the right.
local function Pills(opts, align, sameLine)
    local x = 0
    local placed = {}
    for _, o in ipairs(opts) do
        local b = take("button", newButton)
        styleButton(b, o[1], o[2]); b.fn = o[3]
        placed[#placed + 1] = b
    end
    if align == "right" then
        for i = #placed, 1, -1 do
            local b = placed[i]
            b:SetPoint("TOPRIGHT", body, "TOPLEFT", width() - x, -(sameLine or y)); x = x + b:GetWidth() + 6
        end
    else
        for _, b in ipairs(placed) do b:SetPoint("TOPLEFT", x, -(sameLine or y)); x = x + b:GetWidth() + 6 end
    end
    if not sameLine then y = y + 34 end
end

local function Tiles(list)
    local n, gap = #list, 10
    local w = (width() - gap * (n - 1)) / n
    for i, t in ipairs(list) do
        local f = take("tile", function()
            local f = ns.Panel(body, nil, 10, 68, C.raised, { 0.20, 0.14, 0.30, 1 }); ns.Sheen(f, 0.035, 34)
            f.v = ns.Text(f, 20); f.v:SetPoint("TOPLEFT", 14, -13)
            f.l = ns.Text(f, 9, C.dim); f.l:SetPoint("TOPLEFT", f.v, "BOTTOMLEFT", 0, -5); f.l:SetPoint("RIGHT", -10, 0); f.l:SetWordWrap(false); return f
        end)
        f:SetSize(w, 68); f:SetPoint("TOPLEFT", (i - 1) * (w + gap), -y)
        f.v:SetText(t[1]); f.v:SetTextColor(unpack(t[3] or C.txt)); f.l:SetText(t[2])
    end
    y = y + 80
end

-- An on/off switch row: a rounded track (violet when on), a thin edge and a round knob with a soft shadow
-- (Media/ui pill, pillring, knob). indent: a sub-option of the row above.
local SW_OFF = { track = { 0.15, 0.11, 0.23, 1 }, edge = { 0.34, 0.28, 0.46, 1 }, knob = { 0.62, 0.58, 0.72, 1 } }
local SW_ON = { track = C.accent, edge = { 0.79, 0.66, 1, 1 }, knob = { 1, 1, 1, 1 } }
local function Toggle(on, label, sub, fn, indent, disabled)
    local f = take("toggle", function()
        local f = ns.Panel(body, nil, 10, 54, C.card, { 1, 1, 1, 0.04 }); f:EnableMouse(true)
        f.sw = CreateFrame("Frame", nil, f); f.sw:SetSize(40, 20); f.sw:SetPoint("LEFT", 16, 0)
        f.track = ns.Glyph(f.sw, "pill", 40, nil, "ARTWORK"); f.track:SetSize(40, 20); f.track:SetPoint("CENTER")
        f.edge = ns.Glyph(f.sw, "pillring", 40, nil, "ARTWORK"); f.edge:SetSize(40, 20); f.edge:SetPoint("CENTER")
        for _, t in ipairs({ f.track, f.edge }) do t:SetTexCoord(0, 1, 0.25, 0.75) end -- the 2:1 middle of the 64x64 glyph
        f.shadow = ns.Glyph(f.sw, "knob", 18, { 0, 0, 0, 0.45 }, "OVERLAY")
        f.knob = ns.Glyph(f.sw, "knob", 16, nil, "OVERLAY"); f.knob:SetDrawLayer("OVERLAY", 1)
        f.t = ns.Text(f, 12); f.t:SetPoint("TOPLEFT", 70, -11)
        f.s = ns.Text(f, 10, C.dim); f.s:SetPoint("TOPLEFT", f.t, "BOTTOMLEFT", 0, -4); f.s:SetPoint("RIGHT", -14, 0)
        f:SetScript("OnMouseUp", function(self) if self.fn then self.fn() end end)
        f:SetScript("OnEnter", function(self) self:SetBackdropColor(unpack(C.hover)) end)
        f:SetScript("OnLeave", function(self) self:SetBackdropColor(unpack(C.card)) end)
        return f
    end)
    indent = indent or 0
    f:SetSize(width() - indent, 54); f:SetPoint("TOPLEFT", indent, -y)
    local look = on and SW_ON or SW_OFF
    f.track:SetVertexColor(unpack(look.track)); f.edge:SetVertexColor(unpack(look.edge)); f.knob:SetVertexColor(unpack(look.knob))
    f.knob:ClearAllPoints(); f.knob:SetPoint("CENTER", on and 10 or -10, 0)
    f.shadow:ClearAllPoints(); f.shadow:SetPoint("CENTER", f.knob, "CENTER", 0, -1)
    f.t:SetText(label); f.s:SetText(sub or "")
    f.fn = not disabled and fn or nil; f:SetAlpha(disabled and 0.4 or 1) -- disabled: another option overrides it
    y = y + 60
end

--[[ Row: the workhorse. o = {
  caret = "open"|"closed"|"done"|"dot"|nil, title, sub, level, new, meter = 0..1, meterLabel, right, rightColor,
  chips = {{text, color}}, avatars = {{letter, color, tip}}, indent, height, bg, border, onClick, tip, buttons = {{label, primary, fn}} } ]]
-- caret kinds: open/closed (chevrons), done (green check), here (violet chevron), dot (an upcoming item)
local CARET = { open = { "chevdown", C.dim }, closed = { "chevron", C.faint }, done = { "check", GREEN }, here = { "chevron", C.accent } }
local function newRow()
    local r = ns.Panel(body, nil, 10, 44, C.card); r:EnableMouse(true)
    r.caret = ns.Glyph(r, "chevron", 12, C.faint); r.caret:SetPoint("LEFT", 13, 0)
    r.dot = ns.Dot(r); r.dot:SetTexture(WHITE); r.dot:SetSize(6, 6); r.dot:SetPoint("LEFT", 16, 0); r.dot:SetVertexColor(unpack(C.faint))
    r.accent = r:CreateTexture(nil, "ARTWORK"); r.accent:SetTexture(WHITE); r.accent:SetWidth(3)
    r.accent:SetPoint("TOPLEFT", 1, -1); r.accent:SetPoint("BOTTOMLEFT", 1, 1); r.accent:SetVertexColor(unpack(C.accent))
    r.title = ns.Text(r, 12); r.title:SetWordWrap(false)
    r.sub = ns.Text(r, 10, C.dim); r.sub:SetWordWrap(false)
    r.level = ns.Text(r, 11, C.dim)
    r.right = ns.Text(r, 11, C.dim); r.right:SetJustifyH("RIGHT"); r.right:SetPoint("RIGHT", -14, 0)
    r.meterBg = r:CreateTexture(nil, "ARTWORK"); r.meterBg:SetTexture(WHITE); r.meterBg:SetVertexColor(0.13, 0.09, 0.20, 1); r.meterBg:SetSize(120, 5)
    r.meter = r:CreateTexture(nil, "OVERLAY"); r.meter:SetTexture(WHITE); r.meter:SetVertexColor(unpack(C.accent)); r.meter:SetHeight(5)
    r.meter:SetPoint("LEFT", r.meterBg, "LEFT")
    r.meterLabel = ns.Text(r, 9, C.dim); r.meterLabel:SetPoint("TOPLEFT", r.meterBg, "BOTTOMLEFT", 0, -3)
    r.chips, r.avatars, r.buttons = {}, {}, {}
    r:SetScript("OnEnter", function(self)
        if self.onClick then self:SetBackdropColor(unpack(C.hover)); if self.caretKind == "closed" then self.caret:SetVertexColor(unpack(C.accent)) end end
        if self.tip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.tip, 1, 1, 1, 1, true); GameTooltip:Show() end
    end)
    r:SetScript("OnLeave", function(self)
        self:SetBackdropColor(unpack(self.bgc or C.card))
        if self.caretKind == "closed" then self.caret:SetVertexColor(unpack(C.faint)) end
        GameTooltip_Hide()
    end)
    -- the action is the row's when you pressed: the hub redraws on every refresh (a quest-log update), and a redraw
    -- between press and release used to hand the click to whatever row was drawn there then
    r:SetScript("OnMouseDown", function(self, btn) self.pressed = btn == "LeftButton" and self.onClick or nil end)
    r:SetScript("OnMouseUp", function(self, btn)
        local fn = self.pressed; self.pressed = nil
        if btn == "LeftButton" and fn then fn() end
    end)
    return r
end

local function chip(r, i)
    local c = r.chips[i]
    if not c then
        c = ns.Panel(r, nil, 60, 20, { 0.12, 0.08, 0.19, 1 })
        c.dot = c:CreateTexture(nil, "OVERLAY"); c.dot:SetTexture(WHITE); c.dot:SetSize(7, 7); c.dot:SetPoint("LEFT", 8, 0)
        c.t = ns.Text(c, 10); c.t:SetPoint("LEFT", 20, 0); c.t:SetWordWrap(false)
        r.chips[i] = c
    end
    return c
end
local function avatar(r, i)
    local a = r.avatars[i]
    if not a then
        -- Round badge like the mock's .av: a white texture tinted per status, masked to a circle.
        a = CreateFrame("Frame", nil, r); a:SetSize(22, 22); a:EnableMouse(true)
        a.bg = a:CreateTexture(nil, "ARTWORK"); a.bg:SetTexture(WHITE); a.bg:SetAllPoints()
        local mask = a:CreateMaskTexture()
        mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(); a.bg:AddMaskTexture(mask)
        a.t = ns.Text(a, 11, { 0.045, 0.03, 0.075, 1 }); a.t:SetPoint("CENTER", 0.5, 0)
        a:SetScript("OnEnter", function(self) if self.tip then GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(self.tip, 1, 1, 1, 1, true); GameTooltip:Show() end end)
        a:SetScript("OnLeave", GameTooltip_Hide)
        r.avatars[i] = a
    end
    return a
end

local function Row(o)
    local r = take("row", newRow)
    local indent, h = o.indent or 0, o.height or (o.sub and 46 or 38)
    r:SetSize(width() - indent, h); r:SetPoint("TOPLEFT", indent, -y)
    r.bgc = o.bg or C.card
    r:SetBackdropColor(unpack(r.bgc)); r:SetBackdropBorderColor(unpack(o.border and { o.border[1], o.border[2], o.border[3], 0.35 } or { 1, 1, 1, 0.035 }))
    r.accent:SetShown(o.border ~= nil) -- "you are here" / following / opened rows get a violet edge
    r.onClick, r.tip, r.caretKind = o.onClick, o.tip, o.caret
    local cg = o.caret and CARET[o.caret]
    r.caret:SetShown(cg ~= nil); r.dot:SetShown(o.caret == "dot")
    if cg then r.caret:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\ui\\" .. cg[1]); r.caret:SetVertexColor(unpack(cg[2])) end
    local x = o.caret and 34 or 16
    r.title:ClearAllPoints(); r.sub:ClearAllPoints()
    if o.sub then
        r.title:SetPoint("TOPLEFT", x, o.buttons and -10 or -8); r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
    else
        r.title:SetPoint("LEFT", x, 0)
    end
    local titleW = o.titleW or 250
    r.title:SetWidth(o.buttons and (width() - indent - x - 14) or titleW); r.sub:SetWidth(o.buttons and (width() - indent - x - 14) or titleW) -- stops before the level column
    r.sub:SetWordWrap(o.buttons ~= nil)
    r.title:SetText((o.title or "") .. (o.new and (" " .. ns.NEW) or "")); r.sub:SetText(o.sub or "")
    if o.buttons then -- as tall as its wrapped text plus the buttons under it (a long quest chain wraps into them)
        h = math.max(h, 10 + (r.title:GetStringHeight() or 14) + 3 + (r.sub:GetStringHeight() or 14) + 10 + 24 + 10)
        r:SetHeight(h)
    end
    r.level:ClearAllPoints(); r.level:SetPoint("LEFT", x + titleW + 10, 0); r.level:SetText(o.level or "")
    local hasMeter = o.meter ~= nil
    r.meterBg:SetShown(hasMeter); r.meter:SetShown(hasMeter); r.meterLabel:SetShown(hasMeter)
    if hasMeter then
        r.meterBg:ClearAllPoints(); r.meterBg:SetPoint("LEFT", x + titleW + 100, o.meterLabel and 5 or 0)
        r.meter:SetWidth(math.max(1, 120 * math.max(0, math.min(1, o.meter))))
        r.meterLabel:SetText(o.meterLabel or "")
    end
    r.right:SetText(o.right or ""); r.right:SetTextColor(unpack(o.rightColor or C.dim))
    -- chips from the right edge, wrapping to the left
    local cx = 14
    for i, c in ipairs(o.chips or {}) do
        local f = chip(r, i)
        f.t:SetText(c[1]); f.dot:SetVertexColor(unpack(c[2] or GREY))
        local w = (f.t:GetStringWidth() or 50) + 30
        f:SetWidth(w); f:ClearAllPoints(); f:SetPoint("RIGHT", -cx, 0); f:Show()
        cx = cx + w + 5
    end
    for i = #(o.chips or {}) + 1, #r.chips do r.chips[i]:Hide() end
    for i, a in ipairs(o.avatars or {}) do
        local f = avatar(r, i)
        f.t:SetText(a[1]); f.bg:SetVertexColor(unpack(a[2] or GREY)); f.tip = a[3]
        f:ClearAllPoints(); f:SetPoint("RIGHT", -(14 + (#o.avatars - i) * 26), 0); f:Show()
    end
    for i = #(o.avatars or {}) + 1, #r.avatars do r.avatars[i]:Hide() end
    for i, bdef in ipairs(o.buttons or {}) do
        local b = r.buttons[i] or newButton(r)
        r.buttons[i] = b
        styleButton(b, bdef[1], bdef[2]); b.fn = bdef[3]
        b:ClearAllPoints()
        if i == 1 then b:SetPoint("BOTTOMLEFT", x, 10) else b:SetPoint("LEFT", r.buttons[i - 1], "RIGHT", 6, 0) end
        b:Show()
    end
    for i = #(o.buttons or {}) + 1, #r.buttons do r.buttons[i]:Hide() end
    y = y + h + (o.gap or 6)
    return r
end

-- Quest status ---------------------------------------------------------------------
local function waypoint(map, x, y, text) return ns.SetWaypoint(map, x, y, text, true) end

-- One member's status on quest id: label, color, chain start (if they must start a chain first), readiness.
local function memberStatus(m, id)
    if not m.me and not m.addon then return "no addon", GREY end
    local st, nxt, n = ns.ChainStatus(id, function(q) return m.state(q) or 0 end, m.race, m.class, m.lvl)
    if st == "done" then return "done", GREEN, nil, "done" end
    if st == "active" then return "has it", GREEN, nil, "ready" end
    if st == "ineligible" then return "n/a", GREY, nil, "na" end
    if st == "level" then return ("level %d"):format(ns.Q[nxt][3]), RED, nil, "low" end
    if nxt == id then return "can pick up", GREEN, nil, "ready" end
    return ("start chain (%d)"):format(n), GOLD, nxt, "chain"
end

local function chainIds(id, out, depth)
    if (depth or 0) > 40 or out[id] or not ns.Q[id] then return end
    out[id] = true
    for _, p in ipairs(ns.Q[id][6]) do chainIds(p, out, (depth or 0) + 1) end
    for _, p in ipairs(ns.Q[id][7]) do chainIds(p, out, (depth or 0) + 1) end
end

local function askChains(list)
    if not IsInGroup() then return end
    local set, ids = {}, {}
    for _, id in ipairs(list) do chainIds(id, set) end
    for id in pairs(set) do ids[#ids + 1] = id end
    ns.AskQuests(ids)
end

local function where(id)
    local p = ns.Q[id] and ns.Q[id][8]
    if not p or p[1] == "item" then return p and "Starts from an item" or "" end
    return ("%s · %s"):format(p[1], p[2])
end

-- The chain from its first quest to `id`, following preAll then the first preAny.
local function chainList(id)
    local list, cur, guard = {}, id, 0
    while cur and guard < 30 do
        guard = guard + 1
        table.insert(list, 1, cur)
        local q = ns.Q[cur]
        cur = q and (q[7][1] or q[6][1])
    end
    return list
end

local expanded = {}
local function QuestRow(id, members, indent)
    local q = ns.Q[id]
    local chips, blocked = {}, {}
    for _, m in ipairs(members) do
        local label, color, start = memberStatus(m, id)
        chips[#chips + 1] = { ("%s %s"):format(m.name, label), color }
        if start then blocked[#blocked + 1] = { m.name, start } end
    end
    local key = "q" .. id
    Row({ indent = indent, title = q[1], new = q[9], sub = where(id), level = ("Lv %d"):format(q[2]), titleW = 230,
        chips = chips, bg = { 0.055, 0.04, 0.10, 1 }, gap = 2,
        onClick = function() expanded[key] = not expanded[key]; ns.UpdateHub() end })
    if expanded[key] then
        local lines = {}
        for _, b in ipairs(blocked) do
            lines[#lines + 1] = ("|cffffffff%s|r needs the chain first: start with |cffffd166%s|r (%s)"):format(b[1], ns.QuestName(b[2]), where(b[2]))
        end
        local chain = chainList(id)
        if #chain > 1 then
            local names = {}
            for _, c in ipairs(chain) do names[#names + 1] = (ns.MyState(c) == 2 and "|cff5ee38a%s|r" or "%s"):format(ns.QuestName(c)) end
            lines[#lines + 1] = "Chain: " .. table.concat(names, "  >  ")
        end
        if #lines == 0 then lines[1] = "No chain needed. " .. where(id) end
        local p = q[8]
        local first = blocked[1] and ns.Q[blocked[1][2]] and ns.Q[blocked[1][2]][8] or p
        local buttons = { { "Waypoint to pickup", true, function()
            if first and first[1] ~= "item" then waypoint(first[3], first[4], first[5], first[1] .. " · " .. first[2])
            else waypoint(nil, nil, nil, q[1] .. " (it starts from an item)") end
        end } }
        if #blocked > 0 and IsInGroup() then
            buttons[2] = { "Tell party", false, function()
                for _, b in ipairs(blocked) do
                    SendChatMessage(("[SoI - Trailblazer] %s: for %s, start with %s (%s)"):format(b[1], q[1], ns.QuestName(b[2]), where(b[2])), "PARTY")
                end
            end }
        end
        Row({ indent = indent + 40, title = "Details", sub = table.concat(lines, "\n"), height = 40 + #lines * 14 + 36,
            bg = { 0.045, 0.03, 0.075, 1 }, buttons = buttons, gap = 6 })
    end
end

-- Readiness avatars for a list of quests: green = something to do now, gold = needs a chain, red = too low / nothing.
local function readiness(list, members)
    local out = {}
    for _, m in ipairs(members) do
        local ready, chain, low = 0, 0, 0
        for _, id in ipairs(list) do
            local _, _, _, kind = memberStatus(m, id)
            if kind == "ready" then ready = ready + 1 elseif kind == "chain" then chain = chain + 1 elseif kind == "low" then low = low + 1 end
        end
        local color = (not m.me and not m.addon) and GREY or ready > 0 and GREEN or chain > 0 and GOLD or RED
        out[#out + 1] = { m.name:sub(1, 1):upper(), color, ("%s: %d ready, %d need a chain, %d too low"):format(m.name, ready, chain, low) }
    end
    return out
end

-- Pages ------------------------------------------------------------------------------
local draw = {}
local function fmtTime(sec)
    if sec < 3600 then return ("%dm"):format(math.max(1, math.floor(sec / 60))) end
    return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60))
end

draw.Overview = function()
    local lvl = UnitLevel("player")
    Title("Overview", "Where you are and what's worth doing next.")
    local g = ns.Guide()
    local s = ns.Step()
    -- At a glance: your level, the route so far, this zone, and the route's time to your next level.
    local route = ns.LevelingGuide()
    if route and route.steps and #route.steps > 0 then
        local at = math.min(ns.GuideStep(route), #route.steps)
        local done, total = 0, 0
        for _, st in ipairs(route.steps) do
            if st[1] == "turnin" then total = total + 1; if ns.QuestDone(st[2]) then done = done + 1 end end
        end
        local sec = ns.SectionAt(route, at)
        local qd, qt, sd, sn = 0, 0, 0, 0
        if sec then qd, qt, sd, sn = ns.SectionProgress(route, sec) end
        local here, nextLvl = route.steps[at], nil
        for j = at, #route.steps do if (route.steps[j].lvl or 0) > lvl then nextLvl = route.steps[j]; break end end
        local xp, max = UnitXP("player"), math.max(1, UnitXPMax("player"))
        Tiles({ { ("%d"):format(lvl), ("level · %d%% to %d"):format(math.floor(xp / max * 100), lvl + 1) },
            { ("%d / %d"):format(done, total), "route quests done", C.accent },
            { ("%d / %d"):format(qd, qt), sec and ("quests in " .. ns.SectionName(sec)) or "quests here" },
            { nextLvl and here and ("~" .. fmtTime(math.max(0, (nextLvl.t or 0) - (here.t or 0)))) or "-", "to the next level on the route" } })
        if sec then
            local secs = ns.Sections(route)
            local _, n = ns.SectionAt(route, at)
            local nxt = secs[(n or 0) + 1]
            local a, b = route.steps[sec.from].lvl or 1, route.steps[sec.to].lvl or 1
            Section("THIS PART OF YOUR ROUTE")
            Row({ caret = "here", title = ("%s (%d-%d)"):format(ns.SectionName(sec), a, b), titleW = 230,
                sub = ("%d of %d steps done here%s"):format(sd, sn, nxt and (" · next: " .. ns.SectionName(nxt)) or " · the last part"),
                meter = qt > 0 and qd / qt or 0, meterLabel = ("%d / %d quests"):format(qd, qt),
                onClick = function() ns.Follow(route); ns.ShowGuideWindow() end, tip = "Follow your route here in the guide window" })
        end
    end
    if g and s then
        Row({ title = ("Following: %s"):format(g.kind == "profession" and g.name or (g.name .. " · " .. ns.Mode())),
            sub = ns.StepTitle(s) .. "  ·  " .. ns.StepWhere(s), caret = "here", right = ("step %d of %d"):format(ns.StepIndex(), #g.steps),
            onClick = function() ns.ShowGuideWindow() end, tip = "Show the guide window" })
    else
        local route = ns.LevelingGuide()
        Row({ title = route and "You've outleveled your leveling route" or "No leveling route for this character yet",
            sub = route and ("Routes run 1-%d."):format(ns.RouteEnd(route)) or "Dungeons, class quests and professions still work.", caret = "dot" })
    end
    local rec = ns.Recommend(lvl)
    Section("RECOMMENDED FOR YOUR LEVEL")
    for _, r in ipairs(rec.dungeons) do
        Row({ caret = "closed", title = r.d.name, new = r.d.new, level = ("quests ~Lv %d"):format(r.level), right = "Open",
            onClick = function() ns.ShowHub("Dungeons", r.d) end })
    end
    if #rec.dungeons == 0 then Text("No dungeon quests close to your level.", 12, C.dim) end
    Row({ caret = "closed", title = ("%d class quest%s you can do now"):format(rec.class, rec.class == 1 and "" or "s"), right = "Open",
        onClick = function() current = "Class quests"; ns.UpdateHub() end })
    Section("PROFESSIONS")
    for _, skill in ipairs(ns.OverviewSkills()) do
        local rank, max = ns.Skill(skill)
        local following = g and g.kind == "profession" and g.skill == skill
        local hint = max == 0 and "Not learned yet"
            or (max < 300 and rank >= max - 10) and ("Near your cap of %d: train the next rank"):format(max)
            or following and "Following its guide" or ""
        Row({ title = skill, sub = hint, meter = rank / 300, meterLabel = ("%d / 300"):format(rank), titleW = 160,
            onClick = function() current = "Professions"; ns.UpdateHub() end })
    end
    if IsInGroup() and ns.PartySummary then
        Section("PARTY")
        Text(ns.PartySummary(), 11, C.dim, 0, 6)
    end
end

-- Overview's professions: the primary ones you've learned (any skill with a guide), A-Z, then the three secondary ones.
function ns.OverviewSkills()
    local SECONDARY, skills, seen = { "First Aid", "Cooking", "Fishing" }, {}, {}
    for _, s in ipairs(SECONDARY) do seen[s] = true end
    for _, g in ipairs(ns.guides) do
        if g.kind == "profession" and not seen[g.skill] and select(2, ns.Skill(g.skill)) > 0 then
            seen[g.skill] = true; skills[#skills + 1] = g.skill
        end
    end
    table.sort(skills)
    for _, s in ipairs(SECONDARY) do skills[#skills + 1] = s end
    return skills
end

draw.Leveling = function()
    local g = ns.LevelingGuide()
    local _, _, race = ns.Me()
    local mode = ns.Mode()
    local titleY = y
    Title("Leveling route 1-60", ("Calculated for %s · shared by every class. Class quests have their own page."):format(race))
    Pills({ { "Speed", mode == "speed", function() ns.SetMode("speed") end },
        { "Completionist", mode == "completionist", function() ns.SetMode("completionist") end } }, "right", titleY)
    if not g then Text("No route for this race yet.", 13, GOLD); return end
    local other = ns.LevelingEntry(mode == "speed" and "completionist" or "speed") -- compared, not made into steps
    if other and other.estimate == g.estimate and ns.StepCount(other) == #g.steps then
        Text("For your race, doing every quest is also the fastest way to 60, so Speed and Completionist are the same route.", 11, C.dim, 0, 8)
    end
    local at = ns.GuideStep(g)
    local quests, new = 0, 0
    for _, s in ipairs(g.steps) do if s[1] == "turnin" then quests = quests + 1; if s.new then new = new + 1 end end end
    local here = g.steps[math.min(at, #g.steps)]
    Tiles({ { "~" .. fmtTime(math.max(0, (g.estimate or 0) - (here and here.t or 0))), ("left to %d (of ~%s)"):format(ns.RouteEnd(g), fmtTime(g.estimate or 0)) },
        { tostring(quests), "quests on the route" }, { tostring(new), "new Forever quests", C.accent },
        { ("Step %d"):format(math.min(at, #g.steps)), ("of %d%s"):format(#g.steps, ns.Guide() == g and " · following" or "") } })
    Toggle(ns.Char().keepInZone, "Keep me in this zone", "Ask before the route leaves a zone, with what's left there and what it leads to.",
        function() ns.Char().keepInZone = not ns.Char().keepInZone; ns.UpdateHub() end)
    if ns.Guide() ~= g then
        Row({ caret = "here", title = "Follow this route in the guide window", onClick = function() ns.Follow(g); ns.ShowGuideWindow() end, border = C.accent })
    end
    -- Start zones of every race of your faction (Zygor's starter guides); each hands back to your route when done.
    Section("STARTER ZONES")
    for _, sg in ipairs(ns.guides) do
        if sg.kind == "starter" and matches(sg.name) then
            local on = ns.Guide() == sg
            local left = 0
            if sg.steps then
                for _, s in ipairs(sg.steps) do if s[1] == "turnin" and not ns.QuestDone(s[2]) then left = left + 1 end end
            else -- still text: count its hand-ins there rather than build every start zone's steps to list them
                for id in ("\n" .. sg.data):gmatch("\nt (%d+) ") do if not ns.QuestDone(tonumber(id)) then left = left + 1 end end
            end
            Row({ caret = on and "here" or left == 0 and "done" or "closed", title = sg.name, titleW = 260,
                right = on and "following" or left == 0 and "done" or ("%d quest%s · Follow"):format(left, left == 1 and "" or "s"),
                rightColor = on and C.accent or left == 0 and GREEN or nil, border = on and C.accent or nil, gap = 4,
                tip = "Follow " .. sg.name .. " in the guide window",
                onClick = function() ns.Follow(sg); ns.ShowGuideWindow(); ns.UpdateHub() end })
        end
    end
    -- Pick a zone: a guide for just the quests you can still do there; it hands back to the route when they're done.
    Section("PICK A ZONE")
    Text("Quest wherever you like: follow one zone's open quests, then the guide returns to your route.", 11, C.dim, 0, 6)
    for _, z in ipairs(ns.OpenZones()) do
        if matches(z.name) then
            local on = ns.Guide() and ns.Guide().id == "zone:" .. z.map
            Row({ caret = on and "here" or "closed", title = z.name, titleW = 200, level = ("Lv %d - %d"):format(z.lo, z.hi),
                right = on and "following" or ("%d quest%s · Follow"):format(z.quests, z.quests == 1 and "" or "s"),
                rightColor = on and C.accent or nil, border = on and C.accent or nil, gap = 4, tip = "Follow " .. z.name .. " in the guide window",
                onClick = function() local zg = ns.ZoneGuide(z.map); ns.ResetProgress(zg); ns.Follow(zg); ns.ShowGuideWindow(); ns.UpdateHub() end })
        end
    end
    Section("YOUR ROUTE BY ZONE · click to jump there")
    -- Zone timeline: consecutive steps in one zone; tiny detours fold into the stretch before them.
    for _, sec in ipairs(ns.Sections(g)) do
        local name = ns.SectionName(sec)
        local a, b = g.steps[sec.from], g.steps[sec.to]
        if matches(name) then
            local isHere = at >= sec.from and at <= sec.to
            local done = at > sec.to
            -- no [NEW] here: nearly every zone has a Forever quest, so it marked every row
            Row({ caret = done and "done" or isHere and "here" or "dot", title = name, titleW = 200,
                onClick = function() ns.JumpTo(g, sec.from); ns.ShowGuideWindow(); ns.UpdateHub() end,
                tip = "Jump the route to " .. name,
                level = ("%d - %d"):format(a.lvl or 1, b.lvl or 1),
                meter = done and 1 or isHere and (at - sec.from) / math.max(1, sec.to - sec.from + 1) or 0,
                right = done and "done" or isHere and "in progress" or ("~" .. fmtTime((b.t or 0) - (a.t or 0))),
                rightColor = done and GREEN or isHere and C.accent or C.dim,
                border = isHere and C.accent or nil, gap = 4 })
        end
    end
end

local classFilter, collapsedBracket = "available", {}
draw["Class quests"] = function()
    local _, _, _, class = ns.Me()
    local raceBit, classBit = ns.Me()
    local lvl = UnitLevel("player")
    Title(("Class quests — %s"):format(class:sub(1, 1):upper() .. class:sub(2)), "Every quest for your class, by level. Click a quest for its chain and a waypoint.")
    Pills({ { "Available now", classFilter == "available", function() classFilter = "available"; ns.UpdateHub() end },
        { "Not done", classFilter == "open", function() classFilter = "open"; ns.UpdateHub() end },
        { "All", classFilter == "all", function() classFilter = "all"; ns.UpdateHub() end } })
    local list = {}
    for _, id in ipairs(ns.ClassQuests[class:upper()] or {}) do
        local q = ns.Q[id]
        if q and ns.Eligible(id, raceBit, classBit) and matches(q[1], where(id)) then
            local st = ns.ChainStatus(id, ns.MyState, raceBit, classBit, lvl)
            local keep = classFilter == "all" or (classFilter == "open" and st ~= "done")
                or (classFilter == "available" and (st == "pickup" or st == "active"))
            if keep then list[#list + 1] = id end
        end
    end
    askChains(list)
    if #list == 0 then Text("Nothing here with this filter.", 12, C.dim); return end
    local members = ns.Members()
    local brackets = {}
    for _, id in ipairs(list) do
        local b = math.floor(math.max(1, ns.Q[id][2]) / 10) * 10
        brackets[b] = brackets[b] or {}
        table.insert(brackets[b], id)
    end
    for b = 0, 60, 10 do
        local ids = brackets[b]
        if ids then
            local key = "class" .. b
            local open = not collapsedBracket[key]
            local done = 0
            for _, id in ipairs(ids) do if ns.MyState(id) == 2 then done = done + 1 end end
            Row({ caret = open and "open" or "closed", title = ("Levels %d - %d"):format(math.max(1, b), b + 9), titleW = 180,
                meter = done / #ids, meterLabel = ("%d / %d done"):format(done, #ids), avatars = readiness(ids, members),
                onClick = function() collapsedBracket[key] = open; ns.UpdateHub() end, gap = 4 })
            if open then for _, id in ipairs(ids) do QuestRow(id, members, 24) end; Gap(6) end
        end
    end
end

local dungeonFilter, dungeonSort, openDungeon = "near", "level", {}
-- Quest-list guides of one category (events, reputations, dungeon quests): one row each, by level; click to follow.
-- Reputation rows show your standing with the faction.
local function standing(fid)
    local name, _, st, lo, hi, val = GetFactionInfoByID and GetFactionInfoByID(fid)
    if not (name and st) then return nil end
    local label = _G["FACTION_STANDING_LABEL" .. st] or ("standing " .. st)
    return hi and hi > lo and ("%s %d / %d"):format(label, val - lo, hi - lo) or label
end
local function ListGuideRows(category, filterLevel)
    local lvl, shown = UnitLevel("player"), 0
    for _, g in ipairs(ns.ListGuides(category)) do
        local name = ns.GuideTitle(g)
        if matches(name) and (not filterLevel or g.hi >= lvl - 10) then
            shown = shown + 1
            local on, left = ns.Guide() == g, ns.QuestsLeft(g)
            local st = g.faction and standing(g.faction)
            Row({ caret = on and "here" or left == 0 and "done" or "closed", title = name, titleW = 260,
                level = g.lo == g.hi and ("Lv %d"):format(g.lo) or ("Lv %d - %d"):format(g.lo, g.hi), sub = st,
                right = on and "following" or left == 0 and "done"
                    or (ns.EventOn and ns.EventOn(g) and "on now · " or "") .. ("%d quest%s left · Follow"):format(left, left == 1 and "" or "s"),
                rightColor = on and C.accent or left == 0 and GREEN or (ns.EventOn and ns.EventOn(g)) and GOLD or nil,
                border = on and C.accent or nil, gap = 4,
                tip = "Follow " .. name .. " in the guide window; it hands back to your route when done",
                onClick = function() ns.Follow(g); ns.ShowGuideWindow(); ns.UpdateHub() end })
        end
    end
    if shown == 0 then Text("Nothing here matches. Clear the search.", 12, C.dim) end
end

draw.Dungeons = function()
    if dungeonFilter == "guides" then
        Title("Dungeon quest guides", "A dungeon's quests in walking order: pickups outside, the hand-ins after your run.")
        Pills({ { "Near my level", false, function() dungeonFilter = "near"; ns.UpdateHub() end },
            { "All dungeons", false, function() dungeonFilter = "all"; ns.UpdateHub() end },
            { "New in Forever", false, function() dungeonFilter = "new"; ns.UpdateHub() end },
            { "Quest guides", true, function() end } })
        ListGuideRows("Dungeons")
        return
    end
    local lvl = UnitLevel("player")
    local raceBit, classBit = ns.Me()
    Title("Dungeon quests", "Who in your group can do each quest, and where anyone missing a chain has to start.")
    local filterY = y
    Pills({ { "Near my level", dungeonFilter == "near", function() dungeonFilter = "near"; ns.UpdateHub() end },
        { "All dungeons", dungeonFilter == "all", function() dungeonFilter = "all"; ns.UpdateHub() end },
        { "New in Forever", dungeonFilter == "new", function() dungeonFilter = "new"; ns.UpdateHub() end },
        { "Quest guides", false, function() dungeonFilter = "guides"; ns.UpdateHub() end } })
    Pills({ { "By level", dungeonSort == "level", function() dungeonSort = "level"; ns.UpdateHub() end },
        { "A-Z", dungeonSort == "name", function() dungeonSort = "name"; ns.UpdateHub() end } }, "right", filterY)
    local members = ns.Members()
    local rows = {}
    for _, d in ipairs(ns.Dungeons) do
        local mine, lo, hi = {}, 99, 0
        for _, id in ipairs(d.quests) do
            if ns.Eligible(id, raceBit, classBit) then
                mine[#mine + 1] = id
                lo, hi = math.min(lo, ns.Q[id][2]), math.max(hi, ns.Q[id][2])
            end
        end
        local q = query()
        local hits = {}
        if q ~= "" and not matches(d.name) then
            for _, id in ipairs(mine) do if matches(ns.Q[id][1], where(id)) then hits[#hits + 1] = id end end
        end
        local keep = #mine > 0 and (q == "" or matches(d.name) or #hits > 0)
        if keep and q == "" then
            keep = dungeonFilter == "all" or (dungeonFilter == "new" and d.new) or (dungeonFilter == "near" and lo <= lvl + 6 and hi >= lvl - 6)
        end
        if keep then rows[#rows + 1] = { d = d, quests = #hits > 0 and hits or mine, lo = lo, hi = hi, forceOpen = #hits > 0 } end
    end
    table.sort(rows, function(a, b)
        if dungeonSort == "name" then return a.d.name < b.d.name end
        return a.lo < b.lo or (a.lo == b.lo and a.d.name < b.d.name)
    end)
    if #rows == 0 then Text("No dungeons match. Try \"All dungeons\" or clear the search.", 12, C.dim) end
    for _, r in ipairs(rows) do
        local d = r.d
        local open = openDungeon[d.name] or r.forceOpen
        local done = 0
        for _, id in ipairs(r.quests) do if ns.MyState(id) == 2 then done = done + 1 end end
        Row({ caret = open and "open" or "closed", title = d.name, new = d.new, titleW = 220, level = ("Lv %d - %d"):format(r.lo, r.hi),
            meter = done / #r.quests, meterLabel = ("%d / %d quests done"):format(done, #r.quests), avatars = readiness(r.quests, members),
            border = open and { 0.651, 0.420, 1, 0.5 } or nil, gap = open and 2 or 6,
            onClick = function()
                openDungeon[d.name] = not open
                if not open then askChains(r.quests) end
                ns.UpdateHub()
            end })
        if open then
            for _, id in ipairs(r.quests) do QuestRow(id, members, 24) end
            Gap(8)
        end
    end
end

draw.Events = function()
    Title("Events", "Holiday quests, one guide per event. Their quests can only be picked up while the event is on.")
    ListGuideRows("Events")
end

draw.Reputations = function()
    Title("Reputations", "Every quest that raises a faction, nearest first. Repeatable turn-ins stay until you skip them.")
    ListGuideRows("Reputations")
end

-- A guide levels `skill` when it's its main skill or the second of a pair ("Herbalism + Alchemy 1-300" under both).
local function levels(g, skill)
    return g.skill == skill or g.name:find("+ " .. skill, 1, true) ~= nil or (skill == "Fishing" and g.variant == "fishing")
end

local cookingVariant, cookingPicked
local profOpen = {} -- [skill] = true/false once clicked
draw.Professions = function()
    if not cookingPicked then
        cookingPicked = true
        local g = ns.Guide()
        if g and g.skill == "Cooking" then cookingVariant = g.variant end
    end
    Title("Profession guides", "Follow one in the guide window. Your leveling route keeps its place.")
    -- every guide but First Aid, Cooking and Fishing lives in the second addon: say so when the game won't load it
    local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded or function() return false end)("SoI_Path_Professions")
    if info and not loaded then
        local _, _, _, loadable, reason = info("SoI_Path_Professions")
        if not loadable then
            Text(("The profession guides from Polestar need the \"SoI - Trailblazer: Professions\" addon, and the game won't load it (%s). "
                .. "Turn it on in the AddOns list on the character screen, or reinstall Trailblazer if it's missing."):format(
                (_G["ADDON_" .. tostring(reason)] or tostring(reason or "not found")):lower()), 11, GOLD, 0, 8)
        end
    end
    -- every skill with a guide, A-Z (pairs like Herbalism + Alchemy sit under the first), each one folding open
    local skills, seen = {}, {}
    for _, g in ipairs(ns.guides) do
        if g.kind == "profession" and not seen[g.skill] then seen[g.skill] = true; skills[#skills + 1] = g.skill end
    end
    table.sort(skills)
    local followed = ns.Guide() and ns.Guide().kind == "profession" and ns.Guide().skill
    for _, skill in ipairs(skills) do
        local shown = matches(skill) -- or one of its guides matches the search (no goto: the game's Lua is 5.1)
        for _, g in ipairs(ns.guides) do if g.kind == "profession" and levels(g, skill) and matches(g.name) then shown = true end end
        if shown then
            local rank, max = ns.Skill(skill)
            -- closed until clicked, except the one you follow and any while searching
            local open = profOpen[skill]
            if open == nil then open = skill == followed or query() ~= "" end
            Row({ caret = open and "open" or "closed", title = skill, sub = max > 0 and ("Skill %d of %d"):format(rank, max) or "Not learned yet",
                meter = rank / 300, meterLabel = ("%d / 300"):format(rank), titleW = 200, gap = 4,
                onClick = function() profOpen[skill] = not open; ns.UpdateHub() end })
            if open and skill == "Cooking" then
                local saved = y
                Pills({ { "Regular", cookingVariant == nil, function() cookingVariant, cookingPicked = nil, true; ns.UpdateHub() end },
                    { "Level with Fishing", cookingVariant == "fishing", function() cookingVariant, cookingPicked = "fishing", true; ns.UpdateHub() end } })
            end
            -- its specialisations (from the guide index): pick one, and the guide follows that one's quests
            local groups, order = {}, {}
            for _, g in ipairs(open and ns.guides or {}) do
                for _, sp in ipairs(g.kind == "profession" and g.specs or {}) do
                    if sp[4] == skill then
                        local key = sp[5]
                        if not groups[key] then groups[key] = { ids = {}, names = {}, seen = {}, after = sp[6] }; order[#order + 1] = key end
                        local grp = groups[key]
                        if not grp.seen[sp[1]] then grp.seen[sp[1]] = true; grp.ids[#grp.ids + 1] = sp[1]; grp.names[#grp.names + 1] = { sp[1], sp[2], sp[3] } end
                    end
                end
            end
            local picked = {} -- spell -> true for each group's choice, so a follow-up choice (a Weaponsmith's master) shows after it
            for _, key in ipairs(order) do local c = ns.ProfSpec(groups[key].ids); if c then picked[c] = true end end
            for _, key in ipairs(order) do
                local grp = groups[key]
                local chosen, learned = ns.ProfSpec(grp.ids)
                if grp.after and not picked[grp.after] then grp = nil end
                if grp then
                local pills, notes = {}, {}
                for _, o in ipairs(grp.names) do
                    pills[#pills + 1] = { o[2], o[1] == chosen, function()
                        if not learned then ns.SetProfSpec(grp.ids, chosen ~= o[1] and o[1] or nil); ns.UpdateHub() end
                    end }
                    notes[#notes + 1] = ("|cffffffff%s|r: %s"):format(o[2], o[3])
                end
                Text(learned and "Specialization (learned)" or "Specialization: pick one, and the guide takes you through its quests", 10, C.dim, 24, 2)
                Pills(pills)
                Text(table.concat(notes, "   ·   "), 10, C.dim, 24, 6)
                end
            end
            for _, g in ipairs(open and ns.guides or {}) do
                if g.kind == "profession" and levels(g, skill) and (skill ~= "Cooking" or g.source or g.variant == cookingVariant) then
                    -- Polestar's guides: the index's step count, so listing them doesn't load SoI_Path_Professions
                    local n = g.steps and #g.steps or g.n or 0
                    local following = ns.Guide() == g
                    local at = ns.GuideStep(g)
                    Row({ indent = 24, caret = following and "here" or "closed", title = following and ("Following %s"):format(g.name) or ("Follow %s"):format(g.name),
                        right = ("step %d of %d"):format(math.min(at, n), n), border = following and C.accent or nil,
                        onClick = function() ns.Follow(g); ns.ShowGuideWindow() end })
                end
            end
            Gap(open and 10 or 2)
        end
    end
    Text("First Aid, Cooking and Fishing are ours; the other guides are Polestar's (GPL), with its recipes and stop points.", 10, C.dim)
end

-- Info: every slash command and the mouse shortcuts, in one place.
ns.COMMANDS = {
    { "/soi", "Open or close this window (also /soi options)." },
    { "/soi guide", "Show or hide the guide window." },
    { "/soi next  ·  /soi prev", "Go to the next or previous step." },
    { "/soi skip", "Skip the step you're on." },
    { "/soi mode speed  ·  /soi mode completionist", "Switch your leveling route: the quick way to 60, or every quest." },
    { "/soi way 45.2 33.1 Name", "Add a waypoint on the map you're on. The arrow goes to your waypoints first, in order." },
    { "/soi way", "List your waypoints." },
    { "/soi way clear", "Remove all your waypoints." },
    { "/soi size 90-200", "Size of every window and its text, in percent." },
    { "/soi talents  ·  /soi talents <spec>  ·  /soi talents auto", "List the leveling talent builds, pick one, or follow your spent points." },
    { "/soi check", "What the game reports for the current step (for bug reports)." },
    { "/soi where", "Your position read three ways, and the arrow's target (for bug reports)." },
    { "/soi verify", "Check the talent and travel data against the game; saved for bug reports." },
    { "/path", "Same as /soi." },
}
ns.SHORTCUTS = {
    { "Ctrl + right-click the world map", "Add a waypoint there." },
    { "Right-click the arrow", "Skip your current waypoint." },
    { "+ on the guide window's tabs", "Pick a guide (a part of your route, a zone, a dungeon, an event, a profession) and open it in a new tab." },
    { "Guide window tabs", "Click: follow that guide (each keeps its place). X or right-click: close it. Shift+click: a second arrow for it." },
    { "Fold / hide buttons on the guide window", "Fold it to its title bar, or hide it (/soi guide brings it back)." },
    { "Mouse wheel over the step list", "Look further ahead without moving your step." },
    { "Hold Shift at a quest giver", "Accept, hand in and choose rewards yourself this time." },
    { "Drag a window's edge or its corner", "Move the windows; the guide window resizes from its corner." },
    { "Key Bindings > SoI - Trailblazer", "A key for the quest item button." },
}
draw.Info = function()
    Title("Info", "Slash commands and shortcuts. Type the commands in the chat box.")
    Section("Slash commands")
    for _, c in ipairs(ns.COMMANDS) do
        Text("|cffffffff" .. c[1] .. "|r", 12, C.txt, 0, 1)
        Text(c[2], 11, C.dim, 16, 7)
    end
    Section("Mouse and keys")
    for _, c in ipairs(ns.SHORTCUTS) do
        Text("|cffffffff" .. c[1] .. "|r", 12, C.txt, 0, 1)
        Text(c[2], 11, C.dim, 16, 7)
    end
end

draw.Party = function()
    Title("Party", "Everyone with the addon shares their level, route step and quest progress.")
    if not IsInGroup() then Text("You're not in a group.", 12, C.dim); return end
    local me = ns.MyLevelingStep()
    for _, m in ipairs(ns.Members()) do
        local state, color = "on step", GREEN
        if m.me then state, color = "you", C.accent
        elseif not m.addon then state, color = "no addon", GREY
        elseif m.step and m.step < me then state, color = ("%d steps behind"):format(me - m.step), GOLD end
        Row({ title = m.name, sub = ("Level %s · step %s"):format(m.lvl or "?", m.step or "?"), avatars = { { m.name:sub(1, 1):upper(), color } },
            right = state, rightColor = color, titleW = 220 })
    end
    Gap(6)
    Pills({ { "Refresh party", true, function() ns.SendStatus(); C_ChatInfo.SendAddonMessage("SoIPath", "H", IsInRaid() and "RAID" or "PARTY") end } })
    Text("Dungeons and Class quests show each member's chain status.", 11, C.dim)
end

draw.Settings = function()
    local char = ns.Char()
    Title("Settings", "Saved per character.")
    Section("Questing")
    local function opt(key, label, sub, indent, disabled)
        Toggle(ns.QuestOpt(key), label, sub, function() char[key] = not ns.QuestOpt(key); ns.UpdateHub() end, indent, disabled)
    end
    opt("autoAccept", "Auto accept quests", "Only quests your guide asks for. Hold Shift at an NPC to do it yourself.")
    opt("autoTurnIn", "Auto turn in quests", "Only quests your guide asks for. Hold Shift at an NPC to do it yourself.")
    if ns.QuestOpt("autoTurnIn") then
        opt("autoReward", "Choose quest rewards for me", "When a quest offers a choice of items. Off: you pick.", 32)
        if ns.QuestOpt("autoReward") then
            -- upgrades first, the most valuable as their fallback; "always" overrides both (greyed while on)
            local always = ns.QuestOpt("rewardAlways")
            local _, specName = ns.RewardSpec(select(2, UnitClass("player")))
            local _, _, _, className = ns.Me()
            opt("rewardUpgrade", "Take the best gear upgrade",
                ("The item that improves your gear most, scored with leveling stat weights for %s %s."):format(specName or "your", className or "class"),
                64, always)
            if ns.QuestOpt("rewardUpgrade") then
                opt("rewardVendor", "No upgrade? Take the most valuable item",
                    "When none of the items is an upgrade, take the one that sells to a vendor for the most gold. Off: you pick.", 96, always)
            end
            opt("rewardAlways", "Always take the most valuable item",
                "Ignores upgrades: always the item that sells for the most gold. Turns off the options above while on.", 64)
            if not always and not ns.QuestOpt("rewardUpgrade") then
                Text("With these off you pick the reward yourself.", 11, C.dim, 64, 6)
            end
        end
    end
    Toggle(char.keepInZone, "Keep me in this zone", "Ask before the leveling route sends you to a new zone.",
        function() char.keepInZone = not char.keepInZone; ns.UpdateHub() end)
    Toggle(ns.TrainPromptOn(), "Ask me to train class spells",
        "When you have new spells to learn, ask whether to go to the nearest class trainer now.",
        function() char.trainPrompt = not ns.TrainPromptOn(); ns.UpdateHub() end)
    Toggle(ns.DeathOn(), "Guide me back when I die",
        "As a ghost, the arrow points at your corpse or the nearest Spirit Healer, whichever is faster counting resurrection sickness.",
        function() char.deathHelper = not ns.DeathOn(); ns.DeathCheck(); ns.UpdateHub() end)
    Toggle(ns.QuestLevelsOn(), "Show quest levels before quest names",
        "In NPC quest lists, the quest giver's greeting and the quest text: \"[12] Kobold Camp Cleanup\", with + for elite quests.",
        function() char.questLevels = not ns.QuestLevelsOn(); ns.UpdateHub() end)
    Toggle(ns.ShareTravelOn(), "Share boat and zeppelin times",
        "With other Trailblazer users in your party, guild and the addon's hidden channel, so everyone's countdowns stay right. Takes effect after /reload.",
        function() char.shareTravel = not ns.ShareTravelOn(); ns.UpdateHub() end)
    Section("Guide window")
    -- Size: every window of the addon (guide, hub, arrow, item button, questions); for anyone who finds text small
    Text("Size of the addon's windows and text", 12, C.txt, 0, 4)
    local pills = {}
    for _, s in ipairs(ns.SIZES) do
        pills[#pills + 1] = { ("%d%%"):format(math.floor(s * 100 + 0.5)), math.abs(ns.UIScale() - s) < 0.01, function() ns.SetUIScale(s); ns.UpdateHub() end }
    end
    Pills(pills)
    Text("Arrow style", 12, C.txt, 0, 4)
    local styles = {}
    for _, st in ipairs(ns.ARROW_STYLES) do
        styles[#styles + 1] = { st[2], ns.ArrowStyle() == st[1], function() ns.SetArrowStyle(st[1]); ns.UpdateHub() end }
    end
    Pills(styles)
    Text("Path line on the map and minimap", 12, C.txt, 0, 4)
    local paths = {}
    for _, st in ipairs(ns.PATH_STYLES) do
        paths[#paths + 1] = { st[2], ns.PathStyle() == st[1], function() ns.SetPathStyle(st[1]); ns.UpdateHub() end }
    end
    Pills(paths)
    Toggle(ns.GuideWindowShown(), "Show the guide window", "The step-by-step window. /soi guide also toggles it.",
        function() ns.ToggleGuide(); ns.UpdateHub() end)
    Toggle(char.lockGuide, "Lock the guide window", "Stops it from being dragged by accident.",
        function() char.lockGuide = not char.lockGuide; ns.ApplyGuideLock(); ns.UpdateHub() end)
    local function gopt(key, label, sub)
        Toggle(ns.GuideOpt(key), label, sub, function() ns.SetGuideOpt(key, not ns.GuideOpt(key)); ns.UpdateHub() end)
    end
    gopt("compact", "Compact: current step only", "The window shows just the step you're on, without the list of steps after it.")
    gopt("hideInCombat", "Hide the guide window in combat", "It comes back when the fight ends.")
    gopt("hideTracker", "Hide the game's quest tracker", "The quest list at the side of the screen. The guide window shows your goals.")
    Text("Guide window opacity", 12, C.txt, 0, 4)
    local alphas = {}
    for _, a in ipairs({ 1, 0.85, 0.7, 0.55, 0.4 }) do
        alphas[#alphas + 1] = { ("%d%%"):format(math.floor(a * 100 + 0.5)), math.abs((ns.GuideOpt("alpha") or 1) - a) < 0.01,
            function() ns.SetGuideOpt("alpha", a < 1 and a or nil); ns.UpdateHub() end }
    end
    Pills(alphas)
    Pills({ { "Restart current guide from your level", false, function()
        local g = ns.Guide()
        if g then ns.ResetProgress(g); ns.Follow(g) end
    end } })
    -- Leveling talents: your class's specs only, or automatic (the spec your spent points match).
    local builds = ns.TalentBuilds and ns.TalentBuilds() or {}
    local _, _, _, className = ns.Me()
    Section(("Leveling talents · %s"):format(className or ""))
    if #builds == 0 then Text("No talent builds for your class yet.", 11, C.dim); return end
    local cur, why = ns.TalentBuild()
    local chosen = char.talentSpec
    Text(("The guide card shows your next talent while a point is unspent. Now following |cffffffff%s|r (%s)."):format(cur.spec, why), 11, C.dim, 0, 8)
    local default = ns.TALENTS[select(2, UnitClass("player"))].default
    local wide = width() - 150 -- summaries get the row, minus the "selected" label
    Row({ caret = chosen and "closed" or "here", title = "Automatic", border = (not chosen) and C.accent or nil, titleW = wide, gap = 4,
        sub = ("Follow the spec your spent points match; %s until they show one."):format(default),
        right = chosen and "" or "selected", rightColor = C.accent,
        onClick = function() ns.TalentChoose("auto"); ns.UpdateHub() end })
    for _, b in ipairs(builds) do
        local on = chosen == b.spec
        Row({ caret = on and "here" or "closed", title = b.spec, sub = b.summary, border = on and C.accent or nil, titleW = wide, gap = 4,
            right = on and "selected" or (not chosen and b == cur) and "following" or "", rightColor = C.accent,
            tip = ("Leveling order from %s\n|cff9e94b8%s|r"):format(b.source, b.url),
            onClick = function() ns.TalentChoose(b.spec); ns.UpdateHub() end })
    end
    Gap(4)
    Pills({ { "Show the talent order in chat", false, function() ns.TalentList() end } })
end

-- Search: whatever page you're on, typing shows every quest (by name, giver or turn-in NPC), dungeon, guide and zone that matches.
draw.Search = function()
    Title(("Search: \"%s\""):format(search:GetText()), "Quests, NPCs, dungeons, guides and zones. Clear the box (Esc) to go back.")
    local found = 0
    local guides = {}
    for _, g in ipairs(ns.guides) do
        local name = g.kind == "profession" and g.name or g.kind ~= "leveling" and ns.GuideTitle(g)
        if name and matches(name) then guides[#guides + 1] = { g, name } end
    end
    if #guides > 0 then
        Section("GUIDES")
        for _, e in ipairs(guides) do
            local g, on = e[1], ns.Guide() == e[1]
            Row({ caret = on and "here" or "closed", title = e[2], titleW = 300, right = on and "following" or "Follow",
                rightColor = on and C.accent or nil, gap = 4, tip = "Follow " .. e[2] .. " in the guide window",
                onClick = function() ns.Follow(g); ns.ShowGuideWindow(); ns.UpdateHub() end })
        end
        found = found + #guides
    end
    local zones = {}
    for _, z in ipairs(ns.OpenZones()) do if matches(z.name) then zones[#zones + 1] = z end end
    if #zones > 0 then
        Section("ZONES")
        for _, z in ipairs(zones) do
            Row({ caret = "closed", title = z.name, titleW = 200, level = ("Lv %d - %d"):format(z.lo, z.hi),
                right = ("%d quest%s · Follow"):format(z.quests, z.quests == 1 and "" or "s"), gap = 4,
                onClick = function() local zg = ns.ZoneGuide(z.map); ns.ResetProgress(zg); ns.Follow(zg); ns.ShowGuideWindow(); ns.UpdateHub() end })
        end
        found = found + #zones
    end
    local dungeons = {}
    for _, d in ipairs(ns.Dungeons) do if matches(d.name) then dungeons[#dungeons + 1] = d end end
    if #dungeons > 0 then
        Section("DUNGEONS")
        for _, d in ipairs(dungeons) do
            Row({ caret = "closed", title = d.name, new = d.new, titleW = 260, right = "Open", gap = 4,
                onClick = function() ns.ShowHub("Dungeons", d) end })
        end
        found = found + #dungeons
    end
    local raceBit, classBit = ns.Me()
    local quests = {}
    for id, q in pairs(ns.Q) do
        -- the name first: where() builds a string, only worth it when the name doesn't match
        if ns.Eligible(id, raceBit, classBit) and (matches(q[1], q[12]) or matches(where(id))) then quests[#quests + 1] = id end
    end
    table.sort(quests, function(a, b) return ns.Q[a][2] < ns.Q[b][2] or (ns.Q[a][2] == ns.Q[b][2] and ns.Q[a][1] < ns.Q[b][1]) end)
    if #quests > 0 then
        local MAX = 60
        Section(#quests > MAX and ("QUESTS · first %d of %d, type more to narrow it"):format(MAX, #quests) or "QUESTS")
        local members = ns.Members()
        for i = 1, math.min(MAX, #quests) do QuestRow(quests[i], members, 0) end
        found = found + #quests
    end
    if found == 0 then Text("Nothing matches. Check the spelling, or clear the box (Esc).", 12, C.dim) end
end

-- Update -------------------------------------------------------------------------------
local classCount -- the Class quests badge, kept until something changes
local PAGE_COUNTS = {
    ["Dungeons"] = function() return #ns.Dungeons end,
    ["Party"] = function() return IsInGroup() and #ns.Members() or nil end,
    ["Class quests"] = function() -- recounted only after a change (quests, level, step): it checks every class and dungeon chain
        if classCount == nil then classCount = ns.Recommend(UnitLevel("player")).class end
        return classCount
    end,
}
ns.OnChange(function() classCount = nil end) -- registered before ns.UpdateHub (below), so the redraw counts afresh

function ns.UpdateHub()
    if not hub:IsShown() then return end
    curQuery = (search:GetText() or ""):lower()
    local _, _, race, class = ns.Me()
    local classFile = select(2, UnitClass("player"))
    local coords = CLASS_ICON_TCOORDS and classFile and CLASS_ICON_TCOORDS[classFile]
    if coords then classIcon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles"); classIcon:SetTexCoord(unpack(coords)) end
    local spec = ns.LiveSpec and ns.LiveSpec() -- nil before any talent point
    charText:SetText(("|c%s%s|r  |cffffd166%d|r  |cff9e94b8%s %s|r%s"):format(ns.ClassColor(classFile), UnitName("player") or "",
        UnitLevel("player"), race, class, spec and ("  |cffffffff%s|r"):format(spec) or ""))
    charchip:SetWidth(math.max(150, (charText:GetStringWidth() or 120) + 42))
    for name, b in pairs(navButtons) do
        local on = name == current
        b:SetBackdropColor(0.651, 0.420, 1, on and 0.12 or 0)
        b.t:SetTextColor(unpack(on and C.txt or C.dim))
        b.icon:SetVertexColor(unpack(on and C.accent or C.faint))
        b.bar:SetVertexColor(unpack(on and C.accent or { 0, 0, 0, 0 }))
        local n = PAGE_COUNTS[name] and PAGE_COUNTS[name]()
        b.count:SetText(n and n > 0 and tostring(n) or ""); b.badge:SetShown(n ~= nil and n > 0)
        b.badge:SetWidth(math.max(20, (b.count:GetStringWidth() or 10) + 10))
    end
    resetPools()
    body:SetWidth(width())
    draw[query() ~= "" and "Search" or current]()
    body:SetHeight(y + 20)
end

function ns.HubPage() return current end

function ns.ShowHub(page, dungeon)
    if page == "Class" then page = "Class quests" end
    if page then search:SetText(""); scroll:ScrollToTop() end -- asked for a page: show it from the top, not search results
    current = page or current
    if dungeon then openDungeon[dungeon.name] = true; dungeonFilter = "all"; askChains(dungeon.quests) end
    hub:Show(); ns.UpdateHub()
end

function ns.ToggleHub()
    hub:SetShown(not hub:IsShown())
    ns.UpdateHub()
end
hub:SetScript("OnSizeChanged", function() if hub:IsShown() then ns.UpdateHub() end end)
ns.OnChange(ns.UpdateHub)
