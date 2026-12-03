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

## Requirements

- Barotrauma **1.15.34.1** (tested against this version's source).
- **Lua For Barotrauma (LuaCs)**, Workshop id 2559634234, enabled. Lua only; no C# scripting is needed, so "Enable CSharp" can stay off.
- Without LuaCs the new order still appears, and the bot just mans the gun and **fires normally**.

## Install

1. Copy (or link) the `HoldFire` folder into `<Barotrauma install>\LocalMods\HoldFire`.
2. In the main menu, go to **Settings → Mods**, enable **Hold Fire**. Lua For Barotrauma must also be enabled.
3. Start or load a single-player campaign.

With the mod running, the console (F3) shows `[HoldFire] loaded: hold fire active (v0.1.0)` when a round starts. No line means the Lua part isn't running (check LuaCs). Errors print there too, at most once per 10 s per hook.

## Supported and not supported

| | |
|---|---|
| Single-player campaign | Supported. |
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
- Tests: `lua tests/run_tests.lua` runs the logic and the hooks against stubs; Lua 5.1 and 5.4 both run the suite. `pwsh tests/check_xml.ps1 -GameDir "<Barotrauma install>"` checks the order XML against the installed game.
- Coding standards: `STANDARDS.md`. Target Lua 5.2 semantics (MoonSharp).
- In-game test script: [TESTING.md](TESTING.md).
- No game source is included in this repository, except the order icon (see the licence note below).

## Licence note

`HoldFire/holdfire_order.png` contains Barotrauma's own UI art (© FakeFish/Undertow Games) with an added hand image, and is not covered by this repository's MIT licence.
