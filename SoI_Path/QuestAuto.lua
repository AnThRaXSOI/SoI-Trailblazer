local _, ns = ...
-- Auto accept and turn in, like RestedXP: only quests your current guide asks for, never while Shift is held, and a
-- reward choice takes the biggest upgrade for your class, else the best sale (Rewards.lua). Settings >
-- "Auto accept and turn in quests" (on unless turned off).

function ns.AutoQuestOn()
    local c = ns.Char()
    return c ~= nil and c.autoQuest ~= false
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
    if not ns.AutoQuestOn() or IsShiftKeyDown() then return end
    local acc, accName = wants("accept")
    local tin, tinName = wants("turnin")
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
            local pick, why = ns.BestReward(n)
            if pick then
                print(("|cff2fd3c4SoI|r: took %s (%s). Hold Shift at the NPC to choose yourself."):format(GetQuestItemLink("choice", pick) or "", why))
                GetQuestReward(pick)
            else print("|cff2fd3c4SoI|r: pick your reward.") end
        end
    end
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, event) ns.AutoQuest(event) end)
