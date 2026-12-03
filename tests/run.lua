--- Runs the GSE Legion test specs.
--     lua5.1 tests/run.lua
arg[0] = arg[0] or "tests/run.lua"
dofile("tests/harness.lua")
dofile("tests/spec_strings.lua")
dofile("tests/spec_storage.lua")
dofile("tests/spec_zoneflags.lua")
dofile("tests/spec_serialisation.lua")
dofile("tests/spec_queue.lua")
os.exit(GSE_TestResults() and 0 or 1)
