# Hold Fire: console messages

What the `[HoldFire]` lines in the console (F3) mean.

## Console messages

With the mod running, the console (F3) shows `[HoldFire] loaded: hold fire active (v0.2.1)` when a round starts, then `[HoldFire] weapons free key ready`. No line means the Lua part isn't running (check LuaCs). Errors print there too, at most once per 10 s per hook (per bot and gun for a failed switch).

- `[HoldFire] weapons free off: <reason>`: the key does nothing. The reason says why: its settings could not be read, a module did not load, or a hook could not be registered. Hold fire itself still works, unless the module that failed is holdfire_logic: then Hold fire is off too, and you also see `[HoldFire] could not load holdfire_logic, hold fire is off: <reason>`.
- `[HoldFire] shortcut ring not updated ...`: Hold fire could not be added to the shortcut ring, for some jobs (each named on a `[HoldFire] shortcut ring: job <id> not updated: <reason>` line) or for all. Everything else still works.
- `[HoldFire] shortcut ring: Hold fire not removed from job <id>: <reason>`: taking it out of the ring when LuaCs stopped failed. Restart the game before playing without the mod.
