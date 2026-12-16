local _, ns = ...
-- Small UI kit: dark layered panels with a soft sheen, a violet accent (the Seeds of Insanity logo), your chat box's font for text, glyph icons
-- (Media/ui, tools/make_glyphs.py) tinted in game, buttons with hover and pressed states.
local WHITE = "Interface\\Buttons\\WHITE8x8"
-- Text uses the font your chat box uses (the user's pick: a UI addon such as EllesmereUI sets it), read once all
-- addons have loaded; until then the game's standard font. Bundled fonts (Inter, Barlow) read badly in game.
ns.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
ns.FONT_HEAD = ns.FONT
local texts = {} -- every font string ns.Text made: { string, size, flags }, re-fonted when the chat font is known
function ns.UseChatFont()
    local file = ChatFrame1 and ChatFrame1.GetFont and ChatFrame1:GetFont()
    if not file and ChatFontNormal then file = ChatFontNormal:GetFont() end
    if not file then return end
    ns.FONT, ns.FONT_HEAD = file, file
    for _, t in ipairs(texts) do t[1]:SetFont(file, t[2], t[3]) end
end
local fontWatch = CreateFrame("Frame")
fontWatch:RegisterEvent("PLAYER_LOGIN")
-- a moment after login too: UI addons restyle the chat frame in their own PLAYER_LOGIN
fontWatch:SetScript("OnEvent", function() ns.UseChatFont(); C_Timer.After(2, ns.UseChatFont) end)
ns.C = { bg = { 0.047, 0.031, 0.078, 0.97 }, line = { 0.17, 0.12, 0.26, 1 }, card = { 0.075, 0.051, 0.125, 1 },
    raised = { 0.10, 0.07, 0.16, 1 }, hover = { 0.125, 0.09, 0.20, 1 },
    accent = { 0.651, 0.420, 1, 1 }, accentDeep = { 0.33, 0.17, 0.62, 1 }, dim = { 0.62, 0.58, 0.72, 1 }, faint = { 0.42, 0.38, 0.52, 1 },
    txt = { 0.93, 0.94, 0.96, 1 }, head = { 1, 0.84, 0.45, 1 },
    green = { 0.37, 0.89, 0.54, 1 }, gold = { 0.95, 0.76, 0.31, 1 }, red = { 1, 0.42, 0.42, 1 } }

-- Size (Settings > Guide window, /soi size 130): one scale for every window of the addon, so text, icons and spacing
-- grow together and nothing overlaps (bigger text in fixed rows would). Saved for the account: it's about your eyes.
-- Named top-level frames register here (ns.Panel on UIParent, the arrow, the item button).
ns.SIZES = { 0.9, 1, 1.15, 1.3, 1.5, 1.75 }
local scaled, pendingScale = {}, false
function ns.Scaled(f) scaled[#scaled + 1] = f; return f end
function ns.UIScale() return SoIPathDB and SoIPathDB.uiScale or 1 end
function ns.ApplyUIScale()
    local s = ns.UIScale()
    pendingScale = false
    for _, f in ipairs(scaled) do
        -- a secure frame (the item button) can't change size in combat: done when combat ends
        if f.IsProtected and f:IsProtected() and InCombatLockdown and InCombatLockdown() then pendingScale = true
        else f:SetScale(s) end
    end
end
function ns.SetUIScale(s)
    s = tonumber(s)
    if not s then return end
    if s > 3 then s = s / 100 end -- "130" means 130%
    SoIPathDB = SoIPathDB or {}
    SoIPathDB.uiScale = math.max(0.8, math.min(2, s))
    ns.ApplyUIScale()
end
local scaleWatch = CreateFrame("Frame")
scaleWatch:RegisterEvent("PLAYER_LOGIN"); scaleWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
scaleWatch:SetScript("OnEvent", function(_, event) if event == "PLAYER_LOGIN" or pendingScale then ns.ApplyUIScale() end end)

function ns.Panel(parent, name, w, h, color, border)
    local f = CreateFrame("Frame", name, parent, "BackdropTemplate")
    if name and parent == UIParent then -- a window: comes to the front as a whole when shown or clicked, so its
        ns.Scaled(f)                    -- parts never interleave with another addon's window in the same strata
        f:SetToplevel(true); f:HookScript("OnShow", function(self) self:Raise() end)
    end
    if w then f:SetWidth(w) end
    if h then f:SetHeight(h) end
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(unpack(color or ns.C.bg))
    f:SetBackdropBorderColor(unpack(border or ns.C.line))
    return f
end

-- A soft top-down sheen over a panel (light catching the top edge), and a 1px highlight line along the top.
function ns.Sheen(f, alpha, height)
    local t = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    t:SetTexture(WHITE); t:SetPoint("TOPLEFT", 1, -1); t:SetPoint("TOPRIGHT", -1, -1); t:SetHeight(height or 60)
    t:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, alpha or 0.035))
    local line = f:CreateTexture(nil, "BORDER")
    line:SetTexture(WHITE); line:SetPoint("TOPLEFT", 1, -1); line:SetPoint("TOPRIGHT", -1, -1); line:SetHeight(1)
    line:SetVertexColor(1, 1, 1, 0.05)
    return t
