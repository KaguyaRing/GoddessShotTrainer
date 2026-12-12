-- BCSTrainer: single-player trainer for PUKEY_GODDESS_SHOT_TRICK.
-- Uses UE4SS reflection only; no direct memory patching.
-- Hotkeys and values are configured in config.lua.

local config = require("config")

local PREFIX = "[BCSTrainer] "

local state = {
    playerNeverBust = false,
    playerSober = false,
    glassEsp = false,
    coinLock = false,
}

local fn_cache = {}

local function log(msg)
    print(PREFIX .. tostring(msg) .. "\n")
end

local function is_valid_obj(obj)
    if obj == nil then return false end
    local ok, valid = pcall(function() return obj:IsValid() end)
    return ok and valid == true
end

local function get_prop(obj, name)
    if not is_valid_obj(obj) then return nil end
    local ok, value = pcall(function() return obj:GetPropertyValue(name) end)
    if ok then return value end
    return nil
end

local function get_int(obj, name)
    local value = get_prop(obj, name)
    if type(value) == "number" then return value end
    return nil
end

local function get_bool(obj, name)
    local value = get_prop(obj, name)
    if type(value) == "boolean" then return value end
    return nil
end

local function find_first(short_name)
    local ok, obj = pcall(function() return FindFirstOf(short_name) end)
    if ok and is_valid_obj(obj) then return obj end
    return nil
end

local function find_class_function(cls, fn_name)
    if not is_valid_obj(cls) then return nil end
    local key = string.format("%X:%s", cls:GetAddress(), fn_name)
    local cached = fn_cache[key]
    if is_valid_obj(cached) then return cached end

    local fn = nil
    local current = cls
    local guard = 0
    while is_valid_obj(current) and guard < 32 and not fn do
        pcall(function()
            current:ForEachFunction(function(candidate)
                if not fn and is_valid_obj(candidate) and candidate:GetFName():ToString() == fn_name then
                    fn = candidate
                end
            end)
        end)

        if not is_valid_obj(fn) then
            local full = nil
            pcall(function() full = current:GetFullName() end)
            local script_path = full and full:match("/Script/[%w_]+%.[%w_]+")
            if script_path then
                local found = StaticFindObject(script_path .. ":" .. fn_name)
                if is_valid_obj(found) then fn = found end
            end
        end

        local ok, super = pcall(function() return current:GetSuperStruct() end)
        current = (ok and is_valid_obj(super)) and super or nil
        guard = guard + 1
    end

    if is_valid_obj(fn) then
        fn_cache[key] = fn
        return fn
    end
    return nil
end

local function call_method(obj, fn_name, ...)
    if not is_valid_obj(obj) then
        log("call " .. fn_name .. ": target invalid")
        return false
    end
    local fn = find_class_function(obj:GetClass(), fn_name)
    if not fn then
        log("function not found: " .. fn_name)
        return false
    end
    local args = table.pack(...)
    local ok, err = pcall(function()
        obj:CallFunction(fn, table.unpack(args, 1, args.n))
    end)
    if not ok then
        log(string.format("call %s failed: %s", fn_name, tostring(err)))
    end
    return ok
end

local function find_status(is_player)
    local game = find_first("BCS_MainGameSubsystem")
    if game then
        local actor = get_prop(game, is_player and "Player" or "Bartender")
        if is_valid_obj(actor) then
            local status = get_prop(actor, "DrinkerStatus")
            if is_valid_obj(status) then return status end
        end
    end

    local ok, objects = pcall(function() return FindAllOf("BCS_DrinkerStatusComponent") end)
    if ok and objects then
        local needle = is_player and "BP_PL0000" or "BP_BT0000"
        for _, obj in ipairs(objects) do
            if is_valid_obj(obj) then
                local full = obj:GetFullName()
                if full and full:find(needle, 1, true) then return obj end
            end
        end
    end
    return nil
end

local function find_progress()
    return find_first("BCS_PlayerProgressSubsystem")
end

local function text_str(value)
    if value == nil then return "" end
    if type(value) == "string" then return value end
    local ok, text = pcall(function() return value:ToString() end)
    if ok and text ~= nil then return tostring(text) end
    return ""
end

local function full_name(obj)
    if not is_valid_obj(obj) then return nil end
    local ok, name = pcall(function() return obj:GetFullName() end)
    if ok and name ~= nil then return tostring(name) end
    return nil
