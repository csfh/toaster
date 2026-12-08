-- Toaster's page in the game's Settings (Options > AddOns > Toaster), built from the game's own controls (a vertical
-- layout, as the game's own pages), and its line in the Addon Compartment. One page, top to bottom:
--
--   the top      the master switch (Toasts on), Move the toasts (shows a box to drag), Reset position
--   the groups   Progress, Loot and Trade, Social, Danger, Town, Other: each family of toast is a switch with a Test
--                button where it has a sample (one of what it makes, whether it is on or not), and what it shows in
--                its tooltip; its finer switches follow it, set in, greyed while the family or the master switch is off
--   Appearance   how big the cards are, how long they stay, how many show in the stack
--   Repeats      how long before the same player, or the same enemy, gets another toast
--   Raids and battlegrounds   pause the toasts there
--
-- A sample card shows while the page does, to see the size and timing on. The game's Defaults button (it asks first)
-- puts everything back, the position too.
--
-- Everything is applied as it is clicked and kept in ToasterDB, each key by the file that owns it: hooks, options,
-- enabled and display (Core.lua), position (Anchor.lua), records (the Records hook).
--
--   ns.registerSettings()   builds the page and adds it to the game's Settings (at login: Core.lua, once every hook is
--                           registered, so each has its switch)
--   ns.openSettings()       opens it (the compartment line)

local _, ns = ...

-- Finer switches, shown under their family. key -> ns.option(key).
local SUBOPTIONS = {
    xp = {
        { key = "xpGain", label = "Each gain", description = "A toast for each XP or honor gain (a quick burst adds up in one toast)." },
        { key = "xpMinute", label = "One-minute summary", description = "A minute after the first gain: the total, the pace per hour, time to level and kills." },
        { key = "almostThere", label = "Almost there", description = "Once per level, when one more gain like the last one would level you up." },
    },
    mail = {
        { key = "mailExpiring", label = "Mail about to expire", description = "At a mailbox: mail that expires within a day, how many hold items, and any cash on delivery." },
    },
    warnings = {
        { key = "hearthReady", label = "Hearthstone ready", description = "When your hearthstone's cooldown ends, with where home is." },
        { key = "ammoPet", label = "Ammo and pet", description = "Ammo running low or out, and a hunter pet turning content or unhappy." },
        { key = "instances", label = "Instance resets", description = "Instances reset (or not), and the game telling you that you entered too many instances recently." },
    },
    pvp = {
        { key = "enemies", label = "Enemy players nearby", description = "One card listing the players of the other faction whose nameplates are on screen. Needs enemy nameplates switched on." },
        { key = "pvpFlag", label = "PvP flag", description = "When you become PvP flagged, a countdown while the flag wears off, and when it has." },
    },
    combat = {
        { key = "buffsExpiring", label = "Buffs running out", description = "A minute before a buff of 5 minutes or more, or a weapon enchant, ends, and when it has." },
    },
    chat = {
        { key = "mentions", label = "Name mentioned", description = "Your name in guild, officer, party, raid, say or yell chat, with a Reply button." },
    },
    rest = {
        { key = "restedFull", label = "Rested XP full", description = "Once per stay in an inn or city, when your rested XP reaches its cap." },
    },
    social = {
        { key = "guildOnline", label = "Guild members online", description = "Guild members coming online, with their rank, level, class and zone." },
    },
    loot = {
        { key = "common", label = "Common (white) items", description = "Also show white items such as cloth, herbs, ore and reagents. Off: uncommon and better only." },
        { key = "currency", label = "Currency", description = "Currency you receive, with how much you now have and the cap if it has one." },
        { key = "junk", label = "Gray items: one-minute summary", description = "Gray items are never shown one by one; this sums them up each minute with what they sell for." },
    },
}

-- The families in groups, in the order they are shown; a family in none of them goes under "Other".
local GROUPS = {
    { name = "Progress", hooks = { "xp", "progress", "quests", "records", "session" } },
    { name = "Loot and Trade", hooks = { "loot", "mail" } },
    { name = "Social", hooks = { "social", "chat" } },
    { name = "Danger", hooks = { "combat", "warnings", "pvp" } },
    { name = "Town", hooks = { "rest", "trainer" } },
}

-- A wait's words: "Off" at nothing, seconds below a minute, then minutes and seconds.
local function waitText(v)
    v = math.floor(v + 0.5)
    return v == 0 and "Off" or v < 60 and ("%d s"):format(v) or ("%d:%02d min"):format(math.floor(v / 60), v % 60)
end

