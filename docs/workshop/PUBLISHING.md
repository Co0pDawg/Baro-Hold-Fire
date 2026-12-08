# Publishing to the Steam Workshop

The in-game steps for Barotrauma 1.15.34.1. One package, `Hold Fire - Turret Orders` (folder `HoldFire/`), no
add-ons. UI names in quotes are the game's English texts, cited as `EnglishVanilla.xml:<line>` (in
`<Barotrauma>/Content/Texts/English/`). Names marked *(Steam)* are Steam's own web pages, not game texts. Steps
that name no line number name a UI element only.

`<Barotrauma>/LocalMods/HoldFire` is a junction to this repo's `HoldFire/` folder, so the game reads and writes
the repo copy directly. Nothing is copied.

## Before you start

- [ ] The in-game test in [TESTING.md](../../TESTING.md) passes on the current commit. Don't upload before it
  does.
- [ ] The offline checks are green: `lua tests/run_tests.lua`, `pwsh -NoProfile -File tools/run_moonsharp.ps1`
  and `pwsh tests/check_xml.ps1 -GameDir "<Barotrauma>"`.
- [ ] The preview image is `docs/workshop/previews/preview.png`: 512x512, under 1 MB (the game refuses a larger
  file: `EnglishVanilla.xml:230`). `pwsh -NoProfile -File docs/workshop/make_preview.ps1` redraws it.
- [ ] `git status` is clean, so the filelist change in step 3 is the only one.

### Two things the publish button does to the filelist

- **The Title becomes the package name.** The Title box starts with the package name, and the published copy's
  filelist gets `name` = the Title (the installed copy takes its name from there: `Workshop.cs:472`, `495-501`).
  Leave the Title exactly as it is: `Hold Fire - Turret Orders`. Another Title renames the package, and then
  the Weapons free key cannot find its settings (`PACKAGE_NAME` in `HoldFire/Lua/Autorun/weaponsfree.lua`) and
  the Mod Settings page loses its texts (keyed by the encoded package name in `HoldFire/Texts/English.xml`).
- **The LocalMods filelist is rewritten.** After a publish the game saves the LocalMods filelist again with
  the new `steamworkshopid` (`PublishTab.cs:590-596`, written by `ModProject.cs:225-254`). Through the junction that is `HoldFire/filelist.xml` in
  this repo. The rewrite drops XML comments, reorders the attributes, sets `gameversion` to the running game
  and adds an `AccentColor` attribute. Step 3 keeps only `steamworkshopid`.

## 1. Publish as Hidden

1. Main menu: "Mods" (`settingstab.mods`, `EnglishVanilla.xml:177`).
2. The "Publish" tab (`workshopmenutab.publish`, `EnglishVanilla.xml:277`).
3. Under "Not published" (`EnglishVanilla.xml:285`), select **Hold Fire - Turret Orders**.

## 2. Fill in the form

| Field | Text key | Value |
|---|---|---|
| "Preview Image", "Browse..." | `EnglishVanilla.xml:205-206` | `docs/workshop/previews/preview.png` |
| "Title" | `EnglishVanilla.xml:201` | Leave it: `Hold Fire - Turret Orders` |
| "Description" | `EnglishVanilla.xml:202` | Paste all of `docs/workshop/hold-fire.bbcode` |
| "Mod version" | `EnglishVanilla.xml:283` | Check it reads `0.2.0`, the filelist's `modversion` |
| "Change note" | `EnglishVanilla.xml:211` | `First Workshop release (0.2.0).` |
| "Tags" | `EnglishVanilla.xml:203`, `9474-9475` | "Gameplay mechanics" and "QOL" |
| "Visibility" | `EnglishVanilla.xml:259`, `263` | "Hidden" |

Tags must come from the game's list: "Submarine", "Item", "Art", "Environment", "Monster", "Mission",
"Event set", "Total conversion", "Item assembly", "Language" (`EnglishVanilla.xml:239-248`), and
"Outpost", "Beacon station", "Wreck", "Ruin", "Weapons", "Equipment", "Medical", "Gameplay mechanics",
"QOL", "Client-side", "Server-side", "Outdated", "Game mode", "Library" (`EnglishVanilla.xml:9467-9480`).
"Gameplay mechanics" and "QOL" fit a new crew order best. Hosting is untested, so leave "Server-side" and
"Client-side" off.

