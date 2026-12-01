-- Offline test for the ammo warning in Hooks/Warnings.lua, loaded alone with a stub game:
--   lua5.1 tools/test_ammo.lua        (from anywhere)
-- Low ammo shows while the ammo slot holds some; "out of ammo" shows when the slot empties with none left in the bags,
-- but only while a bow, gun or crossbow is still in the ranged slot.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

local game -- what the stub game says: slot items, counts, bag counts
local shown
local function reset(config)
    game = { ammoId = nil, ammoCount = 0, rangedId = 100, bagCount = 0, weapons = { [100] = { 2, 2 }, [101] = { 2, 19 } } }
    for k, v in pairs(config or {}) do game[k] = v end
    shown = {}
end

_G.INVSLOT_AMMO, _G.INVSLOT_RANGED = 0, 18
_G.GetInventoryItemID = function(_, slot)
    if slot == 0 then return game.ammoId elseif slot == 18 then return game.rangedId end
end
_G.GetInventoryItemCount = function() return game.ammoCount end
_G.GetInventoryItemLink = function() return "|cff1eff00|Hitem:1|h[Rough Arrow]|h|r" end
_G.GetInventoryItemTexture = function() return "icon" end
_G.C_Item = {
    GetItemCount = function() return game.bagCount end,
    GetItemInfoInstant = function(id)
        local w = game.weapons[id]
        return id, "Weapon", "x", "INVTYPE_RANGED", "icon", w and w[1], w and w[2]
    end,
}
_G.IsLoggedIn = function() return false end

local handlers
local ns = {
    Style = { ICONS = { ammo = "ammo", hearthstone = "hs" } },
    readable = function(v) return v end, option = function() return true end,
    title = function(t) return t end, hint = function(t) return t end,
    line = function(...) return table.concat({ ... }, " ") end, field = function(k, v) return v and (k .. " " .. v) or nil end,
    commas = function(n) return tostring(n) end, after = function() end,
    listen = function(h) handlers = h end,
}
local function record(kind) return function(title) shown[#shown + 1] = kind .. ": " .. title end end
local hook
_G.ToastMix = {
    RegisterHook = function(_, fn) hook = fn end,
    error = record("error"), warning = record("warning"), success = record("success"), info = record("info"),
    dismiss = function() end,
}
assert(loadfile(here .. "/../src/Hooks/Warnings.lua"))("Toaster", ns)
assert(hook, "the hook registered")
hook()
local function bags() handlers.BAG_UPDATE_DELAYED() end

-- low ammo: the slot holds some
reset({ ammoId = 50, ammoCount = 150 })
bags()
is(shown[1], "warning: low on ammo", "150 rounds in the slot warns")
bags()
is(#shown, 1, "...once")

-- running dry with a bow: the slot empties, nothing in the bags
bags() -- (the earlier warning stands)
game.ammoId, game.ammoCount = nil, 0
bags()
is(shown[2], "error: out of ammo", "the last round used with a bow equipped is out of ammo")

-- the same with a crossbow-less wand: not an ammo weapon
reset({ ammoId = 50, ammoCount = 150 })
-- (a fresh hook state: re-run the hook)
hook(); bags()
shown = {}
game.ammoId, game.ammoCount, game.rangedId = nil, 0, 101
bags()
is(#shown, 0, "ammo gone with a wand in the ranged slot: no out of ammo")

-- taken out by hand and no ranged weapon at all
hook()
reset({ ammoId = 50, ammoCount = 150 })
bags(); shown = {}
game.ammoId, game.ammoCount, game.rangedId = nil, 0, nil
bags()
is(#shown, 0, "ammo gone with an empty ranged slot: no out of ammo")
-- ...and it is forgotten: a bow equipped afterwards with an empty slot is not news
game.rangedId = 100
bags()
is(#shown, 0, "a bow equipped later does not bring the forgotten ammo back")

-- ammo left in the bags is not out of ammo (swapped stacks, dragged out)
hook()
reset({ ammoId = 50, ammoCount = 150, bagCount = 300 })
bags(); shown = {}
game.ammoId, game.ammoCount = nil, 0
bags()
is(#shown, 0, "slot empty but ammo in the bags: not out of ammo")

-- a client that cannot describe items: the old behaviour (a ranged item is enough)
hook()
reset({ ammoId = 50, ammoCount = 150 })
bags(); shown = {}
_G.C_Item.GetItemInfoInstant = nil
game.ammoId, game.ammoCount = nil, 0
bags()
is(shown[1], "error: out of ammo", "no item info available: out of ammo as before")

-- item data not loaded yet: not a reason to stay quiet
hook()
reset({ ammoId = 50, ammoCount = 150 })
_G.C_Item.GetItemInfoInstant = function() end
bags(); shown = {}
game.ammoId, game.ammoCount = nil, 0
bags()
is(shown[1], "error: out of ammo", "item data not loaded: out of ammo as before")

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
