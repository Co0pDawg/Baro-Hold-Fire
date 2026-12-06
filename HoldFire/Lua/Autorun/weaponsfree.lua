-- Hold Fire: the Weapons free key (single player). A press switches gunners between Hold fire and the vanilla
-- Operate Weapons order on the same gun, with real orders. Settings come from the Mod Settings page
-- (Config/Settings.xml, client only). Thin glue; the decisions are in Lua/HoldFire/weaponsfree_logic.lua.
-- Also adds Hold fire to the shortcut ring next to Operate Weapons, and takes it out again when LuaCs stops.
-- Re-running this file (cl_reloadlua) replaces the hooks by identifier and starts with fresh state; cl_reloadlua
-- fires "stop" first (LuaCsSetup.cs:297-305, 448-450), so the ring entry is taken out and added again.

local ok_logic, logic = pcall(require, "HoldFire.holdfire_logic")
if not ok_logic or type(logic) ~= "table" then
    print("[HoldFire] weapons free off: could not load holdfire_logic: " .. tostring(logic))
    return
end
local ok_wf, wf = pcall(require, "HoldFire.weaponsfree_logic")
if not ok_wf or type(wf) ~= "table" then
    print("[HoldFire] weapons free off: could not load weaponsfree_logic: " .. tostring(wf))
    return
end

-- The content package name, as filelist.xml gives it; settings are looked up per package.
local PACKAGE_NAME = "Hold Fire - Turret Orders"
local THINK_HOOK_ID = "holdfire.weaponsfree.think"
local ROUND_END_HOOK_ID = "holdfire.weaponsfree.roundend"
local STOP_HOOK_ID = "holdfire.weaponsfree.ring"
-- Speak ids. Not "fireturret": v1 disables that line on every operate tick for a holding bot
-- (holdfire.lua, before_crew_ai_operate), and Speak drops a line whose id was disabled recently when
-- minDurationBetweenSimilar > 0 (Character.cs:4669-4688). These ids are never disabled, and 0 keeps every line.
local PLAYER_SPEECH_ID = "holdfirecommand"
local CHORUS_SPEECH_ID = "holdfirechorus"
local SPEECH_MIN_DURATION = 0
-- Character.SetOrder(order, isNewOrder, speak, force) (Character.cs:4458).
-- isNewOrder = false: inside SetOrder it only gates the player's OnGiveOrder talents and LastOrderedCharacter
-- (Character.cs:4519-4529, used by CharacterAbilityApplyStatusEffectsToLastOrderedCharacter.cs:11-17), so a mass
-- switch does not fire order talents on every bot. The order list, the AI order (:4531-4534), the crew list icons
-- (client Character.cs:888-891) and the saved orders (CharacterInfo.SaveOrderData) do not read it. Vanilla also
-- passes false for a change that is not a new command (reordering, CrewManager.cs:1231).
-- speak = false, so the bot gives no vanilla reply; force = true skips the hearing check (Character.cs:4462).
local IS_NEW_ORDER = false
local SPEAK = false
local FORCE = true
local ERROR_INTERVAL = 10
local FALLBACK_LINES = {
    ["holdfire.weaponsfree"] = "Weapons free!",
    ["holdfire.holdfireall"] = "All guns, hold fire!",
}

local settings         -- the setting objects; their values are read at press time
local last_switched = {} -- keys "<bot id>:<gun id>" Weapons free switched and Hold fire has not switched back yet;
                         -- cleared on roundEnd
local ring_jobs = {}     -- the jobs whose AppropriateOrders got the Hold fire entry from this run
local error_times = {}

-- One line per throttle_key (default: name) at most every ERROR_INTERVAL seconds.
local function report_error(name, err, throttle_key)
    local ok, t = pcall(Timer.GetTime)
    if not ok or type(t) ~= "number" then
        t = 0
    end
    if logic.is_report_due(error_times, throttle_key or name, t, ERROR_INTERVAL) then
        print("[HoldFire] error in " .. name .. ": " .. tostring(err))
    end
end

