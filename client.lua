local ESX = exports['es_extended']:getSharedObject()

local hasPerm = false
local myLevel = 0

-- blips
local blipsEnabled = false
local blips = {}

-- outfit
local outfitEnabled = false
local savedSkin = nil

-- noclip
local noclipEnabled = false
local noclipSpeedLevel = 2

-- ghost
local ghostEnabled = false

-- conceal state cache (so we can revert safely)
-- concealedPlayers[sid] = true/false
local concealedPlayers = {}
-- concealedVehicles[netId] = true/false
local concealedVehicles = {}

local function notify(msg)
    BeginTextCommandThefeedPost("STRING")
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, false)
end

local function rotationToDirection(rot)
    local z = math.rad(rot.z)
    local x = math.rad(rot.x)
    local num = math.abs(math.cos(x))
    return vector3(-math.sin(z) * num, math.cos(z) * num, math.sin(x))
end

local function refreshPerm()
    ESX.TriggerServerCallback('moritz-adminlite:getPerm', function(ok, lvl)
        hasPerm = ok == true
        myLevel = tonumber(lvl) or 0
    end)
end

CreateThread(function()
    while not ESX do Wait(100) end
    Wait(800)
    refreshPerm()
    while true do
        Wait(15000)
        refreshPerm()
    end
end)

local function canUse()
    return hasPerm == true and myLevel >= 1
end

