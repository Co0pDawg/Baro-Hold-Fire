# Changelog

## 0.2.1 (Barotrauma 1.15.38.1)

- The Hold fire order now targets the same controllers as the vanilla Operate Weapons order: its `controllertags` is
  `periscope,nonswappableperiscope`, as in vanilla `Content/Orders.xml` of 1.15.38.1. The Home & Harbor Descendant
  gunnery station carries the `nonswappableperiscope` tag, so a turret controlled only from that station can now be
  given Hold fire.
- Built and checked against 1.15.38.1: the Lua tests pass on Lua 5.4 and MoonSharp, and the XML check reports 0
  failed. The `Turret.CrewAIOperate` and `Turret.TryLaunch` patch targets still resolve.
- The 1.15.38.1 hotfix stops bots operating turrets from seeing and aiming at enemies through walls. Callouts may
  therefore come a little later than before; this is the game's change, not the mod's.

## 0.2.0

First Workshop release: the Hold fire turret order, clock callouts, the Weapons free key, the Mod Settings page and
the Hold fire entry in the shortcut ring.