end

-- A soft drop shadow around a window: a few widening, fading outlines behind it.
function ns.Shadow(f)
    for i = 1, 6 do
        local s = CreateFrame("Frame", nil, f, "BackdropTemplate")
        s:SetPoint("TOPLEFT", -i, i - 1); s:SetPoint("BOTTOMRIGHT", i, -i - 1)
        s:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
        s:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
        s:SetBackdropBorderColor(0, 0, 0, 0.22 - i * 0.03)
    end
end

function ns.Movable(f)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
end

-- Text: body font by default; head = true for the heading weight.
function ns.Text(parent, size, color, flags, head)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFont(head and ns.FONT_HEAD or ns.FONT, size or 12, flags or "")
    texts[#texts + 1] = { t, size or 12, flags or "" }
    t:SetTextColor(unpack(color or ns.C.txt))
    t:SetJustifyH("LEFT"); t:SetWordWrap(true)
    t:SetShadowOffset(1, -1); t:SetShadowColor(0, 0, 0, 0.6)
    return t
end

-- A glyph from Media/ui (gear, close, chevron, search, check, and the hub page icons), tinted.
function ns.Glyph(parent, name, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "OVERLAY")
    t:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\ui\\" .. name); t:SetSize(size or 14, size or 14)
    t:SetVertexColor(unpack(color or ns.C.dim))
    return t
end

local BTN = { normal = { 0.12, 0.08, 0.19, 1 }, hover = { 0.155, 0.105, 0.24, 1 }, line = { 0.22, 0.16, 0.33, 1 },
    primary = { 0.40, 0.20, 0.75, 1 }, primaryHover = { 0.48, 0.26, 0.86, 1 } }
function ns.Button(parent, label, primary, onClick, w, h)
    local b = ns.Panel(parent, nil, w or 90, h or 24)
    b:EnableMouse(true)
    b.sheen = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.sheen:SetTexture(WHITE); b.sheen:SetPoint("TOPLEFT", 1, -1); b.sheen:SetPoint("BOTTOMRIGHT", -1, 1)
    b.sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.06))
    b.label = ns.Text(b, 11, ns.C.txt)
    b.label:SetPoint("CENTER"); b.label:SetText(label)
    function b:Paint()
        local over = self:IsMouseOver()
        if self.primary then
            self:SetBackdropColor(unpack(over and BTN.primaryHover or BTN.primary)); self:SetBackdropBorderColor(unpack(ns.C.accent))
        else
            self:SetBackdropColor(unpack(over and BTN.hover or BTN.normal)); self:SetBackdropBorderColor(unpack(over and ns.C.accent or BTN.line))
        end
        self.label:SetTextColor(unpack((self.primary or over) and ns.C.txt or { 0.88, 0.86, 0.94, 1 }))
    end
    function b:SetPrimary(on) self.primary = on and true or false; self:Paint() end
    b:SetScript("OnMouseDown", function(self) self.label:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function(self, btn)
        self.label:SetPoint("CENTER")
        if btn == "LeftButton" and self:IsMouseOver() and self.onClick then self.onClick(self) end
    end)
    b:SetScript("OnEnter", function(self) self:Paint() end)
    b:SetScript("OnLeave", function(self) self.label:SetPoint("CENTER"); self:Paint() end)
    b.onClick = onClick
    b:SetPrimary(primary)
    return b
end

-- A borderless square button showing a glyph that lights up on hover (the guide window's gear, close buttons).
function ns.IconButton(parent, glyph, size, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 22, size or 22)
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetTexture(WHITE); b.bg:SetAllPoints(); b.bg:SetVertexColor(1, 1, 1, 0)
    b.icon = ns.Glyph(b, glyph, math.floor((size or 22) * 0.66), ns.C.dim, "ARTWORK"); b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(unpack(ns.C.accent)); self.bg:SetVertexColor(1, 1, 1, 0.06)
        local t = self.tip or tip -- self.tip: a button whose tip changes (fold / unfold)
        if t then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(t, 1, 1, 1, 1, true); GameTooltip:Show() end
    end)
    b:SetScript("OnLeave", function(self) self.icon:SetVertexColor(unpack(ns.C.dim)); self.bg:SetVertexColor(1, 1, 1, 0); GameTooltip_Hide() end)
    b:SetScript("OnMouseDown", function(self) self.icon:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function(self) self.icon:SetPoint("CENTER") end)
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    return b
end