end

-- Status lines are key=value pairs; keep labels and names on a single record.
local function status_field(value)
    local text = text_str(value)
    text = text:gsub("%c", " ")
    text = text:gsub("|", "/")
    text = text:gsub("^%s*(.-)%s*$", "%1")
    if text == "" then return "?" end
    return text
end

-- Board order comes from the placement handler's GlassesOnBoard array: the
-- game arranges the glasses in that order from left to right. FindAllOf returns
-- objects in UObject-array order, which does not match the board layout.
local function board_order_glasses()
    local handler = find_first("BCS_GlassPlacementHandler")
    if is_valid_obj(handler) then
        local array = get_prop(handler, "GlassesOnBoard")
        if array ~= nil then
            local ok, count = pcall(function() return array:GetArrayNum() end)
            if ok and count ~= nil and count > 0 then
                local ordered = {}
                for i = 1, count do
                    local glass = array[i]
                    if glass ~= nil and not is_valid_obj(glass) then
                        local ok_get, value = pcall(function() return glass:get() end)
                        if ok_get then glass = value end
                    end
                    if is_valid_obj(glass) then
                        ordered[#ordered + 1] = glass
                    end
                end
                if #ordered > 0 then return ordered end
            end
        end
    end
    local ok, glasses = pcall(function() return FindAllOf("BCS_Glass") end)
    if ok and glasses then return glasses end
    return {}
end

local function collect_glasses()
    local result = {}
    for _, glass in ipairs(board_order_glasses()) do
        if is_valid_obj(glass) then
            local drink = get_prop(glass, "DrinkData")
            if is_valid_obj(drink) then
                result[#result + 1] = {
                    glass = glass,
                    glass_name = full_name(glass),
                    drink = drink,
                    drink_name = full_name(drink),
                    label = text_str(get_prop(glass, "GlassLabel")),
                    alcohol = get_int(drink, "Alcohol"),
                    final_alcohol = get_int(drink, "FinalAlcohol"),
                    result_alcohol = get_int(drink, "ResultAlcohol"),
                    opened = get_bool(glass, "bIsOpenedToPlayer"),
                    known = get_bool(glass, "bIsKnownToPlayer"),
                }
            end
        end
    end
    return result
end

-- Per-glass alcohol editing ------------------------------------------------
-- Each glass holds its own UBCS_DrinkDataAsset; a few glasses may share one
-- asset, so the log reports how many glasses the edit actually touched.

local GLASS_ALCOHOL_MIN = 0
local GLASS_ALCOHOL_MAX = 999

local function glass_at(index)
    if type(index) ~= "number" or index < 1 then
        return nil, string.format("bad glass index '%s'", tostring(index))
    end
    local entries = collect_glasses()
    local entry = entries[index]
    if not entry then
        return nil, string.format("glass %d not found (%d on board)", index, #entries)
    end
    return entry, entries
end

local function glasses_sharing_asset(entry, entries)
    local count = 1
    if entry.drink_name ~= nil then
        for _, other in ipairs(entries) do
            if other ~= entry and other.drink_name == entry.drink_name then
                count = count + 1
            end
        end
    end
    return count
end

local function write_glass_alcohol(entry, value)
    local before = { entry.alcohol, entry.final_alcohol, entry.result_alcohol }
    for _, name in ipairs({ "Alcohol", "FinalAlcohol", "ResultAlcohol" }) do
        pcall(function() entry.drink:SetPropertyValue(name, value) end)
    end
    local after = {
        get_int(entry.drink, "Alcohol"),
        get_int(entry.drink, "FinalAlcohol"),
        get_int(entry.drink, "ResultAlcohol"),
    }
    return before, after
end

local function set_glass_alcohol(index, value)
    if type(value) ~= "number" then
        log("glass set: missing value")
        return
    end
    value = math.max(GLASS_ALCOHOL_MIN, math.min(value, GLASS_ALCOHOL_MAX))
    local entry, board = glass_at(index)
    if not entry then
        log("glass set: " .. tostring(board))
        return
    end
    remember_original(entry)
    local before, after = write_glass_alcohol(entry, value)
    log(string.format(
        "glass[%d] label=%s alcohol %s/%s/%s -> %s/%s/%s (shared by %d glass(es))",
        index, status_field(entry.label),
        tostring(before[1]), tostring(before[2]), tostring(before[3]),
        tostring(after[1]), tostring(after[2]), tostring(after[3]),
        glasses_sharing_asset(entry, board)))
    call_method(entry.glass, "Update Text")
end

local function add_glass_alcohol(index, delta)
    if type(delta) ~= "number" then
        log("glass add: missing value")
        return
    end
    delta = math.max(GLASS_ALCOHOL_MIN, math.min(delta, GLASS_ALCOHOL_MAX))
    local entry, reason = glass_at(index)
    if not entry then
        log("glass add: " .. tostring(reason))
        return
    end
    local current = entry.alcohol or 0
    set_glass_alcohol(index, current + delta)
end

-- Remember each glass's values before the first trainer edit so "reset" can
-- undo our change. ResetToDefault() only restores Alcohol (the asset template
-- value), which left FinalAlcohol stale, so it is only a fallback.
local glass_original = {}
local glass_original_count = 0
local GLASS_ORIGINAL_LIMIT = 128

local function remember_original(entry)
    local key = entry.glass_name
    if key == nil then return nil end
    local cached = glass_original[key]
    if cached ~= nil then return cached end
    if glass_original_count >= GLASS_ORIGINAL_LIMIT then
        glass_original = {}
        glass_original_count = 0
    end
    cached = { entry.alcohol, entry.final_alcohol, entry.result_alcohol }
    glass_original[key] = cached
    glass_original_count = glass_original_count + 1
    return cached
end

local function reset_glass_alcohol(index)
    local entry, reason = glass_at(index)
    if not entry then
        log("glass reset: " .. tostring(reason))
        return
    end
    local before = { entry.alcohol, entry.final_alcohol, entry.result_alcohol }
    local original = remember_original(entry)
    local mode
    if original ~= nil then
        mode = "undo"
        for i, name in ipairs({ "Alcohol", "FinalAlcohol", "ResultAlcohol" }) do
            local value = original[i]
            if value ~= nil then
                pcall(function() entry.drink:SetPropertyValue(name, value) end)
            end
        end
    else
        mode = "default"
        call_method(entry.drink, "ResetToDefault")
        local base = get_int(entry.drink, "Alcohol") or 0
        for _, name in ipairs({ "FinalAlcohol", "ResultAlcohol" }) do
            pcall(function() entry.drink:SetPropertyValue(name, base) end)
        end
    end
    local after = {
        get_int(entry.drink, "Alcohol"),
        get_int(entry.drink, "FinalAlcohol"),
        get_int(entry.drink, "ResultAlcohol"),
    }
    log(string.format("glass[%d] label=%s reset(%s) %s/%s/%s -> %s/%s/%s",
        index, status_field(entry.label), mode,
        tostring(before[1]), tostring(before[2]), tostring(before[3]),
        tostring(after[1]), tostring(after[2]), tostring(after[3])))
    call_method(entry.glass, "Update Text")
end

local function hand_elements()
    local game = find_first("BCS_MainGameSubsystem")
    if not game then return nil, "hand: subsystem not found" end
    local hand = get_prop(game, "PlayerDrinkHand")
    if hand == nil then return nil, "hand: unavailable" end
    local ok, count = pcall(function() return hand:GetArrayNum() end)
    if not ok or count == nil then return nil, "hand: not an array" end
    local elements = {}
    for i = 1, count do
        local element = hand[i]
        if element ~= nil and not is_valid_obj(element) then
            local ok_get, value = pcall(function() return element:get() end)
            if ok_get then element = value end
        end
        elements[#elements + 1] = element
    end
    return elements
end

local function hand_summary()
    local elements, reason = hand_elements()
    if not elements then return reason end
    local parts = {}
    for i, drink in ipairs(elements) do
        if is_valid_obj(drink) then
            parts[#parts + 1] = string.format("%d:%s alc=%s final=%s",
                i,
                text_str(get_prop(drink, "DrinkName")),
                tostring(get_int(drink, "Alcohol")),
                tostring(get_int(drink, "FinalAlcohol")))
        end
    end
    return string.format("hand(%d): %s", #elements, table.concat(parts, " | "))
end

local screen_message_available = nil

local function screen_message(text, duration)
    if screen_message_available == false then return false end

    local library = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if is_valid_obj(library) then
        local fn = find_class_function(library:GetClass(), "PrintString")
        local context = find_first("PlayerController") or find_first("GameInstance")
        if fn and context then
            local color = { R = 1.0, G = 0.35, B = 0.35, A = 1.0 }
            local ok, err = pcall(function()
                library:CallFunction(fn, context, text, true, false, color,
                    duration or 2.0, FName("BCSTrainerESP"))
            end)
            if ok then
                screen_message_available = true
                return true
            end
            log("PrintString failed: " .. tostring(err))
        end
    end

    local controller = find_first("PlayerController")
    if is_valid_obj(controller) then
        local fn = find_class_function(controller:GetClass(), "ClientMessage")
        if fn then
            local ok, err = pcall(function()
                controller:CallFunction(fn, text, FName("BCSTrainerESP"), duration or 2.0)
            end)
            if ok then
                screen_message_available = true
                return true
            end
            log("ClientMessage failed: " .. tostring(err))
        end
    end

    screen_message_available = false
    log("on-screen messages unavailable; using console output only")
    return false
end

local last_reveal_attempt = {}

local function reveal_glasses()
    local glasses = collect_glasses()
    local now = os.clock()
    local revealed = 0
    for _, entry in ipairs(glasses) do
        local glass = entry.glass
        if not entry.opened then
            local address = glass:GetAddress()
            local last = last_reveal_attempt[address] or 0
            if now - last > 2.0 then
                last_reveal_attempt[address] = now
                if call_method(glass, "OpenToPlayer", false, nil) then
                    revealed = revealed + 1
                end
            end
        end
        if not entry.known then
            pcall(function() glass:SetPropertyValue("bIsKnownToPlayer", true) end)
        end
    end
    if revealed > 0 then log("revealed " .. revealed .. " glass(es)") end
    return glasses
end

local function toggle_glass_esp()
    state.glassEsp = not state.glassEsp
    log("glass esp: " .. (state.glassEsp and "ON" or "OFF"))
    if state.glassEsp then
        local glasses = reveal_glasses()
        local summary = hand_summary()
        log(summary)
        screen_message(string.format("ESP: %d glass(es) | %s", #glasses, summary),
            config.espMessageSeconds)
    else
        screen_message("Glass ESP: OFF", 1.5)
    end
end

local function describe_status(tag, status)
    if not is_valid_obj(status) then return tag .. ": not found" end
    return string.format("%s: alcohol=%s/%s busted=%s level=%s",
        tag,
        tostring(get_int(status, "AlcoholCurrent")),
        tostring(get_int(status, "AlcoholMax")),
        tostring(get_bool(status, "bBusted")),
        tostring(get_int(status, "Level")))
end

local function toggle(name, field)
    state[field] = not state[field]
    log(string.format("%s: %s", name, state[field] and "ON" or "OFF"))
end

local function restore_player_max()
    if not state.playerNeverBust then return end
    local status = find_status(true)
    if is_valid_obj(status) and state.savedPlayerMax ~= nil
        and get_int(status, "AlcoholMax") == config.playerMaxAlcohol then
        call_method(status, "SetAlcoholMax", state.savedPlayerMax)
    end
end

local function toggle_player_never_bust()
    if not state.playerNeverBust then
        local status = find_status(true)
        if is_valid_obj(status) then
            state.savedPlayerMax = get_int(status, "AlcoholMax")
        end
        state.playerNeverBust = true
        log("player never bust: ON (baseline max=" .. tostring(state.savedPlayerMax) .. ")")
    else
        state.playerNeverBust = false
        restore_player_max()
        log("player never bust: OFF")
    end
end

local function disable_all()
    if state.playerNeverBust then
        state.playerNeverBust = false
        restore_player_max()
    end
    state.playerSober = false
    state.glassEsp = false
    state.coinLock = false
    log("all toggles disabled")
end

local function add_coins()
    local progress = find_progress()
    if not progress then
        log("progress subsystem not found")
        return
    end
    local before = get_int(progress, "CurrentCoins")
    call_method(progress, "AddCoin", config.coinAmount)
    log(string.format("coins: %s -> %s", tostring(before), tostring(get_int(progress, "CurrentCoins"))))
end

local function add_lp()
    local progress = find_progress()
    if not progress then
        log("progress subsystem not found")
        return
    end
    local before = get_int(progress, "CurrentLP")
    local max_before = get_int(progress, "CurrentMaxLP")
    call_method(progress, "AddLP", config.lpAmount)
    log(string.format("lp: %s/%s -> %s/%s",
        tostring(before), tostring(max_before),
        tostring(get_int(progress, "CurrentLP")), tostring(get_int(progress, "CurrentMaxLP"))))
end

local function set_alcohol_for(is_player, value)
    if type(value) ~= "number" then
        log("set alcohol: missing value")
        return
    end
    value = math.max(0, math.min(value, 666))
    local status = find_status(is_player)
    if not is_valid_obj(status) then
        log("drinker status not found")
        return
    end
    local tag = is_player and "player" or "fam"
    local max_before = get_int(status, "AlcoholMax")
    local target_max = value + 1
    if max_before == nil or max_before <= value then
        pcall(function() status:SetPropertyValue("AlcoholMax", target_max) end)
    end
    call_method(status, "SetCurrentAlcohol", value, true)
    if get_int(status, "AlcoholCurrent") ~= value then
        pcall(function() status:SetPropertyValue("AlcoholCurrent", value) end)
        call_method(status, "SetCurrentAlcohol", value, true)
    end
    log(string.format("%s alcohol set %d -> %s/%s", tag, value,
        tostring(get_int(status, "AlcoholCurrent")), tostring(get_int(status, "AlcoholMax"))))
end

local function add_alcohol_for(is_player, value)
    if type(value) ~= "number" then
        log("add alcohol: missing value")
        return
    end
    value = math.max(0, math.min(value, 666))
    local status = find_status(is_player)
    if not is_valid_obj(status) then
        log("drinker status not found")
        return
    end
    local tag = is_player and "player" or "fam"
    local current = get_int(status, "AlcoholCurrent") or 0
    if current >= 666 then
        pcall(function() status:SetPropertyValue("AlcoholMax", 667) end)
        pcall(function() status:SetPropertyValue("AlcoholCurrent", 666) end)
        call_method(status, "SetCurrentAlcohol", 666, true)
        log(string.format("%s alcohol add %d -> clamped 666/667", tag, value))
        return
    end
    local target_max = math.min(current + value + 1, 667)
    local max_before = get_int(status, "AlcoholMax")
    if max_before == nil or max_before < target_max then
        pcall(function() status:SetPropertyValue("AlcoholMax", target_max) end)
    end
    call_method(status, "AddCurrentAlcohol", value)
    if (get_int(status, "AlcoholCurrent") or 0) > 666 then
        pcall(function() status:SetPropertyValue("AlcoholCurrent", 666) end)
        call_method(status, "SetCurrentAlcohol", 666, true)
    end
    log(string.format("%s alcohol add %d -> %s/%s", tag, value,
        tostring(get_int(status, "AlcoholCurrent")), tostring(get_int(status, "AlcoholMax"))))
end

local function set_level_for(is_player, value)
    if type(value) ~= "number" then
        log("set level: missing value")
        return
    end
    value = math.max(0, math.min(value, 999))
    local status = find_status(is_player)
    if not is_valid_obj(status) then
        log("drinker status not found")
        return
    end
    local tag = is_player and "player" or "fam"
    pcall(function() status:SetPropertyValue("Level", value) end)
    local consumed = get_int(status, "TotalAlcoholConsumed") or 0
    local target_consumed = math.max(consumed, value * 100)
    pcall(function() status:SetPropertyValue("TotalAlcoholConsumed", target_consumed) end)
    -- Re-broadcast the alcohol update so the HUD refreshes with the new level.
    local current = get_int(status, "AlcoholCurrent") or 0
    call_method(status, "SetCurrentAlcohol", current, false)
    log(string.format("%s level set %d -> %s (consumed %d)", tag, value,
        tostring(get_int(status, "Level")), target_consumed))
end

local function simulate_drink(is_player, amount)
    if type(amount) ~= "number" then
        log("simulate drink: missing amount")
        return
    end
    amount = math.max(0, math.min(amount, 666))
    local status = find_status(is_player)
    if not is_valid_obj(status) then
        log("drinker status not found")
        return
    end
    local tag = is_player and "player" or "fam"
    local current = get_int(status, "AlcoholCurrent") or 0
    local total = get_int(status, "TotalAlcoholConsumed") or 0
    local max_before = get_int(status, "AlcoholMax") or 0
    local new_total = total + amount
    local target_max = math.min(math.max(max_before, current + amount + 1), 667)

    pcall(function() status:SetPropertyValue("AlcoholMax", target_max) end)
    pcall(function() status:SetPropertyValue("TotalAlcoholConsumed", new_total) end)
    call_method(status, "AddCurrentAlcohol", amount)
    if (get_int(status, "AlcoholCurrent") or 0) > 666 then
        pcall(function() status:SetPropertyValue("AlcoholCurrent", 666) end)
        call_method(status, "SetCurrentAlcohol", 666, true)
    end

    local threshold = get_int(status, "LevelUpThreshold") or 1
    local level = get_int(status, "Level") or 1
    local gained = math.floor(amount / math.max(threshold, 1))
    if gained > 0 then
        pcall(function() status:SetPropertyValue("Level", math.min(level + gained, 999)) end)
    end

    local progress = find_progress()
    if progress then
        call_method(progress, "AddRunAlcoholConsumed", amount)
    end

    log(string.format("%s simulate drink %d -> alcohol %s/%s, level %s, consumed %s",
        tag, amount,
        tostring(get_int(status, "AlcoholCurrent")), tostring(get_int(status, "AlcoholMax")),
        tostring(get_int(status, "Level")), tostring(get_int(status, "TotalAlcoholConsumed"))))
end

local function bust_fam()
    local status = find_status(false)
    if not status then
        log("bartender status not found")
        return
    end
    if get_bool(status, "bBusted") then
        log("bartender already busted")
        return
    end
    local ok = call_method(status, "Bust")
    log("bartender bust requested: " .. tostring(ok))
end

local function fill_fam()
    local status = find_status(false)
    if not status then
        log("bartender status not found")
        return
    end
    local max_alcohol = get_int(status, "AlcoholMax")
    if max_alcohol == nil then
        log("bartender alcohol max unavailable")
        return
    end
    call_method(status, "SetCurrentAlcohol", max_alcohol, true)
    log(string.format("bartender alcohol -> %s/%s",
        tostring(get_int(status, "AlcoholCurrent")), tostring(max_alcohol)))
end

local function print_status()
    log(describe_status("player", find_status(true)))
    log(describe_status("bartender", find_status(false)))
    local progress = find_progress()
    if progress then
        log(string.format("progress: coins=%s lp=%s/%s level=%s round=%s",
            tostring(get_int(progress, "CurrentCoins")),
            tostring(get_int(progress, "CurrentLP")),
            tostring(get_int(progress, "CurrentMaxLP")),
            tostring(get_int(progress, "CurrentPlayerLevel")),
            tostring(get_int(progress, "CurrentRound"))))
    end
    for i, entry in ipairs(collect_glasses()) do
        log(string.format("glass[%d] label=%s alcohol=%s final=%s result=%s opened=%s known=%s",
            i, status_field(entry.label), tostring(entry.alcohol), tostring(entry.final_alcohol),
            tostring(entry.result_alcohol), tostring(entry.opened), tostring(entry.known)))
    end
    log(hand_summary())
    log(string.format("toggles: playerNeverBust=%s playerSober=%s glassEsp=%s",
        tostring(state.playerNeverBust), tostring(state.playerSober), tostring(state.glassEsp)))
end

local function bind(key, callback)
    if key == nil then
        log("hotkey is nil, skipped")
        return
    end
    local ok, err = pcall(function() RegisterKeyBind(key, callback) end)
    if not ok then
        log("hotkey registration failed: " .. tostring(err))
    end
end

bind(config.keys.playerNeverBust, toggle_player_never_bust)
bind(config.keys.playerSober, function() toggle("player sober", "playerSober") end)
bind(config.keys.famInstantBust, bust_fam)
bind(config.keys.famFillAlcohol, fill_fam)
bind(config.keys.addCoins, add_coins)
bind(config.keys.addLP, add_lp)
bind(config.keys.printStatus, print_status)
bind(config.keys.disableAll, disable_all)
bind(config.keys.glassEsp, toggle_glass_esp)

local function tick()
    if not (state.playerNeverBust or state.playerSober or state.coinLock) then return false end

    if state.coinLock then
        local progress = find_progress()
        local coins = get_int(progress, "CurrentCoins")
        if coins ~= nil and coins < config.coinLockMax then
            call_method(progress, "AddCoin", config.coinLockMax - coins)
        end
    end

    if not (state.playerNeverBust or state.playerSober) then return false end

    local status = find_status(true)
    if not is_valid_obj(status) then return false end

    if state.playerNeverBust then
        local max_alcohol = get_int(status, "AlcoholMax")
        if max_alcohol ~= nil and max_alcohol ~= config.playerMaxAlcohol then
            state.savedPlayerMax = max_alcohol
            call_method(status, "SetAlcoholMax", config.playerMaxAlcohol)
        end
    end

    if state.playerSober then
        local current = get_int(status, "AlcoholCurrent")
        if current ~= nil and current > 0 then
            call_method(status, "SetCurrentAlcohol", 0, false)
        end
    end

    return false
end

LoopAsync(config.tickMs or 200, function()
    local ok, err = pcall(tick)
    if not ok then log("tick failed: " .. tostring(err)) end
    return false
end)

LoopAsync(config.espTickMs or 500, function()
    if not state.glassEsp then return false end
    local ok, err = pcall(function()
        local glasses = reveal_glasses()
        local parts = {}
        for i, entry in ipairs(glasses) do
            local value = entry.final_alcohol
            if value == nil then value = entry.alcohol end
            parts[#parts + 1] = string.format("[%d]%s", i, tostring(value))
        end
        local text = string.format("ESP %d: %s | %s", #glasses,
            table.concat(parts, " "), hand_summary())
        screen_message(text, config.espMessageSeconds)
    end)
    if not ok then log("esp tick failed: " .. tostring(err)) end
    return false
end)

-- IPC with the desktop trainer UI ------------------------------------------------

local IPC_DIR = nil
do
    local base = os.getenv("LOCALAPPDATA")
    if base then
        IPC_DIR = base .. "\\PUKEY_GODDESS_SHOT_TRICK\\Saved"
    end
end

local IPC_STATUS = IPC_DIR and (IPC_DIR .. "\\BCSTrainer_status.txt") or nil
local IPC_SEQ = IPC_DIR and (IPC_DIR .. "\\BCSTrainer_seq.txt") or nil

local ipc_seq = 0
if IPC_SEQ then
    local file = io.open(IPC_SEQ, "r")
    if file then
        local value = tonumber(file:read("*l") or "")
        if value then ipc_seq = value end
        file:close()
    end
end

local function glass_summary()
    local parts = {}
    for _, entry in ipairs(collect_glasses()) do
        parts[#parts + 1] = string.format("[%s]%s/%s",
            status_field(entry.label), tostring(entry.alcohol), tostring(entry.final_alcohol))
    end
    return table.concat(parts, " ")
end

local function handle_ipc_command(line)
    local parts = {}
    for token in line:gmatch("%S+") do parts[#parts + 1] = token end
    local command = parts[1]

    if command == "setstate" then
        local target = parts[2]
        local value = parts[3] == "1"
        if target == "neverBust" and state.playerNeverBust ~= value then
            toggle_player_never_bust()
        elseif target == "sober" and state.playerSober ~= value then
            toggle("player sober", "playerSober")
        elseif target == "esp" and state.glassEsp ~= value then
            toggle_glass_esp()
        elseif target == "coinLock" and state.coinLock ~= value then
            state.coinLock = value
            log("coin lock: " .. (value and "ON" or "OFF"))
        end
    elseif command == "action" then
        local action = parts[2]
        if action == "glassAlcohol" then
            set_glass_alcohol(tonumber(parts[3]), tonumber(parts[4]))
        elseif action == "glassAlcoholAdd" then
            add_glass_alcohol(tonumber(parts[3]), tonumber(parts[4]))
        elseif action == "glassAlcoholReset" then
            reset_glass_alcohol(tonumber(parts[3]))
        elseif action == "famBust" then
            bust_fam()
        elseif action == "famFill" then
            fill_fam()
        elseif action == "famAlcohol" then
            set_alcohol_for(false, tonumber(parts[3]))
        elseif action == "playerAlcohol" then
            set_alcohol_for(true, tonumber(parts[3]))
        elseif action == "famAlcoholAdd" then
            add_alcohol_for(false, tonumber(parts[3]))
        elseif action == "playerAlcoholAdd" then
            add_alcohol_for(true, tonumber(parts[3]))
        elseif action == "famLevel" then
            set_level_for(false, tonumber(parts[3]))
        elseif action == "playerLevel" then
            set_level_for(true, tonumber(parts[3]))
        elseif action == "famDrink" then
            simulate_drink(false, tonumber(parts[3]))
        elseif action == "playerDrink" then
            simulate_drink(true, tonumber(parts[3]))
        elseif action == "coins" then
            add_coins()
        elseif action == "lp" then
            add_lp()
        elseif action == "status" then
            print_status()
        elseif action == "disableAll" then
            disable_all()
        end
    elseif command == "set" then
        local key = parts[2]
        local value = tonumber(parts[3])
        if value ~= nil then
            if key == "playerMax" then
                config.playerMaxAlcohol = value
            elseif key == "coinAmount" then
                config.coinAmount = value
            elseif key == "lpAmount" then
                config.lpAmount = value
            end
        end
    end
end

local function write_ipc_status()
    if not IPC_STATUS then return end
    local player = find_status(true)
    local fam = find_status(false)
    local progress = find_progress()
    local lines = {}
    local function add(key, value)
        lines[#lines + 1] = key .. "=" .. tostring(value)
    end

    add("player_current", get_int(player, "AlcoholCurrent") or -1)
    add("player_max", get_int(player, "AlcoholMax") or -1)
    add("player_busted", get_bool(player, "bBusted") and 1 or 0)
    add("fam_current", get_int(fam, "AlcoholCurrent") or -1)
    add("fam_max", get_int(fam, "AlcoholMax") or -1)
    add("fam_busted", get_bool(fam, "bBusted") and 1 or 0)
    add("coins", get_int(progress, "CurrentCoins") or -1)
    add("lp_current", get_int(progress, "CurrentLP") or -1)
    add("lp_max", get_int(progress, "CurrentMaxLP") or -1)
    add("player_level", get_int(progress, "CurrentPlayerLevel") or -1)
    add("round", get_int(progress, "CurrentRound") or -1)
    add("player_drink_level", get_int(player, "Level") or -1)
    add("fam_drink_level", get_int(fam, "Level") or -1)
    add("player_consumed", get_int(player, "TotalAlcoholConsumed") or -1)
    add("fam_consumed", get_int(fam, "TotalAlcoholConsumed") or -1)
    add("toggle_neverBust", state.playerNeverBust and 1 or 0)
    add("toggle_sober", state.playerSober and 1 or 0)
    add("toggle_esp", state.glassEsp and 1 or 0)
    add("toggle_coinLock", state.coinLock and 1 or 0)
    add("hand", (hand_summary()):gsub("[\r\n]", " "))
    add("glasses", glass_summary())
    local glass_entries = collect_glasses()
    add("glass_count", #glass_entries)
    for i, entry in ipairs(glass_entries) do
        add(string.format("glass_%d", i), string.format("%d|%s|%s|%s|%s|%d|%d|%s",
            i,
            status_field(entry.label),
            tostring(entry.alcohol),
            tostring(entry.final_alcohol),
            tostring(entry.result_alcohol),
            entry.opened and 1 or 0,
            entry.known and 1 or 0,
            status_field(entry.drink_name)))
    end
    lines[#lines + 1] = "END"

    local file = io.open(IPC_STATUS, "w")
    if file then
        file:write(table.concat(lines, "\n"))
        file:close()
    end
end

LoopAsync(250, function()
    if not IPC_DIR then return false end

    local ok, err = pcall(function()
    local guard = 0
    while guard < 20 do
        local path = IPC_DIR .. string.format("\\BCSTrainer_cmd_%d.txt", ipc_seq + 1)
        local file = io.open(path, "r")
        if not file then break end
        local content = file:read("*a") or ""
        file:close()
        os.remove(path)
        ipc_seq = ipc_seq + 1

        if IPC_SEQ then
            local seq_file = io.open(IPC_SEQ, "w")
            if seq_file then
                seq_file:write(tostring(ipc_seq))
                seq_file:close()
            end
        end

        for line in content:gmatch("[^\r\n]+") do
            local ok, err = pcall(handle_ipc_command, line)
            if not ok then log("ipc command failed: " .. tostring(err)) end
        end
        guard = guard + 1
    end

    write_ipc_status()
    end)
    if not ok then log("ipc tick failed: " .. tostring(err)) end
    return false
end)

log("loaded. F1=never bust F2=sober F3=fam bust F4=fam fill F5=coins F6=LP F7=status F8=disable all F9=glass esp")
