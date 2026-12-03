# Baro-Hold-Fire

A Barotrauma mod that lets you order a bot to man a turret, track targets and call them out, **without firing**. It's meant for the big guns (railgun, guided or nuclear shells) where you want to time the shot yourself.

## What it does

- Adds a new order, **Operate Weapons (Hold fire)**, in the Operate group of the command menu, next to the vanilla **Operate Weapons**. The vanilla order is "fire at will" and is unchanged.
- A bot on Hold fire goes to the gun, mans it, keeps it loaded and aims at targets as usual, but never fires.
- When the bot has a target it would have fired at (in range, aimed, with a clear line of fire), it calls it out by speech/chat: **"Target, 6 o'clock!"**
  - The clock is measured from the submarine's centre, screen-aligned: 12 = up, 3 = right, 6 = down, 9 = left. A flipped sub doesn't change it.
  - New target: a callout (at most one per 4 s). Same target, direction moved by at least 20° into a new hour: a new callout after 8 s. Same target, same hour: a reminder every 30 s.
- The vanilla "Firing!" line is muted for that bot while it holds.
- Give the same bot the vanilla Operate Weapons order on that gun and it fires normally again. Give it Hold fire again and it holds. Whichever order drives the gun decides.

## Requirements

- Barotrauma **1.15.34.1** (tested against this version's source).
- **Lua For Barotrauma (LuaCs)**, Workshop id 2559634234, enabled. Lua only; no C# scripting is needed, so "Enable CSharp" can stay off.
- Without LuaCs the new order still appears, and the bot just mans the gun and **fires normally**.

## Install

1. Copy (or link) the `HoldFire` folder into `<Barotrauma install>\LocalMods\HoldFire`.
2. In the main menu, go to **Settings → Mods**, enable **Hold Fire**. Lua For Barotrauma must also be enabled.
3. Start or load a single-player campaign.

To check that the Lua part is running, open the console (F3) and look for lines starting with `[HoldFire]`. Errors print there, at most once per 10 s per hook.

## Supported and not supported

| | |
|---|---|
| Single-player campaign | Supported. |
| Hosting a multiplayer game | Should not crash (all hooks do nothing on a multiplayer client). Hold fire only works where the bot AI runs, so the server must have the mod and LuaCs. **Untested.** |
| Dedicated servers | Untested. |
| Languages | English text only. Other languages show the order's English name. |
| Periscope right-click menu | Shows only the vanilla order. Use the command menu for Hold fire. |
| Loading a save from the main menu | LuaCs starts its scripts once the round is on screen, so for the first moment after loading, a Hold fire bot may behave as a normal gunner. |
| Lua error in the hold-fire check | If the check itself fails in game, the bot **fires** like a vanilla gunner and the console shows a `[HoldFire] error` line every 10 s. If only the callout fails, the bot still holds, just silently. |
| Dismissing the order | The bot says nothing when dismissed (the game has no dismissal line for this new order). |
| Other mods that change turret AI | May conflict if they patch `Turret.CrewAIOperate` or `Turret.TryLaunch`. Mods that override `operateweapons` do not conflict. |

## Development

- `HoldFire/` is the mod package. The Lua decision logic is in `HoldFire/Lua/HoldFire/holdfire_logic.lua` (pure Lua, no game calls), and the hooks are in `HoldFire/Lua/Autorun/holdfire.lua`.
- Tests: `lua tests/run_tests.lua` (Lua 5.1 or 5.4) runs the logic and the hooks against stubs. `pwsh tests/check_xml.ps1 -GameDir "<Barotrauma install>"` checks the order XML against the installed game.
- Coding standards: `STANDARDS.md`. Target Lua 5.2 semantics (MoonSharp).
- In-game test script: [TESTING.md](TESTING.md).
- No game source is included in this repository.
