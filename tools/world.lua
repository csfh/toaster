-- A small fake of the game for the hook tests: Toaster's real files (Style, Core, Format, in the toc's order) and the
-- hook files a test names, loaded into an environment of their own (not the test's _G), so a test sends the game's
-- events in and reads the cards that come out. Nothing is stubbed between a hook and Core: ns.listen, ns.after,
-- ns.bind, ns.option and the hook's switch are Core's own. The world stands in for the game only:
--
--   frames      CreateFrame keeps each frame's registered events (RegisterEvent, RegisterUnitEvent, UnregisterEvent,
--               UnregisterAllEvents) and scripts; w:fire(event, ...) delivers to every frame registered for it, in the
--               order they registered (a unit event only for its units)
--   the clock   GetTime; C_Timer.After, NewTimer and NewTicker; w:advance(seconds) moves it on in steps of 0.1 s, running
--               the timers that are due and then every shown frame's OnUpdate
--   hooksecurefunc   the hooked global calls the original, then the hook
--   the cards   Toast.lua (the card frame) is not loaded: the world gives Core its cards (ns.acquireFrame), and records
--               what Core writes on them. w.shown: every time Core draws a card (a new one, or one updated in place):
--               { kind, title, description, id, new }. w.cards: one entry per card made, as it is now (and `released`
--               once Core is done with it).
--   errors      what reaches the game's error handler (Core's hook runner sends a hook's errors there) and any error
--               out of a frame's script or a timer: w.errors. A test asserts it stays empty.
--
--   local World = dofile(here .. "/world.lua")
--   local w = World.new{ hooks = { "Mail" }, game = { SendMail = function() end, ... }, saved = { ... } }
--   w:login()                          PLAYER_LOGIN (Core sets up the hooks that are switched on), PLAYER_ENTERING_WORLD
--   w:fire("MAIL_SEND_SUCCESS")        an event
--   w:advance(60)                      a minute passes
--   w:switch("mail", false)            the hook's switch, as the settings page sets it (ns.setHookEnabled)
--   w:option("mailExpiring", false)    a finer switch, the same way (ns.setOption)
--   w:find(id) / w:titles()            what was drawn; w:clear() forgets it
--
-- `game` is copied into the world before any file loads (a hook file may look at the game as it loads); anything the
-- test changes later is set on w.env. A name the world does not give is missing, as in a client that lacks it.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local src = here .. "/../src/"

local World = {}
World.__index = World

