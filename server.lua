local ESX = exports['es_extended']:getSharedObject()

-- cache[src] = { ok=bool, level=int, group=string, ts=ms }
local cache = {}

local function resolvePerm(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer or not xPlayer.getGroup then
        return false, 0, nil
    end

    local g = xPlayer.getGroup()
    if not g then
        return false, 0, nil
    end

    local entry = Config.ESXGroups and Config.ESXGroups[g]
    if not entry then
        return false, 0, g
    end

    local lvl = tonumber(entry.level) or 0
    if lvl < 1 then
        return false, 0, g
    end

    return true, lvl, g
end

local function refresh(src)
    local ok, lvl, group = resolvePerm(src)
    cache[src] = {
        ok = ok,
        level = lvl,
        group = group,
        ts = GetGameTimer()
    }
    return ok, lvl, group
end

local function canUse(src)
    local c = cache[src]
    if not c or (GetGameTimer() - (c.ts or 0)) > 15000 then
        local ok, lvl = refresh(src)
        return ok == true and (tonumber(lvl) or 0) >= 1
    end
    return c.ok == true and (tonumber(c.level) or 0) >= 1
end

-- ============================================================
-- GHOST: conceal player for everyone else (OneSync safe)
-- ============================================================
RegisterNetEvent('moritz-adminlite:setGhost', function(state)
    local src = source
    if not canUse(src) then return end
    if not Config.Ghost or not Config.Ghost.Enabled then return end

    local enable = (state == true)
    -- broadcast to ALL clients; they will ignore if target == self
    TriggerClientEvent('moritz-adminlite:syncGhost', -1, src, enable)
end)

-- ============================================================
-- NOCLIP: conceal player for everyone else + optionally vehicle + occupants
-- Client sends: enabled, vehicleNetId (0 if none), occupants = { serverIds... }
-- ============================================================
RegisterNetEvent('moritz-adminlite:setNoclip', function(state, vehicleNetId, occupants)
    local src = source
    if not canUse(src) then return end
    if not Config.Noclip or not Config.Noclip.Enabled then return end

    local enable = (state == true)
    vehicleNetId = tonumber(vehicleNetId) or 0
    occupants = occupants or {}

    -- broadcast to ALL clients; they will ignore concealing themselves locally
    TriggerClientEvent('moritz-adminlite:syncNoclip', -1, src, enable, vehicleNetId, occupants)
end)

-- ============================================================
-- Housekeeping
-- ============================================================
local function cleanupFor(src)
    cache[src] = nil

    -- Best effort: if someone leaves while ghost/noclip enabled, un-conceal for everyone
    TriggerClientEvent('moritz-adminlite:syncGhost', -1, src, false)
    TriggerClientEvent('moritz-adminlite:syncNoclip', -1, src, false, 0, {})
end

AddEventHandler('playerDropped', function()
    local src = source
    cleanupFor(src)
end)

AddEventHandler('esx:playerLoaded', function(src)
    refresh(src)
end)

AddEventHandler('playerJoining', function()
    local src = source
    SetTimeout(1500, function()
        refresh(src)
    end)
end)

ESX.RegisterServerCallback('moritz-adminlite:getPerm', function(source, cb)
    local c = cache[source]
    if not c or (GetGameTimer() - (c.ts or 0)) > 15000 then
        local ok, lvl = refresh(source)
        cb(ok, lvl)
        return
    end

    cb(c.ok == true, tonumber(c.level) or 0)
end)
