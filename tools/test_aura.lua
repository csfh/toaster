-- Offline test for the combat hook's aura scan (Hooks/Combat.lua), loaded with a stub game:
--   lua5.1 tools/test_aura.lua        (from anywhere)
-- With the player's auras secret the game RAISES an error from GetAuraDataByIndex ("Auras cannot be accessed when secret
-- while tainted"): it must not abort the hook's setup, and the buffs already watched must stay watched.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end

local frames = {}
local function fakeFrame()
    local f = { shown = false, scripts = {}, events = {} }
    frames[#frames + 1] = f
    return setmetatable(f, { __index = function(_, name)
        if name == "SetScript" then return function(self, event, fn) self.scripts[event] = fn end end
        if name == "RegisterEvent" or name == "RegisterUnitEvent" then return function(self, event) self.events[event] = true end end
        if name == "Show" then return function(self) self.shown = true end end
        if name == "Hide" then return function(self) self.shown = false end end
        if name == "IsShown" then return function(self) return self.shown end end
        return function() end
    end })
end

local errors = {}
_G.UIParent = fakeFrame()
_G.CreateFrame = function() return fakeFrame() end
_G.geterrorhandler = function() return function(err) errors[#errors + 1] = tostring(err) end end
_G.unpack = unpack
_G.SlashCmdList = {}
_G.GetTime = function() return 1000 end
_G.UnitIsDeadOrGhost = function() return false end
_G.C_Timer = { After = function() end } -- (a watched buff schedules its warning: not run here)

local secret = false
local calls = 0
_G.C_UnitAuras = {
    GetAuraDataByIndex = function(_, i)
        calls = calls + 1
        if secret then error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'Toaster'") end
        if i == 1 then
            return { auraInstanceID = 11, name = "Fortitude", icon = 1, duration = 1800, expirationTime = 1000 + 1800, isHelpful = true }
        end
    end,
}

local ns = {}
assert(loadfile(here .. "/../src/Core.lua"))("Toaster", ns)
for _, file in ipairs({ "Style.lua", "Format.lua" }) do
    local f = loadfile(here .. "/../src/" .. file)
    if f then f("Toaster", ns) end
end
assert(loadfile(here .. "/../src/Hooks/Combat.lua"))("Toaster", ns)

local login
for _, f in ipairs(frames) do if f.events.PLAYER_LOGIN then login = f end end
check(login ~= nil, "Core waits for the login")

-- login with secret auras: no error, and the hook's setup still finishes (it listens for UNIT_AURA)
secret = true
login.scripts.OnEvent(login)
check(#errors == 0, "a secret aura scan at login raises nothing: " .. (errors[1] or ""))
local listening = false
for _, f in ipairs(frames) do if f.events.UNIT_AURA then listening = true end end
check(listening, "the hook is listening for UNIT_AURA even when the scan could not be read")
check(calls >= 1, "the scan was tried")

-- in combat (auras secret) the other ways the hook reads auras raise nothing either
local auraFrames, regenFrames = {}, {}
for _, f in ipairs(frames) do
    if f.events.UNIT_AURA then auraFrames[#auraFrames + 1] = f end
    if f.events.PLAYER_REGEN_ENABLED then regenFrames[#regenFrames + 1] = f end
end
local function fire(list, event, ...)
    for _, f in ipairs(list) do if f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end end
end
local before = calls
fire(auraFrames, "UNIT_AURA", "player", { isFullUpdate = true })
check(calls > before, "a full aura update scans again (the scan is what is guarded)")
-- (an update of a buff that is watched: its data is asked for by instance ID, which raises the same error)
secret = false
fire(auraFrames, "UNIT_AURA", "player", { isFullUpdate = true }) -- (reads Fortitude, id 11, and watches it)
local byId = 0
_G.C_UnitAuras.GetAuraDataByAuraInstanceID = function()
    byId = byId + 1
    if secret then error("GetAuraDataByAuraInstanceID(): Auras cannot be accessed when secret while tainted by 'Toaster'") end
end
secret = true
fire(auraFrames, "UNIT_AURA", "player", { updatedAuraInstanceIDs = { 11 } })
fire(regenFrames, "PLAYER_REGEN_ENABLED")
check(byId >= 1, "the update looked the watched buff up by its instance ID")
check(#errors == 0, "aura updates and leaving combat with secret auras raise nothing: " .. (errors[1] or ""))

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
