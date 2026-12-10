local _, ns = ...
-- Class training is a suggestion, not a route step: when you have new spells to learn (2+ levels since you last
-- opened a class trainer), ask. "Train now" follows a one-step detour to the nearest trainer and returns to the
-- route once you open one; "Not now" asks again two levels later. Settings can turn the question off.
local C = ns.C

function ns.TrainPromptOn() local c = ns.Char(); return c ~= nil and c.trainPrompt ~= false end

local function trainers()
    local _, class = UnitClass("player")
    return ns.ClassTrainers and class and ns.ClassTrainers[class]
end

-- New spells waiting: level 4+, two levels past your last class trainer visit, not put off for this level.
function ns.TrainingDue(lvl)
    local c = ns.Char()
    lvl = lvl or UnitLevel("player")
    return c ~= nil and trainers() ~= nil and lvl >= 4 and lvl >= (c.trainedAt or 0) + 2 and lvl > (c.trainSnooze or 0)
end

function ns.TrainingDetour(lvl)
    return { kind = "detour", id = "detour:train", name = "Class training",
        steps = { { "classtrain", lvl = lvl or UnitLevel("player"), at = trainers() } } }
end

local pop = ns.Panel(UIParent, "SoIPathTrainPrompt", 360, 150); ns.Shadow(pop); ns.Sheen(pop, 0.04, 44)
pop:SetPoint("CENTER", 0, 160); pop:SetFrameStrata("DIALOG"); pop:Hide()
ns.Movable(pop)
local logo = ns.Logo(pop, 18); logo:SetPoint("TOPLEFT", 14, -14)
local title = ns.Text(pop, 14); title:SetPoint("LEFT", logo, "RIGHT", 8, 0); title:SetPoint("RIGHT", pop, "RIGHT", -14, 0)
local body = ns.Text(pop, 11, C.txt); body:SetPoint("TOPLEFT", 14, -44); body:SetPoint("RIGHT", -14, 0)
local asked
local now = ns.Button(pop, "Train now", true, function()
    pop:Hide()
    local g = ns.TrainingDetour(asked)
    ns.ResetProgress(g); ns.Follow(g); ns.ShowGuideWindow()
end, 160, 26)
now:SetPoint("BOTTOMRIGHT", -14, 14)
local later = ns.Button(pop, "Not now", false, function()
    pop:Hide()
    ns.Char().trainSnooze = (asked or UnitLevel("player")) + 1 -- ask again two levels on
end, 160, 26)
later:SetPoint("BOTTOMLEFT", 14, 14)

function ns.AskTraining(lvl)
    lvl = lvl or UnitLevel("player")
    local g = ns.Guide()
    if not ns.TrainPromptOn() or not ns.TrainingDue(lvl) or (g and g.kind == "detour") then return false end
    asked = lvl
    local p = ns.StepPlace({ at = trainers() })
    title:SetText(("New level %d spells to train"):format(lvl))
    body:SetText(p and ("Nearest trainer: |cffffffff%s|r, %s."):format(p[1], p[2]) or "Visit your class trainer.")
    pop:Show()
    return true
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LEVEL_UP"); f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, newLevel)
    if event == "PLAYER_LEVEL_UP" then ns.AskTraining(newLevel) else ns.AskTraining() end
end)
