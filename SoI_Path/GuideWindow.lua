local _, ns = ...
-- The always-on guide window (mockup 1): header + mode, XP bar with ETA, current step card, next steps, party line.
-- Resizable from the bottom-right corner; the next-steps list grows with the window.
local C = ns.C
local MAX_ROWS, CARD_TOP, CARD_MIN, ROW_GAP = 14, 80, 170, 2
local tabsH = 0 -- the tab strip's height (pushes the body down); 0 while folded
local peek, peekGroup = 0, nil -- mouse wheel looks further down the step list without moving your step

local f = ns.Panel(UIParent, "SoIPathGuide", 340, 470)
f:SetPoint("RIGHT", -30, 80)
ns.Movable(f)
ns.Shadow(f); ns.Sheen(f, 0.04, 44)
f:SetResizable(true)
if f.SetResizeBounds then f:SetResizeBounds(300, 330, 700, 1000) else f:SetMinResize(300, 330); f:SetMaxResize(700, 1000) end

local grip = ns.Grip(f, function()
    SoIPathDB.guideW = f:GetWidth()
    if not ns.GuideOpt("compact") then SoIPathDB.guideH = f:GetHeight() end -- compact sets its own height
end)

-- Window options (Settings): compact (the current step only), hide in combat, opacity, hide the game's quest tracker.
function ns.GuideOpt(key) local c = ns.Char(); return c and c["guide_" .. key] end
function ns.SetGuideOpt(key, v)
    local c = ns.Char()
    if not c then return end
    c["guide_" .. key] = v or nil
    ns.ApplyGuideOpts()
end

-- Header: logo, title + subtitle on the left; mode tag and the gear (opens the hub: options, dungeons, class quests)
-- on the right. Text stops before the tag. A rule under it.
local logo = ns.Logo(f, 22); logo:SetPoint("TOPLEFT", 11, -9)
local gear = ns.IconButton(f, "gear", 22, "Options and more\n|cff9e94b8Settings, talents, dungeons, class quests, party|r",
    function() ns.ToggleHub() end)
gear:SetPoint("TOPRIGHT", -8, -9)
-- Fold to the header bar (the arrow keeps going) and hide; /soi guide brings it back.
local hideBtn = ns.IconButton(f, "close", 22, "Hide the guide window\n|cff9e94b8The arrow keeps going. /soi guide shows it again.|r",
    function() f:Hide() end)
hideBtn:SetPoint("RIGHT", gear, "LEFT", -2, 0)
local foldBtn = ns.IconButton(f, "chevdown", 22, nil, function() ns.FoldGuide(not ns.GuideFolded()) end)
foldBtn:SetPoint("RIGHT", hideBtn, "LEFT", -2, 0)
local pill = ns.Pill(f, "SPEED"); pill:SetPoint("RIGHT", foldBtn, "LEFT", -6, 0)
pill:SetScript("OnMouseUp", function() ns.SetMode(ns.Mode() == "speed" and "completionist" or "speed") end)
local title = ns.Text(f, 12, C.txt, nil, true); title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, 0); title:SetPoint("RIGHT", pill, "LEFT", -6, 0)
title:SetWordWrap(false); title:SetText("Leveling Path")
local sub = ns.Text(f, 9, C.dim); sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3); sub:SetPoint("RIGHT", pill, "LEFT", -6, 0)
sub:SetWordWrap(false)
local rule = ns.Rule(f); rule:SetPoint("TOPLEFT", 1, -40); rule:SetPoint("TOPRIGHT", -1, -40)
local lvlText = ns.Text(f, 11); lvlText:SetPoint("TOPLEFT", 12, -48)
local eta = ns.Text(f, 10, C.dim); eta:SetPoint("TOPRIGHT", -12, -49); eta:SetJustifyH("RIGHT")
local bar = ns.Bar(f, 6); bar:SetPoint("TOPLEFT", 12, -66); bar:SetPoint("TOPRIGHT", -12, -66)

-- Current step card: a raised panel with a violet edge on the left.
local card = ns.Panel(f, nil, nil, nil, { 0.08, 0.055, 0.135, 1 }, { 0.651, 0.420, 1, 0.35 })
card:SetPoint("TOPLEFT", 10, -CARD_TOP); card:SetPoint("TOPRIGHT", -10, -CARD_TOP); card:SetHeight(CARD_MIN)
ns.Sheen(card, 0.03, 40)
local edge = card:CreateTexture(nil, "ARTWORK"); edge:SetTexture("Interface\\Buttons\\WHITE8x8")
edge:SetPoint("TOPLEFT", 1, -1); edge:SetPoint("BOTTOMLEFT", 1, 1); edge:SetWidth(3); edge:SetVertexColor(unpack(C.accent))
local kicker = ns.Text(card, 8, { 0.651, 0.420, 1, 0.95 }); kicker:SetPoint("TOPLEFT", 14, -10); kicker:SetPoint("RIGHT", -12, 0)
kicker:SetWordWrap(false)
local big = ns.Text(card, 14); big:SetPoint("TOPLEFT", 14, -26); big:SetPoint("RIGHT", -12, 0); big:SetSpacing(3)
local where = ns.Text(card, 10, C.dim); where:SetPoint("TOPLEFT", big, "BOTTOMLEFT", 0, -5); where:SetPoint("RIGHT", -12, 0)
local meta = ns.Text(card, 10, C.dim); meta:SetPoint("TOPLEFT", where, "BOTTOMLEFT", 0, -7); meta:SetPoint("RIGHT", -12, 0)
meta:SetSpacing(2)
-- a profession step whose recipe you don't have yet: point the arrow at whoever teaches or sells it (the step's own
-- place, so far away it routes through flights and boats like any step)
local recipeAt
local recipeBtn = ns.Button(card, "Guide me to the recipe", false, function() ns.PointToStep() end, 170, 22)
recipeBtn:SetPoint("TOPLEFT", meta, "BOTTOMLEFT", 0, -8); recipeBtn:Hide()

