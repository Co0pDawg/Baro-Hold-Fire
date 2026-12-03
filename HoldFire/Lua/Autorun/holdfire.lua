-- Hold Fire: a bot whose order on a turret is "operateweaponsholdfire" aims and loads but never fires,
-- and calls out its target by clock direction. Thin hooks; the decisions are in Lua/HoldFire/holdfire_logic.lua.
-- Re-running this file (reloadlua) replaces the patches and the hook by identifier and starts with fresh state.

local ok_logic, logic = pcall(require, "HoldFire.holdfire_logic")
if not ok_logic or type(logic) ~= "table" then
    print("[HoldFire] could not load holdfire_logic, hold fire is off: " .. tostring(logic))
    return
end

local ORDER_ID = "operateweaponsholdfire"
local CALLOUT_KEY = "holdfire.targetcallout"
local TURRET_CLASS = "Barotrauma.Items.Components.Turret"
local CREW_AI_OPERATE_TYPES = { "System.Single", "Barotrauma.Character", "Barotrauma.AIObjectiveOperateItem" }
local TRY_LAUNCH_TYPES = { "System.Single", "Barotrauma.Character", "System.Boolean" }
local ERROR_INTERVAL = 10

local states = {}      -- per bot id: the last callout
local error_times = {} -- per hook name: when its last error line was printed

-- Expose the turret's private currentTarget (read only by this mod) for target identity.
-- If that fails, identity falls back to the AI's selected target.
local has_current_target = pcall(function()
    LuaUserData.MakeFieldAccessible(LuaUserData.RegisterType(TURRET_CLASS), "currentTarget")
end)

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

local function is_hold_fire_order(order)
    return order ~= nil and string.lower(order.Identifier.Value) == ORDER_ID
end

local function is_order_on_turret(order, turret_item)
    if is_same_entity(order.TargetEntity, turret_item) then
        return true
    end
    local controller = order.ConnectedController
    return controller ~= nil and is_same_entity(controller.Item, turret_item)
end

-- The highest-priority current order targeting this turret item or a controller on it.
-- The game keeps CurrentOrders sorted by ManualPriority, highest first; taking the maximum
-- gives the same order without relying on iteration order.
local function top_order_on_turret(character, turret_item)
    local orders = character.CurrentOrders
    if orders == nil then
        return nil
    end
    local best
    for _, order in pairs(orders) do
        if order ~= nil and is_order_on_turret(order, turret_item)
            and (best == nil or order.ManualPriority > best.ManualPriority) then
            best = order
        end
    end
    return best
end

-- The order that drives the turret decides: the order owning this objective when known, else the
-- highest-priority order on this turret. A lower-priority hold-fire order never blocks a vanilla one,
-- and a bot with orders on several guns is judged per gun.
local function is_hold_fire(character, turret_item, objective)
    if character == nil or turret_item == nil then
        return false
    end
    if objective ~= nil then
        local ok, owner = pcall(function()
            return character.AIController.ObjectiveManager:GetOrder(objective)
        end)
        if ok and owner ~= nil then
            return is_hold_fire_order(owner)
        end
    end
    return is_hold_fire_order(top_order_on_turret(character, turret_item))
end

-- Identity of what the turret is shooting at, for rule (a): the turret's own target if readable,
-- else the AI's selected target, else none (a level wall). A stale id only delays rule (a).
local function target_key(turret, character)
    if has_current_target then
        local current = turret.currentTarget
        if current ~= nil then
            local ok, id = pcall(function() return current.ID end)
            if ok and id ~= nil then
                return id
            end
        end
    end
    local ai = character.AIController
    if ai ~= nil and ai.SelectedAiTarget ~= nil and ai.SelectedAiTarget.Entity ~= nil then
        return ai.SelectedAiTarget.Entity.ID
    end
    return "none"
end

local function call_out_target(character, turret)
    local turret_item = turret.Item
    local origin
    if turret_item.Submarine ~= nil then
        origin = turret_item.Submarine.WorldPosition
    else
        origin = turret_item.WorldPosition
    end
    -- The aim point the turret AI set this tick (Turret.cs CrewAIOperate), converted back to world space.
    local cursor = character.CursorPosition
    local target_x, target_y
    if character.Submarine ~= nil then
        local sub_pos = character.Submarine.Position
        target_x, target_y = logic.cursor_to_world(cursor.X, cursor.Y, sub_pos.X, sub_pos.Y)
    else
        target_x, target_y = logic.cursor_to_world(cursor.X, cursor.Y)
    end
    local hour = logic.step(states, character.ID, now(), target_key(turret, character),
        target_x - origin.X, target_y - origin.Y)
    if hour == nil then
        return
    end
    local text = logic.callout_text(TextManager.Get(CALLOUT_KEY).Value, hour)
    character:Speak(text, nil, 0, "holdfiretarget" .. tostring(character.ID), logic.MIN_INTERVAL)
end

-- Before Turret.CrewAIOperate: keep the vanilla "Firing!" line (id "fireturret") quiet for a hold-fire bot.
local function before_crew_ai_operate(instance, ptable)
    if not is_ai_side() then
        return
    end
    local character = ptable["character"]
    if not is_hold_fire(character, instance.Item, ptable["objective"]) then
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
    if not is_hold_fire(character, instance.Item, ptable["objective"]) then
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
    -- Only the bot's own shot: wires and AutoOperate launch with no character.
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

Hook.Patch("holdfire.crewaioperate.before", TURRET_CLASS, "CrewAIOperate", CREW_AI_OPERATE_TYPES,
    guarded("CrewAIOperate before", before_crew_ai_operate), Hook.HookMethodType.Before)
Hook.Patch("holdfire.crewaioperate.after", TURRET_CLASS, "CrewAIOperate", CREW_AI_OPERATE_TYPES,
    guarded("CrewAIOperate after", after_crew_ai_operate), Hook.HookMethodType.After)
Hook.Patch("holdfire.trylaunch.before", TURRET_CLASS, "TryLaunch", TRY_LAUNCH_TYPES,
    guarded("TryLaunch before", before_try_launch), Hook.HookMethodType.Before)

Hook.Add("roundEnd", "holdfire.roundend", function()
    states = {}
end)
