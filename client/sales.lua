local pendingInvoiceUid = nil
local pendingTestInvoiceData = nil
local cinematicActive = false
local skipRequested = false

RegisterNetEvent('sh_dealership:client:receiveInvoice', function(data)
    if not data or not data.invoiceUid then return end
    if MDT and MDT.IsOpen then
        MDT.IsOpen = false
    end
    pendingInvoiceUid = data.invoiceUid
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openInvoice',
        data = data
    })
end)

RegisterNUICallback('invoice:respond', function(data, cb)
    local uid = pendingInvoiceUid
    if not uid then
        SetNuiFocus(false, false)
        cb({ ok = false, error = 'No active invoice' })
        return
    end

    local accepted = data and data.accepted == true
    local paymentMethod = (data and data.paymentMethod == 'cash') and 'cash' or 'bank'

    if uid == '__TEST_INVOICE__' then
        local testData = pendingTestInvoiceData
        pendingInvoiceUid = nil
        pendingTestInvoiceData = nil
        SetNuiFocus(false, false)
        SendNUIMessage({ action = 'closeAll' })

        if accepted and testData then
            lib.notify({ title = 'Test Purchase', description = ('Accepted test invoice (%s). Starting cinematic...'):format(paymentMethod), type = 'success' })
            TriggerEvent('sh_dealership:client:startDeliveryCinematic', testData)
        else
            lib.notify({ title = 'Test Purchase', description = 'Declined test invoice.', type = 'inform' })
        end
        cb({ ok = true })
        return
    end

    local res = lib.callback.await('sh_dealership:server:respondInvoice', false, uid, accepted, paymentMethod)
    if not accepted or (res and res.ok) then
        pendingInvoiceUid = nil
        SetNuiFocus(false, false)
        SendNUIMessage({ action = 'closeAll' })
    end

    if res and not res.ok then
        lib.notify({ title = 'Purchase Failed', description = res.message or 'Transaction failed', type = 'error' })
    end

    cb(res or { ok = false })
end)

RegisterNUICallback('cinematic:skip', function(_, cb)
    if Config.Cinematic.AllowSkip and cinematicActive then
        skipRequested = true
    end
    cb({ ok = true })
end)