-- Step buttons (only while there is a step) and welcome buttons (only when there isn't).
local back = ns.Button(card, "< Back", false, function() ns.Move(-1) end, 90, 24); back:SetPoint("BOTTOMLEFT", 10, 10)
local skip = ns.Button(card, "Skip", false, function() ns.Skip() end, 90, 24); skip:SetPoint("BOTTOM", 0, 10)
local done = ns.Button(card, "Done", true, function() ns.Move(1) end, 90, 24); done:SetPoint("BOTTOMRIGHT", -10, 10)
local recDungeon
local wDungeons = ns.Button(card, "Dungeons for my level", true, function() ns.ShowHub("Dungeons", recDungeon) end, 150, 24)
wDungeons:SetPoint("BOTTOMLEFT", 10, 10)
local wClass = ns.Button(card, "Class quests", false, function() ns.ShowHub("Class") end, 110, 24)
wClass:SetPoint("BOTTOMRIGHT", -10, 10)

-- Upcoming steps: each row stacks under the previous one and is as tall as its wrapped text.
local rows, jumpTo, choice = {}, {}, {} -- jumpTo[row] = the step that row stands for; choice[row] = a next guide
for i = 1, MAX_ROWS do
    local r = CreateFrame("Frame", nil, f); r:SetHeight(34)
    if i == 1 then r:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 2, -10) else r:SetPoint("TOPLEFT", rows[i - 1], "BOTTOMLEFT", 0, -ROW_GAP) end
    r:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetTexture("Interface\\Buttons\\WHITE8x8")
    r.hl:SetPoint("TOPLEFT", -4, 2); r.hl:SetPoint("BOTTOMRIGHT", 4, -2); r.hl:SetVertexColor(1, 1, 1, 0)
    r.num = ns.Panel(r, nil, 24, 18, C.raised, { 0.20, 0.14, 0.30, 1 }); r.num:SetPoint("TOPLEFT", 0, -2)
    r.n = ns.Text(r.num, 8, C.faint); r.n:SetPoint("CENTER")
    r.t = ns.Text(r, 11); r.t:SetPoint("TOPLEFT", 32, -2); r.t:SetSpacing(2)
    r.s = ns.Text(r, 9, C.faint); r.s:SetPoint("TOPLEFT", r.t, "BOTTOMLEFT", 0, -2)
    r:EnableMouse(true) -- click a step to jump there, like RestedXP's step list
    -- what the row stood for when you pressed it (the window redraws on every refresh; see Hub.lua's rows)
    r:SetScript("OnMouseDown", function(self, btn)
        self.pressed = btn == "LeftButton" and (choice[self] or (jumpTo[self] and { jumpTo[self] })) or nil
    end)
    r:SetScript("OnMouseUp", function(self, btn)
        local p = self.pressed; self.pressed = nil
        if btn ~= "LeftButton" or not p then return end
        if type(p) == "function" then p() elseif ns.Guide() then ns.JumpTo(ns.Guide(), p[1]) end
    end)
    r:SetScript("OnEnter", function(self)
        self.hl:SetVertexColor(1, 1, 1, 0.04); self.n:SetTextColor(unpack(C.accent))
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(choice[self] and "Click to follow this guide" or "Click to jump to this step", 1, 1, 1, 1, true); GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0); self.n:SetTextColor(unpack(C.faint)); GameTooltip_Hide() end)
    rows[i] = r
end

-- Scrollbar beside the steps list, shown when the guide has more steps than fit: drag it, click the track, or use the
-- mouse wheel. One notch = one step group, the same unit as the wheel (peek).
local maxPeek, syncing = 0, false
local sb = ns.ScrollBar(f, 5)
sb:SetPoint("TOP", card, "BOTTOM", 0, -10); sb:SetPoint("RIGHT", f, "RIGHT", -4, 0); sb:SetPoint("BOTTOM", f, "BOTTOM", 0, 30)
sb:SetValueStep(1); if sb.SetObeyStepOnDrag then sb:SetObeyStepOnDrag(true) end
sb:Hide()
sb:SetScript("OnValueChanged", function(_, v)
    if syncing then return end
    v = math.floor(v + 0.5)
    if v ~= peek then peek = v; ns.UpdateGuide() end
end)
sb:EnableMouseWheel(true)

local function wheel(_, delta) peek = math.max(0, math.min(maxPeek, peek - delta)); ns.UpdateGuide() end
f:EnableMouseWheel(true)
f:SetScript("OnMouseWheel", wheel)
sb:SetScript("OnMouseWheel", wheel)

function ns.GuideScroll(delta) -- the tests' handle: scroll like the wheel, read the bar's state
    if delta then wheel(nil, delta) end
    return peek, maxPeek, sb:IsShown()
end

-- total = step groups left in this guide after the current one, shown = how many rows fit now
local function syncScroll(total, shown)
    maxPeek = (peek + shown >= total) and peek or math.max(0, total - shown)
    if total <= shown and peek == 0 then sb:Hide(); return end
    syncing = true
    sb:SetMinMaxValues(0, math.max(1, maxPeek)); sb:SetValue(peek)
    syncing = false
    sb.thumb:SetHeight(math.max(16, sb:GetHeight() * math.min(1, shown / math.max(1, total))))
    sb:Show()
end

local foot = ns.Text(f, 10, C.dim); foot:SetPoint("BOTTOMLEFT", 12, 10); foot:SetPoint("RIGHT", -24, 0); foot:SetWordWrap(false)

-- One material: your bags against what's needed, green once they hold it all; until then what the bank holds (as at
-- your last visit) and what's still to get, or how many to take from the bank when it covers the rest.
local function matLine(name, id, need)
    local bags = ns.ItemCount(id)
    local line = ("%s  %d / %d"):format(name, bags, need)
    if bags >= need then return ("|cff5ee38a%s|r"):format(line) end
    local bank = ns.BankCount(id)
    local left = need - bags - bank
    if bank > 0 then line = line .. ("  ·  %d in your bank"):format(bank) end
    if left > 0 then return ("|cffff6b6b%s  ·  %d still to get|r"):format(line, left) end
    return ("|cffffd166%s  ·  take %d from the bank|r"):format(line, need - bags)
end

