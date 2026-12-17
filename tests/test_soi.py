"""Load SoI_Path in .toc order with stubbed WoW APIs and check engine, chains, party and hub drawing."""
import lupa, pathlib, sys, re
root = pathlib.Path(sys.argv[1])
L = lupa.LuaRuntime(unpack_returned_tuples=True)
L.execute(r'''
unpack = table.unpack; loadstring = load
local mt = {}
mt.__index = function(t, k)
  if k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
  if k == "GetFrameLevel" then return function() return 1 end end
  if k == "GetEffectiveScale" then return function() return 1 end end
  if k == "GetTop" then return function() return 100 end end
  if k == "GetSize" then return function() return 1000, 700 end end
  if k == "GetStringWidth" or k == "GetStringHeight" then return function() return 40 end end
  -- the real client errors on a nil size (Hub.lua failed to load in game because of this)
  if k == "SetSize" then return function(_, w, h) assert(type(w) == "number" and type(h) == "number", "SetSize(x, y) needs two numbers") end end
  if k == "SetWidth" or k == "SetHeight" then return function(self, v) assert(type(v) == "number", k .. " needs a number"); rawset(self, k == "SetWidth" and "_w" or "_hgt", v) end end
  if k == "SetPoint" then return function(self, ...) rawset(self, "_pt", { ... }) end end
  if k == "SetScale" then return function(self, v) rawset(self, "_scale", v) end end
  if k == "GetText" then return function(self) return rawget(self, "_text") or "" end end
  if k == "IsShown" then return function(self) return rawget(self, "_shown") ~= false end end
  if k == "SetShown" then return function(self, v) rawset(self, "_shown", v) end end
  if k == "Hide" then return function(self) rawset(self, "_shown", false) end end
  if k == "Show" then return function(self) rawset(self, "_shown", true) end end
  if k == "SetText" then return function(self, v) rawset(self, "_text", v) end end
  if k == "CreateFontString" then return function() local t = setmetatable({}, mt); fonts[#fonts + 1] = t; return t end end
  if k == "IsMouseOver" then return function() return true end end
  if k == "SetAttribute" then return function(self, n, v) rawset(self, "_attr_" .. n, v) end end
  -- a test's click calls _OnMouseUp: like a real click, the button goes down first (rows act on what they were at press)
  if k == "SetScript" then return function(self, n, fn)
    if n == "OnMouseUp" and fn then
      rawset(self, "_OnMouseUp", function(f, btn, ...) local d = rawget(f, "_OnMouseDown"); if d then d(f, btn) end; return fn(f, btn, ...) end)
    else rawset(self, "_" .. n, fn) end
  end end
  return function() return setmetatable({}, mt) end
end
frames = {}
fonts = {}
function CreateFrame() local f = setmetatable({}, mt); frames[#frames + 1] = f; return f end
-- events, then whatever they queued with C_Timer.After (the addon batches refreshes), as the client would shortly after
function fire(e, ...)
  for _, f in ipairs(frames) do local h = rawget(f, "_OnEvent"); if h then h(f, e, ...) end end
  while #timers > 0 do table.remove(timers, 1)() end
end
SlashCmdList = {}
UIParent = setmetatable({}, mt); GameTooltip = setmetatable({}, mt); GameTooltip_Hide = function() end
UISpecialFrames = {}; tinsert = table.insert; STANDARD_TEXT_FONT = "font"
function CreateColor() return {} end
function strsplit(sep, s) local t = {} for p in (s .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = p end return table.unpack(t) end
sent = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(_, msg) sent[#sent + 1] = msg end }
timers = {}
C_Timer = { NewTicker = function() end, After = function(_, fn) timers[#timers + 1] = fn end }
state = { done = {}, log = {}, complete = {}, level = 1 }
C_QuestLog = {
  IsQuestFlaggedCompleted = function(id) return state.done[id] or false end,
  IsOnQuest = function(id) return state.log[id] or false end,
  IsComplete = function(id) return state.complete[id] or false end,
  GetTitleForQuestID = function() return nil end, GetNumQuestLogEntries = function() return 0 end,
  GetQuestObjectives = function(id) return state.obj[id] end,
}
state.obj = {}
mapPos = nil -- {x, y} 0-1 on whatever map is asked
worldMapID = 0
WorldMapFrame = setmetatable({ ScrollContainer = { Child = setmetatable({}, mt) }, GetMapID = function() return worldMapID end }, mt)
function hooksecurefunc() end
cvars = { minimapZoom = "0", minimapInsideZoom = "3", rotateMinimap = "0" }
function GetCVar(k) return cvars[k] end
Minimap = setmetatable({ GetZoom = function() return 0 end }, mt)
-- quest dialogs (auto accept / turn in): what the NPC offers, and what the addon clicked
npc = { gossipAvail = {}, gossipActive = {}, avail = {}, active = {}, questID = 0, completable = false, choices = 0 }
did = {}
C_GossipInfo = { GetAvailableQuests = function() return npc.gossipAvail end, GetActiveQuests = function() return npc.gossipActive end,
  SelectAvailableQuest = function(id) did[#did + 1] = "pick " .. id end, SelectActiveQuest = function(id) did[#did + 1] = "handin " .. id end }
function GetNumAvailableQuests() return #npc.avail end; function GetAvailableTitle(i) return npc.avail[i] end
function GetNumActiveQuests() return #npc.active end; function GetActiveTitle(i) return npc.active[i][1], npc.active[i][2] end
function SelectAvailableQuest(i) did[#did + 1] = "pick#" .. i end; function SelectActiveQuest(i) did[#did + 1] = "handin#" .. i end
function GetQuestID() return npc.questID end; function AcceptQuest() did[#did + 1] = "accept " .. npc.questID end
function IsQuestCompletable() return npc.completable end; function CompleteQuest() did[#did + 1] = "complete " .. npc.questID end
function GetNumQuestChoices() return npc.choices end; function GetQuestReward(i) did[#did + 1] = "reward " .. i end
shift = false; function IsShiftKeyDown() return shift end
ghost = false; function UnitIsGhost() return ghost end; function UnitIsDeadOrGhost() return ghost end
function GetCursorPosition() return 0, 0 end
combat = false; function InCombatLockdown() return combat end
usable = {}; local function itemSpell(id) return usable[id] end
-- items by link: { price, loc, class, sub, stats }; quest reward links; what's equipped per slot
items, equipped = {}, {}
npc.rewards = {}
function GetQuestItemLink(_, i) return npc.rewards[i] end
local function itemInfo(link) local it = items[link]; if it then return link, link, 2, 10, 1, "", "", 1, it.loc, 0, it.price end end
local function infoInstant(link) local it = items[link]; if it then return 1, "", "", it.loc, 0, it.class, it.sub end end
local function itemStats(link) return items[link] and items[link].stats or {} end
function GetInventoryItemLink(_, slot) return equipped[slot] end
-- as in Forever's client: the global item functions are gone (GetItemInfo, GetItemSpell...) or error inside it;
-- C_Item's work
function GetItemIcon() error("attempt to call a nil value") end; function GetItemInfoInstant() error("attempt to call a nil value") end
function GetItemCooldown() return 0, 0, 1 end
-- the player is placed on bestMap at mapPos (0-1); world positions come from GetWorldPosFromMapPos, as in the addon
bestMap = 1411
C_Map = { GetPlayerMapPosition = function() if mapPos then return { x = mapPos[1], y = mapPos[2], GetXY = function() return mapPos[1], mapPos[2] end } end end, GetMapInfo = function(m) return { name = "Map" .. m } end,
  SetUserWaypoint = function(p) lastPin = p end, CanSetUserWaypointOnMap = function() return true end,
  ClearUserWaypoint = function() end, GetBestMapForUnit = function() return bestMap end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }
UiMapPoint = { CreateFromCoordinates = function(m, x, y) return { m = m, x = x, y = y } end }
skills = {}
C_SkillInfo = { GetNumSkillLines = function() return #skills end, GetSkillLineInfo = function(i) return skills[i] end }
function UnitFactionGroup() return "Horde" end
bags = {}
iconFails = false
C_Item = { GetItemCount = function(id) return bags[id] or 0 end, GetItemInfoInstant = infoInstant, GetItemInfo = itemInfo, GetItemSpell = itemSpell,
  GetItemStats = itemStats, IsEquippedItem = function() return false end,
  GetItemIconByID = function() if iconFails then error("attempt to call a nil value") end; return 135000 end }
function UnitRace() return "Orc", "Orc" end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitLevel() return state.level end
function UnitXP() return 50 end; function UnitXPMax() return 400 end
function UnitName(u) return u == "player" and "Thrax" or ("Mate" .. (u:match("%d") or "")) end
function UnitExists() return false end
playerPos = nil -- {x, y, continent} for UnitPosition, which only /soi where prints
-- real order: world x (north, = GetWorldPosFromMapPos .x) first, then world y (west); the arrow had them swapped
function UnitPosition() if playerPos then return playerPos[1], playerPos[2], 0, playerPos[3] end end
inGroup = false
function IsInGroup() return inGroup end; function IsInRaid() return false end; function GetNumGroupMembers() return inGroup and 2 or 0 end
clock = 100; function GetTime() clock = clock + 0.05; return clock end -- moves on like the client's
print = function() end
ERR_LEARN_RECIPE_S = "You have learned how to create a new item: %s."
ns = {}
''')
files = [l.strip().replace("\\", "/") for l in (root / "SoI_Path.toc").read_text(encoding="utf-8").splitlines() if l.strip() and not l.startswith("#")]
L.execute("routeSources = {}")
# SoI_Path_Professions is load on demand: like the client, run it only when the addon asks for it
L.globals().profSource = (root.parent / "SoI_Path_Professions" / "ProfessionGuides.lua").read_text(encoding="utf-8")
L.execute('''C_AddOns = { LoadAddOn = function(name)
  if name ~= "SoI_Path_Professions" then return false, "MISSING" end
  if not profLoaded then profLoaded = true; assert(load(profSource))(name, {}) end
  return true
end }''')
for f in files:
    src = (root / f).read_text(encoding="utf-8")
    L.execute("local chunk = assert(load(...)); chunk('SoI_Path', ns)", src)
    if "/Routes/" in f: L.eval("function(s) routeSources[#routeSources + 1] = s end")(src)
    if f.endswith("/Quests.lua"): L.eval("function(s) questsSource = s end")(src)
