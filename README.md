# Hold Fire - Turret Orders

A bot mans a turret, tracks targets and calls them out, but **does not fire**. It is made for the big guns (railgun, guided or nuclear shells), where you want to time the shot yourself.

<!-- screenshot: docs/images/hold-fire.png (in-game, added later) -->

## Get it

[Hold Fire - Turret Orders on the Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3852990659). Subscribe to it and to LuaCsForBarotrauma, then enable both under **Settings → Mods**.

Requirements:

- Barotrauma **1.15.38.1** (tested against this version's source).
- **LuaCsForBarotrauma** (Lua For Barotrauma, "LuaCs"), Workshop id 2559634234, enabled. Lua only; no C# scripting is needed, so "Enable CSharp" can stay off.
- Without LuaCs the new order still appears, and the bot just mans the gun and **fires normally**.

### Install

**From this repository:**

1. Copy (or link) the `HoldFire` folder into `<Barotrauma install>\LocalMods\HoldFire`.
2. In the main menu, go to **Settings → Mods**, enable **Hold Fire - Turret Orders**. LuaCsForBarotrauma must also be enabled.
3. Start or load a single-player campaign.

With the mod running, the console (F3) shows `[HoldFire] loaded: hold fire active (v0.2.3)` when a round starts. No line means the Lua part isn't running (check LuaCs). What the other `[HoldFire]` console lines mean is in [docs/console-messages.md](docs/console-messages.md).

## What it does

The mod adds no items, so there is nothing to buy or craft. It adds one crew order, one key, a settings page and one entry in the shortcut ring.

### The Hold fire order

**Operate Weapons (Hold fire)** sits in the **Operate** group of the command menu, next to the vanilla **Operate Weapons**. Its icon is a crosshair with a hand.

1. Give the order to a bot and pick a gun, as you would with Operate Weapons.
2. Your character says "[name], man the guns and hold fire!".
3. The bot goes to the gun, mans it, keeps it loaded and aims at targets.
4. It never fires.

- **To let it fire,** give the same bot the vanilla Operate Weapons order on that gun. To stop it again, give Hold fire. The latest order on that gun wins at once, even in a fight.
- **To dismiss it,** dismiss the order as usual. Your character says "[name], you can stop manning the guns."
- **To hand the gun to another bot,** give that bot Hold fire on it. A teammate who had Operate Weapons on the gun is dismissed from it.
- If a teammate has Hold fire on a gun, a bot that another mod sends there by itself (such as Kubek's AI Overhaul on Auto) holds fire too, even while the first bot is away. An Operate Weapons order you give to another bot still lets that bot fire. (An order you give to the character you control counts as that character's own, so after you switch away it holds too.)
- Other guns and your own shots are not affected.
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

Default **I**. Single player only. One press switches your gunners between **Hold fire** and **Operate Weapons**, on the guns they already have. These are real orders, so the crew list shows them and saves keep them.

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
- Before 0.2.3 the default was **X**, which is also the game's default key for selecting the previous character, so one press did both. If you never changed the key, updating moves you to **I**. If you set a key yourself, even X, it stays; change it on the settings page.
- The key does nothing while you type, while the game is paused, while a menu blocks input, or while you control no character.

### Settings

**Settings → Mod Settings → Hold Fire - Turret Orders**. Press **Apply** to use your changes. The settings are the same for every save.

| Setting | Default | What it does |
|---|---|---|
| Weapons free key | I | Any key or mouse button. The page's Reset button sets NumLock, not I. If the key is also bound in Controls, one press does both. |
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

## Testing status

- The Lua logic has offline tests run under MoonSharp, the Lua engine LuaCs uses (the changelog records them passing on Lua 5.4 and MoonSharp for 0.2.3).
- The in-game check list is [TESTING.md](TESTING.md); this repo records no results from running it.
- Multiplayer has not been tested: the Weapons free key does nothing in multiplayer, and hosting and dedicated servers are untested (see below).

## Compatibility and known issues

| | |
|---|---|
| Single-player campaign | Supported. |
| Weapons free key | Single player only; does nothing in multiplayer. |
| Hosting a multiplayer game | Should not crash: every hook does nothing on a multiplayer client. The game starts a separate server process, which runs the bot AI; with LuaCs and the mod enabled there, hold fire should work. When Hold fire takes a gun from another bot, clients may still show that bot's old order icon. **Untested.** |
| Dedicated servers | Untested. |
| Languages | English text only. Other languages show the order's English name. |
| Periscope right-click menu | Shows only the vanilla order. Use the command menu for Hold fire. |
| Loading a save from the main menu | Known risk, to be confirmed in testing: for the first moment after loading, before LuaCs starts, a Hold fire bot may fire. That would be a bug, not accepted behaviour. |
| Lua error in the hold-fire check | If the hold-fire check fails, the bot **can fire** like a vanilla gunner. The console shows a `[HoldFire] error` line, at most every 10 s. If only the callout fails, the bot still holds, just silently. |
| Dismissing the order | Your character says "[name], you can stop manning the guns." |
| Other mods that change turret AI | May conflict. A mod that only changes the vanilla Operate Weapons order does not. |

## For developers

The package layout, the test, lint and XML check commands and the Workshop publishing notes are in [docs/development.md](docs/development.md). How the order compares with vanilla is in [docs/changes-and-balance.md](docs/changes-and-balance.md). Run the tests with `lua tests/run_tests.lua` (or `pwsh -NoProfile -File tools/run_moonsharp.ps1` for MoonSharp) and lint with `luacheck --config tests/.luacheckrc HoldFire/Lua tests/run_tests.lua`. Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## Licence note

`HoldFire/holdfire_order.png` contains Barotrauma's own UI art (© FakeFish/Undertow Games) with an added hand image, and is not covered by this repository's MIT licence.

<sub>🤖 Generated with [Claude Code](https://claude.com/claude-code), built with [Orc-istration](https://github.com/Co0pDawg/Orc-istration) 🧌 in [Orca ADE](https://github.com/stablyai/orca) 🐋</sub>
