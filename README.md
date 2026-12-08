# Toaster

A World of Warcraft addon for the Forever client (Interface 16001): toast notifications at the top of the screen, with
an API for other addons (`ToastMix`, see the top of `src/Core.lua`) and built-in toasts for loot, XP, progress, quests,
mail, groups, friends and guild, combat, buffs running out, enemy players nearby and your PvP flag, warnings, whispers
and mentions, resting, trainers, a session recap, and records and milestones. A card is the game's tooltip frame, its
progress bar is the game's cooldown bar, and the words are Fira Sans Bold from Swatch, outlined, with a shadow.

It needs **Swatch**, which provides the font.

Its line in the game's Addon Compartment opens its page in the game's Settings (Options > AddOns > Toaster); a
right-click on the line dismisses every toast. The page has which families of toast show, each with a Test button and
its finer switches, the cards' size and timing, how long before the same player gets another toast, pausing in raids
and battlegrounds, and moving the stack (a box to drag).

`TOAST-STYLE.md` is the house style for a toast (what each hook says and how); `tools/lint-style.lua` checks the hooks
against it.

## Install

Put `src/` in the game's `Interface/AddOns/` folder under the name `Toaster` (or run `../link.sh toaster`), with
Swatch beside it, then restart the game.

## Tests

Offline, from the repository root: `lua5.1 tools/test_<name>.lua` for each test, `luajit tools/lint-style.lua` for the
house style, and `luacheck .` for lint.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Christoffer Hallas.

If you send a pull request or other contribution, you agree to the [CLA](CLA.md).