L.execute(r'''
-- Quests.lua per faction: each side builds only its own faction-only quests (memory); unknown faction builds all
local function questsFor(fac)
  local real, p = UnitFactionGroup, {}
  UnitFactionGroup = function() return fac end
  assert(load(questsSource))("SoI_Path", p)
  UnitFactionGroup = real
  return p.Q
end
QH, QA, QAll = questsFor("Horde"), questsFor("Alliance"), questsFor(nil)
assert(QH[25] and not QH[6], "Horde: Stonetalon Standstill (Horde-only) yes, Bounty on Garrick Padfoot (Alliance-only) no")
assert(QA[6] and not QA[25], "Alliance: the reverse")
assert(QH[4295] and QA[4295] and QAll[6] and QAll[25], "shared quests on both sides; unknown faction gets everything")
local n = function(t) local c = 0 for _ in pairs(t) do c = c + 1 end return c end
assert(n(QH) < n(QAll) and n(QA) < n(QAll), "each faction builds fewer quests than the whole file")
assert(rawequal(QH[10][7], QH[25][7]) and #QH[10][7] == 0, "empty prerequisite lists share one table")
for id, q in pairs(ns.Q) do assert(QH[id], "the addon (Horde test character) loaded a quest the Horde set lacks: " .. id) end
''')
L.execute(r'''
-- masks
assert(ns.Mask("raceIDs.ALL_HORDE-raceIDs.UNDEAD") == 162 + 2 ^ 33)
assert(ns.Mask(8589934770) == 8589934770 and ns.Eligible ~= nil and ns.Mask(0) == 0 and ns.Mask("classIDs.HUNTER+classIDs.DRUID") == 1028)
-- quest level is never below its own min level (QuestieDB had Rocknot's Ale at 1 vs 42, so BRD showed "Lv 1 - 60")
for id, q in pairs(ns.Q) do assert(q[2] >= q[3], ("quest %d %s: level %d below min %d"):format(id, q[1], q[2], q[3])) end
assert(ns.Q[4295][2] == 42, "Rocknot's Ale is level 42")
-- dungeons whose quests are filed under the instance's own area id (RFK 1717, Uldaman 1517, ...) are not empty
local dq = {}; for _, d in ipairs(ns.Dungeons) do dq[d.name] = #d.quests end
for name, min in pairs({ ["Razorfen Kraul"] = 6, ["Uldaman"] = 25, ["Gnomeregan"] = 25, ["Zul'Farrak"] = 10 }) do
  assert((dq[name] or 0) >= min, ("%s has %d quests, expected %d+"):format(name, dq[name] or 0, min))
end
-- Season of Discovery quests are listed only once seen on Forever: SoD raid quests (Heart of the Void, The Mad King)
-- and untraced Dragonslayer's quests stay out; traced ones (A Strange Artifact 78088) stay in
local listed = {}
for _, d in ipairs(ns.Dungeons) do for _, id in ipairs(d.quests) do listed[id] = true end end
for _, l in pairs(ns.ClassQuests) do for _, id in ipairs(l) do listed[id] = true end end
for _, id in ipairs({ 78916, 78917, 80324, 80325, 78132, 78133, 78134, 79731 }) do assert(not listed[id], "never-seen SoD quest listed: " .. id) end
assert(listed[78088] and listed[79358], "SoD-range quests seen on Forever are still listed")
-- class pages hold only real class quests, not multi-class variants (Vile Familiars 792 = every class but Warlock)
for cls, list in pairs(ns.ClassQuests) do
  for _, id in ipairs(list) do assert(id ~= 792 and id ~= 8767, cls .. " lists non-class quest " .. id) end
end
-- only the player's race keeps its routes in memory (orc: speed + completionist); 4 profession guides
local lv = 0; for _, g in ipairs(ns.guides) do if g.kind == "leveling" then lv = lv + 1; assert(g.race == "orc", "kept a " .. g.race .. " route") end end
-- plus a starter guide for each Horde start zone (Undead, Orc & Troll, Tauren, Skyborne), only its first guide's steps
local st, names = 0, {}
for _, g in ipairs(ns.guides) do
  if g.kind == "starter" then
    st = st + 1; names[#names + 1] = g.name
    ns.UnpackRoute(g) -- kept as text until used
    assert(#g.steps > 20 and #g.steps < 400 and g.name:find("Starter %(1%-"), g.name .. ": " .. #g.steps .. " steps")
  end
end
table.sort(names)
assert(st == 4 and names[1]:find("^Orc & Troll") and names[4]:find("^Undead"), table.concat(names, ", "))
-- quest-list guides for the Horde only (Data/Guides_H.lua): dungeons, events, reputations, each with steps to follow
local lists, cats = 0, {}
for _, g in ipairs(ns.guides) do
  if g.kind == "list" then
    lists = lists + 1; cats[g.category] = (cats[g.category] or 0) + 1
    assert(g.data and g.quests > 0 and g.lo <= g.hi, g.name)
  end
end
assert((cats.Dungeons or 0) >= 20 and (cats.Events or 0) >= 8 and (cats.Reputations or 0) >= 15, "list guides per category")
local lunar; for _, g in ipairs(ns.guides) do if g.kind == "list" and g.name == "Lunar Festival" then lunar = g end end
assert(lunar and ns.QuestsLeft(lunar) == lunar.quests and not lunar.steps, "counted from its text, not made into steps")
ns.UnpackRoute(lunar)
assert(lunar.steps[1][1] == "accept" and ns.QuestsLeft(lunar) == lunar.quests, "an event guide unpacks to steps, the same count")
-- every quest a list guide uses is in the addon's quest table (else its steps count as not available and get skipped)
for _, g in ipairs(ns.guides) do
  if g.kind == "list" then
    ns.UnpackRoute(g)
    for _, st in ipairs(g.steps) do assert(ns.Q[st[2]], g.name .. ": quest " .. st[2] .. " missing from Quests.lua") end
  end
end
-- a quest picked up inside a dungeon says so, and its place is the entrance
local dmw; for _, g in ipairs(ns.guides) do if g.kind == "list" and g.name == "Dire Maul West" then dmw = g end end
assert(dmw and dmw.steps[1].inside == "Dire Maul" and ns.StepTitle(dmw.steps[1]):find("inside Dire Maul", 1, true)
  and ns.StepWhere(dmw.steps[1]):find("entrance", 1, true), "inside-dungeon steps are labelled")
-- profession guides: our 4 plus Polestar's (every craft and gathering skill, pairs, Lockpicking, Camping)
local prof = 0; for _, g in ipairs(ns.guides) do if g.kind == "profession" then prof = prof + 1 end end
assert(prof >= 20, "profession guides: " .. prof)
assert(lv == 2 and #ns.guides == 2 + prof + st + lists, "guides loaded: " .. #ns.guides)
-- every race's route file still unpacks and only uses quests its own faction loads (capturing proxy)
local HORDE_RACE = { orc = true, troll = true, undead = true, tauren = true, skyborne_h = true }
for _, src in ipairs(routeSources) do
  local got
  local proxy = setmetatable({ RegisterRoute = function(r) got = r end }, { __index = ns })
  assert(load(src))("SoI_Path", proxy)
  ns.UnpackRoute(got); assert(#got.steps > 1500, got.race .. " route too short: " .. #got.steps)
  local learn, fly, hearth, bind, comp, spotted = 0, 0, 0, 0, 0, 0
  for i, st in ipairs(got.steps) do
    if st[1] == "complete" then
      comp = comp + 1
      local obj = ns.Objectives(st)
      if obj then
        spotted = spotted + 1
        for _, o in ipairs(obj) do
          assert(#o.pts >= 1 and #o.pts <= 8, got.race .. " step " .. i .. ": " .. #o.pts .. " objective spots")
          for _, pt in ipairs(o.pts) do assert(pt[1] >= 0 and pt[1] <= 100 and pt[2] >= 0 and pt[2] <= 100, got.race .. " step " .. i .. ": spot off the map") end
        end
      end
    end
    if st[1] == "accept" or st[1] == "complete" or st[1] == "turnin" then
      assert((HORDE_RACE[got.race] and QH or QA)[st[2]], got.race .. " step " .. i .. " quest " .. st[2] .. " missing from its faction's Quests.lua")
    end
    if st[1] == "goto" or st[1] == "bind" then
      assert(st.map and st.map > 0 and st.x and st.text ~= "", got.race .. " step " .. i .. ": go-to step without a place")
      if st[1] == "bind" then bind = bind + 1
      elseif st.text:find("^Get the flight path") then learn = learn + 1
      elseif st.text:find("^Fly to") then fly = fly + 1
      elseif st.text:find("^Hearth to") then hearth = hearth + 1 end
    end
  end
  -- flight paths are learned before use, and the hearthstone is set before it's used
  assert(spotted >= comp * 0.9, ("%s %s: only %d of %d objective steps have spawn spots"):format(got.race, got.mode, spotted, comp))
  assert(learn >= 10 and fly >= 20 and hearth >= 20 and bind >= 10,
    ("%s %s: %d paths learned, %d flights, %d hearths, %d binds"):format(got.race, got.mode, learn, fly, hearth, bind))
end
assert(#routeSources == 20, "route files: " .. #routeSources)
-- speed is a real choice: faster than completionist for every race (it was equal for 5 races until grinding was
-- costed like questing, planner GRIND_KILL 60 -> 30 s). The hub still explains it if a data update makes them equal.
local est = {}
for _, src in ipairs(routeSources) do
  local proxy = setmetatable({ RegisterRoute = function(r) est[r.race .. ":" .. r.mode] = r.estimate end }, { __index = ns })
  assert(load(src))("SoI_Path", proxy)
end
for key, t in pairs(est) do
  local race = key:match("^(.-):speed$")
  -- equal is allowed: for some races doing every quest is fastest (the hub says so); dropping any made it slower
  if race then assert(t <= est[race .. ":completionist"], race .. ": speed route is slower than completionist") end
end

-- before login, in a group: another addon (MoveAny) resizing the guide window redraws it, party line included
inGroup = true; assert(ns.GuideStep(ns.LevelingGuide()) == 1 and ns.PartySummary()); inGroup = false
-- login: picks orc warrior speed, auto-advances past what is already done
fire("PLAYER_LOGIN")
local g = ns.Guide()
assert(g and g.race == "orc" and g.mode == "speed" and ns.RouteEnd(g) == 60)
local first = ns.Step()
assert(ns.StepIndex() == 1 and first[1] == "accept")
state.log[first[2]] = true; fire("QUEST_ACCEPTED", first[2])
assert(ns.StepIndex() >= 2, "accepting the quest advances the guide")
assert(lastPin and lastPin.m == ns.Step().map, "waypoint follows the current step")
local was = ns.StepIndex()
ns.Move(-1); assert(ns.StepIndex() == was - 1, "Back goes back without auto-advancing")
fire("PLAYER_XP_UPDATE"); assert(ns.StepIndex() == was - 1, "Back stays back when events come in (it jumped forward on every kill)")
ns.Move(1); fire("QUEST_LOG_UPDATE"); assert(ns.StepIndex() >= was, "moving forward again resumes auto-advance")
local at = ns.StepIndex(); ns.Skip(); assert(ns.StepIndex() > at, "Skip moves on and is remembered")
ns.SetMode("completionist"); assert(ns.Guide().mode == "completionist" and ns.StepIndex() >= 1)
ns.SetMode("speed")

-- professions: First Aid follows skill, keeps leveling progress separate
local levelStep = ns.StepIndex()
local fa; for _, g in ipairs(ns.guides) do if g.kind == "profession" and g.skill == "First Aid" then fa = g end end
assert(fa, "First Aid guide registered")
ns.Follow(fa)
assert(ns.Step()[1] == "train", "starts by training")
assert(lastPin and lastPin.m > 0, "trainer waypoint set for Horde")
-- the recipe button puts back the step's own (routed) target after a waypoint picked by hand
do local step = lastPin; ns.SetWaypoint(1411, 50, 50, "elsewhere", true); assert(lastPin.m == 1411)
  ns.PointToStep(); assert(lastPin.m == step.m and lastPin.x == step.x, "PointToStep restores the step's target") end
skills[1] = { name = "First Aid", rank = 1, maxRank = 75 }; fire("SKILL_LINES_CHANGED")
assert(ns.Step().text == "Linen Bandage", "after training: " .. tostring(ns.Step().text))
bags[2589] = 10
local detail = ns.ProfessionDetail(fa, ns.Step())
assert(detail:find("Linen Cloth  10 / 63"), detail)  -- (40 - 1) * 1.6 (First Aid perPoint) -> 63 crafts, 1 cloth each
assert(detail:find("53 still to get", 1, true) and not detail:find("in your bank", 1, true), detail)
-- the bank: read while it's open (main slots and a bank bag), remembered after it closes
bankSlots = { [-1] = { { itemID = 2589, stackCount = 20 } }, [5] = { { itemID = 2589, stackCount = 5 }, false } }
C_Container = { GetContainerNumSlots = function(b) return bankSlots[b] and #bankSlots[b] or 0 end,
  GetContainerItemInfo = function(b, slot) return bankSlots[b][slot] or nil end }
fire("BANKFRAME_OPENED"); fire("BANKFRAME_CLOSED"); bankSlots = {}
detail = ns.ProfessionDetail(fa, ns.Step())
assert(detail:find("25 in your bank  ·  28 still to get", 1, true), detail)
bags[2589] = 40; detail = ns.ProfessionDetail(fa, ns.Step())
assert(detail:find("take 23 from the bank", 1, true) and not detail:find("still to get", 1, true), detail)
bags[2589] = 63; assert(not ns.ProfessionDetail(fa, ns.Step()):find("bank", 1, true), "enough in the bags: no bank line")
bags[2589] = 10
-- a skill-up the events missed (skill data updated after them): the once-a-second tick catches it
ns.Tick(); skills[1].rank = 40; ns.Tick()
assert(ns.Step().text == "Heavy Linen Bandage", "tick follows the skill without an event")
assert(ns.MyLevelingStep() == levelStep, "party still reports the leveling step")
ns.Follow(ns.LevelingGuide()); assert(ns.StepIndex() == levelStep, "leveling progress kept")
local cook = 0; for _, g in ipairs(ns.guides) do if g.skill == "Cooking" and not g.source then cook = cook + 1 end end -- ours (Polestar's Camping also trains Cooking)
assert(cook == 2, "regular + fishing cooking guides")
-- a Polestar profession guide (Alchemy): train, buy vials (enough of them), gather or buy herbs, craft to a skill;
-- materials stop mattering once the craft they're for is passed
local alch; for _, g in ipairs(ns.guides) do if g.kind == "profession" and g.name == "Alchemy 1-300" then alch = g end end
assert(alch and alch.source == "Polestar", "Alchemy guide from Polestar")
-- Polestar's guides are in SoI_Path_Professions (load on demand): listing them doesn't load it, following one does
ns.ShowHub("Professions")
assert(not profLoaded and not alch.steps, "the Professions page loaded SoI_Path_Professions")
ns.ResetProgress(alch); ns.Follow(alch)
assert(profLoaded and #alch.steps == alch.n, "following a Polestar guide loads its steps")
local missing = { lod = true, variant = "none" }; ns.UnpackRoute(missing)
assert(#missing.steps == 0, "a guide whose steps never arrive is empty, not an error")
assert(ns.Step()[1] == "train" and ns.Step().text == "Apprentice Alchemy", tostring(ns.Step().text))
skills[2] = { name = "Alchemy", rank = 1, maxRank = 75 }; fire("SKILL_LINES_CHANGED")
-- Overview: a primary profession you've learned is listed, before the three secondary ones; one you haven't isn't
local ov = table.concat(ns.OverviewSkills(), ",")
assert(ov:find("^Alchemy,") and ov:find("First Aid,Cooking,Fishing$") and not ov:find("Mining"), "Overview professions: " .. ov)
ns.ShowHub("Overview")
local buy = ns.Step()
assert(buy[1] == "buy" and buy.count and buy.count > 1 and ns.StepTitle(buy):find("Buy", 1, true), ns.StepTitle(buy))
bags[buy.item] = 1; fire("BAG_UPDATE_DELAYED"); assert(ns.Step() == buy, "one vial isn't enough")
bags[buy.item] = buy.count; fire("BAG_UPDATE_DELAYED"); assert(ns.Step() ~= buy, "enough vials: on to the next step")
assert(ns.Step()[1] == "collect" and ns.StepTitle(ns.Step()):find("Auction House", 1, true), ns.StepTitle(ns.Step()))
local craftAt; for i, s in ipairs(alch.steps) do if s[1] == "craft" then craftAt = i; break end end
skills[2].rank = alch.steps[craftAt].to; fire("SKILL_LINES_CHANGED")
assert(ns.StepIndex() > craftAt, "skill past the first craft: its herbs and the craft are behind you")
assert(ns.ProfessionDetail(alch, ns.Step()):find("Alchemy", 1, true), "detail names the step's skill")
-- recipes: unknown until the profession window has been seen; then known or "not learned yet" with how to get it
local craft1, learn1 = alch.steps[craftAt], nil
for _, s in ipairs(alch.steps) do if s[1] == "learn" and s.how then learn1 = s; break end end
assert(ns.RecipeLine(craft1):find("open your profession window", 1, true), ns.RecipeLine(craft1))
local trade = { "Elixir of Minor Force" }
GetTradeSkillLine = function() return "Alchemy" end
GetNumTradeSkills = function() return #trade end
GetTradeSkillInfo = function(i) return trade[i], "optimal" end
fire("TRADE_SKILL_SHOW")
assert(ns.RecipeLine(craft1):find("Recipe known", 1, true), "known after the window listed it")
assert(learn1 and ns.KnowsRecipe(learn1) == false and ns.RecipeLine(learn1):find("not learned yet", 1, true)
  and ns.RecipeLine(learn1):find(learn1.how, 1, true), "not learned, with how to get it: " .. tostring(learn1 and ns.RecipeLine(learn1)))
assert(learn1.at == nil or ns.RecipePlace(learn1), "an unlearned recipe has a place for the arrow button")
-- a vendor recipe (Cooking): says what to buy, from whom and where
do
  local snap; for _, g in ipairs(ns.guides) do for _, s in ipairs(g.variant == "fishing" and g.steps or {}) do if s.text == "Longjaw Mud Snapper" then snap = s end end end
  ns.Char().recipesSeen.Cooking = true
  local line, p = ns.RecipeLine(snap), ns.RecipePlace(snap)
  assert(line:find("Buy |cffffffffRecipe: Longjaw Mud Snapper|r from", 1, true) and p and line:find(p[1], 1, true), line)
  ns.Char().recipesSeen.Cooking = nil
end
assert(not ns.IsDone(learn1, alch) or (learn1.need and skills[2].rank >= learn1.need), "a learn step waits for the recipe")
-- learned at the trainer with the window shut: the game's chat line is enough (it said "not learned yet" until reopened)
fire("CHAT_MSG_SYSTEM", "You have joined the channel."); assert(ns.KnowsRecipe(learn1) == false, "other system lines change nothing")
-- the modern client links the name in that line: |cff71d5ff|Hspell:123|h[Name]|h|r
fire("CHAT_MSG_SYSTEM", "You have learned how to create a new item: |cff71d5ff|Hspell:" .. tostring(learn1.spell) .. "|h[" .. learn1.text .. "]|h|r.")
assert(ns.KnowsRecipe(learn1) == true and ns.RecipeLine(learn1):find("Recipe known", 1, true), "learned from the linked chat line: " .. tostring(ns.RecipeLine(learn1)))
trade[2] = learn1.text; fire("TRADE_SKILL_SHOW")
assert(ns.IsDone(learn1, alch), "learn step done once the recipe is known")
-- a client without GetTradeSkillLine: the window lists one of the followed guide's recipes, so it's that profession
GetTradeSkillLine = nil; ns.Char().recipes, ns.Char().recipesSeen = nil, nil
fire("TRADE_SKILL_SHOW")
assert((ns.Char().recipesSeen or {}).Alchemy and ns.KnowsRecipe(learn1) == true, "window recognised without the old call")
GetTradeSkillLine, GetNumTradeSkills, GetTradeSkillInfo = nil, nil, nil; ns.Char().recipes, ns.Char().recipesSeen = nil, nil
skills[2] = nil; bags[buy.item] = nil; ns.Follow(ns.LevelingGuide())

-- chains: Leaders of the Fang (914) goes back to The Forgotten Pools (870)
local function st(t) return function(id) return t[id] or 0 end end
local s, nxt, n = ns.ChainStatus(914, st({}), 2, 1, 22)
assert(s == "pickup" and nxt == 870 and n >= 5, ("chain: %s %s %s"):format(s, tostring(nxt), tostring(n)))
s, nxt = ns.ChainStatus(914, st({[870] = 2, [877] = 2}), 2, 1, 22); assert(nxt == 880, "next link after two done: " .. tostring(nxt))
s = ns.ChainStatus(914, st({[914] = 1}), 2, 1, 22); assert(s == "active")
s = ns.ChainStatus(914, st({[914] = 2}), 2, 1, 22); assert(s == "done")
s, nxt = ns.ChainStatus(914, st({}), 2, 1, 5); assert(s == "level", "too low: " .. s)

-- party: status and quest answers round-trip through the message handler
inGroup = true
ns.HandleMessage("S\t7\t30\t2\t1\tLeveling 1-20", "Mate1-Realm")
assert(ns.party.Mate1.lvl == 7 and ns.party.Mate1.step == 30)
ns.HandleMessage("A\t870=2,877=1", "Mate1")
assert(ns.party.Mate1.q[870] == 2 and ns.party.Mate1.q[877] == 1)
sent = {}; ns.HandleMessage("Q\t870,914", "Mate1"); assert(sent[1]:match("^A\t870=%d,914=%d$"), "answers: " .. tostring(sent[1]))
local ids = {}; for i = 1, 75 do ids[i] = 10000 + i end
sent = {}; ns.AskQuests(ids); assert(#sent == 3); for _, m in ipairs(sent) do assert(#m < 255) end
local members = ns.Members(); assert(#members == 2 and members[2].addon)
assert(ns.PartySummary() ~= "")

-- hub: every tab draws without errors, including a selected dungeon
ns.ToggleHub()
for _, tab in ipairs({"Leveling", "Class", "Professions", "Dungeons", "Party"}) do
  for _, f in ipairs(frames) do local h = rawget(f, "_OnMouseUp") end
end
''')
# click each rail tab: tabs are the frames created with an OnMouseUp after the hub; call every OnMouseUp that takes no args safely
L.execute(r'''
local clicked = 0
local c = ns.Char()
local KEYS = { "autoQuest", "autoAccept", "autoTurnIn", "autoReward", "rewardUpgrade", "rewardVendor", "rewardAlways", "keepInZone", "trainPrompt", "lockGuide", "talentSpec", "shareTravel",
  "guide_compact", "guide_hideInCombat", "guide_hideTracker", "guide_alpha", "deathHelper", "questLevels" }
local saved = {}; for i, k in ipairs(KEYS) do saved[i] = c[k] end -- clicking everything flips toggles
for _, f in ipairs(frames) do
  local h = rawget(f, "_OnMouseUp")
  if h then local ok, err = pcall(h, f, "LeftButton"); if not ok then error("click handler failed: " .. tostring(err)) end; clicked = clicked + 1 end
end
assert(clicked > 5)
for i, k in ipairs(KEYS) do c[k] = saved[i] end
ns.ApplyGuideOpts()
''')
L.execute(r'''
local function texts(f) return { rawget(f, "t"), rawget(f, "title"), rawget(f, "label") } end
local function click(text)
  for _, f in ipairs(frames) do
    local h = rawget(f, "_OnMouseUp")
    if h and f._shown ~= false then
      local ts = texts(f)
      for k = 1, 3 do
        local t = ts[k]
        if t and tostring(rawget(t, "_text") or ""):find(text, 1, true) then h(f, "LeftButton"); return true end
      end
    end
  end
end
local function shown(pattern)
  for _, f in ipairs(frames) do
    if f._shown ~= false then
      local ts = { rawget(f, "t"), rawget(f, "title"), rawget(f, "l"), rawget(f, "sub") }
      for k = 1, 4 do
        local t = ts[k]
        if t and tostring(rawget(t, "_text") or ""):find(pattern) then return true end
      end
    end
  end
end
state.level = 22; ns.ShowHub()
assert(click("Dungeons"), "Dungeons nav")
assert(click("All dungeons"), "All dungeons filter")
assert(click("Wailing Caverns"), "open Wailing Caverns")
assert(shown("Leaders of the Fang"), "quest row drawn")
assert(shown("Mate1 "), "party member chip drawn")
assert(click("Leaders of the Fang"), "open quest details")
assert(shown("Chain:"), "chain details drawn")
assert(click("Wailing Caverns"), "collapse Wailing Caverns")
assert(not shown("Leaders of the Fang"), "collapsed: quest rows hidden")
assert(click("Class quests"), "Class nav"); assert(shown("Class quests"), "class page drawn")
assert(click("All"), "all class quests")
assert(click("Party"), "Party nav"); assert(shown("Mate1"), "party page lists member")
assert(click("Leveling"), "Leveling nav"); assert(shown("new Forever quests"), "route tiles drawn")
-- pick a zone by hand: every zone with open quests, by level; following one makes a zone guide
local zones = ns.OpenZones()
assert(#zones >= 5, "zones with open quests at 22: " .. #zones)
for i = 2, #zones do assert(zones[i - 1].lo <= zones[i].lo, "zones sorted by level") end
local function byTip(tip, last)
  local hit
  for _, f in ipairs(frames) do
    if f._shown ~= false and rawget(f, "_OnMouseUp") and tostring(rawget(f, "tip") or ""):find(tip, 1, true) then hit = f; if not last then break end end
  end
  return hit
end
local zr = byTip("Follow " .. zones[1].name .. " in the guide window"); assert(zr, "zone row for " .. zones[1].name)
zr._OnMouseUp(zr, "LeftButton")
assert(ns.Guide().kind == "zone" and ns.Guide().map == zones[1].map and #ns.Guide().steps > 0, "following the picked zone")
-- or jump the route itself to a zone on its timeline
local jr = byTip("Jump the route to ", true); assert(jr, "timeline rows can be clicked")
jr._OnMouseUp(jr, "LeftButton")
assert(ns.Guide().kind == "leveling" and ns.StepIndex() > #ns.Guide().steps * 0.8, "jumped to the route's last zone: step " .. ns.StepIndex())
ns.ResetProgress(ns.Guide()); ns.Follow(ns.Guide())
assert(click("Leveling"), "Leveling nav again")
assert(click("Professions"), "Professions nav")
assert(not shown("Follow Cooking 1%-300$") and shown("^Alchemy$") and shown("^Cooking$"), "professions start folded")
assert(click("Cooking"), "unfold Cooking")
assert(shown("Follow Cooking 1%-300$"), "regular cooking offered by default")
assert(click("Level with Fishing"), "pick fishing variant")
assert(shown("Follow Cooking 1%-300 with Fishing"), "fishing variant offered")
assert(click("Follow Cooking 1-300 with Fishing")); assert(ns.Guide().variant == "fishing")
assert(click("Fishing"), "unfold Fishing")
assert(click("Follow Fishing 1-300")); assert(ns.Guide().skill == "Fishing")
-- the guide window folds to its title bar and back
ns.FoldGuide(true); ns.UpdateGuide(); assert(ns.GuideFolded() and SoIPathDB.guideFolded, "folded, and saved")
ns.FoldGuide(false); ns.UpdateGuide(); assert(not ns.GuideFolded() and SoIPathDB.guideFolded == nil, "unfolded")
assert(click("Settings"), "Settings nav"); assert(shown("Lock the guide window"))
assert(click("Info"), "Info nav"); assert(shown("/soi way clear") and shown("Ctrl %+ right%-click the world map"), "Info lists commands and shortcuts")
assert(not shown("VERSION") and not shown("changelog"), "no version / changelog section on the Info page")
assert(click("Overview"), "Overview nav"); assert(shown("RECOMMENDED FOR YOUR LEVEL") and shown("THIS PART OF YOUR ROUTE"), "Overview shows this part of the route")
state.level = 1
''')
L.execute(r'''
-- Keep me in this zone
ns.SetMode("speed"); local g = ns.LevelingGuide("speed"); ns.Follow(g)
-- the first zone change that leaves quests behind (the route may finish its first zones before leaving)
local cross, fromMap, left
for i = 2, #g.steps do
  local prev; for j = i - 1, 1, -1 do if g.steps[j].map then prev = g.steps[j].map; break end end
  if g.steps[i].map and prev and g.steps[i].map ~= prev and g.steps[i][1] == "accept" then -- a pickup: doable with all before done
    cross, fromMap = i, prev
    state.done, state.log = {}, {}
    for j = 1, cross - 1 do local st = g.steps[j]; if st[2] and st[1] ~= "level" then state.done[st[2]] = true end end -- quest steps only
    state.level = g.steps[cross].lvl or 10
    left = ns.ZoneLeftovers(fromMap)
    if #left > 0 then break end
  end
end
assert(cross and #left > 0, "some zone change leaves quests behind")

local function popup() for _, f in ipairs(frames) do if rawget(f, "_shown") == true and f.zoneTest then return f end end end
-- following the guide (route section) the zone change is in: a guide's end would stop the route first
ns.Char().keepInZone = false; ns.JumpTo(g, ns.SectionAt(g, cross).from)
assert(ns.GuideStep(g) == cross, "off: walks straight to the zone change")
lastPin = nil
ns.Char().keepInZone = true; ns.Refresh(true)
assert(lastPin == nil, "on: no waypoint into the next zone while asking")
local function clickLabel(text)
  for _, f in ipairs(frames) do
    local l = rawget(f, "label"); local h = rawget(f, "_OnMouseUp")
    if l and h and tostring(rawget(l, "_text") or ""):find(text, 1, true) then h(f, "LeftButton"); return true end
  end
end
assert(clickLabel("Stay: finish"), "stay button")
local zg = ns.Guide(); io = io or nil; DBG = ("kind=%s name=%s steps=%s left=%d from=%s"):format(tostring(zg and zg.kind), tostring(zg and zg.name), tostring(zg and #zg.steps), #left, tostring(fromMap))
assert(zg.kind == "zone" and #zg.steps > 0, "following the finish-zone route: " .. DBG)
for _, st in ipairs(zg.steps) do assert(st.map == fromMap, "finish-zone route stays in the zone") end
for _, st in ipairs(zg.steps) do if st[1] ~= "level" then state.done[st[2]] = true end end
fire("QUEST_TURNED_IN")
assert(ns.Guide() == g, "zone finished: back on the leveling route")
assert(lastPin and lastPin.m == ns.Step().map, "route continues into the next zone, no second prompt")

-- Go path: a fresh character state answers Go and is not asked again for the same step
ns.Char().zoneAnswered = {}; ns.ResetProgress(g); state.done = {}
for j = 1, cross - 1 do local st = g.steps[j]; if st[2] and st[1] ~= "level" then state.done[st[2]] = true end end -- quest steps only
lastPin = nil; ns.Refresh(true); assert(lastPin == nil, "asked again on a fresh run")
assert(clickLabel("Go to"), "go button")
assert(ns.Guide() == g and lastPin and lastPin.m == g.steps[cross].map, "Go: heads into the next zone")
local pinWas = lastPin; ns.Refresh(true)
assert(lastPin == pinWas and lastPin.m == g.steps[cross].map and ns.GuideStep(g) >= cross, "not asked twice: still heading into the next zone")
''')
L.execute(r'''
-- Level-based routing
ns.SetMode("speed")
local g = ns.LevelingGuide("speed")
ns.ResetProgress(g); state.done, state.log = {}, {}
state.level = 12
ns.Follow(ns.RouteFor())
assert(ns.Guide() == g and (ns.Step().lvl or 1) >= 12, "level 12 starts mid-route, at step " .. ns.StepIndex())
local firstAt = 1; while (g.steps[firstAt].lvl or 1) < 12 do firstAt = firstAt + 1 end
for j = firstAt, ns.StepIndex() - 1 do assert(ns.Behind(g, j), "and not later than needed: step " .. j .. " was doable") end

state.level = 39
assert(ns.RouteFor() == g, "level 39 is inside the 1-60 route")
local rec39 = ns.Recommend(39)
assert(#rec39.dungeons >= 1, "dungeons recommended near 39")
for _, r in ipairs(rec39.dungeons) do assert(math.abs(r.level - 39) <= 4, r.d.name .. " " .. r.level) end
state.level = 60
assert(ns.RouteFor() == nil, "outleveled the 1-60 route")
ns.Follow(ns.RouteFor())
assert(ns.Guide() == nil, "no route at 60: welcome card")
local rec = ns.Recommend(60)
assert(#rec.dungeons >= 1, "dungeons recommended at 60")
REC = rec.dungeons[1].d.name
ns.UpdateGuide()
local function clickLabel(text)
  for _, f in ipairs(frames) do
    local l = rawget(f, "label"); local h = rawget(f, "_OnMouseUp")
    if l and h and tostring(rawget(l, "_text") or ""):find(text, 1, true) then h(f, "LeftButton"); return f end
  end
end
local b = clickLabel("Dungeons for my level"); assert(b, "welcome button")
local function shown(pattern)
  for _, f in ipairs(frames) do
    local t = rawget(f, "t")
    if t and f._shown ~= false and tostring(rawget(t, "_text") or ""):find(pattern) then return true end
  end
end
assert(ns.HubPage() == "Dungeons", "hub opened on Dungeons")
local found
for _, f in ipairs(frames) do
  local t = rawget(f, "title")
  if t and f._shown ~= false and tostring(rawget(t, "_text") or ""):find(REC, 1, true) and rawget(f, "caretKind") == "open" then found = true end
end
assert(found, "recommended dungeon opened: " .. REC)
-- hub rows: the subtitle column ends before the level column (they overlapped in game)
local checked = 0
for _, f in ipairs(frames) do
  local t, s, l = rawget(f, "title"), rawget(f, "sub"), rawget(f, "level")
  if t and s and l and f._shown ~= false and (rawget(s, "_text") or "") ~= "" and (rawget(l, "_text") or "") ~= "" then
    checked = checked + 1
    assert(s._w <= l._pt[2] - t._pt[2], ("sub %s (%d px) runs into the level column at %d"):format(s._text, s._w, l._pt[2] - t._pt[2]))
  end
end
assert(checked > 0, "found quest rows with a subtitle and level")
-- step buttons hidden on the welcome card
local backBtn
for _, f in ipairs(frames) do local l = rawget(f, "label"); if l and rawget(l, "_text") == "< Back" then backBtn = f end end
assert(backBtn and backBtn._shown == false, "Back/Skip/Done hidden on the welcome card")
-- buttons fit the card at any width (the test window is 100 px: card inner width 60)
local bw = {}
for _, f in ipairs(frames) do local l = rawget(f, "label"); if l then bw[rawget(l, "_text") or ""] = f._w end end
assert(bw["< Back"] + bw["Skip"] + bw["Done"] + 12 <= 60, "step buttons overlap at the narrowest width")
assert(bw["Dungeons for my level"] + bw["Class quests"] + 6 <= 60, "welcome buttons overlap at the narrowest width")
state.level = 1
-- guide rows wrap: each row is as tall as its text, and only rows that fit in the window are shown
local cookG; for _, g in ipairs(ns.guides) do if g.skill == "Cooking" then cookG = g end end
ns.Follow(cookG)
local rowsSeen = {}
for _, f in ipairs(frames) do
  if rawget(f, "n") and rawget(f, "t") and rawget(f, "s") then
    rowsSeen[#rowsSeen + 1] = f; rawset(f, "SetHeight", function(self, h) rawset(self, "_h", h) end)
  end
  if rawget(f, "_OnSizeChanged") then rawset(f, "GetHeight", function() return 600 end) end
end
assert(#rowsSeen == 14, "guide rows found: " .. #rowsSeen)
ns.UpdateGuide()
local used, shownRows = 0, 0
for _, r in ipairs(rowsSeen) do
  if r._shown ~= false then shownRows = shownRows + 1; used = used + r._h + 2; assert(r._h > 36, "row height follows wrapped text") end
end
assert(shownRows >= 1 and used <= 600 - 260 - 30, ("rows fit the window: %d rows, %d px"):format(shownRows, used))
-- /soi mapsize: map corners (0,0) and (1,1) become planner bounds (left/right = world y, top/bottom = world x)
CreateVector2D = function(x, y) return { x = x, y = y } end
C_Map.GetWorldPosFromMapPos = function(ui, p)
  if ui == 2524 then return nil end -- a map the client can't place
  return 1, { x = 1000 - 3000 * p.x, y = -500 - 4000 * p.y }
end
SoIPathDB = SoIPathDB or {}; SoIPathDB.mapSizes = nil
SlashCmdList.SOIPATH("mapsize")
local rg = SoIPathDB.mapSizes[16591]
assert(rg and rg.ui == 2548 and rg.map == 1 and rg.left == -500 and rg.right == -4500 and rg.top == 1000 and rg.bottom == -2000, "Riverglades bounds saved")
assert(SoIPathDB.mapSizes[16606] == nil, "a map without a size is skipped, not saved as zeros")
-- arrow math: world x = north, y = west; facing and rotation are counter-clockwise from north
local function near(a, b) return math.abs(a - b) < 1e-6 end
local r, d = ns.ArrowSolve(0, 0, 1, 0, { cont = 1, wx = 100, wy = 0 }); assert(near(r, 0) and near(d, 100), "target north, facing north: straight ahead")
r = ns.ArrowSolve(0, 0, 1, 0, { cont = 1, wx = 0, wy = 50 }); assert(near(r, math.pi / 2), "target west: arrow turns left")
r = ns.ArrowSolve(0, 0, 1, math.pi / 2, { cont = 1, wx = 0, wy = 50 }); assert(near(r, 0), "facing west at a western target: straight ahead")
assert(ns.ArrowSolve(0, 0, 0, 0, { cont = 1, wx = 1, wy = 1 }) == nil, "other continent: no direction")
-- Zygor-style extras: facing colour (green ahead, gold to the side, red behind), distance colour, arrival time
local function c3(c) return ("%.2f %.2f %.2f"):format(c[1], c[2], c[3]) end
assert(c3(ns.ArrowColor(0)) == "0.37 0.89 0.54" and c3(ns.ArrowColor(math.pi)) == "1.00 0.42 0.42"
  and c3(ns.ArrowColor(-math.pi / 2)) == "1.00 0.82 0.36" and c3(ns.ArrowColor(2 * math.pi)) == c3(ns.ArrowColor(0)), "facing colours")
assert(c3(ns.DistanceColor(400, 400)) == "1.00 0.42 0.42" and c3(ns.DistanceColor(0, 400)) == "0.37 0.89 0.54", "distance colours")
assert(ns.ArrowETA(330, 5.5) == "1:00" and ns.ArrowETA(100, 0) == nil and ns.ArrowETA(100, -3) == nil
  and ns.ArrowETA(1e6, 1) == nil, "arrival time only while closing in, under an hour")
-- waypoints: arrow + pin when the map can be placed; a chat line instead of silence when it can't
lastPin = nil
assert(ns.SetWaypoint(1411, 50, 50, "Test NPC", true), "waypoint set on a placeable map")
assert(lastPin and lastPin.m == 1411, "world-map pin dropped too")
local said; print = function(s) said = s end
C_Map.CanSetUserWaypointOnMap = function() return false end
assert(not ns.SetWaypoint(2524, 50, 50, "Island NPC", true), "no waypoint when neither arrow nor pin can place it")
assert(said and said:find("Island NPC", 1, true), "player is told there is no map location")
print = function() end
-- arrow label is the mockup's "who · where" (plain text), not the colored step title
C_Map.CanSetUserWaypointOnMap = function() return true end
local label; local setArrow = ns.SetArrow
ns.SetArrow = function(m, x, y, t) label = t; return setArrow(m, x, y, t) end
for _, g in ipairs(ns.guides) do if g.skill == "First Aid" then ns.ResetProgress(g); ns.Follow(g) end end
ns.Refresh()
local st = ns.Step()
assert(label and label:match("^[^|]+ · [^|]+$"), ("First Aid step %s (%s, at=%s) arrow label: %s"):format(tostring(ns.StepIndex()), st and st[1] or "none", tostring(st and st.at ~= nil), tostring(label)))
ns.SetArrow = setArrow
-- route go-to steps: set hearthstone completes when the bind location changes; the arrow shows the step's own text
local bindAt = "Razor Hill"; GetBindLocation = function() return bindAt end
local bindStep = ns.UnpackRoute({ data = "b 1413 52.0 29.9 10 9107 Set your hearthstone: Innkeeper Boorand Plainswind, The Barrens\ng 1413 51.5 30.3 11 9200 Fly to Devrak (The Barrens)\n" }).steps
assert(bindStep[1][1] == "bind" and bindStep[2][1] == "goto" and bindStep[2].map == 1413 and bindStep[2].text == "Fly to Devrak (The Barrens)", "g/b route lines unpack")
assert(not ns.IsDone(bindStep[1], { kind = "leveling" }), "bind step not done while the hearthstone still points elsewhere")
bindAt = "The Crossroads"
assert(ns.IsDone(bindStep[1], { kind = "leveling" }), "bind step done once the bind location changes")
assert(ns.StepTitle(bindStep[2]) == "Fly to Devrak (The Barrens)", "go-to step title is its text")
-- a fly step is behind you once the next quest step is done, so a mid-route login doesn't stop on it
local pg = { kind = "leveling", steps = { bindStep[2], { "accept", 840 }, { "turnin", 840 } } }
state.log[840] = nil; state.done[840] = nil
assert(not ns.Passed(pg, 1), "fly step holds while its next quest isn't picked up")
state.log[840] = true
assert(ns.Passed(pg, 1), "fly step passed once the next quest is picked up")
assert(not ns.Passed(pg, 2), "quest steps are never 'passed', only done")
state.log[840] = nil
-- nearest trainer: Undercity (Eastern Kingdoms) vs Orgrimmar / Thunder Bluff (Kalimdor)
local CONT = { [1458] = 0, [1454] = 1, [1456] = 1 }
C_Map.GetWorldPosFromMapPos = function(ui, p) return CONT[ui] or 1, { x = ui * 1000 + p.x * 1000, y = p.y * 1000 } end
for _, g in ipairs(ns.guides) do for _, st in ipairs(g.steps or {}) do for _, side in pairs(st.at or {}) do for _, p in ipairs(side) do p.w = nil end end end end
local trainStep = ns.Step()
assert(#trainStep.at.H >= 3, "every Horde capital trainer is in the data")
bestMap, mapPos = 1458, { 0.6, 0.5 }
assert(ns.StepPlace(trainStep)[1] == "Mary Edras", "Eastern Kingdoms: Undercity trainer, got " .. ns.StepPlace(trainStep)[1])
bestMap, mapPos = 1454, { 0.34, 0.846 }
assert(ns.StepPlace(trainStep)[1] == "Arnok", "next to Orgrimmar: Arnok, got " .. ns.StepPlace(trainStep)[1])
bestMap, mapPos = 1411, nil
assert(ns.StepPlace(trainStep) == trainStep.at.H[1], "position unknown: first trainer, no error")
-- arrow end to end: player and target both go through the map conversion (reading UnitPosition's axes wrong gave
-- 5499 yd inside the Badlands): a target 300 yd due north, facing north, reads 300 yd
local realWorld = C_Map.GetWorldPosFromMapPos
C_Map.GetWorldPosFromMapPos = function(_, p) return 1, { x = 1000 - p.y * 1000, y = -p.x * 1000 } end -- 1 map % = 10 yd
GetPlayerFacing = function() return 0 end
mapPos = { 0.5, 0.5 }
assert(ns.SetArrow(1418, 50, 20, "Test"), "arrow target set")
local arrowFrame; for _, f in ipairs(frames) do if rawget(f, "_OnUpdate") and rawget(f, "_shown") == true then arrowFrame = f end end
local function anyText(t) for _, fs in ipairs(fonts) do if tostring(rawget(fs, "_text") or ""):find(t, 1, true) then return true end end end
arrowFrame._OnUpdate(arrowFrame, 1)
assert(anyText("300 yd"), "distance from your map position to the target")
local said = {}; local realPrint = print; print = function(m) said[#said + 1] = m end
SlashCmdList.SOIPATH("where")
print = realPrint
assert(#said == 4 and said[4]:find("Test at", 1, true) and said[4]:find("300 yd", 1, true), "/soi where shows the arrow's target and distance: " .. tostring(said[4]))
mapPos = { 0.5, 0.205 }; arrowFrame._OnUpdate(arrowFrame, 1)
assert(anyText("You're here"), "arrived")
mapPos = nil; C_Map.GetWorldPosFromMapPos = realWorld; ns.ClearArrow()

-- objectives: a complete step carries each objective's spawn spots; the card shows quest-log progress, the arrow goes
-- to the nearest spot of an objective still to do, and the world map gets a dot per spot (only on that map)
local lg = ns.LevelingGuide("speed")
local boar; for _, st in ipairs(lg.steps) do if st[1] == "complete" and st[2] == 788 then boar = st end end
local bo = ns.Objectives(boar)
assert(#bo == 1 and bo[1].name == "Mottled Boar" and #bo[1].pts == 8, "Cutting Teeth: 8 Mottled Boar spots, got " .. tostring(bo[1] and bo[1].name))
local idx, cs
for i, st in ipairs(lg.steps) do
  local o = st[1] == "complete" and ns.Objectives(st)
  if o and #o >= 2 and o[1].name ~= "" and o[2].name ~= "" and o[1].pts[1][1] ~= o[2].pts[1][1] then idx, cs = i, st; break end
end
assert(cs, "a route quest with two named objectives")
local o1, o2 = ns.Objectives(cs)[1], ns.Objectives(cs)[2]
state.log[cs[2]] = true
state.obj[cs[2]] = { { text = o1.name .. " slain: 3/10", finished = false }, { text = o2.name .. ": 0/5", finished = false } }
mapPos = { o1.pts[1][1] / 100, o1.pts[1][2] / 100 }
local _, x, y, name = ns.ObjectiveTarget(cs)
assert(name == o1.name and x == o1.pts[1][1] and y == o1.pts[1][2], "standing on a spot of an open objective: that spot")
state.obj[cs[2]][1] = { text = o1.name .. " slain: 10/10", finished = true }
_, x, y, name = ns.ObjectiveTarget(cs)
assert(name == o2.name, "first objective finished: arrow moves to the other one, got " .. tostring(name))
local label; local setArrow = ns.SetArrow
ns.SetArrow = function(m, ax, ay, t) label = t; return setArrow(m, ax, ay, t) end
ns.JumpTo(lg, idx)
assert(ns.Step() == cs, "guide on the objective step")
assert(label and label:find("^" .. o2.name:gsub("%p", "%%%0") .. " · "), "arrow label names the objective: " .. tostring(label))
ns.SetArrow = setArrow
local shown = {}
for _, fs in ipairs(fonts) do local t = rawget(fs, "_text"); if type(t) == "string" then shown[#shown + 1] = t end end
shown = table.concat(shown, "\n")
assert(shown:find("|cff5ee38a- " .. o1.name .. " slain: 10/10|r", 1, true), "finished objective shown in green")
assert(shown:find("|cffffffff- " .. o2.name .. ": 0/5|r", 1, true), "open objective shown")
worldMapID = cs.map
assert(ns.UpdateMapPins() == #o1.pts + #o2.pts, "one map dot per spawn spot")
worldMapID = cs.map + 1
assert(ns.UpdateMapPins() == 0, "no dots on another map")
state.log[cs[2]] = nil; state.obj[cs[2]] = nil; mapPos = nil

-- quests the game will never flag: a breadcrumb whose target you took (Trollbane 638 -> 639), and a quest whose
-- follow-up (that requires it) is already in your log
assert(not ns.QuestDone(638), "Trollbane open")
state.log[639] = true
assert(ns.QuestDone(638) and ns.IsDone({ "turnin", 638 }, lg), "breadcrumb closed once its target is in the log")
state.log[639] = nil
local pre, post
pre, post = 870, 877 -- The Stagnant Oasis needs The Forgotten Pools
assert(not ns.QuestDone(pre), "The Forgotten Pools open")
state.done[post] = true
assert(ns.QuestDone(pre) and ns.MyState(pre) == 2, "follow-up done: the quest before it counts as done")
state.done[post] = nil
-- the upcoming list skips steps you already did out of order
local k
for i = 1, #lg.steps - 2 do
  local a, b, c = lg.steps[i], lg.steps[i + 1], lg.steps[i + 2]
  if a[1] == "accept" and b[1] == "accept" and c[1] == "accept" and a[2] ~= b[2] and b[2] ~= c[2]
    and not (ns.Unreachable(a) or ns.Unreachable(b) or ns.Unreachable(c)) and not (ns.QuestDone(a[2]) or ns.QuestDone(b[2])) then k = i; break end
end
ns.JumpTo(lg, k)
assert(ns.StepIndex() == k, "on three accepts in a row")
local function anyText(t) for _, fs in ipairs(fonts) do if tostring(rawget(fs, "_text") or ""):find(t, 1, true) then return true end end end
local skipped, nextUp = ns.StepTitle(lg.steps[k + 1]), ns.StepTitle(lg.steps[k + 2])
state.done[lg.steps[k + 1][2]] = true; ns.UpdateGuide()
assert(not anyText(skipped) and anyText(nextUp), "done step left out of the upcoming list")
-- a grind note no longer holds the guide once the quest after it is done
assert(ns.Passed({ steps = { { "note", text = "Grind" }, { "accept", lg.steps[k + 1][2] } } }, 1), "grind note passed")
state.done[lg.steps[k + 1][2]] = nil
-- steps you can't do don't hold the guide: handing in a quest you never picked up (joined mid-route), or picking up
-- one whose prerequisite you never did (The Stagnant Oasis 877 needs The Forgotten Pools 870)
assert(ns.Unreachable({ "turnin", 870 }) == "not in your quest log", "turn-in of a quest you don't have")
state.log[870] = true; assert(ns.Unreachable({ "turnin", 870 }) == nil, "turn-in of a quest you have"); state.log[870] = nil
state.level = 20
assert(tostring(ns.Unreachable({ "accept", 877 })):find("needs The Forgotten Pools first", 1, true), "pickup without its prerequisite")
-- a hand-in counts at once, even before the game's completed flag catches up, so the follow-up's pickup stays
fire("QUEST_TURNED_IN", 870)
assert(ns.Unreachable({ "accept", 877 }) == nil and ns.QuestDone(870), "follow-up pickup open right after the hand-in")
state.level = 1
local gs = { kind = "leveling", id = "t:unreach", steps = { { "turnin", 99999901 }, lg.steps[1] } }
ns.Q[99999901] = { "Never had it", 1, 1, 0, 0, {}, {}, nil, false, {} }
ns.Follow(gs); assert(ns.StepIndex() >= 2, "guide moves past a hand-in you can't do")
ns.Q[99999901] = nil
local said = {}; print = function(m) said[#said + 1] = m end
ns.Follow(lg)
SlashCmdList.SOIPATH("check")
print = function() end
assert(#said >= 3 and said[1]:find("^SoI: step " .. k) and said[2]:find("game says not started", 1, true), "/soi check lists the next quest steps: " .. tostring(said[2]))

-- progress saved on an older route (regenerated data moves every step) starts over from your level
state.level = 30
ns.Char().progress[lg.id] = { step = 5, skipped = {} } -- no signature: saved before this check existed
ns.Follow(lg)
assert(ns.StepIndex() > 5 and (lg.steps[ns.StepIndex()].lvl or 1) >= 30, "stale progress dropped, restarted at level 30: " .. ns.StepIndex())
local p = ns.Char().progress[lg.id]; p.step = 7; ns.Follow(lg)
assert(ns.StepIndex() >= 7 and ns.StepIndex() < 40, "matching progress kept")
state.level = 1
-- a picked zone survives /reload
local zmap = lg.steps[1].map
ns.Follow(ns.ZoneGuide(zmap)); assert(ns.Char().view == "zone:" .. zmap)
ns.current = nil; fire("PLAYER_LOGIN")
assert(ns.Guide() and ns.Guide().kind == "zone" and ns.Guide().map == zmap, "zone guide rebuilt at login")
ns.Follow(lg)
-- Classic clients without C_QuestLog.IsComplete: fall back to the objectives (a missing function stopped the guide)
local realIsComplete = C_QuestLog.IsComplete
C_QuestLog.IsComplete = nil
state.obj[790] = { { text = "a: 1/1", finished = true }, { text = "b: 2/2", finished = true } }
assert(ns.QuestComplete(790) == true, "all objectives done = complete")
state.obj[790][2].finished = false
assert(ns.QuestComplete(790) == false, "one open objective = not complete")
assert(ns.IsDone({ "complete", 790 }, lg) == false, "complete step checks without IsComplete")
C_QuestLog.IsComplete = realIsComplete; state.obj[790] = nil
-- party: status only goes out when level or step changed (it went out after every kill)
inGroup = true
local n0 = #sent; ns.SendStatus(true); local n1 = #sent; ns.SendStatus(true)
assert(#sent == n1 and n1 <= n0 + 1, "unchanged status not resent")
inGroup = false

-- auto accept / turn in: only the guide's quests, hand-ins first, not with Shift, not when turned off, a reward
-- choice waits for you
ns.Follow(lg)
local accId, tinId
for _, st in ipairs(lg.steps) do
  if st[1] == "accept" and not accId then accId = st[2] end
  if st[1] == "turnin" and not tinId then tinId = st[2] end
end
did = {}
npc.gossipAvail = { { questID = 999999 }, { questID = accId } }; npc.gossipActive = { { questID = tinId, isComplete = true } }
fire("GOSSIP_SHOW"); assert(did[1] == "handin " .. tinId, "gossip: hands in the guide's finished quest first: " .. tostring(did[1])
  .. " auto=" .. tostring(ns.QuestOpt("autoAccept")) .. " tin=" .. tostring(tinId) .. " guide=" .. tostring(ns.Guide() and ns.Guide().id))
npc.gossipActive = {}; fire("GOSSIP_SHOW"); assert(did[2] == "pick " .. accId, "then picks up the guide's quest")
npc.gossipAvail = { { questID = 999999 } }; fire("GOSSIP_SHOW"); assert(#did == 2, "a quest the guide doesn't ask for is left alone")
npc.avail = { "Not ours", ns.QuestName(accId) }; fire("QUEST_GREETING"); assert(did[3] == "pick#2", "greeting window: matched by title")
npc.questID = accId; fire("QUEST_DETAIL"); assert(did[4] == "accept " .. accId, "accepts the guide's quest")
npc.questID = 999999; fire("QUEST_DETAIL"); assert(#did == 4, "not the guide's quest: not accepted")
npc.questID, npc.completable = tinId, true; fire("QUEST_PROGRESS"); assert(did[5] == "complete " .. tinId, "hands in")
npc.choices = 1; fire("QUEST_COMPLETE"); assert(did[6] == "reward 1", "the only reward is taken")
npc.choices = 3; fire("QUEST_COMPLETE"); assert(#did == 6, "a reward choice whose items aren't loaded yet waits for you")
shift = true; npc.questID = accId; fire("QUEST_DETAIL"); assert(#did == 6, "Shift: hands off"); shift = false
ns.Char().autoQuest = false; fire("QUEST_DETAIL"); assert(#did == 6, "a save from before the split, turned off: still off"); ns.Char().autoQuest = nil
ns.Char().autoAccept = false; fire("QUEST_DETAIL"); assert(#did == 6, "auto accept off")
npc.questID = tinId; fire("QUEST_PROGRESS"); assert(did[7] == "complete " .. tinId, "turn-in still on with accept off"); table.remove(did)
ns.Char().autoAccept, ns.Char().autoTurnIn = nil, false; fire("QUEST_PROGRESS"); assert(#did == 6, "auto turn-in off"); ns.Char().autoTurnIn = nil
npc.questID = accId
fire("QUEST_DETAIL"); assert(did[7] == "accept " .. accId, "on by default")

-- reward choice (warrior): the biggest upgrade your class can use, else what sells best
items = {
  robe = { price = 100, loc = "INVTYPE_ROBE", class = 4, sub = 1, stats = { ITEM_MOD_INTELLECT_SHORT = 5 } },
  mail = { price = 50, loc = "INVTYPE_CHEST", class = 4, sub = 3, stats = { ITEM_MOD_STRENGTH_SHORT = 4, ITEM_MOD_STAMINA_SHORT = 3 } },
  plate = { price = 300, loc = "INVTYPE_CHEST", class = 4, sub = 4, stats = { ITEM_MOD_STRENGTH_SHORT = 10 } },
  worn = { price = 1, loc = "INVTYPE_CHEST", class = 4, sub = 3, stats = { ITEM_MOD_STRENGTH_SHORT = 20 } },
  ringA = { price = 5, loc = "INVTYPE_FINGER", class = 4, sub = 0, stats = { ITEM_MOD_STRENGTH_SHORT = 3 } },
  ringOld = { price = 1, loc = "INVTYPE_FINGER", class = 4, sub = 0, stats = { ITEM_MOD_STRENGTH_SHORT = 5 } },
  wand = { price = 900, loc = "INVTYPE_RANGEDRIGHT", class = 2, sub = 19, stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 } },
}
npc.rewards = { "robe", "mail", "plate" }
state.level = 20
local pick, why = ns.BestReward(3); assert(pick == 2 and why == "upgrade", "mail strength chest, not the caster robe or plate below 40: " .. tostring(pick))
state.level = 40
pick = ns.BestReward(3); assert(pick == 3, "plate at 40")
equipped[5] = "worn"
pick, why = ns.BestReward(3); assert(pick == 3 and why == "sells best", "nothing beats what you wear: highest sell price")
equipped[5] = nil
npc.rewards = { "ringA", "wand" }; equipped[11], equipped[12] = "ringOld", nil
pick, why = ns.BestReward(2); assert(pick == 1 and why == "upgrade", "a ring beats an empty ring slot; a warrior can't use a wand however much it sells for")
npc.rewards = { "robe", "nope" }
assert(ns.BestReward(2) == nil, "an item not loaded yet: let the player choose")
npc.rewards = { "robe", "mail", "plate" }; state.level = 20
npc.questID, npc.choices = tinId, 3; fire("QUEST_COMPLETE")
assert(did[#did] == "reward 2", "auto turn-in takes the upgrade: " .. tostring(did[#did]))
-- reward settings: choice off = you pick; no upgrade = the most valuable (fallback on) or you pick (off); "always the
-- most valuable" takes the priciest even with an upgrade there, whatever the other two say
local nd = #did
ns.Char().autoReward = false; fire("QUEST_COMPLETE"); assert(#did == nd, "reward choice off: you pick"); ns.Char().autoReward = nil
equipped[5] = "worn"
fire("QUEST_COMPLETE"); assert(did[#did] == "reward 3", "no upgrade: the most valuable: " .. tostring(did[#did])); nd = #did
ns.Char().rewardVendor = false; fire("QUEST_COMPLETE"); assert(#did == nd, "no upgrade, fallback off: you pick"); ns.Char().rewardVendor = nil
equipped[5] = nil
ns.Char().rewardUpgrade = false; fire("QUEST_COMPLETE"); assert(#did == nd, "upgrades off, always off: you pick")
ns.Char().rewardAlways = true; fire("QUEST_COMPLETE"); assert(did[#did] == "reward 3", "always: the most valuable")
ns.Char().rewardUpgrade = nil; fire("QUEST_COMPLETE"); assert(did[#did] == "reward 3" and #did == nd + 2, "always beats an upgrade (2)")
ns.Char().rewardAlways = nil
-- weights follow the spec: Arms takes Strength, Protection Stamina; crit rating counts per 1% (14 = 1% = 10 Strength)
items.strItem = { price = 1, loc = "INVTYPE_LEGS", class = 4, sub = 3, stats = { ITEM_MOD_STRENGTH_SHORT = 6 } }
items.staItem = { price = 1, loc = "INVTYPE_LEGS", class = 4, sub = 3, stats = { ITEM_MOD_STAMINA_SHORT = 8 } }
items.critItem = { price = 1, loc = "INVTYPE_LEGS", class = 4, sub = 3, stats = { ITEM_MOD_CRIT_RATING_SHORT = 14 } }
npc.rewards = { "strItem", "staItem" }
ns.TalentChoose("arms"); assert(ns.RewardSpec("WARRIOR") == "arms" and ns.BestReward(2) == 1, "Arms: Strength")
ns.TalentChoose("protection"); assert(ns.RewardSpec("WARRIOR") == "protection" and ns.BestReward(2) == 2, "Protection: Stamina")
ns.TalentChoose("auto")
npc.rewards = { "strItem", "critItem" }; assert(ns.BestReward(2) == 2, "1% crit (14 rating) beats 6 Strength")
npc.rewards, npc.choices, equipped[11] = {}, 0, nil; state.level = 1

-- quest item button: Lazy Peons (5441) gives you the Foreman's Blackjack (16114) to use on sleeping peons
local lp; for i, st in ipairs(lg.steps) do if st[1] == "complete" and st[2] == 5441 then lp = i end end
state.log[5441] = true; ns.JumpTo(lg, lp)
assert(ns.Step()[2] == 5441, "on the Lazy Peons step")
assert(ns.UpdateItemButton() == nil, "item not in bags: no button")
bags[16114] = 1
assert(ns.UpdateItemButton() == nil, "item without a Use: effect: no button")
usable[16114] = "Smack"
assert(ns.UpdateItemButton() == 16114, "usable quest item offered")
iconFails = true; assert(ns.UpdateItemButton() == 16114, "the client failing on the icon: still offered"); iconFails = false
local btn; for _, f in ipairs(frames) do if rawget(f, "_attr_type") == "item" then btn = f end end
assert(btn and btn._attr_item == "item:16114" and btn._shown == true, "secure button set to the item")
combat = true; bags[16114] = 0
assert(ns.UpdateItemButton() == nil and btn._attr_item == "item:16114" and btn._shown == true, "in combat: nothing changes")
combat = false; fire("PLAYER_REGEN_ENABLED")
assert(rawget(btn, "_attr_item") == nil and btn._shown == false, ("after combat: the queued change applies (item %s shown %s step %s)"):format(tostring(btn._attr_item), tostring(btn._shown), tostring(ns.Step() and ns.Step()[2])))
state.log[5441] = nil; usable[16114] = nil

-- minimap dots: offset math (north up, west left; the rotating minimap turns your facing up), range, and drawing
local mx, my = ns.MinimapOffset(0, 0, 100, 0, 200, 100, 0, false); assert(math.abs(mx) < 1e-9 and math.abs(my - 50) < 1e-9, "north: straight up")
mx, my = ns.MinimapOffset(0, 0, 0, 100, 200, 100, 0, false); assert(math.abs(mx + 50) < 1e-9 and math.abs(my) < 1e-9, "west: left")
assert(ns.MinimapOffset(0, 0, 300, 0, 200, 100, 0, false) == nil, "beyond the minimap's range: no dot")
mx, my = ns.MinimapOffset(0, 0, 0, 100, 200, 100, math.pi / 2, true); assert(math.abs(mx) < 1e-9 and math.abs(my - 50) < 1e-9, "rotating minimap, facing west: west is up")
local realWorld2 = C_Map.GetWorldPosFromMapPos
C_Map.GetWorldPosFromMapPos = function(_, p) return 1, { x = -p.y * 1000, y = -p.x * 1000 } end -- 1 map % = 10 yd
state.log[788] = true; ns.JumpTo(lg, (function() for i, st in ipairs(lg.steps) do if st == boar then return i end end end)())
assert(ns.Step() == boar, "on the boar step")
ns.Tick() -- the once-a-second re-pick runs on an objective step
local b1 = ns.Objectives(boar)[1].pts[1]
for _, pt in ipairs(ns.Objectives(boar)[1].pts) do pt.w = nil end
mapPos = { b1[1] / 100, b1[2] / 100 }
local nDots = ns.UpdateMinimapPins()
assert(nDots >= 1 and nDots <= 8, "dots for the spots within range: " .. nDots)
mapPos = { 50, 50 }
assert(ns.UpdateMinimapPins() == 0, "far away: no dots")
mapPos = nil; C_Map.GetWorldPosFromMapPos = realWorld2; state.log[788] = nil

-- arrow on objective steps: holds one spot on the way, stops steering in the hunting area, re-picks after you leave
local rs = { "complete", 788, map = 1411, x = 5, y = 5, spots = { "p 30,0 0,40 Mottled Boar" } }
mapPos = { 0.2, 0 }
local _, tx, ty, _, here = ns.ObjectiveTarget(rs); assert(tx == 30 and ty == 0 and not here, "on the way: nearest spot")
mapPos = { 0.1, 0.2 }
_, tx, ty, _, here = ns.ObjectiveTarget(rs); assert(tx == 30 and ty == 0 and not here, "the other spot got closer: arrow holds its spot")
mapPos = { 0.26, 0 }
_, tx, ty, _, here = ns.ObjectiveTarget(rs); assert(here, "within 6% of a spot: in the hunting area")
mapPos = { 0.22, 0 }
_, tx, ty, _, here = ns.ObjectiveTarget(rs); assert(here and tx == 30, "8% away: still in the area (leaves at 9%)")
mapPos = { 0.02, 0.3 }
_, tx, ty, _, here = ns.ObjectiveTarget(rs); assert(not here and tx == 0 and ty == 40, "left the area: nearest open spot again")
mapPos = nil
-- a big zone (Feralas: 1% is ~70 yards across, ~46 down): the area is measured in yards, so Camp Mojache's inn isn't
-- "in the area" of the Woodpaw camp spot at 72.3,40 (it was within 6% of it)
do
  local realW = C_Map.GetWorldPosFromMapPos
  C_Map.GetWorldPosFromMapPos = function(ui, p) return 1, { x = -p.y * 4600, y = -p.x * 7000 } end
  local fs = { "complete", 2862, map = 1444, x = 70, y = 51, spots = { "p 72.3,40 70.5,51.4 Woodpaw Gnoll Mane" } }
  mapPos = { 0.757, 0.443 }
  local _, _, _, _, inArea = ns.ObjectiveTarget(fs); assert(not inArea, "Camp Mojache's inn: not in the Woodpaw area")
  mapPos = { 0.730, 0.410 }
  _, _, _, _, inArea = ns.ObjectiveTarget(fs); assert(inArea, "60 yards from the camp: in the area")
  mapPos = nil; C_Map.GetWorldPosFromMapPos = realW
end

-- class training is a question, never a route step: asked when new spells are due; Train now = one-step detour to
-- the nearest trainer and back to the route; Not now = asked again two levels later; Settings turns it off
for _, st in ipairs(lg.steps) do assert(st[1] ~= "classtrain", "training is not part of the route") end
local function button(text) for _, f in ipairs(frames) do local l = rawget(f, "label")
  if l and rawget(l, "_text") == text then return f end end end
ns.Follow(lg); ns.Char().trainedAt, ns.Char().trainSnooze = nil, nil
assert(not ns.AskTraining(3), "nothing to train below level 4")
assert(ns.AskTraining(4), "level 4: asked")
local titleShown; for _, fs in ipairs(fonts) do if tostring(rawget(fs, "_text") or ""):find("New level 4 spells", 1, true) then titleShown = true end end
assert(titleShown, "prompt names the level")
local nn = button("Not now"); nn._OnMouseUp(nn, "LeftButton")
assert(ns.Guide() == lg, "Not now: the route carries on")
assert(not ns.AskTraining(5), "not asked again the next level")
assert(ns.AskTraining(6), "asked again two levels later")
local tn = button("Train now"); tn._OnMouseUp(tn, "LeftButton")
local d = ns.Guide()
assert(d.kind == "detour" and ns.Step()[1] == "classtrain" and ns.StepTitle(ns.Step()):find("level 6 spells", 1, true), "Train now: detour to train")
assert(ns.StepWhere(ns.Step()):find(ns.ClassTrainers.WARRIOR.H[1][1], 1, true), "detour points at a warrior trainer")
assert(not ns.AskTraining(6), "not asked while already on the way")
IsTradeskillTrainer = function() return true end
state.level = 6; fire("TRAINER_SHOW")
assert(ns.Guide() == d, "a profession trainer doesn't count")
IsTradeskillTrainer = function() return false end
fire("TRAINER_SHOW")
assert(ns.Char().trainedAt == 6 and ns.Guide() == lg, "class trainer opened: back on the route")
assert(not ns.AskTraining(7), "just trained: nothing due at 7")
assert(ns.AskTraining(8), "due again at 8"); button("Not now")._OnMouseUp(button("Not now"), "LeftButton")
ns.Char().trainPrompt = false
assert(not ns.AskTraining(12), "turned off in Settings: never asked")
ns.Char().trainPrompt = nil
state.level = 1; ns.Char().trainedAt, ns.Char().trainSnooze = nil, nil
''')
print("recommended at 39:", L.eval("(function() local t = {} for _, r in ipairs(ns.Recommend(39).dungeons) do t[#t+1] = r.d.name .. \" ~\" .. r.level end; local q = {} for _, d in ipairs(ns.Dungeons) do if d.name == \"Gnomeregan\" then for _, id in ipairs(d.quests) do if ns.Eligible(id, 2, 1) then q[#q+1] = ns.Q[id][2] .. \":\" .. ns.Q[id][1] end end end end; return table.concat(t, \", \") .. \" | gnome horde: \" .. table.concat(q, \"; \") end)()"))
# every texture the addon points at ships with it, as a 32-bit TGA with power-of-two sides (what the client loads)
import struct
code = "".join((root / f).read_text(encoding="utf-8") for f in files if f.endswith(".lua") and "/Data/" not in f) + (root / "SoI_Path.toc").read_text(encoding="utf-8")  # IconTexture too
textures = set(re.findall(r'Interface[\\/]+AddOns[\\/]+SoI_Path[\\/]+([\w\\/]+)(?![\w-]*\.ttf)', code))
# fonts ship too (a missing font file leaves text blank in game); today none: text uses the chat box's font
fonts = re.findall(r'Interface[\\/]+AddOns[\\/]+SoI_Path[\\/]+([\w\\/-]+\.ttf)', code)
assert all(root.joinpath(*re.split(r'[\\/]+', f)).exists() for f in fonts), f"fonts: {fonts}"
assert any(t.endswith("arrow") for t in textures), f"arrow texture not referenced: {textures}"
assert any(t.endswith("icon") for t in textures), f"addon icon not referenced: {textures}"
# glyphs are named in code (ns.Glyph / ns.IconButton) and live in Media/ui
glyphs = set(re.findall(r'ns\.(?:Glyph|IconButton)\([^,()]+,\s*"(\w+)"', code))
glyphs |= set(re.findall(r'\{ "(\w+)", (?:C\.\w+|GREEN) \}', code))  # Hub.lua's CARET table
glyphs |= set(re.findall(r'PAGE_GLYPH = \{[^}]*\}', code)[0].split('"')[1::2]) - {"Class quests"}
glyphs |= set(re.findall(r'Media\\\\ui\\\\(\w+):', code))  # inline |T glyphs (the Lua source doubles the backslashes)
assert {"gear", "chevron", "check", "chevdown", "close", "search", "dungeons"} <= glyphs, f"glyphs used: {glyphs}"
textures |= {"Media/ui/" + g for g in glyphs}
for tex in textures:
    if root.joinpath(*re.split(r'[\\/]+', tex)).is_dir(): continue  # the glyph folder itself
    p = root.joinpath(*re.split(r'[\\/]+', tex)).with_suffix(".tga")
    assert p.exists(), f"missing texture {p}"
    w, h, bpp = struct.unpack("<HHB", p.read_bytes()[12:17])
    assert bpp == 32 and w & (w - 1) == 0 and h & (h - 1) == 0, f"{p}: {w}x{h} {bpp}-bit"
