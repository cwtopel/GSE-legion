--- Regression tests for the instance-context flags that decide which version
-- of a sequence is active (GSE.UpdateZoneFlags, called from ZONE_CHANGED_NEW_AREA).
--
-- The difficulty numbers here are the ones the Legion 7.3.5 client reports,
-- not the modern client's: 5-player normal 1, Heroic 2, Mythic 23, keystone 8,
-- Timewalking 24 (dungeons) / 33 (raids).  Upstream master's 0/1/2 scheme is an
-- off-by-one on this client, so these numbers are the point of the spec.

local H = dofile("tests/harness.lua")
local GSE = GSE

local function flags(instanceType, difficulty)
  GSE_ResetState()
  GSE.UpdateZoneFlags({ instanceType = instanceType, difficulty = difficulty })
  return {
    arena = GSE.inArena, pvp = GSE.PVPFlag, raid = GSE.inRaid, mythic = GSE.inMythic,
    mythicPlus = GSE.inMythicPlus, heroic = GSE.inHeroic, dungeon = GSE.inDungeon,
    timewalking = GSE.inTimeWalking,
  }
end

local function none_but(f, wanted)
  for k, v in pairs(f) do
    if k ~= wanted then assert_false(v, k .. " should be false") end
  end
end

describe("GSE.UpdateZoneFlags", function()
  it("5-player normal (difficulty 1)", function()
    local f = flags("party", 1)
    assert_true(f.dungeon)
    none_but(f, "dungeon")
  end)

  it("5-player heroic (difficulty 2)", function()
    local f = flags("party", 2)
    assert_true(f.heroic)
    none_but(f, "heroic")
  end)

  it("5-player mythic is difficulty 23, not 2", function()
    local f = flags("party", 23)
    assert_true(f.mythic)
    none_but(f, "mythic")
  end)

  it("a keystone run is difficulty 8, and is its own context", function()
    local f = flags("party", 8)
    assert_true(f.mythicPlus)
    assert_false(f.mythic, "Mythic+ is not the Mythic dungeon context")
    none_but(f, "mythicPlus")
  end)

  it("a scenario type reads the same 5-player numbers", function()
    local f = flags("scenario", 8)
    assert_true(f.mythicPlus)
  end)

  it("mythic raid matches on instance type, whatever its difficulty", function()
    local f = flags("raid", 16)
    assert_true(f.raid)
    none_but(f, "raid")
  end)

  it("a raid's difficulty never reads as a 5-player difficulty", function()
    -- the reason the index is gated on the instance type at all: a raid at
    -- difficulty 1 or 2 must not pick up a Heroic or Dungeon version
    for _, d in ipairs({ 0, 1, 2, 23 }) do
      local f = flags("raid", d)
      assert_true(f.raid)
      assert_false(f.dungeon, "difficulty " .. d .. " inside a raid is not a dungeon")
      assert_false(f.heroic, "difficulty " .. d .. " inside a raid is not heroic")
      assert_false(f.mythic, "difficulty " .. d .. " inside a raid is not a mythic dungeon")
    end
  end)

  it("timewalking dungeon and timewalking raid", function()
    local f = flags("party", 24)
    assert_true(f.timewalking)
    none_but(f, "timewalking")
    f = flags("raid", 33)
    assert_true(f.timewalking, "a timewalking raid is flagged as timewalking")
    assert_true(f.raid, "...and as a raid, so a sequence with both picks Raid")
  end)

  it("arena sets both inArena and PVPFlag", function()
    local f = flags("arena", 0)
    assert_true(f.arena)
    assert_true(f.pvp, "the PVP version still matches in arenas (2.4.10 narrowed this; not carried)")
  end)

  it("battleground sets PVPFlag but not inArena", function()
    local f = flags("pvp", 0)
    assert_true(f.pvp)
    assert_false(f.arena)
  end)

  it("outside an instance clears everything", function()
    local f = flags("none", 0)
    for k, v in pairs(f) do assert_false(v, k .. " should be false outside") end
  end)
end)
