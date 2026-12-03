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
  modern 0/1/2 scheme is an off-by-one on 7.3.5 and is not used.  A version that
  exists only for a context whose flag isn't set still acts as a fallback, so a
  sequence carrying only Raid and Default versions keeps working in the new
  contexts.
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

## Trying it on a live 7.3.5 client

Install by copying the three folders (`GSE`, `GSE_GUI`, `GSE_LDB`) into
`Interface\AddOns`, not the repository root.  The saved variables from 2207 are
forward compatible; `GSE.OneOffEvents` handles the one migration they need.  In
order, the things the specs cannot prove:

1. **Import a batch of sequences and walk away.**  They should all land without
   `/reload`.  If one is skipped you will now see
   "GS-E skipped a queue entry that failed:" instead of silence.
2. **Import a sequence that uses trinkets** (`/use 13`, `/use 14`) and diff it
   against the source text after re-exporting.  On 2207 those lines disappeared.
3. **`/gs target`** toggles target-required protection and prints the new state;
   it should survive a relog.
4. **Open the editor's config tab** on a sequence with several versions: Arena,
   Mythic+ and Timewalking now have dropdowns, and deleting a version should not
   leave a version 0 or a version pointing at a gap.
5. **Zone detection.**  Run a normal, a Heroic and a Mythic dungeon, a keystone
   run and a Timewalking dungeon/raid, and confirm each picks the version you
   expect.  If one does, the API debug window prints the raw instance type and
   difficulty straight after the zone change - that pair is the thing to report,
   since the difficulty numbers are the part that differs between client eras.

To go back: `git checkout fork-base-2207`, or delete the three folders.  The one
saved-variable change 2208 makes is renaming `MacroResetModifiers.RighttButton`
to `RightButton` (plus stamping `ExecutedOneOffEvents`); on 2207 the renamed key
is simply ignored, so the right-button modifier tick would read as off again.