L.execute(r"""
-- Zygor/RestedXP-style steps: pickups/hand-ins at one NPC and objectives in one area share a step
local g = ns.LevelingGuide("speed")
local groups, of = ns.Groups(g)
local multi, covered = 0, 0
for n, grp in ipairs(groups) do
  assert(grp.to - grp.from <= 5, "at most 6 goals per step")
  for j = grp.from, grp.to do assert(of[j] == n, "step -> group index"); covered = covered + 1 end
  if grp.to > grp.from then
    multi = multi + 1
    local a, b = g.steps[grp.from], g.steps[grp.to]
    assert(a.map == b.map, "a step stays on one map")
  end
end
assert(covered == #g.steps and multi > 20, ("every step in one group; %d multi-goal steps"):format(multi))
GROUPS_INFO = ("%d steps -> %d grouped steps"):format(#g.steps, #groups)
-- sections cover the route in order, each a zone guide
local secs, prev = ns.Sections(g), 0
for _, sec in ipairs(secs) do assert(sec.from == prev + 1 and sec.to >= sec.from, "sections tile the route"); prev = sec.to end
assert(prev == #g.steps and #secs >= 5, "sections cover every step")
assert(ns.SectionAt(g, 1) == secs[1] and ns.SectionAt(g, #g.steps) == secs[#secs], "section lookup")
GROUPS_INFO = GROUPS_INFO .. (", %d zone guides"):format(#secs)
-- cut by zone: nearly every guide is one zone (a route that tours several zones in a row keeps a few mixed ones)
local single = 0
for _, sec in ipairs(secs) do if #sec.maps == 1 then single = single + 1 end end
assert(single >= #secs * 0.8, ("%d of %d guides are one zone"):format(single, #secs))
-- the guide picker lists every section and picking one jumps the route there
state.level = 1
ns.Follow(g)
local entries = ns.PickerEntries("leveling")
local picked
picked = entries[2 + 3] -- after the YOUR ROUTE header and the mode switch: one row per section, in order
assert(picked[1]:find(ns.SectionName(secs[3]), 1, true), "third row is the third section")
assert(picked, "picker lists the route's third zone")
local sectionRows = 0
for _, e in ipairs(entries) do if e[3] and e[1]:match("%(%d+%-%d+%)$") then sectionRows = sectionRows + 1 end end
assert(sectionRows >= #secs, "picker lists every route section")
picked[3]()
assert(ns.Guide() == g and ns.StepIndex() >= secs[3].from, "picking a section jumps the route there")
if ns.PickerShown() then ns.TogglePicker() end
ns.TogglePicker(); assert(ns.PickerShown(), "+ opens the picker"); ns.TogglePicker(); assert(not ns.PickerShown(), "+ again closes it")
for _, c in ipairs(ns.PICKER_CATS) do ns.TogglePicker(c[1]); assert(ns.PickerShown(), c[1]) end; ns.TogglePicker()
for _, e in ipairs(ns.PickerEntries("leveling")) do assert(not e[1]:find("Open options", 1, true), "the picker is for guides, not the options") end
assert(#ns.PickerEntries("Dungeons") > 0 and #ns.PickerEntries("professions") > 0, "dungeon and profession guides in the picker")
-- the current step's goals all show in the card, done ones checked
local grp = groups[of[ns.StepIndex()]]
ns.UpdateGuide()
local function anyText(t) for _, fs in ipairs(fonts) do if tostring(rawget(fs, "_text") or ""):find(t, 1, true) then return true end end end
assert(anyText(ns.QuestName(g.steps[grp.from][2] or 0)) or g.steps[grp.from][2] == nil, "card shows the step's first goal")
assert(anyText("ReadyCheck") or anyText("QuestIcon"), "goal lines carry icons")
""")


