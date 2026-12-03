--- Regression tests for API/Storage.lua (version contexts, key release,
-- import guard, delete renumbering) and API/OneOffEvents.lua.

local H = dofile("tests/harness.lua")
local GSE = GSE
local Statics = GSE.Static

describe("Statics.VersionContexts", function()
  it("is the single source of truth for context versions", function()
    assert_true(#Statics.VersionContexts >= 9, "expected at least the 9 Legion contexts")
    local seen = {}
    for _,ctx in ipairs(Statics.VersionContexts) do
      assert_true(ctx.key, "context missing key")
      assert_true(ctx.flag, "context missing flag")
      assert_true(ctx.label, "context missing label")
      assert_nil(seen[ctx.key], "duplicate context key " .. tostring(ctx.key))
      seen[ctx.key] = true
    end
    for _,key in ipairs({"Arena","PVP","Raid","Mythic","MythicPlus","Heroic","Dungeon","Timewalking","Party"}) do
      assert_true(seen[key], "missing context " .. key)
    end
  end)

  it("names a GSE flag that Init.lua initialises", function()
    for _,ctx in ipairs(Statics.VersionContexts) do
      assert_true(type(GSE[ctx.flag]) == "boolean",
        "GSE." .. ctx.flag .. " is not initialised in API/Init.lua")
    end
  end)
end)

describe("GSE.GetActiveSequenceVersion", function()
  local function sequenceWith(overrides)
    GSE_ResetState()
    GSELibrary[3] = { ["Test Seq"] = overrides }
  end

  it("falls back to Default when no context matches", function()
    sequenceWith({ Default = 2, MacroVersions = { [1] = {}, [2] = {} } })
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 2)
  end)

  it("prefers a matching context over Default", function()
    sequenceWith({ Default = 1, Raid = 3, MacroVersions = { [1] = {}, [3] = {} } })
    GSE.inRaid = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 3)
  end)

  it("uses the new Mythic+ context, ahead of the Mythic one", function()
    sequenceWith({ Default = 1, Mythic = 2, MythicPlus = 3, MacroVersions = { [1] = {}, [2] = {}, [3] = {} } })
    GSE.inMythicPlus = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 3)
    GSE.inMythicPlus = false
    GSE.inMythic = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 2, "Mythic dungeon still picks the Mythic version")
  end)

  it("uses the new Arena and Timewalking contexts", function()
    sequenceWith({ Default = 1, Arena = 2, Timewalking = 4, MacroVersions = { [1] = {}, [2] = {}, [4] = {} } })
    GSE.inArena = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 2)
    GSE.inArena = false
    GSE.inTimeWalking = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 4)
  end)

  it("keeps the upstream precedence between Raid and Timewalking", function()
    sequenceWith({ Default = 1, Raid = 2, Timewalking = 3, MacroVersions = { [1] = {}, [2] = {}, [3] = {} } })
    GSE.inRaid = true
    GSE.inTimeWalking = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 2, "a Timewalking raid uses its Raid version")
    GSE.inRaid = false
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 3, "with no Raid version, Timewalking is found")
  end)

  it("ignores a context the sequence doesn't define", function()
    sequenceWith({ Default = 1, MacroVersions = { [1] = {} } })
    GSE.inRaid = true
    GSE.inMythic = true
    assert_equal(GSE.GetActiveSequenceVersion("Test Seq"), 1)
  end)

  it("returns 1 rather than erroring for a sequence that isn't in the library", function()
    -- A deleted sequence underneath a live button used to throw inside the
    -- zone-change handler, which took the reload with it.
    GSE_ResetState()
    assert_equal(GSE.GetActiveSequenceVersion("No Such Seq"), 1)
    GSELibrary[3] = {}
    assert_equal(GSE.GetActiveSequenceVersion("No Such Seq"), 1)
  end)
end)

