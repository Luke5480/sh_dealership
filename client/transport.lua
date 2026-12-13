Transport = {}
local activeJob = nil

local function useOxTarget()
    return Config.UseTarget and GetResourceState('ox_target') == 'started'
end

local function setJobBlip(coords, label, color)
    if activeJob and activeJob.blip and DoesBlipExist(activeJob.blip) then
        RemoveBlip(activeJob.blip)
    end
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 477)
    SetBlipColour(blip, color or 5)
    SetBlipScale(blip, 0.9)
    SetBlipRoute(blip, true)
    SetBlipRouteColour(blip, color or 5)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(label)
    EndTextCommandSetBlipName(blip)
    if activeJob then
        activeJob.blip = blip
    end
end

function Transport.Cleanup()
    if not activeJob then return end
    lib.hideTextUI()
    SendNUIMessage({ action = 'hideHoldInteract' })

    if activeJob.blip and DoesBlipExist(activeJob.blip) then
        RemoveBlip(activeJob.blip)
    end

    for _, vehInfo in ipairs(activeJob.pickupVehicles or {}) do
        if vehInfo.entity and DoesEntityExist(vehInfo.entity) then
            if useOxTarget() then
                exports.ox_target:removeLocalEntity(vehInfo.entity, 'sh_load_cargo_' .. vehInfo.slot)
            end
            DeleteEntity(vehInfo.entity)
        end
    end

    if activeJob.trailer and DoesEntityExist(activeJob.trailer) then
        DeleteEntity(activeJob.trailer)
    end
    if activeJob.truck and DoesEntityExist(activeJob.truck) then
        DeleteEntity(activeJob.truck)
    end

    activeJob = nil
end

local function failJob(reason)
    if not activeJob then return end
    local uid = activeJob.deliveryUid
    Transport.Cleanup()
    lib.callback.await('sh_dealership:server:failDelivery', false, uid, reason)
    lib.notify({ title = 'Stock Delivery Failed', description = reason, type = 'error' })
end