local STEP = 0.1 -- seconds per frame (Core clamps a frame's dt to this)

-- The Lua the game gives every addon: the 5.1 base library and its tables, and the game's own aliases.
local LUA = {}
for _, name in ipairs({ "assert", "error", "ipairs", "next", "pairs", "pcall", "print", "rawequal", "rawget", "rawset",
    "select", "setmetatable", "getmetatable", "tonumber", "tostring", "type", "unpack", "xpcall", "string", "table",
    "math", "coroutine" }) do
    LUA[name] = _G[name]
end
LUA.date, LUA.time = os.date, os.time
LUA.format, LUA.strfind, LUA.strmatch, LUA.strlower, LUA.strupper, LUA.strsub, LUA.strlen, LUA.gsub =
    string.format, string.find, string.match, string.lower, string.upper, string.sub, string.len, string.gsub
LUA.tinsert, LUA.tremove, LUA.sort, LUA.floor, LUA.ceil, LUA.abs, LUA.min, LUA.max =
    table.insert, table.remove, table.sort, math.floor, math.ceil, math.abs, math.min, math.max
LUA.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

--------------------------------------------------------------------------------
-- Frames
--------------------------------------------------------------------------------

local Frame = {}
Frame.__index = function(_, name)
    local method = Frame[name]
    -- (a method the world lacks is an error, not a silent nothing; a field that is not set is just nil)
    if method == nil and type(name) == "string" and name:match("^%u") then
        error("world: frame:" .. name .. " is not modelled", 2)
    end
    return method
end

-- Calls that only change the look: accepted, nothing to keep.
for _, name in ipairs({ "SetSize", "SetWidth", "SetHeight", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetFrameStrata",
    "SetFrameLevel", "SetScale", "SetAlpha", "EnableMouse", "SetParent" }) do
    Frame[name] = function() end
end

function Frame:RegisterEvent(event)
    if not self.events[event] then self.world:order(self, event) end
    self.events[event] = true
end
function Frame:RegisterUnitEvent(event, ...)
    local units = {}
    for i = 1, select("#", ...) do units[select(i, ...)] = true end
    if not self.events[event] then self.world:order(self, event) end
    self.events[event] = units
end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsEventRegistered(event) return self.events[event] ~= nil end
function Frame:SetScript(kind, fn) self.scripts[kind] = fn end
function Frame:GetScript(kind) return self.scripts[kind] end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:IsShown() return self.shown end
function Frame:IsVisible()
    local f = self
    while f do
        if not f.shown then return false end
        f = f.parent
    end
    return true
end
function Frame:IsMouseOver() return false end
function Frame:GetWidth() return 0 end
function Frame:GetHeight() return 0 end

function World:frame(parent)
    local f = setmetatable({ world = self, events = {}, scripts = {}, shown = true, parent = parent }, Frame)
    self.frames[#self.frames + 1] = f
    return f
end

-- Delivery follows the order frames registered for an event.
function World:order(frame, event)
    local list = self.listeners[event] or {}
    self.listeners[event] = list
    for _, f in ipairs(list) do if f == frame then return end end
    list[#list + 1] = frame
end

-- An error the game would report (its handler shows it; the game goes on).
function World:report(err) self.errors[#self.errors + 1] = tostring(err) end

local function run(world, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then world:report(err) end
end

function World:fire(event, ...)
    local unit = ...
    for _, f in ipairs({ unpack(self.listeners[event] or {}) }) do
        local registered = f.events[event]
        local handler = f.scripts.OnEvent
        if registered and handler and (registered == true or registered[unit]) then run(self, handler, f, event, ...) end
    end
end

-- Whether any frame is listening for `event` now.
function World:listening(event)
    for _, f in ipairs(self.listeners[event] or {}) do
        if f.events[event] and f.scripts.OnEvent then return true end
    end
    return false
end

--------------------------------------------------------------------------------
-- The clock
--------------------------------------------------------------------------------

function World:schedule(seconds, fn, timer)
    self.seq = self.seq + 1
    local entry = { due = self.now + math.max(tonumber(seconds) or 0, 0), seq = self.seq, fn = fn, timer = timer,
        ready = self.tick + 1 } -- (never before the next frame, as in the game)
    self.timers[#self.timers + 1] = entry
    return entry
end

-- A timer handle (C_Timer.NewTimer, NewTicker): `iterations` runs (nil: until cancelled).
local function newTimer(world, seconds, fn, iterations)
    local timer = { cancelled = false }
    function timer.Cancel(self) self.cancelled = true end
    function timer.IsCancelled(self) return self.cancelled end
    local left = iterations
    local function fire()
        if timer.cancelled then return end
        fn(timer)
        if left then left = left - 1 end
        if not timer.cancelled and (left == nil or left > 0) then world:schedule(seconds, fire, timer) end
    end
    world:schedule(seconds, fire, timer)
    return timer
end

function World:advance(seconds)
    local target = self.now + seconds
    while self.now < target - 1e-9 do
        local dt = math.min(STEP, target - self.now)
        self.now = self.now + dt
        self.tick = self.tick + 1
        -- the timers that are due, earliest first
        while true do
            local best, at
            for i, entry in ipairs(self.timers) do
                if entry.due <= self.now + 1e-9 and entry.ready <= self.tick
                    and (not best or entry.due < best.due or (entry.due == best.due and entry.seq < best.seq)) then
                    best, at = entry, i
                end
            end
            if not best then break end
            table.remove(self.timers, at)
            if not (best.timer and best.timer.cancelled) then run(self, best.fn) end
        end
        for _, f in ipairs({ unpack(self.frames) }) do
            local onUpdate = f.scripts.OnUpdate
            if onUpdate and f:IsVisible() then run(self, onUpdate, f, dt) end
        end
    end
end

--------------------------------------------------------------------------------
-- The cards (in place of Toast.lua's card frame: what Core asks of it)
--------------------------------------------------------------------------------

local HEIGHT = 56

function World:card()
    local world = self
    local card = { height = HEIGHT }
    world.cards[#world.cards + 1] = card
    function card.SetContent(c, t)
        local shown = { kind = t.type, title = t.message, description = t.description, id = t.id, new = c.id == nil }
        c.kind, c.title, c.description, c.id, c.toast = t.type, t.message, t.description, t.id, t
        world.shown[#world.shown + 1] = shown
        return c.height
    end
    function card.SetDescription(c) c.description = c.toast.description; return c.height end
    function card.SetExpanded(c) return c.height end
    function card.Refit() return nil end
    function card.SetProgress(c, value) c.progress = value end
    function card.IsMouseOver() return false end
    for _, name in ipairs({ "SetHover", "SetTucked", "SetLevel", "SetInteractive", "SetScale", "SetAlpha",
        "ClearAllPoints", "SetPoint", "SetPhase" }) do
        card[name] = function() end
    end
    return card
end

-- The last time a card with this id was drawn (nil if none was).
function World:find(id)
    for i = #self.shown, 1, -1 do
        if self.shown[i].id == id then return self.shown[i] end
    end
end

-- How many times a card with this id was drawn.
function World:count(id)
    local n = 0
    for _, s in ipairs(self.shown) do if s.id == id then n = n + 1 end end
    return n
end

-- "kind: title" for everything drawn, in order, joined by " / ".
function World:titles()
    local out = {}
    for _, s in ipairs(self.shown) do out[#out + 1] = tostring(s.kind) .. ": " .. tostring(s.title) end
    return table.concat(out, " / ")
end

function World:clear() self.shown = {} end

--------------------------------------------------------------------------------
-- The world
--------------------------------------------------------------------------------

local CORE = { ["Style.lua"] = true, ["Core.lua"] = true, ["Format.lua"] = true }

-- opts: hooks = { "Mail", ... } (files in src/Hooks), game = { name = value } (the game's API and strings),
-- saved = ToasterDB as the saved file has it at login (default: a fresh install), now = the clock's start.
function World.new(opts)
    opts = opts or {}
    local w = setmetatable({ frames = {}, listeners = {}, timers = {}, cards = {}, shown = {}, errors = {},
        now = opts.now or 1000, tick = 0, seq = 0, loggedIn = false }, World)

    local env = setmetatable({}, { __index = LUA })
    env._G = env
    w.env = env
    env.GetTime = function() return w.now end
    env.geterrorhandler = function() return function(err) w:report(err) end end
    env.IsLoggedIn = function() return w.loggedIn end
    env.UIParent = w:frame(nil)
    env.CreateFrame = function(_, name, parent)
        local f = w:frame(parent or nil)
        if type(name) == "string" then env[name] = f end
        return f
    end
    env.C_Timer = {
        After = function(seconds, fn) w:schedule(seconds, fn) end,
        NewTimer = function(seconds, fn) return newTimer(w, seconds, fn, 1) end,
        NewTicker = function(seconds, fn, iterations) return newTimer(w, seconds, fn, iterations) end,
    }
    env.hooksecurefunc = function(a, b, c)
        local owner, name, hook = env, a, b
        if type(a) == "table" then owner, name, hook = a, b, c end
        local original = owner[name]
        assert(type(original) == "function", "world: hooksecurefunc on a missing function " .. tostring(name))
        owner[name] = function(...)
            local results = { original(...) }
            hook(...)
            return unpack(results)
        end
    end
    for name, value in pairs(opts.game or {}) do env[name] = value end

    local ns = {}
    w.ns = ns
    function ns.acquireFrame() return w:card() end
    function ns.releaseFrame(card) card.released = true end

    local wanted = {}
    for _, hook in ipairs(opts.hooks or {}) do wanted["Hooks\\" .. hook .. ".lua"] = true end
    for line in io.lines(src .. "Toaster.toc") do
        local file = line:match("^([%w_\\]+%.lua)%s*$")
        if file and (CORE[file] or wanted[file]) then
            wanted[file] = nil
            local chunk = assert(loadfile(src .. file:gsub("\\", "/")))
            setfenv(chunk, env)
            chunk("Toaster", ns)
        end
    end
    assert(next(wanted) == nil, "world: a hook file the toc does not list: " .. tostring(next(wanted)))
    w.saved = opts.saved or {}
    return w
end

-- The login: the saved file is read, PLAYER_LOGIN (Core sets up every hook that is switched on), then the player enters
-- the world.
function World:login()
    self.env.ToasterDB = self.saved
    self.loggedIn = true
    self:fire("PLAYER_LOGIN")
    self:fire("PLAYER_ENTERING_WORLD", true, false)
    return self
end

function World:switch(name, on) self.ns.setHookEnabled(name, on) end
function World:option(key, on) self.ns.setOption(key, on) end

return World