L.execute(r"""
local g = ns.LevelingGuide("speed")
-- hand-ins name who takes the quest back (Quests.lua field 12): on the location line and the arrow
local tin
for _, st in ipairs(g.steps) do if st[1] == "turnin" and ns.TurnInNpc(st[2]) and st.x then tin = st; break end end
assert(tin, "a route hand-in with a known turn-in NPC")
assert(ns.StepWhere(tin):find(ns.TurnInNpc(tin[2]), 1, true), "hand-in location names the NPC")
assert(ns.StepNpc(tin) == ns.TurnInNpc(tin[2]), "step NPC for a hand-in")
-- before you have a quest its objectives are listed by name; with it, the quest log's lines
local cs
for _, st in ipairs(g.steps) do local o = st[1] == "complete" and ns.Objectives(st); if o and #o >= 2 and o[1].name ~= "" and o[2].name ~= "" then cs = st; break end end
local o1, o2 = ns.Objectives(cs)[1].name, ns.Objectives(cs)[2].name
state.log[cs[2]] = nil
local pre = ns.ObjectiveLines(cs)
assert(pre:find(o1, 1, true) and pre:find(o2, 1, true), "objective names before the quest is taken")
assert(ns.ObjectiveLines(cs, true):find(o1 .. ", " .. o2, 1, true), "brief: one comma-joined line")
state.log[cs[2]] = true; state.obj[cs[2]] = { { text = o1 .. " slain: 1/5", finished = false } }
assert(ns.ObjectiveLines(cs):find("1/5", 1, true) and ns.ObjectiveLines(cs, true) == "", "with the quest: log progress, none in brief")
-- sticky: a quest in your log whose objective step comes later on this map shows under the current step
local groups, of = ns.Groups(g)
local ci
for n = 1, #g.steps do if g.steps[n] == cs then ci = n end end
local sec = ns.SectionAt(g, ci)
local before
for n = ci - 1, sec.from, -1 do
  local st = g.steps[n]
  if st.map == cs.map and of[n] ~= of[ci] then before = n; break end
end
assert(before, "a step before the objective on the same map")
state.complete[cs[2]] = false
local sticky = ns.StickyLines(g, before, groups[of[before]])
assert(sticky:find(ns.QuestName(cs[2]), 1, true) and sticky:find("1/5", 1, true), "later objective quest shows as sticky with progress")
state.complete[cs[2]] = true
assert(not ns.StickyLines(g, before, groups[of[before]]):find(ns.QuestName(cs[2]), 1, true), "finished quests aren't sticky")
state.log[cs[2]] = nil; state.obj[cs[2]] = nil; state.complete[cs[2]] = nil
""")
L.execute(r"""
-- zone guides walk from where you stand: in Rog'Mar (Riverglades ~59, 46) the first step is at the hub, not the
-- north-east hills where the route's order put the next pickup; pickups still come before objectives and hand-ins
state.level = 40
mapPos = { 0.59, 0.46 }
local zg = ns.ZoneGuide(2548)
assert(#zg.steps >= 10, "Riverglades zone guide has steps: " .. #zg.steps)
local first = zg.steps[1]
assert((first.x - 59) ^ 2 + (first.y - 46) ^ 2 < 8 ^ 2, ("first step at the hub, got %.1f, %.1f"):format(first.x, first.y))
local seen = {}
local RANK = { accept = 1, complete = 2, turnin = 3 }
for _, st in ipairs(zg.steps) do
  local r = seen[st[2]]
  assert(not r or r <= RANK[st[1]], "quest " .. st[2] .. ": " .. st[1] .. " after a later step")
  seen[st[2]] = RANK[st[1]]
end
-- prerequisite hand-ins in the guide come before the follow-up's pickup
local pos = {}
for n, st in ipairs(zg.steps) do pos[st[1] .. st[2]] = pos[st[1] .. st[2]] or n end
for n, st in ipairs(zg.steps) do
  if st[1] == "accept" then
    for _, list in ipairs({ ns.Q[st[2]][6], ns.Q[st[2]][7] }) do
      for _, pre in ipairs(list) do assert(not pos["turnin" .. pre] or pos["turnin" .. pre] < n, "prerequisite handed in first") end
    end
  end
end
mapPos = nil; state.level = 1
""")
L.execute(r"""
-- getting there: from Undercity to a quest in Arathi, go to the flight master, then fly; on a flight, "Flying to";
-- landed nearby, just the step; another continent, the zeppelin
assert(ns.TRAVEL.H and #ns.TRAVEL.H.flights >= 15 and #ns.TRAVEL.H.crossings >= 2, "Horde flight masters and zeppelins exported")
local realWorld, realBest = C_Map.GetWorldPosFromMapPos, bestMap
local OFF = { [1458] = { 0, 0, 0 }, [1417] = { 0, -3000, -5000 }, [1420] = { 0, 500, 500 }, [1411] = { 1, 0, 0 }, [1454] = { 1, 5000, 5000 } }
C_Map.GetWorldPosFromMapPos = function(ui, p) local o = OFF[ui]; if o then return o[1], { x = o[2] - 1000 * p.x, y = o[3] - 1000 * p.y } end end
ns.TravelReset(); assert(ns.NET and #ns.NET.flights > 300, "travel network loaded")
state.level = 40; ns.Char().taxi = { ["Michael Garrett"] = true, Urda = true }
bestMap, mapPos = 1458, { 0.2, 0.2 }
local leg = ns.TravelLeg(1417, 28.3, 63.4)
assert(leg and leg.map == 1458 and leg.text == "Go to the flight master at Undercity, Tirisfal, then fly to Hammerfall, Arathi", leg and leg.text)
mapPos = { 0.632, 0.486 }
leg = ns.TravelLeg(1417, 28.3, 63.4)
assert(leg and leg.map == 1417 and leg.text == "Fly to Hammerfall, Arathi", leg and leg.text)
UnitOnTaxi = function() return true end
leg = ns.TravelLeg(1417, 28.3, 63.4)
assert(leg and leg.text == "Flying to Hammerfall, Arathi", leg and leg.text)
UnitOnTaxi = function() return false end
bestMap, mapPos = 1417, { 0.73, 0.327 }
assert(ns.TravelLeg(1417, 28.3, 63.4) == nil, "landed: walk to the step")
ns.Char().taxi = { ["Michael Garrett"] = true }
bestMap, mapPos = 1458, { 0.632, 0.486 }
leg = ns.TravelLeg(1417, 28.3, 63.4)
assert(leg and leg.map == 1417 and leg.text == "Faster if you have the flight path at Hammerfall, Arathi", leg and leg.text)
ns.Char().taxiSeen = { [0] = true } -- after opening this continent's flight map, you'd know: no hint, no flight
assert(ns.TravelLeg(1417, 28.3, 63.4) == nil, "no flight to a flight path you don't have")
-- learning one: the game says "new flight path" while you stand at Urda
ERR_NEWTAXIPATH = "New flight path discovered!"
bestMap, mapPos = 1417, { 0.73, 0.327 }
fire("UI_INFO_MESSAGE", 0, "Something else"); assert(not (ns.Char().taxiNode or {})[17], "other messages don't learn")
fire("UI_INFO_MESSAGE", 0, ERR_NEWTAXIPATH); assert(ns.Char().taxiNode[17], "learned Hammerfall (node 17)")
-- hearth: bound at Hammerfall (the inn table), stone ready: from Undercity to Arathi hearthing beats flying
bestMap, mapPos = 1458, { 0.2, 0.2 }
assert(ns.INNS and ns.INNS["Hammerfall"] and ns.INNS["Undercity"], "inn table loaded")
local realBind = GetBindLocation; GetBindLocation = function() return "Hammerfall" end
bags[6948] = 1
leg = ns.TravelLeg(1417, 28.3, 63.4)
assert(leg and leg.hearth and leg.text == "Hearth to Hammerfall" and leg.map == 1417, leg and leg.text)
ns.travel = leg; assert(ns.StepItem() == 6948, "hearth leg: the Hearthstone goes on the item button"); ns.travel = nil
local realCd = GetItemCooldown; GetItemCooldown = function() return 50, 3600, 1 end
leg = ns.TravelLeg(1417, 28.3, 63.4); assert(not (leg or {}).hearth, "stone on cooldown: fly instead, got " .. tostring(leg and leg.text))
GetItemCooldown = realCd; GetBindLocation = function() return "Undercity" end
assert(not (ns.TravelLeg(1417, 28.3, 63.4) or {}).hearth, "bound at home: no point hearthing")
GetBindLocation, bags[6948] = realBind, nil
ns.Char().taxiSeen = nil
-- a race starts with its capital's flight path: the test Orc knows Doras without ever flying
ns.Char().taxi, ns.Char().taxiNode = {}, {}
assert(ns.TravelKnown(23) and not ns.TravelKnown(17), "start flight path (Orgrimmar, node 23) only")
leg = ns.TravelLeg(1411, 45, 10)
assert(leg and leg.text == "Go to Undercity: take the zeppelin to Orgrimmar" and leg.map == 1420, leg and leg.text)
mapPos = { 0.6074, 0.5887 }; bestMap = 1420
leg = ns.TravelLeg(1411, 45, 10)
assert(leg and leg.text == "Take the zeppelin to Orgrimmar (wait here; one about every 10 min)", leg and leg.text)
-- riding it dates the loop: last seen at the Undercity tower, at Orgrimmar's a ride (105 s) later; then the countdown
local clock = 100000
IsInGuild = function() return true end -- sightings go to the guild
GetServerTime = function() return clock end
ns.TravelWatch(); clock = clock + 10
bestMap, mapPos = 1411, { 0.5082, 0.1354 }; ns.TravelWatch()
assert(not next((SoIPathDB.departs or {})["?"] or {}), "10 s later at the other end: a portal or hearth, not the ride")
bestMap, mapPos = 1420, { 0.6074, 0.5887 }; ns.TravelWatch(); local left = clock
clock = clock + 105; bestMap, mapPos = 1411, { 0.5082, 0.1354 }; ns.TravelWatch()
local d = SoIPathDB.departs["?"]["zeppelin-orgrimmar-undercity"]
assert(d and d.seen == clock, "departure learned")
bestMap, mapPos = 1420, { 0.6074, 0.5887 }
clock = left + 612 * 3 - 300
leg = ns.TravelLeg(1411, 45, 10)
assert(leg and leg.text == "Take the zeppelin to Orgrimmar (next one leaves in 5:00)", leg and leg.text)
local sightingSent = false
for _, m in ipairs(sent) do if m:find("^D\tzeppelin%-orgrimmar%-undercity\t") then sightingSent = true end end
assert(sightingSent, "a new sighting is shared: share=" .. tostring(ns.ShareTravelOn()) .. " guild=" .. tostring(IsInGuild and IsInGuild()) .. " sent=" .. #sent)
clock = left + 612 * 3 - 100
leg = ns.TravelLeg(1411, 45, 10)
assert(leg and leg.text == "Take the zeppelin to Orgrimmar (it's in, leaves in 1:40)", leg and leg.text)
-- from the other end it leaves a ride + its wait later than here
bestMap, mapPos = 1411, { 0.5082, 0.1354 }
clock = left + 612 * 3 + 105 + 188 - 30
leg = ns.TravelLeg(1420, 60, 60)
assert(leg and leg.text == "Take the zeppelin to Undercity (it's in, leaves in 0:30)", leg and leg.text)
clock = left + 2 * 3600 -- one sighting on the data's loop is trusted for an hour
leg = ns.TravelLeg(1420, 60, 60)
assert(leg and leg.text:find("one about every", 1, true), "an unmeasured sighting expires after an hour: " .. (leg and leg.text or "nil"))
-- shared sightings: a newer one is taken, a future or older one isn't
local key = "zeppelin-orgrimmar-undercity"
local d0 = SoIPathDB.departs["?"][key]
ns.HandleTravelMessage(("D\t%s\t%d\t%d\t"):format(key, d0.epoch + 612, clock - 60))
assert(SoIPathDB.departs["?"][key].seen == clock - 60 and SoIPathDB.departs["?"][key].shared, "newer shared sighting taken")
ns.HandleTravelMessage(("D\t%s\t%d\t%d\t"):format(key, 1, clock + 3600))
assert(SoIPathDB.departs["?"][key].seen == clock - 60, "a sighting from the future is ignored")
ns.HandleTravelMessage(("D\t%s\t%d\t%d\t30"):format(key, 1, clock))
assert(SoIPathDB.departs["?"][key].seen == clock - 60, "an impossible loop length is ignored")
leg = ns.TravelLeg(1420, 60, 60)
assert(leg and leg.text:find("leaves in", 1, true), "timed again from the shared sighting: " .. (leg and leg.text or "nil"))
clock = left + 7 * 3600 -- old sightings expire (a restart resets the loops)
leg = ns.TravelLeg(1420, 60, 60)
assert(leg and leg.text:find("one about every", 1, true), leg and leg.text)
-- two of your own rides three loops apart measure the real loop (615 s here, the data says 612)
SoIPathDB.departs = nil; clock = 200000
local function ride()
  bestMap, mapPos = 1420, { 0.6074, 0.5887 }; ns.TravelWatch(); local l = clock
  clock = clock + 105; bestMap, mapPos = 1411, { 0.5082, 0.1354 }; ns.TravelWatch()
  return l
end
ride(); clock = 200000 + 615 * 3; ride()
local m = SoIPathDB.departs["?"][key]
assert(m.loop and math.abs(m.loop - 615) < 0.01, "loop measured: " .. tostring(m.loop))
GetServerTime, SoIPathDB.departs, IsInGuild = nil, nil, nil
bestMap, mapPos = 1420, { 0.6074, 0.5887 }
-- the window and arrow follow along on the tick
ns.Tick(); ns.UpdateGuide()
C_Map.GetWorldPosFromMapPos, bestMap, mapPos, state.level = realWorld, realBest, nil, 1
UnitOnTaxi = nil; ns.Char().taxi, ns.Char().taxiNode = nil, nil; ns.TravelReset(); ns.Tick()
""")
L.execute(r"""
-- walking between zones: from Dun Morogh to Loch Modan the arrow leads to a crossing (a pass), not over the hills;
-- standing at it, through to the other side; with no way through (no crossings placed), straight as before
local realWorld, realBest, realPos = C_Map.GetWorldPosFromMapPos, bestMap, mapPos
local OFF = { [1426] = { 0, 0, 0 }, [1432] = { 0, 0, -3000 }, [1417] = { 0, 4000, 0 } }
C_Map.GetWorldPosFromMapPos = function(ui, p) local o = OFF[ui]; if o then return o[1], { x = o[2] - 1000 * p.x, y = o[3] - 1000 * p.y } end end
ns.TravelReset(); state.level = 40
bestMap, mapPos = 1426, { 0.5, 0.5 }
local leg = ns.TravelLeg(1432, 50, 50)
assert(leg and leg.map == 1426 and leg.text == "Walk to the way into Map1432", leg and leg.text)
local c
for _, x in ipairs(ns.NET.crossings) do if x[1][1] == 1432 and x[2][1] == 1426 then c = x end end
mapPos = { c[2][2] / 100, c[2][3] / 100 }
leg = ns.TravelLeg(1432, c[1][2], c[1][3])
assert(leg and leg.map == 1432 and leg.text == "Go through to Map1432", leg and leg.text)
-- partway through, past the near end, while the game still says the zone behind you (Orgrimmar's gate: your map is
-- Orgrimmar a while after the gate): on to the far end, not back to the near one
local _, A = C_Map.GetWorldPosFromMapPos(1426, { x = c[2][2] / 100, y = c[2][3] / 100 })
local _, B = C_Map.GetWorldPosFromMapPos(1432, { x = c[1][2] / 100, y = c[1][3] / 100 })
local P = { x = A.x + 0.4 * (B.x - A.x), y = A.y + 0.4 * (B.y - A.y) }
mapPos = { -P.x / 1000, -P.y / 1000 } -- back into map 1426's coordinates
leg = ns.TravelLeg(1432, c[1][2], c[1][3])
assert(leg and leg.map == 1432 and leg.text == "Go through to Map1432", "partway through: " .. tostring(leg and leg.text))
-- just past the far end, the game still saying the zone behind you: on from there, not back through it
local len = math.sqrt((B.x - A.x) ^ 2 + (B.y - A.y) ^ 2)
local Q = { x = B.x + (B.x - A.x) * 60 / len, y = B.y + (B.y - A.y) * 60 / len }
mapPos = { -Q.x / 1000, -Q.y / 1000 }
leg = ns.TravelLeg(1432, 50, 50)
assert(not (leg and leg.text:find("Walk to the way into", 1, true)), "just past it: " .. tostring(leg and leg.text))
assert(ns.TravelLeg(1417, 50, 50) == nil, "no crossing to Arathi in this little world: walk straight")
C_Map.GetWorldPosFromMapPos, bestMap, mapPos, state.level = realWorld, realBest, realPos, 1
ns.TravelReset()
""")
L.execute(r"""
-- free mode: the quests in your log as a guide; the zone you're in first, only those quests' objective/hand-in steps
local g = ns.LevelingGuide("completionist")
local a, b
for _, s in ipairs(g.steps) do
  if s[1] == "complete" and not a then a = s
  elseif s[1] == "complete" and a and s.map ~= a.map and not b then b = s end
end
local realLog = state.log; state.log = { [a[2]] = true, [b[2]] = true }
local realBest = bestMap; bestMap = b.map
local lg = ns.LogGuide()
assert(lg.kind == "zone" and lg.id == "log" and #lg.steps >= 2, "log guide built: " .. #lg.steps)
for _, s in ipairs(lg.steps) do
  assert(s[2] == a[2] or s[2] == b[2], "only quests in the log")
  assert(s[1] == "complete" or s[1] == "turnin", "no pickups for quests you have")
end
assert(lg.steps[1].map == b.map, "the zone you're in comes first")
local found
for _, e in ipairs(ns.PickerEntries("leveling")) do if e[1]:find("Everything in my log") then found = e end end
assert(found and found[2]:find("steps"), "picker offers the quest log")
state.log, bestMap = realLog, realBest
""")
L.execute(r"""
-- talents (test character: Warrior): without the trait API, the pick for your level and no card line (can't tell
-- whether the point is spent); with it, the first pick you don't have yet, shown while a point is unspent
local b = ns.TalentBuild()
assert(b and #b.picks >= 30 and b.tree == 1117 and b.url:find("^https://"), "Warrior build loaded")
state.level = 15
local p, i = ns.TalentNext()
assert(i == 6 and p == b.picks[6] and ns.TalentLine() == nil, "fallback: level 15 = pick 6, no card line")
local have = {}
C_ClassTalents = { GetActiveConfigID = function() return 7 end }
local unspentPts = 1
C_Traits = { GetNodeInfo = function(cfg, node) return { activeRank = have[node] or 0 } end,
  GetTreeCurrencyInfo = function(cfg, tree) assert(tree == 1117); return { { quantity = unspentPts, spent = 0 } } end }
p, i = ns.TalentNext()
assert(i == 1 and p == b.picks[1], "nothing taken: the first pick")
assert(ns.TalentLine():find(b.picks[1][2], 1, true), "card line names it")
have[b.picks[1][1]] = b.picks[1][3]
p, i = ns.TalentNext()
assert(p[1] ~= b.picks[1][1] or p[3] > b.picks[1][3], "after taking it: a later pick")
do -- talent window marks: the next pick flagged, a taken one not marked, each with the level the build takes it
  local marks = ns.TalentMarks()
  local nxt = marks[p[1]]
  assert(nxt and nxt.next and nxt.level == 9 + select(2, ns.TalentNext()), "the next pick is marked with its level")
  local n = 0; for _, m in pairs(marks) do if m.next then n = n + 1 end end
  assert(n == 1, "exactly one next pick")
end
unspentPts = 0; assert(ns.TalentLine() == nil, "no point waiting: no line")
-- the live tree wins: the first talent sits on another node id in your client, found by name
have = {}
C_ClassTalents.GetActiveConfigID = function() return 8 end
C_Traits.GetTreeNodes = function() return { 900 } end
C_Traits.GetNodeInfo = function(cfg, node) return { activeRank = have[node] or 0, entryIDs = { 5 } } end
C_Traits.GetEntryInfo = function() return { definitionID = 6 } end
C_Traits.GetDefinitionInfo = function() return { overrideName = b.picks[1][2] } end
have[900] = b.picks[1][3]
p = ns.TalentNext()
assert(p ~= b.picks[1], "taken on the renumbered node: not offered again")
ns.TalentList()
-- the spec you play (options title bar): no tree from the client = no spec; then the spec column with most points
assert(ns.LiveSpec() == nil, "the tree id isn't the client's: no spec")
C_Traits.GetConfigInfo = function() return { treeIDs = { 1117 } } end
C_Traits.GetGroupDisplayInfoByTreeID = function() return { { groupID = 31, displayName = "Arms", orderIndex = 1 },
  { groupID = 32, displayName = "Fury", orderIndex = 2 }, { groupID = 33, displayName = "Protection", orderIndex = 3 } } end
local spentBy = {}
C_Traits.GetGroupCurrencyInfo = function(cfg, ids)
  local out = {}
  for _, id in ipairs(ids) do out[#out + 1] = { traitNodeGroupID = id, currencyInfos = { { spent = spentBy[id] or 0 } } } end
  return out
end
assert(ns.LiveSpec() == nil, "no points spent: no spec")
spentBy = { [31] = 4, [33] = 21 }; assert(ns.LiveSpec() == "Protection", "most points: Protection")
ns.ShowHub("Overview")
local chip; for _, f in ipairs(fonts) do if tostring(rawget(f, "_text") or ""):find("Protection", 1, true) then chip = true end end
assert(chip, "the options title bar shows the spec")
C_ClassTalents, C_Traits = nil, nil; state.level = 1
-- several builds per class: the default, a chosen spec, or the one your spent points match
local builds = ns.TalentBuilds()
local cur, why = ns.TalentBuild()
assert(cur.spec == "Arms" and why == "default", "Warrior default: Arms")
local seen
for _, e in ipairs(ns.PickerEntries("talents")) do if e[1] == "Arms" then seen = e end end
assert(seen and seen[2]:find("following"), "picker lists the talent builds")
if #builds >= 2 then
  local other = builds[1].spec == "Arms" and builds[2] or builds[1]
  ns.TalentChoose(other.spec:sub(1, 3):lower())
  cur, why = ns.TalentBuild(); assert(cur == other and why == "chosen", "chose " .. other.spec)
  ns.TalentChoose("auto"); assert(ns.TalentBuild().spec == "Arms", "auto: back to the default")
  -- spent points that are the other build's first picks: auto follows it
  C_ClassTalents = { GetActiveConfigID = function() return 9 end }
  local r = {}
  for i = 1, 12 do local p = other.picks[i]; r[p[2]] = math.max(r[p[2]] or 0, p[3]) end
  local arms = ns.TALENTS.WARRIOR.builds[1].spec == "Arms" and ns.TALENTS.WARRIOR.builds[1] or ns.TALENTS.WARRIOR.builds[2]
  C_Traits = { GetTreeNodes = function() return {} end, GetNodeInfo = function(cfg, node)
    for _, b in ipairs(builds) do for _, p in ipairs(b.picks) do if p[1] == node then return { activeRank = r[p[2]] or 0 } end end end
    return { activeRank = 0 } end }
  cur, why = ns.TalentBuild()
  assert(cur == other and why == "matches your talents", "auto follows the spec your points match: " .. cur.spec)
  C_ClassTalents, C_Traits = nil, nil
end
-- the Events and Reputations pages draw a row per guide; following one from the hub puts it in the guide window
local texts = function() local t = {} for _, f in ipairs(fonts) do t[#t + 1] = tostring(rawget(f, "_text") or "") end return table.concat(t, " | ") end
ns.ShowHub("Events"); assert(texts():find("Lunar Festival", 1, true), "Events page lists Lunar Festival")
ns.ShowHub("Reputations"); assert(texts():find("Timbermaw Hold", 1, true), "Reputations page lists Timbermaw Hold")
-- the search box works from any page: typing shows the search results, a nav page clears it
do
  local box; for _, f in ipairs(frames) do if rawget(f, "_OnTextChanged") and rawget(f, "_OnEscapePressed") then box = f end end
  ns.ShowHub("Settings")
  box:SetText("lunar"); box._OnTextChanged(box)
  assert(texts():find("Search: \"lunar\"", 1, true) and texts():find("Lunar Festival", 1, true), "search from Settings finds Lunar Festival: " .. texts():sub(1, 600))
  ns.ShowHub("Overview"); assert(box:GetText() == "" and ns.HubPage() == "Overview", "opening a page clears the search")
end
local tm; for _, g in ipairs(ns.ListGuides("Reputations")) do if g.name == "Timbermaw Hold" then tm = g end end
local cur0 = ns.Guide(); ns.Follow(tm); assert(ns.Guide() == tm and ns.Step(), "following a reputation guide"); ns.Follow(cur0)
-- pair guides are offered under both of their skills (Herbalism + Alchemy under Herbalism and Alchemy; ours,
-- Cooking with Fishing, under Cooking and Fishing)
ns.ShowHub("Professions")
-- every profession starts folded (but the followed one): unfold each by its exact name
local function unfold(name)
  for _, f in ipairs(frames) do
    local h = rawget(f, "_OnMouseUp")
    if h and f._shown ~= false and rawget(f, "caretKind") == "closed" then
      for _, k in ipairs({ "t", "title" }) do
        local t = rawget(f, k)
        if t and rawget(t, "_text") == name then h(f, "LeftButton"); return true end
      end
    end
  end
end
for _, s in ipairs({ "Alchemy", "Herbalism", "Cooking", "Fishing" }) do unfold(s) end
local pairRows, fishRows = 0, 0
for _, f in ipairs(fonts) do
  local t = tostring(rawget(f, "_text") or "")
  if t == "Follow Herbalism + Alchemy 1-300" then pairRows = pairRows + 1 end
  if t:find("Cooking 1-300 with Fishing", 1, true) then fishRows = fishRows + 1 end
end
assert(pairRows >= 2, "Herbalism + Alchemy under both skills: " .. pairRows)
assert(fishRows >= 1, "Cooking with Fishing listed")
-- Settings lists only your class's specs (the test character is a Warrior) plus Automatic; clicking one chooses it
ns.ShowHub("Settings")
local titles = {}
for _, f in ipairs(frames) do
  local t = rawget(f, "title")
  if t and f._shown ~= false and rawget(f, "caretKind") then titles[tostring(rawget(t, "_text"))] = f end
end
assert(titles.Automatic and titles.Arms and titles.Fury and titles.Protection, "Warrior specs and Automatic listed")
assert(not titles.Frost and not titles.Holy and not titles.Combat, "no other class's specs")
rawget(titles.Fury, "_OnMouseUp")(titles.Fury, "LeftButton")
assert(ns.Char().talentSpec == "Fury" and ns.TalentBuild().spec == "Fury", "chosen in Settings")
ns.TalentChoose("auto")
""")
L.execute(r"""
-- a trip for a quest you can't do (a skipped chain) is passed when the next quest you can do is elsewhere;
-- kept when the next one is at the same place
local realWorld4 = C_Map.GetWorldPosFromMapPos
C_Map.GetWorldPosFromMapPos = function(_, p) return 0, { x = p.x * 6000, y = p.y * 6000 } end -- 1 map % = 60 yd
state.level = 40
local g = { steps = {
  { "goto", map = 1434, x = 31.5, y = 29.8, text = "Hearth to Innkeeper Thulbek" },
  { "turnin", 598, map = 1434, x = 32.3, y = 27.7 },  -- not in your log: out of reach
  { "accept", 2932, map = 1434, x = 27, y = 77.1 } } } -- doable, across the zone
assert(ns.Unreachable(g.steps[2]) and not ns.Unreachable(g.steps[3]), "setup: 598 out of reach, 2932 doable")
assert(ns.Passed(g, 1), "hearth for a skipped quest: passed")
g.steps[3].x, g.steps[3].y = 32.2, 27.9
assert(not ns.Passed(g, 1), "next doable quest at the same place: kept")
C_Map.GetWorldPosFromMapPos = realWorld4; state.level = 1
""")
L.execute(r"""
-- /soi verify: talents by name and max rank against the live tree, flight masters from the flight map, all saved
local said, realPrint = {}, print
print = function(s) said[#said + 1] = tostring(s) end
local arms = ns.TalentBuild()
C_ClassTalents = { GetActiveConfigID = function() return 11 end }
C_Traits = { GetTreeNodes = function(tree) assert(tree == 4242, "the config's own tree"); return { 1 } end,
  GetConfigInfo = function(cfg) return { treeIDs = { 4242 } } end, -- the game's tree id wins over our stored 1117
  GetNodeInfo = function() return { activeRank = 0, maxRanks = arms.picks[1][4] + 1, entryIDs = { 5 }, posX = 1, posY = 2 } end,
  GetEntryInfo = function() return { definitionID = 6 } end,
  GetDefinitionInfo = function() return { overrideName = arms.picks[1][2] } end }
local realWorld3 = C_Map.GetWorldPosFromMapPos
C_Map.GetWorldPosFromMapPos = function(_, p) return 1, { x = p.x * 1000, y = p.y * 1000 } end
GetTaxiMapID = function() return 1414 end
local n23 = ns.NET.nodes[23]
C_TaxiMap = { GetAllTaxiNodes = function() return {
  { nodeID = 23, name = "Orgrimmar", position = { x = n23[2] / 100, y = n23[3] / 100 } },
  { nodeID = 11, name = "Undercity", position = { x = ns.NET.nodes[11][2] / 100 + 0.1, y = ns.NET.nodes[11][3] / 100 } },
  { nodeID = 99999, name = "Somewhere New", position = { x = 0.5, y = 0.5 } } } end }
fire("TAXIMAP_OPENED")
ns.Verify()
print = realPrint
local v = SoIPathDB.verify
assert(v.talents, "verify output:\n" .. table.concat(said, "\n"))
local t = v.talents.WARRIOR
assert(t.tree == 4242 and t.fromClient and #t.nodes == 1 and t.nodes[1].max == arms.picks[1][4] + 1, "live tree saved")
local text = table.concat(said, "\n")
assert(text:find("ranks here", 1, true) and text:find("is not in your tree", 1, true), "talent problems named:\n" .. text)
assert(v.taxi[23] and not v.taxi[23].off and not v.taxi[23].missing, "a flight master where we have it")
assert(v.taxi[11].off == 100 and v.taxi[99999].missing, "moved and missing flight masters")
assert(text:find("Somewhere New [99999] is not in our data", 1, true) and text:find("100 yd", 1, true), "taxi lines")
assert(text:find("icons: all load", 1, true) and text:find("maps (", 1, true) and not text:find("error:"), text)
-- a client with C_Spell.GetSpellName and no GetSpellInfo (names by spell id): the tree isn't "empty"
local realGSI = GetSpellInfo
GetSpellInfo, C_Spell = nil, { GetSpellName = function(id) return id == 77 and arms.picks[1][2] or nil end }
C_Traits.GetDefinitionInfo = function() return { overrideName = "", spellID = 77 } end
print = function() end; ns.Verify(); print = realPrint
t = SoIPathDB.verify.talents.WARRIOR
assert(#t.nodes == 1 and t.nodes[1].name == arms.picks[1][2] and t.api.GetSpellName and not t.api.GetSpellInfo, "named by C_Spell")
-- with no names at all, verify still saves why and which calls the client has
C_Spell = nil; print = function() end; ns.Verify(); print = realPrint
t = SoIPathDB.verify.talents.WARRIOR
assert(t.problem and t.problem:find("no talents we can name", 1, true) and t.api.GetTreeNodes, tostring(t.problem))
GetSpellInfo = realGSI
C_Map.GetWorldPosFromMapPos = realWorld3; C_ClassTalents, C_Traits, C_TaxiMap, GetTaxiMapID = nil, nil, nil, nil
SoIPathDB.verify = nil
""")
L.execute(r"""
-- guides end (Zygor / RestedXP): the route stops at the end of the guide (section) you're in, shows no step, and
-- offers where to go next; the next guide on the route comes first while you still have quests there
ns.SetMode("speed"); local g = ns.LevelingGuide("speed"); local secs = ns.Sections(g)
state.done, state.log, state.level = {}, {}, g.steps[secs[2].from].lvl or 1
ns.JumpTo(g, secs[1].from)
for j = secs[1].from, secs[1].to do local st = g.steps[j]; if st[2] and st[1] ~= "level" then state.done[st[2]] = true end end
ns.Refresh(true)
assert(ns.GuideEnded(g) and ns.Step() == nil, "end of the first guide: no step, step " .. ns.GuideStep(g))
ns.ShowGuideWindow(); ns.UpdateGuide()
assert(not select(3, ns.GuideScroll()), "no scrollbar on the end card")
local nx = ns.NextGuides(g)
assert(#nx >= 1 and nx[1][2]:find("next on your route", 1, true), tostring(nx[1] and nx[1][2]))
ns.ShowGuideWindow(); ns.UpdateGuide()
nx[1][3]()
assert(not ns.GuideEnded(g) and ns.Step() and ns.GuideStep(g) >= secs[2].from, "following the next guide")
-- the steps list scrolls within the guide: the stub window fits no rows, so the bar shows and runs to the guide's end
ns.UpdateGuide()
local p0, max0, on = ns.GuideScroll()
assert(on and p0 == 0 and max0 > 0, "scrollbar when the guide's steps don't fit")
assert(ns.GuideScroll(-3) == 3 and ns.GuideScroll(-1000) == max0 and ns.GuideScroll(1000) == 0, "wheel stays within the guide")
-- jumping to any route guide (hub rows, picker) lands in that guide's own zone, not on the trip that led into it
-- from wherever the route was (Riverglades' rows put you at a flight master in Hillsbrad); and a Back hold is cleared
local inZone = 0
for n, sec in ipairs(secs) do
  ns.Char().progress[g.id].hold = 99999
  ns.JumpTo(g, sec.from)
  local s, ended = ns.Step(), ns.GuideEnded(g)
  if s and not ended and s.map then
    local ok = false
    for _, m in ipairs(sec.maps) do if m == s.map then ok = true end end
    -- a flight leg after the section's own quests have begun is part of it (fly back from the next zone's flight master)
    if not ok and s[1] == "goto" then
      for j = sec.from, ns.GuideStep(g) - 1 do if g.steps[j][2] and g.steps[j][1] ~= "level" then ok = true; break end end
    end
    assert(ok or s.map == nil, ("guide %d (%s): jumped to a step on map %s"):format(n, ns.SectionName(sec), tostring(s.map)))
    inZone = inZone + 1
  end
  assert(not ns.Char().progress[g.id].hold, "a jump clears the Back hold")
end
assert(inZone >= #secs / 2, "jumps checked: " .. inZone)
ns.JumpTo(g, secs[2].from)
-- picking a guide with nothing doable says so (on screen and in chat) instead of quietly going back to the route
ns.lastNothing = nil
local lunar2; for _, gg in ipairs(ns.ListGuides("Events")) do if gg.name == "Lunar Festival" then lunar2 = gg end end
local was, doneWas = state.level, state.done; state.done = {}
for _, st in ipairs(lunar2.steps) do state.done[st[2]] = true end -- every quest of it handed in
ns.ResetProgress(lunar2); ns.Follow(lunar2)
assert(ns.Guide() ~= lunar2 and ns.lastNothing and ns.lastNothing:find("Lunar Festival", 1, true)
  and ns.lastNothing:find("event", 1, true), tostring(ns.lastNothing))
state.level, state.done = was, doneWas
-- a zone counts only quests whose chain starts there (or that you have): every open zone's guide has a doable step
state.level = 41; ns.Follow(g)
for _, z in ipairs(ns.OpenZones()) do
  local zg = ns.ZoneGuide(z.map)
  local doable = false
  for _, s in ipairs(zg.steps) do if not ns.Unreachable(s) and not ns.IsDone(s, zg) then doable = true; break end end
  assert(doable, z.name .. " is listed as open but its guide has nothing doable")
end
state.level = 1
-- switching guides: every starter, list and profession guide either becomes the guide you follow or says why not
-- (Lockpicking's first step once crashed the switch halfway)
state.level = 41
for _, gg in ipairs(ns.guides) do
  if gg.kind == "starter" or gg.kind == "list" or gg.kind == "profession" then
    ns.lastNothing = nil
    local ok, err = pcall(ns.Follow, gg)
    assert(ok, "following " .. gg.name .. " failed: " .. tostring(err))
    assert(ns.Guide() == gg or ns.lastNothing, gg.name .. ": no switch and no word why")
  end
end
-- a route guide with nothing open to you (all handed in): "nothing to do here yet", not "done"
local route = ns.LevelingGuide()
local s3 = ns.Sections(route)[3]
local doneWas2 = state.done; state.done = {}
for j = 1, s3.to do local st = route.steps[j]; if st[2] and st[1] ~= "level" then state.done[st[2]] = true end end
ns.lastNothing = nil; ns.JumpTo(route, s3.from)
assert(ns.GuideEnded(route) and route.emptyJump == s3 and ns.lastNothing and ns.lastNothing:find("nothing in", 1, true), tostring(ns.lastNothing))
ns.ShowGuideWindow(); ns.UpdateGuide()
state.done, state.level = doneWas2, 1
ns.ResetProgress(route); ns.Follow(route)
-- size: one scale for every window (Settings pills, /soi size); saved for the account
local function scaledTo(v) local n = 0 for _, fr in ipairs(frames) do if rawget(fr, "_scale") == v then n = n + 1 end end return n end
SlashCmdList.SOIPATH("size 130")
assert(math.abs(ns.UIScale() - 1.3) < 1e-9 and SoIPathDB.uiScale == 1.3, "size 130%")
assert(scaledTo(1.3) >= 6, "guide, hub, arrow, item button and the questions scale: " .. scaledTo(1.3))
ns.SetUIScale(9); assert(ns.UIScale() == 0.8, "kept to a sane range")
ns.ShowHub("Settings")
local pressed = false
for _, fr in ipairs(frames) do
  local l, h = rawget(fr, "label") or rawget(fr, "t"), rawget(fr, "_OnMouseUp")
  if l and h and rawget(l, "_text") == "150%" and not pressed then h(fr, "LeftButton"); pressed = true end
end
assert(pressed and ns.UIScale() == 1.5, "the 150% button: " .. ns.UIScale())
ns.SetUIScale(1)
-- the chat box's font, once known, is the addon's font
local realChat = ChatFrame1
ChatFrame1 = { GetFont = function() return "Fonts\\chatfont.ttf", 14, "" end }
ns.UseChatFont(); assert(ns.FONT == "Fonts\\chatfont.ttf" and ns.FONT_HEAD == ns.FONT, ns.FONT)
ChatFrame1 = realChat; state.done, state.level = {}, 1; ns.ResetProgress(g)
""")
L.execute(r"""
-- events: the calendar says what's on today; its guide is offered once per month; the faire by the location named
local dayEvents = { { title = "Lunar Festival", calendarType = "HOLIDAY" } }
local holidayInfo = {}
C_DateAndTime = { GetCurrentCalendarTime = function() return { year = 2027, month = 2, monthDay = 3 } end }
C_Calendar = { GetMonthInfo = function() return { year = 2027, month = 2 } end,
  GetNumDayEvents = function(off, day) assert(off == 0 and day == 3); return #dayEvents end,
  GetDayEvent = function(_, _, i) return dayEvents[i] end, GetHolidayInfo = function(_, _, i) return holidayInfo[i] end }
ns.ReadCalendar()
local byName = {}; for _, g in ipairs(ns.ListGuides("Events")) do byName[g.name] = g end
assert(ns.EventOn(byName["Lunar Festival"]) and not ns.EventOn(byName["Hallow's End"]), "Lunar Festival is on")
local guideWas, levelWas = ns.Guide(), state.level; state.level = 60 -- event quests need a real level
assert(ns.AskEvents(), "asked about the Lunar Festival")
local asked = false
for _, f in ipairs(frames) do
  local l, h = rawget(f, "label"), rawget(f, "_OnMouseUp")
  if l and h and rawget(l, "_text") == "Follow its guide" then h(f, "LeftButton"); asked = true end
end
assert(asked and ns.Guide() == byName["Lunar Festival"], "Follow its guide follows it: clicked " .. tostring(asked) .. ", following " .. tostring(ns.Guide() and ns.Guide().name) .. " step " .. ns.GuideStep(byName["Lunar Festival"]))
ns.Follow(guideWas); state.level = levelWas
assert(not ns.AskEvents(), "asked once a month")
dayEvents = { { title = "Darkmoon Faire", calendarType = "HOLIDAY" } }; holidayInfo = { { description = "The faire is in Mulgore." } }
ns.ReadCalendar()
assert(ns.EventOn(byName["Darkmoon Faire (Mulgore)"]) and not ns.EventOn(byName["Darkmoon Faire (Elwynn Forest)"]), "faire by location")
-- the calendar lists the faire in both places (it did in game): one faire (your continent's), one question a month
dayEvents = { { title = "Darkmoon Faire", calendarType = "HOLIDAY" }, { title = "Darkmoon Faire", calendarType = "HOLIDAY" } }
holidayInfo = { { description = "Mulgore" }, { description = "Elwynn Forest" } }
ns.ReadCalendar()
local faires = (ns.EventOn(byName["Darkmoon Faire (Mulgore)"]) and 1 or 0) + (ns.EventOn(byName["Darkmoon Faire (Elwynn Forest)"]) and 1 or 0)
assert(faires == 1, "one faire on, got " .. faires)
ns.Char().eventAsked = {}
assert(ns.AskEvents(), "asked about the faire")
for _, fr in ipairs(frames) do local l, h = rawget(fr, "label"), rawget(fr, "_OnMouseUp"); if l and h and rawget(l, "_text") == "Not now" and fr._shown ~= false then h(fr, "LeftButton") end end
assert(not ns.AskEvents(), "the faire is asked about once a month, whichever place")
C_Calendar, C_DateAndTime = nil, nil; ns.ReadCalendar()
""")
print(L.eval("GROUPS_INFO"))

