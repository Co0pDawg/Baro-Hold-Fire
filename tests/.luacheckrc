-- luacheck config for the Hold Fire mod. Run from the repo root:
--   luacheck --config tests/.luacheckrc HoldFire/Lua tests/run_tests.lua
-- MoonSharp (the LuaCs interpreter) is close to Lua 5.2.
std = "lua52"
max_line_length = 120

-- Engine globals provided by LuaCs, read-only for the mod.
local luacs_globals = { "Hook", "Timer", "TextManager", "InputType", "Game", "CLIENT", "LuaUserData" }
-- Used by the Weapons free key (Lua/Autorun/weaponsfree.lua): game classes and the LuaCs config service.
local weapons_free_globals = {
    "Character", "Order", "OrderPrefab", "JobPrefab", "GUI", "ContentPackageManager",
    "ConfigService", "SettingBase", "SettingList", "SettingControl",
}
for _, name in ipairs(weapons_free_globals) do
    luacs_globals[#luacs_globals + 1] = name
end

-- require: on MoonSharp the test file puts in its own (top of tests/run_tests.lua).
local test_globals = { "print", "require" }
for _, name in ipairs(luacs_globals) do
    test_globals[#test_globals + 1] = name
end

files["HoldFire/Lua"] = {
    read_globals = luacs_globals,
}

-- The test runner defines stubs for the same globals, and swaps print to capture error lines.
files["tests/run_tests.lua"] = {
    globals = test_globals,
}
