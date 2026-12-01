-- Offline test for the saved-file clean-up at login (Core.lua) and the settings page's fallback (Options.lua
-- ns.openSettings), loaded with a stub game:
--   lua5.1 tools/test_settings.lua        (from anywhere)
-- At login a PvP nameplate log left in ToasterDB by an earlier build is dropped and the other saved keys stay. Without
-- the Settings API the page cannot open: /toaster prints one line saying so, with the commands.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local out = print -- (the game's print is replaced below to catch the fallback's line)

local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; out("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local frames = {}
local function fakeFrame()
    local f = { scripts = {}, events = {} }
    frames[#frames + 1] = f
    return setmetatable(f, { __index = function(_, name)
        if name == "SetScript" then return function(self, event, fn) self.scripts[event] = fn end end
        if name == "RegisterEvent" then return function(self, event) self.events[event] = true end end
        return function() end
    end })
end

_G.UIParent = fakeFrame()
_G.CreateFrame = function() return fakeFrame() end
_G.geterrorhandler = function() return function(err) error(err, 0) end end
_G.unpack = unpack
_G.SlashCmdList = {}
_G.IsInInstance = function() return false, "none" end
_G.CANCEL = "Cancel"
_G.StaticPopupDialogs = {}

local printed = {}
_G.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end

local ns = {}
assert(loadfile(here .. "/../src/Core.lua"))("Toaster", ns)

-- login: the old nameplate log goes, the rest of the saved file is kept
local login
for _, f in ipairs(frames) do if f.events.PLAYER_LOGIN then login = f end end
check(login ~= nil, "Core waits for the login")
ns.applyDisplay = function() end -- (the display is applied at login; not what this checks)

local function logIn(db)
    ToasterDB = db
    return pcall(login.scripts.OnEvent, login, "PLAYER_LOGIN")
end

check(logIn({ enemyLog = { "1.0 add enemy" }, enabled = true, hooks = { pvp = false }, options = {},
    records = { kills = 3 }, position = { x = 1, y = 2 } }), "login with an old enemyLog does not fail")
is(ToasterDB.enemyLog, nil, "the old enemyLog is dropped at login")
is(ToasterDB.hooks.pvp, false, "... and a hook's saved switch is kept")
is(ToasterDB.records.kills, 3, "... and the records are kept")
is(ToasterDB.position.x, 1, "... and the position is kept")

check(logIn({ enemyLog = "not a table" }), "login with a damaged enemyLog does not fail")
is(ToasterDB.enemyLog, nil, "... and it is dropped")

check(logIn({}), "login with no enemyLog does not fail")
is(ToasterDB.enemyLog, nil, "... and there is still none")

-- the saved variable's old name, ToastMixDB: moved over once
ToastMixDB = { hooks = { pvp = false }, options = {}, records = { kills = 7 } }
check(logIn(nil), "login with only the old saved file does not fail")
is(ToasterDB.records and ToasterDB.records.kills, 7, "the old ToastMixDB moves to ToasterDB: records kept")
is(ToasterDB.hooks.pvp, false, "... and a hook's saved switch")
is(ToastMixDB, nil, "... and the old name is emptied")
ToastMixDB = { hooks = {}, options = {}, records = { kills = 1 } }
check(logIn({ hooks = {}, options = {}, records = { kills = 9 } }), "login with both does not fail")
is(ToasterDB.records.kills, 9, "when ToasterDB already has data, it wins")
is(ToastMixDB, nil, "... and the old name is still emptied")

-- settings page: Options.lua needs the page helpers' label table, and nothing else at load
local Page = { L = {} }
ns.Page = Page
assert(loadfile(here .. "/../src/Options.lua"))("Toaster", ns)

-- no Settings API: the fallback prints one line saying the page is not there, with the commands
ToasterDB = { hooks = {}, options = {} }
printed = {}
ns.openSettings()
is(#printed, 1, "without the Settings API, openSettings prints one line")
check(printed[1] and printed[1]:find("settings page is not available on this client", 1, true) ~= nil,
    "... saying the settings page is not available on this client")
check(printed[1] and printed[1]:find("/toaster clear", 1, true) ~= nil
    and printed[1]:find("/toaster minimap", 1, true) ~= nil, "... and listing the /toaster commands")

-- the API is there but the page was never registered (no canvas layout API): still the fallback, and nothing opens
local opened = false
_G.Settings = { OpenToCategory = function() opened = true end }
printed = {}
ns.openSettings()
is(opened, false, "without a registered page, nothing is opened")
is(#printed, 1, "... and the fallback prints one line")
_G.Settings = nil

out(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