# the talent converter refuses builds the game wouldn't allow
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "planner"))
import talents as TAL
def refused(picks):
    try: TAL.check({"class": "WARRIOR", "picks": [{"level": 10 + i, "talent": n} for i, n in enumerate(picks)]})
    except AssertionError: return True
    return False
war = [x for x in TAL.TREES["WARRIOR"]["talents"]]
one = next(x for x in war if x["row"] == 1)
deep = next(x for x in war if x["row"] >= 3)
assert refused([one["name"]] * (one["ranks"] + 1)), "a talent past its ranks"
assert refused([deep["name"]]), "a talent in a row that isn't open yet"
assert refused(["No Such Talent"]), "a misspelled talent"
assert not refused([one["name"]]), "a plain first pick is fine"
# /soi verify checks every icon in Media/ui
glyphs = set(re.findall(r'"(\w+)"', re.search(r"GLYPHS = \{(.*?)\}", (root / "Verify.lua").read_text(encoding="utf-8"), re.S).group(1)))
assert glyphs == {p.stem for p in (root / "Media" / "ui").glob("*.tga")}, glyphs
# every arrow style has its texture (tools/make_arrow.py)
for style in re.findall(r'\{ "(arrow\w*)", "', (root / "Arrow.lua").read_text(encoding="utf-8")):
    assert (root / "Media" / f"{style}.tga").exists(), style