-- A thin rule, for section headers.
function ns.Rule(parent, alpha)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(WHITE); t:SetHeight(1); t:SetVertexColor(1, 1, 1, alpha or 0.07)
    return t
end

function ns.Bar(parent, h)
    local bg = parent:CreateTexture(nil, "ARTWORK")
    bg:SetTexture(WHITE); bg:SetVertexColor(0.10, 0.07, 0.16, 1); bg:SetHeight(h or 7)
    local fill = parent:CreateTexture(nil, "OVERLAY")
    fill:SetTexture(WHITE); fill:SetHeight(h or 7)
    fill:SetGradient("HORIZONTAL", CreateColor(0.478, 0.184, 0.878, 1), CreateColor(0.788, 0.659, 1, 1))
    fill:SetPoint("LEFT", bg, "LEFT")
    local gloss = parent:CreateTexture(nil, "OVERLAY", nil, 1) -- a highlight on the fill's top half
    gloss:SetTexture(WHITE); gloss:SetPoint("TOPLEFT", fill, "TOPLEFT"); gloss:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
    gloss:SetHeight(math.max(1, math.floor((h or 7) / 2))); gloss:SetVertexColor(1, 1, 1, 0.12)
    function bg:SetValue(v) fill:SetWidth(math.max(1, bg:GetWidth() * math.max(0, math.min(1, v)))) end
    function bg:SetBarShown(on) bg:SetShown(on); fill:SetShown(on); gloss:SetShown(on) end
    return bg
end

-- A round colored dot (map and minimap objective spots).
function ns.Dot(parent, layer)
    local t = parent:CreateTexture(nil, layer or "OVERLAY")
    local mask = parent:CreateMaskTexture()
    mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(t); t:AddMaskTexture(mask)
    return t
end

-- The Seeds of Insanity mark (SoI-Brand/logo.py, mark -> icon-128.tga), also the AddOns list icon.
function ns.Logo(parent, size)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\icon"); t:SetSize(size or 20, size or 20)
    return t
end

function ns.Pill(parent, text)
    local p = ns.Panel(parent, nil, 70, 18, { 0.651, 0.420, 1, 0.12 }, { 0.40, 0.24, 0.70, 1 })
    p.text = ns.Text(p, 8, ns.C.accent)
    p.text:SetPoint("CENTER"); p.text:SetText(text)
    p:EnableMouse(true)
    p:SetScript("OnEnter", function(self) self:SetBackdropColor(0.651, 0.420, 1, 0.22) end)
    p:SetScript("OnLeave", function(self) self:SetBackdropColor(0.651, 0.420, 1, 0.12) end)
    return p
end

