--- Regression tests for API/StringFunctions.lua and Statics.CleanStrings.

local H = dofile("tests/harness.lua")
local GSE = GSE
local Statics = GSE.Static

describe("GSE.StripControlandExtendedCodes", function()
  it("leaves CRLF pasted text alone (upstream a0ea1839)", function()
    -- The old form was str:sub(i, str:byte(10)) - it indexed the string with the
    -- *value* of the byte at absolute position 10, so the tail of the string got
    -- duplicated after every carriage return.
    local src = "/cast Alpha\r\n/cast Beta"
    assert_equal(GSE.StripControlandExtendedCodes(src), src)
  end)

  it("leaves LF text alone", function()
    local src = "/cast Alpha\n/cast Beta"
    assert_equal(GSE.StripControlandExtendedCodes(src), src)
  end)

  it("converts tabs to spaces", function()
    assert_equal(GSE.StripControlandExtendedCodes("/cast\tAlpha"), "/cast Alpha")
  end)
end)

describe("Statics.CleanStrings", function()
  it("no longer strips /use <slot> lines from author-written sequences", function()
    -- These patterns (2.2.07 entries [30]-[54]) blanked the author's own trinket
    -- and slot lines on every sequence update, and "/use 1" corrupted "/use 13".
    for _,pattern in pairs(Statics.CleanStrings) do
      assert_false(tostring(pattern):find("/[Uu]se"), "CleanStrings still contains a /use pattern: " .. tostring(pattern))
    end
  end)

  it("keeps a '/use 13' line intact through CleanStrings", function()
    assert_equal(GSE.CleanStrings("/use 13"), "/use 13")
    assert_equal(GSE.CleanStrings("/use [combat] 13"), "/use [combat] 13")
    assert_equal(GSE.CleanStrings("/use Trinket of the Nine"), "/use Trinket of the Nine")
  end)

  it("still strips the lines GSE re-supplies itself", function()
    assert_equal(GSE.CleanStrings("/stopmacro [@playertarget, noexists]"), "")
  end)
end)

describe("GSE.CleanStringsArray", function()
  it("processes past a hole in the array", function()
    -- The editor stores cleared lines as nil, which stops ipairs() dead; the
    -- loop iterates by index so later lines still get cleaned.
    local tab = { [1] = "/cast Kill Command", [3] = "/stopmacro [@playertarget, noexists]" }
    local out = GSE.CleanStringsArray(tab)
    assert_equal(out[1], "/cast Kill Command")
    assert_nil(out[3], "line past the hole should have been cleaned to nil")
  end)

  it("drops a line that cleans away to nothing", function()
    local out = GSE.CleanStringsArray({ "/stopmacro [@playertarget, noexists]", "/cast Aimed Shot" })
    assert_nil(out[1])
    assert_equal(out[2], "/cast Aimed Shot")
  end)
end)

describe("GSE.CleanMacroVersion", function()
  it("cleans both KeyPress and KeyRelease", function()
    local mv = {
      KeyPress   = { "/stopmacro [@playertarget, noexists]", "/cast Kill Command" },
      KeyRelease = { "/stopmacro [@playertarget, noexists]", "/use 13" },
    }
    mv = GSE.CleanMacroVersion(mv)
    assert_equal(mv.KeyPress[2], "/cast Kill Command")
    assert_equal(mv.KeyRelease[2], "/use 13", "author's /use 13 must survive a sequence update")
  end)
end)
