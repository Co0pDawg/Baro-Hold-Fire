-- Unit tests for the Hold Fire mod, run on a plain Lua interpreter from the repo root:
--   lua tests/run_tests.lua
-- Part 1 tests the pure logic. Part 2 loads the real Autorun hooks file against stub game globals.

local script_dir = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local mod_lua_dir = script_dir .. "/../HoldFire/Lua"
package.path = mod_lua_dir .. "/?.lua;" .. package.path

local passed, failed = 0, 0

local function check(name, condition, detail)
    if condition then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. name .. (detail and (": " .. detail) or ""))
    end
end

local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end

local function global_names()
    local names = {}
    for key in pairs(_G) do
        names[key] = true
    end
    return names
end

local function new_globals(before)
    local added = {}
    for key in pairs(_G) do
        if not before[key] then
            added[#added + 1] = tostring(key)
        end
    end
    table.sort(added)
    return table.concat(added, ",")
end

-- Part 1: pure logic --------------------------------------------------------------------------

local globals_before_logic = global_names()
local logic = require("HoldFire.holdfire_logic")
eq("logic module leaks no globals", new_globals(globals_before_logic), "")

local function dir(degrees)
    local r = math.rad(degrees)
    return math.sin(r), math.cos(r)
end

local function hour_at(degrees)
    local dx, dy = dir(degrees)
    return logic.clock_hour(dx, dy)
end

eq("0 deg (up) is 12", logic.clock_hour(0, 100), 12)
eq("90 deg (right) is 3", logic.clock_hour(100, 0), 3)
eq("180 deg (down) is 6", logic.clock_hour(0, -100), 6)
eq("270 deg (left) is 9", logic.clock_hour(-100, 0), 9)
eq("60 deg is 2", hour_at(60), 2)
eq("210 deg is 7", hour_at(210), 7)
-- 12.5 boundary is 15 deg, 11.5 boundary is 345 deg (exact midpoints are avoided on purpose).
eq("14.9 deg rounds to 12", hour_at(14.9), 12)
eq("15.1 deg rounds to 1", hour_at(15.1), 1)
eq("344.9 deg rounds to 11", hour_at(344.9), 11)
eq("345.1 deg rounds to 12", hour_at(345.1), 12)
eq("359.9 deg is 12, never 0", hour_at(359.9), 12)
eq("clock_angle is in [0, 2pi)", logic.clock_angle(-1, 0) >= 0 and logic.clock_angle(-1, 0) < 2 * math.pi, true)
check("angle_distance wraps 350 to 10 deg",
    math.abs(logic.angle_distance(math.rad(350), math.rad(10)) - math.rad(20)) < 1e-9)

eq("callout text fills [dir]", logic.callout_text("Target, [dir] o'clock!", 3), "Target, 3 o'clock!")
eq("callout text is an integer on every Lua", logic.callout_text("[dir]", logic.clock_hour(1, 0)), "3")
eq("missing template falls back", logic.callout_text(nil, 9), "Target, 9 o'clock!")
eq("template without [dir] falls back", logic.callout_text("holdfire.targetcallout", 6), "Target, 6 o'clock!")

-- Rules, with a fresh state table per scenario. Bot 1 throughout.
local function scenario()
    local states = {}
    return function(now, target_id, degrees)
        local dx, dy = dir(degrees)
        return logic.step(states, 1, now, target_id, dx, dy)
    end
end

local step = scenario()
eq("first sighting speaks", step(0, 10, 90), 3)
eq("4 s floor: same target 3.9 s later is quiet", step(3.9, 10, 90), nil)

step = scenario()
step(0, 10, 90)
eq("(a) new target before 4 s is quiet", step(3.9, 11, 180), nil)
eq("(a) new target at 4 s speaks", step(4, 11, 180), 6)
eq("4 s floor after (a)", step(7.9, 12, 270), nil)
eq("(a) again at 8 s", step(8, 12, 270), 9)

step = scenario()
step(0, 10, 90)
eq("(b) moved 30 deg to a new hour, 7.9 s: quiet", step(7.9, 10, 120), nil)
eq("(b) moved 30 deg to a new hour, 8 s: speaks", step(8, 10, 120), 4)
eq("(b) baseline is the last callout", step(16, 10, 125), nil)

step = scenario()
step(0, 10, 16)
eq("moved 24 deg in the same hour: no (b)", step(8, 10, 40), nil)
eq("(c) reminder at 30 s", step(30, 10, 40), 1)

step = scenario()
step(0, 10, 90)
eq("(c) same target and hour, 29.9 s: quiet", step(29.9, 10, 91), nil)
eq("(c) same target and hour, 30 s: speaks", step(30, 10, 91), 3)
eq("(c) timer restarts after a reminder", step(59.9, 10, 91), nil)
eq("(c) next reminder at 60 s", step(60, 10, 91), 3)

-- Jitter of +-10 deg around the 12.5 boundary (15 deg) for 60 s of 0.1 s ticks must not flap.
step = scenario()
local callouts = {}
for tick = 0, 600 do
    local now = tick / 10
    local degrees = 15 + 10 * math.sin(tick * 0.7)
    local hour = step(now, 10, degrees)
    if hour ~= nil then
        callouts[#callouts + 1] = { time = now, hour = hour }
    end
end
check("jitter: at most 3 callouts in 60 s", #callouts <= 3, "got " .. #callouts)
for i = 2, #callouts do
    check("jitter: callouts at least 30 s apart",
        callouts[i].time - callouts[i - 1].time >= 30 - 1e-9,
        string.format("%.1f then %.1f", callouts[i - 1].time, callouts[i].time))
    eq("jitter: hour never alternates", callouts[i].hour, callouts[1].hour)
end

-- Per-bot state: another bot is not throttled by bot 1.
local shared = {}
logic.step(shared, 1, 0, 10, dir(90))
eq("other bot speaks independently", logic.step(shared, 2, 1, 10, dir(90)), 3)

local error_times = {}
eq("is_report_due: first error prints", logic.is_report_due(error_times, "x", 0, 10), true)
eq("is_report_due: repeat within 10 s is muted", logic.is_report_due(error_times, "x", 9.9, 10), false)
eq("is_report_due: other key prints", logic.is_report_due(error_times, "y", 9.9, 10), true)
eq("is_report_due: after 10 s prints again", logic.is_report_due(error_times, "x", 10, 10), true)

-- Aim point: Turret.cs stores CursorPosition = target - character.Submarine.Position inside a sub.
local wx, wy = logic.cursor_to_world(700, -50, -200, 50)
eq("cursor_to_world in a sub: x", wx, 500)
eq("cursor_to_world in a sub: y", wy, 0)
wx, wy = logic.cursor_to_world(700, -50)
eq("cursor_to_world without a sub: x", wx, 700)
eq("cursor_to_world without a sub: y", wy, -50)
wx, wy = logic.cursor_to_world(700, -50, nil, 50)
eq("cursor_to_world with a partial sub position is unchanged", wx .. "," .. wy, "700,-50")

-- Part 2: hooks file against stub game globals ----------------------------------------------

local clock = 0
local patches = {}
local hook_adds = {}
local texts = { ["holdfire.targetcallout"] = "Target, [dir] o'clock!" }
local printed = {}

local globals_before_hooks = global_names()

Hook = {
    HookMethodType = { Before = "Before", After = "After" },
    Patch = function(identifier, class_name, method_name, parameter_types, callback, hook_type)
        patches[identifier] = {
            class_name = class_name,
            method_name = method_name,
            parameter_types = parameter_types,
            callback = callback,
            hook_type = hook_type,
        }
    end,
    Add = function(event_name, identifier, callback)
        hook_adds[event_name .. "/" .. identifier] = callback
    end,
}
Timer = { GetTime = function() return clock end }
TextManager = { Get = function(key) return { Value = texts[key] or "" } end }
InputType = { Shoot = "Shoot" }
Game = { IsMultiplayer = false }
CLIENT = true
local accessible_fields = {}
LuaUserData = {
    RegisterType = function(type_name) return { type_name = type_name } end,
    MakeFieldAccessible = function(descriptor, field_name)
        accessible_fields[#accessible_fields + 1] = descriptor.type_name .. "." .. field_name
    end,
}
local real_print = print
print = function(line) printed[#printed + 1] = line end

dofile(mod_lua_dir .. "/Autorun/holdfire.lua")
print = real_print
eq("hooks file creates no globals of its own", new_globals(globals_before_hooks),
    "CLIENT,Game,Hook,InputType,LuaUserData,TextManager,Timer")
eq("hooks file printed nothing on load", #printed, 0)
eq("currentTarget made readable", table.concat(accessible_fields, ","),
    "Barotrauma.Items.Components.Turret.currentTarget")

local before_op = patches["holdfire.crewaioperate.before"]
local after_op = patches["holdfire.crewaioperate.after"]
local before_launch = patches["holdfire.trylaunch.before"]
local round_end = hook_adds["roundEnd/holdfire.roundend"]
check("CrewAIOperate before patch registered", before_op ~= nil)
check("CrewAIOperate after patch registered", after_op ~= nil)
check("TryLaunch before patch registered", before_launch ~= nil)
check("roundEnd hook registered", round_end ~= nil)
eq("patch class", after_op.class_name, "Barotrauma.Items.Components.Turret")
eq("CrewAIOperate after is After", after_op.hook_type, "After")
eq("CrewAIOperate before is Before", before_op.hook_type, "Before")
eq("TryLaunch hook is Before", before_launch.hook_type, "Before")
eq("CrewAIOperate parameter types",
    table.concat(after_op.parameter_types, ","), "System.Single,Barotrauma.Character,Barotrauma.AIObjectiveOperateItem")
eq("TryLaunch parameter types",
    table.concat(before_launch.parameter_types, ","), "System.Single,Barotrauma.Character,System.Boolean")

local function call(patch, instance, ptable)
    return select("#", patch.callback(instance, ptable)), patch.callback
end

-- Submarine.Position differs from WorldPosition in game (it excludes HiddenSubPosition), so the stub
-- keeps them far apart: an unconverted cursor would point at 12 o'clock.
local sub = { ID = 1, WorldPosition = { X = 0, Y = 0 }, Position = { X = -200, Y = -50000 } }
local gun_a = { ID = 100, Submarine = sub, WorldPosition = { X = 1000, Y = 0 } }
local gun_b = { ID = 200, Submarine = sub, WorldPosition = { X = -1000, Y = 0 } }
local periscope_a = { ID = 101 }
local monster = { ID = 77, WorldPosition = { X = 500, Y = 0 } }

local function order(identifier, target, controller_item, priority)
    return {
        Identifier = { Value = identifier },
        TargetEntity = target,
        ConnectedController = controller_item and { Item = controller_item } or nil,
        ManualPriority = priority or 3,
    }
end

-- Set the cursor the way Turret.CrewAIOperate does: world target minus the character's sub Position.
local function aim(bot, world_x, world_y)
    if bot.Submarine ~= nil then
        bot.CursorPosition = { X = world_x - bot.Submarine.Position.X, Y = world_y - bot.Submarine.Position.Y }
    else
        bot.CursorPosition = { X = world_x, Y = world_y }
    end
end

local function new_bot(id, orders)
    local bot = {
        ID = id,
        IsBot = true,
        Submarine = sub,
        CurrentOrders = orders,
        AIController = { SelectedAiTarget = { Entity = monster } },
        keys = {},
        spoken = {},
        disabled = {},
        inputs_set = 0,
    }
    aim(bot, monster.WorldPosition.X, monster.WorldPosition.Y)
    function bot:IsKeyDown(key) return self.keys[key] == true end
    function bot:SetInput(key, hit, held)
        self.inputs_set = self.inputs_set + 1
        self.keys[key] = hit or held
    end
    function bot:Speak(text, message_type, delay, identifier, min_duration)
        self.spoken[#self.spoken + 1] = {
            text = text, message_type = message_type, delay = delay,
            identifier = identifier, min_duration = min_duration,
        }
    end
    function bot:DisableLine(identifier) self.disabled[#self.disabled + 1] = identifier end
    return bot
end

-- A bot holding both orders: hold fire on gun A, fire at will on gun B.
local both = new_bot(5, {
    order("operateweaponsholdfire", gun_a, periscope_a),
    order("operateweapons", gun_b, nil),
})
local turret_a = { Item = gun_a, User = both, currentTarget = monster }
local turret_b = { Item = gun_b, User = both, currentTarget = monster }

both.keys.Shoot = true
local count = call(after_op, turret_a, { character = both })
eq("after hook returns nothing (never replaces the result)", count, 0)
eq("hold fire on gun A: Shoot cleared", both.keys.Shoot, false)
eq("hold fire on gun A: one callout", #both.spoken, 1)
eq("callout: aim point in world space, sub centre as origin (3, not 9)", both.spoken[1].text, "Target, 3 o'clock!")
eq("callout identifier is per bot", both.spoken[1].identifier, "holdfiretarget5")
eq("callout min duration", both.spoken[1].min_duration, 4)
eq("callout message type nil", both.spoken[1].message_type, nil)

both.keys.Shoot = true
call(after_op, turret_b, { character = both })
eq("fire at will on gun B: Shoot untouched", both.keys.Shoot, true)
eq("fire at will on gun B: no callout", #both.spoken, 1)

call(before_op, turret_a, { character = both })
call(before_op, turret_b, { character = both })
eq("Firing! line disabled only on gun A", table.concat(both.disabled, ","), "fireturret")

-- Both orders on ONE gun (AC5): the higher ManualPriority decides, whatever the list order.
local switched = new_bot(20, {
    order("operateweaponsholdfire", gun_a, periscope_a, 2),
    order("operateweapons", gun_a, periscope_a, 3),
})
switched.keys.Shoot = true
call(after_op, turret_a, { character = switched })
eq("vanilla above hold fire on one gun: Shoot untouched", switched.keys.Shoot, true)
eq("vanilla above hold fire on one gun: no callout", #switched.spoken, 0)
call(before_op, turret_a, { character = switched })
eq("vanilla above hold fire on one gun: Firing! not disabled", #switched.disabled, 0)
local switched_ptable = { character = switched, PreventExecution = false }
before_launch.callback({ Item = gun_a, User = switched }, switched_ptable)
eq("vanilla above hold fire on one gun: TryLaunch not blocked", switched_ptable.PreventExecution, false)

local held = new_bot(21, {
    order("operateweapons", gun_a, periscope_a, 2),
    order("operateweaponsholdfire", gun_a, periscope_a, 3),
})
held.keys.Shoot = true
call(after_op, turret_a, { character = held })
eq("hold fire above vanilla on one gun: Shoot cleared", held.keys.Shoot, false)
local held_ptable = { character = held, PreventExecution = false }
before_launch.callback({ Item = gun_a, User = held }, held_ptable)
eq("hold fire above vanilla on one gun: TryLaunch blocked", held_ptable.PreventExecution, true)

-- GetOrder path: the order owning the objective decides, even against priority.
local vanilla_order = order("operateweapons", gun_a, periscope_a, 2)
local holdfire_order = order("operateweaponsholdfire", gun_a, periscope_a, 3)
local vanilla_objective, holdfire_objective, orphan_objective = {}, {}, {}
local owners = { [vanilla_objective] = vanilla_order, [holdfire_objective] = holdfire_order }
local owned = new_bot(22, { holdfire_order, vanilla_order })
owned.AIController.ObjectiveManager = {
    GetOrder = function(_, objective) return owners[objective] end,
}
owned.keys.Shoot = true
call(after_op, turret_a, { character = owned, objective = vanilla_objective })
eq("GetOrder -> vanilla order: Shoot untouched despite a higher hold-fire order", owned.keys.Shoot, true)
call(before_op, turret_a, { character = owned, objective = vanilla_objective })
eq("GetOrder -> vanilla order: Firing! not disabled", #owned.disabled, 0)
owned.CurrentOrders = { order("operateweapons", gun_a, periscope_a, 3), holdfire_order }
owned.keys.Shoot = true
call(after_op, turret_a, { character = owned, objective = holdfire_objective })
eq("GetOrder -> hold-fire order: Shoot cleared despite a higher vanilla order", owned.keys.Shoot, false)
owned.CurrentOrders = { order("operateweapons", gun_a, periscope_a, 2), holdfire_order }
owned.keys.Shoot = true
call(after_op, turret_a, { character = owned, objective = orphan_objective })
eq("GetOrder nil -> fallback to the top order (hold fire)", owned.keys.Shoot, false)
owned.AIController.ObjectiveManager = { GetOrder = function() error("no GetOrder") end }
owned.CurrentOrders = { order("operateweapons", gun_a, periscope_a, 3), holdfire_order }
owned.keys.Shoot = true
call(after_op, turret_a, { character = owned, objective = holdfire_objective })
eq("GetOrder throws -> fallback to the top order (vanilla)", owned.keys.Shoot, true)
owned.CurrentOrders = { order("operateweaponsholdfire", gun_a, periscope_a, 3), order("operateweapons", gun_a, periscope_a, 2) }
owned.keys.Shoot = true
call(after_op, turret_a, { character = owned, objective = holdfire_objective })
eq("GetOrder throws -> fallback to the top order (hold fire)", owned.keys.Shoot, false)

-- Same turret reached through its periscope order target.
local via_controller = new_bot(6, { order("operateweaponsholdfire", periscope_a, gun_a) })
via_controller.keys.Shoot = true
call(after_op, turret_a, { character = via_controller })
eq("order whose controller is on the turret item holds fire", via_controller.keys.Shoot, false)

-- AC6: other bots and quiet ticks.
local vanilla = new_bot(7, { order("operateweapons", gun_a, periscope_a) })
vanilla.keys.Shoot = true
count = call(after_op, turret_a, { character = vanilla })
eq("vanilla bot: after hook returns nothing", count, 0)
eq("vanilla bot: Shoot untouched", vanilla.keys.Shoot, true)
eq("vanilla bot: no input calls", vanilla.inputs_set, 0)
eq("vanilla bot: nothing said", #vanilla.spoken, 0)
call(before_op, turret_a, { character = vanilla })
eq("vanilla bot: Firing! line not disabled", #vanilla.disabled, 0)

local quiet = new_bot(8, { order("operateweaponsholdfire", gun_a, periscope_a) })
call(after_op, turret_a, { character = quiet })
eq("hold fire, Shoot not down: no input calls", quiet.inputs_set, 0)
eq("hold fire, Shoot not down: no callout", #quiet.spoken, 0)

local no_orders = new_bot(9, nil)
no_orders.keys.Shoot = true
call(after_op, turret_a, { character = no_orders })
eq("bot without orders: Shoot untouched", no_orders.keys.Shoot, true)

-- No submarine: origin falls back to the turret item.
local lone_gun = { ID = 300, WorldPosition = { X = 1000, Y = 0 } }
local lone = new_bot(10, { order("operateweaponsholdfire", lone_gun, nil) })
lone.Submarine = nil
aim(lone, monster.WorldPosition.X, monster.WorldPosition.Y)
lone.keys.Shoot = true
call(after_op, { Item = lone_gun, User = lone }, { character = lone })
eq("no submarine: cursor is world space, origin is the turret (9 o'clock)",
    lone.spoken[1] and lone.spoken[1].text, "Target, 9 o'clock!")

-- Non-creature targets: the clock follows the turret's aim point, not SelectedAiTarget.
local enemy_sub = { ID = 400, WorldPosition = { X = 0, Y = -3000 } }
local gunner = new_bot(17, { order("operateweaponsholdfire", gun_a, periscope_a) })
local turret_g = { Item = gun_a, User = gunner, currentTarget = enemy_sub }
aim(gunner, 0, -3000) -- SelectedAiTarget is still the stale monster at 3 o'clock
clock = 400
gunner.keys.Shoot = true
call(after_op, turret_g, { character = gunner })
eq("enemy sub below: 6 o'clock despite a stale creature target", gunner.spoken[1] and gunner.spoken[1].text,
    "Target, 6 o'clock!")
turret_g.currentTarget = nil
gunner.AIController = { SelectedAiTarget = nil }
aim(gunner, -3000, 0)
clock = 404
gunner.keys.Shoot = true
call(after_op, turret_g, { character = gunner })
eq("level wall (no entity): rule (a) at 4 s, 9 o'clock", gunner.spoken[2] and gunner.spoken[2].text,
    "Target, 9 o'clock!")
turret_g.currentTarget = { ID = 401 }
clock = 408
gunner.keys.Shoot = true
call(after_op, turret_g, { character = gunner })
eq("new currentTarget in the same direction: rule (a)", #gunner.spoken, 3)
turret_g.currentTarget = { ID = 402 }
clock = 410
gunner.keys.Shoot = true
call(after_op, turret_g, { character = gunner })
eq("4 s floor holds across target changes", #gunner.spoken, 3)
eq("speech identifier stable per bot", gunner.spoken[1].identifier .. "," .. gunner.spoken[3].identifier,
    "holdfiretarget17,holdfiretarget17")

-- Belt and braces on TryLaunch.
local holder = new_bot(11, { order("operateweaponsholdfire", gun_a, periscope_a) })
local ptable = { character = holder, PreventExecution = false }
local launch_count = select("#", before_launch.callback({ Item = gun_a, User = holder }, ptable))
local launch_result = before_launch.callback({ Item = gun_a, User = holder }, ptable)
eq("TryLaunch: hold-fire bot is blocked", ptable.PreventExecution, true)
eq("TryLaunch: returns one value", launch_count, 1)
eq("TryLaunch: returns false", launch_result, false)

local function launch_untouched(name, instance, launch_ptable)
    local n = select("#", before_launch.callback(instance, launch_ptable))
    eq(name .. ": not blocked", launch_ptable.PreventExecution, false)
    eq(name .. ": returns nothing", n, 0)
end
launch_untouched("TryLaunch from a wire (no character)", { Item = gun_a, User = holder },
    { PreventExecution = false })
local player = new_bot(12, { order("operateweaponsholdfire", gun_a, periscope_a) })
player.IsBot = false
launch_untouched("TryLaunch by a player", { Item = gun_a, User = player },
    { character = player, PreventExecution = false })
launch_untouched("TryLaunch by a vanilla bot", { Item = gun_a, User = vanilla },
    { character = vanilla, PreventExecution = false })
launch_untouched("TryLaunch with no user", { Item = gun_a }, { character = holder, PreventExecution = false })
launch_untouched("TryLaunch on another gun", { Item = gun_b, User = holder },
    { character = holder, PreventExecution = false })

-- Round end clears callout state.
local rounds = new_bot(13, { order("operateweaponsholdfire", gun_a, periscope_a) })
clock = 100
rounds.keys.Shoot = true
call(after_op, turret_a, { character = rounds })
rounds.keys.Shoot = true
clock = 101
call(after_op, turret_a, { character = rounds })
eq("throttled within 4 s", #rounds.spoken, 1)
round_end()
rounds.keys.Shoot = true
call(after_op, turret_a, { character = rounds })
eq("after round end the bot calls out again", #rounds.spoken, 2)

-- Multiplayer client: everything is a no-op.
Game.IsMultiplayer = true
local mp = new_bot(14, { order("operateweaponsholdfire", gun_a, periscope_a) })
mp.keys.Shoot = true
call(after_op, turret_a, { character = mp })
call(before_op, turret_a, { character = mp })
local mp_ptable = { character = mp, PreventExecution = false }
before_launch.callback({ Item = gun_a, User = mp }, mp_ptable)
eq("MP client: Shoot untouched", mp.keys.Shoot, true)
eq("MP client: nothing disabled", #mp.disabled, 0)
eq("MP client: TryLaunch not blocked", mp_ptable.PreventExecution, false)
CLIENT = false
mp.keys.Shoot = true
call(after_op, turret_a, { character = mp })
eq("MP server: hold fire works", mp.keys.Shoot, false)
CLIENT = true
Game.IsMultiplayer = false

-- Errors: a failing callout still clears Shoot; a failing hook prints one rate-limited line.
printed = {}
print = function(line) printed[#printed + 1] = line end
TextManager.Get = function() error("text boom") end
local broken_text = new_bot(15, { order("operateweaponsholdfire", gun_a, periscope_a) })
broken_text.keys.Shoot = true
clock = 200
call(after_op, turret_a, { character = broken_text })
eq("callout error: Shoot still cleared", broken_text.keys.Shoot, false)
eq("callout error: one error line", #printed, 1)

-- An order whose target raises on .ID makes is_hold_fire raise inside the hook.
local bad = new_bot(16, { { TargetEntity = setmetatable({}, { __index = function() error("boom") end }) } })
bad.keys.Shoot = true
clock = 300
count = call(after_op, turret_a, { character = bad })
eq("hook error: returns nothing", count, 0)
eq("hook error: one more error line", #printed, 2)
clock = 305
call(after_op, turret_a, { character = bad })
eq("hook error: repeat within 10 s is muted", #printed, 2)
clock = 310
call(after_op, turret_a, { character = bad })
eq("hook error: prints again after 10 s", #printed, 3)
print = real_print

-- Fallback when currentTarget cannot be made readable: identity comes from SelectedAiTarget.
TextManager.Get = function(key) return { Value = texts[key] or "" } end
LuaUserData = nil
printed = {}
print = function(line) printed[#printed + 1] = line end
dofile(mod_lua_dir .. "/Autorun/holdfire.lua")
print = real_print
eq("fallback: load prints nothing", #printed, 0)
local after_fallback = patches["holdfire.crewaioperate.after"]
local fb = new_bot(18, { order("operateweaponsholdfire", gun_a, periscope_a) })
local turret_fb = { Item = gun_a, User = fb, currentTarget = { ID = 500 } }
clock = 500
fb.keys.Shoot = true
after_fallback.callback(turret_fb, { character = fb })
eq("fallback: first callout", #fb.spoken, 1)
turret_fb.currentTarget = { ID = 501 }
clock = 505
fb.keys.Shoot = true
after_fallback.callback(turret_fb, { character = fb })
eq("fallback: currentTarget is not read", #fb.spoken, 1)
fb.AIController = { SelectedAiTarget = { Entity = { ID = 78 } } }
clock = 506
fb.keys.Shoot = true
after_fallback.callback(turret_fb, { character = fb })
eq("fallback: a new selected target triggers rule (a)", #fb.spoken, 2)

print(string.format("%s: %d passed, %d failed", _VERSION, passed, failed))
os.exit(failed == 0 and 0 or 1)
