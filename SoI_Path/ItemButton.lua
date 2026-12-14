local _, ns = ...
-- Quest item button: the current step's quest item when it has a Use: effect and is in your bags. Click it or bind
-- a key (Key Bindings > SoI - Trailblazer). Right-drag moves it. It is a secure button, so it can only change
-- out of combat: a change asked for in combat waits until combat ends.
BINDING_HEADER_SOIPATH = "SoI - Trailblazer"
_G["BINDING_NAME_CLICK SoIPathItemButton:LeftButton"] = "Use the quest item"

local b = ns.Scaled(CreateFrame("Button", "SoIPathItemButton", UIParent, "SecureActionButtonTemplate"))
b:SetSize(40, 40); b:SetPoint("CENTER", -260, -60); b:Hide()
b:SetMovable(true); b:SetClampedToScreen(true); b:SetUserPlaced(true)
b:RegisterForClicks("AnyUp"); b:RegisterForDrag("RightButton")
b:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
b:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
b:SetAttribute("type", "item")

local icon = b:CreateTexture(nil, "ARTWORK"); icon:SetAllPoints()
local border = ns.Panel(b, nil, nil, nil, { 0, 0, 0, 0 }, ns.C.accent); border:SetAllPoints()
local count = ns.Text(b, 12, ns.C.txt, "OUTLINE"); count:SetPoint("BOTTOMRIGHT", -2, 2)
local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate"); cd:SetAllPoints()

local current, pending
b:SetScript("OnEnter", function(self)
    if not current then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetItemByID(current); GameTooltip:Show()
end)
b:SetScript("OnLeave", function() GameTooltip_Hide() end)

-- The item to offer: a quest item of the current objective step that you carry and can use; else your Hearthstone
-- when the way on is to hearth (the travel line says so, or the route's own "Hearth to" step).
local HEARTHSTONE = 6948
function ns.StepItem()
    local s = ns.Step()
    local q = s and s[1] == "complete" and C_QuestLog.IsOnQuest(s[2]) and ns.Q[s[2]]
    for _, id in ipairs(q and q[11] or {}) do
        if ns.ItemCount(id) > 0 and GetItemSpell(id) then return id end
    end
    if s and s[1] == "use" and s.item and ns.ItemCount(s.item) > 0 then return s.item end -- a recipe to learn
    local hearth = (ns.travel and ns.travel.hearth) or (s and s[1] == "goto" and s.text and s.text:find("^Hearth to"))
    if hearth and ns.ItemCount(HEARTHSTONE) > 0 then return HEARTHSTONE end
end

local function cooldown()
    if current and GetItemCooldown then cd:SetCooldown(GetItemCooldown(current)) end
end

function ns.UpdateItemButton()
    local id = ns.StepItem()
    if InCombatLockdown() then pending = true; return end -- secure: no attribute or Show/Hide changes in combat
    pending = false
    if id ~= current then
        current = id
        b:SetAttribute("item", id and ("item:" .. id) or nil)
    end
    if id then
        icon:SetTexture(GetItemIcon(id)); count:SetText(ns.ItemCount(id) > 1 and ns.ItemCount(id) or "")
        cooldown(); b:Show()
    else
        b:Hide()
    end
    return id
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_ENABLED"); f:RegisterEvent("BAG_UPDATE_COOLDOWN")
f:SetScript("OnEvent", function(_, event)
    if event == "BAG_UPDATE_COOLDOWN" then cooldown()
    elseif pending then ns.UpdateItemButton() end
end)
ns.OnChange(ns.UpdateItemButton)