local function loadVehicleOntoTrailer(vehInfo)
    if not activeJob or vehInfo.loaded then return end
    if not activeJob.trailer or not DoesEntityExist(activeJob.trailer) then
        lib.notify({ title = 'Transport', description = 'Transporter trailer is missing!', type = 'error' })
        return
    end

    -- Check trailer is reasonably close to pickup zone
    local trailerCoords = GetEntityCoords(activeJob.trailer)
    local pickupCoords = activeJob.dealer.stockPickup.pickupZone
    if #(trailerCoords - pickupCoords) > (Config.Security.MaxPickupDistance + 25.0) then
        lib.notify({ title = 'Transport', description = 'Bring the transporter trailer closer to the pickup yard.', type = 'error' })
        return
    end

    local res = lib.callback.await('sh_dealership:server:markVehicleLoaded', false, activeJob.deliveryUid, vehInfo.spawncode)
    if not res or not res.ok then
        lib.notify({ title = 'Transport', description = (res and res.error) or 'Failed to load vehicle', type = 'error' })
        return
    end

    vehInfo.loaded = true
    activeJob.loadedCount = res.data.totalLoaded

    if useOxTarget() and DoesEntityExist(vehInfo.entity) then
        exports.ox_target:removeLocalEntity(vehInfo.entity, 'sh_load_cargo_' .. vehInfo.slot)
    end

    -- Play loading cutscene & ramp-to-trailer animation
    local slotOffset = Config.Transport.TrailerSlots[activeJob.loadedCount] or vector3(0.0, 0.0, 1.5)
    local ent = vehInfo.entity
    if DoesEntityExist(ent) and DoesEntityExist(activeJob.trailer) then
        local trailer = activeJob.trailer
        local ped = PlayerPedId()

        SendNUIMessage({
            action = 'showLoadingOverlay',
            data = {
                vehicleLabel = vehInfo.label,
                loaded = activeJob.loadedCount,
                total = activeJob.totalVehicles
            }
        })

        FreezeEntityPosition(ped, true)
        DisplayRadar(false)

        local camOffset = GetOffsetFromEntityInWorldCoords(trailer, 7.5, -5.5, 2.8)
        local lookAt = GetOffsetFromEntityInWorldCoords(trailer, 0.0, -1.5, 1.2)
        local loadCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(loadCam, camOffset.x, camOffset.y, camOffset.z)
        PointCamAtCoord(loadCam, lookAt.x, lookAt.y, lookAt.z)
        SetCamFov(loadCam, 46.0)
        SetCamActive(loadCam, true)
        RenderScriptCams(true, true, 350, true, true)

        FreezeEntityPosition(ent, true)
        SetEntityCollision(ent, false, false)
        SetVehicleEngineOn(ent, true, true, false)
        SetVehicleLights(ent, 2)

        local trailerHeading = GetEntityHeading(trailer)
        local rampStart = GetOffsetFromEntityInWorldCoords(trailer, 0.0, -8.8, 0.2)
        local deckEnd = GetOffsetFromEntityInWorldCoords(trailer, slotOffset.x, slotOffset.y, slotOffset.z)

        SetEntityHeading(ent, trailerHeading)
        SetEntityCoordsNoOffset(ent, rampStart.x, rampStart.y, rampStart.z, false, false, false)

        local duration = 1900
        local startTime = GetGameTimer()
        while (GetGameTimer() - startTime) < duration do
            local t = (GetGameTimer() - startTime) / duration
            -- Smooth ease-in-out
            local ease = t < 0.5 and (2 * t * t) or (1 - math.pow(-2 * t + 2, 2) / 2)
            local x = rampStart.x + (deckEnd.x - rampStart.x) * ease
            local y = rampStart.y + (deckEnd.y - rampStart.y) * ease
            local z = rampStart.z + (deckEnd.z - rampStart.z) * ease
            SetEntityCoordsNoOffset(ent, x, y, z, false, false, false)
            Wait(0)
        end

        FreezeEntityPosition(ent, false)
        AttachEntityToEntity(
            ent,
            trailer,
            0,
            slotOffset.x, slotOffset.y, slotOffset.z,
            0.0, 0.0, 0.0,
            false, false, false, false, 2, true
        )
        SetVehicleDoorsLocked(ent, 2)
        SetVehicleLights(ent, 0)
        SetVehicleEngineOn(ent, false, true, false)

        SendNUIMessage({ action = 'hideLoadingOverlay' })
        RenderScriptCams(false, true, 350, true, true)
        DestroyCam(loadCam, false)
        DisplayRadar(true)
        FreezeEntityPosition(ped, false)
    end

    lib.notify({
        title = 'Vehicle Loaded',
        description = ('Loaded %s (%d/%d)'):format(vehInfo.label, activeJob.loadedCount, activeJob.totalVehicles),
        type = 'success'
    })

    if activeJob.loadedCount >= activeJob.totalVehicles then
        activeJob.stage = 'returning'
        setJobBlip(activeJob.dealer.stockLoading.unloadZone, 'Dealership Unload Zone', 2)
        lib.notify({
            title = 'All Vehicles Loaded',
            description = 'Drive the transporter back to the dealership unloading zone.',
            type = 'inform',
            duration = 6000
        })
    end
end

