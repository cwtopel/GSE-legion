# Tests

These run the addon's real API files under plain **Lua 5.1** (the version the
Legion client uses) with the game API stubbed out. No game client needed.

```sh
lua5.1 tests/run.lua           # or: lua5.1 -e 'dofile("tests/run.lua")'
luac5.1 -p $(find . -name '*.lua')     # syntax check everything
```

On Arch: `pacman -S lua5.1`. The bundled Ace3/LibCompress libraries are loaded
for real from `GSE/Lib/`, so the encode/decode round trip is genuinely covered.

## Layout

| file | covers |
|---|---|
| `harness.lua` | WoW global stubs, Ace3 library loading, `GSE_ResetState()`, assertion helpers |
| `spec_strings.lua` | `GSE.StripControlandExtendedCodes`, `CleanStrings`, `CleanStringsArray`, `CleanMacroVersion` |
| `spec_storage.lua` | version contexts (`Statics.VersionContexts`), `GetActiveSequenceVersion`, `ShiftVersionReferences`, `IsLoopSequence`, `ReloadSequences`, trinket de-dupe (`PrepareKeyRelease`/`HasUserUseForSlot`), `ScanMacrosForErrors`, `ExportSequence`, one-off events, target protection |
| `spec_zoneflags.lua` | `GSE.UpdateZoneFlags` - which version context Legion dungeons/raids/Mythic+/Timewalking/arena/BG select |
| `spec_serialisation.lua` | encode/decode round trip, import of a compact export, rejecting foreign payloads |
| `spec_queue.lua` | `GSE:ProcessOOCQueue` - the out-of-combat queue that applies every change |

## Conventions

* Specs load through the harness, which loads the API files in `GSE.toc` order,
  so specs can only call functions that the real load order makes available.
* `GSE_ResetState()` between tests; `GSE.PrintCalls` / `GSE.LastPrint` let a
  spec assert on what the user would have been told instead of reading a screen.
* Where a function needs real macro frames, specs stub the collaborator
  (`GSE.OOCUpdateSequence`) and assert on what was *scheduled*.
* The runner is a small busted-compatible shim so the specs can later run under
  real `busted` (Arch: `extra/lua-busted`) without rewriting them.
