-- Hold Fire: the Weapons free key (single player). A press switches gunners between Hold fire and the vanilla
-- Operate Weapons order on the same gun, with real orders. Settings come from the Mod Settings page
-- (Config/Settings.xml, client only). Thin glue; the decisions are in Lua/HoldFire/weaponsfree_logic.lua.
-- Also adds Hold fire to the shortcut ring next to Operate Weapons.
-- Re-running this file (cl_reloadlua) replaces both hooks by identifier and starts with fresh state.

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
local PACKAGE_NAME = "Hold Fire"
local THINK_HOOK_ID = "holdfire.weaponsfree.think"
local ROUND_END_HOOK_ID = "holdfire.weaponsfree.roundend"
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
local last_switched = {} -- keys "<bot id>:<gun id>" the last Weapons free press switched; cleared on roundEnd
local error_times = {}

local function report_error(name, err)
    local ok, t = pcall(Timer.GetTime)
    if not ok or type(t) ~= "number" then
        t = 0
    end
    if logic.is_report_due(error_times, name, t, ERROR_INTERVAL) then
        print("[HoldFire] error in " .. name .. ": " .. tostring(err))
    end
end

-- Settings -------------------------------------------------------------------------------------------------

local function find_package()
    for _, package in pairs(ContentPackageManager.EnabledPackages.All) do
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

local function is_gun_order_id(id)
    return id == wf.VANILLA_ORDER or id == wf.HOLD_FIRE_ORDER
end

-- An alive bot on the player's team (Character.cs:181 IsBot, :246 TeamID, :1418 IsDead).
local function is_crew_bot(character, controlled)
    return character ~= nil and character.IsBot and not character.IsDead and character.TeamID == controlled.TeamID
end

-- The bot and the gun it mans: the target of its highest-priority order among all its orders, when that order is
-- a gun order (wf.top_order). nil when the bot's top order is something else: it is not manning a gun.
local function manned_gun_entry(bot)
    local top = wf.top_order(bot.CurrentOrders)
    local top_id = order_id(top)
    if not is_gun_order_id(top_id) or top.TargetEntity == nil then
        return nil
    end
    local target = top.TargetEntity
    return {
        key = tostring(bot.ID) .. ":" .. tostring(target.ID),
        turret_id = target.Prefab.Identifier.Value,
        order_id = top_id,
        bot = bot,
        order = top,
    }
end

-- Replace old with new_id on the same gun, at the same priority. The old order is dismissed first the way the
-- command menu dismisses one (CrewManager.cs:1045: GetDismissal, its priority, the player as giver). The
-- dismissal raises the lower orders by one and the add lowers them back (Character.cs:4538-4579), so the stack
-- is unchanged. The new order is built first, so a failure there leaves the old order in place; if adding the
-- new order fails after the dismissal, the old order is given back at its old priority, then the error is raised.
-- Order(prefab, targetEntity, targetItem, orderGiver) is Order.cs:611; its ManualPriority is 0, hence
-- WithManualPriority (Order.cs:759). Orders restored from a save have their component too
-- (CharacterInfo.cs:2022-2023).
local function switch_order(bot, old, new_id, giver)
    local new_order = Order(OrderPrefab.Prefabs[new_id], old.TargetEntity, old.TargetItemComponent, giver)
    new_order = new_order:WithManualPriority(old.ManualPriority)
    local dismissal = old:GetDismissal():WithManualPriority(old.ManualPriority):WithOrderGiver(giver)
    bot:SetOrder(dismissal, IS_NEW_ORDER, SPEAK, FORCE)
    local ok_add, add_error = pcall(function()
        bot:SetOrder(new_order, IS_NEW_ORDER, SPEAK, FORCE)
    end)
    if ok_add then
        return
    end
    local ok_restore, restore_error = pcall(function()
        bot:SetOrder(old, IS_NEW_ORDER, SPEAK, FORCE)
    end)
    if ok_restore then
        error(tostring(add_error) .. "; old order restored", 0)
    end
    error(tostring(add_error) .. "; old order not restored: " .. tostring(restore_error), 0)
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
        local entry = is_crew_bot(character, controlled) and manned_gun_entry(character) or nil
        if entry ~= nil then
            entries[#entries + 1] = entry
        end
    end
    local action = wf.choose_action(entries, is_exempt)
    local planned, new_id = wf.plan(entries, action, values.mode, last_switched, is_exempt)
    local switched = {}
    for _, entry in ipairs(planned) do
        local ok, err = pcall(switch_order, entry.bot, entry.order, new_id, controlled)
        if ok then
            switched[#switched + 1] = entry
        else
            report_error("Weapons free switch", err)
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
    local bots = wf.unique_bots(switched, function(entry) return entry.bot.ID end)
    local delays = wf.chorus_delays(#bots, math.random)
    for i, entry in ipairs(bots) do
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
-- List<Identifier> (JobPrefab.cs:166). Insert Hold fire right after Operate Weapons, once per job; a reload
-- finds it there and adds nothing. Raises when a list does not take the insert (read back after inserting).
local function add_hold_fire_to_ring()
    for _, job in pairs(JobPrefab.Prefabs) do
        local orders = job.AppropriateOrders
        if orders:Contains(wf.VANILLA_ORDER) and not orders:Contains(wf.HOLD_FIRE_ORDER) then
            orders:Insert(orders:IndexOf(wf.VANILLA_ORDER) + 1, wf.HOLD_FIRE_ORDER)
            if orders:IndexOf(wf.HOLD_FIRE_ORDER) ~= orders:IndexOf(wf.VANILLA_ORDER) + 1 then
                error("insert did not take", 0)
            end
        end
    end
end

-- Load -------------------------------------------------------------------------------------------------------

if not pcall(add_hold_fire_to_ring) then
    print("[HoldFire] shortcut ring not updated")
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
