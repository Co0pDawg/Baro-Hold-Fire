# Baro-Hold-Fire

A Barotrauma mod that lets you order a bot to man a turret, track targets and call them out, **without firing**. It's meant for the big guns (railgun, guided or nuclear shells) where you want to time the shot yourself.

## What it does

- Adds a new order, **Operate Weapons (Hold fire)**, in the Operate group of the command menu, next to the vanilla **Operate Weapons**. The vanilla order is "fire at will" and is unchanged.
- A bot on Hold fire goes to the gun, mans it, keeps it loaded and aims at targets as usual, but never fires.
- When the bot has a target it would have fired at (in range, aimed, with a clear line of fire), it calls it out by speech/chat: **"Target, 6 o'clock!"**
  - The clock is measured from the submarine's centre, screen-aligned: 12 = up, 3 = right, 6 = down, 9 = left. A flipped sub doesn't change it.
  - New target: a callout (at most one per 4 s). Same target, direction moved by at least 20° into a new hour: a new callout after 8 s. Same target, same hour: a reminder every 30 s.
- The vanilla firing line ("Firing!" / "Fire in the hole!") is muted while it holds and for about 30 s after it goes back to Fire at will.
- Order switching: give the same bot the vanilla Operate Weapons order on that gun and it fires normally again. Give it Hold fire again and it holds. Your latest order on that gun decides, immediately, even mid-fight.
- A **Weapons free key** (default **X**, single player) switches your gunners between Hold fire and Operate Weapons in one press. See below.
- **Hold fire in the shortcut ring**: when you select a bot whose job suggests Operate Weapons (a security officer), Hold fire appears right after it when there's room. Situation suggestions (reactor, steering, intruders, leaks, repairs, fires) come first, and the ring shows 4.

## Weapons free hotkey

One key toggles your gunners between **Hold fire** and the vanilla **Operate Weapons** order, on the same gun. It gives real orders, so the crew list shows them and saves keep them.

What a press does is worked out from the orders at that moment:

