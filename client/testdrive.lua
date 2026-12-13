TestDrive = {}
local activeSession = nil

local function cleanupTestDrive(reason, skipServerNotify)
    if not activeSession then return end
    local session = activeSession
    activeSession = nil

    SendNUIMessage({ action = 'hideTestDriveHud' })

    if session.vehicle and DoesEntityExist(session.vehicle) then
        DeleteEntity(session.vehicle)
    end

    if not skipServerNotify then
        lib.callback.await('sh_dealership:server:endTestDrive', false, reason)
    end

    if Config.TestDrive.ReturnToDealership then
        local dealer = ShUtils.GetDealership(session.dealershipId)
        local targetCoords = (dealer and dealer.showroom and dealer.showroom.interactCoords) or session.returnCoords
        if targetCoords then
            DoScreenFadeOut(300)
            Wait(350)
            local ped = PlayerPedId()
            RequestCollisionAtCoord(targetCoords.x, targetCoords.y, targetCoords.z)
            SetEntityCoords(ped, targetCoords.x, targetCoords.y, targetCoords.z, false, false, false, false)
            if targetCoords.w then
                SetEntityHeading(ped, targetCoords.w)
            elseif dealer and dealer.npc and dealer.npc.coords then
                SetEntityHeading(ped, dealer.npc.coords.w or 0.0)
            end
            Wait(150)
            DoScreenFadeIn(300)
        end
    end

    lib.notify({
        title = 'Test Drive Ended',
        description = reason or 'Returned to dealership.',
        type = 'inform'
    })

    if Config.TestDrive.ReturnToDealership and session.dealershipId and Showroom and Showroom.Open then
        Wait(150)
        Showroom.Open(session.dealershipId)
    end
end

function TestDrive.Start(dealershipId, spawncode, colorCfg)
    if activeSession then
        lib.notify({ title = 'Test Drive', description = 'You already have an active test drive.', type = 'error' })
        return
    end

    local res = lib.callback.await('sh_dealership:server:startTestDrive', false, dealershipId, spawncode)
    if not res or not res.ok then
        lib.notify({ title = 'Test Drive', description = (res and res.error) or 'Unable to start test drive', type = 'error' })
        return
    end

    local data = res.data
    local model = joaat(data.spawncode)
    if not lib.requestModel(model, 5000) then
        lib.callback.await('sh_dealership:server:endTestDrive', false, 'Model load failed')
        lib.notify({ title = 'Test Drive', description = 'Failed to load vehicle model.', type = 'error' })
        return
    end

    DoScreenFadeOut(300)
    Wait(350)

    local ped = PlayerPedId()
    local sc = data.spawnCoords
    local sx, sy, sz, sw = tonumber(sc.x), tonumber(sc.y), tonumber(sc.z), tonumber(sc.w) or 0.0
    RequestCollisionAtCoord(sx, sy, sz)
    SetEntityCoords(ped, sx + 2.0, sy, sz, false, false, false, false)
    ClearAreaOfVehicles(sx, sy, sz, 4.0, false, false, false, false, false)
    Wait(250)

    if not HasModelLoaded(model) then
        lib.requestModel(model, 5000)
    end

    -- Spawn local vehicle in the isolated test-drive routing bucket (immune to OneSync bucket culling)
    local veh = CreateVehicle(model, sx, sy, sz, sw, false, false)
    local spawnWait = 0
    while not DoesEntityExist(veh) and spawnWait < 20 do
        Wait(50)
        spawnWait = spawnWait + 1
    end

    if not DoesEntityExist(veh) then
        SetModelAsNoLongerNeeded(model)
        DoScreenFadeIn(300)
        lib.callback.await('sh_dealership:server:endTestDrive', false, 'Vehicle failed to spawn')
        lib.notify({ title = 'Test Drive', description = 'Failed to spawn test drive vehicle.', type = 'error' })
        return
    end

    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    SetVehicleNumberPlateText(veh, 'TEST DRV')
    if colorCfg then
        SetVehicleColours(veh, colorCfg.primary or 0, colorCfg.secondary or 0)
    end
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleDoorsLockedForAllPlayers(veh, false)
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehicleEngineOn(veh, true, true, false)
    SetModelAsNoLongerNeeded(model)

    TaskWarpPedIntoVehicle(ped, veh, -1)
    TriggerEvent('vehiclekeys:client:SetOwner', 'TEST DRV')

    Wait(200)
    DoScreenFadeIn(300)

    local duration = data.duration or 60
    activeSession = {
        vehicle = veh,
        dealershipId = data.dealershipId,
        spawncode = data.spawncode,
        returnCoords = data.returnCoords,
        remaining = duration,
        label = data.label
    }

    SendNUIMessage({
        action = 'showTestDriveHud',
        data = {
            vehicleLabel = data.label,
            remaining = duration
        }
    })

    -- Countdown & state monitor thread
    CreateThread(function()
        Wait(1000) -- Brief grace period after warp/fade
        local lastTick = GetGameTimer()
        while activeSession do
            Wait(100)
            if not activeSession then break end

            local currentPed = PlayerPedId()
            local v = activeSession.vehicle

            if not DoesEntityExist(v) or IsEntityDead(v) or GetVehicleEngineHealth(v) <= -400.0 then
                cleanupTestDrive('Test drive vehicle was destroyed.')
                break
            end

            if GetVehiclePedIsIn(currentPed, false) ~= v then
                cleanupTestDrive('You exited the test drive vehicle.')
                break
            end

            -- Manual end key: Backspace (177) or X (73)
            if IsControlJustReleased(0, 177) then
                cleanupTestDrive('Test drive ended manually.')
                break
            end

            local now = GetGameTimer()
            if (now - lastTick) >= 1000 then
                lastTick = now
                activeSession.remaining = activeSession.remaining - 1
                SendNUIMessage({
                    action = 'updateTestDriveHud',
                    data = { remaining = math.max(0, activeSession.remaining) }
                })

                if activeSession.remaining <= 0 then
                    cleanupTestDrive('Test drive time expired.')
                    break
                end
            end
        end
    end)
end

RegisterNetEvent('sh_dealership:client:forceEndTestDrive', function(reason)
    cleanupTestDrive(reason or 'Test drive ended by server.', true)
end)
