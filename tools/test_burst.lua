-- Offline test for burst counts living on the live card, and for a button's follow-up belonging to the hook that
-- made the button (Core.lua). Also the Test-button cards that are built by the real card, not a hand copy.
--   lua5.1 tools/test_burst.lua        (from anywhere)

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local World = dofile(here .. "/world.lua")
local passed, failed = 0, 0

local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end
local function has(text, piece, what)
    check(type(text) == "string" and text:find(piece, 1, true) ~= nil,
        ("%s: %q in %s"):format(what, piece, tostring(text)))
end

local function toastOf(w, id)
    for i = #w.cards, 1, -1 do
        local c = w.cards[i]
        if c.id == id and not c.released then return c.toast, c end
    end
end

local function noErrors(w, what)
    is(#w.errors, 0, what .. ": no errors (" .. table.concat(w.errors, " / ") .. ")")
end

-- A button opens a second card; switching that hook off closes both. A follow-up scheduled from the button is the
-- hook's too, and does not run once the hook is off.
do
    local w = World.new({ hooks = {} })
    local saw
    w.env.ToastMix.RegisterHook("standin", function()
        w.env.ToastMix.info("Last 30m", {
            id = "session", duration = 0,
            action = { label = "Whole Session", onClick = function()
                saw = w.ns.currentHook() and w.ns.currentHook().name
                w.env.ToastMix.info("Whole Session", { id = "session-total", duration = 0 })
            end },
        })
    end, { label = "Stand-in" })
    w.env.ToastMix.RegisterHook("repair", function()
        w.env.ToastMix.info("Repair", {
            id = "vendor", duration = 0,
            action = { label = "Repair All", onClick = function()
                w.ns.after(0.3, function()
                    w.env.ToastMix.info("Sell Junk", { id = "vendor-junk", duration = 0 })
                end)
            end },
        })
    end, { label = "Repair" })
    w:login()

    local session = toastOf(w, "session")
    check(session ~= nil, "the hook's own card is up")
    w.ns.actionClicked(session, "action")
    is(saw, "standin", "the button runs as the hook that made it")
    local total = toastOf(w, "session-total")
    check(total ~= nil and not total.leaving, "the button opens a second card")
    w:switch("standin", false)
    check(total.leaving, "switching the hook off closes the card the button opened")
    check(session.leaving, "... and the card that held the button")
    w:advance(1)
    local _, sessionCard = toastOf(w, "session")
    local _, totalCard = toastOf(w, "session-total")
    -- toastOf skips released cards: both are gone
    check(sessionCard == nil and totalCard == nil, "after the fade, neither card remains")

    local vendor = toastOf(w, "vendor")
    w.ns.actionClicked(vendor, "action")
    w:advance(0.4)
    local junk = toastOf(w, "vendor-junk")
    check(junk ~= nil and not junk.leaving, "Repair All's follow-up opens, owned by the same hook")
    w:switch("repair", false)
    check(junk.leaving, "switching the hook off closes the follow-up")
    w:advance(1)
    check(toastOf(w, "vendor-junk") == nil, "... and it is gone")
    noErrors(w, "owned buttons")
end

-- The follow-up must not appear if the hook is switched off before it is due.
do
    local w = World.new({ hooks = {} })
    w.env.ToastMix.RegisterHook("repair", function()
        w.env.ToastMix.info("Repair", {
            id = "vendor", duration = 0,
            action = { label = "Repair All", onClick = function()
                w.ns.after(0.3, function()
                    w.env.ToastMix.info("Sell Junk", { id = "vendor-junk", duration = 0 })
                end)
            end },
        })
    end, { label = "Repair" })
    w:login()
    w.ns.actionClicked(toastOf(w, "vendor"), "action")
    w:switch("repair", false)
    w:advance(1)
    is(w:count("vendor-junk"), 0, "switched off before the follow-up: it never opens")
    noErrors(w, "follow-up cancelled")
end

-- A toast made outside any hook keeps currentHook nil inside its button.
do
    local w = World.new({ hooks = {} })
    w:login()
    local saw = "unset"
    w.env.ToastMix.info("Plain", {
        id = "plain", duration = 0,
        action = { label = "Go", onClick = function() saw = w.ns.currentHook() end },
    })
    w.ns.actionClicked(toastOf(w, "plain"), "action")
    is(saw, nil, "a toast with no owner runs its button with no hook")
    noErrors(w, "unowned button")
end

-- The count on a live card grows; a silenced show leaves nothing, so the next one starts over.
do
    local w = World.new({ hooks = {} })
    w:login()
    local function burst(id, add)
        local total = (w.ns.shown(id) or 0) + add
        w.env.ToastMix.info("+" .. total, { id = id, count = total, duration = 0 })
        return total
    end
    is(burst("loot:1", 2), 2, "the first burst is just this gain")
    is(w.ns.shown("loot:1"), 2, "... and that is what the card is showing")
    is(burst("loot:1", 3), 5, "while the card is up the next gain adds to it")
    is(w.ns.shown("loot:1"), 5, "... so the card shows the grown count")
    w.env.ToastMix.dismiss("loot:1")
    is(w.ns.shown("loot:1"), nil, "once the card is leaving, the count is gone")
    is(burst("loot:1", 1), 1, "the next burst starts over")

    local told = {}
    w.env.IsInInstance = function() return true, "raid" end
    is(w.env.ToastMix.info("Raid", { id = "loot:9", count = 4, onDismiss = function(id) told[#told + 1] = id end }), nil,
        "a silenced show opens nothing")
    is(#told, 0, "... and does not run onDismiss")
    is(w.ns.shown("loot:9"), nil, "... and leaves no count")
    is(burst("loot:9", 7), 7, "the next event still sees nothing showing")
    is(w.ns.shown("loot:9"), nil, "... and a second silenced show still stores nothing")
    is(w.ns.shown("loot:1"), 1, "a card already up keeps the count it had")
    noErrors(w, "burst count")
end

-- XP: the count grows on the card. With the gain option off, a card still up keeps its count and nothing new opens.
do
    local xp, xpMax = 1000, 5000
    local w = World.new({ hooks = { "XP" }, game = {
        UnitXP = function() return xp end,
        UnitXPMax = function() return xpMax end,
        UnitLevel = function() return 10 end,
        UnitHonor = function() return 0 end,
        UnitHonorMax = function() return 0 end,
    } })
    w:login()
    xp = 1100
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), 100, "the first gain shows its own total")
    xp = 1160
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), 160, "the next gain, while the card is up, adds to it")
    w:option("xpGain", false)
    xp = 1200
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), 160, "gain switched off: the card still up keeps its count")
    w.env.ToastMix.dismiss("xp")
    is(w.ns.shown("xp"), nil, "dismissed: the count goes with the card")
    xp = 1250
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), nil, "gain switched off and no card: nothing shown")
    is(w:count("xp"), 2, "... no third card")
    w:option("xpGain", true)
    xp = 1300
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), 50, "switched on again: the new card starts from this gain")

    w.env.IsInInstance = function() return true, "raid" end
    w:fire("PLAYER_ENTERING_WORLD")
    is(w.ns.shown("xp"), nil, "entering a raid takes the card and its count")
    xp = 1400
    w:fire("PLAYER_XP_UPDATE", "player")
    xp = 1500
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), nil, "gains in the raid leave no count")
    w.env.IsInInstance = function() return false, "none" end
    w:fire("PLAYER_ENTERING_WORLD")
    xp = 1540
    w:fire("PLAYER_XP_UPDATE", "player")
    is(w.ns.shown("xp"), 40, "after the raid the next gain starts over, not from the raid")
    noErrors(w, "xp burst")