- A gunner is an alive bot on your team with a Hold fire or Operate Weapons order. Its gun order is the highest of those (its other orders don't count), and the key only touches that order, on its gun.
- If any gunner's gun order is Hold fire on a non-exempt gun, the press is **Weapons free**: each of those gunners gets the vanilla Operate Weapons order on that gun.
- Otherwise the press is **Hold fire**: gunners whose gun order is the vanilla order on a non-exempt gun go to Hold fire. The **Second press switches** setting decides which:
  - **Every gunner on a non-exempt gun** (default), including gunners you set by hand.
  - **Only bots the key switched**: only the bot and gun pairs that Weapons free presses switched and no Hold fire press has switched back yet, if that is still their gun order and it is the vanilla one.
- Mixed crews: the press is chosen from the current orders, not by counting presses. If any non-exempt gunner is on Hold fire, the press frees; otherwise it holds. So a gun you put on Hold fire by hand makes the next press a Weapons free press; use exemptions for guns that must never fire.

Details:

- The gunners' other orders and the order priorities stay as they were, with two exceptions, both the game's own rules:
  - A bot that has orders on two guns (Hold fire on one, Operate Weapons on the other) switches the gun of its higher gun order, and the game then drops its order on the other gun, because a bot can hold only one order of each kind.
  - If another bot already has the new order on that gun, the game takes it away from that bot, as it does when you give the order from the command menu.
- A gun order below another order still switches (for example Hold fire under Fix leaks): with no leaks to fix, the bot is at the gun doing that gun order. The other order keeps its place on top. A bot with no gun order is left alone.
- Your character says **"Weapons free!"** or **"All guns, hold fire!"**, only when at least one order changed. A press that changes nothing says and prints nothing.
- **Chorus** on (default): each switched bot answers with one of the game's own lines, one after another, 0.5 to 2.5 s apart: "Firing!" / "Fire in the hole!" for Weapons free, "Aye aye!" / "Got it!" and the like for Hold fire. Chorus off: the bots switch silently.
- The key does nothing while you type in a text box (the chat box too), while the game is paused, while a menu that blocks input is open, or when you control no character.
- Exempt guns never change on the key. The checkboxes cover the vanilla guns and the Home & Harbor ones; for any other gun, such as a modded turret, put its item identifier in **Other guns**.

### Settings

In **Settings → Mod Settings → Hold Fire - Turret Orders**. Changes take effect when you press Apply, and the key reads them at each press.

| Setting | Default | |
|---|---|---|
| Weapons free key | X | Any key or mouse button. The page's Reset button sets NumLock, not X (a LuaCs quirk). If X is bound to something else in Controls, one press does both. |
| Chorus | On | Crew answers when the key switches them. |
| Second press switches | Every gunner on a non-exempt gun | Or: Only bots the key switched. |
| Exempt: Chaingun, Coilgun, Double Coilgun, Flak Cannon, Pulse Laser, Railgun | Off | One checkbox each. |
| Exempt (Home & Harbor): Sarissa Cutting Laser, Torpedo Tube (launcher and linked tube, two boxes), Swarm Torpedo Launcher, Thales Arc Cannon | Off | One checkbox each. Harmless without the DLC. |
| Other guns (item identifiers) | Empty | Comma-separated item identifiers, e.g. `mymodgun, othergun`. Case and spaces don't matter. |

### Shortcut ring

The ring around a selected bot shows situation suggestions first (operate the reactor, steer, fight intruders, fix leaks, repairs, put out fires, when the situation calls for them), then orders from its job (a security officer suggests Operate Weapons). The mod adds Hold fire right after Operate Weapons for every job that suggests it, and takes it out again when LuaCs stops (the mod disabled during a session, or a Lua reload). The ring shows 4 suggestions, so Hold fire shows only when there's room, and a fifth one (for example Dismiss) can drop off.

### Limits

- Single player only. In multiplayer the key does nothing.
- The "only bots the key switched" list is kept in memory. Each Weapons free press adds the pairs it switched. A Hold fire press removes the pairs it switched back, and keeps the ones it skipped or failed to switch for a later press. The list is cleared at every round end (docking, or save and quit) and on a Lua reload. After a round end or reload, a Hold fire press in that mode switches nothing until the next Weapons free press. A pair stays listed while it is skipped, so if you later move that bot back onto the same gun with the vanilla order by hand, the next Hold fire press in that mode puts it on Hold fire.
- Settings are global, saved by LuaCs under the game's `Data/Mods` folder. They are not per save.
- LuaCs saves settings under the package name, and the package was renamed from "Hold Fire" to "Hold Fire - Turret Orders" for the Workshop release, so settings saved under the old name reset to their defaults once.

## Requirements

- Barotrauma **1.15.38.1** (tested against this version's source).
- **LuaCsForBarotrauma** (Lua For Barotrauma, "LuaCs"), Workshop id 2559634234, enabled. Lua only; no C# scripting is needed, so "Enable CSharp" can stay off.
- Without LuaCs the new order still appears, and the bot just mans the gun and **fires normally**.

## Install

1. Copy (or link) the `HoldFire` folder into `<Barotrauma install>\LocalMods\HoldFire`.
2. In the main menu, go to **Settings → Mods**, enable **Hold Fire - Turret Orders**. LuaCsForBarotrauma must also be enabled.
3. Start or load a single-player campaign.

With the mod running, the console (F3) shows `[HoldFire] loaded: hold fire active (v0.2.1)` when a round starts, then `[HoldFire] weapons free key ready`. No line means the Lua part isn't running (check LuaCs). Errors print there too, at most once per 10 s per hook (per bot and gun for a failed switch).

- `[HoldFire] weapons free off: <reason>`: the key does nothing. The reason says why: its settings could not be read, a module did not load, or a hook could not be registered. Hold fire itself still works, unless the module that failed is holdfire_logic: then Hold fire is off too, and you also see `[HoldFire] could not load holdfire_logic, hold fire is off: <reason>`.
- `[HoldFire] shortcut ring not updated ...`: Hold fire could not be added to the shortcut ring, for some jobs (each named on a `[HoldFire] shortcut ring: job <id> not updated: <reason>` line) or for all. Everything else still works.
- `[HoldFire] shortcut ring: Hold fire not removed from job <id>: <reason>`: taking it out of the ring when LuaCs stopped failed. Restart the game before playing without the mod.

## Supported and not supported

| | |
|---|---|
| Single-player campaign | Supported. |
| Weapons free key | Single player only; does nothing in multiplayer. |
| Hosting a multiplayer game | Should not crash: every hook does nothing on a multiplayer client. The game starts a separate server process, which runs the bot AI; with LuaCs and the mod enabled there, hold fire should work. **Untested.** |
| Dedicated servers | Untested. |
| Languages | English text only. Other languages show the order's English name. |
| Periscope right-click menu | Shows only the vanilla order. Use the command menu for Hold fire. |
| Loading a save from the main menu | Known risk, to be confirmed in testing: for the first moment after loading, before LuaCs starts, a Hold fire bot may fire. That would be a bug, not accepted behaviour. |
| Lua error in the hold-fire check | If the hold-fire check fails, the bot **can fire** like a vanilla gunner. The console shows a `[HoldFire] error` line, at most every 10 s. If only the callout fails, the bot still holds, just silently. |
| Dismissing the order | Your character says "[name], you can stop manning the guns." |
| Other mods that change turret AI | May conflict if they patch `Turret.CrewAIOperate` or `Turret.TryLaunch`. Mods that override `operateweapons` do not conflict. |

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
- In-game test script: [TESTING.md](TESTING.md).
- Steam Workshop: page text, preview and publishing steps in [docs/workshop](docs/workshop/PUBLISHING.md).
- No game source is included in this repository, except the order icon (see the licence note below).

## Licence note

`HoldFire/holdfire_order.png` contains Barotrauma's own UI art (© FakeFish/Undertow Games) with an added hand image, and is not covered by this repository's MIT licence.
