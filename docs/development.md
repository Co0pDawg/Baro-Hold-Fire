## Development

- `HoldFire/` is the mod package. The Lua decision logic is in `HoldFire/Lua/HoldFire/holdfire_logic.lua` (pure Lua, no game calls), and the hooks are in `HoldFire/Lua/Autorun/holdfire.lua`.
- The Weapons free key: decisions in `HoldFire/Lua/HoldFire/weaponsfree_logic.lua` (pure Lua), game glue in `HoldFire/Lua/Autorun/weaponsfree.lua`, settings in `HoldFire/Config/Settings.xml`.
- `HoldFire/ModConfig.xml` tells LuaCs which Lua files to run. With it, LuaCs no longer scans `Lua/Autorun`, so **every new Lua file must be added there**.
- The package name is `Hold Fire - Turret Orders` (`HoldFire/filelist.xml`, with the old name `Hold Fire` in `altnames`). `PACKAGE_NAME` in `weaponsfree.lua` and the settings text keys in `HoldFire/Texts/English.xml` (prefix `Hold_x0020_Fire_x0020_-_x0020_Turret_x0020_Orders`, the name through `XmlConvert.EncodeLocalName`) must match it.
- Tests: `lua tests/run_tests.lua` runs the logic and the hooks against stubs; Lua 5.1 and 5.4 both run the suite.
- The same tests on MoonSharp, the interpreter the game uses: `pwsh -NoProfile -File tools/run_moonsharp.ps1` (PowerShell 7). It finds `MoonSharp.Interpreter.dll` in the installed Lua For Barotrauma (Steam Workshop folder, then the game's `WorkshopMods\Installed` copy under `%LOCALAPPDATA%`), or takes `-Dll <path>`. MoonSharp has no `package.path` or `package.preload`, so on it the test file supplies a small `require` of its own. One game difference the stubs can't show: MoonSharp converts C# `List`s to Lua tables, but the stubs are plain Lua tables already, so that conversion is not tested offline.
- Lint: `luacheck --config tests/.luacheckrc HoldFire/Lua tests/run_tests.lua`.
- `pwsh tests/check_xml.ps1 -GameDir "<Barotrauma install>"` checks the order XML, ModConfig.xml and the settings against the installed game.
- Coding standards: `STANDARDS.md`. Target Lua 5.2 semantics (MoonSharp).
- In-game test script: [TESTING.md](../TESTING.md).
- Steam Workshop: page text, preview and publishing steps in [docs/workshop](workshop/PUBLISHING.md).
- No game source is included in this repository, except the order icon (see the licence note in the README).

## Sources of the README

<sub>Source: `HoldFire/Orders.xml`, `HoldFire/Texts/English.xml`, `HoldFire/Config/Settings.xml`, `HoldFire/Lua/`, and the game's English texts (1.15.38.1).</sub>