describe("GSE.ShiftVersionReferences", function()
  it("reindexes every context around a deleted version", function()
    local seq = { Default = 2, Raid = 1, PVP = 3, Mythic = 5, Heroic = 4 }
    GSE.ShiftVersionReferences(seq, 3)
    assert_equal(seq.Default, 2, "Default below the deleted version is untouched")
    assert_equal(seq.Raid, 1)
    assert_equal(seq.PVP, 2, "PVP pointed at the deleted version, so it falls back to Default")
    assert_equal(seq.Mythic, 4, "versions above the deleted one shift down")
    assert_equal(seq.Heroic, 3, "Heroic was never reindexed by the old code")
  end)

  it("doesn't push a context below version 1", function()
    local seq = { Default = 1, PVP = 1, Raid = 2 }
    GSE.ShiftVersionReferences(seq, 4)
    assert_equal(seq.PVP, 1, "PVP pointing at version 1 used to become version 0")
    assert_equal(seq.Raid, 2)
    assert_equal(seq.Default, 1)
  end)

  it("falls back to the reindexed Default when Default itself was above", function()
    local seq = { Default = 4, Party = 4 }
    local messages = GSE.ShiftVersionReferences(seq, 2)
    assert_equal(seq.Default, 3)
    assert_equal(seq.Party, 3)
    assert_equal(#messages, 0, "falling in from a higher index is not a fallback to report")
  end)

  it("reports the contexts that fell back to Default", function()
    local seq = { Default = 1, MythicPlus = 2 }
    local messages = GSE.ShiftVersionReferences(seq, 2)
    assert_equal(#messages, 1)
    assert_true(messages[1]:find("Mythic+"), "message names the context")
  end)
end)

describe("GSE.IsLoopSequence", function()
  it("detects a PostMacro (the field is PostMacro, not Postmacro)", function()
    assert_true(GSE.IsLoopSequence({ PostMacro = { "/cast Kill Command" } }))
    assert_false(GSE.IsLoopSequence({ PreMacro = {}, PostMacro = {} }))
    assert_true(GSE.IsLoopSequence({ LoopLimit = 3 }))
  end)
end)

describe("GSE.ImportSerialisedSequence", function()
  it("fails cleanly when the string isn't a GSE payload", function()
    -- GSE.DecodeMessage bare-returns (nil, nil) on garbage; the old code then
    -- called table.getn(nil) and threw before the "Unable to interpret" message
    -- could be printed.
    local saved = GSE.DecodeMessage
    GSE.DecodeMessage = function() return end
    assert_equal(GSE.ImportSerialisedSequence("not a GSE sequence"), false)
    GSE.DecodeMessage = saved
  end)
end)

describe("GSE.HasUserUseForSlot", function()
  it("recognises the shapes an author writes", function()
    local seq = {
      KeyPress   = { "/use 13", "/use [combat] 14", "/use Trinket of the Nine" },
      KeyRelease = { "/cast Aimed Shot", "/usethis 12" },
    }
    assert_true(GSE.HasUserUseForSlot(seq, 13))
    assert_true(GSE.HasUserUseForSlot(seq, 14), "conditional prefix is ignored")
    assert_false(GSE.HasUserUseForSlot(seq, 12), "by name is not by slot")
    assert_false(GSE.HasUserUseForSlot(seq, 11))
    assert_false(GSE.HasUserUseForSlot({}, 13), "a sequence with no KeyPress/KeyRelease")
  end)
end)

describe("GSE.PrepareKeyRelease", function()
  it("adds the equipment lines when the author wrote none", function()
    GSE_ResetState()
    local tab = GSE.PrepareKeyRelease({ KeyRelease = { "/cast Kill Command" } })
    assert_equal(GSE_CountLinesContaining(tab, "/use [combat] 13"), 1)
  end)

  it("leaves a slot alone when the author wrote their own /use for it", function()
    GSE_ResetState()
    local tab = GSE.PrepareKeyRelease({
      KeyRelease = { "/cast Kill Command" },
      KeyPress   = { "/use 13" },
    })
    assert_equal(GSE_CountLinesContaining(tab, "13"), 0,
      "the auto '/use [combat] 13' would fire the trinket twice a pass")
    assert_equal(GSE_CountLinesContaining(tab, "/use [combat] 14"), 1,
      "other slots are unaffected")
  end)

  it("respects a per-version checkbox set to false", function()
    GSE_ResetState()
    local tab = GSE.PrepareKeyRelease({ KeyRelease = { "/cast Kill Command" }, Trinket1 = false })
    assert_equal(GSE_CountLinesContaining(tab, "13"), 0)
  end)
end)

describe("GSE.ReloadSequences", function()
  it("skips a sequence whose active version is missing instead of erroring", function()
    GSE_ResetState()
    local updated = 0
    local saved = GSE.UpdateSequence
    GSE.UpdateSequence = function() updated = updated + 1 end
    GSELibrary[3] = {
      ["Good"]    = { Default = 1, MacroVersions = { [1] = { KeyPress = {} } } },
      ["NoVer"]   = { Default = 7, MacroVersions = {} },
    }
    local ok = pcall(GSE.ReloadSequences)
    GSE.UpdateSequence = saved
    assert_true(ok, "reload must not throw")
    assert_equal(updated, 1, "the intact sequence is still updated")
  end)
end)

describe("GSE.ScanMacrosForErrors", function()
  it("walks every class library, including the global one, and every version", function()
    GSE_ResetState()
    local checked = 0
    local saved = GSE.CheckSequence
    GSE.CheckSequence = function() checked = checked + 1 end
    -- GSELibrary is keyed by classid, so 0 (global) makes ipairs() find nothing.
    GSELibrary[0] = { ["Global Seq"] = { MacroVersions = { [1] = {}, [2] = {} } } }
    GSELibrary[3] = { ["Class Seq"] = { MacroVersions = { [1] = {} } } }
    GSE.ScanMacrosForErrors()
    GSE.CheckSequence = saved
    assert_equal(checked, 3, "one call per MacroVersions entry, global entries included")
  end)
end)

describe("GSE.ExportSequence", function()
  it("exports every context the sequence defines", function()
    GSE_ResetState()
    local out = GSE.ExportSequence({
      Default = 1, MythicPlus = 2, Timewalking = 3, Arena = 4,
      MacroVersions = { [1] = { KeyPress = { "/cast x" } } },
    }, "Test Seq")
    assert_true(type(out) == "string", "export returns a string")
    for _,field in ipairs({"MythicPlus=2", "Timewalking=3", "Arena=4"}) do
      assert_true(out:find(field, 1, true), "export missing " .. field)
    end
  end)
end)

describe("One off events", function()
  it("migrates the RighttButton option key once", function()
    GSE_ResetState()
    GSE.resetMacroResetModifiers()
    GSEOptions.MacroResetModifiers["RighttButton"] = true   -- what an old SavedVariables file has
    GSEOptions.ExecutedOneOffEvents = nil
    GSE.PerformOneOffEvents()
    assert_equal(GSEOptions.MacroResetModifiers["RightButton"], true, "value carried to the correct key")
    assert_nil(GSEOptions.MacroResetModifiers["RighttButton"], "typo key dropped")
    assert_true(GSEOptions.ExecutedOneOffEvents["2208-RenameRightButtonModifier"], "recorded as run")
  end)

  it("doesn't run an event twice", function()
    GSE_ResetState()
    GSE.resetMacroResetModifiers()
    GSEOptions.ExecutedOneOffEvents = nil
    local ran = 0
    table.insert(GSE.OneOffEvents, { key = "test-counting", func = function() ran = ran + 1 end })
    GSE.PerformOneOffEvents()
    GSE.PerformOneOffEvents()
    assert_equal(ran, 1)
    table.remove(GSE.OneOffEvents)
  end)

  it("a failing event doesn't stop the others or the load", function()
    GSE_ResetState()
    GSEOptions.ExecutedOneOffEvents = nil
    local reached = false
    table.insert(GSE.OneOffEvents, { key = "test-boom", func = function() error("boom") end })
    table.insert(GSE.OneOffEvents, { key = "test-after", func = function() reached = true end })
    local ok = pcall(GSE.PerformOneOffEvents)
    table.remove(GSE.OneOffEvents, #GSE.OneOffEvents - 1)
    table.remove(GSE.OneOffEvents)
    assert_true(ok)
    assert_true(reached, "later events still run after a failure")
  end)
end)

describe("GSE.ToggleTargetProtection", function()
  it("flips the option and reloads", function()
    GSE_ResetState()
    local reloads = 0
    local saved = GSE.ReloadSequences
    GSE.ReloadSequences = function() reloads = reloads + 1 end
    local before = GSEOptions.requireTarget
    GSE.ToggleTargetProtection()
    GSE.ReloadSequences = saved
    assert_equal(GSEOptions.requireTarget, not before)
    assert_equal(reloads, 1)
  end)
end)
