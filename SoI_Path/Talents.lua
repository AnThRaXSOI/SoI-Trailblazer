local _, ns = ...
-- Leveling talents: one build per class (Data/Talents.lua, the order a Forever leveling guide gives, credited there).
-- Which pick is next comes from your real talents (Forever's trait tree: C_Traits ranks per node), so it's right even
-- after a respec or a skipped point; the guide card shows it while a point is unspent, and leveling up says it in chat.
-- When the client can't tell (no trait API), the fallback is the pick for your level (one point a level from 10).
-- /soi talents lists the whole build; /soi talents <spec> chooses a spec (auto: follow what your points match).

local function call(fn, ...)
    if not fn then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
end

local function classData() return ns.TALENTS and ns.TALENTS[select(2, UnitClass("player"))] end
local live -- below

-- The config the talent frame shows (the active spec group's, else the active one) and its tree, read as Polestar does.
-- The tree ids in our data come from an older snapshot (Paladin's 1100 is empty in game), so they're only a fallback.
local function configTree(fallback)
    local S = C_SpecializationInfo
    local g = S and call(S.GetActiveSpecGroup)
    local config = type(g) == "number" and S.GetCombatConfigIDForSpecGroup and call(S.GetCombatConfigIDForSpecGroup, g)
    if type(config) ~= "number" then config = C_ClassTalents and call(C_ClassTalents.GetActiveConfigID) end
    if type(config) ~= "number" or not (C_Traits and C_Traits.GetNodeInfo) then return nil end
    local info = C_Traits.GetConfigInfo and call(C_Traits.GetConfigInfo, config)
    local tree = type(info) == "table" and type(info.treeIDs) == "table" and info.treeIDs[1]
    return config, type(tree) == "number" and tree or fallback, type(tree) == "number"
end

-- The spec you play, by name ("Protection"), or nil before any point is spent / when the client won't say: the chosen
-- specialization on clients with spec selection, else the talent group (spec column) with the most points spent,
-- read the way Polestar and Gear Advisor read it.
function ns.LiveSpec()
    local S, T = C_SpecializationInfo, C_Traits
    local classID = select(3, UnitClass("player"))
    if S and S.IsSpecSelectionEnabled and call(S.IsSpecSelectionEnabled, classID) then
        local i = call(S.GetSpecialization)
        if type(i) == "number" and i > 0 and S.GetSpecializationInfo then
            local ok, _, name = pcall(S.GetSpecializationInfo, i)
            if ok and type(name) == "string" and name ~= "" then return name end
        end
    end
    local config, tree, fromClient = configTree(nil)
    if not (config and fromClient and T.GetGroupDisplayInfoByTreeID and T.GetGroupCurrencyInfo) then return nil end
    local groups = call(T.GetGroupDisplayInfoByTreeID, tree)
    if type(groups) ~= "table" or not groups[1] then return nil end
    local ids = {}
    for i, g in ipairs(groups) do ids[i] = g.groupID end
    local spent = {}
    for _, c in ipairs(call(T.GetGroupCurrencyInfo, config, ids) or {}) do
        local ci = type(c) == "table" and c.currencyInfos and c.currencyInfos[1]
        if ci and c.traitNodeGroupID then spent[c.traitNodeGroupID] = tonumber(ci.spent) or 0 end
    end
    local best, most = nil, 0
    for _, g in ipairs(groups) do
        if (spent[g.groupID] or 0) > most then best, most = g.displayName, spent[g.groupID] end
    end
    return best
end

-- Your live tree's talents by name -> node id. The build's node ids come from an older copy of the trees (some talents
-- were added or renamed since), so the name in your own client wins; the stored id is the fallback.
local byName, byNameConfig, nodes
local function liveNames(config, tree)
    if byNameConfig == config then return byName end
    byName, byNameConfig, nodes = {}, config, {}
    for _, id in ipairs(C_Traits.GetTreeNodes and call(C_Traits.GetTreeNodes, tree) or {}) do
        local info = call(C_Traits.GetNodeInfo, config, id)
        local entry = info and ((info.activeEntry and info.activeEntry.entryID) or (info.entryIDs and info.entryIDs[1]))
        local e = entry and C_Traits.GetEntryInfo and call(C_Traits.GetEntryInfo, config, entry)
        local d = e and e.definitionID and C_Traits.GetDefinitionInfo and call(C_Traits.GetDefinitionInfo, e.definitionID)
        -- C_Spell.GetSpellName first: the newer client has no GetSpellInfo (Polestar reads names the same way)
        local spellName = C_Spell and C_Spell.GetSpellName or GetSpellInfo
        local name = d and ((d.overrideName ~= "" and d.overrideName) or (d.spellID and spellName and call(spellName, d.spellID)))
        if name then
            byName[name] = id
            nodes[#nodes + 1] = { id = id, name = name, max = info.maxRanks, x = info.posX, y = info.posY }
        end
    end
    if not next(byName) then byNameConfig = nil end -- asked before the talent data loaded: read it again next time
    return byName
end

-- Your class's tree as the client has it (/soi verify): tree id, { name -> node id }, { {id, name, max, x, y} },
-- whether the tree id came from the client, or nil when the client has no trait API.
function ns.TalentLive()
    local d = classData()
    if not d then return nil end
    local config, tree, fromClient = configTree(d.tree)
    if not config then return nil end
    byNameConfig = nil -- read it fresh
    local names = liveNames(config, tree)
    return tree, names, nodes, fromClient
end

-- Your ranks per pick's talent (false: that talent can't be found in your tree), unspent points, and each talent's
-- max ranks in your tree, or nil when the client won't say.
local maxOf = {} -- talent name -> max ranks in the live tree (Forever re-ranked some: Paladin Conviction is 3, not 5)
function live(b)
    local config, tree = configTree(b.tree)
    if not config then return nil end
    local names, ranks = liveNames(config, tree), {}
    for _, p in ipairs(b.picks) do
        if ranks[p[2]] == nil then
            local node = names[p[2]] or (p[1] ~= 0 and p[1]) or nil
            local info = node and call(C_Traits.GetNodeInfo, config, node)
            ranks[p[2]] = info and (info.ranksPurchased or info.activeRank or info.currentRank or 0) or false
            if info and type(info.maxRanks) == "number" and info.maxRanks > 0 then maxOf[p[2]] = info.maxRanks end
        end
    end
    local unspent
    local list = C_Traits.GetTreeCurrencyInfo and call(C_Traits.GetTreeCurrencyInfo, config, tree, false)
    for _, c in ipairs(type(list) == "table" and list or {}) do
        if type(c) == "table" and type(c.quantity) == "number" then unspent = (unspent or 0) + c.quantity end
    end
    return ranks, unspent
end

-- How many of a build's picks your tree already has (spent points that tell which spec you're playing).
local function matched(b, ranks)
    local n = 0
    for _, p in ipairs(b.picks) do if ranks[p[2]] and ranks[p[2]] >= p[3] then n = n + 1 end end
    return n
end

-- The build you follow, and why: the spec you chose ("/soi talents <spec>" or the guide picker), else the build your
-- spent points match best (3+ picks), else the class's default (the spec most guides level with).
function ns.TalentBuild()
    local d = classData()
    if not d then return nil end
    for _, b in ipairs(d.builds) do b.tree = d.tree end
    local function find(spec) for _, b in ipairs(d.builds) do if b.spec == spec then return b end end end
    local c = ns.Char()
    if c and c.talentSpec and find(c.talentSpec) then return find(c.talentSpec), "chosen" end
    local best, bestN = nil, 2
    for _, b in ipairs(d.builds) do
        local ranks = live(b)
        local n = ranks and matched(b, ranks) or 0
        if n > bestN then best, bestN = b, n end
    end
    if best then return best, "matches your talents" end
    return find(d.default) or d.builds[1], "default"
end

-- Your class's builds in tree order, and the spec names.
function ns.TalentBuilds() local d = classData(); return d and d.builds or {} end

-- Choose a spec by name (any unique start, any case), or "auto"/"" to go back to matching your talents.
function ns.TalentChoose(spec)
    local c = ns.Char()
    if not c then return end
    if not spec or spec == "" or spec:lower() == "auto" then
        c.talentSpec = nil
        print("SoI: talents follow the spec your points match (else " .. ((classData() or {}).default or "the default") .. ").")
    else
        local hit
        for _, b in ipairs(ns.TalentBuilds()) do
            if b.spec:lower():sub(1, #spec) == spec:lower() then if hit then hit = false; break end; hit = b end
        end
        if not hit then
            local names = {}
            for _, b in ipairs(ns.TalentBuilds()) do names[#names + 1] = b.spec end
            print("SoI: pick one of: " .. table.concat(names, ", ") .. ", or auto.")
            return
        end
        c.talentSpec = hit.spec
        print("SoI: talents follow " .. hit.spec .. ".")
    end
    if ns.UpdateGuide then ns.UpdateGuide() end
end

-- The next pick { node, name, rank, max }, its number in the build, and your unspent points (nil: unknown).
function ns.TalentNext()
    local b = ns.TalentBuild()
    if not b then return nil end
    local ranks, unspent = live(b)
    local lvlPick = UnitLevel("player") - 9
    if ranks then
        for i, p in ipairs(b.picks) do
            local r = ranks[p[2]]
            -- a talent we can't find in your tree: count it as taken when your level is past it
            if r == false then if i > lvlPick then return p, i, unspent end
            -- a pick for a rank your tree doesn't have counts as taken (else the guide waited on it for good)
            elseif r < math.min(p[3], maxOf[p[2]] or p[3]) then return p, i, unspent end
        end
        return nil, #b.picks + 1, unspent -- the build is done
    end
    local i = lvlPick
    return b.picks[i], i, nil
end

local function pickText(p)
    local max = maxOf[p[2]] or p[4] -- your tree's ranks over the build's
    return ("%s%s"):format(p[2], max > 1 and (" (%d/%d)"):format(math.min(p[3], max), max) or "")
end

-- The guide card's line: only while a point is waiting (and the client says so).
function ns.TalentLine()
    local p, _, unspent = ns.TalentNext()
    if not (p and unspent and unspent > 0) then return nil end
    return ("|cff9ab4ffTalent point:|r %s"):format(pickText(p))
end

function ns.TalentList()
    local b = ns.TalentBuild()
    if not b then print("SoI: no talent build for your class yet."); return end
    local _, why = ns.TalentBuild()
    print(("SoI: %s leveling talents (%s), from %s (%s)"):format(b.spec, why, b.source, b.url))
    local _, at = ns.TalentNext()
    local i = 1
    while b.picks[i] do -- runs of the same talent on one line: "10-14  Improved Corruption x5"
        local j = i
        while b.picks[j + 1] and b.picks[j + 1][2] == b.picks[i][2] do j = j + 1 end
        local lv = i == j and tostring(9 + i) or ("%d-%d"):format(9 + i, 9 + j)
        local mark = at and at >= i and at <= j and " |cffa66bff<- next|r" or ""
        print(("  %s  %s%s%s"):format(lv, b.picks[i][2], j > i and (" x" .. (j - i + 1)) or "", mark))
        i = j + 1
    end
end

-- The build's talents still to take, by node id in your tree: { level = the level the build takes its next rank, next =
-- true for the very next pick }, and your unspent points; nil when the client can't tell.
function ns.TalentMarks()
    local b = ns.TalentBuild()
    if not b then return nil end
    local config, tree = configTree(b.tree)
    local ranks, unspent = live(b)
    if not (config and ranks) then return nil end
    local names, marks, first = liveNames(config, tree), {}, true
    for i, p in ipairs(b.picks) do
        local r = ranks[p[2]]
        if r ~= false and r < math.min(p[3], maxOf[p[2]] or p[3]) then
            local node = names[p[2]] or (p[1] ~= 0 and p[1]) or nil
            if node and not marks[node] then marks[node] = { level = 9 + i, next = first } end
            first = false
        end
    end
    return marks, unspent
end

-- Marks on the game's talent window (Forever: PlayerSpellsFrame.TalentsFrame), after Polestar's Talents/Overlay.lua
-- (GPL-3.0): a violet ring on the next pick while a point is unspent, and on every talent the build still takes, the
-- level it takes the next rank at; a line in the talent's tooltip. Post-hooks only; nothing redraws in combat.
local overlay, rings, attached, hooked = {}, {}, false, {}
local function tip(self) -- a line in the talent's tooltip
    local marks = ns.TalentMarks()
    local mk = marks and self.GetNodeID and marks[self:GetNodeID()]
    if mk and GameTooltip:GetOwner() == self then
        GameTooltip:AddLine(("Trailblazer: your build takes this at level %d%s"):format(mk.level, mk.next and " (next)" or ""), 0.65, 0.42, 1, true)
        GameTooltip:Show()
    end
end
local function talentFrame() return PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame end
local function ring(button)
    local m = rings[button]
    if m then return m end
    m = CreateFrame("Frame", nil, nil); m:SetParent(button)
    m:SetPoint("TOPLEFT", -4, 4); m:SetPoint("BOTTOMRIGHT", 4, -4); m:SetFrameLevel(button:GetFrameLevel() + 5)
    m.edges = {}
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = m:CreateTexture(nil, "OVERLAY"); t:SetColorTexture(0.651, 0.420, 1, 1)
        t:SetPoint(e[1]); t:SetPoint(e[2]); if e[3] then t:SetHeight(2) else t:SetWidth(2) end
        m.edges[#m.edges + 1] = t
    end
    m.badge = CreateFrame("Frame", nil, m); m.badge:SetSize(22, 13); m.badge:SetPoint("TOPRIGHT", 3, 3)
    m.badge.bg = m.badge:CreateTexture(nil, "BACKGROUND"); m.badge.bg:SetAllPoints(); m.badge.bg:SetColorTexture(0.05, 0.03, 0.09, 0.9)
    m.badge.t = ns.Text(m.badge, 8); m.badge.t:SetPoint("CENTER")
    rings[button] = m
    return m
end
function overlay.Draw()
    local tf = talentFrame()
    if not tf then return end
    local marks, unspent
    if not InCombatLockdown() and tf:IsShown() and not (tf.IsInspecting and tf:IsInspecting()) then marks, unspent = ns.TalentMarks() end
    local seen = {}
    if marks and tf.EnumerateAllTalentButtons then
        for button in tf:EnumerateAllTalentButtons() do
            if not hooked[button] and button.HookScript then hooked[button] = true; button:HookScript("OnEnter", tip) end
            local mk = button.GetNodeID and marks[button:GetNodeID()]
            if mk then
                local m = ring(button)
                for _, t in ipairs(m.edges) do t:SetShown(mk.next and (unspent or 0) > 0) end
                m.badge.t:SetText(tostring(mk.level)); m.badge.t:SetTextColor(unpack(mk.next and ns.C.accent or ns.C.txt))
                m:Show(); seen[m] = true
            end
        end
    end
    for _, m in pairs(rings) do if not seen[m] then m:Hide() end end
end
local function attach()
    local tf = talentFrame()
    if attached or not tf then return end
    attached = true
    tf:HookScript("OnShow", function() C_Timer.After(0, overlay.Draw) end)
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("TalentFrameBase.ButtonsUpdated", function() C_Timer.After(0, overlay.Draw) end, overlay)
    end
    overlay.Draw()
end
ns.TalentOverlay = overlay

local f = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LEVEL_UP", "TRAIT_CONFIG_UPDATED", "CHARACTER_POINTS_CHANGED", "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED" }) do f:RegisterEvent(e) end
f:SetScript("OnEvent", function(_, event, level)
    if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" then return attach() end
    if event == "TRAIT_CONFIG_UPDATED" then byNameConfig = nil end -- a respec or a reset: names read afresh
    if attached then C_Timer.After(0, overlay.Draw) end
    if event == "PLAYER_REGEN_ENABLED" then return end
    if event == "PLAYER_LEVEL_UP" and (level or 0) >= 10 then
        C_Timer.After(1, function() -- the new point arrives with the level
            local p = ns.TalentNext()
            if p then print(("SoI: talent point: %s"):format(pickText(p))) end
        end)
    end
    if ns.UpdateGuide then ns.UpdateGuide() end
end)
