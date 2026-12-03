-- luacheck config for the Hold Fire mod. Run from the repo root:
--   luacheck --config tests/.luacheckrc HoldFire/Lua tests/run_tests.lua
-- MoonSharp (the LuaCs interpreter) is close to Lua 5.2.
std = "lua52"
max_line_length = 120

-- Engine globals provided by LuaCs, read-only for the mod.
local luacs_globals = { "Hook", "Timer", "TextManager", "InputType", "Game", "CLIENT", "LuaUserData" }

files["HoldFire/Lua"] = {
    read_globals = luacs_globals,
}

-- The test runner defines stubs for the same globals, and swaps print to capture error lines.
files["tests/run_tests.lua"] = {
    globals = { "Hook", "Timer", "TextManager", "InputType", "Game", "CLIENT", "LuaUserData", "print" },
}
