# Baro-Hold-Fire

**Hold Fire - Turret Orders** is a Barotrauma mod. A bot mans a turret, tracks targets and calls them out, but **does not fire**. It is made for the big guns (railgun, guided or nuclear shells), where you want to time the shot yourself.

[Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3852990659) · [How it works](#how-it-works) · [Changes and balance](#changes-and-balance) · [Changelog](CHANGELOG.md)

## Requirements

- Barotrauma **1.15.38.1** (tested against this version's source).
- **LuaCsForBarotrauma** (Lua For Barotrauma, "LuaCs"), Workshop id 2559634234, enabled. Lua only; no C# scripting is needed, so "Enable CSharp" can stay off.
- Without LuaCs the new order still appears, and the bot just mans the gun and **fires normally**.

## Install

**From the Steam Workshop:** subscribe to [Hold Fire - Turret Orders](https://steamcommunity.com/sharedfiles/filedetails/?id=3852990659) and to LuaCsForBarotrauma, then enable both under **Settings → Mods**.

**From this repository:**

1. Copy (or link) the `HoldFire` folder into `<Barotrauma install>\LocalMods\HoldFire`.
2. In the main menu, go to **Settings → Mods**, enable **Hold Fire - Turret Orders**. LuaCsForBarotrauma must also be enabled.
3. Start or load a single-player campaign.

With the mod running, the console (F3) shows `[HoldFire] loaded: hold fire active (v0.2.1)` when a round starts, then `[HoldFire] weapons free key ready`. No line means the Lua part isn't running (check LuaCs). Errors print there too, at most once per 10 s per hook (per bot and gun for a failed switch).

- `[HoldFire] weapons free off: <reason>`: the key does nothing. The reason says why: its settings could not be read, a module did not load, or a hook could not be registered. Hold fire itself still works, unless the module that failed is holdfire_logic: then Hold fire is off too, and you also see `[HoldFire] could not load holdfire_logic, hold fire is off: <reason>`.
- `[HoldFire] shortcut ring not updated ...`: Hold fire could not be added to the shortcut ring, for some jobs (each named on a `[HoldFire] shortcut ring: job <id> not updated: <reason>` line) or for all. Everything else still works.
- `[HoldFire] shortcut ring: Hold fire not removed from job <id>: <reason>`: taking it out of the ring when LuaCs stopped failed. Restart the game before playing without the mod.

## How it works

The mod adds no items, so there is nothing to buy or craft. It adds one crew order, one key, a settings page and one entry in the shortcut ring.

### The Hold fire order

**Operate Weapons (Hold fire)** sits in the **Operate** group of the command menu, next to the vanilla **Operate Weapons**. Its icon is a crosshair with a hand.

1. Give the order to a bot and pick a gun, as you would with Operate Weapons.
2. Your character says "[name], man the guns and hold fire!".
3. The bot goes to the gun, mans it, keeps it loaded and aims at targets.
4. It never fires.

- **To let it fire,** give the same bot the vanilla Operate Weapons order on that gun. To stop it again, give Hold fire. The latest order on that gun wins at once, even in a fight.
- **To dismiss it,** dismiss the order as usual. Your character says "[name], you can stop manning the guns."
- Other bots, other guns and your own shots are not affected.
- The bot does not say "Firing!" or "Fire in the hole!" while it holds. Those lines stay muted for about 30 s after it goes back to firing.

### Target callouts

A holding bot calls out a target when it would have fired: the target is in range, the gun is aimed and the line of fire is clear. It says, for example, **"Target, 6 o'clock!"**.

The clock is measured from the centre of your submarine, as you see it on screen. 12 is up, 3 is right, 6 is down and 9 is left. Flipping the sub does not change this.

| When | The bot speaks |
|---|---|
| A new target | At once, but never less than 4 s after its last callout |
| The same target moved at least 20° into a new hour | At least 8 s after its last callout |
| The same target in the same hour | A reminder every 30 s |

A bot that cannot speak does not call out. It still holds fire.

### The Weapons free key

Default **X**. Single player only. One press switches your gunners between **Hold fire** and **Operate Weapons**, on the guns they already have. These are real orders, so the crew list shows them and saves keep them.

A **gunner** is a living bot on your team with either of those two orders.

| The press is | When | What happens |
|---|---|---|
| **Weapons free** | At least one gunner on a non-exempt gun is on Hold fire | Those gunners get Operate Weapons |
| **Hold fire** | No gunner on a non-exempt gun is on Hold fire | Gunners on non-exempt guns go to Hold fire (see **Second press switches** below) |

- Your character says **"Weapons free!"** or **"All guns, hold fire!"**. If nothing changes, nothing is said.
- With **Chorus** on, each switched bot answers 0.5 to 2.5 s after the one before it. It says "Firing!" or "Fire in the hole!" for Weapons free, and "Aye aye!", "Aye!", "Got it!", "Sure thing!" or "Copy that." for Hold fire.
- The press is decided by the orders as they are now, not by counting presses. If you put one gun on Hold fire by hand, the next press frees it. Make a gun exempt if the key must never touch it.
- A gun order still switches when another order is above it, for example Hold fire under Fix leaks. The order on top stays on top. A bot with no gun order is left alone.
- A bot with Hold fire on one gun and Operate Weapons on another switches only the higher of the two. The game then drops its order on the other gun, because a bot can hold only one order of each kind.
- If another bot already has the new order on that gun, the game takes it from that bot, as it does in the command menu.
- The key does nothing while you type, while the game is paused, while a menu blocks input, or while you control no character.

### Settings

**Settings → Mod Settings → Hold Fire - Turret Orders**. Press **Apply** to use your changes. The settings are the same for every save.

| Setting | Default | What it does |
|---|---|---|
| Weapons free key | X | Any key or mouse button. The page's Reset button sets NumLock, not X. If X is also bound in Controls, one press does both. |
| Chorus | On | Switched bots answer out loud. Off: they switch silently. |
| Second press switches | Every gunner on a non-exempt gun | What a Hold fire press switches. See below. |
| Exempt guns (vanilla): Chaingun, Coilgun, Double Coilgun, Flak Cannon, Pulse Laser, Railgun | Off | The key never changes a gunner on a ticked gun. |
| Exempt guns (Home & Harbor): Sarissa Cutting Laser, Torpedo Tube (launcher and linked tube, two boxes), Swarm Torpedo Launcher, Thales Arc Cannon | Off | The same. Harmless without the DLC. |
| Other guns (item identifiers) | Empty | Exempt a modded gun. Type its item identifier. Separate several with commas. Case and spaces do not matter. |

**Second press switches** has two choices:

- **Every gunner on a non-exempt gun** also includes gunners you set by hand.
- **Only bots the key switched** switches back only what earlier Weapons free presses switched. This list is cleared when the round ends and when Lua reloads. After that, a Hold fire press does nothing until your next Weapons free press.

### The shortcut ring

Select a bot whose job suggests Operate Weapons, such as a Security Officer. **Hold fire** appears right after Operate Weapons.

The ring shows 4 suggestions. Urgent ones come first (reactor, steering, intruders, leaks, repairs, fires), so Hold fire shows only when there is room. A fifth suggestion, such as Dismiss, can drop off.

<sub>Source: `HoldFire/Orders.xml`, `HoldFire/Texts/English.xml`, `HoldFire/Config/Settings.xml`, `HoldFire/Lua/`, and the game's English texts (1.15.38.1).</sub>

## Changes and balance

The mod changes **no item stats, prices or recipes**, and replaces nothing in the game. The vanilla Operate Weapons order stays as it is.

### Hold fire order compared with vanilla Operate Weapons

| | Vanilla Operate Weapons | Hold fire | Why |
|---|---|---|---|
| Fires the gun | Yes | No | You choose when to shoot. |
| Mans, loads and aims the gun | Yes | Yes, the same | The gun is ready when you want it. |
| "Firing!" / "Fire in the hole!" | Said | Muted | Nothing is being fired. |
| Clock callout of the target | Not part of the order | Yes | You learn where the target is without watching the gun. |
| Menu group | Operate | Operate | Easy to find. |
| Suggested job | Security Officer | Security Officer | Same as vanilla. |
| Skill used | Weapons | Weapons | Same as vanilla. |
| Controls the bot can use | Periscope, including the Home & Harbor gunnery station | The same | Works on the same guns. |
| Order priority value | 10 | 10 | Same as vanilla. |
| Behaviour at outposts | Vanilla rule | The same rule | Same as vanilla. |
| Icon | Crosshair | Crosshair with a hand | Tells the two apart. |

### Added controls

| | Vanilla | With this mod | Why |
|---|---|---|---|
| One key to switch all gunners | None | Weapons free key (X) | Open fire, or stop, in one press. |
| Shortcut ring for a Security Officer | Operate Weapons | Operate Weapons, then Hold fire (when there is room) | Give the order without opening the menu. |

<sub>Source: `HoldFire/Orders.xml` and the game's `Content/Orders.xml` (1.15.38.1).</sub>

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
| Other mods that change turret AI | May conflict. A mod that only changes the vanilla Operate Weapons order does not. |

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
