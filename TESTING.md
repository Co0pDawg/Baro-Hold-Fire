# In-game test script

Agents can't launch the game, so these checks are done by a person. Mark each line **pass** or **fail** from your own run.

## Setup

1. Install the mod (README, "Install"). Enable **Lua For Barotrauma** and **Hold Fire**.
2. Use a copy of a campaign save, or a new single-player campaign, on the vanilla **Humpback**, with at least two bots who can man its guns (security officers are best). Gun 1 is the railgun under the middle of the hull; gun 2 is the coilgun on top of the hull (the Humpback also has a second coilgun low on the right).
3. Open the console with **F3**. Run `enablecheats` first: the cheat commands below (all but `cl_reloadlua`) need it, and it disables achievements for that save (hence the copy). Useful commands:
   - `godmode_mainsub`: keeps the sub from taking damage while you watch.
   - `spawn hammerhead near` or `spawn mudraptor near`: spawn a hostile at the outside waypoint closest to the camera.
   - `spawn crawler cursor`: spawn a crawler at the mouse cursor. Point the cursor outside the hull, directly below, above, left or right of the sub, to test a direction.
   - `flipx`: mirror the sub horizontally (single player only).
   - `cl_reloadlua`: reloads the Lua (after an update to the mod files).
4. Leave the sub still while testing directions.
5. **Each gun only aims at its own half.** On the Humpback, gun 1 (bottom railgun) covers the lower half (roughly 4 to 8 o'clock), and gun 2 (top coilgun) covers the upper half (roughly 10 to 2 o'clock). A bot only calls out targets its gun can aim at, so put every spawn inside the arc of the gun under test. Pure 3 and 9 o'clock sit at the edge of both arcs; don't use them.

## Checks

| # | AC | Do | Expect |
|---|---|---|---|
| 0 | Load | Start the round. Scroll through the console. | The line `[HoldFire] loaded: hold fire active (v0.1.0)`. No red lines mentioning `HoldFire`, `holdfire` or `operateweaponsholdfire`. |
| 1 | AC1 | Open the command menu on a bot, go to **Operate**. | **Operate Weapons (Hold fire)** appears next to Operate Weapons, with the new icon (the crosshair with a hand). Issuing it on a gun: your character says "[name], man the guns and hold fire!" and the bot answers with a normal acknowledgement ("Aye aye!" or similar). |
| 2 | AC2 | Bot A on Hold fire on gun 1. Point the cursor outside the hull, below the sub, and run `spawn hammerhead cursor`, then wait 60 s with it in range. | Bot A goes to the gun, the gun keeps turning towards the creature, and **no shot is fired**. No "Firing!" / "Fire in the hole!". If the gun was empty, bot A loads it. |
| 3 | AC3 | Bot A on Hold fire on gun 1. Move the cursor directly **below** the sub's centre, outside the hull: `spawn crawler cursor`. Repeat **below-right** and **below-left**, one at a time. Then give bot A Hold fire on gun 2 and repeat **above**, **above-right** and **above-left**. Then put bot A back on gun 1, `flipx`, and repeat **below-right**. Finally, with bot A on gun 1, spawn one crawler **above** the sub. | Gun 1: "Target, 6 o'clock!", then about 4-5 and 7-8. Gun 2: 12, then about 1-2 and 10-11. Give or take one hour. After the flip, the below-right target is still about 4-5 o'clock. The crawler above gun 1 gets **no** callout (out of its arc). |
| 4 | AC4 | Keep one creature circling for 2 minutes. | Callouts only while it is in the gun's arc. No more than one callout per 4 s. A new callout when the direction moves into a new hour (at most every 8 s). The same direction repeats about every 30 s. |
| 5 | AC5 | Keep a target in range below the sub (gun 1's arc) the whole time while switching. Give bot A the vanilla **Operate Weapons** on the same gun, then Hold fire again, then vanilla again. | Vanilla: fires within a few seconds. The firing line returns about 30 s after the switch. Hold fire: stops firing at once and calls out. Vanilla again: fires. |
| 6 | AC6 | Bot B on vanilla **Operate Weapons** on gun 2 while bot A holds on gun 1. Spawn one creature above the sub (gun 2's arc) and one below (gun 1's arc). Also man a gun yourself. | Bot B fires as usual. You can fire your gun normally. Gun 1 still holds. |
| 7 | AC7 | From the main menu, **Host server** with both mods enabled, start a round, issue both orders. | No crash. Write down whether hold fire works when hosting (not required). |
| 8 | Save | Save and quit with bot A on Hold fire, then load from the main menu. | Bot A still has the Hold fire order and does not fire. Any shot in the first moment after loading is a fail of AC2: note it (it's a known risk, since LuaCs starts its scripts just after the round appears). |
| 9 | Dismiss | Dismiss bot A from its Hold fire order. | Your character says "[name], you can stop manning the guns." |
| 10 | R7 | Disable **Lua For Barotrauma** (keep Hold Fire enabled), start a round, give bot A the Hold fire order. | The Hold fire order still appears, and the bot mans the gun and fires. |

Report the results in the PR, or to the orchestrator, as `# pass/fail note`.
