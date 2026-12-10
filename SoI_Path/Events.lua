local _, ns = ...
-- Events: which holiday is on today, from the game's calendar (C_Calendar), matched to our event guides by name. When
-- one is on, ask once per event and month whether to follow its guide (like the class-training question). The
-- Darkmoon Faire has a guide per location: the calendar's title or description names it, else the one on your
-- continent. Without a calendar API nothing is asked and the Events page just lists the guides.
local C = ns.C
local active = {} -- event guide -> true while its event is on

local function today()
    local now = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    local shown = C_Calendar and C_Calendar.GetMonthInfo and C_Calendar.GetMonthInfo(0)
    if not (now and shown and now.monthDay) then return nil end
    -- monthOffset is relative to the month the calendar shows, which the player may have paged away from
    return (now.year * 12 + now.month) - (shown.year * 12 + shown.month), now.monthDay, now
end

function ns.ReadCalendar()
    if not (C_Calendar and C_Calendar.GetNumDayEvents and C_Calendar.GetDayEvent) then return end
    local offset, day = today()
    if not offset then return end
    local holidays = {}
    for i = 1, C_Calendar.GetNumDayEvents(offset, day) or 0 do
        local e = C_Calendar.GetDayEvent(offset, day, i)
        if e and e.title and (e.calendarType == nil or e.calendarType == "HOLIDAY") then
            local h = C_Calendar.GetHolidayInfo and C_Calendar.GetHolidayInfo(offset, day, i)
            holidays[#holidays + 1] = e.title .. " " .. (h and h.description or "")
        end
    end
    active = {}
    local faire, faireSeen = {}, false
    for _, g in ipairs(ns.ListGuides and ns.ListGuides("Events") or {}) do
        local base, place = g.name:match("^(.-) %((.+)%)$")
        base = base or g.name
        for _, text in ipairs(holidays) do
            if text:find(base, 1, true) then
                if not place then active[g] = true
                else
                    faireSeen = true; faire[#faire + 1] = g
                    if text:find(place:match("^%S+"), 1, true) then active[g] = true end -- "Mulgore" / "Elwynn"
                end
            end
        end
    end
    local named = 0
    for _, g in ipairs(faire) do if active[g] then named = named + 1 end end
    if faireSeen and named ~= 1 then -- the calendar names neither or both (it lists both in game): the one on your continent
        local _, _, cont = ns.PlayerWorld()
        for _, g in ipairs(faire) do active[g] = (cont == 1) == (g.name:find("Mulgore", 1, true) ~= nil) or nil end
    end
end

function ns.EventOn(g) return active[g] == true end
function ns.ActiveEvents()
    local out = {}
    for g in pairs(active) do out[#out + 1] = g end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- The question --------------------------------------------------------------------------------------------------
local pop = ns.Panel(UIParent, "SoIPathEventPrompt", 360, 150); ns.Shadow(pop); ns.Sheen(pop, 0.04, 44)
pop:SetPoint("CENTER", 0, 0); pop:SetFrameStrata("DIALOG"); pop:Hide()
ns.Movable(pop)
local logo = ns.Logo(pop, 18); logo:SetPoint("TOPLEFT", 14, -14)
local title = ns.Text(pop, 14); title:SetPoint("LEFT", logo, "RIGHT", 8, 0); title:SetPoint("RIGHT", pop, "RIGHT", -14, 0)
local body = ns.Text(pop, 11, C.txt); body:SetPoint("TOPLEFT", 14, -44); body:SetPoint("RIGHT", -14, 0)
local asking
local follow = ns.Button(pop, "Follow its guide", true, function()
    pop:Hide()
    if asking then ns.Follow(asking); ns.ShowGuideWindow() end
end, 160, 26)
follow:SetPoint("BOTTOMRIGHT", -14, 14)
local later = ns.Button(pop, "Not now", false, function() pop:Hide() end, 160, 26)
later:SetPoint("BOTTOMLEFT", 14, 14)

-- Ask about the first event on now that wasn't asked about this month and isn't the guide you follow.
function ns.AskEvents()
    local c = ns.Char()
    if not c or pop:IsShown() or (InCombatLockdown and InCombatLockdown()) then return false end
    local _, _, now = today()
    local month = now and (now.year .. "-" .. now.month) or "?"
    c.eventAsked = c.eventAsked or {}
    for _, g in ipairs(ns.ActiveEvents()) do
        local key = (g.name:match("^(.-) %(") or g.name) .. ":" .. month -- one question per event (both faires are one)
        if not c.eventAsked[key] and ns.Guide() ~= g then
            c.eventAsked[key] = true
            asking = g
            title:SetText(("%s is on now"):format(g.name))
            body:SetText(("Follow the %s guide? %d quests; your leveling route keeps its place and you can go back to it from the guide picker."):format(g.name, g.quests))
            pop:Show()
            return true
        end
    end
    return false
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD"); f:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then
        if C_Calendar and C_Calendar.OpenCalendar then C_Calendar.OpenCalendar() end -- the list arrives as an event
        C_Timer.After(5, function() ns.ReadCalendar(); ns.AskEvents() end)
    else
        ns.ReadCalendar(); ns.AskEvents()
    end
end)