-- ============================================================
-- Helpers: Vehicle Occupants (server IDs) + vehicle NetId
-- ============================================================
local function getVehicleOccupantsServerIds(veh)
    local list = {}
    if not veh or veh == 0 then return list end

    local maxP = GetVehicleMaxNumberOfPassengers(veh) or 0
    for seat = -1, maxP do
        local ped = GetPedInVehicleSeat(veh, seat)
        if ped and ped ~= 0 and IsPedAPlayer(ped) then
            local ply = NetworkGetPlayerIndexFromPed(ped)
            if ply and ply ~= -1 then
                local sid = GetPlayerServerId(ply)
                if sid and sid ~= 0 then
                    list[#list + 1] = sid
                end
            end
        end
    end

    return list
end

local function getDriverVehicleNetIdIfDriver()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh and veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
        if NetworkGetEntityIsNetworked(veh) then
            return NetworkGetNetworkIdFromEntity(veh), veh
        end
    end
    return 0, 0
end

local function getControlledEntity()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh and veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
        return veh
    end
    return ped
end

-- ============================================================
-- Local visuals (ONLY for yourself)
-- Ghost: you see yourself semi transparent
-- Noclip: you see yourself invisible
-- ============================================================
local function resetEntityVisual(ent)
    if not ent or ent == 0 then return end
    SetEntityVisible(ent, true, false)
    ResetEntityAlpha(ent)
end

local function makeEntityAlpha(ent, a)
    if not ent or ent == 0 then return end
    SetEntityVisible(ent, true, false)
    SetEntityAlpha(ent, a, false)
end

local function makeEntityFullyInvisible(ent)
    if not ent or ent == 0 then return end
    SetEntityVisible(ent, false, false)
    SetEntityAlpha(ent, 0, false)
end

local function applySelfVisuals()
    local ped = PlayerPedId()
    if not ped or ped == 0 then return end

    local veh = GetVehiclePedIsIn(ped, false)

    -- reset baseline
    resetEntityVisual(ped)
    if veh and veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
        resetEntityVisual(veh)
    end

    if noclipEnabled then
        makeEntityFullyInvisible(ped)
        if veh and veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            makeEntityFullyInvisible(veh)
        end
        return
    end

    if ghostEnabled then
        local a = (Config.Ghost and Config.Ghost.SelfAlpha) or 180
        makeEntityAlpha(ped, a)
        return
    end
end

-- ============================================================
-- OneSync Conceal (for OTHER clients)
-- We do NOT use routing buckets, because that kills NPCs/ambient.
-- ============================================================
local function concealPlayerByServerId(serverId, enable)
    local mySid = GetPlayerServerId(PlayerId())
    if tonumber(serverId) == tonumber(mySid) then
        -- never conceal yourself via network-conceal on your own client
        return
    end

    local ply = GetPlayerFromServerId(serverId)
    if not ply or ply == -1 then
        return
    end

    NetworkConcealPlayer(ply, enable, false)
    concealedPlayers[serverId] = enable == true
end

local function concealVehicleByNetId(netId, enable)
    netId = tonumber(netId) or 0
    if netId == 0 then return end

    -- If we are inside that vehicle, don't conceal it locally (otherwise camera/seat gets weird).
    local myPed = PlayerPedId()
    local myVeh = GetVehiclePedIsIn(myPed, false)

    local veh = NetToVeh(netId)
    if veh and veh ~= 0 then
        if myVeh ~= 0 and veh == myVeh then
            -- skip local conceal for own vehicle if you're inside
            return
        end

        NetworkConcealEntity(veh, enable)
        concealedVehicles[netId] = enable == true
    end
end

-- Retry helper: entities might not exist yet on client, so we attempt for a short time
local function tryConcealVehicleWithRetry(netId, enable)
    netId = tonumber(netId) or 0
    if netId == 0 then return end

    CreateThread(function()
        local tries = 0
        while tries < 50 do -- ~5s
            local veh = NetToVeh(netId)
            if veh and veh ~= 0 then
                concealVehicleByNetId(netId, enable)
                return
            end
            tries = tries + 1
            Wait(100)
        end
    end)
end

-- ============================================================
-- Sync events from server
-- ============================================================
RegisterNetEvent('moritz-adminlite:syncGhost', function(targetSid, enabled)
    targetSid = tonumber(targetSid)
    enabled = enabled == true

    concealPlayerByServerId(targetSid, enabled)
end)

RegisterNetEvent('moritz-adminlite:syncNoclip', function(driverSid, enabled, vehicleNetId, occupants)
    driverSid = tonumber(driverSid)
    enabled = enabled == true
    vehicleNetId = tonumber(vehicleNetId) or 0
    occupants = occupants or {}

    -- conceal driver
    concealPlayerByServerId(driverSid, enabled)

    -- conceal vehicle (if provided)
    if vehicleNetId ~= 0 then
        tryConcealVehicleWithRetry(vehicleNetId, enabled)
    end

    -- conceal occupants (passengers)
    for _, sid in ipairs(occupants) do
        sid = tonumber(sid)
        if sid and sid ~= 0 then
            concealPlayerByServerId(sid, enabled)
        end
    end
end)

-- ============================================================
-- Ped wechsel (respawn/skin) -> visuals erneut
-- ============================================================
CreateThread(function()
    local lastPed = 0
    while true do
        local ped = PlayerPedId()
        if ped ~= 0 and ped ~= lastPed then
            lastPed = ped
            if ghostEnabled or noclipEnabled then
                Wait(250)
                applySelfVisuals()
            end
        end
        Wait(500)
    end
end)

-- ===== Blips =====
local function clearBlips()
    for sid, b in pairs(blips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
        blips[sid] = nil
    end
end

local function setBlipForPlayer(serverId, player)
    local ped = GetPlayerPed(player)
    if not ped or ped == 0 then return end

    local b = blips[serverId]
    if not b or not DoesBlipExist(b) then
        b = AddBlipForEntity(ped)
        blips[serverId] = b
        SetBlipSprite(b, 1)
        SetBlipScale(b, 0.85)
        SetBlipAsShortRange(b, false)
    else
        local curEnt = GetBlipInfoIdEntityIndex(b)
        if curEnt ~= ped then
            RemoveBlip(b)
            b = AddBlipForEntity(ped)
            blips[serverId] = b
            SetBlipSprite(b, 1)
            SetBlipScale(b, 0.85)
            SetBlipAsShortRange(b, false)
        end
    end

    local name = GetPlayerName(player) or 'Player'
    BeginTextCommandSetBlipName("STRING")
    AddTextComponentString(('%s [%s]'):format(name, serverId))
    EndTextCommandSetBlipName(b)
end

CreateThread(function()
    while true do
        if blipsEnabled then
            local players = GetActivePlayers()
            local alive = {}

            for _, p in ipairs(players) do
                local sid = GetPlayerServerId(p)
                alive[sid] = true
                setBlipForPlayer(sid, p)
            end

            for sid, b in pairs(blips) do
                if not alive[sid] and DoesBlipExist(b) then
                    RemoveBlip(b)
                    blips[sid] = nil
                end
            end

            Wait(Config.BlipRefreshMs or 5000)
        else
            Wait(400)
        end
    end
end)

RegisterCommand('moritzadminblips', function()
    if not canUse() then return notify('~r~Kein Zugriff.') end

    blipsEnabled = not blipsEnabled
    if not blipsEnabled then
        clearBlips()
        notify('~y~Admin Blips: ~r~AUS')
    else
        notify('~y~Admin Blips: ~g~AN')
    end
end, false)

-- ===== Outfit =====
local function saveCurrentSkin()
    local ped = PlayerPedId()
    savedSkin = { comp = {} }
    for i = 0, 11 do
        savedSkin.comp[i] = {
            drawable = GetPedDrawableVariation(ped, i),
            texture  = GetPedTextureVariation(ped, i),
            palette  = GetPedPaletteVariation(ped, i)
        }
    end
end

local function restoreSavedSkin()
    if not savedSkin then return end
    local ped = PlayerPedId()
    for compId, v in pairs(savedSkin.comp) do
        SetPedComponentVariation(ped, compId, v.drawable, v.texture, v.palette)
    end
end

local function applyOutfit(level, forcedSex)
    local cfg = Config.Outfits and Config.Outfits[level]
    if not cfg then return false end

    local ped = PlayerPedId()

    local isMale
    if forcedSex == 'male' then
        isMale = true
    elseif forcedSex == 'female' then
        isMale = false
    else
        local model = GetEntityModel(ped)
        isMale = (model == GetHashKey('mp_m_freemode_01'))
    end

    local o = isMale and cfg.male or cfg.female
    if not o then return false end

    if o.pants_1 then SetPedComponentVariation(ped, 4, o.pants_1, o.pants_2 or 0, 2) end
    if o.tshirt_1 then SetPedComponentVariation(ped, 8, o.tshirt_1, o.tshirt_2 or 0, 2) end
    if o.torso_1 then SetPedComponentVariation(ped, 11, o.torso_1, o.torso_2 or 0, 2) end
    if o.arms then SetPedComponentVariation(ped, 3, o.arms, 0, 2) end

    return true
end

RegisterCommand('moritzadminoutfit', function(_, args)
    if not canUse() then return notify('~r~Kein Zugriff.') end

    local forced = nil
    if args and args[1] then
        local a = tostring(args[1]):lower()
        if a == 'male' or a == 'm' then forced = 'male' end
        if a == 'female' or a == 'f' then forced = 'female' end
    end

    outfitEnabled = not outfitEnabled

    if outfitEnabled then
        saveCurrentSkin()
        local ok = applyOutfit(myLevel, forced)
        if ok then
            notify(('~y~Admin Outfit (Level %d): ~g~AN'):format(myLevel))
        else
            outfitEnabled = false
            notify('~r~Kein Outfit für deinen Level konfiguriert.')
        end
    else
        restoreSavedSkin()
        notify('~y~Admin Outfit: ~r~AUS')
    end
end, false)

-- ===== Ghostmode (conceal for others, alpha for self) =====
local function setGhost(state)
    if not (Config.Ghost and Config.Ghost.Enabled) then
        notify('~r~Ghostmode ist deaktiviert.')
        return
    end

    if state == true and noclipEnabled then
        notify('~y~Ghostmode: ~r~Nicht möglich während Noclip.')
        return
    end

    ghostEnabled = state == true
    TriggerServerEvent('moritz-adminlite:setGhost', ghostEnabled)
    applySelfVisuals()

    if ghostEnabled then
        notify('~y~Ghostmode: ~g~AN')
    else
        notify('~y~Ghostmode: ~r~AUS')
    end
end

RegisterCommand('moritzadminghost', function()
    if not canUse() then return notify('~r~Kein Zugriff.') end
    setGhost(not ghostEnabled)
end, false)

-- ===== Noclip (conceal for others + self invisible) =====
local function setNoClip(state)
    if not (Config.Noclip and Config.Noclip.Enabled) then
        notify('~r~Noclip ist deaktiviert.')
        return
    end

    if state == true and ghostEnabled then
        setGhost(false)
    end

    noclipEnabled = state == true

    local ent = getControlledEntity()
    if noclipEnabled then
        SetEntityCollision(ent, false, false)
        FreezeEntityPosition(ent, true)
        SetEntityInvincible(ent, true)

        local netId, veh = getDriverVehicleNetIdIfDriver()
        local occ = {}
        if veh ~= 0 then
            occ = getVehicleOccupantsServerIds(veh)
        end

        TriggerServerEvent('moritz-adminlite:setNoclip', true, netId, occ)
        applySelfVisuals()
        notify(('~y~Noclip: ~g~AN ~s~(Speed %d)'):format(noclipSpeedLevel))
    else
        SetEntityCollision(ent, true, true)
        FreezeEntityPosition(ent, false)
        SetEntityInvincible(ent, false)

        TriggerServerEvent('moritz-adminlite:setNoclip', false, 0, {})
        applySelfVisuals()
        notify('~y~Noclip: ~r~AUS')
    end
end

RegisterCommand('moritzadminnoclip', function()
    if not canUse() then return notify('~r~Kein Zugriff.') end
    setNoClip(not noclipEnabled)
end, false)

RegisterCommand('moritzadminnoclipspeed', function(_, args)
    if not canUse() then return notify('~r~Kein Zugriff.') end

    local v = args and args[1] and tonumber(args[1]) or nil
    if v then
        if v < 1 then v = 1 end
        if v > 4 then v = 4 end
        noclipSpeedLevel = v
    else
        noclipSpeedLevel = noclipSpeedLevel + 1
        if noclipSpeedLevel > 4 then noclipSpeedLevel = 1 end
    end

    notify(('~y~Noclip Speed: ~b~%d'):format(noclipSpeedLevel))
end, false)

-- Noclip Movement
CreateThread(function()
    while true do
        if noclipEnabled then
            local ent = getControlledEntity()
            local camRot = GetGameplayCamRot(2)
            local dir = rotationToDirection(camRot)
            local speed = (Config.NoclipSpeeds and Config.NoclipSpeeds[noclipSpeedLevel]) or 3.5

            DisableControlAction(0, 32, true)
            DisableControlAction(0, 33, true)
            DisableControlAction(0, 34, true)
            DisableControlAction(0, 35, true)
            DisableControlAction(0, 22, true)
            DisableControlAction(0, 36, true)

            local x, y, z = table.unpack(GetEntityCoords(ent))
            local move = vector3(0.0, 0.0, 0.0)

            if IsDisabledControlPressed(0, 32) then move = move + dir end
            if IsDisabledControlPressed(0, 33) then move = move - dir end

            local heading = camRot.z
            local rightDir = rotationToDirection(vector3(0.0, 0.0, heading + 90.0))

            if IsDisabledControlPressed(0, 35) then move = move - rightDir end
            if IsDisabledControlPressed(0, 34) then move = move + rightDir end

            if IsDisabledControlPressed(0, 22) then move = move + vector3(0.0, 0.0, 1.0) end
            if IsDisabledControlPressed(0, 36) then move = move - vector3(0.0, 0.0, 1.0) end

            if #(move) > 0.001 then
                move = move / #(move)
                local newPos = vector3(x, y, z) + (move * speed)
                SetEntityCoordsNoOffset(ent, newPos.x, newPos.y, newPos.z, true, true, true)
            end

            Wait(0)
        else
            Wait(250)
        end
    end
end)

-- While noclip enabled and driver in vehicle: keep occupants concealed for others + vehicle concealed for others
CreateThread(function()
    while true do
        if noclipEnabled then
            local netId, veh = getDriverVehicleNetIdIfDriver()
            if veh ~= 0 and netId ~= 0 then
                TriggerServerEvent('moritz-adminlite:setNoclip', true, netId, getVehicleOccupantsServerIds(veh))
            end
            Wait(1500)
        else
            Wait(1200)
        end
    end
end)
