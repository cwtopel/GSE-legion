--- The out-of-combat queue (GSE.API.Events / GSE:ProcessOOCQueue).
--
-- Every change to a sequence goes through GSE.OOCQueue: the addon queues work
-- while in combat and a repeating timer drains it out of combat.  The drain
-- must leave an empty queue behind - entries it "processed" by setting them to
-- nil used to strand every later entry, because ipairs stops at the first nil.

dofile((os.getenv("GSE_REPO") or ".") .. "/tests/harness.lua")

-- Record what the dispatcher ran instead of the real handlers, which need
-- macro frames and a real client.
local ran
local handlers = {
  save = GSE.OOCAddSequenceToCollection,
  update = GSE.OOCUpdateSequence,
  check = GSE.OOCCheckMacroCreated,
}

local function stubHandlers()
  ran = {}
  GSE.OOCAddSequenceToCollection = function(name, seq, classid)
    table.insert(ran, { action = "Save", name = name })
  end
  GSE.OOCUpdateSequence = function(name, version)
    table.insert(ran, { action = "UpdateSequence", name = name })
  end
  GSE.OOCCheckMacroCreated = function(name, create)
    table.insert(ran, { action = "CheckMacroCreated", name = name })
  end
end

local function restoreHandlers()
  GSE.OOCAddSequenceToCollection = handlers.save
  GSE.OOCUpdateSequence = handlers.update
  GSE.OOCCheckMacroCreated = handlers.check
end

local function queueSizes()
  local n = 0
  for _ in pairs(GSE.OOCQueue) do n = n + 1 end
  return n
end

describe("the OOC queue", function()
  before_each = before_each or function() end

  it("runs every queued action in one pass", function()
    GSE_ResetState()
    stubHandlers()
    GSE.AddSequenceToCollection("One", {})
    GSE.AddSequenceToCollection("Two", {})
    GSE.AddSequenceToCollection("Three", {})
    GSE:ProcessOOCQueue()
    restoreHandlers()
    assert_equal(#ran, 3, "all three saves ran")
    assert_equal(ran[1].name, "One")
    assert_equal(ran[3].name, "Three")
  end)

  it("leaves nothing behind that would block the next pass", function()
    GSE_ResetState()
    stubHandlers()
    GSE.AddSequenceToCollection("First", {})
    GSE:ProcessOOCQueue()
    -- A queue of { [1] = nil } reads as empty to ipairs, so anything queued
    -- later would never run - macros silently stopped updating until a reload.
    assert_equal(queueSizes(), 0, "the queue is actually empty after a pass")
    GSE.AddSequenceToCollection("Second", {})
    GSE:ProcessOOCQueue()
    restoreHandlers()
    assert_equal(#ran, 2, "the second pass ran too")
    assert_equal(ran[2].name, "Second")
  end)

  it("runs work that a handler queues during the pass, on the next pass", function()
    GSE_ResetState()
    stubHandlers()
    GSE.OOCAddSequenceToCollection = function(name, seq, classid)
      table.insert(ran, { action = "Save", name = name })
      -- saving a sequence schedules its button update
      GSE.UpdateSequence(name, {})
    end
    GSE.AddSequenceToCollection("First", {})
    GSE:ProcessOOCQueue()
    assert_equal(#ran, 1, "the save ran")
    assert_equal(queueSizes(), 1, "the update it queued is held for the next pass")
    GSE:ProcessOOCQueue()
    restoreHandlers()
    assert_equal(#ran, 2, "the queued update ran")
    assert_equal(ran[2].action, "UpdateSequence")
    assert_equal(queueSizes(), 0, "and the queue drained")
  end)

  it("keeps draining when one entry throws instead of stranding the rest", function()
    GSE_ResetState()
    stubHandlers()
    GSE.OOCAddSequenceToCollection = function(name, seq, classid)
      if name == "Bad" then error("sequence indexed a missing version") end
      table.insert(ran, { action = "Save", name = name })
    end
    GSE.AddSequenceToCollection("Bad", {})
    GSE.AddSequenceToCollection("Good", {})
    GSE:ProcessOOCQueue()
    restoreHandlers()
    assert_equal(#ran, 1, "the healthy entry ran")
    assert_equal(ran[1].name, "Good")
    assert_true(GSE.LastPrint:find("skipped a queue entry", 1, true), "the failure was reported")
    assert_equal(queueSizes(), 0, "the queue drained")
  end)

  it("does nothing while in combat", function()
    GSE_ResetState()
    stubHandlers()
    _G.GSE_COMBAT_LOCKDOWN = true
    GSE.AddSequenceToCollection("First", {})
    GSE:ProcessOOCQueue()
    _G.GSE_COMBAT_LOCKDOWN = false
    restoreHandlers()
    assert_equal(#ran, 0, "nothing ran in combat")
    assert_equal(#GSE.OOCQueue, 1, "and the entry is still queued")
  end)
end)

return true
