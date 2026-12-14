local _, ns = ...
-- Auto accept and auto turn-in, like RestedXP: only quests your current guide asks for, never while Shift is held.
-- A reward choice (Settings, under turn-in) takes the biggest upgrade for your spec and/or the item that sells best
-- (Rewards.lua). Every option is on unless turned off.

-- autoAccept, autoTurnIn, autoReward, rewardUpgrade, rewardVendor (if no upgrade, the one that sells best): on unless
-- turned off. rewardAlways (always the one that sells best, over the other two): off unless turned on. Saves from
-- before the split had one switch, autoQuest: turned off, it keeps accept and turn-in off.
function ns.QuestOpt(key)
    local c = ns.Char()
    if not c then return false end
    local v = c[key]
    if key == "rewardAlways" then return v == true end
    if v == nil and (key == "autoAccept" or key == "autoTurnIn") then v = c.autoQuest end
    return v ~= false
end

-- The current guide's accepts or turn-ins: { [questID] = true }, { [title] = questID } (greeting windows only give
-- titles). Worked out once per guide.
local function wants(kind)
    local g = ns.Guide()
    if not (g and g.steps) then return {}, {} end
    g.want = g.want or {}
    if not g.want[kind] then
        local ids, names = {}, {}
        for _, s in ipairs(g.steps) do
            if s[1] == kind and s[2] then ids[s[2]] = true; names[ns.QuestName(s[2])] = s[2] end
        end
        g.want[kind] = { ids, names }
    end
    return g.want[kind][1], g.want[kind][2]
end

function ns.AutoQuest(event)
    if IsShiftKeyDown() then return end
    local acc, accName, tin, tinName = {}, {}, {}, {}
    if ns.QuestOpt("autoAccept") then acc, accName = wants("accept") end
    if ns.QuestOpt("autoTurnIn") then tin, tinName = wants("turnin") end
    if event == "GOSSIP_SHOW" and C_GossipInfo then -- hand in first, then pick up
        for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
            if q.isComplete and tin[q.questID] then return C_GossipInfo.SelectActiveQuest(q.questID) end
        end
        for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
            if acc[q.questID] then return C_GossipInfo.SelectAvailableQuest(q.questID) end
        end
    elseif event == "QUEST_GREETING" then
        for i = 1, GetNumActiveQuests() do
            local title, done = GetActiveTitle(i)
            if done and tinName[title] then return SelectActiveQuest(i) end
        end
        for i = 1, GetNumAvailableQuests() do
            if accName[GetAvailableTitle(i)] then return SelectAvailableQuest(i) end
        end
    elseif event == "QUEST_DETAIL" then
        if acc[GetQuestID()] then AcceptQuest() end
    elseif event == "QUEST_PROGRESS" then
        if tin[GetQuestID()] and IsQuestCompletable() then CompleteQuest() end
    elseif event == "QUEST_COMPLETE" then
        if tin[GetQuestID()] then
            local n = GetNumQuestChoices()
            if n <= 1 then return GetQuestReward(n) end
            if not ns.QuestOpt("autoReward") then return end -- a choice of items: yours
            local always = ns.QuestOpt("rewardAlways")
            local upgrades = not always and ns.QuestOpt("rewardUpgrade")
            local pick, why = ns.BestReward(n, upgrades, always or (upgrades and ns.QuestOpt("rewardVendor")))
            if pick then
                print(("|cffa66bffSoI|r: took %s (%s). Hold Shift at the NPC to choose yourself."):format(GetQuestItemLink("choice", pick) or "", why))
                GetQuestReward(pick)
            else print("|cffa66bffSoI|r: pick your reward.") end
        end
    end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, event) ns.AutoQuest(event) end)
