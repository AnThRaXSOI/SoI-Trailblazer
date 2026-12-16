local _, ns = ...
-- Party sync: each member's level, route step, and quest states for chain checks.
-- Wire format (tab separated): S lvl step guideName | Q id,id,... (ask) | A id=state,... (answer) | H (hello)
local PREFIX = "SoIPath"
ns.party = {} -- [name] = { lvl, step, guide, race, class, q = {[id]=0/1/2}, seen = time }
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)

local function send(msg)
    if IsInGroup() then C_ChatInfo.SendAddonMessage(PREFIX, msg, IsInRaid() and "RAID" or "PARTY") end
end

local function short(name) return (name or ""):match("^[^-]+") end

local lastStatus
function ns.SendStatus(onlyIfChanged) -- onlyIfChanged: skip when level and step are what the party already has
    local raceBit, classBit = ns.Me()
    local g = ns.LevelingGuide()
    local msg = table.concat({ "S", UnitLevel("player"), g and ns.GuideStep(g) or 0, raceBit, classBit, g and g.id or "" }, "\t") -- the route's id (race and mode): steps compare only on the same route
    if onlyIfChanged and msg == lastStatus then return end
    lastStatus = msg
    send(msg)
end

-- Ask the party about many quests; split under the 255-byte message limit. A quest is asked at most once per ASK_EVERY
-- seconds: the answers redraw the hub, the hub asks on redraw, and two players on the Class quests page sent each
-- other questions and answers without end.
local ASK_EVERY, asked = 30, {}
function ns.AskQuests(ids)
    local chunk, now = {}, GetTime()
    local function flush() if #chunk > 0 then send("Q\t" .. table.concat(chunk, ",")); chunk = {} end end
    for _, id in ipairs(ids) do
        if not asked[id] or now - asked[id] >= ASK_EVERY then
            asked[id] = now
            chunk[#chunk + 1] = id
            if #chunk >= 30 then flush() end
        end
    end
    flush()
end
function ns.AskAgain() asked = {} end -- the group changed: new members haven't been asked

local function answer(ids)
    local out = {}
    local function flush() if #out > 0 then send("A\t" .. table.concat(out, ",")); out = {} end end
    for id in ids:gmatch("%d+") do
        out[#out + 1] = id .. "=" .. ns.MyState(tonumber(id))
        if #out >= 25 then flush() end
    end
    flush()
end

-- Bursts collapse: each kind of follow-up runs once, `wait` seconds after the first of a burst.
local pendingSoon = {}
local function soon(key, wait, fn)
    if pendingSoon[key] then return end
    pendingSoon[key] = true
    C_Timer.After(wait, function() pendingSoon[key] = nil; fn() end)
end

function ns.HandleMessage(msg, sender)
    sender = short(sender)
    if sender == UnitName("player") then return end
    local kind, a, b, c, d, e = strsplit("\t", msg)
    local p = ns.party[sender] or { q = {} }
    ns.party[sender] = p
    p.seen = GetTime()
    if kind == "H" then soon("status", 1, function() ns.SendStatus() end) -- one answer per burst of hellos
    elseif kind == "S" then p.lvl, p.step, p.race, p.class, p.guide = tonumber(a), tonumber(b), tonumber(c), tonumber(d), e
    elseif kind == "Q" then answer(a or "")
    elseif kind == "A" then
        for id, st in (a or ""):gmatch("(%d+)=(%d)") do p.q[tonumber(id)] = tonumber(st) end
    end
    soon("redraw", 0.2, function() -- one redraw per burst of messages
        if ns.UpdateHub then ns.UpdateHub() end
        if ns.UpdateGuide then ns.UpdateGuide() end
    end)
end

-- Members currently in the group who run the addon (plus you first).
local function myStep() local g = ns.LevelingGuide(); return g and ns.GuideStep(g) or 0 end
ns.MyLevelingStep = myStep

function ns.Members()
    local list = {}
    local raceBit, classBit = ns.Me()
    list[1] = { name = UnitName("player"), me = true, lvl = UnitLevel("player"), step = myStep(), race = raceBit, class = classBit,
        state = ns.MyState }
    for i = 1, GetNumGroupMembers() - (IsInRaid() and 0 or 1) do
        local unit = IsInRaid() and ("raid" .. i) or ("party" .. i)
        local name = UnitName(unit)
        if name and name ~= list[1].name then
            local p = ns.party[name]
            list[#list + 1] = { name = name, addon = p ~= nil, lvl = p and p.lvl or UnitLevel(unit), step = p and p.step, guide = p and p.guide,
                race = p and p.race or 0, class = p and p.class or 0,
                state = function(id) return p and p.q[id] end }
        end
    end
    return list
end

function ns.PartySummary()
    if not IsInGroup() then return "" end
    local me, behind, missing = myStep(), {}, 0
    local mine, myLvl = ns.LevelingGuide() and ns.LevelingGuide().id, UnitLevel("player")
    for _, m in ipairs(ns.Members()) do
        if not m.me then
            if not m.addon then missing = missing + 1
            elseif m.guide == mine and m.step and m.step < me then behind[#behind + 1] = ("%s is %d steps behind"):format(m.name, me - m.step)
            elseif m.guide ~= mine and m.lvl and m.lvl < myLvl then -- another race's or mode's route: steps don't compare
                behind[#behind + 1] = ("%s is %d level%s behind"):format(m.name, myLvl - m.lvl, myLvl - m.lvl == 1 and "" or "s")
            end
        end
    end
    local s = #behind > 0 and table.concat(behind, ", ") or "Party in sync"
    if missing > 0 then s = s .. (" · %d without the addon"):format(missing) end
    return s
end

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:SetScript("OnEvent", function(_, event, prefix, msg, _, sender)
    if event == "CHAT_MSG_ADDON" then
        if prefix == PREFIX then ns.HandleMessage(msg, sender) end
    else -- the roster changes in bursts (a raid forming): one hello a second at most
        soon("roster", 1, function()
            if not IsInGroup() then return end
            ns.AskAgain() -- someone joined or left: ask afresh
            send("H"); ns.SendStatus()
        end)
    end
end)

local pending = false
ns.OnChange(function() -- step changes reach the party; bursts collapse into one send 1s later
    if pending then return end
    pending = true
    C_Timer.After(1, function() pending = false; ns.SendStatus(true) end)
end)