-- The sliders: key -> ns.DISPLAY[key] (its range and step, Core.lua); the value's words (and what it is multiplied by
-- before it is shown, or a function that is given the value); and what it does, in its tooltip.
local SLIDERS = {
    { key = "size", label = "Size", format = "%d%%", factor = 100,
      tip = "How big the cards are, text and all. 100% is the default size." },
    { key = "duration", label = "Time on screen", format = "%d%%", factor = 100,
      tip = "How long the cards stay, as a share of their usual time. Cards that stay until you dismiss them, and countdowns, are not changed." },
    { key = "stack", label = "Cards in the stack", format = "%d",
      tip = "How many cards show at once when several are waiting; the others wait behind them. Hovering the stack fans all of them out." },
}

local REPEATS = {
    { key = "again", label = "Same player again", format = waitText,
      tip = "How long to wait before showing another toast about the same player: friends and guild members coming online, group joins and leaves, whispers and mentions. Off shows every one. A whisper that arrives while its card is still up always updates the card." },
    { key = "enemyAgain", label = "Enemy player again", format = waitText,
      tip = "How long an enemy player must have been out of range before coming back brings the enemy card forward again. Counted from when they left, so someone going in and out of range stays quiet. Off shows every arrival." },
}

local category, layout -- the page, once registered
local unlockSetting    -- "Move the toasts", told when the box locks itself

local function setDisplay(key, value)
    ToasterDB.display = type(ToasterDB.display) == "table" and ToasterDB.display or {}
    local spec = ns.DISPLAY[key]
    -- on the slider's own steps, and the default is stored as nothing
    value = math.floor((value - spec.min) / spec.step + 0.5) * spec.step + spec.min
    ToasterDB.display[key] = value ~= spec.default and value or nil
    ns.applyDisplay()
end

-- A setting the page's controls read and write through `get` and `set` (Settings.RegisterProxySetting).
local function setting(key, name, kind, default, get, set)
    return Settings.RegisterProxySetting(category, "Toaster_" .. key, kind, name, default, get, set)
end

local function checkbox(key, name, tooltip, get, set, default)
    local s = setting(key, name, Settings.VarType.Boolean, default ~= false, get, set)
    return Settings.CreateCheckbox(category, s, tooltip), s
end

local function heading(name)
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(name))
end

local function button(name, text, tooltip, onClick)
    layout:AddInitializer(CreateSettingsButtonInitializer(name, text, onClick, tooltip, true))
end

-- A family of toast: its switch, with a Test button where it has a sample, and its finer switches under it.
local function family(hook)
    local s = setting("hook_" .. hook.name, hook.label, Settings.VarType.Boolean, true,
        function() return ns.isHookEnabled(hook.name) end,
        function(on) ns.setHookEnabled(hook.name, on) end)
    local init
    if hook.preview then
        init = CreateSettingsCheckboxWithButtonInitializer(s, "Test", function() ns.previewHook(hook.name) end, nil,
            false, hook.description)
        layout:AddInitializer(init)
    else
        init = Settings.CreateCheckbox(category, s, hook.description)
    end
    for _, sub in ipairs(SUBOPTIONS[hook.name] or {}) do
        local child = checkbox("option_" .. sub.key, sub.label, sub.description,
            function() return ns.option(sub.key) end,
            function(on) ns.setOption(sub.key, on) end)
        child:SetParentInitializer(init, function() return ns.isMasterEnabled() and ns.isHookEnabled(hook.name) end)
    end
end