end

-- Chat: no live card and quiet holds a new card back; a card still up counts up; a raid stores nothing.
do
    local w = World.new({ hooks = { "Chat" } })
    w:login()
    w.env.ToasterDB.display = { again = 30 }
    w:fire("CHAT_MSG_WHISPER", "hello", "Auldrion")
    is(w.ns.shown("whisper:Auldrion"), 1, "the first whisper shows one message")
    w:fire("CHAT_MSG_WHISPER", "again", "Auldrion")
    is(w.ns.shown("whisper:Auldrion"), 2, "another while the card is up grows the count")
    local card = toastOf(w, "whisper:Auldrion")
    is(card and card.badge, "2", "... and the badge is that count")
    has(card and card.description, "Messages", "... and the Messages line")
    w.env.ToastMix.dismiss("whisper:Auldrion")
    w:fire("CHAT_MSG_WHISPER", "soon", "Auldrion")
    is(w.ns.shown("whisper:Auldrion"), nil, "no live card, and still inside the quiet wait: no new card")
    w:advance(31)
    w:fire("CHAT_MSG_WHISPER", "later", "Auldrion")
    is(w.ns.shown("whisper:Auldrion"), 1, "after the wait, a new card starts at one")

    w.env.IsInInstance = function() return true, "raid" end
    w:fire("CHAT_MSG_WHISPER", "raid", "Zoe")
    w:fire("CHAT_MSG_WHISPER", "raid again", "Zoe")
    is(w.ns.shown("whisper:Zoe"), nil, "a whisper in a raid leaves no count")
    is(w.ns.shown("whisper:Auldrion"), 1, "... and a card already up is untouched")
    noErrors(w, "chat burst")
end

