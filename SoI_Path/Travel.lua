local _, ns = ...
-- Getting there, like Zygor's / Polestar's travel: when the step is far away (a picked zone or section, a profession
-- trainer in another city), the quickest way from where you stand over the travel network (Data/Network.lua: flight
-- masters and the real flights between them, boats, zeppelins, the tram, portals) plus walking and your hearthstone
-- (Data/Inns.lua). Only the next leg is shown ("Go to the flight master at X, then fly to Y", "Fly to Y", "Take the
-- boat to Z (wait here)", "Hearth to Inn"), worked out again each second, so it follows you.
-- Between zones you walk through their crossings (passes, roads, gates: Polestar's, from Carbonite), and the arrow
-- leads to the next one. shortcut: straight-line walking inside a zone (no terrain); a boat ride isn't locked in.
local RUN, MOUNT, FLY = 7.0, 11.2, 32.0
local BOARD = 30        -- seconds to talk to a flight master, take off and land
local AT = 30           -- yards: standing at a flight master / dock
local CORRIDOR = 40     -- yards either side of a crossing's line that count as inside it (a gate, a pass, a tunnel)
local MIN_SAVE = 60     -- seconds a flight must save over not flying
local HEARTH_TRIP, HEARTH_SAVE, CAST = 180, 120, 10 -- hearth on a 3+ min trip when it saves 2+ min (Polestar's rule)
local HEARTHSTONE = 6948

local function world(map, x, y)
    if not (map and x and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local cont, p = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x / 100, y / 100))
    if cont and p then return { cont, p.x, p.y } end
end
local function dist(a, b) return math.sqrt((a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2) end
local function speed() return UnitLevel("player") >= 40 and MOUNT or RUN end

-- The network for your faction and race, built once: points { w, map, x, y, name, node = taxi id }, flights[id][id] =
-- yards, links[point] = { { to, secs, kind } }.
local net
local function network()
    if net and net.fac == ns.Faction() then return net end
    local N = ns.NET
    if not N then return nil end
    local fac, race = ns.Faction() == "A" and 1 or 2, select(2, UnitRace("player"))
    net = { fac = ns.Faction(), points = {}, byNode = {}, flights = {}, links = {}, cross = {} }
    local function add(map, x, y, name, node)
        local w = world(map, x, y)
        if not w then return nil end
        local p = { w = w, map = map, x = x, y = y, name = name, node = node, zone = map }
        net.points[#net.points + 1] = p
        return p
    end
    for id, n in pairs(N.nodes) do
        if n[4] == 3 or n[4] == fac then net.byNode[id] = add(n[1], n[2], n[3], n[5], id) end
    end
    for i = 1, #N.flights, 3 do
        local a, b = N.flights[i], N.flights[i + 1]
        if net.byNode[a] and net.byNode[b] then net.flights[a] = net.flights[a] or {}; net.flights[a][b] = N.flights[i + 2] end
    end
    for _, l in ipairs(N.links) do
        if (l[6] == 3 or l[6] == fac) and (not l[7] or race == l[7]) then
            local a = add(l[1][1], l[1][2], l[1][3], l[1][4])
            local b = add(l[2][1], l[2][2], l[2][3], l[2][4])
            if a and b then
                -- timed ones (l[11] id): ride = secs - loop/2; from b it leaves ride a->b + wait at b after leaving a
                local loop, rideA = l[8], l[8] and l[3] - l[8] / 2
                net.links[a] = { { b, l[3], l[5], loop, id = l[11], from = a, ride = rideA, offset = 0, docked = l[9] } }
                if l[4] then
                    net.links[b] = { { a, l[4], l[5], loop, id = l[11], from = b, ride = loop and l[4] - loop / 2,
                        offset = loop and rideA + l[10], docked = l[10] } }
                end
            end
        end
    end
    for _, c in ipairs(N.crossings or {}) do -- a pass, road, gate or tunnel between two zones
        local a, b = add(c[1][1], c[1][2], c[1][3]), add(c[2][1], c[2][2], c[2][3])
        if a and b then
            net.cross[a] = net.cross[a] or {}; table.insert(net.cross[a], b)
            if not c[3] then net.cross[b] = net.cross[b] or {}; table.insert(net.cross[b], a) end
        end
    end
    return net
end

-- Walking between zones: zones in NET.walkZones reach each other only through a crossing or an open border, so the
-- arrow leads to the pass instead of into the mountains. Any other map (a city's sub-map, a cave) is looked up by
-- its parent zone; an unknown one walks straight.
local walkZone, openBorder
local function zoneOf(map)
    if not walkZone then
        walkZone, openBorder = {}, {}
        for _, z in ipairs(ns.NET.walkZones or {}) do walkZone[z] = true end
        local o = ns.NET.open or {}
        for i = 1, #o, 3 do
            openBorder[o[i] .. ":" .. o[i + 1]] = true
            if o[i + 2] == 0 then openBorder[o[i + 1] .. ":" .. o[i]] = true end
        end
    end
    for _ = 1, 4 do
        if not map or walkZone[map] then return map end
        local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
        map = info and info.parentMapID
    end
end
local function walkable(a, b)
    return a == b or not walkZone[a] or not walkZone[b] or openBorder[a .. ":" .. b] or false
end
local function zoneName(map)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or "the next zone"
end

-- Flight paths you have: those the flight map showed (by node id), the one the game just announced, your race's
-- capital (every character starts with it), and the flight masters your leveling route had you pick up before your
-- step (by name, for anyone who hasn't opened a flight map since; also older saves, which kept names).
local START_NODE = { Scourge = 11, Orc = 23, Troll = 23, Tauren = 22, Human = 2, Dwarf = 6, Gnome = 6, NightElf = 27 }
local routeKnown, routeKey
local function knownName(name)
    local c = ns.Char()
    if c and c.taxi and c.taxi[name] then return true end
    local g = ns.RouteFor and ns.RouteFor(ns.Mode())
    if not g then return false end
    local upto = ns.GuideStep(g)
    if routeKey ~= g.id .. ":" .. upto then
        routeKnown, routeKey = {}, g.id .. ":" .. upto
        for j = 1, math.min(upto - 1, #g.steps) do
            local t = g.steps[j].text
            local n = t and (t:match("^Get the flight path: (.-),") or t:match("^Fly to (.-) %("))
            if n then routeKnown[n] = true end
        end
    end
    return routeKnown[name] or false
end
ns.TravelKnownName = knownName

-- The flight master's name at a node (Data/Travel_*.lua, by position), for the name-based checks above.
local npcAt = {}
local function npcName(p)
    if npcAt[p.node] == nil then
        npcAt[p.node] = false
        local list = ns.TRAVEL and ns.TRAVEL[ns.Faction()]
        for _, f in ipairs(list and list.flights or {}) do
            local w = world(f[3], f[4], f[5])
            if w and w[1] == p.w[1] and dist(w, p.w) < 150 then npcAt[p.node] = f[1] end
        end
    end
    return npcAt[p.node] or nil
end

local function known(p)
    local c = ns.Char()
    if c and c.taxiNode and c.taxiNode[p.node] then return true end
    if START_NODE[select(2, UnitRace("player"))] == p.node then return true end
    local n = npcName(p)
    return n ~= nil and knownName(n)
end
function ns.TravelReset() net, npcAt = nil, {}; if ns.TravelReplan then ns.TravelReplan() end end -- rebuild the network (tests swap the map stub)
function ns.TravelKnown(node) local n = network(); return n and n.byNode[node] and known(n.byNode[node]) or false end

-- Your hearthstone's inn when the stone is in your bags and off cooldown: point, name.
local function hearthInn()
    if ns.ItemCount(HEARTHSTONE) == 0 then return nil end
    local cd = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    local start, dur
    if cd then start, dur = cd(HEARTHSTONE) end -- not "cd and cd()": that keeps only the first return
    if start and start > 0 and start + (dur or 0) > GetTime() then return nil end
    local name = GetBindLocation and GetBindLocation()
    local inn = name and ns.INNS and ns.INNS[name]
    local w = inn and world(inn[1], inn[2], inn[3])
    return w and { w = w, map = inn[1], x = inn[2], y = inn[3], name = name, zone = inn[1] }, name
end

-- Departures: when a boat, zeppelin, airship or the tram leaves, learned by riding one (the loop's place depends on
-- the server's uptime, which no API gives). Last seen at its dock, then at the other dock a ride later dates that
-- departure; the loop's length gives every one after, from either end. Saved per realm for all your characters, and
-- trusted for SEEN_FOR (a server restart resets the loops), like Polestar's sightings.
-- shortcut: dated by the last second within DOCK yards (a few seconds late); Polestar fits the whole track instead.
local DOCK, SEEN_FOR = 40, 6 * 3600
local function serverNow() local t = GetServerTime and GetServerTime(); return type(t) == "number" and t or nil end
local pruned
local function departures()
    SoIPathDB = SoIPathDB or {}
    local realm = GetRealmName and GetRealmName()
    realm = type(realm) == "string" and realm or "?"
    SoIPathDB.departs = SoIPathDB.departs or {}
    SoIPathDB.departs[realm] = SoIPathDB.departs[realm] or {}
    local list = SoIPathDB.departs[realm]
    if not pruned then -- once a session: sightings past trusting (SEEN_FOR) are never read again; don't keep them
        pruned = true
        local now = serverNow()
        for id, d in pairs(list) do if now and type(d) == "table" and d.seen and now - d.seen > SEEN_FOR then list[id] = nil end end
    end
    return list
end
-- How long a sighting is trusted: an hour on the data's loop length (a few seconds off a loop adds up), 6 hours once
-- two sightings have measured the real loop on this realm.
local function trustFor(d) return d.loop and SEEN_FOR or 3600 end
-- Seconds from server time `at` until edge e leaves its dock, or nil while untimed.
ns.TravelTimed = true
local function nextDeparture(e, at)
    if not ns.TravelTimed then return nil end
    local now, d = serverNow(), e.id and departures()[e.id]
    if not (now and d and at and now - d.seen <= trustFor(d)) then return nil end
    local loop = d.loop or e[4]
    local offset = e.offset * loop / e[4] -- the other end's wait scales with the measured loop
    return (d.epoch + offset - at) % loop
end

-- Sharing sightings, like ForeverTransport: every Trailblazer user in your party, raid, guild or the addon's hidden
-- channel gets each new sighting, and asks for them at login. Server time is the realm's, so a sighting is the same
-- for everyone. Off in Settings ("Share boat and zeppelin times").
local SHARE, CHANNEL = "SoIPathT", "SoITrailblazer"
C_ChatInfo.RegisterAddonMessagePrefix(SHARE)
function ns.ShareTravelOn() local c = ns.Char(); return not (c and c.shareTravel == false) end
local function channelIndex()
    local id = GetChannelName and GetChannelName(CHANNEL)
    return type(id) == "number" and id > 0 and id or nil
end
local function joinChannel()
    if not ns.ShareTravelOn() or channelIndex() or not JoinTemporaryChannel then return end
    pcall(JoinTemporaryChannel, CHANNEL)
    -- keep it out of the chat windows: it only carries addon messages
    if ChatFrame_RemoveChannel then for i = 1, (NUM_CHAT_WINDOWS or 10) do local cf = _G["ChatFrame" .. i]; if cf then pcall(ChatFrame_RemoveChannel, cf, CHANNEL) end end end
end
local function broadcast(msg)
    if not ns.ShareTravelOn() then return end
    if IsInGroup() then C_ChatInfo.SendAddonMessage(SHARE, msg, IsInRaid() and "RAID" or "PARTY") end
    if IsInGuild and IsInGuild() then C_ChatInfo.SendAddonMessage(SHARE, msg, "GUILD") end
    local ch = channelIndex()
    if ch then C_ChatInfo.SendAddonMessage(SHARE, msg, "CHANNEL", ch) end
end
local function sightingMsg(id, d)
    return table.concat({ "D", id, math.floor(d.epoch), math.floor(d.seen), d.loop and ("%.1f"):format(d.loop) or "" }, "\t")
end
-- Keep a sighting if it's newer than ours and believable (not from the future, not stale, a sane loop).
-- Only boats and zeppelins we know: the channel is open to anyone, and any id taken became a saved entry for good.
local known_ids
local function validId(id)
    if not known_ids then
        known_ids = {}
        for _, l in ipairs(ns.NET and ns.NET.links or {}) do if l[11] then known_ids[l[11]] = true end end
    end
    return known_ids[id] == true
end
local function take(id, epoch, seen, loop)
    local now = serverNow()
    if not validId(id) then return false end
    if not (now and epoch and seen) or seen > now + 60 or now - seen > SEEN_FOR or (loop and (loop < 60 or loop > 3600)) then return false end
    local mine = departures()[id]
    if mine and mine.seen >= seen then return false end
    departures()[id] = { epoch = epoch, seen = seen, loop = loop or (mine and mine.loop), shared = true }
    return true
end
ns.TravelTake = take
local lastAnswer = 0
function ns.HandleTravelMessage(msg)
    local kind, id, a, b, c = strsplit("\t", msg or "")
    if kind == "D" and id then take(id, tonumber(a), tonumber(b), tonumber(c))
    elseif kind == "R" then -- someone asked: send ours, once a minute at most, a moment later so not everyone answers at once
        local now = serverNow()
        if not now or now - lastAnswer < 60 then return end
        lastAnswer = now
        C_Timer.After(math.random(2, 8), function()
            for sid, d in pairs(departures()) do
                if now - d.seen <= trustFor(d) then broadcast(sightingMsg(sid, d)) end
            end
        end)
    end
end
local share = CreateFrame("Frame")
share:RegisterEvent("CHAT_MSG_ADDON"); share:RegisterEvent("PLAYER_ENTERING_WORLD")
share:SetScript("OnEvent", function(_, event, prefix, msg)
    if event == "CHAT_MSG_ADDON" then
        if prefix == SHARE then ns.HandleTravelMessage(msg) end
    else
        share:UnregisterEvent("PLAYER_ENTERING_WORLD")
        C_Timer.After(10, function() joinChannel(); C_Timer.After(5, function() broadcast("R") end) end)
    end
end)

local atDock = {} -- [edge] = server time you were last at its dock
local function watch()
    local n, now = network(), serverNow()
    local px, py, pc = ns.PlayerWorld()
    if not (n and now and px) or (UnitOnTaxi and UnitOnTaxi("player")) then return end
    local here = { pc, px, py }
    for _, list in pairs(n.links) do
        for _, e in ipairs(list) do
            if e.id then
                local from, to = e.from.w, e[1].w
                if from[1] == pc and dist(from, here) <= DOCK then atDock[e] = now
                elseif to[1] == pc and dist(to, here) <= DOCK and atDock[e] then
                    local took = now - atDock[e]
                    if took >= e.ride * 0.6 and took <= e.ride + 60 then -- the ride, not a hearth or a portal
                        local old, epoch = departures()[e.id], atDock[e] - e.offset
                        local d = { epoch = epoch, seen = now, loop = old and old.loop }
                        -- two of your own sightings a whole number of loops apart measure the real loop length
                        if old and not old.shared and now - old.seen <= SEEN_FOR then
                            local n_ = math.floor((epoch - old.epoch) / e[4] + 0.5)
                            local per = n_ >= 1 and (epoch - old.epoch) / n_
                            if per and math.abs(per - e[4]) <= e[4] * 0.1 then d.loop = per end
                        end
                        departures()[e.id] = d
                        broadcast(sightingMsg(e.id, d))
                    end
                    atDock[e] = nil
                end
            end
        end
    end
end
ns.TravelWatch = watch
C_Timer.NewTicker(1, watch)

-- Dijkstra from s to t over the network. opt: noFlight, maybe (count every flight master as known), inn (hearth point),
-- free (walk straight between any two zones: asked again with it when the crossings give no way through).
-- Returns seconds and the path as { { point, how } } (how: "walk", "cross", "fly", "hearth", or the link's kind).
local function solve(s, t, opt)
    local n = network()
    zoneOf() -- loads the walking zones
    local pts = { s, t }
    for _, p in ipairs(n.points) do -- only the continents you're on and going to
        if p.w[1] == s.w[1] or p.w[1] == t.w[1] then pts[#pts + 1] = p end
    end
    if opt.inn then pts[#pts + 1] = opt.inn end
    local d, prev, done = { [s] = 0 }, {}, {}
    local now = serverNow()
    local sp = speed()
    local u, du
    -- made once per search (a new closure per visited point was most of this function's garbage)
    local function relax(v, secs, how, edge)
        if not done[v] and (not d[v] or du + secs < d[v]) then d[v], prev[v] = du + secs, { u, how, edge } end
    end
    while true do
        u, du = nil, nil
        for _, p in ipairs(pts) do if not done[p] and d[p] and (not du or d[p] < du) then u, du = p, d[p] end end
        if not u or u == t then break end
        done[u] = true
        for _, v in ipairs(pts) do
            if v ~= u and v.w[1] == u.w[1] and v ~= opt.inn and (opt.free or walkable(u.zone, v.zone)) then
                relax(v, dist(u.w, v.w) / sp + (v.node and not u.node and BOARD or 0), "walk")
            end
        end
        for _, v in ipairs(n.cross[u] or {}) do relax(v, dist(u.w, v.w) / sp, "cross") end
        if u == s then -- partway through a crossing: on to its far end. Your map can still be the zone behind you there
            -- (just past Orgrimmar's gate it says Orgrimmar), which sent the arrow back to the near end. Partway = past
            -- the near end along the line between the ends, and within CORRIDOR yards of it.
            -- shortcut: a straight corridor; a crossing that bends sharply could miss, then it walks to the near end as before
            for _, a in ipairs(pts) do
                for _, b in ipairs(n.cross[a] or {}) do
                    if a.w[1] == s.w[1] and b.w[1] == s.w[1] then
                        local dx, dy = b.w[2] - a.w[2], b.w[3] - a.w[3]
                        local len2 = dx * dx + dy * dy
                        local t = len2 > 0 and ((s.w[2] - a.w[2]) * dx + (s.w[3] - a.w[3]) * dy) / len2 or 0
                        local off = math.abs((s.w[2] - a.w[2]) * dy - (s.w[3] - a.w[3]) * dx) / math.sqrt(math.max(len2, 1))
                        if t > 0 and off <= CORRIDOR and dist(s.w, a.w) > AT then
                            if t < 1 then relax(b, dist(s.w, b.w) / sp, "cross")
                            elseif dist(s.w, b.w) <= 3 * CORRIDOR then relax(b, dist(s.w, b.w) / sp, "walk") end -- just past it
                        end
                    end
                end
            end
        end
        if u == s and opt.inn then relax(opt.inn, CAST, "hearth") end
        if u.node and not opt.noFlight and (opt.maybe or known(u)) then
            for to, yards in pairs(n.flights[u.node] or {}) do
                local v = n.byNode[to]
                if opt.maybe or known(v) then relax(v, yards / FLY, "fly") end
            end
        end
        for _, l in ipairs(n.links[u] or {}) do -- timed: the real wait from when you'd reach the dock
            local w = now and nextDeparture(l, now + du)
            relax(l[1], w and w + l.ride or l[2], l[3], l)
        end
    end
    if not d[t] then
        if opt.free then return math.huge, {} end
        opt.free = true
        return solve(s, t, opt)
    end
    local path, v = {}, t
    while prev[v] do table.insert(path, 1, { v, prev[v][2], prev[v][3] }); v = prev[v][1] end
    return d[t], path
end
local function uses(path, how) for _, e in ipairs(path) do if e[2] == how then return e end end end

-- The first thing to do along a path, as an arrow target and a line of text; nil when it's just walking there.
local function legOf(s, path)
    local first, second = path[1], path[2]
    if not first or (first[2] == "walk" and not second) then return nil end
    if first[2] == "hearth" then return { map = first[1].map, x = first[1].x, y = first[1].y, text = "Hearth to " .. first[1].name, hearth = true } end
    if first[2] == "cross" then return { map = first[1].map, x = first[1].x, y = first[1].y, text = "Go through to " .. zoneName(first[1].map) } end
    if first[2] ~= "walk" or not second then return nil end
    local at, here = first[1], dist(s.w, first[1].w) <= AT
    if second[2] == "cross" then -- the pass or road into the next zone, then through it
        local into = zoneName(second[1].map)
        if here then return { map = second[1].map, x = second[1].x, y = second[1].y, text = "Go through to " .. into } end
        return { map = at.map, x = at.x, y = at.y, text = "Walk to the way into " .. into }
    end
    if second[2] == "fly" then
        local last = second[1]
        for i = 3, #path do if path[i][2] == "fly" then last = path[i][1] else break end end
        if here then return { map = last.map, x = last.x, y = last.y, text = "Fly to " .. last.name, flyTo = last } end
        return { map = at.map, x = at.x, y = at.y, text = ("Go to the flight master at %s, then fly to %s"):format(at.name, last.name) }
    end
    if second[2] == "walk" then return nil end
    local to, kind = second[1], second[2]
    local ride = kind == "portal" and ("Take the portal to " .. to.name) or ("Take the %s to %s"):format(kind, to.name)
    local e, wait = second[3], ""
    local w = e and e[4] and nextDeparture(e, serverNow())
    local function clock(secs) secs = math.floor(secs); return ("%d:%02d"):format(math.floor(secs / 60), secs % 60) end
    if w then -- docked from `docked` seconds before it leaves
        wait = w <= (e.docked or 0) and (" (it's in, leaves in %s)"):format(clock(w)) or (" (next one leaves in %s)"):format(clock(w))
    elseif e and e[4] and here then
        wait = (" (wait here; one about every %d min)"):format(math.floor(e[4] / 60 + 0.5))
    end
    if here then return { map = at.map, x = at.x, y = at.y, text = ride .. wait } end
    return { map = at.map, x = at.x, y = at.y, text = ("Go to %s: %s%s"):format(at.name, ride:sub(1, 1):lower() .. ride:sub(2), wait) }
end

-- The next thing to do on the way to map/x/y, or nil when you just go there: { map, x, y, text }.
local flyingTo
local REUSE, plan = 20, {} -- yards you can move before the way there is worked out again; the last search
function ns.TravelReplan() plan = {} end -- a flight path learned, the network rebuilt: search again now
function ns.TravelLeg(map, x, y)
    if UnitOnTaxi and UnitOnTaxi("player") then
        return flyingTo and { map = flyingTo.map, x = flyingTo.x, y = flyingTo.y, text = "Flying to " .. flyingTo.name } or nil
    end
    flyingTo = nil
    local px, py, pc = ns.PlayerWorld()
    local tw = world(map, x, y)
    if not (px and tw and network()) then return nil end
    local s = { w = { pc, px, py }, zone = zoneOf(C_Map.GetBestMapForUnit("player")) }
    -- The way there only changes once you've moved, the target has, or a flight path or timetable is new: the search
    -- (several Dijkstras) is reused until you're REUSE yards on or 30 s have passed. The leg itself is worked out
    -- every time from the kept path, so "you're at the flight master" and a boat's countdown stay current.
    local c, now = plan, GetTime()
    -- what you know of the flight paths (by node, by name, the route's earlier ones, the continent's map seen): any
    -- change, a new search
    local ch, nNode, nName = ns.Char(), 0, 0
    for _ in pairs(ch and ch.taxiNode or {}) do nNode = nNode + 1 end
    for _ in pairs(ch and ch.taxi or {}) do nName = nName + 1 end
    local seen, route = ch and ch.taxiSeen and ch.taxiSeen[pc] or false, ns.RouteFor and ns.RouteFor(ns.Mode())
    local upto = route and ns.GuideStep(route) or 0
    local inn = hearthInn() -- nil while the stone cools down: the way there changes then too
    if inn and dist(s.w, inn.w) <= 200 then inn = nil end
    local innName = inn and inn.name or false -- compared by name: hearthInn builds a new table each call
    if not (c.map == map and c.x == x and c.y == y and c.pc == pc and (px - c.px) ^ 2 + (py - c.py) ^ 2 < REUSE * REUSE
            and now - c.at < 30 and c.nNode == nNode and c.nName == nName and c.seen == seen and c.upto == upto and c.innName == innName) then
        c.nNode, c.nName, c.seen, c.upto, c.innName = nNode, nName, seen, upto, innName
        local t = { w = tw, map = map, x = x, y = y, zone = zoneOf(map) }
        local secs, path = solve(s, t, { inn = inn })
        if uses(path, "hearth") then -- only when the trip is long and the stone saves enough
            local s2, p2 = solve(s, t, {})
            if s2 < HEARTH_TRIP or s2 - secs < HEARTH_SAVE then secs, path = s2, p2 end
        end
        if uses(path, "fly") then -- only when flying saves enough over the best way without it
            local s2, p2 = solve(s, t, { noFlight = true, inn = uses(path, "hearth") and inn or nil })
            if s2 <= secs + MIN_SAVE then secs, path = s2, p2 end
        end
        -- just walking: on a continent whose flight map you've never opened, say if a flight path you may not have
        -- would save time (Polestar's "maybe known"; stops once you've opened it and we know)
        local maybe
        local ch = ns.Char()
        if #path <= 1 and not legOf(s, path) and not (ch and ch.taxiSeen and ch.taxiSeen[pc]) then
            local s3, p3 = solve(s, t, { maybe = true })
            local unknown
            for _, e in ipairs(p3) do if e[2] == "fly" and not known(e[1]) then unknown = e[1]; break end end
            for _, e in ipairs(p3) do if e[1].node and not known(e[1]) and not unknown then unknown = e[1] end end
            if unknown and s3 + MIN_SAVE < secs then maybe = { map = map, x = x, y = y, text = "Faster if you have the flight path at " .. unknown.name } end
        end
        c.map, c.x, c.y, c.pc, c.px, c.py, c.at, c.path, c.maybe = map, x, y, pc, px, py, now, path, maybe
    end
    local leg = legOf(s, c.path)
    if leg and leg.flyTo then flyingTo = leg.flyTo end
    if leg or #c.path > 1 then return leg end
    return c.maybe
end

-- Learning flight paths: the flight map lists them all (node ids; reachable = known), and "New flight path
-- discovered!" names none, so it's the flight master you're standing at.
local ev = CreateFrame("Frame")
ev:RegisterEvent("TAXIMAP_OPENED")
ev:RegisterEvent("UI_INFO_MESSAGE")
ev:SetScript("OnEvent", function(_, event, a1, a2)
    local c, n = ns.Char(), network()
    if not (c and n) then return end
    c.taxiNode, c.taxiSeen = c.taxiNode or {}, c.taxiSeen or {}
    local msg = type(a2) == "string" and a2 or a1
    if event == "UI_INFO_MESSAGE" and not (ERR_NEWTAXIPATH and msg == ERR_NEWTAXIPATH) then return end
    ns.TravelReplan() -- flight paths learned: the way there may be new
    local px, py, pc = ns.PlayerWorld()
    if px then
        for id, p in pairs(n.byNode) do
            if p.w[1] == pc and dist(p.w, { pc, px, py }) < 60 then c.taxiNode[id] = true end
        end
        if event == "TAXIMAP_OPENED" then c.taxiSeen[pc] = true end
    end
    if event ~= "TAXIMAP_OPENED" then return end
    local taxiMap = GetTaxiMapID and GetTaxiMapID()
    local nodes = taxiMap and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and C_TaxiMap.GetAllTaxiNodes(taxiMap)
    local unreachable = Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable or 2
    for _, node in ipairs(nodes or {}) do
        if node.nodeID and node.state ~= unreachable then c.taxiNode[node.nodeID] = true end
    end
end)