Then press "Publish item" (`EnglishVanilla.xml:215`). On success the game says "... is now available in the
Steam Workshop!" (`EnglishVanilla.xml:227`). If the item needs the Workshop legal agreement, the game opens it
in the Steam overlay; accept it.

## 3. Commit the Workshop id

The game has written `steamworkshopid` into `HoldFire/filelist.xml` through the junction.

First check the branch: `git branch --show-current`. Never commit to `main`. If it says `main` (the publishing PR
is already merged), run `git switch -c Cooper.Davis/workshop-id`; the changed filelist comes with you. Push that
branch and open a draft PR for the commit below.

1. `git diff HoldFire/filelist.xml`. Note the new `steamworkshopid="..."` value.
2. `git checkout -- HoldFire/filelist.xml`, then add only `steamworkshopid="<value>"` at the end of the
   `<contentpackage>` element, by hand. Keep `name`, `altnames`, `modversion`, `gameversion` and `corepackage` as
   they were.
3. Check the value against the item: it must equal the `?id=` number in the Hidden item's Steam URL. A wrong id
   makes the next update fail or publish a second item.
4. `pwsh tests/check_xml.ps1 -GameDir "<Barotrauma>"`: 0 failed.
5. Commit the filelist on its own: `Record the Workshop id`.

## 4. The Steam page

On the item's Steam page *(Steam)*:

1. "Add/Remove Required Items": add **LuaCsForBarotrauma** (Workshop id 2559634234). It is the only required
   item.
2. Check that the description shows `docs/workshop/hold-fire.bbcode` as pasted. If the in-game box cut or
   changed it, edit the description on the page and paste the file again.

## 5. Subscribe test

1. "Mods", then "Installed mods" (`EnglishVanilla.xml:275`). Disable the LocalMods copy of Hold Fire - Turret Orders.
2. On the Hidden item's Steam page, check that it shows **Subscribed**; subscribe if not (the owner can see Hidden
   items). The game installs a copy right after publishing even without a subscription, so a listed copy alone
   doesn't prove the subscription works. Then enable the Workshop copy, with LuaCsForBarotrauma.
3. Start a round and open the console (F3). Check the lines `[HoldFire] loaded: hold fire active (v0.2.0)` and
   `[HoldFire] weapons free key ready`, that the Hold fire order is in the command menu, and that
   "Settings", "Mod Settings" has the Hold Fire - Turret Orders page with readable names.
4. In "Mod Settings", turn Chorus off, press Apply, restart the game and check that it is still off. Then turn it
   back on. No settings file had been saved under the new package name when these steps were written.
5. Disable the Workshop copy and enable the LocalMods copy again for development.

## 6. Switch to Public

Set the item's visibility to Public on its Steam page *(Steam)*. Don't use the game's "Update" button for this: it
re-publishes the working tree, pre-fills "Mod version" with 0.2.1 (`PublishTab.cs:250-254`) and rewrites the filelist
(`PublishTab.cs:590-596`).

## 7. Mod Support Bot

Give Mod Support Bot the Workshop link.

## Updating later

1. Bump `modversion` in `HoldFire/filelist.xml` and `VERSION` in `HoldFire/Lua/Autorun/holdfire.lua` (the
   version in the load line) to the same number, and update the tests and docs that quote the load line.
   Commit the bump on a branch (never `main`) before publishing: step 4 below resets the filelist with `git checkout`, which would otherwise
   throw away an uncommitted `modversion` bump.
2. Check that `HoldFire/filelist.xml` still has the `steamworkshopid` from step 3. Without it the game publishes
   a new Workshop item instead of updating this one.
3. Do the in-game test, then: "Mods", "Publish" tab, select the item under "Published". Check "Mod version".
   Write a short "Change note" and press "Update" (`EnglishVanilla.xml:314`).
4. The game rewrites the filelist again: `git checkout -- HoldFire/filelist.xml` and rerun check_xml.
