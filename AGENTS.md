# Agents

The addon code is in `src/`. Toast house style is in `TOAST-STYLE.md`. License terms are in `LICENSE`, `CLA.md`, and `CONTRIBUTING.md`.

## Checks

From the repository root:

```
for f in tools/test_*.lua; do lua5.1 "$f"; done
luajit tools/lint-style.lua
luacheck .
```
