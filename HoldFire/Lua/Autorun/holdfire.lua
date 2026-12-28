-- Hold Fire: a bot whose order on a turret is "operateweaponsholdfire" aims and loads but never fires,
-- and calls out its target by clock direction. Thin hooks; the decisions are in Lua/HoldFire/holdfire_logic.lua.
-- Re-running this file (cl_reloadlua in single player or on a client, reloadlua on a server) replaces the patches
-- and the hook by identifier and starts with fresh state.

local ok_logic, logic = pcall(require, "HoldFire.holdfire_logic")
if not ok_logic or type(logic) ~= "table" then
    print("[HoldFire] could not load holdfire_logic, hold fire is off: " .. tostring(logic))
    return
end

local VERSION = "0.2.3"
local ORDER_ID = "operateweaponsholdfire"
local VANILLA_ORDER_ID = "operateweapons"
local CALLOUT_KEY = "holdfire.targetcallout"
-- Character.Speak drops a line whose id was said less than minDurationBetweenSimilar ago (Character.cs:4669-4688).
-- The dedupe table is per character (Character.cs:4647), so one id serves every bot. 1 s is well below
-- logic.MIN_INTERVAL, so the game never drops a callout the Lua rules allowed.
local CALLOUT_SPEECH_ID = "holdfiretarget"
local CALLOUT_MIN_DURATION = 1
-- Character.Speak says nothing at this SpeechImpediment or above (Character.cs:4667).
local MUTE_SPEECH_IMPEDIMENT = 100
local TURRET_CLASS = "Barotrauma.Items.Components.Turret"
local CREW_AI_OPERATE_TYPES = { "System.Single", "Barotrauma.Character", "Barotrauma.AIObjectiveOperateItem" }
local TRY_LAUNCH_TYPES = { "System.Single", "Barotrauma.Character", "System.Boolean" }
local SET_ORDER_TYPES = { "Barotrauma.Order", "System.Boolean", "System.Boolean", "System.Boolean" }
local ERROR_INTERVAL = 10
local HELD_CHECK_INTERVAL = 0.25 -- seconds one crew scan for a held gun is reused; the hooks run every tick

local states = {}      -- per bot id: the last callout
local held_checks = {} -- per "<bot id>:<gun id>": the last crew scan { time, held }
local error_times = {} -- per hook name: when its last error line was printed

-- Expose the turret's private currentTarget (read only by this mod) for target identity.
-- If that fails, identity falls back to the AI's selected target.
local has_current_target = pcall(function()
    LuaUserData.MakeFieldAccessible(LuaUserData.RegisterType(TURRET_CLASS), "currentTarget")
end)
if not has_current_target then
    print("[HoldFire] turret target not readable; target changes in the same direction may be called late")
end

local function now()
    return Timer.GetTime()
end

local function report_error(hook_name, err)
    local ok, t = pcall(now)
    if not ok or type(t) ~= "number" then
        t = 0
    end
    if logic.is_report_due(error_times, hook_name, t, ERROR_INTERVAL) then
        print("[HoldFire] error in " .. hook_name .. ": " .. tostring(err))
    end
end

-- Wrap a patch body so a Lua error never breaks the turret. Returns a value only when the body
-- returned one: any returned value, even nil, would replace the patched method's result.
local function guarded(hook_name, body)
    return function(instance, ptable)
        local ok, result = pcall(body, instance, ptable)
        if not ok then
            report_error(hook_name, result)
        elseif result ~= nil then
            return result
        end
    end
end

-- Bot AI runs only on the server or in single player; on a multiplayer client every hook is a no-op.
local function is_ai_side()
    return not (CLIENT and Game.IsMultiplayer)
end

local function is_same_entity(a, b)
    return a ~= nil and b ~= nil and a.ID == b.ID
end

local function has_identifier(order, id)
    return order ~= nil and string.lower(order.Identifier.Value) == id
end