# one version everywhere: both .toc files and the newest CHANGES.md section (CLAUDE.md "Versions")
tocv = {re.search(r"^## Version: (.*)$", p.read_text(encoding="utf-8"), re.M).group(1).strip()
        for p in (root / "SoI_Path.toc", root.parent / "SoI_Path_Professions" / "SoI_Path_Professions.toc")}
assert len(tocv) == 1, tocv
ver = tocv.pop()
assert re.fullmatch(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)", ver), ver
top = re.search(r"^## (\S+)", (root.parent / "CHANGES.md").read_text(encoding="utf-8"), re.M).group(1)
assert top == ver, ("newest CHANGES.md section", top, "but the .toc files say", ver)
# every version section has its Added / Changed / Fixed parts, and nothing else
changes = (root.parent / "CHANGES.md").read_text(encoding="utf-8").replace("\r\n", "\n")
for sub in re.findall(r"^### (.+)$", changes, re.M):
    assert sub in ("Added", "Changed", "Fixed", "Removed"), ("CHANGES.md: unknown part", sub)
# CurseForge's changelog (CHANGELOG-LATEST.md, tools/changelog_latest.py) is the newest sections of CHANGES.md, word for word
latest = (root.parent / "CHANGELOG-LATEST.md").read_text(encoding="utf-8").replace("\r\n", "\n")
secs = [s.rstrip("\n") for s in re.split(r"(?m)^(?=## )", changes) if s.startswith("## ")]
got = [s.rstrip("\n") for s in re.split(r"(?m)^(?=## )", latest) if s.startswith("## ")]
assert got and got == secs[:len(got)], "CHANGELOG-LATEST.md is out of date: run python -I tools/changelog_latest.py"
assert latest.startswith(f"# SoI - Trailblazer {ver}\n"), "CHANGELOG-LATEST.md title names the current version"
# the CurseForge build (.pkgmeta) ships only the two addon folders: every other top-level file must be ignored
import subprocess
pkg = (root.parent / ".pkgmeta").read_text(encoding="utf-8")
ignored = set(re.findall(r"^  - (\S+)$", pkg.split("ignore:")[1].split("\n\n")[0], re.M))
tracked = {l.split("/")[0] for l in subprocess.run(["git", "ls-files"], cwd=root.parent, capture_output=True, text=True, check=True).stdout.splitlines()}
assert {t for t in tracked if not t.startswith(".")} - ignored == {"SoI_Path", "SoI_Path_Professions", "LICENSE.md"}, tracked - ignored
# the top-level LICENSE.md lands in SoI_Path/ in the package, so it must be the same file
assert (root.parent / "LICENSE.md").read_bytes() == (root / "LICENSE.md").read_bytes()
assert re.search(r"^package-as: SoI_Path$", pkg, re.M) and "SoI_Path/SoI_Path: SoI_Path" in pkg and "SoI_Path/SoI_Path_Professions: SoI_Path_Professions" in pkg
L.execute('''
-- a hand-in shows the game's yellow ? only once the quest is ready; before that the grey one
state.complete[99001] = false
assert(ns.GoalIcon({ "turnin", 99001 }, false):find("IncompleteQuestIcon", 1, true), "not ready: grey ?")
state.complete[99001] = true
assert(ns.GoalIcon({ "turnin", 99001 }, false):find("ActiveQuestIcon", 1, true), "ready: yellow ?")
assert(ns.GoalIcon({ "turnin", 99001 }, true):find("ReadyCheck-Ready", 1, true), "done: tick")
state.complete[99001] = nil
-- specialisations: a Horde blacksmith gets no Alliance steps; the choice is a step; only the chosen one's quests remain
local bs; for _, g in ipairs(ns.guides) do if g.variant == "blacksmithing" then bs = ns.UnpackRoute(g) end end
assert(bs and #bs.steps > 100, "blacksmithing guide loads")
local choose, armorQ, weaponQ, allianceStep
for _, s in ipairs(bs.steps) do
  if s[1] == "spec" and not choose then choose = s end
  if s.fac == "A" and not allianceStep then allianceStep = s end
  if s.spec == 9788 and s.fac ~= "A" and s[1] == "accept" and not armorQ then armorQ = s end
  if s.spec == 9787 and s.fac ~= "A" and s[1] == "accept" and not weaponQ then weaponQ = s end
end
assert(choose and armorQ and weaponQ and allianceStep, "spec step, both branches and Alliance-only steps")
assert(ns.IsDone(allianceStep, bs), "Alliance steps are passed for the Horde")
assert(not ns.IsDone(choose, bs) and ns.IsDone(armorQ, bs) and ns.IsDone(weaponQ, bs), "nothing chosen: the choice waits, both branches hidden")
assert(ns.ProfessionDetail(bs, choose):find("Okothos Ironrager", 1, true) and not ns.ProfessionDetail(bs, choose):find("Grumnus", 1, true),
  "the choice lists the Horde trainers only: " .. ns.ProfessionDetail(bs, choose))
ns.SetProfSpec(ns.SpecIds(choose), 9788)
assert(ns.IsDone(choose, bs) and not ns.IsDone(armorQ, bs) and ns.IsDone(weaponQ, bs), "Armorsmith picked: its quests, not Weaponsmith's")
assert(ns.StepPlace(choose)[1] == "Okothos Ironrager", "the arrow goes to the picked trainer")
local realIPS = IsPlayerSpell
IsPlayerSpell = function(id) return id == 9787 end -- learned Weaponsmith in game: that wins over the pick
assert(ns.ProfSpec(ns.SpecIds(choose)) == 9787 and ns.IsDone(armorQ, bs), "learned beats picked")
IsPlayerSpell = realIPS; ns.SetProfSpec(ns.SpecIds(choose), nil)
-- fishing steps say where to cast (a fish school or Nat Pagle), with a lure tip
local fg; for _, g in ipairs(ns.guides) do if g.name == "Fishing 1-300" then fg = ns.UnpackRoute(g) end end
local barrens; for _, s in ipairs(fg.steps) do if s[1] == "fish" and s.to == 150 then barrens = s end end
assert(barrens and barrens.at and ns.StepWhere(barrens):find("The Barrens", 1, true) and barrens.note:find("Nightcrawlers", 1, true),
  "Barrens fishing step has a spot and a lure tip: " .. tostring(barrens and ns.StepWhere(barrens)))
-- the second addon switched off in the AddOns list: the Professions page says so
local realInfo = GetAddOnInfo
GetAddOnInfo = function(name) return name, name, "", false, "DISABLED" end
ns.ShowHub("Professions")
local warned = false
for _, f in ipairs(fonts) do if tostring(rawget(f, "_text") or ""):find("Trailblazer: Professions", 1, true) then warned = true end end
assert(warned, "disabled Professions addon is reported")
GetAddOnInfo = realInfo
ns.ShowHub("Professions")
-- your own waypoints come before the guide's target, in order; /soi way adds one on the map you're on
local rwp, rbest = C_Map.GetWorldPosFromMapPos, C_Map.GetBestMapForUnit
C_Map.GetWorldPosFromMapPos = function(map, v) return 1, { x = v.x * 1000, y = v.y * 1000 } end
C_Map.GetBestMapForUnit = function() return 1411 end
ns.ClearWaypoints()
ns.SetArrow(1411, 50, 50, "the guide's place")
assert(select(2, ns.ArrowTarget()) == "the guide's place", "guide target")
assert(ns.AddWaypoint(1411, 10, 10, "Mailbox"))
ns.WayCommand("45.2, 33.1 The inn")
assert(#ns.Waypoints() == 2 and ns.Waypoints()[2].name == "The inn" and ns.Waypoints()[2].x == 45.2, "/soi way x y name")
assert(select(2, ns.ArrowTarget()):find("Mailbox", 1, true) and select(2, ns.ArrowTarget()):find("1 of 2", 1, true), "first waypoint shown")
ns.SetArrow(1411, 60, 60, "next step") -- a new step doesn't take the arrow from your waypoint
assert(select(2, ns.ArrowTarget()):find("Mailbox", 1, true), "waypoint keeps the arrow")
ns.RemoveWaypoint(1); assert(select(2, ns.ArrowTarget()):find("The inn", 1, true), "on to the next")
ns.WayCommand("clear"); assert(#ns.Waypoints() == 0 and select(2, ns.ArrowTarget()) == "next step", "cleared: back to the guide")
ns.WayCommand("500 1"); assert(#ns.Waypoints() == 0, "off-map coordinates are refused")
ns.SetArrowStyle("arrow_dart"); assert(ns.ArrowStyle() == "arrow_dart"); ns.SetArrowStyle("arrow"); assert(SoIPathDB.arrowStyle == nil)
-- the path line: your waypoints, then the guide's target, then the next steps on that map; marks per style
ns.AddWaypoint(1411, 10, 10, "A"); ns.AddWaypoint(1412, 20, 20, "elsewhere")
local pp = ns.PathPoints(1411)
assert(pp[1][1] == 10 and pp[2][1] == 60, "waypoint first, then the guide's target: " .. #pp)
for _, p in ipairs(pp) do assert(not (p[1] == 20 and p[2] == 20), "other maps' points are left out") end
assert(#ns.PathMarks(0, 0, 140, 0, "dots") == 10 and #ns.PathMarks(0, 0, 160, 0, "dashes") == 10, "dots every 14 px, dashes every 16")
assert(#ns.PathMarks(0, 0, 100, 0, "line") == 1 and #ns.PathMarks(0, 0, 100, 0, "off") == 0)
local dm = ns.PathMarks(0, 0, 160, 0, "dashes")[1]; assert(dm[3] - dm[1] == 9, "a dash is 9 px")
ns.UpdatePath()
-- you on the world map shown: the path starts at you, in every style (your y was lost and every style errored)
worldMapID, mapPos = 1411, { 0.3, 0.4 }
for _, st in ipairs({ "dots", "dashes", "line" }) do
  ns.SetPathStyle(st); assert(ns.UpdateMapPath(true) > 0, "world map path with you on it: " .. st)
end
worldMapID, mapPos = 0, nil
ns.SetPathStyle("off"); assert(ns.PathStyle() == "off"); ns.SetPathStyle("dots"); assert(SoIPathDB.pathStyle == nil)
ns.ClearWaypoints()
-- tabs: every guide you follow opens one; each keeps its place; closing the followed one goes back to the next
ns.Char().tabs, ns.Char().arrow2 = nil, nil
local route = ns.LevelingGuide(); ns.ResetProgress(route); ns.Follow(route); ns.UpdateGuide()
local fish; for _, g in ipairs(ns.guides) do if g.name == "Fishing 1-300" then fish = g end end
ns.Follow(fish); ns.UpdateGuide()
local open = ns.OpenGuides()
assert(#open == 2 and open[1] == route and open[2] == fish, "two tabs: the route and Fishing")
-- the second arrow: the route's next step while you follow Fishing
ns.SetSecondArrow(route)
local s2 = ns.UpdateSecondArrow()
assert(s2 and not ns.IsDone(s2, route), "second arrow on the route's next step: following " .. tostring(ns.Guide() and ns.Guide().name) .. " at " .. ns.GuideStep(route) .. "/" .. #route.steps .. " lvl " .. tostring(route.steps[ns.GuideStep(route)] and route.steps[ns.GuideStep(route)][1]))
ns.Follow(route); assert(ns.UpdateSecondArrow() == nil, "no second arrow for the guide you already follow")
ns.Follow(fish)
ns.CloseTab(fish)
assert(ns.Guide() == route and #ns.OpenGuides() == 1, "closing the followed tab goes back to the route")
-- the tab strip shows even with one tab (for the +); a lone tab has no X
ns.UpdateGuide()
local lone; for _, fr in ipairs(frames) do if rawget(fr, "guide") == route and rawget(fr, "x") then lone = fr end end
assert(lone and lone:IsShown() and not lone.x:IsShown(), "one tab, shown, without an X")
ns.Char().tabs, ns.Char().arrow2 = nil, nil
C_Map.GetWorldPosFromMapPos, C_Map.GetBestMapForUnit = rwp, rbest
-- at 60 the speed route is over; completionist goes on while it has quests left
local lvl0 = state.level; state.level = 60
assert(ns.RouteFor("speed") == nil, "speed ends at 60")
assert(ns.RouteFor("completionist"), "completionist keeps going at 60")
local cg = ns.LevelingGuide("completionist"); local after = 0
for _, s in ipairs(cg.steps) do if s[1] == "turnin" and (s.lvl or 0) >= 60 then after = after + 1 end end
assert(after > 0 and #cg.steps > #ns.LevelingGuide("speed").steps, "completionist has quests after 60, and more steps than speed")
state.level = lvl0
-- death helper: corpse vs Spirit Healer (run at 7 yd/s; sickness 10 min from level 11), and the arrow follows it
-- a whole update as a ghost, with GetMapPosFromWorldPos returning (map id, position) like the client does
do
  local rw, rb, rp, rd = C_Map.GetWorldPosFromMapPos, C_Map.GetBestMapForUnit, C_Map.GetMapPosFromWorldPos, C_DeathInfo
  C_Map.GetWorldPosFromMapPos = function(ui, p) return 1, { x = -p.y * 4000, y = -p.x * 6000 } end
  C_Map.GetBestMapForUnit = function() return 1413 end
  C_Map.GetMapPosFromWorldPos = function(cont, v, map) return map, { x = 0.42, y = 0.43 } end
  C_DeathInfo = { GetCorpseMapPosition = function() return { x = 0.9, y = 0.9 } end }
  mapPos = { 0.10, 0.10 }; ghost = true; ns.deathTarget = nil
  if ns.PlayerWorldFresh then ns.PlayerWorldFresh() end
  local ok, err = pcall(ns.DeathUpdate)
  assert(ok, "death update errored: " .. tostring(err))
  assert(ns.deathTarget and (ns.deathTarget[4] == "Spirit Healer" or ns.deathTarget[4] == "Your corpse"), "a ghost gets a target")
  ghost = false; ns.DeathCheck(); mapPos = nil
  C_Map.GetWorldPosFromMapPos, C_Map.GetBestMapForUnit, C_Map.GetMapPosFromWorldPos, C_DeathInfo = rw, rb, rp, rd
end
assert(ns.DeathDecide(300, 50, 7, 30) == "corpse", "a 43 s run beats 10 min of sickness")
assert(ns.DeathDecide(300, 50, 7, 8) == "healer", "no sickness through level 10: the nearer one")
assert(ns.DeathDecide(70, 40, 7, 8, "corpse") == "corpse", "a small difference doesn't flip the choice")
assert(ns.DeathDecide(nil, 50, 7, 30) == "healer", "corpse on another continent: the Spirit Healer")
assert(#ns.SPIRIT_HEALERS > 80, "Spirit Healer spawns loaded")
ns.deathTarget = { 1411, 40, 50, "Your corpse" }; ns.PointToStep()
assert(lastPin and lastPin.m == 1411, "a ghost's arrow goes to the corpse")
ns.deathTarget = nil; ns.PointToStep(); assert(lastPin.m ~= 1411 or ns.Step().map == 1411, "alive: the step's target again")
-- quest levels before names, after colour codes; never twice
local qid, q; for id, rec in pairs(ns.Q) do if rec[2] and rec[2] > 0 then qid, q = id, rec; break end end
assert(ns.WithQuestLevel(q[1], qid) == ("[%d] %s"):format(q[2], q[1]), ns.WithQuestLevel(q[1], qid))
assert(ns.WithQuestLevel("|cff000000" .. q[1], qid) == ("|cff000000[%d] %s"):format(q[2], q[1]), "level after the colour code")
assert(ns.WithQuestLevel(("[%d] %s"):format(q[2], q[1]), qid) == nil, "already has its level")
assert(ns.WithQuestLevel(q[1], qid, 33):find("^%[33%]"), "the level the window gives wins")
-- compact window: the current step only; off again brings the list back
local function rowsShown() local n = 0; for _, fr in ipairs(frames) do if rawget(fr, "num") and fr:IsShown() then n = n + 1 end end; return n end
ns.UpdateGuide(); local before = rowsShown()
ns.SetGuideOpt("compact", true); assert(rowsShown() == 0, "compact hides the step list")
ns.SetGuideOpt("compact", nil); assert(rowsShown() == before and before > 0, "off again: the list is back")
-- every profession guide: no step levels a skill past the cap you have there (train / book / quest raise it first),
-- and every rank's training says where (trainers) unless it's a book or quest
for _, g in ipairs(ns.guides) do
  if g.kind == "profession" then
    ns.UnpackRoute(g)
    local cap = {}
    for i, s in ipairs(g.steps) do
      local sk = s.skill or g.skill
      if s.cap and (s[1] == "train" or s[1] == "buy" or s[1] == "note") then cap[sk] = math.max(cap[sk] or 75, s.cap) end
      local art = s[1] == "turnin" and (s.note or ""):match("Artisan (%a[%a ]*%a)")
      if art then cap[art] = 300 end -- a quest that teaches Artisan (Clamlette Surprise: "It teaches Artisan Cooking.")
      if s.to and (s[1] == "craft" or s[1] == "skill" or s[1] == "fish") and sk ~= "Lockpicking" then -- no ranks: its cap follows your level
        assert(s.to <= (cap[sk] or 75), ("%s step %d (%s): to %d past the %s cap %d"):format(g.name, i, tostring(s.text), s.to, sk, cap[sk] or 75))
      end
      if s[1] == "train" and g.source and s.cap <= 225 and sk ~= "Herbalism" and sk ~= "Skinning" and sk ~= "Lockpicking" then
        assert(s.at, ("%s step %d: %s has no trainers"):format(g.name, i, s.text))
      end
    end
  end
end
-- Blacksmithing at 150: the Coarse Stone for grinding stones (used up to 140) and the stones themselves are behind you
do
  local bs; for _, g in ipairs(ns.guides) do if g.name == "Blacksmithing 1-300" then bs = g end end
  ns.UnpackRoute(bs)
  local stone, grind
  for _, s in ipairs(bs.steps) do
    if s[1] == "collect" and s.text == "Coarse Stone" and not stone then stone = s end
    if s[1] == "craft" and s.text == "Coarse Grinding Stone" and not grind then grind = s end
  end
  local smith = { name = "Blacksmithing", rank = 150, maxRank = 150 }; skills[#skills + 1] = smith
  assert(stone.need == 125 and ns.IsDone(stone, bs), "Coarse Stone not needed at 150 (the stones are used to 125)")
  assert(ns.IsDone(grind, bs), "Coarse Grinding Stones not needed at 150")
  smith.rank = 90
  assert(not ns.IsDone(stone, bs) and not ns.IsDone(grind, bs), "at 90 they still are (the bracers use the stones)")
  table.remove(skills)
end
-- Winter Veil: Treats for Great-father Winter has a "make the cookies" step (QuestieDB lists no objectives for it),
-- done only once the quest log says so, with how to do it on the card
do
  local wv; for _, g in ipairs(ns.ListGuides("Events")) do if g.name == "Feast of Winter Veil" then wv = g end end
  ns.UnpackRoute(wv)
  local mk, ti
  for i, s in ipairs(wv.steps) do
    if s[2] == 6962 and s[1] == "complete" then mk = i end
    if s[2] == 6962 and s[1] == "turnin" then ti = i end
  end
  assert(mk and ti and mk < ti and wv.steps[mk].how:find("Gingerbread", 1, true), "cookies before the hand-in")
  state.log[6962] = true
  assert(not ns.IsDone(wv.steps[mk], wv), "on the quest, cookies not made: not done")
  state.complete[6962] = true
  assert(ns.IsDone(wv.steps[mk], wv), "objectives complete: done")
  state.log[6962], state.complete[6962] = nil, nil
end
-- Cooking with Fishing: recipe first, then where to fish, then cook; a rank trained early leaves the step list
do
  local cf; for _, g in ipairs(ns.guides) do if g.variant == "fishing" and g.skill == "Cooking" then cf = g end end
  local snap; for _, s in ipairs(cf.steps) do if s.text == "Longjaw Mud Snapper" and not snap then snap = s end end -- the first: to 75, before Journeyman
  assert(snap.fish and snap.fishAt, "the fish step says where to fish")
  local cook = { name = "Cooking", rank = 60, maxRank = 150 }; skills[#skills + 1] = cook
  ns.Follow(cf)
  if ns.Step()[1] == "note" then ns.Skip() end -- "Level Fishing alongside" waits for Done
  assert(ns.Step() == snap, "on the Longjaw step: " .. tostring(ns.Step().text))
  local c = ns.Char(); c.recipes = c.recipes or {}; c.recipesSeen = c.recipesSeen or {}
  c.recipesSeen.Cooking = true
  assert(ns.CraftPhase(snap, cf) == "recipe" and ns.StepPlace(snap)[1] == ns.StepPlace(snap, true)[1], "recipe not known: the recipe vendor")
  -- known by its spell (the recipe's spell id, so no profession window or chat line is needed)
  assert(snap.spell == 7753, "the step carries the recipe's spell id")
  local realIPS = IsPlayerSpell
  IsPlayerSpell = function(id) return id == 7753 end
  assert(ns.CraftPhase(snap, cf) == "fish", "the game knows the spell: go fishing")
  IsPlayerSpell = realIPS
  -- or learned with the event naming the spell (Forever: C_Spell.GetSpellName)
  local realCS = C_Spell
  C_Spell = { GetSpellName = function(id) return id == 7753 and "Longjaw Mud Snapper" or nil end }
  fire("NEW_RECIPE_LEARNED", 7753)
  C_Spell = realCS
  assert(c.recipes["Longjaw Mud Snapper"], "NEW_RECIPE_LEARNED saved it by name")
  assert(ns.CraftPhase(snap, cf) == "fish", "known, no fish: go fishing")
  local p = ns.StepPlace(snap); local fishP = ns.StepPlace({ at = snap.fishAt })
  assert(p and p[3] == fishP[3] and p[4] == fishP[4], "the arrow goes to the fishing water")
  assert(ns.StepWhere(snap):find(snap.fish, 1, true), "the card says where to fish")
  bags[6289] = 100
  assert(ns.CraftPhase(snap, cf) == "cook" and ns.StepPlace(snap) == nil and ns.StepWhere(snap):find("cook them", 1, true), "enough fish: cook")
  bags[6289] = nil
  ns.UpdateGuide()
  local listed = false
  for _, fr in ipairs(frames) do
    if rawget(fr, "num") and fr:IsShown() and tostring(rawget(fr.t, "_text") or ""):find("Journeyman Cooking", 1, true) then listed = true end
  end
  assert(not listed, "Journeyman trained already: not in the step list")
  c.recipes["Longjaw Mud Snapper"] = nil; c.recipesSeen.Cooking = nil
  table.remove(skills); ns.Follow(ns.LevelingGuide())
end
''')
print("files loaded:", len(files), "| all SoI_Path checks passed")
