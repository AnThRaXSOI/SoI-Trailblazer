local _, ns = ...
-- /soi verify: our data against the live client, for what the planner can't see from here (Forever changed some
-- talent trees, and may have moved flight masters or redrawn maps). It prints a summary and saves everything to
-- SoIPathDB.verify, so after /reload the SavedVariables file carries it back to be fixed in the data.
-- Nothing to do by hand: it runs by itself, quietly, a little after login once per addon version and class, and flight
-- masters are compared whenever you open a flight map. /soi verify runs it again and prints the summary.

local OFF = 40 -- yards a flight master may sit from our copy before it counts as moved
local GLYPHS = { "check", "chevdown", "chevron", "class", "close", "dungeons", "events", "gear", "leveling", "overview", "party",
    "professions", "reputations", "search", "settings", "talents", "pill", "pillring", "knob", "info", "plus", "grip" } -- Media/ui (tools/make_glyphs.py)

local function db()
    SoIPathDB = SoIPathDB or {}
    SoIPathDB.verify = SoIPathDB.verify or {}
    return SoIPathDB.verify
end

local function world(map, x, y)
    local ok, cont, p = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and p then return cont, p.x, p.y end
end

-- Talents: every pick of every build for your class, by name in your live tree, and its max rank. The whole live tree
-- is saved too, so the builds can be rebuilt from it.
local function talents()
    local _, class = UnitClass("player")
    db().talents = db().talents or {}
    -- which talent calls this client has, saved even when the check stops early (it saved nothing before)
    local api = {}
    for name, fn in pairs({ GetTreeNodes = C_Traits and C_Traits.GetTreeNodes, GetConfigInfo = C_Traits and C_Traits.GetConfigInfo,
        GetSpellName = C_Spell and C_Spell.GetSpellName, GetSpellInfo = GetSpellInfo,
        GetCombatConfigIDForSpecGroup = C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup,
        GetActiveConfigID = C_ClassTalents and C_ClassTalents.GetActiveConfigID }) do api[name] = fn ~= nil end
    local function stop(msg) db().talents[class] = { problem = msg, api = api }; return { "talents: " .. msg } end
    if not ns.TalentLive then return stop("not loaded") end
    local tree, byName, nodes, fromClient = ns.TalentLive()
    if not tree then return stop("this client has no talent tree API") end
    local src = fromClient and "the game's" or "our stored"
    if #nodes == 0 then return stop(("tree %s (%s id) has no talents we can name"):format(tostring(tree), src)) end
    local maxOf, problems, seen = {}, {}, {}
    for _, n in ipairs(nodes) do maxOf[n.name] = n.max end
    for _, b in ipairs(ns.TalentBuilds()) do
        for _, p in ipairs(b.picks) do
            local key = b.spec .. ": " .. p[2]
            if not seen[key] then
                seen[key] = true
                if not byName[p[2]] then problems[#problems + 1] = key .. " is not in your tree"
                elseif maxOf[p[2]] and maxOf[p[2]] ~= p[4] then
                    problems[#problems + 1] = ("%s has %d ranks here, %d in the build"):format(key, maxOf[p[2]], p[4])
                end
            end
        end
    end
    db().talents[class] = { tree = tree, fromClient = fromClient, nodes = nodes, problems = problems, api = api }
    local out = { ("talents (%s, tree %s from %s data, %d talents): %s"):format(class, tostring(tree), fromClient and "the game's" or "our", #nodes, #problems == 0 and "all match" or (#problems .. " to fix")) }
    for _, p in ipairs(problems) do out[#out + 1] = "  " .. p end
    return out
end

-- Maps: every map id our data uses must be known to the client and placeable in the world.
local function maps()
    local used = {}
    for _, n in pairs(ns.NET and ns.NET.nodes or {}) do used[n[1]] = true end
    for _, l in ipairs(ns.NET and ns.NET.links or {}) do used[l[1][1]] = true; used[l[2][1]] = true end
    for _, i in pairs(ns.INNS or {}) do used[i[1]] = true end
    -- read from the packed text: unpacking every guide kept ~2.4 MB of steps in memory for the rest of the session
    for _, g in ipairs(ns.guides) do
        if g.steps then
            for _, s in ipairs(g.steps) do if s.map then used[s.map] = true end end
        elseif g.data then
            local text = "\n" .. g.data -- every line starts after a newline, the first too
            for map in text:gmatch("\n[act] %d+ (%d+) ") do used[tonumber(map)] = true end
            for map in text:gmatch("\n[gb] (%d+) ") do used[tonumber(map)] = true end
        end
    end
    local bad, n = {}, 0
    for map in pairs(used) do
        n = n + 1
        if not C_Map.GetMapInfo(map) then bad[#bad + 1] = map .. " unknown"
        elseif not world(map, 0.5, 0.5) then bad[#bad + 1] = map .. " can't be placed" end
    end
    table.sort(bad)
    db().maps = bad
    return { ("maps (%d used): %s"):format(n, #bad == 0 and "all fine" or table.concat(bad, ", ")) }
end

-- Icons: SetTexture says false when the file isn't there (a partial install, or the game not restarted).
local function icons()
    local f = CreateFrame("Frame")
    local t, bad = f:CreateTexture(), {}
    for _, name in ipairs(GLYPHS) do
        if t:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\ui\\" .. name) == false then bad[#bad + 1] = name end
    end
    db().icons = bad
    return { ("icons: %s"):format(#bad == 0 and "all load" or ("missing " .. table.concat(bad, ", ") .. " (restart the game)")) }
end

-- Flight masters, checked when a flight map opens: one the client lists that we don't have, or at another place.
local function taxiSummary()
    local t, missing, moved, n = db().taxi or {}, 0, 0, 0
    for _, r in pairs(t) do
        n = n + 1
        if r.missing then missing = missing + 1 elseif r.off then moved = moved + 1 end
    end
    if n == 0 then return { "flight masters: open a flight map to check them (each continent once)" } end
    local out = { ("flight masters (%d seen on flight maps): %s"):format(n,
        missing + moved == 0 and "all match" or ("%d missing, %d moved"):format(missing, moved)) }
    for id, r in pairs(t) do
        if r.missing then out[#out + 1] = ("  %s [%d] is not in our data"):format(r.name, id)
        elseif r.off then out[#out + 1] = ("  %s [%d] is %s from our copy"):format(r.name, id,
            r.off < 0 and "on another continent" or (r.off .. " yd")) end
    end
    return out
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("TAXIMAP_OPENED")
ev:SetScript("OnEvent", function()
    local taxiMap = GetTaxiMapID and GetTaxiMapID()
    local list = taxiMap and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and C_TaxiMap.GetAllTaxiNodes(taxiMap)
    local ours = ns.NET and ns.NET.nodes or {}
    db().taxi = db().taxi or {}
    for _, node in ipairs(list or {}) do
        local id, pos = node.nodeID, node.position
        local cont, x, y
        if pos then cont, x, y = world(taxiMap, pos.x, pos.y) end
        if id and cont and not (node.name or ""):find("^zzOLD") then -- zzOLD: nodes Blizzard retired, not ours to add
            local o = ours[id]
            local r = { name = node.name, cont = cont, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
            if not o then r.missing = true
            else
                local oc, ox, oy = world(o[1], o[2] / 100, o[3] / 100)
                local off = oc == cont and math.sqrt((ox - x) ^ 2 + (oy - y) ^ 2)
                if not off then r.off = -1 elseif off > OFF then r.off = math.floor(off + 0.5) end
            end
            db().taxi[id] = r
        end
    end
end)

function ns.Verify(quiet)
    local print = quiet and function() end or print
    local _, class = UnitClass("player")
    local v, meta = db(), C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    v.when, v.class = date and date("%Y-%m-%d %H:%M") or nil, class
    v.version = meta and meta("SoI_Path", "Version")
    print("SoI: checking our data against the game...")
    for _, part in ipairs({ talents, maps, icons, taxiSummary }) do
        local ok, lines = pcall(part)
        for _, line in ipairs(ok and lines or { "error: " .. tostring(lines) }) do print("  " .. line) end
    end
    print("SoI: saved. /reload, then send WTF\\Account\\<account>\\SavedVariables\\SoI_Path.lua.")
end

local auto = CreateFrame("Frame")
auto:RegisterEvent("PLAYER_LOGIN")
auto:SetScript("OnEvent", function()
    C_Timer.After(15, function() -- talents and maps are loaded by then
        local _, class = UnitClass("player")
        local meta, v = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata, db()
        local ver = meta and meta("SoI_Path", "Version")
        if v.version ~= ver or not (v.talents and v.talents[class]) then ns.Verify(true) end
    end)
end)
