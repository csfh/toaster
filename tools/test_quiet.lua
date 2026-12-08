-- Offline test for the pause in raids and battlegrounds (Core.lua), loaded alone with a stub game:
--   lua5.1 tools/test_quiet.lua        (from anywhere)
-- In a raid or battleground instance no toast is made and the ones up are cleared on entering; elsewhere (party dungeons,
-- arenas, the open world) toasts show; the setting `quietInstances` turns the pause off.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0

local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local frames = {}
local function fakeFrame()
    local f = { shown = false, scripts = {}, events = {} }
    frames[#frames + 1] = f
    return setmetatable(f, { __index = function(_, name)
        if name == "SetScript" then return function(self, event, fn) self.scripts[event] = fn end end
        if name == "RegisterEvent" then return function(self, event) self.events[event] = true end end
        if name == "Show" then return function(self) self.shown = true end end
        if name == "Hide" then return function(self) self.shown = false end end
        if name == "IsShown" then return function(self) return self.shown end end
        if name == "IsMouseOver" then return function() return false end end
        return function() end
    end })
end

local function fakeCard()
    local card = { height = 56 }
    function card:SetContent(t) self.toast = t; return self.height end
    function card:SetDescription() return self.height end
    function card:SetExpanded() return self.height end
    function card:Refit() return nil end
    for _, name in ipairs({ "SetProgress", "SetHover", "SetTucked", "SetLevel", "SetInteractive", "SetScale", "SetAlpha",
        "ClearAllPoints", "SetPoint", "SetPhase" }) do card[name] = function() end end
    function card:IsMouseOver() return false end
    return card
end

local cards = {}
local instance = { false, "none" }
_G.UIParent = fakeFrame()
_G.CreateFrame = function() return fakeFrame() end
_G.geterrorhandler = function() return function(err) error(err, 0) end end
_G.unpack = unpack
_G.SlashCmdList = {}
_G.IsInInstance = function() return instance[1], instance[2] end

local ns = {}
function ns.acquireFrame() local card = fakeCard(); cards[#cards + 1] = card; return card end
function ns.releaseFrame() end
assert(loadfile(here .. "/../src/Core.lua"))("Toaster", ns)
local toast = _G.ToastMix

local zone
for _, f in ipairs(frames) do if f.events.PLAYER_ENTERING_WORLD then zone = f end end
check(zone ~= nil and zone.events.ZONE_CHANGED_NEW_AREA, "Core listens for the player entering the world and for a new zone")
local function enter(kind)
    instance = { kind ~= "none" and kind ~= nil, kind or "none" }
    zone.scripts.OnEvent(zone, "PLAYER_ENTERING_WORLD")
end

-- the open world: toasts show
enter("none")
local id = toast.info("Open world")
check(id ~= nil and #cards == 1, "in the open world a toast is made")

-- entering a raid clears what is up, and nothing new is made
enter("raid")
is(toast.update(id, { message = "still there?" }), false, "entering a raid closes the toasts that are up")
local before = #cards
is(toast.success("In a raid"), nil, "in a raid no toast is made (nil, no id)")
is(toast.warning("Again", { id = "x" }), nil, "... whatever its type or id")
is(#cards, before, "... and no card is drawn")

-- leaving: they come back
enter("none")
check(toast.info("Outside again") ~= nil, "leaving the raid brings toasts back")

-- battlegrounds are paused too; party dungeons and arenas are not
enter("pvp")
is(toast.info("In a battleground"), nil, "in a battleground no toast is made")
enter("party")
check(toast.info("In a dungeon") ~= nil, "in a party dungeon toasts show")
enter("arena")
check(toast.info("In an arena") ~= nil, "in an arena toasts show")
enter("scenario")
check(toast.info("In a scenario") ~= nil, "in a scenario toasts show")

-- the setting
ToasterDB = { hooks = {}, options = {} }
enter("raid")
is(toast.info("Paused"), nil, "in a raid with the default setting: paused")
ns.setPauseInInstances(false)
check(ToasterDB.options.quietInstances == false, "the setting is saved as off")
check(toast.info("Not paused") ~= nil, "with the pause off, toasts show in a raid")
toast.info("Up in a raid", { id = "keep" })
enter("none"); enter("raid") -- entering again with the pause off clears nothing
is(toast.update("keep", { message = "still up" }), true, "with the pause off, entering a raid clears nothing")
ns.setPauseInInstances(true)
is(toast.update("keep", { message = "gone?" }), false, "switching the pause on inside a raid clears what is up")
is(toast.info("Paused again"), nil, "... and pauses")
enter("none")
check(toast.info("Out") ~= nil, "outside, the setting changes nothing")

-- a silenced show stores nothing and does not pretend the card was dismissed
enter("raid")
local told = {}
is(toast.info("Gain", { id = "gain", count = 4, onDismiss = function(gone) told[#told + 1] = gone end }), nil,
    "paused: no card")
is(#told, 0, "paused: onDismiss does not run")
is(ns.shown("gain"), nil, "paused: no burst count is left behind")
is(toast.info("Gain", { id = "gain", count = (ns.shown("gain") or 0) + 3 }), nil,
    "the next event sees no count and still opens nothing while paused")
is(ns.shown("gain"), nil, "the next silenced show still stores nothing")
enter("none")
toast.info("After", { id = "gain", count = (ns.shown("gain") or 0) + 3 })
is(ns.shown("gain"), 3, "outside, the next gain starts from nothing the raid stored")

-- the position sample is made in a raid too, and survives entering one
enter("none")
toast.info("Position", { id = "anchor" })
toast.info("Other")
enter("raid")
is(toast.update("anchor", { message = "still here" }), true, "entering a raid clears the toasts but not the position sample")
check(toast.info("Position again", { id = "anchor" }) ~= nil, "the sample can be made inside a raid")
is(toast.info("Some toast"), nil, "... while a toast of any other id is paused")
enter("none")

-- a game without IsInInstance does not fail
_G.IsInInstance = nil
check(pcall(zone.scripts.OnEvent, zone, "PLAYER_ENTERING_WORLD"), "no IsInInstance: the event is let through")
check(toast.info("Unknown place") ~= nil, "... and toasts show")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
