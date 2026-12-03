# GSE: GnomeSequencer-Enhanced Legion 7.3.5
[GSE_2.2.07](https://github.com/TimothyLuke/GSE-Advanced-Macro-Compiler/releases/tag/GSE_2.2.07) (3 April 2018), with the required librairy files manually added to make it work. Shared here for your convenience.

Do not contact the original author about this outdated version, they have no wish to maintain it.

Installation: Put the folders *GSE*, *GSE_GUI* & *GSE_LDB* inside *Interface\AddOns*.

## Changes in this fork (version 2208)

Everything below was taken from upstream work after GSE_2.2.07, or written here,
and checked against the Legion 7.3.5 API. Nothing from the modern (GSE3 / click
execution) rewrite is included - that half of upstream cannot be backported to
7.3.5.

Bugs fixed:

* Imported sequences lost their trinket / `use 13` / `use 14` lines: the string
  cleaner stripped them on the way in (entries 30-54 of `Statics.CleanStrings`,
  retired upstream).
* `GSE.StripControlandExtendedCodes` mangled any string containing a carriage
  return (`str:sub(i, str:byte(10))` instead of `str:sub(i,i)`), which corrupted
  CR/LF in pasted and imported macros.
* Pasting something that isn't a GS-E payload threw in `ImportSerialisedSequence`
  instead of reporting "Unable to interpret sequence."
* One bad entry in the out-of-combat queue stopped *all* macro updates until the
  next `/reload` (the drain left nils behind, and `ipairs` stops at the first
  nil).  The drain now swaps the queue, uses `table.maxn`, and wraps each entry
  in `pcall` so one failure doesn't strand the rest.
* `ReloadSequences` / `GetMacroIcon` / `ScanMacrosForErrors` threw on nil paths
  (empty class library, sequence with no version table, class key 0 skipped by
  `ipairs`).
* Typo `"RighttButton"` in the macro-reset modifier option, with a one-off event
  that migrates the old saved setting.
* `AnyMod` macro-reset condition called `IsAnyModKeyDown()`, which doesn't exist
  in the WoW API; now `IsModifierKeyDown()`.
* `IsLoopSequence` tested `sequence.Postmacro` (lowercase m).
* `difficult == 24` in the zone handler (never true) and the deleted-version
  renumbering that could push a context to version 0.
* Auto-generated `/use [combat] 13/14` no longer duplicates a trinket command
  you wrote yourself.

New / rebuilt:

* `Statics.VersionContexts` is the single list of version contexts.  It drives
  runtime version selection, the editor's configuration dropdowns, the GUI
  version display, the verbose export format and version renumbering, so the
  runtime and the GUI can't drift apart.
* Contexts added for the content that exists in Legion but had no version slot:
  **Arena**, **Mythic+** and **Timewalking**.  Detection uses the difficulty
  numbers this client reports (5-player 1 normal / 2 Heroic / 23 Mythic, 8 for a
  keystone run, 24 and 33 for Timewalking dungeons and raids) - upstream master's
  modern 0/1/2 scheme is an off-by-one on 7.3.5 and is not used.
* `/gs target` toggles target-required protection (sequence `requireTarget`)
  without opening the editor.
* Import clears its edit box on success.
* `GSE.OneOffEvents` - saved-variable migrations run once per install instead of
  being replayed on every load.

## Tests

The API layer runs under plain Lua 5.1 against stubs for the WoW API and the
bundled Ace3 libraries:

```
lua5.1 tests/run.lua
```

See `tests/README.md` for the layout.  No addon client is needed; the specs
cover the string cleaner, version/context selection, zone flag detection,
import/export round trips and the out-of-combat queue.
