--- GS-E One Off Events
-- @module OneOffEvents
--
-- Saved-variable migrations that should run exactly once per install.
--
-- GSE:ADDON_LOADED has accumulated a long list of "if this option is missing,
-- set it" fixes that are replayed on every load.  That's wasted work, and it's
-- a place where a one-time rename can be quietly undone by the defaults that
-- run earlier in the same handler.  A one off event runs once and records that
-- it ran in GSEOptions.ExecutedOneOffEvents, so it never runs again.
--
-- To add a migration: append a row to GSE.OneOffEvents with a key that is
-- unique and never re-used (prefix it with the version that introduced it) and
-- do the work in func.

local GSE = GSE
local Statics = GSE.Static
local L = GSE.L

GSE.OneOffEvents = {
  {
    key = "2208-RenameRightButtonModifier",
    func = function()
      -- GSEOptions.MacroResetModifiers shipped with the key "RighttButton"
      -- (a typo, fixed upstream in 2.2.08).  The options GUI and the macro
      -- reset implementation use "RightButton", so carry over whatever the
      -- user had stored under the old key and then drop it.
      local legacy = GSEOptions.MacroResetModifiers and GSEOptions.MacroResetModifiers["RighttButton"]
      if legacy ~= nil then
        -- A true stored under the typo key beats the false the defaults created
        -- under the correct one; that true is what the user actually ticked.
        if GSEOptions.MacroResetModifiers["RightButton"] ~= true then
          GSEOptions.MacroResetModifiers["RightButton"] = legacy
        end
        GSEOptions.MacroResetModifiers["RighttButton"] = nil
      end
    end
  },
}

--- Runs any registered one off event that has not run yet.
-- Called from GSE:ADDON_LOADED once GSEOptions exists.
function GSE.PerformOneOffEvents()
  if GSE.isEmpty(GSEOptions) then
    return
  end
  if GSE.isEmpty(GSEOptions.ExecutedOneOffEvents) then
    GSEOptions.ExecutedOneOffEvents = {}
  end
  for _,event in ipairs(GSE.OneOffEvents) do
    if GSE.isEmpty(GSEOptions.ExecutedOneOffEvents[event.key]) then
      local ok, err = pcall(event.func)
      if ok then
        GSEOptions.ExecutedOneOffEvents[event.key] = GetTime()
        GSE.PrintDebugMessage("Executed one off event " .. event.key, Statics.DebugModules["API"])
      else
        GSE.Print(L["A GS-E one off event failed.  Please report this to the GS-E Discord."] .. " " .. tostring(err), GNOME)
      end
    end
  end
end
