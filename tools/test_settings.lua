-- Offline test for the saved-file clean-up at login (Core.lua) and the settings page (Options.lua), loaded with a stub
-- game:
--   lua5.1 tools/test_settings.lua        (from anywhere)
-- At login a PvP nameplate log and the old page's tab left in ToasterDB by an earlier build are dropped and the other
-- saved keys stay. The page is built from the game's own Settings controls: every file of Toaster's toc is loaded
-- into a stub game whose Settings records what the page adds (anything else the files ask of the game answers with
-- a stand-in), and what is on the page, in order, and what each control reads and changes is checked from that.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local out = print

local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; out("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end
--------------------------------------------------------------------------------
-- The saved file at login: Core.lua alone
--------------------------------------------------------------------------------

do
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

    -- the old page's chosen tab (ToasterDB.ui.tab): the page has no tabs now
    check(logIn({ ui = { tab = "display" }, display = { size = 1.1 }, minimap = { hide = true } }),
        "login with the old page's saved tab does not fail")
    is(ToasterDB.ui, nil, "the old page's saved tab is dropped at login")
    is(ToasterDB.display.size, 1.1, "... and the display settings are kept")
    is(ToasterDB.minimap, nil, "... and the minimap button's saved place is dropped")
    is(ToasterDB.schema, 2, "... at schema 2")
    check(logIn({ ui = "not a table" }), "login with a damaged ui key does not fail")
    is(ToasterDB.ui, nil, "... and it is dropped")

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
end

--------------------------------------------------------------------------------
-- The settings page and the compartment line: every file of Toaster's toc
--------------------------------------------------------------------------------

-- Something that answers everything: any field, any call, gives itself back (the parts of the game the hooks ask for
-- at load and login).
local any
any = setmetatable({}, {
    __index = function() return any end, __call = function() return any end,
    __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end,
    __div = function() return 0 end, __unm = function() return 0 end, __concat = function() return "" end,
    __lt = function() return false end, __le = function() return false end,
})

-- The game's Settings, recording the page: `items` in the order the page adds them, each
-- { kind = "checkbox"|"checkboxButton"|"slider"|"button"|"header", name, setting, tooltip, parent, predicate, ... }.
local function stubSettings(env)
    local S = { items = {}, categories = {}, opened = {}, callbacks = {} }
    local function initializer(item)
        S.items[#S.items + 1] = item
        function item.SetParentInitializer(self, parent, predicate) self.parent, self.predicate = parent, predicate end
        return item
    end
    -- A proxy setting as the game's (Blizzard_Setting.lua): a value is applied (ApplyValue) only when it differs from what
    -- the getter reads, and SetValueToDefault applies the default the same way.
    S.settings = {}
    local function newSetting(category, variable, kind, name, default, get, set)
        local setting = { category = category, variable = variable, kind = kind, name = name, default = default,
            notified = 0,
            GetName = function(self) return self.name end,
            GetValue = function() return get() end,
            ApplyValue = function(_, v) if get() ~= v then set(v) end end,
            NotifyUpdate = function(self) self.notified = self.notified + 1 end }
        function setting.SetValue(self, v) self:ApplyValue(v) end
        function setting.SetValueToDefault(self)
            if self.default == nil then return false end
            self:ApplyValue(self.default)
            return true
        end
        S.settings[#S.settings + 1] = setting
        return setting
    end
    -- EventRegistry:TriggerEvent: each callback with its owner first.
    function S.trigger(event, ...)
        local callback = S.callbacks[event]
        if callback then callback.fn(callback.owner, ...) end
    end
    -- The Defaults button (Blizzard_SettingsPanel.lua): this page's settings each back to their default, then
    -- "Settings.CategoryDefaulted" with the page; its "All Settings" choice: every setting, then "Settings.Defaulted".
    function S.defaults(category)
        for _, setting in ipairs(S.settings) do
            if setting.category == category then setting:SetValueToDefault() end
        end
        S.trigger("Settings.CategoryDefaulted", category)
    end
    function S.defaultsAll()
        for _, setting in ipairs(S.settings) do setting:SetValueToDefault() end
        S.trigger("Settings.Defaulted")
    end
    env.Settings = {
        VarType = { Boolean = "boolean", Number = "number" },
        RegisterVerticalLayoutCategory = function(name)
            local category = { name = name, GetID = function() return 4242 end }
            S.categories[#S.categories + 1] = category
            return category, { AddInitializer = function() end }
        end,
        RegisterAddOnCategory = function(category) category.added = true end,
        RegisterProxySetting = function(category, variable, kind, name, default, get, set)
            return newSetting(category, variable, kind, name, default, get, set)
        end,
        CreateCheckbox = function(_, setting, tooltip)
            return initializer({ kind = "checkbox", name = setting.name, setting = setting, tooltip = tooltip })
        end,
        CreateSliderOptions = function(min, max, step)
            return { min = min, max = max, step = step,
                SetLabelFormatter = function(self, _, f) self.format = f end }
        end,
        CreateSlider = function(_, setting, options, tooltip)
            return initializer({ kind = "slider", name = setting.name, setting = setting, options = options,
                tooltip = tooltip })
        end,
        OpenToCategory = function(id) S.opened[#S.opened + 1] = id end,
    }
    env.CreateSettingsCheckboxWithButtonInitializer = function(setting, text, click, _, requiresSet, tooltip)
        return { kind = "checkboxButton", name = setting.name, setting = setting, buttonText = text, click = click,
            requiresSet = requiresSet, tooltip = tooltip,
            SetParentInitializer = function() end }
    end
    env.CreateSettingsButtonInitializer = function(name, text, click, tooltip)
        return { kind = "button", name = name, buttonText = text, click = click, tooltip = tooltip }
    end
    env.CreateSettingsListSectionHeaderInitializer = function(name) return { kind = "header", name = name } end
    -- (a layout: what the page adds with AddInitializer goes in the list too, in order)
    local register = env.Settings.RegisterVerticalLayoutCategory
    env.Settings.RegisterVerticalLayoutCategory = function(name)
        local category = register(name)
        return category, { AddInitializer = function(_, init)
            if init.kind ~= "checkbox" and init.kind ~= "slider" then initializer(init) end
        end }
    end
    env.MinimalSliderWithSteppersMixin = { Label = { Right = 2 } }
    env.EventRegistry = { RegisterCallback = function(_, event, f, owner) S.callbacks[event] = { fn = f, owner = owner } end }
    return S
end

-- Toaster loaded and logged in, with `saved` as ToasterDB (the master switch off unless given, so no hook is set up).
local function boot(saved)
    local errors, tooltip = {}, { lines = {} }
    local env = setmetatable({}, { __index = function(_, k)
        local v = _G[k]
        if v ~= nil then return v end
        return any
    end })
    env._G = env
    env.geterrorhandler = function() return function(err) errors[#errors + 1] = tostring(err) end end
    env.IsInInstance = function() return false, "none" end
    env.GetTime = function() return 100 end
    env.CANCEL = "Cancel"
    env.StaticPopupDialogs = {}
    env.SlashCmdList = {}
    env.CreateFont = function() return any end
    env.UIParent = setmetatable({ GetWidth = function() return 1920 end, GetHeight = function() return 1080 end },
        { __index = function() return any end })
    env.Swatch = nil
    env.C_AddOns = { GetAddOnMetadata = function(_, field) return ({ Title = "Toaster", Notes = "Toasts." })[field] end }
    env.GameTooltip = {
        SetOwner = function() end, SetText = function(_, t) tooltip.lines[#tooltip.lines + 1] = t end,
        AddLine = function(_, t) tooltip.lines[#tooltip.lines + 1] = t end,
        Show = function() tooltip.shown = true end, Hide = function() tooltip.shown = false end,
    }
    local S = stubSettings(env)
    local frames = {}
    env.CreateFrame = function()
        local f = setmetatable({ scripts = {}, events = {} }, { __index = function(_, name)
            if name == "SetScript" then return function(self, e, fn) self.scripts[e] = fn end end
            if name == "RegisterEvent" then return function(self, e) self.events[e] = true end end
            return any
        end })
        frames[#frames + 1] = f
        return f
    end
    local ns = {}
    for line in io.lines(here .. "/../src/Toaster.toc") do
        local file = line:match("^([%w_\\]+%.lua)%s*$")
        if file then
            local chunk = assert(loadfile(here .. "/../src/" .. file:gsub("\\", "/")))
            setfenv(chunk, env)
            chunk("Toaster", ns)
        end
    end
    saved = saved or {}
    if saved.enabled == nil then saved.enabled = false end
    env.ToasterDB = saved
    for _, f in ipairs(frames) do
        if f.events.PLAYER_LOGIN and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
    end
    return { env = env, ns = ns, S = S, errors = errors, tooltip = tooltip }
end

local w = boot()
is(#w.errors, 0, "the login made no errors: " .. table.concat(w.errors, " / "))
is(#w.S.categories, 1, "one page in the game's Settings")
check(w.S.categories[1].name == "Toaster" and w.S.categories[1].added, "... named Toaster, under AddOns")

local items, byName = w.S.items, {}
for _, item in ipairs(items) do
    if item.kind ~= "header" then byName[item.name] = byName[item.name] or item end
end
is(items[1].name, "Toasts on", "first: the master switch")
is(items[2].name, "Move the toasts", "then moving them")
check(items[3].kind == "button" and items[3].name == "Reset position", "then resetting their position")
is(items[4].kind, "header", "then the families' sections")

-- every family registered by a hook, in a section, a switch with a tooltip; Test where it has a sample
local hooks = w.ns.hookList()
check(#hooks >= 13, "the built-in families are all registered (" .. #hooks .. ")")
for _, hook in ipairs(hooks) do
    local item = byName[hook.label]
    check(item ~= nil, hook.label .. ": a switch on the page")
    if item then
        check(type(item.tooltip) == "string" and #item.tooltip > 0, hook.label .. ": a tooltip")
        is(item.kind, hook.preview and "checkboxButton" or "checkbox", hook.label .. ": Test button where it has a sample")
        if hook.preview then
            is(item.buttonText, "Test", hook.label .. ": the button says Test")
            is(item.requiresSet, false, hook.label .. ": Test works with the family off")
        end
    end
end
local headers = {}
for _, item in ipairs(items) do if item.kind == "header" then headers[#headers + 1] = item.name end end
is(table.concat(headers, ","), "Progress,Loot and Trade,Social,Danger,Town,Appearance,Repeats,Raids and battlegrounds",
    "the sections, in order")

-- a family's switch and its finer switches
local xp = byName["Each gain"]
check(xp and xp.parent and xp.parent.setting.variable == "Toaster_hook_xp", "a finer switch hangs under its family")
local xpFamily = xp.parent.setting
w.env.ToasterDB.enabled = true
check(xp.predicate(), "... live while the family and the master switch are on")
xpFamily:SetValue(false)
is(w.env.ToasterDB.hooks.xp, false, "the family's switch writes its setting")
is(xpFamily:GetValue(), false, "... and reads it back")
check(not xp.predicate(), "... and its finer switches grey out")
xpFamily:SetValue(true)
w.env.ToasterDB.enabled = false
check(not xp.predicate(), "... and with the master switch off")
xp.setting:SetValue(false)
is(w.env.ToasterDB.options.xpGain, false, "a finer switch writes its option")

-- the sliders: their steps, their words, their settings
local size = byName["Size"]
check(size and size.kind == "slider", "Size is a slider")
is(size.options.format(1.1), "110%", "... in per cent")
size.setting:SetValue(1.1)
check(math.abs(w.env.ToasterDB.display.size - 1.1) < 1e-9, "... and writes the display setting")
size.setting:SetValue(1)
is(w.env.ToasterDB.display.size, nil, "the default is stored as nothing")
local again = byName["Same player again"]
is(again.options.format(0), "Off", "a wait of nothing says Off")
is(again.options.format(90), "1:30 min", "... and minutes and seconds above a minute")
is(byName["Cards in the stack"].options.format(3), "3", "the stack: a plain number")

-- the master switch, the pause, the position
byName["Toasts on"].setting:SetValue(true)
is(w.env.ToasterDB.enabled, true, "the master switch writes its setting")
local quiet = byName["Pause toasts in raids and battlegrounds"]
check(quiet ~= nil and quiet.kind == "checkbox", "the pause in raids and battlegrounds is a switch")
is(byName["Move the toasts"].setting.default, false, "Move the toasts is off at first")
local unlockedTo
local setUnlocked = w.ns.setUnlocked
w.ns.setUnlocked = function(on) unlockedTo = on end -- (showing the box draws a sample card: beyond this stub)
byName["Move the toasts"].setting:SetValue(true)
is(unlockedTo, true, "Move the toasts shows the box")
w.ns.setUnlocked = setUnlocked
w.ns.refreshUnlockSetting() -- (what Anchor.lua calls when the box's own Lock button locks it)
check(byName["Move the toasts"].setting.notified >= 1, "... and the page is told when the box locks itself")

-- the game's Defaults button, and the sample card while the page shows
-- (in the game's order: the page's settings each back to their default, then the event; the position is no setting)
w.env.ToasterDB.display = { size = 1.2 }
w.env.ToasterDB.hooks.pvp = false
w.env.ToasterDB.position = { x = 10, y = -20 }
w.S.defaults({ name = "another page" })
is(w.env.ToasterDB.display.size, 1.2, "another page's Defaults: nothing")
is(w.env.ToasterDB.position and w.env.ToasterDB.position.x, 10, "... the position stays too")
w.S.defaults(w.S.categories[1])
is(w.env.ToasterDB.display, nil, "this page's Defaults: everything back")
is(w.env.ToasterDB.hooks.pvp, true, "... every family on again")
is(w.env.ToasterDB.position, nil, "... and the position, which no setting holds")
w.env.ToasterDB.display = { size = 1.2 }
w.env.ToasterDB.position = { x = 10, y = -20 }
w.S.defaultsAll()
is(w.env.ToasterDB.display, nil, "the Defaults button's All Settings: this page's too")
is(w.env.ToasterDB.position, nil, "... the position too")
local sample
w.ns.setSample = function(on) sample = on end
w.S.trigger("Settings.CategoryChanged", w.S.categories[1])
is(sample, true, "the sample card shows with the page")
w.S.trigger("Settings.CategoryChanged", { name = "another page" })
is(sample, false, "... not with another page")
w.S.trigger("Settings.CategoryChanged", w.S.categories[1])
w.S.trigger("SettingsPanel.OnHide")
is(sample, false, "... nor once the Settings close")

-- the compartment line
w.env.Toaster_OnAddonCompartmentClick("Toaster", "LeftButton")
is(w.S.opened[1], 4242, "a click opens the page")
local dismissed = false
w.env.ToastMix.dismiss = function() dismissed = true end
w.env.Toaster_OnAddonCompartmentClick("Toaster", "RightButton")
check(dismissed and #w.S.opened == 1, "a right-click dismisses every toast, and opens nothing")
w.env.Toaster_OnAddonCompartmentEnter("Toaster", {})
check(w.tooltip.shown and w.tooltip.lines[1] == "Toaster" and w.tooltip.lines[2] == "Toasts.",
    "hovering shows the title and the notes")
local said = table.concat(w.tooltip.lines, " / ")
check(said:find("Right-click: dismiss toasts", 1, true), "... and what a right-click does")
w.env.Toaster_OnAddonCompartmentLeave()
check(not w.tooltip.shown, "... and hides again")
is(rawget(w.env, "SLASH_TOASTER1"), nil, "no slash command")

-- the fonts: Swatch's look on three Font objects (Style.lua)
do
    local styled, made = {}, {}
    local env = setmetatable({
        STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF",
        Swatch = { Style = function(font, px) styled[#styled + 1] = { font, px } end },
        CreateFont = function(name)
            local f = { name = name }
            function f.SetFont(self, path, px, flags) self.path, self.size, self.flags = path, px, flags end
            function f.SetTextColor(self, r, g, b) self.color = { r, g, b } end
            function f.SetJustifyH(self, j) self.justify = j end
            made[#made + 1] = f
            return f
        end,
    }, { __index = _G })
    local ns = {}
    local chunk = assert(loadfile(here .. "/../src/Style.lua"))
    setfenv(chunk, env)
    chunk("Toaster", ns)
    local F = ns.Style.FONTS
    check(F.title.size == 16 and F.title.color[1] == 1 and F.title.color[2] == 0.82, "a title: 16, the game's gold")
    check(F.body.size == 12 and F.body.color[2] == 1, "a description: 12, white")
    check(F.small.size == 10 and F.small.justify == "CENTER", "small words: 10, centred")
    is(#styled, 3, "each in Swatch's look")
    check(styled[1][1] == F.title and styled[1][2] == 16, "... at its own size")
    is(F.title.path, "Fonts\\FRIZQT__.TTF", "the game's font first, for when Swatch's file is not known yet")
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
