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