-- Class color as a hex string for |c codes, and the class icon (Blizzard's class circles sheet).
function ns.ClassColor(class)
    local c = RAID_CLASS_COLORS and class and RAID_CLASS_COLORS[class:upper()]
    return c and ("ff%02x%02x%02x"):format(c.r * 255, c.g * 255, c.b * 255) or "ffffffff"
end
function ns.ClassIcon(parent, class, size)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetSize(size or 16, size or 16)
    local coords = CLASS_ICON_TCOORDS and class and CLASS_ICON_TCOORDS[class:upper()]
    if coords then
        t:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles"); t:SetTexCoord(unpack(coords))
    end
    return t
end

-- A thin violet scrollbar (a track and a thumb, no arrow buttons): drag it, click the track, or use the wheel.
-- The Slider keeps the value; the bar draws its own thumb (min at the top) and reads the mouse itself, because
-- Forever's client dragged the Slider's own thumb upside down.
function ns.ScrollBar(parent, w)
    local sb = CreateFrame("Slider", nil, parent)
    sb:SetOrientation("VERTICAL"); sb:SetWidth(w or 6)
    sb.track = sb:CreateTexture(nil, "BACKGROUND"); sb.track:SetAllPoints(); sb.track:SetColorTexture(1, 1, 1, 0.05)
    sb.thumb = sb:CreateTexture(nil, "OVERLAY"); sb.thumb:SetColorTexture(0.651, 0.420, 1, 0.6); sb.thumb:SetSize(w or 6, 30)
    sb.thumb:SetPoint("TOP")
    sb:SetMinMaxValues(0, 1); sb:SetValue(0)
    sb:EnableMouse(false); sb:EnableMouseWheel(true) -- the wheel still reaches the Slider; clicks go to `hit`
    local hit = CreateFrame("Frame", nil, sb); hit:SetAllPoints(); hit:EnableMouse(true)
    local function cursorY() local _, cy = GetCursorPosition(); return cy / sb:GetEffectiveScale() end
    -- the thumb follows the value: placed when the value, the range, the bar's or the thumb's size changes (hooks),
    -- and every frame only while you drag it (an always-on OnUpdate cost each visible bar work every frame)
    local function place()
        local travel = (sb:GetHeight() or 0) - (sb.thumb:GetHeight() or 0)
        if travel <= 0 then return end
        local lo, hi = sb:GetMinMaxValues()
        local frac = hi > lo and (sb:GetValue() - lo) / (hi - lo) or 0
        sb.thumb:SetPoint("TOP", sb, "TOP", 0, -frac * travel)
    end
    hooksecurefunc(sb, "SetValue", place); hooksecurefunc(sb, "SetMinMaxValues", place)
    hooksecurefunc(sb.thumb, "SetHeight", place); sb:HookScript("OnSizeChanged", place); sb:HookScript("OnShow", place)
    local function drag(self)
        local top, travel = sb:GetTop(), (sb:GetHeight() or 0) - (sb.thumb:GetHeight() or 0)
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then self.grab = nil; self:SetScript("OnUpdate", nil); return end -- released off the bar
        if not top or travel <= 0 then return end
        local lo, hi = sb:GetMinMaxValues()
        if hi > lo then sb:SetValue(lo + math.max(0, math.min(1, (top - cursorY() - self.grab) / travel)) * (hi - lo)) end
    end
    local function stop(self) self.grab = nil; self:SetScript("OnUpdate", nil) end
    hit:SetScript("OnMouseDown", function(self)
        local t, h = sb.thumb:GetTop(), sb.thumb:GetHeight() or 0
        local off = t and (t - cursorY())
        if not off or off < 0 or off > h then off = h / 2 end -- on the track: the thumb jumps to centre on the cursor, then drags
        self.grab = off
        self:SetScript("OnUpdate", drag)
        drag(self)
    end)
    hit:SetScript("OnMouseUp", stop)
    hit:SetScript("OnHide", stop)
    hit:SetScript("OnEnter", function() sb.thumb:SetColorTexture(0.651, 0.420, 1, 0.95) end)
    hit:SetScript("OnLeave", function() sb.thumb:SetColorTexture(0.651, 0.420, 1, 0.6) end)
    return sb
end

-- A scroll frame with that bar beside it (in the 6 px right of the frame + 6 gap). Returns the frame and its child.
function ns.ScrollArea(parent)
    local s = CreateFrame("ScrollFrame", nil, parent)
    local child = CreateFrame("Frame", nil, s); child:SetSize(100, 10); s:SetScrollChild(child)
    local sb = ns.ScrollBar(parent)
    sb:SetPoint("TOPLEFT", s, "TOPRIGHT", 6, 0); sb:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 6, 0)
    local function sync()
        local range, h = s:GetVerticalScrollRange() or 0, s:GetHeight() or 1
        sb:SetMinMaxValues(0, math.max(0, range))
        sb.thumb:SetHeight(math.max(20, (sb:GetHeight() or 0) * h / math.max(1, h + range)))
        sb:SetValue(math.min(s:GetVerticalScroll() or 0, range))
        sb:SetShown(range > 1)
    end
    s:SetScript("OnScrollRangeChanged", sync)
    s:SetScript("OnSizeChanged", sync)
    sb:SetScript("OnValueChanged", function(_, v) s:SetVerticalScroll(v) end)
    local function wheel(_, delta) sb:SetValue((sb:GetValue() or 0) - delta * 40) end -- the slider clamps it
    s:EnableMouseWheel(true); s:SetScript("OnMouseWheel", wheel); sb:SetScript("OnMouseWheel", wheel)
    s.bar = sb
    function s:ScrollToTop() sb:SetValue(0); self:SetVerticalScroll(0) end
    return s, child
end

-- The resize corner: three diagonal lines that light up on hover; drag to size frame from its bottom-right.
function ns.Grip(frame, onDone)
    local b = CreateFrame("Button", nil, frame)
    b:SetSize(16, 16); b:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon = ns.Glyph(b, "grip", 16, ns.C.faint, "OVERLAY"); b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self) self.icon:SetVertexColor(unpack(ns.C.accent)) end)
    b:SetScript("OnLeave", function(self) self.icon:SetVertexColor(unpack(ns.C.faint)) end)
    b:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    b:SetScript("OnMouseUp", function() frame:StopMovingOrSizing(); if onDone then onDone() end end)
    return b
end

ns.NEW = "|cffa66bff[NEW]|r"