-- Iterate the values of a C# collection or a Lua table. In-game, pairs() fails on C# collections that are not
-- lists ("bad argument #1 to 'next' (table expected, got userdata)" on JobPrefab.Prefabs and
-- EnabledPackages.All), but MoonSharp enumerates any IEnumerable used directly in a generic for, as LuaCs's own
-- CompatibilityLib.lua:68 does (`for item in character.Inventory.AllItems do`). Tables (the test stubs) use next.
local function each(collection)
    if collection == nil then
        error("collection is nil", 2)
    end
    if type(collection) == "table" then
        local key, value
        return function()
            key, value = next(collection, key)
            return value
        end
    end
    return collection
end

-- Settings -------------------------------------------------------------------------------------------------

local function find_package()
    for package in each(ContentPackageManager.EnabledPackages.All) do
        if package.Name == PACKAGE_NAME then
            return package
        end
    end
    return nil
end

-- ConfigService.TryGetConfig<T>(package, internalName, out instance) (ILuaConfigService.cs:10): the generic
-- type comes first as a static userdata, and the out value is returned after the bool.
local function get_setting(kind, package, name)
    local found, setting = ConfigService.TryGetConfig(kind, package, name)
    if not found or setting == nil then
        error("setting " .. name .. " not found", 0)
    end
    return setting
end

local function read_values(setting_objects)
    local ticked = {}
    for id, setting in pairs(setting_objects.exempt) do
        if setting.Value == true then
            ticked[id] = true
        end
    end
    return {
        chorus = setting_objects.chorus.Value == true,
        mode = tostring(setting_objects.switch_back.Value),
        ticked = ticked,
        other = wf.parse_exempt_list(setting_objects.exempt_other.Value),
    }
end

