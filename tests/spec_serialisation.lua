--- Round trip through the export/import encoding.
--
-- A compact GSE export is GSE.EncodeMessage({ sequenceName, sequence }):
-- AceSerializer -> LibCompress Huffman -> the WeakAuras base64 table.  The
-- import box hands that string to GSE.ImportSerialisedSequence, which queues
-- the decoded pair onto GSE.OOCQueue for GSE.OOCAddSequenceToCollection.
-- These specs run the real libraries, so the whole path is covered.

dofile((os.getenv("GSE_REPO") or ".") .. "/tests/harness.lua")

local function sampleSequence()
  return {
    SpecID = 255,
    Author = "Testy",
    Icon = 132218,
    Default = 1,
    Mythic = 1,
    MacroVersions = {
      [1] = {
        StepFunction = "Sequential",
        Default = 1,
        [1] = { "/cast [mod:shift] Kill Command", "Multi Line", "Kill Command", "Pet Attack" },
        [2] = { "/cast Ferocious Bite", "Ferocious Bite", "", "" },
      },
    },
  }
end

--- Drains the queue through the real dispatcher, as the timer would.
local function drainOOCQueue()
  for _ = 1, 10 do
    GSE:ProcessOOCQueue()
  end
end

describe("serialisation", function()
  it("round trips a table through encode and decode", function()
    GSE_ResetState()
    local encoded = GSE.EncodeMessage({ "Ferocity", sampleSequence() })
    assert_true(#encoded > 0, "encoded")
    local success, decoded = GSE.DecodeMessage(encoded)
    assert_true(success, "decode succeeded")
    assert_equal(decoded[1], "Ferocity")
    assert_equal(#decoded[2].MacroVersions[1], 2)
    assert_equal(decoded[2].MacroVersions[1][1][1], "/cast [mod:shift] Kill Command")
  end)

  it("decodes to nothing for another addon's payload rather than erroring", function()
    GSE_ResetState()
    -- The bug this covers: DecodeMessage returns nothing at all when the
    -- payload isn't GSE's, and ImportSerialisedSequence fed that nothing
    -- straight to table.getn().
    local success, value = GSE.DecodeMessage("2207GHUNTER some other addon's string")
    assert_nil(success, "no success flag")
    assert_nil(value, "no value")
  end)

  it("decodes to nothing for a truncated payload", function()
    GSE_ResetState()
    local encoded = GSE.EncodeMessage({ "Ferocity", sampleSequence() })
    assert_nil(GSE.DecodeMessage(encoded:sub(1, 12)), "truncated payload decoded")
  end)
end)

describe("export then import", function()
  it("a compact export imports back as the same sequence", function()
    GSE_ResetState()
    local exported = GSE.ExportSequence(sampleSequence(), "Ferocity", true)
    assert_true(#exported > 0, "export produced a string")
    assert_false(GSE.ImportSerialisedSequence(exported) == false, "import reported success")

    assert_equal(#GSE.OOCQueue, 1, "the import queued one save")
    drainOOCQueue()

    local stored = GSELibrary[GSE.GetCurrentClassID()]["Ferocity"]
    assert_true(stored, "sequence stored")
    assert_equal(stored.Icon, 132218)
    assert_equal(stored.MacroVersions[1][2][1], "/cast Ferocious Bite")
  end)

  it("refuses a string that isn't a GSE payload, with a message rather than an error", function()
    GSE_ResetState()
    local before = GSE.PrintCalls
    local imported = GSE.ImportSerialisedSequence("notGSEcompresseddata")
    assert_equal(imported, false, "nothing imported")
    assert_true(GSE.PrintCalls > before, "the user was told")
    assert_true(GSE.LastPrint:find("Unable to interpret sequence", 1, true), "the message says why")
    assert_equal(#GSE.OOCQueue, 0, "nothing queued")
  end)

  it("refuses a payload that decodes but isn't a sequence pair", function()
    GSE_ResetState()
    assert_equal(GSE.ImportSerialisedSequence(GSE.EncodeMessage("just a string")), false)
    assert_equal(GSE.ImportSerialisedSequence(GSE.EncodeMessage({ "a", "b", "c" })), false)
  end)
end)

return true