local function is_hold_fire_order(order)
    return has_identifier(order, ORDER_ID)
end

-- The highest-priority current order on this turret item. An operate-weapons order always targets the turret
-- itself, also when given through a periscope (Order.cs:677). The game keeps CurrentOrders sorted by
-- ManualPriority, highest first; taking the maximum gives the same order without relying on iteration order.
local function top_order_on_turret(character, turret_item)
    local orders = character.CurrentOrders
    if orders == nil then
        return nil
    end
    local best
    for _, order in pairs(orders) do
        if order ~= nil and is_same_entity(order.TargetEntity, turret_item)
            and (best == nil or order.ManualPriority > best.ManualPriority) then
            best = order
        end
    end
    return best
end

-- True when a living teammate's top order on this gun is the hold-fire order, wherever that teammate is now.
local function is_held_by_teammate(character, turret_item)
    local key = tostring(character.ID) .. ":" .. tostring(turret_item.ID)
    local t = now()
    local last = held_checks[key]
    if last ~= nil and t - last.time < HELD_CHECK_INTERVAL then
        return last.held
    end
    local held = false
    for _, other in pairs(Character.CharacterList) do
        if other ~= nil and other.TeamID == character.TeamID and not other.IsDead
            and not is_same_entity(other, character)
            and is_hold_fire_order(top_order_on_turret(other, turret_item)) then
            held = true
            break
        end
    end
    held_checks[key] = { time = t, held = held }
    return held
end

-- The same rule in all three hooks: hold fire only if the top order on this gun is the hold-fire order, so the
-- user's latest order on the gun wins at once. Not the order owning the running objective: Turret.CrewAIOperate
-- keeps that objective on top while it has a target (ForceHighestPriority, Turret.cs:1847-1849;
-- AIObjectiveManager.cs:887-895), so it would keep the old order for the whole engagement.
-- A bot with orders on several guns is judged per gun.
-- One addition: an order whose giver is the bot itself does not override a hold-fire order on a teammate for the
-- same gun. Another mod's automatic crew task (KAIO's Auto) gives such orders. So does a user ordering the character
-- they control; if they then switch away, that bot holds too while the teammate has the hold-fire order.
local function is_hold_fire(character, turret_item)
    if character == nil or turret_item == nil then
        return false
    end
    local top = top_order_on_turret(character, turret_item)
    if top == nil or is_hold_fire_order(top) then
        return top ~= nil
    end
    return is_same_entity(top.OrderGiver, character) and is_held_by_teammate(character, turret_item)
end

-- The turret's own target, read once: its id, world position and whether the read worked. Id and position are
-- nil when it has no target (read worked) or when it cannot be read (read failed).
local function read_turret_target(turret)
    if not has_current_target then
        return nil, nil, false
    end
    local current = turret.currentTarget
    if current == nil then
        return nil, nil, true
    end
    local ok, id, position = pcall(function() return current.ID, current.WorldPosition end)
    if not ok then
        report_error("turret target", id)
        return nil, nil, false
    end
    return id, position, true
end

-- Identity of what the turret is shooting at, for rule (a): the turret's own target, else the level point it aims
-- at (an ice spire or wall has no entity, Turret.cs:1789-1839). The AI's selected target is used only when the
-- turret's target can't be read: it can be a stale creature while the turret aims at a level target.
local function target_key(target_id, target_read, character, aim_x, aim_y)
    if target_id ~= nil then
        return target_id
    end
    if not target_read then
        local ai = character.AIController
        if ai ~= nil and ai.SelectedAiTarget ~= nil and ai.SelectedAiTarget.Entity ~= nil then
            return ai.SelectedAiTarget.Entity.ID
        end
    end
    return logic.level_target_key(aim_x, aim_y)
end