-- Settings exist before any script runs (PackageManagementService.cs, "Config/Settings are instanced in
-- LoadPackages()"). Generic type tables: LuaScriptManagementService.cs:397-420.
local function load_settings()
    local package = find_package()
    if package == nil then
        error("package " .. PACKAGE_NAME .. " not found", 0)
    end
    local loaded = {
        key = get_setting(SettingControl, package, "WeaponsFreeKey"),
        chorus = get_setting(SettingBase.Boolean, package, "Chorus"),
        switch_back = get_setting(SettingList.String, package, "SwitchBack"),
        exempt_other = get_setting(SettingBase.String, package, "ExemptOther"),
        exempt = {},
    }
    for _, id in ipairs(wf.TURRET_IDS) do
        loaded.exempt[id] = get_setting(SettingBase.Boolean, package, "Exempt_" .. id)
    end
    -- Read every value and poll the key once, so an unusable setting turns the key off now, not at the first
    -- press or every frame. IsHit only reads the input state.
    read_values(loaded)
    loaded.key:IsHit()
    return loaded
end

-- Gunners ---------------------------------------------------------------------------------------------------

local function order_id(order)
    if order == nil then
        return nil
    end
    return string.lower(order.Identifier.Value)
end

-- An alive bot on the player's team (Character.cs:181 IsBot, :246 TeamID, :1418 IsDead).
local function is_crew_bot(character, controlled)
    return character ~= nil and character.IsBot and not character.IsDead and character.TeamID == controlled.TeamID
end

-- The bot and the gun of its highest-priority gun order (wf.top_gun_order); its other orders are ignored, so a
-- bot with Hold fire under an idle Fix leaks order is a gunner too. nil when it has no gun order, or when that
-- order has no target.
local function gunner_entry(bot)
    local top = wf.top_gun_order(bot.CurrentOrders, order_id)
    if top == nil or top.TargetEntity == nil then
        return nil
    end
    local top_id = order_id(top)
    local target = top.TargetEntity
    return {
        key = tostring(bot.ID) .. ":" .. tostring(target.ID),
        turret_id = target.Prefab.Identifier.Value,
        order_id = top_id,
        bot = bot,
        order = top,
    }
end

-- True when the bot's CurrentOrders hold an order with identifier id on the gun target.
local function has_order_on(bot, id, target)
    for _, order in pairs(bot.CurrentOrders) do
        if order_id(order) == id and order.TargetEntity ~= nil and order.TargetEntity.ID == target.ID then
            return true
        end
    end
    return false
end

-- Replace old with new_id on the same gun, at the same priority. The old order is dismissed first the way the
-- command menu dismisses one (CrewManager.cs:1045: GetDismissal, its priority, the player as giver). The
-- dismissal raises the lower orders by one and the add lowers them back (Character.cs:4538-4579), so the stack
-- is unchanged. Order(prefab, targetEntity, targetItem, orderGiver) is Order.cs:611; its ManualPriority is 0,
-- hence WithManualPriority (Order.cs:759). Orders restored from a save have their component too
-- (CharacterInfo.cs:2022-2023).
-- The orders are built first, so a failure there changes nothing. The dismissal and the add run in one protected
-- sequence. SetOrder can raise after it changed the list (it adds the order at Character.cs:4516-4517, then sets
-- the AI order and the icons, :4531-4535), so after an error the list is read back:
--   the new order is on the gun: it is kept, and the switch counts as done (returns a note for the error line);
--   the old order is still on the gun: nothing more is done (raises);
--   neither is: the old order is given back at its old priority (raises, saying whether that worked).
-- Returns nil after a clean switch.
local function switch_order(bot, old, new_id, giver)
    local old_id = order_id(old)
    local target = old.TargetEntity
    local new_order = Order(OrderPrefab.Prefabs[new_id], target, old.TargetItemComponent, giver)
    new_order = new_order:WithManualPriority(old.ManualPriority)
    local dismissal = old:GetDismissal():WithManualPriority(old.ManualPriority):WithOrderGiver(giver)
    local ok, err = pcall(function()
        bot:SetOrder(dismissal, IS_NEW_ORDER, SPEAK, FORCE)
        bot:SetOrder(new_order, IS_NEW_ORDER, SPEAK, FORCE)
    end)
    if ok then
        return nil
    end
    if has_order_on(bot, new_id, target) then
        return tostring(err) .. "; the new order is in place, switch kept"
    end
    if has_order_on(bot, old_id, target) then
        error(tostring(err) .. "; the old order is still in place, nothing changed", 0)
    end
    local ok_restore, restore_error = pcall(function()
        bot:SetOrder(old, IS_NEW_ORDER, SPEAK, FORCE)
    end)
    if ok_restore then
        error(tostring(err) .. "; neither order was listed, old order restored", 0)
    end
    error(tostring(err) .. "; neither order was listed, old order not restored: " .. tostring(restore_error), 0)
end

local function line_text(key)
    local text = TextManager.Get(key).Value
    if type(text) ~= "string" or text == "" or string.lower(text) == key then
        return FALLBACK_LINES[key]
    end
    return text
end

local function speak(character, text, delay, speech_id)
    if type(text) ~= "string" or text == "" then
        return
    end
    local ok, err = pcall(function()
        character:Speak(text, nil, delay, speech_id, SPEECH_MIN_DURATION)
    end)
    if not ok then
        report_error("Weapons free speech", err)
    end
end

local function on_key_press(controlled)
    local values = read_values(settings)
    local function is_exempt(turret_id)
        return wf.is_exempt(turret_id, values.ticked, values.other)
    end
    local entries = {}
    for _, character in pairs(Character.CharacterList) do
        local entry = is_crew_bot(character, controlled) and gunner_entry(character) or nil
        if entry ~= nil then
            entries[#entries + 1] = entry
        end
    end
    local action = wf.choose_action(entries, is_exempt)
    local planned, new_id = wf.plan(entries, action, values.mode, last_switched, is_exempt)
    local switched = {}
    for _, entry in ipairs(planned) do
        local ok, note = pcall(switch_order, entry.bot, entry.order, new_id, controlled)
        if ok then
            switched[#switched + 1] = entry
        end
        if not ok or note ~= nil then
            -- Throttled per bot and gun, so every bot that fails in one press gets its line.
            report_error("Weapons free switch", "bot " .. tostring(entry.bot.ID) .. " on gun "
                .. tostring(entry.order.TargetEntity.ID) .. ": " .. tostring(note), "Weapons free switch " .. entry.key)
        end
    end
    last_switched = wf.next_switched(action, switched, last_switched)
    if #switched == 0 then
        return
    end
    local player_key, chorus_key = wf.line_keys(action)
    speak(controlled, line_text(player_key), 0, PLAYER_SPEECH_ID)
    if not values.chorus then
        return
    end
    local delays = wf.chorus_delays(#switched, math.random)
    for i, entry in ipairs(switched) do
        -- A tag with several variants gives a random one per Get (TextManager.cs:341-380).
        speak(entry.bot, TextManager.Get(chorus_key).Value, delays[i], CHORUS_SPEECH_ID)
    end
end

-- Act only on a hit of the key, in single player, with no pause menu, no text box focused (the chat box among
-- them: GUI.KeyboardDispatcher.Subscriber, as vanilla's own keys check, ChatBox.cs:645), no input-blocking
-- menu (GUI.cs:228-235) and a controlled character.
local function is_press_allowed()
    if not Game.IsSingleplayer or Game.Paused then
        return false
    end
    if not settings.key:IsHit() then
        return false
    end
    if GUI.KeyboardDispatcher.Subscriber ~= nil or GUI.InputBlockingMenuOpen then
        return false
    end
    return Character.Controlled ~= nil
end

local function on_think()
    local ok, err = pcall(function()
        if is_press_allowed() then
            on_key_press(Character.Controlled)
        end
    end)
    if not ok then
        report_error("Weapons free key", err)
    end
end

-- Shortcut ring -------------------------------------------------------------------------------------------

-- The ring around a selected bot suggests its job's AppropriateOrders (CrewManager.cs:2648-2662), a
-- List<Identifier> (JobPrefab.cs:166), after the situation suggestions (:2571-2647). The lists belong to the
-- game's prefabs, not to this mod, so they outlive it: the "stop" hook takes the entry out again.

-- MoonSharp hands a C# List`1 to Lua as a converted Lua table, a copy with no List methods, so
-- job.AppropriateOrders:Contains is nil and a change would not reach the game's list (seen in game, and LuaCs's
-- own note in SafeLuaUserDataService.cs:42-45). Registering the List type makes reads return the real list as
-- userdata. It is registered only around the ring change and unregistered after, unless something else had it
-- registered, because other scripts rely on the table conversion. The name resolves through Type.GetType with
-- LuaCs's assembly resolver (PluginManagementService.cs:353-380); System.Collections is allowed in the sandbox
-- (SafeLuaUserDataService.cs:105). Identifier lives in BarotraumaCore.dll
-- (Libraries/BarotraumaLibs/BarotraumaCore/Utils/Identifier.cs), not Barotrauma.dll: with "Barotrauma" the game
-- said "tried to register a type that doesn't exist".
local IDENTIFIER_LIST_TYPE = "System.Collections.Generic.List`1[[Barotrauma.Identifier, BarotraumaCore]]"

local function with_real_lists(fn)
    local was_registered = LuaUserData.IsRegistered(IDENTIFIER_LIST_TYPE)
    if not was_registered then
        LuaUserData.RegisterType(IDENTIFIER_LIST_TYPE)
    end
    local ok, err = pcall(fn)
    if not was_registered then
        -- A leftover registration would change table conversion for every other script, so say so if it fails.
        local ok_un, un_err = pcall(LuaUserData.UnregisterType, IDENTIFIER_LIST_TYPE)
        if not ok_un then
            print("[HoldFire] could not unregister " .. IDENTIFIER_LIST_TYPE .. ": " .. tostring(un_err))
        end
    end
    if not ok then
        error(err, 0)
    end
end

-- The job's identifier for a line (Prefab.cs:34), or "?".
local function job_name(job)
    local ok, name = pcall(function() return job.Identifier.Value end)
    return ok and tostring(name) or "?"
end

-- Insert Hold fire right after Operate Weapons; a job that has it already is left alone. True when inserted.
-- Raises when the list does not take the insert (read back after inserting).
local function add_hold_fire_to_job(job)
    local orders = job.AppropriateOrders
    if not orders:Contains(wf.VANILLA_ORDER) or orders:Contains(wf.HOLD_FIRE_ORDER) then
        return false
    end
    orders:Insert(orders:IndexOf(wf.VANILLA_ORDER) + 1, wf.HOLD_FIRE_ORDER)
    ring_jobs[#ring_jobs + 1] = job
    if orders:IndexOf(wf.HOLD_FIRE_ORDER) ~= orders:IndexOf(wf.VANILLA_ORDER) + 1 then
        error("insert did not take", 0)
    end
    return true
end

-- Each job in its own pcall: a failing job gets a line naming it and the cause, and the rest still get the entry.
-- Raises only when the job list itself cannot be read.
local function add_hold_fire_to_ring()
    local updated, failed = 0, 0
    for job in each(JobPrefab.Prefabs) do
        local ok, result = pcall(add_hold_fire_to_job, job)
        if not ok then
            failed = failed + 1
            print("[HoldFire] shortcut ring: job " .. job_name(job) .. " not updated: " .. tostring(result))
        elseif result then
            updated = updated + 1
        end
    end
    if failed > 0 then
        print("[HoldFire] shortcut ring not updated for " .. failed .. " jobs (" .. updated .. " updated)")
    end
end

-- The "stop" hook: take Hold fire out of the jobs this run inserted it into, and nothing else. Running it twice
-- removes nothing more.
local function remove_hold_fire_from_ring()
    local jobs = ring_jobs
    ring_jobs = {}
    for _, job in ipairs(jobs) do
        local ok, err = pcall(function()
            local orders = job.AppropriateOrders
            local index = orders:IndexOf(wf.HOLD_FIRE_ORDER)
            if index >= 0 then
                orders:RemoveAt(index)
            end
        end)
        if not ok then
            print("[HoldFire] shortcut ring: Hold fire not removed from job " .. job_name(job) .. ": " .. tostring(err))
        end
    end
end

-- Load -------------------------------------------------------------------------------------------------------

-- The stop hook goes in before the insert and before any return below, so whatever is inserted is taken out when
-- LuaCs leaves its running state: the mod disabled in a session, cl_reloadlua, quitting. LuaCsSetup.cs:448-450
-- calls the "stop" event with no arguments before it stops the packages. "stop" is not an event alias, so it is a
-- plain Lua event keyed by the identifier, which a re-run replaces (EventService.cs:106-124, called :132-150).
-- With no stop hook the insert could never be undone, so the ring is left alone.
local ok_stop, stop_error = pcall(function()
    Hook.Add("stop", STOP_HOOK_ID, function()
        local ok, err = pcall(with_real_lists, remove_hold_fire_from_ring)
        if not ok then
            print("[HoldFire] shortcut ring: Hold fire not removed: " .. tostring(err))
        end
    end)
end)
if ok_stop then
    local ok_ring, ring_error = pcall(with_real_lists, add_hold_fire_to_ring)
    if not ok_ring then
        print("[HoldFire] shortcut ring not updated: " .. tostring(ring_error))
    end
else
    print("[HoldFire] shortcut ring not updated: no stop hook to undo it: " .. tostring(stop_error))
end

local ok_settings, loaded = pcall(load_settings)
if not ok_settings then
    print("[HoldFire] weapons free off: " .. tostring(loaded))
    return
end
settings = loaded

-- roundEnd first: if the think hook then fails to register, no key handling runs.
local ok_hooks, hook_error = pcall(function()
    Hook.Add("roundEnd", ROUND_END_HOOK_ID, function()
        last_switched = {}
    end)
    Hook.Add("think", THINK_HOOK_ID, on_think)
end)
if not ok_hooks then
    print("[HoldFire] weapons free off: " .. tostring(hook_error))
    return
end

print("[HoldFire] weapons free key ready")
