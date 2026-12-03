-- Hold Fire: pure decisions for the Weapons free key (no game globals), so the tests can load it on plain Lua.
-- Loaded in game with require("HoldFire.weaponsfree_logic") from Lua/Autorun/weaponsfree.lua.
--
-- A gunner entry is one bot and the gun of its highest-priority gun order (wf.top_gun_order). Non-gun orders are
-- ignored: the game runs the highest-priority order that has work to do, so a gun order under an idle order (Fix
-- leaks with no leaks) is what the bot does (AIObjectiveLoop.cs:166-168, AIObjectiveManager.cs:345-362).
--   { key = "<bot id>:<gun id>", turret_id = "<gun item identifier>", order_id = "<gun order identifier>" }
-- The game glue adds its own fields (bot, order); this module never reads them.

local wf = {}

wf.HOLD_FIRE_ORDER = "operateweaponsholdfire"
wf.VANILLA_ORDER = "operateweapons"

wf.WEAPONS_FREE = "weaponsfree"
wf.HOLD_FIRE = "holdfire"

-- SwitchBack setting values (Config/Settings.xml).
wf.ALL_GUNNERS = "AllGunners"
wf.ONLY_SWITCHED = "OnlySwitched"

-- Each chorus line comes 0.5 to 2.5 s after the one before it, the first after the player's line.
wf.CHORUS_MIN_GAP = 0.5
wf.CHORUS_MAX_GAP = 2.5

-- The guns with their own Exempt_<id> checkbox (Config/Settings.xml): vanilla, then Home & Harbor.
wf.TURRET_IDS = {
    "chaingun", "coilgun", "doublecoilgun", "flakcannon", "pulselaser", "railgun",
    "cuttinglaserturret", "torpedolauncher", "torpedotube", "swarmlauncher", "thalescannon",
}

local LINE_KEYS = {
    [wf.WEAPONS_FREE] = { player = "holdfire.weaponsfree", chorus = "dialogfireturret" },
    [wf.HOLD_FIRE] = { player = "holdfire.holdfireall", chorus = "dialogaffirmative" },
}

local function trim(text)
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

local function normalize_id(id)
    return string.lower(trim(id))
end

-- The ExemptOther text ("Gun1, gun2 ,") as a set of lower-case, trimmed identifiers.
function wf.parse_exempt_list(text)
    local set = {}
    if type(text) ~= "string" then
        return set
    end
    for part in string.gmatch(text, "[^,]+") do
        local id = normalize_id(part)
        if id ~= "" then
            set[id] = true
        end
    end
    return set
end

-- True when the gun's item identifier is ticked (ticked: set of lower-case ids) or listed in other
-- (a parse_exempt_list result). Case and spaces do not matter.
function wf.is_exempt(turret_id, ticked, other)
    if type(turret_id) ~= "string" then
        return false
    end
    local id = normalize_id(turret_id)
    return ticked[id] == true or other[id] == true
end

-- The order identifiers an action switches from and to.
function wf.switch_ids(action)
    if action == wf.WEAPONS_FREE then
        return wf.HOLD_FIRE_ORDER, wf.VANILLA_ORDER
    end
    return wf.VANILLA_ORDER, wf.HOLD_FIRE_ORDER
end

function wf.is_gun_order_id(id)
    return id == wf.VANILLA_ORDER or id == wf.HOLD_FIRE_ORDER
end

-- The gun order (Hold fire or vanilla) with the highest ManualPriority among orders, ignoring every other order;
-- nil when there is none. order_id(order) -> its lower-case identifier. On a tie the first one wins; the game keeps
-- CurrentOrders sorted highest first (Character.cs:4577-4578).
function wf.top_gun_order(orders, order_id)
    if orders == nil then
        return nil
    end
    local best
    for _, order in pairs(orders) do
        if order ~= nil and wf.is_gun_order_id(order_id(order))
            and (best == nil or order.ManualPriority > best.ManualPriority) then
            best = order
        end
    end
    return best
end

-- The action for a press, derived from the orders: Weapons free when any gunner's top gun order is Hold fire on
-- a non-exempt gun, else Hold fire. is_exempt(turret_id) -> boolean.
function wf.choose_action(entries, is_exempt)
    for _, entry in ipairs(entries) do
        if entry.order_id == wf.HOLD_FIRE_ORDER and not is_exempt(entry.turret_id) then
            return wf.WEAPONS_FREE
        end
    end
    return wf.HOLD_FIRE
end

-- The entries to switch for an action, and the order identifier they get.
-- Weapons free: every gunner whose top gun order is Hold fire on a non-exempt gun.
-- Hold fire, mode AllGunners (or any unknown mode): every gunner whose top gun order is vanilla on a non-exempt gun.
-- Hold fire, mode OnlySwitched: only the keys in last_switched whose top gun order is still vanilla.
-- A bot with the same kind of order on another gun loses that order when it switches: the game keeps one order
-- per identifier (Character.cs:4582-4607 RemoveDuplicateOrders). That is accepted: its top gun order decides.
function wf.plan(entries, action, mode, last_switched, is_exempt)
    local from_id, to_id = wf.switch_ids(action)
    local only_switched = action == wf.HOLD_FIRE and mode == wf.ONLY_SWITCHED
    local planned = {}
    for _, entry in ipairs(entries) do
        local is_candidate = entry.order_id == from_id
            and not is_exempt(entry.turret_id)
            and (not only_switched or last_switched[entry.key] == true)
        if is_candidate then
            planned[#planned + 1] = entry
        end
    end
    return planned, to_id
end

-- The text keys for an action: the player's line and the chorus line.
function wf.line_keys(action)
    local keys = LINE_KEYS[action]
    return keys.player, keys.chorus
end

-- Speak delays for count chorus lines, in order: each 0.5 to 2.5 s after the one before.
-- random() -> number in [0, 1), e.g. math.random.
function wf.chorus_delays(count, random)
    local delays = {}
    local t = 0
    for i = 1, count do
        t = t + wf.CHORUS_MIN_GAP + random() * (wf.CHORUS_MAX_GAP - wf.CHORUS_MIN_GAP)
        delays[i] = t
    end
    return delays
end

-- The switched list after a press. A Weapons free press adds the keys it switched to the list (previous). A Hold
-- fire press, in either mode, removes only the keys it switched back; keys it skipped (not eligible at that press)
-- or failed to switch stay for a later press. roundEnd clears the list (the glue).
function wf.next_switched(action, switched_entries, previous)
    local set = {}
    for key in pairs(previous) do
        set[key] = true
    end
    for _, entry in ipairs(switched_entries) do
        if action == wf.WEAPONS_FREE then
            set[entry.key] = true
        else
            set[entry.key] = nil
        end
    end
    return set
end

return wf
