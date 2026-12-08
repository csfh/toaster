-- Offline test for the combat hook's aura scan and buff timers (Hooks/Combat.lua), through the real hook runtime
-- (tools/world.lua: Core, Style, Format and the hook in a fake game):
--   lua5.1 tools/test_aura.lua        (from anywhere)
-- With the player's auras secret the game RAISES an error from GetAuraDataByIndex ("Auras cannot be accessed when secret
-- while tainted"): it must not abort the hook's setup, and the buffs already watched must stay watched. A watched buff
-- warns a minute before it ends; a timer left by a setup of the hook that has been switched off does nothing.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local World = dofile(here .. "/world.lua")
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local START = 1000 -- the clock at the start of each world
local FORTITUDE = { auraInstanceID = 11, name = "Fortitude", icon = 1, duration = 1800, expirationTime = START + 1800,
    isHelpful = true }

-- A world with the combat hook (not logged in yet); `aura` counts the calls and says whether the auras are secret.
local function combatWorld()
    local aura = { secret = false, calls = 0, byId = 0 }
    local w = World.new({ hooks = { "Combat" }, now = START, game = {
        UnitIsDeadOrGhost = function() return false end,
        C_UnitAuras = {
            GetAuraDataByIndex = function(_, i)
                aura.calls = aura.calls + 1
                if aura.secret then
                    error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'Toaster'")
                end
                if i == 1 then return FORTITUDE end
            end,
        },
    } })
    return w, aura
end

do
    local w, aura = combatWorld()
    check(not w:listening("UNIT_AURA"), "Core waits for the login: nothing of the hook listens before it")

    -- login with secret auras: no error, and the hook's setup still finishes (it listens for UNIT_AURA)
    aura.secret = true
    w:login()
    check(#w.errors == 0, "a secret aura scan at login raises nothing: " .. (w.errors[1] or ""))
    check(w:listening("UNIT_AURA"), "the hook is listening for UNIT_AURA even when the scan could not be read")
    check(aura.calls >= 1, "the scan was tried")

    -- in combat (auras secret) the other ways the hook reads auras raise nothing either
    local before = aura.calls
    w:fire("UNIT_AURA", "player", { isFullUpdate = true })
    check(aura.calls > before, "a full aura update scans again (the scan is what is guarded)")
    -- (an update of a buff that is watched: its data is asked for by instance ID, which raises the same error)
    aura.secret = false
    w:fire("UNIT_AURA", "player", { isFullUpdate = true }) -- (reads Fortitude, id 11, and watches it)
    w.env.C_UnitAuras.GetAuraDataByAuraInstanceID = function()
        aura.byId = aura.byId + 1
        if aura.secret then
            error("GetAuraDataByAuraInstanceID(): Auras cannot be accessed when secret while tainted by 'Toaster'")
        end
    end
    aura.secret = true
    w:fire("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 11 } })
    w:fire("PLAYER_REGEN_ENABLED")
    check(aura.byId >= 1, "the update looked the watched buff up by its instance ID")
    check(#w.errors == 0, "aura updates and leaving combat with secret auras raise nothing: " .. (w.errors[1] or ""))

    -- the buff stayed watched through it all: a minute before it ends, its card
    aura.secret = false
    w:advance(1800 - 60 - 1)
    is(w:find("buff:11"), nil, "no card before the buff's last minute")
    w:advance(2)
    local card = w:find("buff:11")
    is(card and card.kind .. ": " .. card.title, "warning: Fortitude Runs Out", "a minute before the end, its card")
    is(w:count("buff:11"), 1, "... once")
    check(#w.errors == 0, "the buff's timer raises nothing: " .. (w.errors[1] or ""))
end

-- A timer from a setup of the hook that has been switched off (the settings page's switch) does nothing
do
    local w = combatWorld()
    w:login() -- (Fortitude is read and watched: its warning is on a timer)
    w:switch("combat", false)
    w:advance(1800)
    is(#w.shown, 0, "the hook switched off: its buff timer makes no card (" .. w:titles() .. ")")
    check(#w.errors == 0, "... and raises nothing: " .. (w.errors[1] or ""))
end

-- ... nor when it has been switched on again since: only the new setup's timer warns
do
    local w = combatWorld()
    w:login()
    w:advance(100)
    w:switch("combat", false)
    w:switch("combat", true) -- (set up afresh: Fortitude is read and watched again)
    w:advance(1800 - 60 - 100 + 1)
    is(w:count("buff:11"), 1, "switched off and on: the buff warns once, not once per setup")
    check(#w.errors == 0, "... and raises nothing: " .. (w.errors[1] or ""))
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
