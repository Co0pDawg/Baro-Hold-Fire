# In-game test script

Agents can't launch the game, so these checks are done by a person. Mark each line **pass** or **fail** from your own run.

## Setup

1. Install the mod (README, "Install"). Enable **Lua For Barotrauma** and **Hold Fire**.
2. Use a copy of a campaign save, or a new single-player campaign, on a sub with at least two turrets and at least two bots who can man them (security officers are best). A railgun or coilgun is fine.
3. Open the console with **F3**. Useful commands:
   - `spawn hammerhead outside` or `spawn mudraptor outside`: spawn a hostile near the sub.
   - `spawn crawler cursor`: spawn a crawler at the mouse cursor. Point the cursor outside the hull, directly below, above, left or right of the sub, to test a direction.
   - `godmode`: keeps the sub from taking damage while you watch.
   - `cl_reloadlua`: reloads the Lua (after an update to the mod files).
4. Leave the sub still while testing directions.

## Checks

| # | AC | Do | Expect |
|---|---|---|---|
| 0 | Load | Start the round. Scroll through the console. | No red lines mentioning `HoldFire`, `holdfire` or `operateweaponsholdfire`. |
| 1 | AC1 | Open the command menu on a bot, go to **Operate**. | **Operate Weapons (Hold fire)** appears next to Operate Weapons. Issuing it on a gun shows "[name], man the guns and hold fire!" and the bot answers "Manning the guns, holding fire!". |
| 2 | AC2 | Bot A on Hold fire on gun 1. `spawn hammerhead outside`, then wait 60 s with it in range. | Bot A goes to the gun, the gun keeps turning towards the creature, and **no shot is fired**. No "Firing!" line. If the gun was empty, bot A loads it. |
| 3 | AC3 | Move the cursor directly **below** the sub's centre, outside the hull: `spawn crawler cursor`. Repeat **above**, **right** and **left**, one at a time. | Bot A says "Target, 6 o'clock!", then 12, 3 and 9 for the others, give or take one hour. It only calls out targets the gun can aim at; a target out of the gun's arc stays quiet. |
| 4 | AC4 | Keep one creature circling for 2 minutes. | No more than one callout per 4 s. A new callout when the direction moves into a new hour (at most every 8 s). The same direction repeats about every 30 s. |
| 5 | AC5 | Give bot A the vanilla **Operate Weapons** on the same gun, then Hold fire again, then vanilla again. | Vanilla: fires within a few seconds (and says "Firing!" again within 30 s). Hold fire: stops firing and calls out. Vanilla again: fires. |
| 6 | AC6 | Bot B on vanilla **Operate Weapons** on gun 2 while bot A holds on gun 1. Also man a gun yourself. | Bot B fires as usual. You can fire your gun normally. Gun 1 still holds. |
| 7 | AC7 | From the main menu, **Host server** with both mods enabled, start a round, issue both orders. | No crash. Write down whether hold fire works when hosting (not required). |
| 8 | Save | Save and quit with bot A on Hold fire, then load from the main menu. | Bot A still has the Hold fire order. It may fire in the first moment after loading; note if it does. |

Report the results in the PR, or to the orchestrator, as `# pass/fail note`.
