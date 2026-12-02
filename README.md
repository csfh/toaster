# Toaster

Part of **Brassware**, our set of World of Warcraft addons (Almanac, Atelier, Automaton, Brassware, Garrison, Halo, Swatch, Tally, Tether, Toaster). With the Brassware addon installed, this addon's
minimap button is shown in its flyout instead of on the minimap's rim.

Sonner-style toast notifications at the top of the screen, with an API for other addons.

`TOAST-STYLE.md` is the house style for a toast (what each hook says and how); `tools/lint-style.lua` checks the hooks against it.

## Installing

For the Forever client (interface 16001). Download `Toaster-<version>.zip` from the
[latest release](https://github.com/csfh/toaster/releases/latest) and unzip it into the game's `Interface/AddOns` folder (the zip
holds the `Toaster` folder). Or, from a checkout, copy `src` into `Interface/AddOns` and name the copy `Toaster`.

## Tests

Offline, from the repository root: `lua5.1 tools/test_<name>.lua`. `brassware/scripts/run_tests.sh` (the brassware repository,
with the repositories side by side) runs the tests of every addon.

## Licence

MIT, see [LICENSE](LICENSE).