local function call_out_target(character, turret)
    -- Speak would say nothing, so stay quiet and record nothing.
    if character.SpeechImpediment >= MUTE_SPEECH_IMPEDIMENT then
        return
    end
    local turret_item = turret.Item
    local origin
    if turret_item.Submarine ~= nil then
        origin = turret_item.Submarine.WorldPosition
    else
        origin = turret_item.WorldPosition
    end
    -- The aim point the turret AI set this tick (Turret.cs CrewAIOperate), converted back to world space.
    local cursor = character.CursorPosition
    local aim_x, aim_y
    if character.Submarine ~= nil then
        local sub_pos = character.Submarine.Position
        aim_x, aim_y = logic.cursor_to_world(cursor.X, cursor.Y, sub_pos.X, sub_pos.Y)
    else
        aim_x, aim_y = logic.cursor_to_world(cursor.X, cursor.Y)
    end
    local target_id, target_position, target_read = read_turret_target(turret)
    local target_x, target_y
    if target_position ~= nil then
        target_x, target_y = target_position.X, target_position.Y
    end
    local bearing_x, bearing_y = logic.bearing_point(target_x, target_y, aim_x, aim_y)
    local t = now()
    local key = target_key(target_id, target_read, character, aim_x, aim_y)
    local hour, angle, rule = logic.step(states, character.ID, t, key, bearing_x - origin.X, bearing_y - origin.Y)
    if hour == nil then
        return
    end
    local text = logic.callout_text(TextManager.Get(CALLOUT_KEY).Value, hour)
    character:Speak(text, nil, 0, CALLOUT_SPEECH_ID, CALLOUT_MIN_DURATION)
    -- Reached only when Speak returned without error, so an undelivered callout does not start the cooldown.
    logic.record(states, character.ID, t, key, hour, angle, rule)
end

-- Before Turret.CrewAIOperate: keep the vanilla "Firing!" line (id "fireturret") quiet for a hold-fire bot.
local function before_crew_ai_operate(instance, ptable)
    if not is_ai_side() then
        return
    end
    local character = ptable["character"]
    if not is_hold_fire(character, instance.Item) then
        return
    end
    character:DisableLine("fireturret")
end

-- After Turret.CrewAIOperate: the game sets Shoot only once range, aim and line of sight pass,
-- so Shoot being down means "reachable target", and the aim point was set earlier in the same call.
-- Call it out, then clear Shoot.
local function after_crew_ai_operate(instance, ptable)
    if not is_ai_side() then
        return
    end
    local character = ptable["character"]
    if not is_hold_fire(character, instance.Item) then
        return
    end
    if not character:IsKeyDown(InputType.Shoot) then
        return
    end
    local ok, err = pcall(call_out_target, character, instance)
    character:SetInput(InputType.Shoot, false, false)
    if not ok then
        report_error("callout", err)
    end
end

-- Before Turret.TryLaunch: belt and braces in case a shot still gets through for a hold-fire bot.
local function before_try_launch(instance, ptable)
    if not is_ai_side() then
        return
    end
    local user = instance.User
    if user == nil or not user.IsBot then
        return
    end
    -- Only the bot's own shot: AutoOperate passes no character, and a wired trigger passes whoever sent it
    -- (the bot itself when it fires through a periscope).
    if not is_same_entity(ptable["character"], user) then
        return
    end
    if not is_hold_fire(user, instance.Item) then
        return
    end
    -- Skip the launch: this bot is ordered to hold fire. false is TryLaunch's own "did not launch" result.
    ptable.PreventExecution = true
    return false
end

-- Give the gun to one bot: dismiss every teammate's vanilla order on it. SetOrder does this only for an order with
-- the same identifier, so without it a bot already on Operate Weapons would keep the gun and keep firing.
-- An unconscious teammate counts too: it would fire once it wakes up. Silent, and forced past the hearing check.
local function dismiss_other_gunners(character, turret_item)
    for _, other in pairs(Character.CharacterList) do
        local ok, err = pcall(function()
            if other == nil or other.IsDead or other.TeamID ~= character.TeamID
                or is_same_entity(other, character) or other.CurrentOrders == nil then
                return
            end
            for _, order in pairs(other.CurrentOrders) do
                if has_identifier(order, VANILLA_ORDER_ID) and is_same_entity(order.TargetEntity, turret_item) then
                    other:SetOrder(order:GetDismissal(), false, false, true)
                    return -- a character has at most one order of each identifier (RemoveDuplicateOrders)
                end
            end
        end)
        if not ok then
            report_error("other gunner", err)
        end
    end
