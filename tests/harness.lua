--- Test harness for the GSE Legion fork.
--
-- Run with plain Lua 5.1, no luarocks or busted required:
--     lua5.1 tests/run.lua
-- The specs are written busted-style (describe/it); if lua-busted is installed,
-- busted supplies describe/it and the harness's own runner steps aside.
--
-- Why mocks rather than a running client: the API files under test declare
-- functions and make no client calls at load time, so a handful of stubs is
-- enough to exercise them.  The bundled libraries are loaded for real, which
-- means the encode/decode round trip in Serialisation is really tested.
-- GUI files (GSE_GUI/*) and the event plumbing are not covered here - they
-- need frames and need to be checked in game.

if GSE_HARNESS_LOADED then return end
GSE_HARNESS_LOADED = true

-- Repo root: $GSE_REPO, else the parent of the tests/ dir the runner was
-- started from, else the current directory (run from the repo root).
local script = arg and arg[0] or ""
local repo = os.getenv("GSE_REPO") or script:match("^(.*)/tests/") or "."

-- ------------------------------------------------------------- assertions
-- Our own helpers, not luassert's, so they exist under both runners.
function assert_equal(a, b, msg)
  if a ~= b then
    error(string.format("%sexpected %s, got %s",
      msg and (msg .. ": ") or "", tostring(b), tostring(a)), 2)
  end
end
function assert_true(v, msg)
  if not v then error((msg or "") .. ": expected truthy, got " .. tostring(v), 2) end
end
function assert_false(v, msg)
  if v then error((msg or "") .. ": expected falsy, got " .. tostring(v), 2) end
end
function assert_nil(v, msg)
  if v ~= nil then error((msg or "") .. ": expected nil, got " .. tostring(v), 2) end
end

local checks, failures = 0, 0
local suites, current = {}, nil

if not describe then
  _G.GSE_BUILTIN_RUNNER = true
  function describe(name, body)
    current = { name = name, tests = {} }
    table.insert(suites, current)
    body()
    current = nil
  end
  function it(name, body)
    table.insert(current.tests, { name = name, body = body })
  end
end

--- Runs every collected describe() block (a no-op under busted, which has
-- already run them) and reports the tally.
function GSE_TestResults()
  if not _G.GSE_BUILTIN_RUNNER then return true end
  for _,suite in ipairs(suites) do
    io.write(suite.name .. "\n")
    for _,test in ipairs(suite.tests) do
      checks = checks + 1
      local ok, err = pcall(test.body)
      if ok then
        io.write("  ok   " .. test.name .. "\n")
      else
        failures = failures + 1
        io.write("  FAIL " .. test.name .. "\n       " .. tostring(err) .. "\n")
      end
    end
  end
  io.write(string.format("\n%d checks, %d failures\n", checks, failures))
  return failures == 0
end

-- ------------------------------------------------------------- WoW API stubs
_G.GetTime = function() return 1000 end
_G.GetCurrentTime = _G.GetTime
_G.GetSpellCooldown = function() return 0, 1.5, 0 end
_G.UnitClass = function() return "HUNTER", "Hunter", 3 end
_G.UnitLevel = function() return 100 end
_G.GetNumSpecializations = function() return 3 end
_G.GetSpecialization = function() return 1 end
-- The test character is a Hunter (class 3) whose first spec is Ferocity (255).
-- GetClassIDforSpec matches the 6th return of GetSpecializationInfoByID
-- against the class tag from GetClassInfo, so those two stubs must agree.
local specByIndex = { [1] = { 255, "Ferocity", "", 132218, 4 } }
local specByID = { [255] = { 255, "Ferocity", "", 132218, 4, "Hunter" } }
_G.GetSpecializationInfo = function(specIndex)
  local s = specByIndex[specIndex]
  if s then return s[1], s[2], s[3], s[4], s[5] end
  return nil
end
_G.GetSpecializationInfoByID = function(id)
  local s = specByID[id]
  if s then return s[1], s[2], s[3], s[4], s[5], s[6] end
  return nil
end
_G.GetLocale = function() return "enUS" end
_G.GetClassInfo = function(classID)
  local classes = { [1]="Warrior",[2]="Paladin",[3]="Hunter",[4]="Rogue",[5]="Priest",
    [6]="Death Knight",[7]="Shaman",[8]="Mage",[9]="Warlock",[10]="Monk",
    [11]="Druid",[12]="Demon Hunter" }
  return classes[classID], classes[classID]
end
_G.GetRealmName = function() return "Testrealm" end
_G.UnitName = function() return "Testy" end
_G.IsAddOnLoaded = function() return false end
_G.GetBuildInfo = function() return "7.3.5", 70300, "8144", 15500 end
_G.GetAddOnMetadata = function(_, key)
  if key == "Version" then return "2207" end
  if key == "Interface" then return "70300" end
  return nil
end
_G.MAX_CHARACTER_MACROS = 18
_G.MAX_ACCOUNT_MACROS = 36
_G.tinsert = table.insert
_G.tremove = table.remove

-- WoW exposes its string/table helpers as globals; the bundled libraries use them.
_G.strmatch = string.match
_G.strfind = string.find
_G.strsub = string.sub
_G.strupper = string.upper
_G.strlower = string.lower
_G.strtrim = function(s) return (s or ""):match("^%s*(.-)%s*$") end
_G.strjoin = function(sep, ...)
  local parts = {}
  for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
  return table.concat(parts, sep)
end
_G.gmatch = string.gmatch
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end end
-- More WoW globals the libraries lean on.
_G.sort = table.sort
_G.random = math.random
_G.min = math.min
_G.max = math.max
_G.abs = math.abs
_G.floor = math.floor
_G.ceil = math.ceil
_G.strsplit = function(delimiter, text)
  local list, pos = {}, 1
  if text == "" then return "" end
  local from, to = text:find(delimiter, pos, true)
  while from do
    list[#list + 1] = text:sub(pos, from - 1)
    pos = to + 1
    from, to = text:find(delimiter, pos, true)
  end
  list[#list + 1] = text:sub(pos)
  return unpack(list)
end

-- WoW's Lua 5.1 exposes bit ops; vanilla Lua 5.1 does not.  LibCompress and
-- Serialisation need them.
do
  local MASK = 4294967296
  local function bop(f)
    return function(a, b)
      local r, s = 0, 1
      a, b = a % MASK, b % MASK
      while a > 0 or b > 0 do
        local ua, ub = a % 2, b % 2
        if f(ua, ub) == 1 then r = r + s end
        a, b, s = (a - ua) / 2, (b - ub) / 2, s * 2
      end
      return r
    end
  end
  _G.bit = {
    band   = bop(function(x, y) return x * y end),
    bor    = bop(function(x, y) return x + y end),
    bxor   = bop(function(x, y) return (x + y) % 2 end),
    bnot   = function(a) return (MASK - 1) - (a % MASK) end,
    lshift = function(a, n) return (a * 2 ^ n) % MASK end,
    rshift = function(a, n) return math.floor((a % MASK) / 2 ^ n) end,
  }
end

_G.UIParent = {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function() end, Print = function() end }
_G.SELECTED_CHAT_FRAME = _G.DEFAULT_CHAT_FRAME
_G.hooksecurefunc = function() end
_G.SlashCmdList = {}
_G.geterrorhandler = function() return function(text) return text end end
_G.InCombatLockdown = function() return _G.GSE_COMBAT_LOCKDOWN or false end
_G.SendChatMessage = function() end
_G.SendAddonMessage = function() return true end
_G.C_Timer = {
  NewTimer  = function() return { Cancel = function() end } end,
  NewTicker = function() return { Cancel = function() end } end,
  After     = function() end,
}
_G.C_ChatInfo = {
  RegisterAddonMessagePrefix      = function() end,
  IsRegisteredAddonMessagePrefix  = function() return false end,
}
_G.C_CVar = { GetCVar = function() return "" end, GetCVarBool = function() return false end }
--- Frames are only needed by libraries that park an updater on one; every
-- method is a no-op so the stub never has to chase the API surface.
_G.CreateFrame = function()
  return setmetatable({}, { __index = function(self, k)
    local noop = function() end
    rawset(self, k, noop)
    return noop
  end })
end

local function dofile_(rel)
  local chunk, err = loadfile(repo .. "/" .. rel)
  if not chunk then error("could not load " .. repo .. "/" .. rel .. ": " .. tostring(err), 2) end
  chunk()
  return true
end

-- The bundled libraries are loaded for real rather than stubbed: Init.lua
-- builds the addon object through AceAddon, GSE.L comes from AceLocale, and
-- the Huffman/AceSerializer round trip in Serialisation is part of what's
-- under test.  Order follows the .toc / embeds.xml dependency order.
local libs = {
  "LibStub/LibStub",
  "CallbackHandler-1.0/CallbackHandler-1.0",
  "AceAddon-3.0/AceAddon-3.0",
  "AceEvent-3.0/AceEvent-3.0",
  "AceConsole-3.0/AceConsole-3.0",
  "AceTimer-3.0/AceTimer-3.0",
  "AceLocale-3.0/AceLocale-3.0",
  "AceComm-3.0/ChatThrottleLib",
  "AceComm-3.0/AceComm-3.0",
  "AceSerializer-3.0/AceSerializer-3.0",
  "LibCompress/LibCompress",
}
for _,lib in ipairs(libs) do
  local rel = "GSE/Lib/" .. lib .. ".lua"
  local fh = io.open(repo .. "/" .. rel)
  if not fh then error("bundled library missing: " .. rel, 2) end
  fh:close()
  dofile_(rel)
end

-- GSE's own API files, in GSE.toc load order.  Only the enUS locale is loaded
-- (it is the reference locale; the others translate the same keys).
dofile_("GSE/Localization/ModL_enUS.lua")   -- registers the enUS locale Init looks up
dofile_("GSE/API/Init.lua")
_G.GSE.PrintCalls = 0
local acePrint = _G.GSE.Print
_G.GSE.Print = function(msg, ...)
  _G.GSE.PrintCalls = _G.GSE.PrintCalls + 1
  _G.GSE.LastPrint = tostring(msg)
  if _G.GSE_VERBOSE_DEBUG and acePrint then acePrint(msg, ...) end
end
_G.GSE.PrintDebugMessage = function() end
dofile_("GSE/API/Statics.lua")
dofile_("GSE/API/StringFunctions.lua")
dofile_("GSE/API/CharacterFunctions.lua")
-- InitialOptions creates GSE.TranslatorLanguageTables, which the language data
-- files below fill in; this mirrors the GSE.toc order.
dofile_("GSE/API/InitialOptions.lua")
dofile_("GSE/Localization/enUS.lua")
dofile_("GSE/Localization/enUSHash.lua")
dofile_("GSE/Localization/enUSSHADOW.lua")
dofile_("GSE/API/translator.lua")
dofile_("GSE/API/Storage.lua")
dofile_("GSE/API/OneOffEvents.lua")
dofile_("GSE/API/Serialisation.lua")
dofile_("GSE/API/Events.lua")

_G.GSELibrary = {}

-- ------------------------------------------------------------- test helpers
--- Resets the mutable globals a test is about to poke at.
function GSE_ResetState()
  GSELibrary = {}
  -- Imports queue their save; a stale queue from one test leaking into the
  -- next is a classic false pass.
  GSE.OOCQueue = {}
  GSE.inRaid = false
  GSE.inMythic = false
  GSE.inMythicPlus = false
  GSE.inDungeon = false
  GSE.inHeroic = false
  GSE.inParty = false
  GSE.inArena = false
  GSE.inScenario = false
  GSE.inTimeWalking = false
  GSE.PVPFlag = false
  GSE.inInstanceID = nil
  _G.GSE.PrintCalls = 0
  _G.GSE.LastPrint = nil
  GSE.SetDefaultOptions()
end

--- Counts the lines of `tab` containing `needle` (plain text match).
function GSE_CountLinesContaining(tab, needle)
  local n = 0
  for _,line in ipairs(tab) do
    if type(line) == "string" and line:find(needle, 1, true) then n = n + 1 end
  end
  return n
end

return { repo = repo, dofile_ = dofile_ }