RegisterNetEvent('sh_dealership:client:startDeliveryCinematic', function(data)
    if not data or not data.dealershipId or not data.spawncode then return end
    local dealer = ShUtils.GetDealership(data.dealershipId)
    if not dealer or not dealer.delivery then return end

    local model = joaat(data.spawncode)
    if not lib.requestModel(model, 5000) then
        lib.notify({ title = 'Vehicle Delivery', description = 'Failed to load your purchased vehicle.', type = 'error' })
        return
    end

    local fadeTime = Config.Cinematic.FadeTime or 500
    DoScreenFadeOut(fadeTime)
    Wait(fadeTime + 50)

    -- Open showroom exit door if configured
    if dealer.delivery.doorHash and dealer.delivery.doorCoords then
        local dc = dealer.delivery.doorCoords
        SetStateOfClosestDoorOfType(dealer.delivery.doorHash, dc.x, dc.y, dc.z, false, 0.0, false)
    end

    -- Spawn the ACTUAL purchased vehicle entity
    local sc = dealer.delivery.spawnCoords
    local veh = CreateVehicle(model, sc.x, sc.y, sc.z, sc.w, true, false)
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    SetVehicleNumberPlateText(veh, data.plate)
    if data.color then
        SetVehicleColours(veh, data.color.primary or 0, data.color.secondary or 0)
    end
    SetVehicleEngineOn(veh, true, true, false)
    SetModelAsNoLongerNeeded(model)

    local ped = PlayerPedId()
    TaskWarpPedIntoVehicle(ped, veh, -1)
    SharedFW.GiveVehicleKeys(veh, data.plate)

    -- If cinematic is disabled, hand control immediately
    if not Config.Cinematic.Enabled then
        DoScreenFadeIn(fadeTime)
        lib.notify({
            title = 'Congratulations!',
            description = ('Your %s (%s) is ready!'):format(data.label, data.plate),
            type = 'success'
        })
        return
    end

    cinematicActive = true
    skipRequested = false

    DisplayRadar(false)
    local camStart = dealer.delivery.cameraStart
    local camEnd = dealer.delivery.cameraEnd
    local stopCoords = dealer.delivery.stopCoords

    local cam1 = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam1, camStart.x, camStart.y, camStart.z)
    PointCamAtEntity(cam1, veh, 0.0, 0.0, 0.0, true)
    SetCamFov(cam1, 48.0)

    local cam2 = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam2, camEnd.x, camEnd.y, camEnd.z)
    PointCamAtEntity(cam2, veh, 0.0, 0.0, 0.0, true)
    SetCamFov(cam2, 42.0)

    SetCamActive(cam1, true)
    RenderScriptCams(true, false, 0, true, true)

    local duration = Config.Cinematic.Duration or 8500
    SetCamActiveWithInterp(cam2, cam1, duration, 1, 1)

    -- Drive the actual purchased vehicle out of the showroom
    TaskVehicleDriveToCoord(ped, veh, stopCoords.x, stopCoords.y, stopCoords.z, Config.Cinematic.RolloutSpeed or 4.5, 0, model, 786603, 1.5, true)

    DoScreenFadeIn(fadeTime)

    SendNUIMessage({
        action = 'showCinematicOverlay',
        data = {
            vehicleLabel = data.label,
            plate = data.plate,
            allowSkip = Config.Cinematic.AllowSkip
        }
    })

    local startTime = GetGameTimer()
    while cinematicActive do
        Wait(50)
        local elapsed = GetGameTimer() - startTime
        local vCoords = GetEntityCoords(veh)
        local distToStop = #(vCoords - stopCoords)

        -- Allow Spacebar (22) or Enter (191) to skip
        if Config.Cinematic.AllowSkip and (IsControlJustReleased(0, 22) or IsControlJustReleased(0, 191)) then
            skipRequested = true
        end

        if skipRequested or elapsed >= duration or distToStop <= 2.2 then
            break
        end
    end

    -- Finish sequence and hand full control to customer
    ClearPedTasks(ped)
    if skipRequested then
        SetEntityCoords(veh, stopCoords.x, stopCoords.y, stopCoords.z, false, false, false, false)
        SetVehicleOnGroundProperly(veh)
    end
    BringVehicleToHalt(veh, 1.5, 1, false)

    SendNUIMessage({ action = 'hideCinematicOverlay' })
    RenderScriptCams(false, true, 500, true, true)
    DestroyCam(cam1, false)
    DestroyCam(cam2, false)
    DisplayRadar(true)

    cinematicActive = false
    skipRequested = false

    lib.notify({
        title = 'Vehicle Delivered!',
        description = ('Enjoy your new %s (%s)!'):format(data.label, data.plate),
        type = 'success',
        duration = 6000
    })
end)

-- ============================================================================
-- TEST COMMANDS (Employee POV / Client POV / Cinematic POV)
-- ============================================================================
RegisterCommand('testgivecarclient', function(_, args)
    local job = SharedFW.GetClientJob()
    local dealershipId, dealer = ShUtils.GetDealershipByJob(job.name)
    if not dealershipId then
        dealershipId = 'pdm'
        dealer = Config.Dealerships.pdm
    end

    local code = args[1] or 'adder'
    local vehCfg = ShUtils.GetVehicleConfig(code) or Config.Vehicles[1]
    local colorCfg = ShUtils.GetColorConfig('red')

    pendingInvoiceUid = '__TEST_INVOICE__'
    pendingTestInvoiceData = {
        dealershipId = dealershipId,
        spawncode = vehCfg.spawncode,
        label = vehCfg.label,
        plate = 'TEST 001',
        color = colorCfg
    }

    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openInvoice',
        data = {
            invoiceUid = '__TEST_INVOICE__',
            vehicleLabel = vehCfg.label,
            colorName = colorCfg.label,
            colorHex = colorCfg.hex,
            salesmanName = 'Test Salesperson',
            dealershipLabel = dealer.label,
            price = vehCfg.price,
            customerName = GetPlayerName(PlayerId())
        }
    })
end, false)

RegisterCommand('testcarcinematic', function(_, args)
    local job = SharedFW.GetClientJob()
    local dealershipId = ShUtils.GetDealershipByJob(job.name) or 'pdm'
    local code = args[1] or 'adder'
    local vehCfg = ShUtils.GetVehicleConfig(code) or Config.Vehicles[1]
    local colorCfg = ShUtils.GetColorConfig('red')

    TriggerEvent('sh_dealership:client:startDeliveryCinematic', {
        dealershipId = dealershipId,
        spawncode = vehCfg.spawncode,
        label = vehCfg.label,
        plate = 'TEST 001',
        color = colorCfg
    })
end, false)