-- The families in their groups, a section each; a family in none of them goes under "Other".
local function families()
    local placed, byName = {}, {}
    for _, hook in ipairs(ns.hookList()) do byName[hook.name] = hook end
    local function section(name, hooks)
        local headed = false
        for _, hookName in ipairs(hooks) do
            local hook = byName[hookName]
            if hook and not placed[hookName] then
                placed[hookName] = true
                if not headed then heading(name); headed = true end
                family(hook)
            end
        end
    end
    for _, group in ipairs(GROUPS) do section(group.name, group.hooks) end
    local rest = {}
    for _, hook in ipairs(ns.hookList()) do
        if not placed[hook.name] then rest[#rest + 1] = hook.name end
    end
    section("Other", rest)
end

-- A section of sliders.
local function sliders(name, defs)
    heading(name)
    for _, def in ipairs(defs) do
        local spec = ns.DISPLAY[def.key]
        local s = setting("display_" .. def.key, def.label, Settings.VarType.Number, spec.default,
            function() return ns.display(def.key) end,
            function(value) setDisplay(def.key, value) end)
        local options = Settings.CreateSliderOptions(spec.min, spec.max, spec.step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            if type(def.format) == "function" then return def.format(value) end
            return def.format:format(math.floor(value * (def.factor or 1) + 0.5))
        end)
        Settings.CreateSlider(category, s, options, def.tip)
    end
end

local function build()
    category, layout = Settings.RegisterVerticalLayoutCategory("Toaster")

    checkbox("enabled", "Toasts on",
        "The master switch. Off, no toast shows; the switches below keep their settings for when you turn it on again.",
        function() return ns.isMasterEnabled() end,
        function(on) ns.setMasterEnabled(on) end)
    local _, s = checkbox("unlocked", "Move the toasts",
        "Shows a box where the toasts appear: drag it to move them, right-click it to put them back. Off again (or " ..
            "the box's Lock button) keeps them where they are. Not remembered between sessions.",
        function() return ns.isUnlocked() end,
        function(on) if on ~= ns.isUnlocked() then ns.setUnlocked(on) end end,
        false) -- (off at first: a fresh install never shows the box)
    unlockSetting = s
    button("Reset position", "Reset", "Puts the toasts back at the top of the screen.", function() ns.resetAnchor() end)

    families()
    sliders("Appearance", SLIDERS)
    sliders("Repeats", REPEATS)

    heading("Raids and battlegrounds")
    checkbox("quietInstances", "Pause toasts in raids and battlegrounds",
        "No toasts while you are inside a raid or a battleground instance; they come back when you leave. Toasts " ..
            "already up are cleared as you enter. The Test buttons still show their samples.",
        function() return ns.option("quietInstances") end,
        function(on) ns.setPauseInInstances(on) end)

    Settings.RegisterAddOnCategory(category)

    -- The game's Defaults button for this page: everything back, the position too.
    EventRegistry:RegisterCallback("Settings.CategoryDefaulted", function(_, defaulted)
        if defaulted == category then ns.resetAll() end
    end, ns)
    -- ... and its "All Settings" choice.
    EventRegistry:RegisterCallback("Settings.Defaulted", function() ns.resetAll() end, ns)
    -- A sample card while the page shows (Anchor.lua).
    EventRegistry:RegisterCallback("Settings.CategoryChanged", function(_, shown)
        ns.setSample(shown == category)
    end, ns)
    EventRegistry:RegisterCallback("SettingsPanel.OnHide", function() ns.setSample(false) end, ns)
end

-- Anchor.lua: the box was locked or unlocked another way (its own Lock button, a right-click).
function ns.refreshUnlockSetting()
    if unlockSetting and unlockSetting.NotifyUpdate then unlockSetting:NotifyUpdate() end
end

function ns.registerSettings()
    if category or not ToasterDB or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
    build()
end

-- The game will not open its Settings for an addon in combat (ShowUIPanel refuses and says an addon was blocked), so a
-- click in combat opens the page once combat ends.
local combatWait
local function openWhenFree(id)
    if not (InCombatLockdown and InCombatLockdown() == true) then return Settings.OpenToCategory(id) end
    if not combatWait then
        combatWait = CreateFrame("Frame")
        combatWait:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if self.id then Settings.OpenToCategory(self.id) end
        end)
    end
    combatWait.id = id
    combatWait:RegisterEvent("PLAYER_REGEN_ENABLED")
    print("|cff55ff55Toaster|r settings open when combat ends")
end

function ns.openSettings()
    if category then openWhenFree(category:GetID()) end
end

--------------------------------------------------------------------------------
-- The line in the game's Addon Compartment (the TOC names these three): a click opens the page, a right-click
-- dismisses every toast; hovering says what the addon does (its Notes) and what the clicks do.
--------------------------------------------------------------------------------

function Toaster_OnAddonCompartmentClick(_, mouseButton)
    if mouseButton == "RightButton" then
        if ToastMix and ToastMix.dismiss then ToastMix.dismiss() end
    else
        ns.registerSettings() -- (normally done already, at login)
        ns.openSettings()
    end
end

function Toaster_OnAddonCompartmentEnter(addonName, line)
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    GameTooltip:SetOwner(line, "ANCHOR_LEFT")
    GameTooltip:SetText(meta and meta(addonName, "Title") or addonName)
    local notes = meta and meta(addonName, "Notes")
    if notes then GameTooltip:AddLine(notes, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: settings", 1, 0.82, 0)
    GameTooltip:AddLine("Right-click: dismiss toasts", 1, 0.82, 0)
    GameTooltip:Show()
end

function Toaster_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
