-- Offline test for the ammo warning in Hooks/Warnings.lua, through the real hook runtime (tools/world.lua: Core, Style,
-- Format and the hook in a fake game):
--   lua5.1 tools/test_ammo.lua        (from anywhere)
-- Low ammo shows while the ammo slot holds some; "out of ammo" shows when the slot empties with none left in the bags,
-- but only while a bow, gun or crossbow is still in the ranged slot.

local here = (arg and arg[0] or ""):match("^(.*)/[^/]*$") or "."
local World = dofile(here .. "/world.lua")
local passed, failed = 0, 0
local function check(ok, what)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. what) end
end
local function is(got, want, what)
    check(got == want, ("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)))
end

-- A logged-in world with the warnings hook. `game` (what the fake game says: the slots, the bags, the item data)
-- starts as `config` and is changed by the test as it goes; weapons: item id -> { class, subclass }.
local worlds = {}
local function ammoWorld(config)
    local game = { ammoId = nil, ammoCount = 0, rangedId = 100, bagCount = 0, weapons = { [100] = { 2, 2 }, [101] = { 2, 19 } } }
    for k, v in pairs(config or {}) do game[k] = v end
    local C_Item = {
        GetItemCount = function(id) return id == 50 and game.bagCount or 0 end, -- (the ammo is item 50)
        GetItemInfoInstant = function(id)
            local w = game.weapons[id]
            return id, "Weapon", "x", "INVTYPE_RANGED", "icon", w and w[1], w and w[2]
        end,
    }
    local w = World.new({ hooks = { "Warnings" }, game = {
        INVSLOT_AMMO = 0, INVSLOT_RANGED = 18,
        GetInventoryItemID = function(_, slot)
            if slot == 0 then return game.ammoId elseif slot == 18 then return game.rangedId end
        end,
        GetInventoryItemCount = function(_, slot) if slot == 0 then return game.ammoCount end return 0 end,
        GetInventoryItemLink = function(_, slot) if slot == 0 and game.ammoId then return "|cff1eff00|Hitem:50|h[Rough Arrow]|h|r" end end,
        GetInventoryItemTexture = function() return "icon" end,
        GetInventoryItemDurability = function() end, -- (no armour to wear down here)
        C_Item = C_Item,
    } })
    w.game = game
    w:login()
    worlds[#worlds + 1] = w
    return w, game
end
local function bags(w) w:fire("BAG_UPDATE_DELAYED") end
-- A world that logged in with ammo in the slot has warned (PLAYER_ENTERING_WORLD looks at the slot), so the hook knows
-- the ammo; what is shown is then forgotten.
local function primed(w, what)
    is(w.shown[1] and w.shown[1].title, "Low on Ammo", what .. ": the ammo at login was seen")
    w:clear()
end

-- low ammo: arrows put in the slot
do
    local w, game = ammoWorld()
    is(#w.shown, 0, "no ammo at all: nothing")
    game.ammoId, game.ammoCount = 50, 150
    bags(w)
    is(w.shown[1] and w.shown[1].kind .. ": " .. w.shown[1].title, "warning: Low on Ammo", "150 rounds in the slot warns")
    bags(w)
    is(#w.shown, 1, "...once")

    -- running dry with a bow: the slot empties, nothing in the bags
    bags(w) -- (the earlier warning stands)
    game.ammoId, game.ammoCount = nil, 0
    bags(w)
    is(w.shown[2] and w.shown[2].kind .. ": " .. w.shown[2].title, "error: Out of Ammo",
        "the last round used with a bow equipped is out of ammo")
end

-- the same with a wand: not an ammo weapon
do
    local w, game = ammoWorld({ ammoId = 50, ammoCount = 150 })
    primed(w, "wand")
    game.ammoId, game.ammoCount, game.rangedId = nil, 0, 101
    bags(w)
    is(#w.shown, 0, "ammo gone with a wand in the ranged slot: no out of ammo")
end

-- taken out by hand and no ranged weapon at all
do
    local w, game = ammoWorld({ ammoId = 50, ammoCount = 150 })
    primed(w, "empty ranged slot")
    game.ammoId, game.ammoCount, game.rangedId = nil, 0, nil
    bags(w)
    is(#w.shown, 0, "ammo gone with an empty ranged slot: no out of ammo")
    -- ...and it is forgotten: a bow equipped afterwards with an empty slot is not news
    game.rangedId = 100
    bags(w)
    is(#w.shown, 0, "a bow equipped later does not bring the forgotten ammo back")
end

-- ammo left in the bags is not out of ammo (swapped stacks, dragged out)
do
    local w, game = ammoWorld({ ammoId = 50, ammoCount = 150, bagCount = 300 })
    primed(w, "bags")
    game.ammoId, game.ammoCount = nil, 0
    bags(w)
    is(#w.shown, 0, "slot empty but ammo in the bags: not out of ammo")
end

-- a client that cannot describe items: the old behaviour (a ranged item is enough)
do
    local w, game = ammoWorld({ ammoId = 50, ammoCount = 150 })
    primed(w, "no item info")
    w.env.C_Item.GetItemInfoInstant = nil
    game.ammoId, game.ammoCount = nil, 0
    bags(w)
    is(w.shown[1] and w.shown[1].kind .. ": " .. w.shown[1].title, "error: Out of Ammo",
        "no item info available: out of ammo as before")
end

-- item data not loaded yet: not a reason to stay quiet
do
    local w, game = ammoWorld({ ammoId = 50, ammoCount = 150 })
    primed(w, "item data not loaded")
    w.env.C_Item.GetItemInfoInstant = function() end
    game.ammoId, game.ammoCount = nil, 0
    bags(w)
    is(w.shown[1] and w.shown[1].kind .. ": " .. w.shown[1].title, "error: Out of Ammo",
        "item data not loaded: out of ammo as before")
end

-- the finer switch "Ammo and pet", set the way the settings page sets it: off, no ammo card; on again, the next drop
-- shows
do
    local w, game = ammoWorld()
    w:option("ammoPet", false)
    game.ammoId, game.ammoCount = 50, 150
    bags(w)
    is(#w.shown, 0, "Ammo and pet switched off: no low ammo card")
    w:option("ammoPet", true)
    game.ammoId, game.ammoCount = nil, 0
    bags(w)
    is(w.shown[1] and w.shown[1].title, "Out of Ammo", "... switched on again: running out shows")
end

local errors = {}
for _, w in ipairs(worlds) do for _, e in ipairs(w.errors) do errors[#errors + 1] = e end end
is(#errors, 0, "no errors in any world: " .. table.concat(errors, " / "))

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