-- Skill line plus a shopping list: what's in your bags and bank against what this step needs.
-- Crafts per skill point come with the guide (from Zygor's Forever craft counts: First Aid ~1.6, Cooking ~1.2).
function ns.ProfessionDetail(g, s)
    local skill = s.skill or g.skill
    local rank, max = ns.Skill(skill)
    local lines = { ("%s |cffffffff%d|r / %d"):format(skill, rank, max) }
    if s[1] == "craft" and s.to then
        local crafts = ns.CraftCount(g, s)
        lines[1] = lines[1] .. ("  ·  about |cffffffff%d|r crafts"):format(crafts)
        for _, m in ipairs(s.mats) do lines[#lines + 1] = matLine(m[3], m[1], crafts * m[2]) end
    end
    if (s[1] == "collect" or s[1] == "buy") and s.item and ns.ItemCount(s.item) < (s.count or 1) then
        lines[#lines + 1] = matLine(s.text or ns.StepTitle(s), s.item, s.count or 1)
    end
    if s[1] == "spec" then -- each option for your faction: its trainer and what it's for
        local chosen, learned = ns.ProfSpec(ns.SpecIds(s))
        local fac, seen = ns.Faction(), {}
        for _, o in ipairs(s.opts or {}) do
            if o[9]:find(fac, 1, true) and not seen[o[1]] then
                seen[o[1]] = true
                lines[#lines + 1] = ("%s|cffffffff%s|r  ·  %s, %s%s"):format(o[1] == chosen and "|cff5ee38a> |r" or "", o[2], o[3], o[4],
                    o[8] ~= "" and ("\n    |cff9e94b8%s|r"):format(o[8]) or "")
            end
        end
        lines[#lines + 1] = learned and "|cff5ee38aLearned.|r"
            or "Pick one on the Professions page (/soi options), then talk to its trainer. Skip if you'd rather not choose yet."
    end
    if s.note then lines[#lines + 1] = "|cffffd166" .. s.note .. "|r" end
    if (s[1] == "craft" or s[1] == "learn") and ns.RecipeLine then
        local r = ns.RecipeLine(s)
        if r then lines[#lines + 1] = r end
    end
    return table.concat(lines, "\n")
end

-- Zygor's sticky goals: quests already in your log whose kill/collect step comes later in this guide on the same map
-- (not in the current step's group), with their progress, so you work on them as you pass. At most 2.
function ns.StickyLines(g, i, grp)
    local s, sec = g.steps[i], g.kind == "leveling" and ns.SectionAt(g, i)
    if not (sec and s.map) then return "" end
    local out, seen = {}, {}
    for j = grp.to + 1, sec.to do
        local st = g.steps[j]
        if st[1] == "complete" and st.map == s.map and not seen[st[2]] and C_QuestLog.IsOnQuest(st[2]) and not ns.QuestComplete(st[2]) then
            seen[st[2]] = true
            local lines = ns.ObjectiveLines(st)
            out[#out + 1] = ("|cffffffff%s|r"):format(ns.QuestName(st[2])) .. (lines ~= "" and ("\n" .. lines:gsub("([^\n]+)", "    %1")) or "")
            if #out == 2 then break end
        end
    end
    return table.concat(out, "\n")
end

local function fmtTime(sec)
    if sec < 3600 then return ("%dm"):format(math.max(1, math.floor(sec / 60))) end
    return ("%dh %02dm"):format(math.floor(sec / 3600), math.floor((sec % 3600) / 60))
end

-- Objective lines from the quest log, finished ones in green ("Mottled Boar slain: 3/10"). Before you have the quest,
-- what it asks for from the route's objective data, dimmed ("- Mottled Boar"), as Zygor lists kill/collect goals
-- up front. brief = one line, names joined by commas (upcoming rows).
function ns.ObjectiveLines(s, brief)
    if s[1] ~= "complete" then return "" end
    if not C_QuestLog.IsOnQuest(s[2]) then
        local names = {}
        for _, o in ipairs(ns.Objectives(s) or {}) do if o.name ~= "" then names[#names + 1] = o.name end end
        if #names == 0 then return "" end
        return brief and ("|cff9e94b8%s|r"):format(table.concat(names, ", "))
            or ("|cff9e94b8- %s|r"):format(table.concat(names, "|r\n|cff9e94b8- "))
    end
    if brief then return "" end -- progress lines only on the current step's card
    local lines = {}
    for _, o in ipairs(ns.QuestProgress(s[2])) do
        lines[#lines + 1] = o.done and ("|cff5ee38a- %s|r"):format(o.text) or ("|cffffffff- %s|r"):format(o.text)
    end
    return table.concat(lines, "\n")
end

local function stepButtons(on)
    back:SetShown(on); skip:SetShown(on); done:SetShown(on)
    wDungeons:SetShown(not on); wClass:SetShown(not on)
    if not on then recipeBtn:Hide() end
end

-- Welcome / recommendation card: shown when there's no route for this character or level.
local function welcome(reason)
    local lvl = UnitLevel("player")
    local recs = ns.Recommend(lvl)
    recDungeon = recs.dungeons[1] and recs.dungeons[1].d
    card:SetHeight(CARD_MIN)
    kicker:SetText("WELCOME")
    big:SetText("SoI - Trailblazer")
    where:SetText(reason)
    local lines = { ("|cffffffffRecommended for level %d:|r"):format(lvl) }
    for _, r in ipairs(recs.dungeons) do
        lines[#lines + 1] = ("  %s |cff9e94b8— quests around level %d%s|r"):format(r.d.name, r.level, r.d.new and ", new in Forever" or "")
    end
    if #recs.dungeons == 0 then lines[#lines + 1] = "  No dungeon quests near your level." end
    lines[#lines + 1] = ("  %d class quest%s you can do now"):format(recs.class, recs.class == 1 and "" or "s")
    meta:SetText(table.concat(lines, "\n"))
    eta:SetText("")
    stepButtons(false)
    for _, r in ipairs(rows) do r:Hide() end; sb:Hide()
end

-- Buttons share the card's width (fixed 90 px overlapped at the narrowest window).
local function fitButtons()
    local inner = f:GetWidth() - 20 - 20 -- card margins, then the buttons' own 10 px insets
    local bw = math.min(90, math.floor((inner - 12) / 3))
    back:SetWidth(bw); skip:SetWidth(bw); done:SetWidth(bw)
    wClass:SetWidth(math.min(110, math.floor((inner - 6) * 0.42))); wDungeons:SetWidth(math.min(150, inner - 6 - wClass:GetWidth()))
end

-- An upcoming step you've already covered or can't do. Bind/go-to steps aren't asked directly (a bind step remembers
-- your bind location when first checked), only whether the quest after them is done.
local QUEST_KIND = { accept = true, complete = true, turnin = true, level = true }
local function behind(g, j)
    local st = g.steps[j]
    if QUEST_KIND[st[1]] then return ns.IsDone(st, g) or ns.Unreachable(st) ~= nil end
    -- profession steps are done by what you have (skill, cap, items, recipes), so a later one you've done already
    -- (trained Journeyman early) leaves the list too
    if g.kind == "profession" and ns.IsDone(st, g) then return true end
    return ns.Passed(g, j)
end

-- One goal line (Zygor's "accept X" / RestedXP's checkbox line): icon, verb and quest; done lines are checked and grey.
-- Objective steps you're on list the quest log's objective lines under them.
local ICON = { accept = "Interface\\GossipFrame\\AvailableQuestIcon", turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
    unfinished = "Interface\\GossipFrame\\IncompleteQuestIcon", -- the game's grey ?: a hand-in that isn't ready yet
    done = "Interface\\RaidFrame\\ReadyCheck-Ready", other = "Interface\\RaidFrame\\ReadyCheck-Waiting" }
local function goalIcon(st, isDone)
    if isDone then return ICON.done end
    if st[1] == "turnin" and not ns.QuestComplete(st[2]) then return ICON.unfinished end
    return ICON[st[1]] or ICON.other
end
ns.GoalIcon = goalIcon
local function goalLine(g, j, withObjectives)
    local st = g.steps[j]
    local isDone = behind(g, j)
    local text = ns.StepTitle(st) .. (st.new and (" " .. ns.NEW) or "")
    if isDone then text = "|cff6b6185" .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r" end
    local line = ("|T%s:14:14|t %s"):format(goalIcon(st, isDone), text)
    local obj = not isDone and ns.ObjectiveLines(st, not withObjectives) or ""
    if obj ~= "" then line = line .. "\n" .. obj:gsub("([^\n]+)", "      %1") end
    return line
end

-- The NPC to talk to for this group (Zygor's "talk X"): the first not-done pickup or hand-in's, if there is one.
local function groupNpc(g, grp)
    for j = grp.from, grp.to do
        local npc = not behind(g, j) and ns.StepNpc(g.steps[j])
        if npc then return npc end
    end
end

-- End of a route guide (Zygor's "guide complete, load the next one"): what's next for your level and the quests you've
-- done, one row each; the + by the tabs opens the full picker.
local function endCard(g, sec)
    local a, b = g.steps[sec.from].lvl or 1, g.steps[sec.to].lvl or 1
    card:SetHeight(CARD_MIN)
    if g.emptyJump == sec then -- you picked it, and nothing in it is open to you now (done, or needs other quests first)
        kicker:SetText("NOTHING TO DO HERE YET")
        big:SetText(("Nothing in %s (%d-%d) you can do right now."):format(ns.SectionName(sec), a, b))
    else
        kicker:SetText("GUIDE COMPLETE")
        big:SetText(("%s (%d-%d) is done."):format(ns.SectionName(sec), a, b))
    end
    where:SetText("Where to next? Picked for your level and the quests you've done.")
    meta:SetText("Or press + by the tabs for every guide."); eta:SetText("")
    stepButtons(false); sb:Hide()
    local list = ns.NextGuides(g)
    local textW = f:GetWidth() - 24 - 28
    for k, r in ipairs(rows) do
        local c = list[k]
        jumpTo[r], choice[r] = nil, c and c[3] or nil
        if c then
            r.t:SetWidth(textW); r.s:SetWidth(textW)
            r.n:SetText(k); r.t:SetText(c[1]); r.s:SetText(c[2])
            r:SetHeight(math.max(24, r.t:GetStringHeight() + r.s:GetStringHeight() + 8))
        end
        r:SetShown(c ~= nil)
    end
    if #list == 0 then meta:SetText("No route guide fits your level with quests left. Press + by the tabs to pick any guide, or see dungeons.") end
end

function ns.UpdateGuide()
    if not f:IsShown() then return end -- redrawn when shown (ShowGuideWindow, OnShow)
    fitButtons()
    local g, s, i = ns.Guide(), ns.Step(), ns.StepIndex()
    pill.text:SetText(ns.Mode() == "speed" and "SPEED" or "COMPLETIONIST")
    pill:SetWidth(ns.Mode() == "speed" and 60 or 104)
    local lvl, xp, max = UnitLevel("player"), UnitXP("player"), math.max(1, UnitXPMax("player"))
    lvlText:SetText(("|cffffffffLevel %d|r · %d%%"):format(lvl, math.floor(xp / max * 100)))
    bar:SetValue(xp / max)
    foot:SetText(ns.PartySummary and ns.PartySummary() or "")
    pill:SetShown(not (g and g.kind == "profession"))
    if not g then
        local _, _, race, class = ns.Me()
        local route = ns.LevelingGuide()
        title:SetText("Leveling Path")
        sub:SetText("No route for this character yet")
        return welcome(route and ("Your %s %s route covers levels 1-%d; you're past it."):format(race, class, ns.RouteEnd(route))
            or ("There's no leveling route for %s %s yet. Durotar starts (Orc, Troll) come first."):format(race, class))
    end
    -- Title: the section you're in, like a Zygor guide name ("Durotar (1-10)"); zone and profession guides by name.
    local sec, secN = nil, nil
    local ended, cur = ns.GuideEnded(g)
    if ended then sec, secN = ns.Sections(g)[cur], cur
    elseif g.kind == "leveling" then sec, secN = ns.SectionAt(g, math.min(i, #g.steps)) end
    for _, r in ipairs(rows) do choice[r] = nil end
    if sec then
        local a, b = g.steps[sec.from].lvl or 1, g.steps[sec.to].lvl or 1
        title:SetText(("%s (%d-%d)"):format(ns.SectionName(sec), a, b))
        local qd, qt = ns.SectionProgress(g, sec)
        sub:SetText(("Part %d of %d · |cffffffff%d of %d|r quests done here"):format(secN, #ns.Sections(g), qd, qt))
    else
        title:SetText((g.kind == "profession" and g.skill or ns.GuideTitle(g)))
        sub:SetText(g.kind == "profession" and g.name or g.kind == "list" and g.category or "")
    end
    if ended then return endCard(g, sec) end
    if not s then
        if g.kind == "leveling" or g.kind == "zone" then return welcome("You finished this route.") end
        card:SetHeight(CARD_MIN); kicker:SetText("GUIDE COMPLETE"); big:SetText("You reached the end of this guide."); where:SetText(""); meta:SetText("")
        stepButtons(false); wDungeons:Hide(); wClass:Hide()
        for _, r in ipairs(rows) do r:Hide() end; sb:Hide()
        return
    end
    stepButtons(true)
    local groups, of = ns.Groups(g)
    local gi = of[i]
    local grp = groups[gi]
    if peekGroup ~= gi then peek, peekGroup = 0, gi end
    local npc = groupNpc(g, grp)
    -- step numbers count within the guide you're in (a route section, like one Zygor guide)
    local first = sec and sec.from or 1
    kicker:SetText(("STEP %d OF %d"):format(i - first + 1, (sec and sec.to or #g.steps) - first + 1)
        .. (npc and ("  ·  TALK TO " .. npc:upper()) or ""))
    if g.kind == "profession" then
        big:SetText(ns.StepTitle(s) .. (s.new and (" " .. ns.NEW) or ""))
        meta:SetText(ns.ProfessionDetail(g, s))
        eta:SetText("")
    else
        -- getting there first (Zygor's "fly to" line), when the step is far away
        local lines = { ns.travel and ("|TInterface\\TaxiFrame\\UI-Taxi-Icon-Green:14:14|t |cff9ab4ff%s|r"):format(ns.travel.text) or nil }
        for j = grp.from, grp.to do lines[#lines + 1] = goalLine(g, j, true) end
        big:SetText(table.concat(lines, "\n"))
        local q = s[2] and s[1] ~= "level" and ns.Q[s[2]]
        local sticky = ns.StickyLines(g, i, grp)
        local talent = ns.TalentLine and ns.TalentLine()
        meta:SetText((talent and (talent .. "\n") or "") .. (q and ("Quest level |cffffffff%d|r%s"):format(q[2], s.new and " · new in Forever" or "") or "")
            .. (s.how and ("\n|cffffd166%s|r"):format(s.how) or "")
            .. (sticky ~= "" and ("\n\n|cffa66bffALSO WHILE YOU'RE HERE|r\n" .. sticky) or ""))
        local left = (g.estimate or 0) - (s.t or 0)
        eta:SetText(left > 0 and ("Level %d in ~%s"):format(ns.RouteEnd(g), fmtTime(left)) or "")
    end
    where:SetText(ns.StepWhere(s))
    -- Text width is set explicitly so GetStringHeight reflects the wrap at the current window width.
    -- The card grows to fit its goal lines; the upcoming list gets what's left.
    local cardW = f:GetWidth() - 20 - 24
    big:SetWidth(cardW); where:SetWidth(cardW); meta:SetWidth(cardW)
    recipeAt = g.kind == "profession" and ns.RecipePlace and ns.RecipePlace(s) or nil
    recipeBtn:SetShown(recipeAt ~= nil)
    local cardH = math.max(CARD_MIN, 26 + big:GetStringHeight() + 4 + where:GetStringHeight() + 6 + meta:GetStringHeight() + 44
        + (recipeAt and 30 or 0))
    card:SetHeight(cardH)
    -- Upcoming steps, one row per group; goals already done (out of order) are left out, and so are groups with none left.
    local room, textW, full = f:GetHeight() - CARD_TOP - tabsH - cardH - 10 - 30, f:GetWidth() - 24 - 28, false
    -- only this guide's steps: the list ends where the guide does
    local last = sec and sec.to or #g.steps
    local function grp(n) return groups[n] and groups[n].from <= last and groups[n] or nil end
    local total = 0 -- step groups left in this guide after this one (the scrollbar's length)
    for m = gi + 1, #groups do
        local gr = grp(m)
        if not gr then break end
        for j = gr.from, gr.to do if not behind(g, j) then total = total + 1; break end end
    end
    peek = math.min(peek, math.max(0, total - 1))
    local n, skipPeek, shown = gi, peek, 0
    for _, r in ipairs(rows) do
        local open, first
        repeat
            n = n + 1
            open, first = {}, nil
            for j = grp(n) and grp(n).from or 1, grp(n) and grp(n).to or 0 do
                if not behind(g, j) then open[#open + 1] = goalLine(g, j); first = first or j end
            end
            if first and skipPeek > 0 then skipPeek = skipPeek - 1; first = nil end
        until first or not grp(n)
        if first and not full then
            local w = ns.StepWhere(g.steps[first]) or ""
            r.t:SetWidth(textW); r.s:SetWidth(textW)
            r.n:SetText(first - (sec and sec.from or 1) + 1); r.t:SetText(table.concat(open, "\n")); r.s:SetText(w)
            jumpTo[r] = first
            local h = math.max(24, r.t:GetStringHeight() + (w ~= "" and r.s:GetStringHeight() + 2 or 0) + 6)
            room = room - h - ROW_GAP
            full = room < 0
            r:SetHeight(h); r:SetShown(not full)
            if not full then shown = shown + 1 end
        else r:Hide() end
    end
    syncScroll(total, shown)
end

f:SetScript("OnSizeChanged", function() ns.UpdateGuide() end)
f:HookScript("OnShow", function() ns.UpdateGuide() end) -- Hook: keeps ns.Panel's raise-on-show
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function()
    SoIPathDB = SoIPathDB or {}
    -- each on its own: compact mode saves only the width, and SetSize(w, nil) errored here, skipping the rest of login
    if SoIPathDB.guideW then f:SetWidth(SoIPathDB.guideW) end
    if SoIPathDB.guideH then f:SetHeight(SoIPathDB.guideH) end
    ns.FoldGuide(ns.GuideFolded()) -- the saved fold, and the fold button's icon and tip
    C_Timer.After(0, function() if ns.Char() then ns.ApplyGuideLock(); ns.ApplyGuideOpts() end end)
end)

function ns.ToggleGuide() f:SetShown(not f:IsShown()) end
function ns.ShowGuideWindow() f:Show(); ns.UpdateGuide() end
function ns.GuideWindowShown() return f:IsShown() end
function ns.ApplyGuideLock()
    local locked = ns.Char() and ns.Char().lockGuide
    f:RegisterForDrag(locked and "" or "LeftButton")
    grip:SetShown(not locked and not ns.GuideFolded())
end

-- Folded: only the header bar (title, mode, buttons), saved across reloads. Drawing still runs, then the body hides.
local HEADER_H = 41
function ns.GuideFolded() return SoIPathDB and SoIPathDB.guideFolded or false end

-- Tabs (Zygor's): the guides you have open, under the header, and a + to open another. Click a tab to follow it (each
-- keeps its own place), its X or a right-click closes it, Shift+click gives it the second arrow.
local MAX_TABS = 5
local tabs = {}
local function guideById(id) for _, g in ipairs(ns.guides) do if g.id == id then return g end end end
function ns.OpenGuides()
    local c = ns.Char()
    if not c then return {} end
    c.tabs = c.tabs or {}
    local out, keep = {}, {}
    for _, id in ipairs(c.tabs) do local g = guideById(id); if g then out[#out + 1] = g; keep[#keep + 1] = id end end
    c.tabs = keep
    return out
end
function ns.OpenTab(g)
    local c = ns.Char()
    if not (c and g and g.id) then return end
    c.tabs = c.tabs or {}
    for _, id in ipairs(c.tabs) do if id == g.id then return end end
    table.insert(c.tabs, g.id)
    while #c.tabs > MAX_TABS do -- the oldest that isn't the one you follow
        for i, id in ipairs(c.tabs) do if not (ns.Guide() and ns.Guide().id == id) then table.remove(c.tabs, i); break end end
    end
end
function ns.CloseTab(g)
    local c = ns.Char()
    if not (c and c.tabs) then return end
    for i, id in ipairs(c.tabs) do if id == g.id then table.remove(c.tabs, i); break end end
    if c.arrow2 == g.id then c.arrow2 = nil end
    if ns.Guide() == g then -- closed the one you follow: the next tab, else your route
        local rest = ns.OpenGuides()
        ns.Follow(rest[1] or (ns.RouteFor and ns.RouteFor()))
    else ns.UpdateGuide() end
end
local function tabName(g)
    if g.kind == "leveling" then return "Leveling" end
    if g.kind == "profession" then return g.skill end
    return ns.GuideTitle(g)
end
local function tab(i)
    if tabs[i] then return tabs[i] end
    local b = CreateFrame("Button", nil, f, "BackdropTemplate")
    b:SetHeight(18)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    b.t = ns.Text(b, 9, C.dim); b.t:SetPoint("LEFT", 6, 0); b.t:SetPoint("RIGHT", -17, 0); b.t:SetWordWrap(false)
    b.x = ns.IconButton(b, "close", 14, "Close this tab", function(self)
        local g = self:GetParent().guide
        if g then ns.CloseTab(g) end
    end)
    b.x:SetPoint("RIGHT", -2, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        local g = self.guide
        if not g then return end
        if button == "RightButton" then ns.CloseTab(g)
        elseif IsShiftKeyDown() then ns.SetSecondArrow(ns.Char().arrow2 ~= g.id and g or nil); ns.UpdateGuide()
        elseif ns.Guide() ~= g then ns.Follow(g) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.guide and ns.GuideTitle(self.guide) or "", 1, 1, 1)
        GameTooltip:AddLine("Click: follow  ·  X or right-click: close  ·  Shift+click: second arrow", 0.62, 0.58, 0.72, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip_Hide() end)
    tabs[i] = b
    return b
end
local plus = ns.IconButton(f, "plus", 18, "Open a guide in a new tab\n|cff9e94b8A part of your route, a zone, a dungeon, an event, a profession|r",
    function() ns.TogglePicker() end)
local function layoutTabs(folded)
    if ns.Guide() then ns.OpenTab(ns.Guide()) end
    local open = folded and {} or ns.OpenGuides()
    local newH = folded and 0 or 22
    if newH ~= tabsH then
        tabsH = newH
        lvlText:SetPoint("TOPLEFT", 12, -48 - tabsH); eta:SetPoint("TOPRIGHT", -12, -49 - tabsH)
        bar:ClearAllPoints(); bar:SetPoint("TOPLEFT", 12, -66 - tabsH); bar:SetPoint("TOPRIGHT", -12, -66 - tabsH)
        card:ClearAllPoints(); card:SetPoint("TOPLEFT", 10, -CARD_TOP - tabsH); card:SetPoint("TOPRIGHT", -10, -CARD_TOP - tabsH)
    end
    local n = #open
    -- tabs share the strip left of the + (at most 140 px each), like browser tabs
    local w = n > 0 and math.min(140, math.floor((f:GetWidth() - 20 - 21 - (n - 1) * 3) / n)) or 0
    local second = ns.Char() and ns.Char().arrow2
    for i = 1, math.max(n, #tabs) do
        local b = tab(i)
        local g = i <= n and open[i]
        b.guide = g or nil
        if g then
            local on = ns.Guide() == g
            b:SetWidth(w); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 10 + (i - 1) * (w + 3), -44)
            b.t:SetText((second == g.id and "|cffffd166>|r " or "") .. tabName(g))
            b.t:SetTextColor(unpack(on and C.txt or C.dim))
            b.t:SetPoint("RIGHT", n > 1 and -17 or -6, 0); b.x:SetShown(n > 1) -- the last tab stays
            b:SetBackdropColor(on and 0.16 or 0.07, on and 0.10 or 0.05, on and 0.28 or 0.11, 1)
            b:SetBackdropBorderColor(unpack(on and C.accent or C.line))
            b:Show()
        else b:Hide() end
    end
    plus:ClearAllPoints(); plus:SetPoint("TOPLEFT", 10 + n * (w + 3), -44); plus:SetShown(not folded)
end
ns.LayoutTabs = layoutTabs

local update = ns.UpdateGuide
local body = { lvlText, eta, card, foot, rule } -- shown unless folded (made once: this runs on every change)
function ns.UpdateGuide()
    if not f:IsShown() then return end -- hidden: nothing to draw (showing it redraws: the OnShow hook)
    update()
    layoutTabs(ns.GuideFolded())
    local folded = ns.GuideFolded()
    for _, r in ipairs(body) do r:SetShown(not folded) end
    bar:SetBarShown(not folded)
    if folded then sb:Hide(); for _, r in ipairs(rows) do r:Hide() end
    elseif ns.GuideOpt("compact") then -- the current step only: the window ends under the card
        sb:Hide(); foot:Hide(); for _, r in ipairs(rows) do r:Hide() end
        if card:IsShown() then f:SetHeight(CARD_TOP + tabsH + card:GetHeight() + 10) end
    end
end

-- Hide in combat: the window goes while you fight and comes back after (unless you hid it yourself meanwhile).
local hiddenForCombat
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED"); combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if ns.GuideOpt("hideInCombat") and f:IsShown() then hiddenForCombat = true; f:Hide() end
    else
        if hiddenForCombat then hiddenForCombat = nil; f:Show() end
        if ns.HideTrackerNow then ns.HideTrackerNow() end -- a tracker hide that waited for the fight to end
    end
end)

-- The game's quest tracker (Forever: ObjectiveTrackerFrame; Classic: QuestWatchFrame), kept hidden while the option is on.
-- It can hold secure quest-item buttons, so it's never hidden in combat (a blocked action): the hide waits for the
-- fight to end. It's shown again only when you turn the option off, not on every other option change.
local function tracker() return ObjectiveTrackerFrame or QuestWatchFrame end
local trackerHooked, trackerHidden
function ns.HideTrackerNow()
    local t = tracker()
    if not (t and ns.GuideOpt("hideTracker") and t:IsShown()) or InCombatLockdown() then return end
    t:Hide()
end
function ns.ApplyGuideOpts()
    f:SetAlpha(ns.GuideOpt("alpha") or 1)
    local t = tracker()
    if t then
        if ns.GuideOpt("hideTracker") then
            if not trackerHooked then
                trackerHooked = true
                t:HookScript("OnShow", function() ns.HideTrackerNow() end)
            end
            trackerHidden = true
            ns.HideTrackerNow()
        elseif trackerHidden then trackerHidden = nil; if not InCombatLockdown() then t:Show() end end
    end
    if not ns.GuideOpt("compact") and not ns.GuideFolded() then f:SetHeight(SoIPathDB.guideH or 470) end
    ns.UpdateGuide()
end
function ns.FoldGuide(on)
    SoIPathDB = SoIPathDB or {}
    SoIPathDB.guideFolded = on or nil
    foldBtn.icon:SetTexture("Interface\\AddOns\\SoI_Path\\Media\\ui\\" .. (on and "chevron" or "chevdown"))
    foldBtn.tip = on and "Unfold the guide window" or "Fold the guide window to its title bar"
    f:SetHeight(on and HEADER_H or SoIPathDB.guideH or 470)
    ns.ApplyGuideLock()
    ns.UpdateGuide()
end
ns.OnChange(ns.UpdateGuide)

-- Guide picker (the + on the tabs) -----------------------------------------------------------
-- Zygor's guide menu as its own window: categories on the left, their guides on the right. Picking a guide follows it in
-- a new tab; a part of your route jumps the route there.
local WHITE = "Interface\\Buttons\\WHITE8x8"
local function listGuides(category)
    local out = {}
    for _, g in ipairs(ns.guides) do if g.kind == "list" and g.category == category then out[#out + 1] = g end end
    table.sort(out, function(a, b) return a.lo < b.lo or (a.lo == b.lo and ns.GuideTitle(a) < ns.GuideTitle(b)) end)
    return out
end
ns.ListGuides = listGuides

-- key, label, glyph
ns.PICKER_CATS = { { "leveling", "Leveling", "leveling" }, { "Dungeons", "Dungeons", "dungeons" }, { "Events", "Events", "events" },
    { "Reputations", "Reputations", "reputations" }, { "professions", "Professions", "professions" },
    { "talents", "Leveling talents", "talents" } }

-- The category holding the guide you follow (the picker opens on it).
local function catOf(g)
    if not g or g.kind == "leveling" or g.kind == "starter" or g.kind == "zone" then return "leveling" end
    if g.kind == "profession" then return "professions" end
    if g.kind == "list" then return g.category end
    return "leveling"
end

-- One category's rows: { left, right, onClick, color, keepOpen }; rows without onClick are small section headers.
function ns.PickerEntries(cat)
    local out, lvl, cur = {}, UnitLevel("player"), ns.Guide()
    local function add(l, r, fn, color, keep) out[#out + 1] = { l, r or "", fn, color, keep } end
    local function following(g) return cur == g and "|cffa66bfffollowing|r" or nil end
    if cat == "leveling" then
        local route = ns.LevelingGuide()
        if route then
            local speed = ns.Mode() == "speed"
            add(speed and "YOUR ROUTE · SPEED" or "YOUR ROUTE · COMPLETIONIST")
            add(speed and "Switch to completionist" or "Switch to speed", speed and "every quest, to 60 and past it" or "the fastest way to 60",
                function() ns.SetMode(speed and "completionist" or "speed") end, C.dim, true)
            local at, suggested = ns.GuideStep(route), nil
            for _, sec in ipairs(ns.Sections(route)) do
                local a, b = route.steps[sec.from].lvl or 1, route.steps[sec.to].lvl or 1
                local here = cur == route and at >= sec.from and at <= sec.to
                local done = at > sec.to
                local sugg = not suggested and not done and b >= lvl
                if sugg then suggested = sec end
                add(("%s (%d-%d)"):format(ns.SectionName(sec), a, b),
                    here and "|cffa66bffhere|r" or done and "|cff5ee38adone|r" or sugg and "|cffffd166suggested|r" or "",
                    function() ns.JumpTo(route, sec.from) end, done and C.dim or nil)
            end
        end
        local starters = {}
        for _, g in ipairs(ns.guides) do if g.kind == "starter" then starters[#starters + 1] = g end end
        if #starters > 0 then add("START ZONES") end
        for _, g in ipairs(starters) do add(g.name, following(g) or "", function() ns.Follow(g) end) end
        local log, zones = ns.LogGuide(), ns.OpenZones()
        if #log.steps > 0 or #zones > 0 then add("ZONES WITH QUESTS LEFT") end
        if #log.steps > 0 then
            add("Everything in my log, nearest first", cur and cur.id == "log" and "|cffa66bfffollowing|r" or ("%d steps"):format(#log.steps),
                function() ns.ResetProgress(log); ns.Follow(log) end)
        end
        for _, z in ipairs(zones) do
            local on = cur and cur.id == "zone:" .. z.map
            add(("%s (%d-%d)"):format(z.name, z.lo, z.hi), on and "|cffa66bfffollowing|r" or ("%d open quests"):format(z.quests),
                function() local zg = ns.ZoneGuide(z.map); ns.ResetProgress(zg); ns.Follow(zg) end)
        end
    elseif cat == "professions" then
        for _, g in ipairs(ns.guides) do
            if g.kind == "profession" then add(g.name, following(g) or "", function() ns.Follow(g) end) end
        end
    elseif cat == "talents" then
        local on, why
        if ns.TalentBuild then on, why = ns.TalentBuild() end
        if why == "chosen" then add("Automatic (follow my points)", "", function() ns.TalentChoose("auto") end) end
        for _, b in ipairs(ns.TalentBuilds and ns.TalentBuilds() or {}) do
            add(b.spec, b == on and ("|cffa66bfffollowing|r" .. (why ~= "chosen" and (" (" .. why .. ")") or "")) or "",
                function() ns.TalentChoose(b.spec); ns.TalentList() end)
        end
    else
        for _, g in ipairs(listGuides(cat)) do
            local range = g.lo == g.hi and ("%d"):format(g.lo) or ("%d-%d"):format(g.lo, g.hi)
            add(("%s (%s)"):format(ns.GuideTitle(g), range), following(g) or ("%d quests"):format(g.quests),
                function() ns.Follow(g) end, g.hi < lvl - 10 and C.dim or nil)
        end
    end
    return out
end

local picker = ns.Panel(UIParent, "SoIPathPicker", 580, 440)
picker:SetPoint("CENTER"); picker:SetFrameStrata("DIALOG"); picker:Hide()
ns.Movable(picker); ns.Shadow(picker); ns.Sheen(picker, 0.04, 44)
tinsert(UISpecialFrames, "SoIPathPicker") -- Escape closes it
local pLogo = ns.Logo(picker, 22); pLogo:SetPoint("TOPLEFT", 11, -9)
local pTitle = ns.Text(picker, 12, C.txt, nil, true); pTitle:SetPoint("TOPLEFT", pLogo, "TOPRIGHT", 8, 0); pTitle:SetText("Open a guide")
local pSub = ns.Text(picker, 9, C.dim); pSub:SetPoint("TOPLEFT", pTitle, "BOTTOMLEFT", 0, -3)
pSub:SetText("It opens in a new tab on the guide window; each tab keeps its place.")
local pClose = ns.IconButton(picker, "close", 22, "Close (Esc)", function() picker:Hide() end); pClose:SetPoint("TOPRIGHT", -8, -9)
local pRule = ns.Rule(picker); pRule:SetPoint("TOPLEFT", 1, -40); pRule:SetPoint("TOPRIGHT", -1, -40)
local side = ns.Panel(picker, nil, 170, nil, { 0.04, 0.025, 0.07, 1 }, C.line)
side:SetPoint("TOPLEFT", 1, -41); side:SetPoint("BOTTOMLEFT", 1, 1)

local pickCat = "leveling"
local drawPicker -- below
local catBtns = {}
for i, c in ipairs(ns.PICKER_CATS) do
    local b = ns.Panel(side, nil, 158, 30, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }) -- .name, not .t: the tests click hub pages by .t
    b:SetPoint("TOPLEFT", 6, -8 - (i - 1) * 32); b:EnableMouse(true)
    b.icon = ns.Glyph(b, c[3], 14, C.faint, "ARTWORK"); b.icon:SetPoint("LEFT", 10, 0)
    b.name = ns.Text(b, 11, C.dim); b.name:SetPoint("LEFT", 32, 0); b.name:SetText(c[2])
    b.bar = b:CreateTexture(nil, "OVERLAY"); b.bar:SetTexture(WHITE); b.bar:SetSize(3, 30); b.bar:SetPoint("LEFT")
    b.bar:SetVertexColor(unpack(C.accent))
    b:SetScript("OnMouseUp", function() pickCat = c[1]; drawPicker(true) end)
    b:SetScript("OnEnter", function(self) if pickCat ~= c[1] then self:SetBackdropColor(1, 1, 1, 0.035); self.name:SetTextColor(unpack(C.txt)) end end)
    b:SetScript("OnLeave", function(self) if pickCat ~= c[1] then self:SetBackdropColor(0, 0, 0, 0); self.name:SetTextColor(unpack(C.dim)) end end)
    catBtns[c[1]] = b
end

local pScroll, pList = ns.ScrollArea(picker)
pScroll:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, -10); pScroll:SetPoint("BOTTOMRIGHT", -22, 12)
local empty = ns.Text(pList, 11, C.dim); empty:SetPoint("TOPLEFT", 10, -6); empty:SetText("Nothing here for your character yet.")

local ROW_H, HEAD_H, items = 26, 24, {}
local function item(n)
    local b = items[n]
    if not b then
        b = CreateFrame("Button", nil, pList)
        b.hl = b:CreateTexture(nil, "BACKGROUND"); b.hl:SetAllPoints(); b.hl:SetColorTexture(0.651, 0.420, 1, 0.12); b.hl:Hide()
        b.mark = b:CreateTexture(nil, "ARTWORK"); b.mark:SetColorTexture(unpack(C.accent)); b.mark:SetWidth(2)
        b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT"); b.mark:Hide()
        b.l = ns.Text(b, 12); b.l:SetPoint("LEFT", 10, 0); b.l:SetWordWrap(false)
        b.r = ns.Text(b, 10, C.dim); b.r:SetPoint("RIGHT", -8, 0); b.r:SetJustifyH("RIGHT")
        b.l:SetPoint("RIGHT", b.r, "LEFT", -6, 0)
        b.rule = ns.Rule(b, 0.07); b.rule:SetPoint("BOTTOMLEFT", 10, 3); b.rule:SetPoint("BOTTOMRIGHT", -8, 3)
        b:SetScript("OnEnter", function(self) if self.fn then self.hl:Show(); self.mark:Show() end end)
        b:SetScript("OnLeave", function(self) self.hl:Hide(); self.mark:Hide() end)
        b:SetScript("OnClick", function(self)
            if not self.fn then return end
            if self.keep then self.fn(); drawPicker() else picker:Hide(); self.fn() end -- a mode switch stays open
        end)
        items[n] = b
    end
    b:ClearAllPoints(); b:Show()
    return b
end

function drawPicker(top)
    for key, b in pairs(catBtns) do
        local on = key == pickCat
        b:SetBackdropColor(on and 0.651 or 0, on and 0.420 or 0, on and 1 or 0, on and 0.12 or 0)
        b.name:SetTextColor(unpack(on and C.txt or C.dim)); b.icon:SetVertexColor(unpack(on and C.accent or C.faint)); b.bar:SetShown(on)
    end
    for _, b in ipairs(items) do b:Hide() end
    local entries = ns.PickerEntries(pickCat)
    local w = picker:GetWidth() - 170 - 12 - 22
    pList:SetWidth(w)
    local y = 0
    for n, e in ipairs(entries) do
        local b = item(n)
        local head = not e[3]
        b:SetHeight(head and HEAD_H or ROW_H); b:SetPoint("TOPLEFT", 0, -y); b:SetWidth(w)
        y = y + (head and HEAD_H or ROW_H)
        b.l:SetText(e[1]); b.r:SetText(e[2]); b.fn = e[3]; b.keep = e[5]
        b.l:SetFont(head and ns.FONT_HEAD or ns.FONT, head and 9 or 12, "")
        b.l:SetTextColor(unpack(head and C.faint or e[4] or C.txt))
        b.rule:SetShown(head)
    end
    empty:SetShown(#entries == 0)
    pList:SetHeight(math.max(10, y))
    if top then pScroll:ScrollToTop() end
    picker:Show()
end

function ns.TogglePicker(cat)
    if picker:IsShown() and not cat then picker:Hide(); return end
    pickCat = cat or catOf(ns.Guide())
    drawPicker(true)
end
function ns.PickerShown() return picker:IsShown() end