local function spawnPickupVehicles()
    if not activeJob or activeJob.pickupSpawned then return end
    activeJob.pickupSpawned = true

    local spawns = activeJob.dealer.stockPickup.vehicleSpawns
    local slotIdx = 1

    for _, item in ipairs(activeJob.items) do
        for _ = 1, item.quantity do
            local spawnPos = spawns[slotIdx] or spawns[#spawns]
            local model = joaat(item.spawncode)
            if lib.requestModel(model, 5000) then
                local veh = CreateVehicle(model, spawnPos.x, spawnPos.y, spawnPos.z, spawnPos.w, true, false)
                SetEntityAsMissionEntity(veh, true, true)
                SetVehicleOnGroundProperly(veh)
                FreezeEntityPosition(veh, true)
                SetVehicleDoorsLocked(veh, 2)
                SetModelAsNoLongerNeeded(model)

                local info = {
                    slot = slotIdx,
                    spawncode = item.spawncode,
                    label = item.label,
                    entity = veh,
                    coords = vector3(spawnPos.x, spawnPos.y, spawnPos.z),
                    loaded = false
                }
                activeJob.pickupVehicles[#activeJob.pickupVehicles + 1] = info

                if useOxTarget() then
                    exports.ox_target:addLocalEntity(veh, {
                        {
                            name = 'sh_load_cargo_' .. slotIdx,
                            icon = 'fa-solid fa-truck-ramp-box',
                            label = ('Load %s onto Trailer'):format(item.label),
                            onSelect = function()
                                loadVehicleOntoTrailer(info)
                            end
                        }
                    })
                end
            end
            slotIdx = slotIdx + 1
        end
    end
end

function Transport.Start(deliveryData)
    if activeJob then
        lib.notify({ title = 'Transport', description = 'You already have an active transport job.', type = 'error' })
        return
    end

    local dealer = ShUtils.GetDealership(deliveryData.dealershipId)
    if not dealer then return end

    local truckModel = joaat(Config.Transport.TruckModel or 'hauler')
    local trailerModel = joaat(Config.Transport.TrailerModel or 'tr2')

    if not lib.requestModel(truckModel, 5000) or not lib.requestModel(trailerModel, 5000) then
        lib.notify({ title = 'Transport', description = 'Failed to load transporter models.', type = 'error' })
        return
    end

    local tSpawn = dealer.stockLoading.truckSpawn
    local trSpawn = dealer.stockLoading.trailerSpawn

    local truck = CreateVehicle(truckModel, tSpawn.x, tSpawn.y, tSpawn.z, tSpawn.w, true, false)
    SetEntityAsMissionEntity(truck, true, true)
    SetVehicleOnGroundProperly(truck)
    SetVehicleNumberPlateText(truck, 'SH TRANS')
    SetVehicleDoorsLocked(truck, 1)
    SetVehicleDoorsLockedForAllPlayers(truck, false)
    SetVehicleNeedsToBeHotwired(truck, false)

    local trailer = CreateVehicle(trailerModel, trSpawn.x, trSpawn.y, trSpawn.z, trSpawn.w, true, false)
    SetEntityAsMissionEntity(trailer, true, true)
    SetVehicleOnGroundProperly(trailer)
    AttachVehicleToTrailer(truck, trailer, 1.1)

    SetModelAsNoLongerNeeded(truckModel)
    SetModelAsNoLongerNeeded(trailerModel)

    SharedFW.GiveVehicleKeys(truck, 'SH TRANS')

    activeJob = {
        deliveryUid = deliveryData.deliveryUid,
        dealershipId = deliveryData.dealershipId,
        dealer = dealer,
        items = deliveryData.items,
        totalVehicles = deliveryData.totalVehicles,
        loadedCount = 0,
        truck = truck,
        trailer = trailer,
        stage = 'collecting',
        pickupSpawned = false,
        pickupVehicles = {},
        blip = nil
    }

    setJobBlip(dealer.stockPickup.pickupZone, 'Stock Pickup Yard', 5)

    lib.notify({
        title = 'Transporter Ready',
        description = ('Order %s started. Drive the car carrier to the Stock Pickup Yard.'):format(deliveryData.deliveryUid),
        type = 'success',
        duration = 7000
    })

    -- Job monitor loop
    CreateThread(function()
        local showingPrompt = false
        local showingHold = false
        local holdStart = 0
        local holdDuration = 1200
        local currentHoldVeh = nil
        while activeJob do
            local sleep = 500
            if not DoesEntityExist(activeJob.truck) or IsEntityDead(activeJob.truck) or not DoesEntityExist(activeJob.trailer) or IsEntityDead(activeJob.trailer) then
                failJob('Transporter truck or trailer was destroyed')
                break
            end

            local ped = PlayerPedId()
            local pCoords = GetEntityCoords(ped)

            if activeJob.stage == 'collecting' then
                local pickupDist = #(pCoords - activeJob.dealer.stockPickup.pickupZone)
                if pickupDist <= 55.0 and not activeJob.pickupSpawned then
                    spawnPickupVehicles()
                    lib.callback.await('sh_dealership:server:updateDeliveryStatus', false, activeJob.deliveryUid, 'Loading')
                end

                if activeJob.pickupSpawned then
                    local nearVeh = nil
                    for _, vInfo in ipairs(activeJob.pickupVehicles) do
                        if not vInfo.loaded and DoesEntityExist(vInfo.entity) then
                            local vCoords = GetEntityCoords(vInfo.entity)
                            local distToVeh = #(pCoords - vCoords)
                            if distToVeh <= 30.0 then
                                sleep = 0
                                DrawMarker(2, vCoords.x, vCoords.y, vCoords.z + 1.85, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.35, 0.35, 0.35, 59, 130, 246, 180, true, true, 2, false, nil, nil, false)
                            end
                            if distToVeh <= 5.5 then
                                nearVeh = vInfo
                            end
                        end
                    end
                    if nearVeh and not IsPedInAnyVehicle(ped, false) then
                        sleep = 0
                        if not showingHold or currentHoldVeh ~= nearVeh then
                            showingHold = true
                            currentHoldVeh = nearVeh
                            holdStart = 0
                            SendNUIMessage({
                                action = 'showHoldInteract',
                                data = { label = ('Load %s'):format(nearVeh.label) }
                            })
                        end

                        if IsControlPressed(0, 38) then
                            if holdStart == 0 then
                                holdStart = GetGameTimer()
                            end
                            local progress = (GetGameTimer() - holdStart) / holdDuration
                            SendNUIMessage({
                                action = 'updateHoldInteract',
                                data = { progress = progress }
                            })
                            if progress >= 1.0 then
                                showingHold = false
                                holdStart = 0
                                currentHoldVeh = nil
                                SendNUIMessage({ action = 'hideHoldInteract' })
                                loadVehicleOntoTrailer(nearVeh)
                            end
                        elseif holdStart ~= 0 then
                            holdStart = 0
                            SendNUIMessage({
                                action = 'updateHoldInteract',
                                data = { progress = 0 }
                            })
                        end
                    elseif showingHold then
                        showingHold = false
                        holdStart = 0
                        currentHoldVeh = nil
                        SendNUIMessage({ action = 'hideHoldInteract' })
                    end
                end
            elseif activeJob.stage == 'returning' then
                local unloadZone = activeJob.dealer.stockLoading.unloadZone
                local dist = #(pCoords - unloadZone)
                if dist <= 35.0 then
                    sleep = 0
                    DrawMarker(1, unloadZone.x, unloadZone.y, unloadZone.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 4.5, 4.5, 1.2, 37, 99, 235, 140, false, true, 2, false, nil, nil, false)
                    if dist <= (activeJob.dealer.stockLoading.unloadRadius or 6.0) then
                        if not showingPrompt then
                            showingPrompt = true
                            lib.showTextUI('[E] Unload & Confirm Stock Delivery')
                        end
                        if IsControlJustReleased(0, Config.Transport.UnloadInteractKey or 38) then
                            lib.hideTextUI()
                            showingPrompt = false
                            lib.callback.await('sh_dealership:server:updateDeliveryStatus', false, activeJob.deliveryUid, 'Awaiting Unloading')
                            SetNuiFocus(true, true)
                            SendNUIMessage({
                                action = 'openDeliveryConfirm',
                                data = {
                                    deliveryUid = activeJob.deliveryUid,
                                    dealershipLabel = activeJob.dealer.label,
                                    totalVehicles = activeJob.totalVehicles,
                                    loadedCount = activeJob.loadedCount,
                                    items = activeJob.items
                                }
                            })
                        end
                    elseif showingPrompt then
                        showingPrompt = false
                        lib.hideTextUI()
                    end
                elseif showingPrompt then
                    showingPrompt = false
                    lib.hideTextUI()
                end
            end

            Wait(sleep)
        end
        if showingPrompt then
            lib.hideTextUI()
        end
    end)
end

RegisterNUICallback('delivery:confirmUnload', function(_, cb)
    SetNuiFocus(false, false)
    if not activeJob then
        cb({ ok = false, error = 'No active delivery' })
        return
    end

    local res = lib.callback.await('sh_dealership:server:completeDelivery', false, activeJob.deliveryUid)
    if res and res.ok then
        Transport.Cleanup()
        lib.notify({
            title = 'Delivery Completed',
            description = ('Successfully unloaded %d vehicles into dealership inventory!'):format(res.data.deliveredTotal),
            type = 'success',
            duration = 6000
        })
        cb({ ok = true })
    else
        lib.notify({
            title = 'Delivery Error',
            description = (res and res.error) or 'Failed to complete delivery',
            type = 'error'
        })
        cb({ ok = false, error = res and res.error })
    end
end)

RegisterNUICallback('delivery:closeConfirm', function(_, cb)
    SetNuiFocus(false, false)
    cb({ ok = true })
end)
