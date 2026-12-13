Showroom = {}
Showroom.IsOpen = false

local currentDealershipId = nil
local showroomCam = nil
local previewVehicle = nil
local currentHeading = 0.0
local autoRotate = true
local currentColor = Config.Colors[1]
local savedPedCoords = nil
local savedPedHeading = 0.0

local function deletePreviewVehicle()
    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteEntity(previewVehicle)
    end
    previewVehicle = nil
end

local function getVehicleSpecs(modelHash)
    local maxSpeed = GetVehicleModelEstimatedMaxSpeed(modelHash) * 3.6 -- km/h
    local accel = GetVehicleModelAcceleration(modelHash)
    local braking = GetVehicleModelMaxBraking(modelHash)
    local traction = GetVehicleModelMaxTraction(modelHash)
    local seats = GetVehicleModelNumberOfSeats(modelHash)

    -- Normalize to clean 0-100 ratings + display values
    return {
        topSpeedKmh = math.floor(maxSpeed + 0.5),
        topSpeedMph = math.floor((maxSpeed * 0.621371) + 0.5),
        speedRating = math.min(100, math.floor((maxSpeed / 220.0) * 100)),
        accelRating = math.min(100, math.floor((accel / 0.45) * 100)),
        brakingRating = math.min(100, math.floor((braking / 1.4) * 100)),
        tractionRating = math.min(100, math.floor((traction / 3.0) * 100)),
        powerHp = math.floor(180 + (accel * 1450)),
        torqueNm = math.floor(220 + (accel * 1650)),
        seats = seats or 2
    }
end

local function spawnShowroomVehicle(spawncode, colorCfg)
    local dealer = ShUtils.GetDealership(currentDealershipId)
    if not dealer then return nil end

    deletePreviewVehicle()

    local model = joaat(spawncode)
    if not IsModelInCdimage(model) or not IsModelAVehicle(model) then
        return nil
    end

    if not lib.requestModel(model, 5000) then
        return nil
    end

    local spawn = dealer.showroom.vehicleSpawn
    RequestCollisionAtCoord(spawn.x, spawn.y, spawn.z)
    currentHeading = spawn.w
    local veh = CreateVehicle(model, spawn.x, spawn.y, spawn.z, currentHeading, false, false)
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleLights(veh, 2)
    SetVehicleEngineOn(veh, true, true, false)

    local c = colorCfg or currentColor or Config.Colors[1]
    SetVehicleColours(veh, c.primary, c.secondary)
    SetEntityVisible(veh, true, false)
    ResetEntityAlpha(veh)

    local interiorId = GetInteriorAtCoords(spawn.x, spawn.y, spawn.z)
    if interiorId ~= 0 then
        local roomHash = GetRoomKeyFromEntity(PlayerPedId())
        if roomHash ~= 0 then
            ForceRoomForEntity(veh, interiorId, roomHash)
        end
    end

    SetModelAsNoLongerNeeded(model)
    previewVehicle = veh

    if showroomCam and DoesEntityExist(veh) then
        PointCamAtEntity(showroomCam, veh, 0.0, 0.0, 0.0, true)
    end

    return getVehicleSpecs(model)
end

