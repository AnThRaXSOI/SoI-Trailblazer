local _, ns = ...
-- World map dots where the current step's objectives spawn: violet while needed, grey once that objective is done.
-- Drawn only while the world map shows the step's own map; nothing runs while the map is closed.
local canvas = WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
if not canvas then return end

local layer = CreateFrame("Frame", nil, canvas)
layer:SetAllPoints(); layer:SetFrameLevel(2000) -- above the map's own pins
local dots = {}

local function dot(i)
    dots[i] = dots[i] or ns.Dot(layer)
    return dots[i]
end

function ns.UpdateMapPins()
    local n = 0
    local s = WorldMapFrame:IsShown() and ns.Step()
    local groups = s and s[1] == "complete" and ns.Objectives(s)
    if groups and WorldMapFrame:GetMapID() == s.map then
        local done = ns.ObjectivesDone(s)
        local w, h = canvas:GetSize()
        for _, o in ipairs(groups) do
            for _, pt in ipairs(o.pts) do
                n = n + 1
                local t = dot(n)
                if done[o] then t:SetColorTexture(0.60, 0.56, 0.70, 0.7) else t:SetColorTexture(0.788, 0.659, 1, 0.95) end
                t:SetSize(w / 80, w / 80)
                t:ClearAllPoints(); t:SetPoint("CENTER", layer, "TOPLEFT", pt[1] / 100 * w, -pt[2] / 100 * h)
                t:Show()
            end
        end
    end
    for i = n + 1, #dots do dots[i]:Hide() end
    return n
end

WorldMapFrame:HookScript("OnShow", ns.UpdateMapPins)
if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", ns.UpdateMapPins) end
ns.OnChange(function() if WorldMapFrame:IsShown() then ns.UpdateMapPins() end end)

-- Pins for the arrow's places on the world map you're looking at: the step's (gold) and your waypoints (violet,
-- numbered). Hover one for what it's for. Ctrl+right-click the map to add a waypoint there.
local pins = {}
local function pin(i)
    if pins[i] then return pins[i] end
    local b = CreateFrame("Button", nil, layer)
    b:SetSize(16, 16); b:SetFrameLevel(layer:GetFrameLevel() + 5)
    b.t = b:CreateTexture(nil, "OVERLAY"); b.t:SetTexture("Interface\\Buttons\\WHITE8x8"); b.t:SetSize(11, 11)
    b.t:SetPoint("CENTER"); b.t:SetRotation(math.pi / 4)
    b.n = b:CreateFontString(nil, "OVERLAY"); b.n:SetFont(ns.FONT or STANDARD_TEXT_FONT, 9, "OUTLINE"); b.n:SetPoint("CENTER", 0, 0)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(self.tip or "", 1, 1, 1, 1, true); GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip_Hide() end)
    pins[i] = b
    return b
end
function ns.UpdateWaypointPins()
    local n = 0
    if WorldMapFrame:IsShown() then
        local map, w, h = WorldMapFrame:GetMapID(), canvas:GetWidth(), canvas:GetHeight()
        local function put(m, x, y, color, tip, num)
            if m ~= map then return end
            n = n + 1
            local b = pin(n)
            b.t:SetVertexColor(unpack(color)); b.n:SetText(num or ""); b.tip = tip
            b:ClearAllPoints(); b:SetPoint("CENTER", layer, "TOPLEFT", x / 100 * w, -y / 100 * h); b:Show()
        end
        local g, s = ns.GuideTarget and ns.GuideTarget(), ns.Step and ns.Step()
        if g then put(g.map, g.x, g.y, { 1, 0.82, 0.36, 1 }, (s and ns.StepTitle(s) or "Guide") .. "\n|cff9e94b8" .. (g.text or "") .. "|r") end
        for i, wp in ipairs(ns.Waypoints and ns.Waypoints() or {}) do
            put(wp.map, wp.x, wp.y, { 0.788, 0.659, 1, 1 }, ("Waypoint %d: %s\n|cff9e94b8Right-click the arrow to skip it; /soi way clear removes all.|r"):format(i, wp.name), i)
        end
    end
    for i = n + 1, #pins do pins[i]:Hide() end
    return n
end
WorldMapFrame:HookScript("OnShow", ns.UpdateWaypointPins)
if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", ns.UpdateWaypointPins) end
ns.OnChange(function() if WorldMapFrame:IsShown() then ns.UpdateWaypointPins() end end)
local sc = WorldMapFrame.ScrollContainer
-- Ctrl+right-click sets a waypoint. Through the map's own click handlers where the client has them: they run before
-- its right-click zoom-out (a hook after it saved the waypoint on the parent map, at the cursor's spot there), and
-- returning true keeps the map where it is.
if WorldMapFrame.AddCanvasClickHandler then
    WorldMapFrame:AddCanvasClickHandler(function(_, button, x, y)
        if button == "RightButton" and IsControlKeyDown() and x then
            if ns.AddWaypoint(WorldMapFrame:GetMapID(), x * 100, y * 100) then ns.UpdateWaypointPins() end
            return true
        end
    end)
elseif sc and sc.GetNormalizedCursorPosition then
    sc:HookScript("OnMouseUp", function(self, button)
        if button == "RightButton" and IsControlKeyDown() then
            local x, y = self:GetNormalizedCursorPosition()
            if x and ns.AddWaypoint(WorldMapFrame:GetMapID(), x * 100, y * 100) then ns.UpdateWaypointPins() end
        end
    end)
end
