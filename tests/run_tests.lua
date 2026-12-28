-- Unit tests for the Hold Fire mod, run from the repo root on a plain Lua interpreter or on MoonSharp:
--   lua tests/run_tests.lua
--   pwsh -NoProfile -File tools/run_moonsharp.ps1
-- Part 1 tests the pure logic. Part 2 loads the real Autorun hooks file against stub game globals.
-- Part 3 tests the Weapons free key: its pure logic, then Lua/Autorun/weaponsfree.lua against stubs.

local script_dir = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local mod_lua_dir = script_dir .. "/../HoldFire/Lua"
if package.path == nil then
    -- MoonSharp has no package.path or package.preload, and its require does not read them. A small require
    -- stands in with what the tests use: package.loaded, then package.preload, then the mod's Lua folder.
    package.path = mod_lua_dir .. "/?.lua"
    package.preload = {}
    require = function(name)
        if package.loaded[name] ~= nil then
            return package.loaded[name]
        end
        local loader = package.preload[name]
        if loader == nil then
            local file = package.path:gsub("%?", (name:gsub("%.", "/")))
            local chunk, err = loadfile(file)
            if chunk == nil then
                error("module '" .. name .. "' not found: " .. tostring(err), 2)
            end
            loader = chunk
        end
        local result = loader(name)
        if result == nil then
            result = true
        end
        package.loaded[name] = result
        return result
    end
else
    package.path = mod_lua_dir .. "/?.lua;" .. package.path
end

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

-- One callout step that is said: decide, then record what was said (as the hooks do after Speak).
local function say(states, bot_id, now, target_id, dx, dy)
    local hour, angle, rule = logic.step(states, bot_id, now, target_id, dx, dy)
    if hour ~= nil then
        logic.record(states, bot_id, now, target_id, hour, angle, rule)
    end
    return hour
end

local untouched = {}
eq("step decides a first sighting", logic.step(untouched, 1, 0, 10, dir(90)), 3)
eq("step writes no state", next(untouched), nil)

-- Rules, with a fresh state table per scenario. Bot 1 throughout.
local function scenario()
    local states = {}
    return function(now, target_id, degrees)
        local dx, dy = dir(degrees)
        return say(states, 1, now, target_id, dx, dy)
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
say(shared, 1, 0, 10, dir(90))
eq("other bot speaks independently", say(shared, 2, 1, 10, dir(90)), 3)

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

-- Bearing: the target's own position wins over the led aim point (Turret.cs:1773).
eq("bearing: target (0,-1000), aim led to (400,-1000) is 6",
    logic.clock_hour(logic.bearing_point(0, -1000, 400, -1000)), 6)
eq("bearing: no target entity uses the aim point", logic.clock_hour(logic.bearing_point(nil, nil, 400, -1000)), 5)

-- Level target identity: the aim point on a 500-unit grid.
eq("level key: grid cell", logic.level_target_key(100, -3200), "wall:0:-7")
eq("level key: same cell for a small aim change", logic.level_target_key(130, -3210), "wall:0:-7")
eq("level key: another spire in the same sector is another cell", logic.level_target_key(500, -3700), "wall:1:-8")

-- Part 2: hooks file against stub game globals ----------------------------------------------

local clock = 0
local patches = {}
local hook_adds = {}
local texts = { ["holdfire.targetcallout"] = "Target, [dir] o'clock!" }
local printed = {}
local registered = {} -- registration order, patch identifiers and event/identifier for Hook.Add

local globals_before_hooks = global_names()

