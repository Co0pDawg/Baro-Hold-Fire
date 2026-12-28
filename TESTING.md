# In-game test script

Agents can't launch the game, so these checks are done by a person. Mark each line **pass** or **fail** from your own run.

## Setup

1. Install the mod (README, "Install"). Enable **LuaCsForBarotrauma** and **Hold Fire - Turret Orders**.
2. Use a copy of a campaign save, or a new single-player campaign, on the vanilla **Humpback**, with at least three bots who can man its guns (security officers are best; rows 16 and 20 need the third). Gun 1 is the railgun under the middle of the hull; gun 2 is the coilgun on top of the hull (the Humpback also has a second coilgun low on the right).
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
| 0 | Load | Start the round. Scroll through the console. | The line `[HoldFire] loaded: hold fire active (v0.2.3)`, then `[HoldFire] weapons free key ready`. No `weapons free off` or `shortcut ring not updated` line. No red lines mentioning `HoldFire`, `holdfire` or `operateweaponsholdfire`. |
| 1 | AC1 | Open the command menu on a bot, go to **Operate**. | **Operate Weapons (Hold fire)** appears next to Operate Weapons, with the new icon (the crosshair with a hand). Issuing it on a gun: your character says "[name], man the guns and hold fire!" and the bot answers with a normal acknowledgement ("Aye aye!" or similar). |
| 2 | AC2 | Bot A on Hold fire on gun 1. Point the cursor outside the hull, below the sub, and run `spawn hammerhead cursor`, then wait 60 s with it in range. | Bot A goes to the gun, the gun keeps turning towards the creature, and **no shot is fired**. No "Firing!" / "Fire in the hole!". If the gun was empty, bot A loads it. |
| 3 | AC3 | Bot A on Hold fire on gun 1. Move the cursor directly **below** the sub's centre, outside the hull: `spawn crawler cursor`. Repeat **below-right** and **below-left**, one at a time. Then give bot A Hold fire on gun 2 and repeat **above**, **above-right** and **above-left**. Then put bot A back on gun 1, `flipx`, and repeat **below-right**. Finally, with bot A on gun 1, spawn one crawler **above** the sub. | Gun 1: "Target, 6 o'clock!", then about 4-5 and 7-8. Gun 2: 12, then about 1-2 and 10-11. Give or take one hour. After the flip, the below-right target is still about 4-5 o'clock. The crawler above gun 1 gets **no** callout (out of its arc). |
| 4 | AC4 | Keep one creature circling for 2 minutes. | Callouts only while it is in the gun's arc. No more than one callout per 4 s. A new callout when the direction moves into a new hour (at most every 8 s). The same direction repeats about every 30 s. |
| 5 | AC5 | Keep a target in range below the sub (gun 1's arc) the whole time while switching. Give bot A the vanilla **Operate Weapons** on the same gun, then Hold fire again, then vanilla again. | Vanilla: fires within a few seconds. The firing line returns about 30 s after the switch. Hold fire: stops firing at once and calls out. Vanilla again: fires. |
| 6 | AC6 | Bot B on vanilla **Operate Weapons** on gun 2 while bot A holds on gun 1. Spawn one creature above the sub (gun 2's arc) and one below (gun 1's arc). Also man a gun yourself. | Bot B fires as usual. You can fire your gun normally. Gun 1 still holds. |
| 7 | AC7 | From the main menu, **Host server** with both mods enabled, start a round, issue both orders. | No crash. Write down whether hold fire works when hosting (not required). |
| 8 | Save | Save and quit with bot A on Hold fire, then load from the main menu. | Bot A still has the Hold fire order and does not fire. Any shot in the first moment after loading is a fail of AC2: note it (it's a known risk, since LuaCs starts its scripts just after the round appears). |
| 9 | Dismiss | Dismiss bot A from its Hold fire order. | Your character says "[name], you can stop manning the guns." |
| 10 | R7 | Disable **LuaCsForBarotrauma** (keep Hold Fire - Turret Orders enabled), start a round, give bot A the Hold fire order. | The Hold fire order still appears, and the bot mans the gun and fires. |

### Weapons free key (v2)

Setup for rows 11-28: bot A on gun 1 (railgun), bot B on gun 2 (top coilgun). Start each row from the default settings unless it says otherwise; after changing a setting, press **Apply**. Watch the crew list icons and the chat for each press.

| # | AC | Do | Expect |
|---|---|---|---|
| 11 | v2 AC1 | **Settings → Mod Settings → Hold Fire - Turret Orders**. | A Hold Fire - Turret Orders page, rows sorted by group, then name. Group "Weapons free" first: Chorus (ticked), Second press switches (Every gunner on a non-exempt gun; the dropdown also offers Only bots the key switched), Weapons free key (I). Then group "Weapons free: exempt guns", all unticked or empty: Chaingun, Coilgun, Double Coilgun, Flak Cannon, Other guns (item identifiers) (text box), Pulse Laser, Railgun, Sarissa Cutting Laser (Home & Harbor), Swarm Torpedo Launcher (Home & Harbor), Thales Arc Cannon (Home & Harbor), Torpedo Tube, launcher (Home & Harbor), Torpedo Tube, linked tube (Home & Harbor). No raw key names such as `Hold_x0020_Fire...`. |
| 12 | v2 AC2, AC3 | A and B on Hold fire. Press **I**. Then press **I** again. | First press: both switch to vanilla Operate Weapons on the same guns (crew list icons change), your character says "Weapons free!", and they fire at targets. Second press: both back on Hold fire, "All guns, hold fire!", no shots. Any other orders the bots had are still there, in the same order. |
| 13 | v2 AC4 | Tick **Railgun**. A and B on Hold fire. Press **I** twice. | First press: only B switches; A keeps Hold fire on the railgun and does not fire. Second press: B back on Hold fire; A unchanged. |
| 14 | v2 AC4 | Untick Railgun; in **Other guns** type ` RailGun , somemodgun`. Repeat row 13. | Same as row 13. |
| 15 | v2 AC5 | Chorus ticked: A and B on Hold fire, press **I**, then **I** again. Untick Chorus and repeat. | Chorus on: after your line, each switched bot says one line ("Firing!" / "Fire in the hole!" on Weapons free; "Aye aye!", "Got it!" or similar on Hold fire), not at the same moment. Chorus off: only your line; the bots switch silently. |
| 16 | v2 AC3 | Set **Second press switches** to **Only bots the key switched**. A and B on Hold fire; press **I**. Give a third bot C the vanilla Operate Weapons on another gun by hand. Press **I**. | First press: A and B freed. Second press: A and B back on Hold fire; C keeps the vanilla order. Then press **I** once more (A and B freed again), end the round (dock), start the next one and press **I**: nothing changes and nothing is said, because the list resets each round. |
| 17 | Guard | Open the chat (**T**), type a message containing `i`, send it. Also press **I** with the pause menu open. | Typing and the pause menu never switch orders and never make your character speak. |
| 18 | v2 AC6 | With no situation suggestion active (no reactor to power up, nobody to steer, no reported intruders, leaks, broken devices or fires), select a security officer bot (crew list command button or middle-click). | The shortcut ring shows **Operate Weapons (Hold fire)** right after Operate Weapons. Note what dropped off, if anything (allowed). Picking it gives the Hold fire order as in row 1. |
| 19 | v2 AC7 | Rows 0-10 again with v0.2.3. Then **Host server** and press **I** in a round. | Rows 0-10 still pass. When hosting, **I** does nothing and nothing crashes. |
| 20 | Other bot | B on Hold fire on gun 2. Give a third bot C the vanilla Operate Weapons on gun 2 too, by hand. Press **I**. | B gets vanilla Operate Weapons on gun 2, and the game takes C's Operate Weapons order on gun 2 away (C's crew list icon changes; C says nothing). Any other orders C had stay. |
| 21 | Idle order | Give A Hold fire on gun 1, then **Fix leaks**, so Fix leaks is above Hold fire. With no leaks, A stays at gun 1. Press **I**, then **I** again. | First press: A's Hold fire becomes Operate Weapons on gun 1 (icon changes), Fix leaks stays first, "Weapons free!", and A fires at targets. Second press: A back on Hold fire under Fix leaks, no shots. |
| 22 | Save | A and B on Hold fire. Press **I** (both on vanilla). Save and quit, then load the save. Then press **I**, save and quit, and load again. | After the first load, A and B still have vanilla Operate Weapons on the same guns (crew list icons), with their other orders in the same order. After the second load, both are on Hold fire and do not fire. |
| 23 | Two guns | Give A Hold fire on gun 2 (coilgun), then vanilla Operate Weapons on gun 1 (railgun), so the railgun order is on top. Tick **Exempt: Railgun** (A is the only gunner) and press **I**. Untick it and press **I** again. | Ticked: A is left alone (still both orders, still at the railgun). Unticked, with A the only gunner: the press is a Hold fire press; A gets Hold fire on the railgun, and the game drops A's Hold fire order on the coilgun (one order of each kind per bot). |
| 24 | Hand over | If Kubek's AI Overhaul is enabled, turn KAIO's **Operate weapons automatically** off. Give C vanilla **Operate Weapons** on gun 1 and let it fire at a target. Then give A **Hold fire** on gun 1. | C's Operate Weapons icon for gun 1 goes away at once and C stops firing; C's other orders stay. A goes to the gun and holds. (With that setting on, KAIO may send C back to the gun; C must still not fire.) |
| 25 | KAIO Auto | With Kubek's AI Overhaul enabled and its **Operate weapons automatically** on: A on Hold fire on gun 1. Move A away from the gun (for example give A a **Follow** order above Hold fire) with an enemy in range, so Auto sends another bot to gun 1. | The second bot may man and aim the gun, but never fires. Give that bot vanilla Operate Weapons yourself: it fires. |
| 26 | Load, two bots | KAIO's **Operate weapons automatically** off, if enabled. A on Hold fire on gun 1, then give C vanilla Operate Weapons on gun 1. Save and quit, load. | Both bots still have their orders. |
| 27 | No double action | Reset the game's **Controls** to their defaults, or check that **Select previous character** is X. A on Hold fire. Press **I**, then press **X**. | **I**: A switches to Operate Weapons and you still control the same character. **X**: you switch to the previous character; no order changes and nobody says "Weapons free!" or "All guns, hold fire!". |
| 28 | Chosen key kept | In Mod Settings set the Weapons free key to X, press **Apply**, quit the game and start it again. Then set it back to I and press **Apply**. | After the restart the page still shows X, and X switches the gunners. After setting it back, I does. |

Report the results in the PR, or to the orchestrator, as `# pass/fail note`.
