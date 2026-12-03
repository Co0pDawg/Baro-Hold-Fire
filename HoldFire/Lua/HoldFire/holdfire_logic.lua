-- Hold Fire: pure logic (no game globals), so the tests can load it on plain Lua.
-- Loaded in game with require("HoldFire.holdfire_logic") from Lua/Autorun/holdfire.lua.

local logic = {}

local TWO_PI = 2 * math.pi
-- Lua 5.1/5.2 (and MoonSharp) have math.atan2; 5.3+ only has the two-argument math.atan.
local atan2 = math.atan2 or math.atan

logic.MIN_INTERVAL = 4          -- never speak more than once per 4 s per bot; also rule (a): new target
logic.MOVE_INTERVAL = 8         -- rule (b): same target, hour really changed
logic.MOVE_ANGLE = math.rad(20) -- rule (b): minimum angle moved since the last callout
logic.REMINDER_INTERVAL = 30    -- rule (c): same target and hour
logic.LEVEL_GRID = 500          -- world units per grid cell for level targets with no entity
logic.DEFAULT_TEMPLATE = "Target, [dir] o'clock!"

-- Screen-aligned clock angle of (dx, dy): 0 = up (12 o'clock), growing clockwise, in [0, 2*pi).
function logic.clock_angle(dx, dy)
    return atan2(dx, dy) % TWO_PI
end

function logic.hour_from_angle(angle)
    local hour = math.floor(angle / TWO_PI * 12 + 0.5)
    if hour == 0 then
        hour = 12
    end
    return hour
end

-- Clock hour 1..12 of a target at (dx, dy) from the origin: 12 = up, 3 = right, 6 = down.
function logic.clock_hour(dx, dy)
    return logic.hour_from_angle(logic.clock_angle(dx, dy))
end

-- World position of a character's cursor. The turret AI stores its aim point as
-- CursorPosition = target - character.Submarine.Position when the character is in a sub.
-- sub_x, sub_y: that Submarine.Position, or nil when the character has no submarine.
function logic.cursor_to_world(cursor_x, cursor_y, sub_x, sub_y)
    if sub_x == nil or sub_y == nil then
        return cursor_x, cursor_y
    end
    return cursor_x + sub_x, cursor_y + sub_y
end

-- World point to take the bearing from: the target entity's own position when known, else the turret's aim point.
-- The aim point leads a moving target (Turret.cs:1773), so it is only the fallback, for level targets with no entity.
function logic.bearing_point(target_x, target_y, aim_x, aim_y)
    if target_x ~= nil and target_y ~= nil then
        return target_x, target_y
    end
    return aim_x, aim_y
end

-- Identity of a level target (ice spire, wall point) that has no entity: its world aim point on a coarse grid,
-- so a different spire gets rule (a) and one held steady gets only reminders.
function logic.level_target_key(x, y)
    return "wall:" .. math.floor(x / logic.LEVEL_GRID) .. ":" .. math.floor(y / logic.LEVEL_GRID)
end

-- Smallest absolute difference between two angles, in [0, pi].
function logic.angle_distance(a, b)
    local d = math.abs(a - b) % TWO_PI
    if d > math.pi then
        d = TWO_PI - d
    end
    return d
end

-- Decide whether a bot calls out its target now.
-- prev: nil, or the last callout { target_id, hour, angle, time }.
-- Returns the hour to say and the rule that fired ("new", "moved" or "reminder"), or nil.
function logic.decide(prev, now, target_id, angle)
    local hour = logic.hour_from_angle(angle)
    if prev == nil then
        return hour, "new"
    end
    local elapsed = now - prev.time
    if elapsed < logic.MIN_INTERVAL then
        return nil
    end
    if target_id ~= prev.target_id then
        return hour, "new"
    end
    -- A boundary crossing under 20 degrees is jitter, not a new hour.
    local moved = logic.angle_distance(angle, prev.angle) >= logic.MOVE_ANGLE
    if moved and hour ~= prev.hour then
        if elapsed >= logic.MOVE_INTERVAL then
            return hour, "moved"
        end
        return nil
    end
    if elapsed >= logic.REMINDER_INTERVAL then
        -- Repeat the hour last said, so jitter never makes the reminder alternate.
        return prev.hour, "reminder"
    end
    return nil
end

-- Decide one callout step for a bot from states (keyed by bot id), without changing states.
-- Returns the hour to say, the angle and the rule, or nil to stay quiet. Call logic.record once it was said.
function logic.step(states, bot_id, now, target_id, dx, dy)
    local angle = logic.clock_angle(dx, dy)
    local hour, rule = logic.decide(states[bot_id], now, target_id, angle)
    if hour == nil then
        return nil
    end
    return hour, angle, rule
end

-- Record a callout that was said, with the values logic.step returned.
function logic.record(states, bot_id, now, target_id, hour, angle, rule)
    local prev = states[bot_id]
    if rule == "reminder" and prev ~= nil then
        prev.time = now
    else
        states[bot_id] = {
            target_id = target_id,
            hour = hour,
            angle = angle,
            time = now,
        }
    end
end

-- Fill [dir] in the callout text; falls back to the English text when the template is missing or broken.
function logic.callout_text(template, hour)
    if type(template) ~= "string" or not string.find(template, "[dir]", 1, true) then
        template = logic.DEFAULT_TEMPLATE
    end
    local text = string.gsub(template, "%[dir%]", string.format("%d", hour))
    return text
end

-- Rate limit for error lines: true at most once per interval per key.
function logic.is_report_due(last_times, key, now, interval)
    local last = last_times[key]
    if last ~= nil and now - last < interval then
        return false
    end
    last_times[key] = now
    return true
end

return logic
