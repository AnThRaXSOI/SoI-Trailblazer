local _, ns = ...
-- Quest levels before quest names ("[12] Kobold Camp Cleanup", "[24+]" for elite) where Forever's client draws a name
-- without one: NPC gossip quest lists, the quest giver's greeting and the quest text's title. Its quest log and tracker
-- already show levels. After Polestar's Quests/QuestLevels.lua (GPL-3.0): post-hooks only, so nothing of the game's is
-- replaced; a name that already carries its level is left alone, and so is one the prefix would wrap onto a new line.

function ns.QuestLevelsOn() local c = ns.Char(); return not (c and c.questLevels == false) end

local function levelOf(q, given)
    if type(given) == "number" and given > 0 then return given end
    local l = C_QuestLog.GetQuestDifficultyLevel and C_QuestLog.GetQuestDifficultyLevel(q)
    if type(l) == "number" and l > 0 then return l end
    return ns.Q[q] and ns.Q[q][2] or nil
end

-- The name with its level put in front (after any leading colour code or icon), or nil when it has one or none is known.
function ns.WithQuestLevel(text, q, given)
    if type(text) ~= "string" or text == "" or type(q) ~= "number" or q <= 0 then return nil end
    local level = levelOf(q, given)
    if not level then return nil end
    if text:find("[" .. level .. "]", 1, true) or text:find("[" .. level .. "+]", 1, true) then return nil end
    local elite = C_QuestLog.IsEliteQuest and C_QuestLog.IsEliteQuest(q) == true
    local at = 1
    for _, lead in ipairs({ "^|c%x%x%x%x%x%x%x%x", "^|A.-|a", "^|T.-|t", "^ +" }) do
        local _, e = text:find(lead, at)
        if e then at = e + 1 end
    end
    return text:sub(1, at - 1) .. ("[%d%s] "):format(level, elite and "+" or "") .. text:sub(at)
end

-- Put the level on obj (a FontString or a button); measure: whose line count must not grow.
local function apply(obj, q, given, measure)
    if not (obj and ns.Char() and ns.QuestLevelsOn()) then return end
    local new = ns.WithQuestLevel(obj:GetText(), q, given)
    if not new then return end
    local old, lines = obj:GetText(), measure and measure.GetNumLines and measure:GetNumLines()
    obj:SetText(new)
    if lines and measure:GetNumLines() > lines then obj:SetText(old); return false end
    return true
end

local function hookGossip()
    if not (GossipAvailableQuestButtonMixin and GossipActiveQuestButtonMixin) then return false end
    local function setup(button, info)
        if type(info) == "table" and apply(button, info.questID, info.questLevel) and button.Resize then button:Resize() end
    end
    hooksecurefunc(GossipAvailableQuestButtonMixin, "Setup", setup)
    hooksecurefunc(GossipActiveQuestButtonMixin, "Setup", setup)
    return true
end

local function greeting()
    local pool = QuestFrameGreetingPanel and QuestFrameGreetingPanel.titleButtonPool
    if not pool then return end
    for button in pool:EnumerateActive() do
        local i, q = button:GetID(), nil
        if button.isActive == 1 then q = GetActiveQuestID and GetActiveQuestID(i)
        elseif GetAvailableQuestInfo then q = select(5, GetAvailableQuestInfo(i)) end
        if apply(button, q) then
            button:SetHeight(math.max((button:GetTextHeight() or 0) + 2, button.Icon and button.Icon:GetHeight() or 0))
        end
    end
end
local function hookGreeting()
    if not (QuestFrameGreetingPanel and QuestFrameGreetingPanel_OnShow) then return false end
    QuestFrameGreetingPanel:HookScript("OnShow", greeting)
    hooksecurefunc("QuestFrameGreetingPanel_OnShow", greeting)
    return true
end

local function hookDetail()
    if not QuestInfo_Display then return false end
    hooksecurefunc("QuestInfo_Display", function(template)
        if not (type(template) == "table" and QuestInfoTitleHeader) then return end
        local q = template.questLog and C_QuestLog.GetSelectedQuest and C_QuestLog.GetSelectedQuest() or (GetQuestID and GetQuestID())
        apply(QuestInfoTitleHeader, q)
    end)
    return true
end

local hooks = { hookGossip, hookGreeting, hookDetail }
local function install()
    for i = #hooks, 1, -1 do if hooks[i]() then table.remove(hooks, i) end end
    return #hooks == 0
end
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self) if install() then self:UnregisterAllEvents() end end)