end

-- After Character.SetOrder: a new hold-fire order takes the gun from the other gunners.
-- Only a fresh command counts: isNewOrder and not force. Restoring saved orders is forced
-- (CharacterInfo.ApplyOrderData), and there the load order says nothing about which order came last; reordering a
-- bot's orders is not new; the Weapons free key is forced and not new, and picks the gunners it switches itself.
local function after_set_order(instance, ptable)
    if not is_ai_side() then
        return
    end
    held_checks = {} -- an order changed, so no earlier crew scan holds any more
    local order = ptable["order"]
    if not is_hold_fire_order(order) or order.TargetEntity == nil then
        return
    end
    if not ptable["isNewOrder"] or ptable["force"] then
        return
    end
    -- SetOrder does nothing when the bot can't hear the giver (the same check; its yes or no has no random part).
    if order.OrderGiver ~= nil and not instance:CanHearCharacter(order.OrderGiver) then
        return
    end
    -- Match by gun, not by object: another mod's SetOrder patch can already have replaced the order with a copy of
    -- another priority (KAIO dismissing a run order does).
    for _, current in pairs(instance.CurrentOrders) do
        if is_hold_fire_order(current) and is_same_entity(current.TargetEntity, order.TargetEntity) then
            dismiss_other_gunners(instance, order.TargetEntity)
            return
        end
    end
end

-- The firing guards first and the "Firing!" mute after them: a failed registration stops the rest, so the mute
-- never runs without the guards.
local registrations = {
    {
        name = "TryLaunch before",
        guards_fire = true,
        register = function()
            Hook.Patch("holdfire.trylaunch.before", TURRET_CLASS, "TryLaunch", TRY_LAUNCH_TYPES,
                guarded("TryLaunch before", before_try_launch), Hook.HookMethodType.Before)
        end,
    },
    {
        name = "CrewAIOperate after",
        guards_fire = true,
        register = function()
            Hook.Patch("holdfire.crewaioperate.after", TURRET_CLASS, "CrewAIOperate", CREW_AI_OPERATE_TYPES,
                guarded("CrewAIOperate after", after_crew_ai_operate), Hook.HookMethodType.After)
        end,
    },
    {
        name = "CrewAIOperate before",
        register = function()
            Hook.Patch("holdfire.crewaioperate.before", TURRET_CLASS, "CrewAIOperate", CREW_AI_OPERATE_TYPES,
                guarded("CrewAIOperate before", before_crew_ai_operate), Hook.HookMethodType.Before)
        end,
    },
    {
        name = "roundEnd hook",
        register = function()
            Hook.Add("roundEnd", "holdfire.roundend", function()
                states = {}
                held_checks = {}
            end)
        end,
    },
    {
        name = "SetOrder after",
        register = function()
            Hook.Patch("holdfire.setorder.after", "Barotrauma.Character", "SetOrder", SET_ORDER_TYPES,
                guarded("SetOrder after", after_set_order), Hook.HookMethodType.After)
        end,
    },
}

local firing_protected = false
for _, registration in ipairs(registrations) do
    local ok, err = pcall(registration.register)
    if not ok then
        print("[HoldFire] could not register " .. registration.name .. ": " .. tostring(err)
            .. (firing_protected and "; firing protection is active" or "; firing protection is off"))
        return
    end
    if registration.guards_fire then
        firing_protected = true
    end
end

print("[HoldFire] loaded: hold fire active (v" .. VERSION .. ")")
