-- Offline test for the mail hook (Hooks/Mail.lua) through the real hook runtime (tools/world.lua: Core, Style, Format and
-- the hook in a fake game):
--   lua5.1 tools/test_mail.lua        (from anywhere)
-- Mail sent and failed (SendMail is hooked, then the game answers), new mail, mail about to expire (once per visit to a
-- mailbox, its own switch), trades and auctions; the hook switched off makes nothing.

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

-- A logged-in world with the mail hook; `game` is what the fake game says (changed by the test as it goes).
local function mailWorld(saved)
    local game = { newMail = false, senders = {}, inbox = {}, sendMoney = 0, npc = "Zoe", theirGold = 0, ourGold = 0,
        sent = {} }
    local w = World.new({ hooks = { "Mail" }, saved = saved, game = {
        SendMail = function(recipient, subject) game.sent[#game.sent + 1] = { recipient, subject } end,
        GetSendMailMoney = function() return game.sendMoney end,
        HasNewMail = function() return game.newMail end,
        GetLatestThreeSenders = function() return unpack(game.senders) end,
        GetInboxNumItems = function() return #game.inbox end,
        -- (sender, subject, money, ... : the 6th is cash on delivery, the 7th the days left, the 8th the item count)
        GetInboxHeaderInfo = function(i)
            local m = game.inbox[i]
            return nil, nil, "Auldrion", "Mail", 0, m.cod or 0, m.days, m.items or 0
        end,
        UnitName = function(unit) if unit == "NPC" then return game.npc end end,
        GetTargetTradeMoney = function() return game.theirGold end,
        GetPlayerTradeMoney = function() return game.ourGold end,
        ERR_TRADE_COMPLETE = "Trade complete.",
        ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s.",
    } })
    w.game = game
    w:login()
    return w
end

local function noErrors(w, what) is(#w.errors, 0, what .. ": no errors (" .. table.concat(w.errors, " / ") .. ")") end

-- Sent: the hooked SendMail notes the mail, the game's MAIL_SEND_SUCCESS shows it
do
    local w = mailWorld()
    w.game.sendMoney = 12345
    w.env.SendMail("Zoe", "Herbs", "Here you go")
    is(#w.game.sent, 1, "the game's own SendMail still runs (the hook is after it)")
    is(#w.shown, 0, "nothing shows until the game says the mail went")
    w:fire("MAIL_SEND_SUCCESS")
    local card = w:find("mailsent")
    check(card ~= nil, "MAIL_SEND_SUCCESS after SendMail: a card")
    is(card and card.kind, "success", "... a success")
    is(card and card.title, "Mail Sent", "... saying Mail Sent")
    has(card and card.description, "Zoe", "... to the recipient")
    has(card and card.description, "Herbs", "... with the subject")
    has(card and card.description, "1|cffffd700g|r", "... and the money sent")
    -- the take at the mailbox the game refuses afterwards: not about the sent mail
    w:fire("MAIL_FAILED")
    is(w:find("mailfailed"), nil, "a MAIL_FAILED after the mail went: no card")
    noErrors(w, "sent")
end

-- Failed: SendMail, then the game's MAIL_FAILED
do
    local w = mailWorld()
    w.env.SendMail("Zoe", "Herbs", "")
    w:fire("MAIL_FAILED")
    local card = w:find("mailfailed")
    check(card ~= nil, "MAIL_FAILED after SendMail: a card")
    is(card and card.kind, "error", "... an error")
    is(card and card.title, "Mail Not Sent", "... saying Mail Not Sent")
    has(card and card.description, "Zoe", "... to whom")
    w:fire("MAIL_FAILED")
    is(w:count("mailfailed"), 1, "a second MAIL_FAILED (the send is answered): no second card")
    noErrors(w, "failed")
end

-- MAIL_FAILED with nothing being sent: a take or delete at the mailbox the game refused
do
    local w = mailWorld()
    w:fire("MAIL_FAILED")
    is(#w.shown, 0, "MAIL_FAILED without a send (a refused take at the mailbox): no card")
    noErrors(w, "refused take")
end

-- New mail: the game's UPDATE_PENDING_MAIL when new mail has come
do
    local w = mailWorld()
    w:fire("UPDATE_PENDING_MAIL")
    is(#w.shown, 0, "UPDATE_PENDING_MAIL with no new mail: no card")
    w.game.newMail, w.game.senders = true, { "Auldrion", "Zoe" }
    w:fire("UPDATE_PENDING_MAIL")
    local card = w:find("mail")
    check(card ~= nil, "new mail: a card")
    is(card and card.kind, "info", "... an info")
    is(card and card.title, "New Mail", "... saying New Mail")
    has(card and card.description, "Auldrion, Zoe", "... from whom")
    w:fire("UPDATE_PENDING_MAIL")
    is(w:count("mail"), 1, "still the same new mail: no second card")
    w.game.newMail = false
    w:fire("UPDATE_PENDING_MAIL")
    w.game.newMail = true
    w:fire("UPDATE_PENDING_MAIL")
    is(w:count("mail"), 2, "read, and new mail again: a card again")
    noErrors(w, "new mail")
end

-- Mail about to expire: once per visit to a mailbox
do
    local w = mailWorld()
    w.game.inbox = { { days = 0.5, items = 2, cod = 500 }, { days = 12 }, { days = 0.2 } }
    w:fire("MAIL_SHOW")
    w:fire("MAIL_INBOX_UPDATE")
    w:fire("MAIL_INBOX_UPDATE")
    is(w:count("mailexpire"), 1, "MAIL_SHOW then two MAIL_INBOX_UPDATEs: the expiry is shown once")
    local card = w:find("mailexpire")
    is(card and card.kind, "warning", "... a warning")
    is(card and card.title, "2 Mails Expire Within a Day", "... with how many")
    has(card and card.description, "With Items|r  1", "... how many hold items")
    has(card and card.description, "5|cffc7c7cfs|r", "... and the cash on delivery")
    w:fire("MAIL_CLOSED")
    w:fire("MAIL_SHOW")
    w:fire("MAIL_INBOX_UPDATE")
    is(w:count("mailexpire"), 2, "the next visit looks again")
    w.game.inbox = { { days = 3 } }
    w:fire("MAIL_SHOW")
    w:fire("MAIL_INBOX_UPDATE")
    is(w:count("mailexpire"), 2, "nothing expiring within a day: no card")
    noErrors(w, "expiry")
end

-- ... and its own switch (option "mailExpiring"), set the way the settings page sets it
do
    local w = mailWorld()
    w.game.inbox = { { days = 0.5 } }
    w:option("mailExpiring", false)
    w:fire("MAIL_SHOW")
    w:fire("MAIL_INBOX_UPDATE")
    is(w:count("mailexpire"), 0, "Mail about to expire switched off: no card")
    w:option("mailExpiring", true)
    w:fire("MAIL_SHOW")
    w:fire("MAIL_INBOX_UPDATE")
    is(w:count("mailexpire"), 1, "... switched on again: the next visit shows it")
    noErrors(w, "expiry switch")
end

-- Trades: with whom and the gold that changed hands, when the game says the trade is complete
do
    local w = mailWorld()
    w:fire("TRADE_SHOW")
    w.game.theirGold = 250000
    w:fire("TRADE_MONEY_CHANGED")
    w:fire("TRADE_ACCEPT_UPDATE", 1, 1)
    w:fire("CHAT_MSG_SYSTEM", "Trade complete.")
    local card = w:find("trade")
    check(card ~= nil, "a completed trade: a card")
    is(card and card.title, "Trade Complete", "... saying Trade Complete")
    has(card and card.description, "Zoe", "... with whom")
    has(card and card.description, "25|cffffd700g|r", "... and the gold received")
    check(card and not card.description:find("Gave", 1, true), "... and nothing given: no Gave line")
    noErrors(w, "trade")
end

-- Auctions: the game's system message
do
    local w = mailWorld()
    w:fire("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Linen Cloth.")
    local card = w:find("auction:sold:Linen Cloth")
    check(card ~= nil, "an auction sold: a card")
    is(card and card.title, "Auction Sold", "... saying Auction Sold")
    noErrors(w, "auction")
end

-- Switched off (the settings page's switch): nothing, and what it showed goes; on again starts afresh
do
    local w = mailWorld()
    w.game.newMail = true
    w:fire("UPDATE_PENDING_MAIL")
    local newMail = w.cards[#w.cards]
    check(newMail and newMail.id == "mail", "(a new mail card is up)")
    w.env.SendMail("Zoe", "Herbs", "")
    w:switch("mail", false)
    w:advance(1)
    check(newMail and newMail.released, "switching the hook off takes its cards away")
    w:clear()
    w:fire("MAIL_SEND_SUCCESS")
    w:fire("MAIL_FAILED")
    w.env.SendMail("Zoe", "Again", "")
    w:fire("MAIL_SEND_SUCCESS")
    w.game.newMail = false
    w:fire("UPDATE_PENDING_MAIL")
    w.game.newMail = true
    w:fire("UPDATE_PENDING_MAIL")
    w.game.inbox = { { days = 0.5 } }
    w:fire("MAIL_SHOW")
    w:fire("MAIL_INBOX_UPDATE")
    w:fire("TRADE_SHOW")
    w:fire("CHAT_MSG_SYSTEM", "Trade complete.")
    is(#w.shown, 0, "the hook switched off: no cards (" .. w:titles() .. ")")
    check(not w:listening("MAIL_SEND_SUCCESS"), "... and nothing of it listens")
    w:switch("mail", true)
    w:fire("MAIL_FAILED")
    is(#w.shown, 0, "on again: a mail sent while it was off is not remembered")
    w.env.SendMail("Zoe", "Herbs", "")
    w:fire("MAIL_SEND_SUCCESS")
    is(w:count("mailsent"), 1, "... and a new send shows (" .. w:titles() .. ")")
    noErrors(w, "switch")
end

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