-- Loot: two drops of one item are one growing count.
do
    local cloth = "|cff1eff00|Hitem:2589::::::::|h[Linen Cloth]|h|r"
    local w = World.new({ hooks = { "Loot" }, game = {
        GetMoney = function() return 0 end,
        C_Item = { GetItemIconByID = function() return 123 end },
    } })
    w:login()
    w:fire("CHAT_MSG_LOOT", "You receive loot: " .. cloth .. "x2.")
    is(w.ns.shown("loot:2589"), 2, "the first loot shows its count")
    w:fire("CHAT_MSG_LOOT", "You receive loot: " .. cloth .. ".")
    is(w.ns.shown("loot:2589"), 3, "the next of the same item, while the card is up, adds")
    w.env.IsInInstance = function() return true, "raid" end
    w:fire("CHAT_MSG_LOOT", "You receive loot: " .. cloth .. "x5.")
    is(w.ns.shown("loot:2589"), 3, "a silenced loot does not change the count on the card")
    w:fire("PLAYER_ENTERING_WORLD")
    is(w.ns.shown("loot:2589"), nil, "entering the raid clears the card")
    w:fire("CHAT_MSG_LOOT", "You receive loot: " .. cloth .. "x4.")
    is(w.ns.shown("loot:2589"), nil, "loot in the raid leaves no count behind")
    noErrors(w, "loot burst")
end

-- Reputation: gains a moment apart add onto the count the card is showing then.
do
    local w = World.new({ hooks = { "Progress" } })
    w:login()
    w:fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 10.")
    w:fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 5.")
    is(w.ns.shown("rep:Stormwind"), nil, "the card waits for the standing data")
    w:advance(0.3)
    is(w.ns.shown("rep:Stormwind"), 15, "both gains are one count on the card")
    w.env.IsInInstance = function() return true, "raid" end
    w:fire("PLAYER_ENTERING_WORLD")
    w:fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Reputation with Stormwind increased by 40.")
    w:advance(0.3)
    is(w.ns.shown("rep:Stormwind"), nil, "a gain in a raid leaves no count")
    noErrors(w, "reputation burst")
end

-- The Test button uses the real card: real ids (Core adds the one "preview:" prefix), real durations, real buttons.
do
    local w = World.new({ hooks = { "PvP", "Social", "Chat", "Trainer", "Records" }, game = {
        UnitName = function() return "Grimwes" end,
        UnitLevel = function() return 12 end,
    } })
    w:login()
    w:clear()

    w.ns.previewHook("pvp")
    local enemies = toastOf(w, "preview:enemies")
    check(enemies ~= nil, "the enemy sample is preview:enemies")
    is(w:find("preview:preview:enemies"), nil, "... not preview:preview:enemies")
    is(enemies and enemies.duration, 0, "the enemy sample stays up, as the real card does")
    local flag = toastOf(w, "preview:pvpflag")
    is(flag and flag.countdown, true, "the flag sample is a countdown")
    is(flag and flag.duration, 180, "... of the seconds the builder was given, not a plain 8s")

    w.ns.previewHook("social")
    local joined = toastOf(w, "preview:join:Auldrion")
    has(joined and joined.description, "Group disbanded", "the group sample uses the real group size")
    local friend = toastOf(w, "preview:friend:Auldrion")
    check(friend and type(friend.action) == "table" and type(friend.action.onClick) == "function",
        "the friend sample's Whisper button is the real click")
    has(friend and friend.description, "Elwynn Forest", "... and the sample zone")

    w.ns.previewHook("chat")
    local whisper = toastOf(w, "preview:whisper:Auldrion")
    check(whisper and type(whisper.action.onClick) == "function", "the whisper sample's Reply button is the real click")
    is(whisper and whisper.count, 1, "... one message, the count passed in")
    has(whisper and whisper.description, "Are you free for a dungeon?", "... the sample text")
    check(whisper and not whisper.description:find("Messages", 1, true), "... and no Messages line for a single one")
    local mention = toastOf(w, "preview:mention:Auldrion")
    check(mention and type(mention.action.onClick) == "function", "the mention sample's Reply is the real click")

    w.ns.previewHook("trainer")
    local trainer = toastOf(w, "preview:trainer")
    is(trainer and trainer.duration, 0, "the trainer sample stays up, as it does while the trainer is open")
    is(w:find("preview:preview:trainer"), nil, "... and the id is not double-prefixed")
    has(trainer and trainer.description, "Frostbolt Rank 2", "... the sample spells come from the builder")
    check(trainer and type(trainer.action.onClick) == "function", "... with the Learn All button")

    w.ns.previewHook("records")
    local level = toastOf(w, "preview:record:level")
    has(level and level.description, "Your fastest level yet", "the level sample's comparison comes from the builder")
    has(level and level.description, "1h 41m", "... and the previous level's time")
    check(toastOf(w, "preview:milestone:quest completed") ~= nil, "the milestone sample uses the real id")
    noErrors(w, "previews")
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