function Showroom.Open(dealershipId)
    if Showroom.IsOpen then return end
    local dealer = ShUtils.GetDealership(dealershipId)
    if not dealer then return end

    local res = lib.callback.await('sh_dealership:server:getShowroomData', false, dealershipId)
    if not res or not res.ok then
        lib.notify({ title = 'Showroom', description = (res and res.error) or 'Failed to load showroom', type = 'error' })
        return
    end

    currentDealershipId = dealershipId
    Showroom.IsOpen = true
    currentColor = Config.Colors[1]
    autoRotate = true

    -- Move player ped (invisible & frozen) to cameraCoords so GTA streams the exact MLO room
    local ped = PlayerPedId()
    savedPedCoords = GetEntityCoords(ped)
    savedPedHeading = GetEntityHeading(ped)

    local camCoords = dealer.showroom.cameraCoords
    local lookAt = dealer.showroom.cameraLookAt
    RequestCollisionAtCoord(camCoords.x, camCoords.y, camCoords.z)
    SetEntityVisible(ped, false, false)
    FreezeEntityPosition(ped, true)
    SetEntityCoordsNoOffset(ped, camCoords.x, camCoords.y, camCoords.z, false, false, false)
    Wait(150)

    -- Setup camera (supports vector4 or vector3)
    SetFocusPosAndVel(camCoords.x, camCoords.y, camCoords.z, 0.0, 0.0, 0.0)
    showroomCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(showroomCam, camCoords.x, camCoords.y, camCoords.z)
    if lookAt then
        PointCamAtCoord(showroomCam, lookAt.x, lookAt.y, lookAt.z)
    elseif camCoords.w then
        SetCamRot(showroomCam, -10.0, 0.0, camCoords.w, 2)
    end
    SetCamFov(showroomCam, 45.0)
    SetCamActive(showroomCam, true)
    RenderScriptCams(true, true, 500, true, true)

    DisplayRadar(false)

    -- Spawn first vehicle if available
    local initialSpecs = nil
    if res.vehicles and #res.vehicles > 0 then
        initialSpecs = spawnShowroomVehicle(res.vehicles[1].spawncode, currentColor)
    end

    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openShowroom',
        data = {
            dealership = res.dealership,
            categories = res.categories,
            colors = res.colors,
            vehicles = res.vehicles,
            initialSpecs = initialSpecs,
            currency = Config.Currency
        }
    })

    -- Smooth rotation thread
    CreateThread(function()
        local speed = dealer.showroom.rotateSpeed or 0.35
        while Showroom.IsOpen do
            Wait(0)
            if previewVehicle and DoesEntityExist(previewVehicle) and autoRotate then
                currentHeading = (currentHeading + speed) % 360.0
                SetEntityHeading(previewVehicle, currentHeading)
            end
        end
    end)
end

function Showroom.Close()
    if not Showroom.IsOpen then return end
    Showroom.IsOpen = false
    currentDealershipId = nil

    deletePreviewVehicle()
    ClearFocus()

    local ped = PlayerPedId()
    if savedPedCoords then
        SetEntityCoordsNoOffset(ped, savedPedCoords.x, savedPedCoords.y, savedPedCoords.z, false, false, false)
        SetEntityHeading(ped, savedPedHeading or 0.0)
        savedPedCoords = nil
    end
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)

    if showroomCam then
        RenderScriptCams(false, true, 400, true, true)
        DestroyCam(showroomCam, false)
        showroomCam = nil
    end

    DisplayRadar(true)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeAll' })
end

-- NUI Callbacks
RegisterNUICallback('showroom:close', function(_, cb)
    Showroom.Close()
    cb({ ok = true })
end)

RegisterNUICallback('showroom:selectVehicle', function(data, cb)
    if not Showroom.IsOpen or not data or not data.spawncode then
        cb({ ok = false })
        return
    end
    local specs = spawnShowroomVehicle(data.spawncode, currentColor)
    cb({ ok = true, specs = specs })
end)

RegisterNUICallback('showroom:selectColor', function(data, cb)
    if not Showroom.IsOpen or not data or not data.colorId then
        cb({ ok = false })
        return
    end
    currentColor = ShUtils.GetColorConfig(data.colorId)
    if previewVehicle and DoesEntityExist(previewVehicle) then
        SetVehicleColours(previewVehicle, currentColor.primary, currentColor.secondary)
    end
    cb({ ok = true })
end)

RegisterNUICallback('showroom:rotate', function(data, cb)
    if previewVehicle and DoesEntityExist(previewVehicle) and data and data.delta then
        autoRotate = false
        currentHeading = (currentHeading + (tonumber(data.delta) * 0.45)) % 360.0
        SetEntityHeading(previewVehicle, currentHeading)
    end
    cb({ ok = true })
end)

RegisterNUICallback('showroom:toggleAutoRotate', function(data, cb)
    autoRotate = data and data.enabled == true
    cb({ ok = true })
end)

RegisterNUICallback('showroom:testDrive', function(data, cb)
    if not Showroom.IsOpen or not currentDealershipId or not data or not data.spawncode then
        cb({ ok = false, error = 'Invalid request' })
        return
    end
    local dId = currentDealershipId
    local code = data.spawncode
    local colorCfg = currentColor
    cb({ ok = true })
    CreateThread(function()
        Showroom.Close()
        Wait(100)
        TestDrive.Start(dId, code, colorCfg)
    end)
end)
