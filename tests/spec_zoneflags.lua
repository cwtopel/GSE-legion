--- Regression tests for the instance-context flags that decide which version
-- of a sequence is active (GSE.UpdateZoneFlags, called from ZONE_CHANGED_NEW_AREA).

local H = dofile("tests/harness.lua")
local GSE = GSE

local function flags(instanceType, difficulty)
  GSE_ResetState()
  GSE.UpdateZoneFlags({ instanceType = instanceType, difficulty = difficulty, instanceID = 333 })
  return {
    arena = GSE.inArena, pvp = GSE.PVPFlag, raid = GSE.inRaid, mythic = GSE.inMythic,
    mythicPlus = GSE.inMythicPlus, heroic = GSE.inHeroic, dungeon = GSE.inDungeon,
    timewalking = GSE.inTimeWalking, instanceID = GSE.inInstanceID,
  }
end

describe("GSE.UpdateZoneFlags", function()
  it("records the instance id", function()
    assert_equal(GSE.inInstanceID, nil, "cleared by GSE_ResetState")
    flags("party", 0)
    assert_equal(GSE.inInstanceID, 333)
  end)

  it("normal dungeon", function()
    local f = flags("party", 0)
    assert_true(f.dungeon)
    assert_false(f.heroic); assert_false(f.mythic); assert_false(f.raid)
    assert_false(f.mythicPlus); assert_false(f.pvp)
  end)

  it("heroic dungeon", function()
    local f = flags("party", 1)
    assert_true(f.heroic)
    assert_false(f.dungeon); assert_false(f.mythic); assert_false(f.raid)
  end)

  it("mythic dungeon (party difficulty 2, not the legacy 23)", function()
    local f = flags("party", 2)
    assert_true(f.mythic)
    assert_false(f.heroic); assert_false(f.dungeon)
  end)

  it("mythic keystoned dungeon is a scenario at difficulty 8", function()
    local f = flags("scenario", 8)
    assert_true(f.mythicPlus)
    assert_false(f.mythic, "Mythic+ is its own context, not the Mythic dungeon one")
    assert_false(f.dungeon)
  end)

  it("mythic raid keeps the Raid version", function()
    local f = flags("raid", 3)
    assert_true(f.raid)
    assert_false(f.mythic, "difficulty 2 on a raid is not a Mythic dungeon")
    assert_false(f.heroic)
  end)

  it("timewalking dungeon and timewalking raid", function()
    local f = flags("party", 24)
    assert_true(f.timewalking)
    assert_false(f.heroic, "difficulty 24 must not read as heroic")
    f = flags("raid", 33)
    assert_true(f.timewalking, "a timewalking raid is flagged as timewalking")
    assert_true(f.raid, "...and as a raid, so a sequence with both picks Raid")
    assert_false(f.mythic)
  end)

  it("arena sets both inArena and PVPFlag", function()
    local f = flags("arena", 0)
    assert_true(f.arena)
    assert_true(f.pvp, "the PVP version still matches in arenas (2.4.10 regression not carried)")
  end)

  it("battleground sets PVPFlag but not inArena", function()
    local f = flags("pvp", 0)
    assert_true(f.pvp)
    assert_false(f.arena)
  end)

  it("out of instance clears everything", function()
    local f = flags("none", 0)
    for k,v in pairs(f) do
      if k ~= "instanceID" then assert_false(v, k .. " should be false outside") end
    end
  end)
end)