local function stub_patch(identifier, class_name, method_name, parameter_types, callback, hook_type)
    registered[#registered + 1] = identifier
    patches[identifier] = {
        class_name = class_name,
        method_name = method_name,
        parameter_types = parameter_types,
        callback = callback,
        hook_type = hook_type,
    }
end

local function stub_add(event_name, identifier, callback)
    registered[#registered + 1] = event_name .. "/" .. identifier
    hook_adds[event_name .. "/" .. identifier] = callback
end

Hook = {
    HookMethodType = { Before = "Before", After = "After" },
    Patch = stub_patch,
    Add = stub_add,
}
Timer = { GetTime = function() return clock end }
TextManager = { Get = function(key) return { Value = texts[key] or "" } end }
InputType = { Shoot = "Shoot" }
Game = { IsMultiplayer = false }
CLIENT = true
local accessible_fields = {}
local registered_types = {}
LuaUserData = {
    RegisterType = function(type_name)
        registered_types[type_name] = true
        return { type_name = type_name }
    end,
    IsRegistered = function(type_name) return registered_types[type_name] == true end,
    UnregisterType = function(type_name) registered_types[type_name] = nil end,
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
eq("hooks file prints one load line", table.concat(printed, "|"), "[HoldFire] loaded: hold fire active (v0.2.3)")
eq("registration order: firing guards first, the mute, roundEnd, then SetOrder", table.concat(registered, ","),
    "holdfire.trylaunch.before,holdfire.crewaioperate.after,holdfire.crewaioperate.before,"
    .. "roundEnd/holdfire.roundend,holdfire.setorder.after")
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
    return select("#", patch.callback(instance, ptable))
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
        SpeechImpediment = 0,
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
eq("callout identifier", both.spoken[1].identifier, "holdfiretarget")
eq("callout min duration is below the 4 s Lua floor", both.spoken[1].min_duration, 1)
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

-- Mid-fight switch (AC5): the objective still running belongs to the older order (Turret.CrewAIOperate keeps it on
-- top with ForceHighestPriority), but the top order on the gun decides, and all three hooks agree on it.
local function hooks_agree(name, bot_id, top_identifier, older_identifier, want_hold)
    local older = order(older_identifier, gun_a, periscope_a, 2)
    local running_objective = {}
    local bot = new_bot(bot_id, { order(top_identifier, gun_a, periscope_a, 3), older })
    bot.AIController.ObjectiveManager = {
        GetOrder = function(_, objective)
            if objective == running_objective then
                return older
            end
        end,
    }
    bot.keys.Shoot = true
    call(after_op, turret_a, { character = bot, objective = running_objective })
    local after_holds = bot.keys.Shoot == false
    call(before_op, turret_a, { character = bot, objective = running_objective })
    local mute_holds = #bot.disabled == 1
    local launch_ptable = { character = bot, PreventExecution = false }
    before_launch.callback({ Item = gun_a, User = bot }, launch_ptable)
    eq(name .. ": after hook and TryLaunch agree", after_holds, launch_ptable.PreventExecution)
    eq(name .. ": mute and TryLaunch agree", mute_holds, launch_ptable.PreventExecution)
    eq(name .. ": holds", launch_ptable.PreventExecution, want_hold)
end
hooks_agree("hold fire given mid-fight over vanilla", 22, "operateweaponsholdfire", "operateweapons", true)
hooks_agree("vanilla given mid-fight over hold fire", 23, "operateweapons", "operateweaponsholdfire", false)

-- An order given through the periscope still targets the turret itself (Order.cs:677).
local via_controller = new_bot(6, { order("operateweaponsholdfire", gun_a, periscope_a) })
via_controller.keys.Shoot = true
call(after_op, turret_a, { character = via_controller })
eq("order given through the periscope holds fire on its turret", via_controller.keys.Shoot, false)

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
eq("speech identifier stable", gunner.spoken[1].identifier .. "," .. gunner.spoken[3].identifier,
    "holdfiretarget,holdfiretarget")

-- Projectile lead (Turret.cs:1773): the aim point leads a moving creature, but the bearing is the creature's own.
local leader = new_bot(27, { order("operateweaponsholdfire", gun_a, periscope_a) })
local turret_lead = { Item = gun_a, User = leader, currentTarget = { ID = 90, WorldPosition = { X = 0, Y = -1000 } } }
aim(leader, 400, -1000) -- led to 5 o'clock
clock = 900
leader.keys.Shoot = true
call(after_op, turret_lead, { character = leader })
eq("bearing from the target, not the led aim point (6, not 5)", leader.spoken[1] and leader.spoken[1].text,
    "Target, 6 o'clock!")

-- Level targets (ice spires, walls) have no entity (Turret.cs:1789-1839): identity is the aim point on a grid.
local spotter = new_bot(28, { order("operateweaponsholdfire", gun_a, periscope_a) })
spotter.AIController = { SelectedAiTarget = nil }
local turret_level = { Item = gun_a, User = spotter }
aim(spotter, 100, -3200)
clock = 1000
spotter.keys.Shoot = true
call(after_op, turret_level, { character = spotter })
aim(spotter, 500, -3700) -- another spire, same 6 o'clock sector
clock = 1005
spotter.keys.Shoot = true
call(after_op, turret_level, { character = spotter })
eq("two spires 5 s apart in one sector: two callouts", #spotter.spoken, 2)
-- A stale creature in SelectedAiTarget must not merge two level targets while currentTarget is readable (nil).
local stale_spotter = new_bot(30, { order("operateweaponsholdfire", gun_a, periscope_a) })
stale_spotter.AIController = { SelectedAiTarget = { Entity = { ID = 777 } } }
local turret_stale = { Item = gun_a, User = stale_spotter }
aim(stale_spotter, 100, -3200)
clock = 1100
stale_spotter.keys.Shoot = true
call(after_op, turret_stale, { character = stale_spotter })
aim(stale_spotter, 500, -3700)
clock = 1105
stale_spotter.keys.Shoot = true
call(after_op, turret_stale, { character = stale_spotter })
eq("two spires with a stale creature target: still two callouts", #stale_spotter.spoken, 2)
local steady = new_bot(29, { order("operateweaponsholdfire", gun_a, periscope_a) })
steady.AIController = { SelectedAiTarget = nil }
local turret_steady = { Item = gun_a, User = steady }
for tick = 0, 70 do
    aim(steady, 100 + (tick % 3) * 10, -3200 - (tick % 2) * 10) -- one spire, small aim jitter
    clock = 1100 + tick
    steady.keys.Shoot = true
    call(after_op, turret_steady, { character = steady })
end
eq("one spire held steady for 70 s: first callout plus reminders at 30 s and 60 s", #steady.spoken, 3)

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

-- Another mod's automatic crew task (KAIO's Auto) can send a second bot to a held gun on a normal Operate Weapons
-- order while the holder is away from the periscope. Such an order names the bot itself as its giver.
-- In a function: the main chunk is near Lua's 200-locals limit.
local function second_gunner_on_held_gun()
    clock = 500
    local away = new_bot(40, { order("operateweaponsholdfire", gun_a, periscope_a) })
    away.TeamID = 1
    local sent = new_bot(41, { order("operateweapons", gun_a, periscope_a) })
    sent.TeamID = 1
    Character = { CharacterList = { away, sent } }

    -- Runs all three hooks for the sent bot. fires: Shoot stays down, the launch goes ahead, "Firing!" is not muted.
    local function expect(name, fires)
        clock = clock + 60
        sent.keys.Shoot = true
        sent.disabled = {}
        call(before_op, turret_a, { character = sent })
        call(after_op, turret_a, { character = sent })
        local launch = { character = sent, PreventExecution = false }
        before_launch.callback({ Item = gun_a, User = sent }, launch)
        eq(name .. ": Shoot", sent.keys.Shoot, fires)
        eq(name .. ": launch blocked", launch.PreventExecution, not fires)
        eq(name .. ": Firing! muted", #sent.disabled, fires and 0 or 1)
    end

    local sent_order = sent.CurrentOrders[1]
    sent_order.OrderGiver = sent
    expect("self-given order on a held gun", false)
    sent_order.OrderGiver = new_bot(42, {})
    expect("the player's own order on a held gun", true)
    sent_order.OrderGiver = nil
    expect("order with no giver on a held gun", true)
    sent_order.OrderGiver = sent
    away.IsDead = true
    expect("holder dead", true)
    away.IsDead = false
    away.TeamID = 2
    expect("holder on another team", true)
    away.TeamID = 1
    away.CurrentOrders = { order("operateweaponsholdfire", gun_b) }
    expect("holder on another gun", true)
    away.CurrentOrders = { order("operateweapons", gun_a, periscope_a) }
    expect("holder freed by Weapons free", true)
    away.CurrentOrders = { order("operateweaponsholdfire", gun_a, periscope_a) }
    expect("held again", false)
    Character = nil
end
second_gunner_on_held_gun()

-- Giving Hold fire to one bot takes the gun from a teammate on Operate Weapons; the game itself dismisses only an
-- order with the same identifier.
do
local function hold_fire_given_to_another_bot()
    local patch = patches["holdfire.setorder.after"]
    eq("SetOrder patch class", patch.class_name, "Barotrauma.Character")
    eq("SetOrder patch is After", patch.hook_type, "After")
    eq("SetOrder parameter types", table.concat(patch.parameter_types, ","),
        "Barotrauma.Order,System.Boolean,System.Boolean,System.Boolean")

    local function with_dismissal(o)
        function o:GetDismissal()
            return { Identifier = { Value = "dismissed" }, TargetEntity = self.TargetEntity, dismisses = self }
        end
        return o
    end
    -- A teammate on Operate Weapons whose SetOrder drops the dismissed order and runs the patch, as in game.
    local function other_gunner(id, gun)
        local bot = new_bot(id, { with_dismissal(order("operateweapons", gun, periscope_a)) })
        bot.TeamID = 1
        bot.set_orders = {}
        function bot:SetOrder(new_order, is_new, speak, force)
            self.set_orders[#self.set_orders + 1] = table.concat(
                { new_order.Identifier.Value, tostring(is_new), tostring(speak), tostring(force) }, ",")
            for i = #self.CurrentOrders, 1, -1 do
                if self.CurrentOrders[i] == new_order.dismisses then
                    table.remove(self.CurrentOrders, i)
                end
            end
            call(patch, self, { order = new_order, isNewOrder = is_new, speak = speak, force = force })
        end
        return bot
    end

    -- Give an order to a fresh bot with one teammate (changed by setup) on gun A; dismissed: the teammate lost it.
    local function expect(name, dismissed, setup, identifier)
        local other = other_gunner(50, gun_a)
        local given = order(identifier or "operateweaponsholdfire", gun_a, periscope_a)
        given.OrderGiver = new_bot(58, {})
        local bot = new_bot(51, { given })
        function bot:CanHearCharacter(giver) return self ~= nil and giver ~= nil end
        bot.TeamID = 1
        local params = { order = given, isNewOrder = true, speak = true, force = false }
        Character = { CharacterList = { bot, other } }
        if setup ~= nil then
            setup(other, params, bot)
        end
        eq(name .. ": patch returns nothing", call(patch, bot, params), 0)
        eq(name, table.concat(other.set_orders, "|"), dismissed and "dismissed,false,false,true" or "")
        return other, bot
    end

    local other, bot = expect("hold fire takes the gun from a teammate", true)
    eq("the teammate has no gun order left", #other.CurrentOrders, 0)
    eq("the holder keeps its order", #bot.CurrentOrders, 1)
    expect("unconscious teammate", true, function(o) o.IsUnconscious = true end)
    expect("vanilla order under another order", true, function(o)
        table.insert(o.CurrentOrders, 1, order("fixleaks", nil))
    end)
    expect("teammate on another gun", false, function(o) o.CurrentOrders[1].TargetEntity = gun_b end)
    expect("other team", false, function(o) o.TeamID = 2 end)
    expect("dead teammate", false, function(o) o.IsDead = true end)
    printed = {}
    print = function(line) printed[#printed + 1] = line end
    expect("teammate with no order list", false, function(o) o.CurrentOrders = nil end)
    print = real_print
    eq("teammate with no order list: no error line", #printed, 0)
    expect("order with no giver", true, function(_, p) p.order.OrderGiver = nil end)
    expect("restored from a save (forced)", false, function(_, p) p.force = true end)
    expect("orders rearranged (not new)", false, function(_, p) p.isNewOrder = false end)
    expect("order not heard", false, function(_, _, b) b.CurrentOrders = {} end)
    expect("order not heard, holding another gun", false, function(_, _, b)
        b.CurrentOrders = { order("operateweaponsholdfire", gun_b) }
    end)
    expect("order not heard, already holding this gun", false, function(_, _, b)
        b.CurrentOrders = { order("operateweaponsholdfire", gun_a, periscope_a) }
        b.CanHearCharacter = function() return false end
    end)
    expect("accepted order replaced by a copy of another priority", true, function(_, p, b)
        p.order.OrderGiver = new_bot(57, {})
        b.CanHearCharacter = function(_, giver) return giver == p.order.OrderGiver end
        b.CurrentOrders = { order("operateweaponsholdfire", gun_a, periscope_a, 2) }
    end)
    expect("order not heard, on Operate Weapons on this gun", false, function(_, _, b)
        b.CurrentOrders = { order("operateweapons", gun_a, periscope_a) }
    end)
    expect("another order for a bot that holds the gun", false, function(_, _, b)
        table.insert(b.CurrentOrders, order("operateweaponsholdfire", gun_a, periscope_a))
    end, "repairsystems")
    expect("teammate with another order on the gun", false, function(o)
        o.CurrentOrders = { with_dismissal(order("repairsystems", gun_a)) }
    end)
    local both_orders = other_gunner(56, gun_a)
    expect("the bot's own Operate Weapons order", true, function(_, p, b)
        table.insert(both_orders.CurrentOrders, 1, p.order)
        b.CurrentOrders = both_orders.CurrentOrders
        b.SetOrder = both_orders.SetOrder
        b.set_orders = both_orders.set_orders
    end)
    eq("the bot's own Operate Weapons order is kept", #both_orders.CurrentOrders, 2)
    expect("no target", false, function(_, p) p.order.TargetEntity = nil end)
    expect("no order", false, function(_, p) p.order = nil end)
    expect("vanilla order given", false, nil, "operateweapons")
    Game.IsMultiplayer = true
    expect("multiplayer client", false)
    CLIENT = nil
    expect("server", true)
    CLIENT = true
    Game.IsMultiplayer = false

    -- One teammate that raises gets an error line and does not stop the next one.
    clock = 5000
    printed = {}
    print = function(line) printed[#printed + 1] = line end
    local second = other_gunner(53, gun_a)
    local broken = expect("a teammate that raises", false, function(o)
        o.SetOrder = function() error("set boom") end
        Character.CharacterList[3] = second
    end)
    print = real_print
    eq("the broken teammate keeps its order", #broken.CurrentOrders, 1)
    eq("the next teammate is still dismissed", #second.CurrentOrders, 0)
    check("the failure is reported", #printed == 1
        and string.find(printed[1], "[HoldFire] error in other gunner:", 1, true) == 1, tostring(printed[1]))

    -- A changed order is seen at once by the held-gun check, not after its reuse time.
    clock = 6000
    local new_holder = new_bot(54, {})
    new_holder.TeamID = 1
    local sent = other_gunner(55, gun_a)
    sent.CurrentOrders[1].OrderGiver = sent
    Character = { CharacterList = { new_holder, sent } }
    sent.keys.Shoot = true
    call(after_op, turret_a, { character = sent })
    eq("nobody holds the gun yet: Shoot stays", sent.keys.Shoot, true)
    local hold = order("operateweaponsholdfire", gun_a, periscope_a)
    new_holder.CurrentOrders = { hold }
    call(patch, new_holder, { order = hold, isNewOrder = false, speak = false, force = true })
    call(after_op, turret_a, { character = sent })
    eq("held in the same tick: Shoot cleared", sent.keys.Shoot, false)
    Character = nil
end
hold_fire_given_to_another_bot()
end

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
TextManager.Get = function(key) return { Value = texts[key] or "" } end

-- Speak failing for one tick: nothing is recorded, so the next tick on the same target speaks.
local flaky = new_bot(24, { order("operateweaponsholdfire", gun_a, periscope_a) })
local working_speak = flaky.Speak
flaky.Speak = function() error("speak boom") end
printed = {}
print = function(line) printed[#printed + 1] = line end
clock = 700
flaky.keys.Shoot = true
call(after_op, turret_a, { character = flaky })
print = real_print
eq("Speak error: Shoot still cleared", flaky.keys.Shoot, false)
eq("Speak error: one callout error line", #printed, 1)
flaky.Speak = working_speak
clock = 700.1
flaky.keys.Shoot = true
call(after_op, turret_a, { character = flaky })
eq("Speak recovered on the same target: speaks on the next tick", #flaky.spoken, 1)

-- A bot that cannot speak (SpeechImpediment >= 100) still holds, says nothing and records nothing.
local gagged = new_bot(25, { order("operateweaponsholdfire", gun_a, periscope_a) })
gagged.SpeechImpediment = 100
clock = 720
gagged.keys.Shoot = true
call(after_op, turret_a, { character = gagged })
eq("speech impeded: Shoot cleared", gagged.keys.Shoot, false)
eq("speech impeded: nothing said", #gagged.spoken, 0)
gagged.SpeechImpediment = 0
clock = 720.1
gagged.keys.Shoot = true
call(after_op, turret_a, { character = gagged })
eq("speech impeded: nothing recorded, so it speaks once it can", #gagged.spoken, 1)

-- currentTarget.ID raising: a rate-limited error line, and identity falls back to SelectedAiTarget.
local id_bot = new_bot(26, { order("operateweaponsholdfire", gun_a, periscope_a) })
local turret_bad_id = {
    Item = gun_a, User = id_bot, currentTarget = setmetatable({}, { __index = function() error("id boom") end }),
}
printed = {}
print = function(line) printed[#printed + 1] = line end
clock = 800
id_bot.keys.Shoot = true
call(after_op, turret_bad_id, { character = id_bot })
eq("target id error: callout still made", #id_bot.spoken, 1)
eq("target id error: one error line", #printed, 1)
check("target id error: line names the target id", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] error in turret target:", 1, true) == 1, tostring(printed[1]))
clock = 804
id_bot.keys.Shoot = true
call(after_op, turret_bad_id, { character = id_bot })
eq("target id error: same selected target, no rule (a)", #id_bot.spoken, 1)
id_bot.AIController = { SelectedAiTarget = { Entity = { ID = 79 } } }
clock = 805
id_bot.keys.Shoot = true
call(after_op, turret_bad_id, { character = id_bot })
eq("target id error: a new selected target triggers rule (a)", #id_bot.spoken, 2)
eq("target id error: repeat within 10 s is muted", #printed, 1)
print = real_print

-- Fallback when currentTarget cannot be made readable: identity comes from SelectedAiTarget.
local working_user_data = LuaUserData
LuaUserData = {
    RegisterType = working_user_data.RegisterType,
    MakeFieldAccessible = function() error("no such field") end,
}
printed = {}
print = function(line) printed[#printed + 1] = line end
dofile(mod_lua_dir .. "/Autorun/holdfire.lua")
print = real_print
LuaUserData = working_user_data
eq("fallback: one line about the target, then the load line", table.concat(printed, "|"),
    "[HoldFire] turret target not readable; target changes in the same direction may be called late"
    .. "|[HoldFire] loaded: hold fire active (v0.2.3)")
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

-- Loads that fail. Each swaps the stubs it needs and restores them.
local function load_counting(fail_second_patch)
    local calls = {}
    printed = {}
    Hook.Patch = function(identifier)
        calls[#calls + 1] = identifier
        if fail_second_patch and #calls == 2 then
            error("no such method")
        end
    end
    Hook.Add = function(event_name, identifier) calls[#calls + 1] = event_name .. "/" .. identifier end
    print = function(line) printed[#printed + 1] = line end
    dofile(mod_lua_dir .. "/Autorun/holdfire.lua")
    print = real_print
    Hook.Patch = stub_patch
    Hook.Add = stub_add
    return calls
end

-- require failure: the logic module is missing.
local logic_name = "HoldFire.holdfire_logic"
package.loaded[logic_name] = nil
package.preload[logic_name] = function() error("module not found") end
local calls = load_counting(false)
package.preload[logic_name] = nil
package.loaded[logic_name] = logic
eq("require failure: no Hook.Patch or Hook.Add calls", #calls, 0)
eq("require failure: one line", #printed, 1)
check("require failure: the line is a [HoldFire] line", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] could not load holdfire_logic", 1, true) == 1, tostring(printed[1]))

-- A Hook.Patch failure on the second registration: one line naming it, and the mute is never registered.
calls = load_counting(true)
eq("patch failure: registrations stop at the failure", table.concat(calls, ","),
    "holdfire.trylaunch.before,holdfire.crewaioperate.after")
eq("patch failure: one line", #printed, 1)
check("patch failure: the line names the failed registration and says the guard is on", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] could not register CrewAIOperate after:", 1, true) == 1
    and string.find(printed[1], "firing protection is active", 1, true) ~= nil, tostring(printed[1]))

-- Part 3: the Weapons free key -----------------------------------------------------------------------------

-- 3a: pure logic.
local globals_before_wf = global_names()
local wf = require("HoldFire.weaponsfree_logic")
eq("weaponsfree logic leaks no globals", new_globals(globals_before_wf), "")

local function set_text(set)
    local keys = {}
    for key in pairs(set) do
        keys[#keys + 1] = tostring(key)
    end
    table.sort(keys)
    return table.concat(keys, ",")
end

local function keys_of(entries)
    local keys = {}
    for _, e in ipairs(entries) do
        keys[#keys + 1] = e.key
    end
    return table.concat(keys, ",")
end

eq("exempt list: trimmed, lower case, empty parts dropped", set_text(wf.parse_exempt_list(" MyGun , other_gun,,  ")),
    "mygun,other_gun")
eq("exempt list: nil is empty", set_text(wf.parse_exempt_list(nil)), "")
eq("exempt list: empty text is empty", set_text(wf.parse_exempt_list("")), "")
local ticked_rail = { railgun = true }
local other_mod = wf.parse_exempt_list("ModGun")
eq("exempt: ticked", wf.is_exempt("railgun", ticked_rail, other_mod), true)
eq("exempt: ticked, id in another case with spaces", wf.is_exempt(" RailGun ", ticked_rail, other_mod), true)
eq("exempt: in ExemptOther, other case", wf.is_exempt("MODGUN", ticked_rail, other_mod), true)
eq("exempt: neither", wf.is_exempt("coilgun", ticked_rail, other_mod), false)
eq("exempt: no id", wf.is_exempt(nil, ticked_rail, other_mod), false)

local function gun_entry(key, turret_id, order_id)
    return { key = key, turret_id = turret_id, order_id = order_id }
end
local function none_exempt()
    return false
end
local function rail_exempt(id)
    return id == "railgun"
end
local HOLD, VANILLA = "operateweaponsholdfire", "operateweapons"

eq("action: one hold fire gun gives Weapons free",
    wf.choose_action({ gun_entry("1:1", "coilgun", VANILLA), gun_entry("2:2", "coilgun", HOLD) }, none_exempt),
    "weaponsfree")
eq("action: only vanilla gives Hold fire",
    wf.choose_action({ gun_entry("1:1", "coilgun", VANILLA) }, none_exempt), "holdfire")
eq("action: no gunners gives Hold fire", wf.choose_action({}, none_exempt), "holdfire")
eq("action: hold fire only on an exempt gun gives Hold fire",
    wf.choose_action({ gun_entry("1:1", "railgun", HOLD), gun_entry("2:2", "coilgun", VANILLA) }, rail_exempt),
    "holdfire")

-- A gunner's gun: the target of its highest-priority gun order (wf.top_gun_order); other orders are ignored.
local function prio(id, priority, gun_id)
    return { id = id, ManualPriority = priority, gun = gun_id }
end
local function prio_id(entry)
    return entry.id
end
local function top_gun(orders)
    local top = wf.top_gun_order(orders, prio_id)
    return top and (top.id .. "@" .. top.ManualPriority .. (top.gun and (":" .. top.gun) or "")) or "none"
end
eq("gun orders: both kinds count", tostring(wf.is_gun_order_id(HOLD)) .. "," .. tostring(wf.is_gun_order_id(VANILLA))
    .. "," .. tostring(wf.is_gun_order_id("fixleaks")), "true,true,false")
eq("top gun order: highest gun order, list order does not matter",
    top_gun({ prio("fixleaks", 1), prio(VANILLA, 2, 51), prio(HOLD, 3, 50) }), HOLD .. "@3:50")
eq("top gun order: Fix leaks on top is ignored, Hold fire below counts",
    top_gun({ prio("fixleaks", 3), prio(HOLD, 2, 50) }), HOLD .. "@2:50")
eq("top gun order: two gun orders under a non-gun one, the higher one is used",
    top_gun({ prio("fixleaks", 5), prio(VANILLA, 1, 51), prio(HOLD, 2, 50) }), HOLD .. "@2:50")
eq("top gun order: tie keeps the first (the game keeps the list sorted)",
    top_gun({ prio(VANILLA, 3, 51), prio(HOLD, 3, 50) }), VANILLA .. "@3:51")
eq("top gun order: non-gun orders only gives none", top_gun({ prio("fixleaks", 3), prio("pumpwater", 2) }), "none")
eq("top gun order: no orders", top_gun({}), "none")
eq("top gun order: nil list", top_gun(nil), "none")

-- Bot 5 has gun orders on two guns: entry "5:50" is the gun of its top gun order, so the other never appears.
-- Case 1, top on the hold gun (hold@3 on 50, vanilla@2 on 51): Weapons free switches gun 50.
-- Case 2, top on the vanilla gun (vanilla@3 on 50, hold@2 on 51): Weapons free skips it, Hold fire switches it.
local before_free = {
    gun_entry("1:10", "coilgun", HOLD),
    gun_entry("2:20", "railgun", HOLD),
    gun_entry("3:30", "chaingun", VANILLA),
    gun_entry("4:40", "flakcannon", HOLD),
    gun_entry("5:50", "coilgun", HOLD),
}
local planned, to_id = wf.plan(before_free, "weaponsfree", "AllGunners", {}, rail_exempt)
eq("plan Weapons free: non-exempt Hold fire guns, the multi-gun bot on its top gun order's gun", keys_of(planned),
    "1:10,4:40,5:50")
local top_on_vanilla = { gun_entry("5:50", "coilgun", VANILLA) }
eq("action: multi-gun bot with vanilla on top does not count for Weapons free",
    wf.choose_action(top_on_vanilla, none_exempt), "holdfire")
eq("plan Weapons free: multi-gun bot with vanilla on top is skipped",
    keys_of((wf.plan(top_on_vanilla, "weaponsfree", "AllGunners", {}, none_exempt))), "")
eq("plan Hold fire: multi-gun bot with vanilla on top switches that gun",
    keys_of((wf.plan(top_on_vanilla, "holdfire", "AllGunners", {}, none_exempt))), "5:50")
eq("plan Hold fire: multi-gun bot with hold fire on top is skipped",
    keys_of((wf.plan({ gun_entry("5:50", "coilgun", HOLD) }, "holdfire", "AllGunners", {}, none_exempt))), "")
eq("plan Weapons free: new order is vanilla", to_id, VANILLA)
planned = wf.plan(before_free, "weaponsfree", "OnlySwitched", {}, rail_exempt)
eq("plan Weapons free: the same in OnlySwitched mode", keys_of(planned), "1:10,4:40,5:50")

local after_free = {
    gun_entry("1:10", "coilgun", VANILLA),
    gun_entry("2:20", "railgun", VANILLA),
    gun_entry("3:30", "chaingun", VANILLA),
    gun_entry("4:40", "flakcannon", HOLD),
    gun_entry("6:60", "pulselaser", VANILLA),
}
local switched_set = { ["1:10"] = true, ["2:20"] = true, ["4:40"] = true, ["9:90"] = true }
planned, to_id = wf.plan(after_free, "holdfire", "AllGunners", switched_set, rail_exempt)
eq("plan Hold fire, AllGunners: every non-exempt vanilla gun, hand-set ones too", keys_of(planned), "1:10,3:30,6:60")
eq("plan Hold fire: new order is Hold fire", to_id, HOLD)
planned = wf.plan(after_free, "holdfire", "SomethingElse", switched_set, rail_exempt)
eq("plan Hold fire, unknown mode acts as AllGunners", keys_of(planned), "1:10,3:30,6:60")
planned = wf.plan(after_free, "holdfire", "OnlySwitched", switched_set, rail_exempt)
eq("plan Hold fire, OnlySwitched: switched, still vanilla, not exempt", keys_of(planned), "1:10")
planned = wf.plan(after_free, "holdfire", "OnlySwitched", {}, rail_exempt)
eq("plan Hold fire, OnlySwitched with an empty list: nothing", keys_of(planned), "")

eq("next switched: Weapons free records what it switched",
    set_text(wf.next_switched("weaponsfree", { gun_entry("1:10"), gun_entry("4:40") }, {})), "1:10,4:40")
eq("next switched: a later Weapons free press adds to the list",
    set_text(wf.next_switched("weaponsfree", { gun_entry("3:30") }, { ["1:10"] = true, ["4:40"] = true })),
    "1:10,3:30,4:40")
eq("next switched: Hold fire removes only the keys it switched back",
    set_text(wf.next_switched("holdfire", { gun_entry("1:10") }, { ["1:10"] = true, ["4:40"] = true })), "4:40")
eq("next switched: Hold fire that switched nothing keeps the list",
    set_text(wf.next_switched("holdfire", {}, { ["1:10"] = true, ["4:40"] = true })), "1:10,4:40")
local previous_list = { ["1:10"] = true }
wf.next_switched("weaponsfree", { gun_entry("3:30") }, previous_list)
eq("next switched: the previous list is not changed in place", set_text(previous_list), "1:10")

local player_key, chorus_key = wf.line_keys("weaponsfree")
eq("lines: Weapons free", player_key .. "," .. chorus_key, "holdfire.weaponsfree,dialogfireturret")
player_key, chorus_key = wf.line_keys("holdfire")
eq("lines: Hold fire", player_key .. "," .. chorus_key, "holdfire.holdfireall,dialogaffirmative")

local randoms = { 0, 0.5, 0.999 }
local next_random = 0
local delays = wf.chorus_delays(3, function()
    next_random = next_random + 1
    return randoms[next_random]
end)
check("chorus delays: first at 0.5 s", math.abs(delays[1] - 0.5) < 1e-9, tostring(delays[1]))
check("chorus delays: then 1.5 s later", math.abs(delays[2] - 2.0) < 1e-9, tostring(delays[2]))
check("chorus delays: then just under 2.5 s later", math.abs(delays[3] - 4.498) < 1e-9, tostring(delays[3]))
eq("chorus delays: none for no bots", #wf.chorus_delays(0, math.random), 0)

eq("turret ids: 6 vanilla and 5 Home & Harbor", #wf.TURRET_IDS, 11)

-- 3b: the game glue (Lua/Autorun/weaponsfree.lua) against stubs.

-- A C# List<Identifier> mirror: 0-based IndexOf and Insert, as JobPrefab.AppropriateOrders is (JobPrefab.cs:166).
local function cs_list(items)
    local list = { items = items }
    function list:Contains(x)
        return self:IndexOf(x) >= 0
    end
    function list:IndexOf(x)
        for i, v in ipairs(self.items) do
            if v == x then
                return i - 1
            end
        end
        return -1
    end
    function list:Insert(index, x)
        table.insert(self.items, index + 1, x)
    end
    function list:RemoveAt(index)
        table.remove(self.items, index + 1)
    end
    return list
end

local function make_order(id, target, component, giver, priority, option)
    local o = {
        Identifier = { Value = id },
        Option = option,
        TargetEntity = target,
        TargetItemComponent = component,
        OrderGiver = giver,
        ManualPriority = priority,
    }
    function o:WithManualPriority(p)
        return make_order(self.Identifier.Value, self.TargetEntity, self.TargetItemComponent, self.OrderGiver, p,
            self.Option)
    end
    function o:WithOrderGiver(g)
        return make_order(self.Identifier.Value, self.TargetEntity, self.TargetItemComponent, g, self.ManualPriority,
            self.Option)
    end
    function o:GetDismissal()
        return make_order("dismissed", self.TargetEntity, self.TargetItemComponent, self.OrderGiver,
            self.ManualPriority, self.Identifier.Value)
    end
    return o
end

-- Mirror of how Character.SetOrder changes CurrentOrders: RemoveDuplicateOrders then AddCurrentOrder
-- (Character.cs:4516-4517, 4538-4607). Not mirrored: AutoDismiss of other characters' orders (:4468-4513), the
-- hearing check (:4462), talents (:4519-4529), the AI objective (:4531-4534) and the crew list icons.
local function mirror_set_order(orders, new_order)
    local id = new_order.Identifier.Value
    local removed
    for i = #orders, 1, -1 do
        if orders[i].Identifier.Value == id then
            removed = orders[i].ManualPriority
            table.remove(orders, i)
            break
        end
    end
    if removed ~= nil then
        for i, o in ipairs(orders) do
            if o.ManualPriority < removed then
                orders[i] = o:WithManualPriority(o.ManualPriority + 1)
            end
        end
    end
    if id == "dismissed" then
        for i, o in ipairs(orders) do
            if o.Identifier.Value == new_order.Option then
                local dismissed_priority = o.ManualPriority
                table.remove(orders, i)
                for j, other in ipairs(orders) do
                    if other.ManualPriority < dismissed_priority then
                        orders[j] = other:WithManualPriority(other.ManualPriority + 1)
                    end
                end
                return
            end
        end
        return
    end
    for i, o in ipairs(orders) do
        if o.ManualPriority <= new_order.ManualPriority then
            orders[i] = o:WithManualPriority(o.ManualPriority - 1)
        end
    end
    for i = #orders, 1, -1 do
        if orders[i].ManualPriority <= 0 then
            table.remove(orders, i)
        end
    end
    orders[#orders + 1] = new_order
    table.sort(orders, function(x, y) return x.ManualPriority > y.ManualPriority end)
end

local function speaker(character)
    character.spoken = {}
    function character:Speak(text, message_type, delay, identifier, min_duration)
        self.spoken[#self.spoken + 1] = {
            text = text, message_type = message_type, delay = delay,
            identifier = identifier, min_duration = min_duration,
        }
    end
    return character
end

local function crew_bot(id, orders)
    local bot = speaker({ ID = id, IsBot = true, IsDead = false, TeamID = 1, CurrentOrders = orders, set_calls = {} })
    function bot:SetOrder(given, is_new_order, speak, force)
        self.set_calls[#self.set_calls + 1] = {
            id = given.Identifier.Value, option = given.Option, priority = given.ManualPriority,
            target = given.TargetEntity, giver = given.OrderGiver,
            is_new_order = is_new_order, speak = speak, force = force,
        }
        if self.fail_on == given.Identifier.Value then
            error("SetOrder boom")
        end
        mirror_set_order(self.CurrentOrders, given)
        -- SetOrder raising after it changed the list (Character.cs:4516-4535).
        if self.fail_after == given.Identifier.Value then
            error("SetOrder late boom")
        end
    end
    return bot
end

local function gun(id, identifier)
    return { ID = id, Prefab = { Identifier = { Value = identifier } } }
end

local function stack(bot)
    local parts = {}
    for _, o in ipairs(bot.CurrentOrders) do
        parts[#parts + 1] = o.Identifier.Value .. "@" .. o.ManualPriority
            .. (o.TargetEntity and (":" .. o.TargetEntity.ID) or "")
    end
    return table.concat(parts, ",")
end

local coil1, rail1, chain1, flak1 = gun(1001, "coilgun"), gun(1002, "railgun"), gun(1003, "chaingun"),
    gun(1004, "flakcannon")
local coil2, coil3, mod1 = gun(1005, "coilgun"), gun(1006, "coilgun"), gun(1007, "ModGun")
local h_gun1, h_gun2 = gun(1008, "pulselaser"), gun(1009, "pulselaser")
local turret_component = { name = "Turret" }

local wf_player = speaker({ ID = 1, IsBot = false, IsDead = false, TeamID = 1 })
local bot_a = crew_bot(11, {
    make_order(HOLD, coil1, turret_component, wf_player, 3),
    make_order("fixleaks", nil, nil, nil, 2),
    make_order("pumpwater", nil, nil, nil, 1),
})
local bot_b = crew_bot(12, { make_order(HOLD, rail1, turret_component, wf_player, 3) })
local bot_c = crew_bot(13, { make_order(VANILLA, chain1, turret_component, wf_player, 3) })
local bot_d = crew_bot(14, { make_order(HOLD, flak1, turret_component, wf_player, 3) })
local enemy = crew_bot(15, { make_order(HOLD, coil2, turret_component, nil, 3) })
enemy.TeamID = 2
local dead = crew_bot(16, { make_order(HOLD, coil2, turret_component, wf_player, 3) })
dead.IsDead = true
local not_bot = crew_bot(17, { make_order(HOLD, coil3, turret_component, wf_player, 3) })
not_bot.IsBot = false
-- Gun orders on two guns. The gun that counts is the target of the bot's highest-priority gun order.
-- H: Hold fire on top (gun 1008), vanilla below (1009). H2: vanilla on top (1010), Hold fire below (1011).
local bot_h = crew_bot(18, {
    make_order(HOLD, h_gun1, turret_component, wf_player, 3),
    make_order(VANILLA, h_gun2, turret_component, wf_player, 2),
})
local h_gun3, h_gun4, coil4 = gun(1010, "pulselaser"), gun(1011, "pulselaser"), gun(1012, "coilgun")
local bot_h2 = crew_bot(23, {
    make_order(VANILLA, h_gun3, turret_component, wf_player, 3),
    make_order(HOLD, h_gun4, turret_component, wf_player, 2),
})
-- K: Hold fire under a Fix leaks order; the gun order is what an idle Fix leaks leaves it doing, so it counts.
local bot_k = crew_bot(24, {
    make_order("fixleaks", nil, nil, nil, 3),
    make_order(HOLD, coil4, turret_component, wf_player, 2),
})
-- N: no gun order at all. T: a Hold fire order with no target.
local bot_n = crew_bot(25, { make_order("fixleaks", nil, nil, nil, 3) })
local bot_t = crew_bot(26, { make_order(HOLD, nil, turret_component, wf_player, 3) })

local function key_setting()
    local key = { hit = false }
    function key:IsHit()
        return self.hit
    end
    return key
end

local wf_settings
local function reset_settings()
    wf_settings = {
        WeaponsFreeKey = key_setting(),
        Chorus = { Value = true },
        SwitchBack = { Value = "AllGunners" },
        ExemptOther = { Value = "" },
    }
    for _, id in ipairs(wf.TURRET_IDS) do
        wf_settings["Exempt_" .. id] = { Value = false }
    end
end
reset_settings()

local config_lookups = {}
local wf_texts = {
    ["holdfire.weaponsfree"] = "Weapons free!",
    ["holdfire.holdfireall"] = "All guns, hold fire!",
    dialogfireturret = "Firing!",
    dialogaffirmative = "Aye!",
}
local order_constructions = {}
local function job(identifier, job_orders)
    return { Identifier = { Value = identifier }, AppropriateOrders = cs_list(job_orders) }
end
local security_job = job("securityofficer", { VANILLA, "fightintruders" })
local captain_job = job("captain", { "steer" })

TextManager.Get = function(key) return { Value = wf_texts[key] or texts[key] or "" } end
Game.IsSingleplayer = true
Game.Paused = false
GUI = { KeyboardDispatcher = { Subscriber = nil }, InputBlockingMenuOpen = false }
Character = {
    CharacterList = { wf_player, bot_a, bot_b, bot_c, bot_d, enemy, dead, not_bot, bot_h, bot_h2, bot_k, bot_n, bot_t },
    Controlled = wf_player,
}
OrderPrefab = { Prefabs = { [VANILLA] = { id = VANILLA }, [HOLD] = { id = HOLD } } }
Order = setmetatable({}, {
    __call = function(_, prefab, target, component, giver)
        order_constructions[#order_constructions + 1] = { prefab = prefab, target = target, component = component,
            giver = giver }
        return make_order(prefab.id, target, component, giver, 0)
    end,
})
JobPrefab = { Prefabs = { security_job, captain_job } }
SettingBase = { Boolean = "ISettingBase<bool>", String = "ISettingBase<string>" }
SettingList = { String = "ISettingList<string>" }
SettingControl = "ISettingControl"
-- The settings belong to the package filelist.xml names; the stub package carries that name.
local package_name = (function()
    local file = assert(io.open(script_dir .. "/../HoldFire/filelist.xml", "r"))
    local text = file:read("*a")
    file:close()
    return text:match('<contentpackage[^>]-%sname="([^"]*)"')
end)()
eq("filelist package name", package_name, "Hold Fire - Turret Orders")
-- The Weapons free key's default must not be a key the game binds by default, or one press does both. The keys of
-- KeyMapping.DefaultsQwerty (GameSettings.cs, 1.15.41.0) and the inventory slots (D0-D9), without the mouse buttons.
do
    local GAME_DEFAULT_KEYS = {
        "LeftShift", "LeftControl", "LeftAlt", "Space", "Tab", "W", "A", "S", "D", "Q", "E", "R", "T", "G", "H",
        "Z", "X", "C", "V", "B", "N", "M", "D0", "D1", "D2", "D3", "D4", "D5", "D6", "D7", "D8", "D9",
    }
    local default_key = (function()
        local file = assert(io.open(script_dir .. "/../HoldFire/Config/Settings.xml", "r"))
        local text = file:read("*a")
        file:close()
        return text:match('<Setting Name="WeaponsFreeKey" Type="control" Value="([^"]*)"')
    end)()
    eq("weapons free key default", default_key, "I")
    for _, game_key in ipairs(GAME_DEFAULT_KEYS) do
        check("weapons free key default is not the game's " .. game_key, default_key ~= game_key)
    end
end
ContentPackageManager = { EnabledPackages = { All = { { Name = "Other Mod" }, { Name = package_name } } } }
local package_hold_fire = ContentPackageManager.EnabledPackages.All[2]
ConfigService = {
    TryGetConfig = function(kind, package, name)
        config_lookups[#config_lookups + 1] = name .. "=" .. tostring(kind)
            .. (package == package_hold_fire and "" or " (wrong package)")
        local setting = wf_settings[name]
        if setting == nil then
            return false, nil
        end
        return true, setting
    end,
}

local THINK_ID = "think/holdfire.weaponsfree.think"
local ROUND_END_ID = "roundEnd/holdfire.weaponsfree.roundend"
local STOP_ID = "stop/holdfire.weaponsfree.ring"

local function load_weapons_free()
    hook_adds[THINK_ID] = nil
    hook_adds[ROUND_END_ID] = nil
    hook_adds[STOP_ID] = nil
    printed = {}
    print = function(line) printed[#printed + 1] = line end
    dofile(mod_lua_dir .. "/Autorun/weaponsfree.lua")
    print = real_print
    return hook_adds[THINK_ID], hook_adds[ROUND_END_ID]
end

local globals_before_wf_hooks = global_names()
local think, wf_round_end = load_weapons_free()
eq("weaponsfree file creates no globals", new_globals(globals_before_wf_hooks), "")
eq("load: one line, key ready", table.concat(printed, "|"), "[HoldFire] weapons free key ready")
check("think hook registered", think ~= nil)
check("roundEnd hook registered", wf_round_end ~= nil)
check("stop hook registered", hook_adds[STOP_ID] ~= nil)
eq("settings looked up with their types, in the filelist's package", table.concat(config_lookups, ",", 1, 5),
    "WeaponsFreeKey=ISettingControl,Chorus=ISettingBase<bool>,SwitchBack=ISettingList<string>,"
    .. "ExemptOther=ISettingBase<string>,Exempt_chaingun=ISettingBase<bool>")
eq("settings: 4 plus 11 turret checkboxes", #config_lookups, 15)
eq("ring: Hold fire right after Operate Weapons", table.concat(security_job.AppropriateOrders.items, ","),
    VANILLA .. "," .. HOLD .. ",fightintruders")
eq("ring: a job without Operate Weapons is unchanged", table.concat(captain_job.AppropriateOrders.items, ","),
    "steer")
think, wf_round_end = load_weapons_free()
eq("ring: a reload inserts nothing more", table.concat(security_job.AppropriateOrders.items, ","),
    VANILLA .. "," .. HOLD .. ",fightintruders")
eq("reload: the key is ready again", table.concat(printed, "|"), "[HoldFire] weapons free key ready")

local function press()
    wf_settings.WeaponsFreeKey.hit = true
    printed = {}
    print = function(line) printed[#printed + 1] = line end
    think()
    print = real_print
    wf_settings.WeaponsFreeKey.hit = false
end

local function clear_calls()
    for _, c in ipairs(Character.CharacterList) do
        c.spoken = {}
        c.set_calls = {}
    end
    order_constructions = {}
end

-- Press 1, Weapons free, railgun exempt, chorus on.
wf_settings.Exempt_railgun.Value = true
clear_calls()
press()
eq("Weapons free: A's hold fire becomes vanilla on the same gun, stack and priorities kept", stack(bot_a),
    "operateweapons@3:1001,fixleaks@2,pumpwater@1")
eq("Weapons free: D switched", stack(bot_d), "operateweapons@3:1004")
eq("Weapons free: exempt railgun stays on hold", stack(bot_b), "operateweaponsholdfire@3:1002")
eq("Weapons free: vanilla gunner untouched", #bot_c.set_calls, 0)
eq("Weapons free: other team, dead and player-controlled untouched",
    #enemy.set_calls + #dead.set_calls + #not_bot.set_calls, 0)
eq("Weapons free, two guns, Hold fire on top: that gun switches, the game drops the other vanilla order",
    stack(bot_h), "operateweapons@3:1008")
eq("Weapons free, two guns, vanilla on top: skipped", #bot_h2.set_calls, 0)
eq("Weapons free, Hold fire under Fix leaks: switched, Fix leaks stays on top at its priority", stack(bot_k),
    "fixleaks@3,operateweapons@2:1012")
eq("Weapons free: a bot with no gun order is skipped", #bot_n.set_calls, 0)
eq("Weapons free: a gun order with no target is skipped", #bot_t.set_calls .. "," .. stack(bot_t),
    "0,operateweaponsholdfire@3")
eq("switch: two SetOrder calls for A", #bot_a.set_calls, 2)
local dismissal_call, new_call = bot_a.set_calls[1], bot_a.set_calls[2]
eq("switch: old order dismissed first", dismissal_call.id .. ":" .. tostring(dismissal_call.option),
    "dismissed:" .. HOLD)
eq("switch: dismissal keeps the old priority", dismissal_call.priority, 3)
check("switch: dismissal given by the player", dismissal_call.giver == wf_player)
eq("switch: then the vanilla order at the old priority", new_call.id .. "@" .. new_call.priority, VANILLA .. "@3")
check("switch: on the same gun", new_call.target == coil1)
for i, c in ipairs(bot_a.set_calls) do
    eq("switch call " .. i .. ": isNewOrder false", c.is_new_order, false)
    eq("switch call " .. i .. ": speak false", c.speak, false)
    eq("switch call " .. i .. ": force true", c.force, true)
end
eq("order built from the vanilla prefab, the old target and component, the player as giver",
    order_constructions[1] and (order_constructions[1].prefab.id .. ":" .. order_constructions[1].target.ID),
    VANILLA .. ":1001")
check("order component and giver", order_constructions[1].component == turret_component
    and order_constructions[1].giver == wf_player)
eq("Weapons free: the player says one line", #wf_player.spoken, 1)
eq("Weapons free: the line", wf_player.spoken[1] and wf_player.spoken[1].text, "Weapons free!")
local player_line = wf_player.spoken[1]
eq("player line: no delay, own id, kept every time", player_line and (player_line.delay .. ","
    .. player_line.identifier .. "," .. player_line.min_duration), "0,holdfirecommand,0")
eq("chorus: A says one line", #bot_a.spoken, 1)
eq("chorus: D says one line", #bot_d.spoken, 1)
eq("chorus: B and C silent", #bot_b.spoken + #bot_c.spoken, 0)
eq("chorus: firing line", bot_a.spoken[1] and bot_a.spoken[1].text, "Firing!")
eq("chorus: own speech id, not fireturret", bot_a.spoken[1] and bot_a.spoken[1].identifier, "holdfirechorus")
eq("chorus: min duration 0", bot_a.spoken[1] and bot_a.spoken[1].min_duration, 0)
local delay_a, delay_d = bot_a.spoken[1].delay, bot_d.spoken[1].delay
check("chorus: first line 0.5 to 2.5 s after the player", delay_a >= 0.5 and delay_a <= 2.5, tostring(delay_a))
check("chorus: next line 0.5 to 2.5 s later", delay_d - delay_a >= 0.5 and delay_d - delay_a <= 2.5,
    tostring(delay_d - delay_a))
eq("Weapons free: nothing printed", #printed, 0)

-- Press 2, Hold fire, AllGunners: every non-exempt vanilla gunner, the hand-set C too.
clear_calls()
press()
eq("Hold fire: A back on hold, stack and priorities kept", stack(bot_a),
    "operateweaponsholdfire@3:1001,fixleaks@2,pumpwater@1")
eq("Hold fire: hand-set C switched too (AllGunners)", stack(bot_c), "operateweaponsholdfire@3:1003")
eq("Hold fire: D back on hold", stack(bot_d), "operateweaponsholdfire@3:1004")
eq("Hold fire: B untouched", #bot_b.set_calls, 0)
eq("Hold fire, two guns: H back on hold on its top gun", stack(bot_h), "operateweaponsholdfire@3:1008")
eq("Hold fire, two guns, vanilla on top: switched, the game drops the other Hold fire order", stack(bot_h2),
    "operateweaponsholdfire@3:1010")
eq("Hold fire: K back on hold under Fix leaks", stack(bot_k), "fixleaks@3,operateweaponsholdfire@2:1012")
Character.CharacterList = { wf_player, bot_a, bot_b, bot_c, bot_d, enemy, dead, not_bot }
eq("Hold fire: the player's line", wf_player.spoken[1] and wf_player.spoken[1].text, "All guns, hold fire!")
eq("Hold fire: chorus from A, C and D", #bot_a.spoken + #bot_c.spoken + #bot_d.spoken, 3)
eq("Hold fire: chorus line", bot_c.spoken[1] and bot_c.spoken[1].text, "Aye!")

-- OnlySwitched: press 3 frees A, C and D; then C is changed by hand and a new gunner I is set by hand.
wf_settings.SwitchBack.Value = "OnlySwitched"
local bot_i = crew_bot(19, { make_order(VANILLA, coil3, turret_component, wf_player, 3) })
clear_calls()
press()
eq("OnlySwitched, Weapons free: A, C and D switched", stack(bot_a) .. "|" .. stack(bot_c) .. "|" .. stack(bot_d),
    "operateweapons@3:1001,fixleaks@2,pumpwater@1|operateweapons@3:1003|operateweapons@3:1004")
-- C moved by hand to another gun.
bot_c.CurrentOrders = { make_order(VANILLA, coil2, turret_component, wf_player, 3) }
Character.CharacterList[#Character.CharacterList + 1] = bot_i
clear_calls()
press()
eq("OnlySwitched, Hold fire: A and D, which the key switched", stack(bot_a) .. "|" .. stack(bot_d),
    "operateweaponsholdfire@3:1001,fixleaks@2,pumpwater@1|operateweaponsholdfire@3:1004")
eq("OnlySwitched, Hold fire: C on another gun and hand-set I untouched", #bot_c.set_calls + #bot_i.set_calls, 0)
eq("OnlySwitched, Hold fire: the player's line", wf_player.spoken[1] and wf_player.spoken[1].text,
    "All guns, hold fire!")

-- OnlySwitched after roundEnd: the list is gone, so a Hold fire press switches nothing and says nothing.
clear_calls()
press() -- Weapons free for A and D
eq("OnlySwitched: A and D freed again", stack(bot_d), "operateweapons@3:1004")
wf_round_end()
clear_calls()
press()
eq("after roundEnd: OnlySwitched switches nothing", #bot_a.set_calls + #bot_d.set_calls + #bot_c.set_calls, 0)
eq("nothing switched: the player says nothing", #wf_player.spoken, 0)
eq("nothing switched: no chorus", #bot_a.spoken + #bot_d.spoken, 0)

-- A Hold fire press in AllGunners mode also removes the keys it switched back, so a later OnlySwitched press
-- can't switch those bots after the user sets them to vanilla by hand.
wf_settings.SwitchBack.Value = "AllGunners"
clear_calls()
press() -- Hold fire for everyone (all vanilla now)
clear_calls()
press() -- Weapons free: D (and the others) freed, list filled
eq("list test: D freed", stack(bot_d), "operateweapons@3:1004")
clear_calls()
press() -- Hold fire, AllGunners: switches them all back, so their keys leave the list
eq("list test: D back on hold", stack(bot_d), "operateweaponsholdfire@3:1004")
-- Every gunner now set to vanilla by hand, then OnlySwitched: a Hold fire press must switch nobody.
for _, bot in ipairs({ bot_a, bot_c, bot_d, bot_i }) do
    bot.CurrentOrders = { make_order(VANILLA, ({ [bot_a] = coil1, [bot_c] = coil2, [bot_d] = flak1,
        [bot_i] = coil3 })[bot], turret_component, wf_player, 3) }
end
wf_settings.SwitchBack.Value = "OnlySwitched"
clear_calls()
press()
eq("AllGunners Hold fire removed the keys it switched: OnlySwitched switches nobody",
    #bot_a.set_calls + #bot_c.set_calls + #bot_d.set_calls + #bot_i.set_calls, 0)
eq("nothing switched: nothing printed", #printed, 0)

-- OnlySwitched list grows: two Weapons free presses add up, and one Hold fire press switches back both sets.
bot_a.CurrentOrders = { make_order(HOLD, coil1, turret_component, wf_player, 3) }
bot_d.CurrentOrders = { make_order(HOLD, flak1, turret_component, wf_player, 3) }
clear_calls()
press()
eq("list grows: first Weapons free press frees A and D", stack(bot_a) .. "|" .. stack(bot_d),
    "operateweapons@3:1001|operateweapons@3:1004")
bot_c.CurrentOrders = { make_order(HOLD, coil2, turret_component, wf_player, 3) }
clear_calls()
press()
eq("list grows: second Weapons free press frees C", stack(bot_c), "operateweapons@3:1005")
clear_calls()
press()
eq("list grows: Hold fire switches back A, D and C", stack(bot_a) .. "|" .. stack(bot_d) .. "|" .. stack(bot_c),
    "operateweaponsholdfire@3:1001|operateweaponsholdfire@3:1004|operateweaponsholdfire@3:1005")
eq("list grows: hand-set I untouched", #bot_i.set_calls, 0)
clear_calls()
press() -- Weapons free again for A, C and D, so the next section starts from vanilla gunners

-- Chorus off, AllGunners: A, C, D and I go on hold; only the player speaks.
wf_settings.SwitchBack.Value = "AllGunners"
wf_settings.Chorus.Value = false
clear_calls()
press()
eq("chorus off: bots switched", stack(bot_d) .. "|" .. stack(bot_i),
    "operateweaponsholdfire@3:1004|operateweaponsholdfire@3:1006")
eq("chorus off: the player says one line", #wf_player.spoken, 1)
eq("chorus off: bots silent", #bot_a.spoken + #bot_c.spoken + #bot_d.spoken + #bot_i.spoken, 0)
wf_settings.Chorus.Value = true

-- ExemptOther: the flak cannon and a modded gun by identifier, in other case and with spaces; railgun ticked off.
wf_settings.Exempt_railgun.Value = false
wf_settings.ExemptOther.Value = " FlakCannon , modgun"
local bot_m = crew_bot(20, { make_order(HOLD, mod1, turret_component, wf_player, 3) })
Character.CharacterList[#Character.CharacterList + 1] = bot_m
clear_calls()
press()
eq("ExemptOther: flak cannon stays on hold", stack(bot_d), "operateweaponsholdfire@3:1004")
eq("ExemptOther: modded gun stays on hold", stack(bot_m), "operateweaponsholdfire@3:1007")
eq("ExemptOther: railgun no longer ticked, freed", stack(bot_b), "operateweapons@3:1002")
eq("ExemptOther: coilgun freed", stack(bot_i), "operateweapons@3:1006")
wf_settings.ExemptOther.Value = ""

-- Guards: a Hold fire gunner (D) is waiting; each guard alone stops the press.
local function guarded_press(name, set, unset)
    set()
    clear_calls()
    press()
    unset()
    eq("guard, " .. name .. ": no order changed", #bot_d.set_calls + #bot_m.set_calls, 0)
    eq("guard, " .. name .. ": nothing said", #wf_player.spoken, 0)
end
guarded_press("chat box focused", function() GUI.KeyboardDispatcher.Subscriber = { name = "chat" } end,
    function() GUI.KeyboardDispatcher.Subscriber = nil end)
guarded_press("paused", function() Game.Paused = true end, function() Game.Paused = false end)
guarded_press("multiplayer", function() Game.IsSingleplayer = false end, function() Game.IsSingleplayer = true end)
guarded_press("no controlled character", function() Character.Controlled = nil end,
    function() Character.Controlled = wf_player end)
guarded_press("input-blocking menu", function() GUI.InputBlockingMenuOpen = true end,
    function() GUI.InputBlockingMenuOpen = false end)
clear_calls()
think() -- key not hit
eq("guard, key not hit: no order changed", #bot_d.set_calls, 0)
clear_calls()
press()
eq("guards cleared: the press works", stack(bot_d), "operateweapons@3:1004")

-- A failing switch: the others still switch, one error line, and a failed dismissal adds no new order.
local bot_x = crew_bot(21, { make_order(HOLD, h_gun1, turret_component, wf_player, 3) })
bot_x.fail_on = "dismissed"
Character.CharacterList[#Character.CharacterList + 1] = bot_x
for _, c in ipairs({ bot_a, bot_c, bot_d, bot_i, bot_b }) do
    c.CurrentOrders = { make_order(VANILLA, gun(3000 + c.ID, "coilgun"), turret_component, wf_player, 3) }
end
clear_calls()
clock = 2000
press() -- Weapons free: X is the only switchable Hold fire gunner
eq("failed dismissal: no new order added", #bot_x.set_calls, 1)
eq("failed dismissal: the old order stays", stack(bot_x), "operateweaponsholdfire@3:1008")
eq("failed switch: one error line", #printed, 1)
check("failed switch: the line names the switch", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] error in Weapons free switch:", 1, true) == 1, tostring(printed[1]))
check("failed dismissal: the line names the bot and gun and says the old order is still in place",
    printed[1] ~= nil and string.find(printed[1], "bot 21 on gun 1008: ", 1, true) ~= nil
    and string.find(printed[1], "the old order is still in place", 1, true) ~= nil, tostring(printed[1]))
eq("failed switch: nothing switched, nothing said", #wf_player.spoken, 0)
bot_x.fail_on = VANILLA
local bot_y = crew_bot(22, { make_order(HOLD, h_gun2, turret_component, wf_player, 3) })
Character.CharacterList[#Character.CharacterList + 1] = bot_y
clear_calls()
clock = 2011
press()
eq("one failing switch: the other bot still switched", stack(bot_y), "operateweapons@3:1009")
eq("one failing switch: the player still speaks", #wf_player.spoken, 1)
eq("one failing switch: chorus only from the switched bot", #bot_x.spoken .. "," .. #bot_y.spoken, "0,1")
eq("failed add: the old order is given back at its old priority", stack(bot_x), "operateweaponsholdfire@3:1008")
eq("failed add: dismissal, add, then the old order again", #bot_x.set_calls, 3)
local restore_call = bot_x.set_calls[3]
eq("failed add: restore call", restore_call and (restore_call.id .. "@" .. restore_call.priority), HOLD .. "@3")
eq("failed add: one error line", #printed, 1)
check("failed add: the line says the old order was restored", printed[1] ~= nil
    and string.find(printed[1], "old order restored", 1, true) ~= nil, tostring(printed[1]))
bot_x.fail_on = nil

-- SetOrder raising after it changed the list: the list is read back before compensating.
-- The dismissal took the old order out, then raised: neither order is listed, so the old one is given back.
bot_x.CurrentOrders = { make_order(HOLD, h_gun1, turret_component, wf_player, 3),
    make_order("pumpwater", nil, nil, nil, 2) }
bot_x.fail_after = "dismissed"
clear_calls()
clock = 2100
press() -- Weapons free: X is again the only Hold fire gunner
eq("late dismissal error: the old order given back at its priority, the rest kept", stack(bot_x),
    "operateweaponsholdfire@3:1008,pumpwater@2")
eq("late dismissal error: dismissal, then the old order again, no add", #bot_x.set_calls, 2)
eq("late dismissal error: one line", #printed, 1)
check("late dismissal error: the line says neither order was listed and the old one was restored",
    printed[1] ~= nil and string.find(printed[1], "neither order was listed, old order restored", 1, true) ~= nil,
    tostring(printed[1]))
eq("late dismissal error: not switched, nothing said", #wf_player.spoken + #bot_x.spoken, 0)
-- The add put the new order in, then raised: it is kept and the switch counts.
bot_x.CurrentOrders = { make_order(HOLD, h_gun1, turret_component, wf_player, 3) }
bot_x.fail_after = VANILLA
clear_calls()
clock = 2200
press()
eq("late add error: the new order is kept", stack(bot_x), "operateweapons@3:1008")
eq("late add error: no restore call", #bot_x.set_calls, 2)
eq("late add error: counted as switched, the player speaks and X answers",
    #wf_player.spoken .. "," .. #bot_x.spoken, "1,1")
eq("late add error: one line", #printed, 1)
check("late add error: the line says the new order is in place", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] error in Weapons free switch: bot 21 on gun 1008: ", 1, true) == 1
    and string.find(printed[1], "the new order is in place, switch kept", 1, true) ~= nil, tostring(printed[1]))
bot_x.fail_after = nil
-- Two bots failing in one press each get a line: the throttle is per bot and gun.
bot_x.fail_on = HOLD
bot_y.fail_on = HOLD
clear_calls()
clock = 2300
press() -- Hold fire (AllGunners): X and Y fail, the others switch
eq("two failing bots: both keep vanilla", stack(bot_x) .. "|" .. stack(bot_y),
    "operateweapons@3:1008|operateweapons@3:1009")
eq("two failing bots in one press: two lines", #printed, 2)
check("two failing bots: a line for each", table.concat(printed, "|"):find("bot 21 on gun 1008", 1, true) ~= nil
    and table.concat(printed, "|"):find("bot 22 on gun 1009", 1, true) ~= nil, table.concat(printed, "|"))
bot_x.fail_on = nil
bot_y.fail_on = nil

-- A failing think: one rate-limited error line.
local saved_list = Character.CharacterList
Character.CharacterList = nil
clock = 3000
press()
eq("think error: one line", #printed, 1)
check("think error: the line names the key", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] error in Weapons free key:", 1, true) == 1, tostring(printed[1]))
clock = 3005
press()
eq("think error: repeat within 10 s is muted", #printed, 0)
Character.CharacterList = saved_list

-- Settings that cannot be read turn the key off with one line, and no think hook is registered.
local function load_failing(name, break_it, restore)
    break_it()
    local failed_think = load_weapons_free()
    restore()
    check(name .. ": no think hook", failed_think == nil)
    return table.concat(printed, "|")
end
eq("settings failure: a missing setting", load_failing("missing setting",
    function() wf_settings.Chorus = nil end, function() reset_settings() end),
    "[HoldFire] weapons free off: setting Chorus not found")
eq("settings failure: package not found", load_failing("package not found",
    function() ContentPackageManager.EnabledPackages.All = { { Name = "Other Mod" } } end,
    function() ContentPackageManager.EnabledPackages.All = { { Name = "Other Mod" }, package_hold_fire } end),
    "[HoldFire] weapons free off: package " .. package_name .. " not found")
local saved_config = ConfigService
local no_service = load_failing("no config service", function() ConfigService = nil end,
    function() ConfigService = saved_config end)
check("settings failure: no config service gives the off line", string.find(no_service,
    "[HoldFire] weapons free off: ", 1, true) == 1 and not string.find(no_service, "ready", 1, true), no_service)
local throwing = load_failing("TryGetConfig raises",
    function() ConfigService = { TryGetConfig = function() error("generic boom") end } end,
    function() ConfigService = saved_config end)
check("settings failure: a raising TryGetConfig gives the off line", string.find(throwing,
    "[HoldFire] weapons free off: ", 1, true) == 1 and string.find(throwing, "generic boom", 1, true) ~= nil,
    throwing)
local key_raises = load_failing("IsHit raises",
    function() wf_settings.WeaponsFreeKey.IsHit = function() error("ishit boom") end end,
    function() reset_settings() end)
check("settings failure: a key that cannot be polled gives the off line at load", string.find(key_raises,
    "[HoldFire] weapons free off: ", 1, true) == 1 and string.find(key_raises, "ishit boom", 1, true) ~= nil,
    key_raises)

-- Ring not updated: an insert that does not take names the job (here one with no readable identifier) and the
-- summary counts it; no job list at all prints one line. The key still works.
local stuck = cs_list({ VANILLA })
stuck.Insert = function() end -- a copy, not the real list
JobPrefab.Prefabs = { { AppropriateOrders = stuck } }
load_weapons_free()
eq("ring not updated: the job line, the summary, then the key is ready", table.concat(printed, "|"),
    "[HoldFire] shortcut ring: job ? not updated: insert did not take"
    .. "|[HoldFire] shortcut ring not updated for 1 jobs (0 updated)|[HoldFire] weapons free key ready")
JobPrefab.Prefabs = nil
load_weapons_free()
eq("ring unreadable: two lines", #printed, 2)
check("ring unreadable: the ring line with its cause", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] shortcut ring not updated: ", 1, true) == 1
    and string.find(printed[1], "collection is nil", 1, true) ~= nil, tostring(printed[1]))
eq("ring unreadable: then the key is ready", printed[2], "[HoldFire] weapons free key ready")
JobPrefab.Prefabs = { security_job, captain_job }

-- In game, JobPrefab.Prefabs and EnabledPackages.All are C# enumerables, not tables: pairs()/next() on them fail
-- with "bad argument #1 to 'next' (table expected, got userdata)". A generic for over them works. Stand in with
-- closure iterators, which next() also rejects, so a fallback to next/pairs goes red here.
do
local function enumerable(items)
    local i = 0
    return function()
        i = i + 1
        return items[i]
    end
end
local enum_job = job("enumjob", { VANILLA })
local saved_packages = ContentPackageManager.EnabledPackages.All
JobPrefab.Prefabs = enumerable({ enum_job })
ContentPackageManager.EnabledPackages.All = enumerable({ { Name = "Other Mod" }, package_hold_fire })
load_weapons_free()
eq("C# enumerables: ring entry inserted", tostring(enum_job.AppropriateOrders:Contains(HOLD)), "true")
eq("C# enumerables: package found, the key is ready", table.concat(printed, "|"),
    "[HoldFire] weapons free key ready")
hook_adds[STOP_ID]()
ContentPackageManager.EnabledPackages.All = saved_packages
JobPrefab.Prefabs = { security_job, captain_job }
end

-- The C# List type is registered only around the ring change (so reads return the real list), then unregistered,
-- unless it was registered before; the same for the stop hook.
local LIST_TYPE = "System.Collections.Generic.List`1[[Barotrauma.Identifier, BarotraumaCore]]"
local probe = cs_list({ VANILLA })
local seen_during = {}
local real_insert = probe.Insert
seen_during.real_remove_at = probe.RemoveAt
probe.Insert = function(self, i, v)
    seen_during[#seen_during + 1] = LuaUserData.IsRegistered(LIST_TYPE)
    return real_insert(self, i, v)
end
probe.RemoveAt = function(self, i)
    seen_during.remove = LuaUserData.IsRegistered(LIST_TYPE)
    return seen_during.real_remove_at(self, i)
end
JobPrefab.Prefabs = { { Identifier = { Value = "probejob" }, AppropriateOrders = probe } }
load_weapons_free()
eq("list type registered during the insert", tostring(seen_during[1]), "true")
eq("list type unregistered after the insert", tostring(LuaUserData.IsRegistered(LIST_TYPE)), "false")
hook_adds[STOP_ID]()
eq("stop hook: entry removed, list type unregistered after", tostring(probe:Contains(HOLD))
    .. "," .. tostring(LuaUserData.IsRegistered(LIST_TYPE)), "false,false")
eq("stop hook: list type registered during the removal", tostring(seen_during.remove), "true")
LuaUserData.RegisterType(LIST_TYPE)
local probe2 = cs_list({ VANILLA })
JobPrefab.Prefabs = { { Identifier = { Value = "probejob2" }, AppropriateOrders = probe2 } }
load_weapons_free()
eq("already registered by someone else: left registered", tostring(LuaUserData.IsRegistered(LIST_TYPE)), "true")
LuaUserData.UnregisterType(LIST_TYPE)
hook_adds[STOP_ID]()
JobPrefab.Prefabs = { security_job, captain_job }

-- Failure paths of the List registration: the S3 shape (the type name does not resolve), an unregister that
-- fails, a raising ring change, and the stop hook catching its own error.
(function()
    local real_register, real_unregister = LuaUserData.RegisterType, LuaUserData.UnregisterType
    local enum_probe = cs_list({ VANILLA })
    JobPrefab.Prefabs = { { Identifier = { Value = "failjob" }, AppropriateOrders = enum_probe } }
    LuaUserData.RegisterType = function() error("tried to register a type that doesn't exist", 0) end
    load_weapons_free()
    eq("register fails at load: the ring line, then the key is ready", table.concat(printed, "|"),
        "[HoldFire] shortcut ring not updated: tried to register a type that doesn't exist"
        .. "|[HoldFire] weapons free key ready")
    eq("register fails at load: no job changed", tostring(enum_probe:Contains(HOLD)), "false")
    printed = {}
    print = function(line) printed[#printed + 1] = line end
    local ok_stop = pcall(hook_adds[STOP_ID])
    print = real_print
    eq("register fails at stop: the hook does not raise, one line",
        tostring(ok_stop) .. "|" .. table.concat(printed, "|"),
        "true|[HoldFire] shortcut ring: Hold fire not removed: tried to register a type that doesn't exist")
    LuaUserData.RegisterType = real_register

    LuaUserData.UnregisterType = function() error("unregister boom", 0) end
    load_weapons_free()
    check("unregister fails: one line naming the type", printed[1] ~= nil
        and string.find(printed[1], "[HoldFire] could not unregister " .. LIST_TYPE .. ": unregister boom", 1, true)
            == 1, tostring(printed[1]))
    LuaUserData.UnregisterType = real_unregister
    LuaUserData.UnregisterType(LIST_TYPE)
    hook_adds[STOP_ID]()

    JobPrefab.Prefabs = nil
    load_weapons_free()
    eq("a raising ring change still unregisters the type", tostring(LuaUserData.IsRegistered(LIST_TYPE)), "false")
    JobPrefab.Prefabs = { security_job, captain_job }
end)()

-- A missing logic module: one off line, nothing registered.
package.loaded["HoldFire.weaponsfree_logic"] = nil
package.preload["HoldFire.weaponsfree_logic"] = function() error("module not found") end
local missing_think = load_weapons_free()
package.preload["HoldFire.weaponsfree_logic"] = nil
package.loaded["HoldFire.weaponsfree_logic"] = wf
check("missing module: no think hook", missing_think == nil)
eq("missing module: one line", #printed, 1)
check("missing module: the off line", printed[1] ~= nil
    and string.find(printed[1], "[HoldFire] weapons free off: could not load weaponsfree_logic", 1, true) == 1,
    tostring(printed[1]))

-- 3c: a fresh load for each part below, with its own crew. In a function: the main chunk is near Lua's
-- 200-locals limit.
local function part_3c()
    local function capture(fn)
        printed = {}
        print = function(line) printed[#printed + 1] = line end
        fn()
        print = real_print
    end
    local function hold_gunner(id, order_identifier, gun_item)
        return crew_bot(id, { make_order(order_identifier, gun_item, turret_component, wf_player, 3) })
    end
    reset_settings()
    think = load_weapons_free()

    -- AC4: a bot whose top gun order is on an exempt gun is left alone, and so is its lower gun order on a
    -- non-exempt gun (switching it would make the game drop the exempt gun's same-kind order).
    wf_settings.Exempt_railgun.Value = true
    local function two_guns(id, top_id, low_id, rail_id, coil_id)
        return crew_bot(id, {
            make_order(top_id, gun(rail_id, "railgun"), turret_component, wf_player, 3),
            make_order(low_id, gun(coil_id, "coilgun"), turret_component, wf_player, 2),
        })
    end
    local bot_e1 = two_guns(41, HOLD, VANILLA, 7101, 7102)
    local bot_e2 = two_guns(42, VANILLA, HOLD, 7201, 7202)
    Character.CharacterList = { wf_player, bot_e1, bot_e2 }
    clear_calls()
    press() -- no non-exempt Hold fire gunner: a Hold fire press
    eq("exempt top gun, Hold fire press: rail Hold fire + coil vanilla untouched",
        #bot_e1.set_calls .. "," .. stack(bot_e1), "0,operateweaponsholdfire@3:7101,operateweapons@2:7102")
    eq("exempt top gun, Hold fire press: rail vanilla + coil Hold fire untouched",
        #bot_e2.set_calls .. "," .. stack(bot_e2), "0,operateweapons@3:7201,operateweaponsholdfire@2:7202")
    local bot_w = hold_gunner(43, HOLD, gun(7301, "coilgun"))
    Character.CharacterList = { wf_player, bot_e1, bot_e2, bot_w }
    clear_calls()
    press() -- W on hold on a non-exempt gun: a Weapons free press
    eq("exempt top gun, Weapons free press: W freed", stack(bot_w), "operateweapons@3:7301")
    eq("exempt top gun, Weapons free press: both two-gun bots untouched",
        #bot_e1.set_calls + #bot_e2.set_calls .. "," .. stack(bot_e2),
        "0,operateweapons@3:7201,operateweaponsholdfire@2:7202")
    wf_settings.Exempt_railgun.Value = false

    -- OnlySwitched: a tracked bot skipped once (its gun exempt at that press) is switched back by a later press.
    wf_settings.SwitchBack.Value = "OnlySwitched"
    local bot_p = hold_gunner(31, HOLD, gun(4001, "coilgun"))
    Character.CharacterList = { wf_player, bot_p }
    clear_calls()
    press()
    eq("OnlySwitched skip: P freed", stack(bot_p), "operateweapons@3:4001")
    wf_settings.Exempt_coilgun.Value = true
    clear_calls()
    press()
    eq("OnlySwitched skip: P's gun exempt at this press, P skipped", #bot_p.set_calls, 0)
    wf_settings.Exempt_coilgun.Value = false
    clear_calls()
    press()
    eq("OnlySwitched skip: P's key was kept, a later press switches it back", stack(bot_p),
        "operateweaponsholdfire@3:4001")

    -- OnlySwitched: a failed switch-back keeps the key, and the next press retries it.
    local bot_r = hold_gunner(32, HOLD, gun(4002, "chaingun"))
    Character.CharacterList = { wf_player, bot_r }
    clear_calls()
    press()
    eq("OnlySwitched retry: R freed", stack(bot_r), "operateweapons@3:4002")
    bot_r.fail_on = HOLD
    clear_calls()
    clock = 5000
    press()
    eq("OnlySwitched retry: the failed switch-back leaves R on vanilla", stack(bot_r), "operateweapons@3:4002")
    eq("OnlySwitched retry: one error line", #printed, 1)
    bot_r.fail_on = nil
    clear_calls()
    press()
    eq("OnlySwitched retry: R's key was kept, the next press switches it back", stack(bot_r),
        "operateweaponsholdfire@3:4002")
    wf_settings.SwitchBack.Value = "AllGunners"

    -- The player's line falls back to the English text when the key's text is empty or the key comes back.
    wf_texts["holdfire.weaponsfree"] = ""
    clear_calls()
    press() -- Weapons free for R
    eq("line fallback, empty text: Weapons free!", wf_player.spoken[1] and wf_player.spoken[1].text, "Weapons free!")
    wf_texts["holdfire.holdfireall"] = "holdfire.holdfireall"
    clear_calls()
    press() -- Hold fire for R
    eq("line fallback, key echoed back: All guns, hold fire!", wf_player.spoken[1] and wf_player.spoken[1].text,
        "All guns, hold fire!")
    wf_texts["holdfire.weaponsfree"] = "Weapons free!"
    wf_texts["holdfire.holdfireall"] = "All guns, hold fire!"

    -- A chorus line that raises: the switch stays, the next bot still speaks, one error line.
    local bot_s1 = hold_gunner(33, HOLD, gun(4003, "coilgun"))
    local bot_s2 = hold_gunner(34, HOLD, gun(4004, "coilgun"))
    bot_s1.Speak = function()
        error("speak boom")
    end
    Character.CharacterList = { wf_player, bot_s1, bot_s2 }
    clear_calls()
    clock = 5100
    press()
    eq("speak error: both switched", stack(bot_s1) .. "|" .. stack(bot_s2),
        "operateweapons@3:4003|operateweapons@3:4004")
    eq("speak error: the next bot still speaks", #bot_s2.spoken, 1)
    eq("speak error: one line", #printed, 1)
    check("speak error: the line names the speech", printed[1] ~= nil
        and string.find(printed[1], "[HoldFire] error in Weapons free speech: ", 1, true) == 1, tostring(printed[1]))

    -- The ring: a failing job is named and the rest still get the entry; the stop hook takes out exactly what this
    -- load inserted, and running it again removes nothing more.
    local function items(j)
        return table.concat(j.AppropriateOrders.items, ",")
    end
    local sec_job = job("securityofficer", { VANILLA, "fightintruders" })
    local had_job = job("modjob", { VANILLA, HOLD, "steer" }) -- had Hold fire before the load: not this load's
    local cap_job = job("captain", { "steer" })
    local bad_job = job("badjob", { VANILLA })
    bad_job.AppropriateOrders.Insert = function() error("insert boom", 0) end
    JobPrefab.Prefabs = { sec_job, had_job, cap_job, bad_job }
    think = load_weapons_free()
    eq("ring partial: the failing job named with its cause, a summary, then the key is ready",
        table.concat(printed, "|"), "[HoldFire] shortcut ring: job badjob not updated: insert boom"
        .. "|[HoldFire] shortcut ring not updated for 1 jobs (1 updated)|[HoldFire] weapons free key ready")
    eq("ring partial: the other job still gets Hold fire", items(sec_job), VANILLA .. "," .. HOLD .. ",fightintruders")
    local ring_stop = hook_adds[STOP_ID]
    capture(ring_stop)
    eq("stop: Hold fire taken out of the job it was inserted into", items(sec_job), VANILLA .. ",fightintruders")
    eq("stop: a job that had Hold fire already is left alone", items(had_job), VANILLA .. "," .. HOLD .. ",steer")
    eq("stop: the other jobs are untouched", items(cap_job) .. "|" .. items(bad_job), "steer|" .. VANILLA)
    eq("stop: nothing printed", #printed, 0)
    sec_job.AppropriateOrders:Insert(1, HOLD) -- put back by someone else after the stop
    ring_stop()
    eq("stop twice: removes nothing more", items(sec_job), VANILLA .. "," .. HOLD .. ",fightintruders")

    -- A removal that raises names the job; the other jobs are still cleaned up.
    local sec_job2 = job("securityofficer", { VANILLA })
    local odd_job = job("oddjob", { VANILLA })
    odd_job.AppropriateOrders.RemoveAt = function() error("remove boom", 0) end
    JobPrefab.Prefabs = { odd_job, sec_job2 }
    load_weapons_free()
    capture(hook_adds[STOP_ID])
    eq("stop: a failing removal names the job", table.concat(printed, "|"),
        "[HoldFire] shortcut ring: Hold fire not removed from job oddjob: remove boom")
    eq("stop: the other job is still cleaned up", items(sec_job2), VANILLA)

    -- Settings that cannot be read still leave the stop hook, so the inserted entry is undone.
    local sec_job3 = job("securityofficer", { VANILLA })
    JobPrefab.Prefabs = { sec_job3 }
    load_failing("settings failure with the ring", function() wf_settings.Chorus = nil end,
        function() reset_settings() end)
    eq("settings failure: Hold fire is still added to the ring", items(sec_job3), VANILLA .. "," .. HOLD)
    local failed_stop = hook_adds[STOP_ID]
    check("settings failure: the stop hook is registered", failed_stop ~= nil)
    if failed_stop ~= nil then
        failed_stop()
    end
    eq("settings failure: the stop hook takes it out", items(sec_job3), VANILLA)

    -- No stop hook, no insert: the entry could never be undone.
    local sec_job4 = job("securityofficer", { VANILLA })
    JobPrefab.Prefabs = { sec_job4 }
    local hook_add = Hook.Add
    Hook.Add = function(event_name, identifier, callback)
        if event_name == "stop" then
            error("no stop event", 0)
        end
        hook_add(event_name, identifier, callback)
    end
    load_weapons_free()
    Hook.Add = hook_add
    eq("stop hook refused: the ring is left alone", items(sec_job4), VANILLA)
    eq("stop hook refused: one ring line, then the key is ready", table.concat(printed, "|"),
        "[HoldFire] shortcut ring not updated: no stop hook to undo it: no stop event"
        .. "|[HoldFire] weapons free key ready")
    JobPrefab.Prefabs = { security_job, captain_job }
end
part_3c()

print(string.format("%s: %d passed, %d failed", _VERSION, passed, failed))
os.exit(failed == 0 and 0 or 1)
