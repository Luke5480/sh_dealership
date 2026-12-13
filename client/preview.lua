Preview = {}

local activeEditPreview = nil -- { spawncode, entity, dealershipId }
local savedPreviews = {} -- list from DB
local spawnedDisplayVehicles = {} -- [previewId] = entity

local function checkPreviewPermission()
    local job = SharedFW.GetClientJob()
    local dealershipId, dealer = ShUtils.GetDealershipByJob(job.name)
    if not dealershipId or not dealer then
        lib.notify({ title = 'Preview System', description = 'You must be employed at a dealership.', type = 'error' })
        return nil
    end
    if job.grade < (dealer.bossGrade or 4) or not ShUtils.HasPermission(dealershipId, job.grade, 'managePreviews') then
        lib.notify({ title = 'Preview System', description = 'Only the highest dealership rank can manage previews.', type = 'error' })
        return nil
    end
    return dealershipId, dealer
end

local function clearActiveEdit()
    if activeEditPreview and activeEditPreview.entity and DoesEntityExist(activeEditPreview.entity) then
        DeleteEntity(activeEditPreview.entity)
    end
    activeEditPreview = nil
end

local function spawnEditPreview(dealershipId, spawncode)
    local vehCfg = ShUtils.GetVehicleConfig(spawncode)
    if not vehCfg or not ShUtils.IsVehicleAllowedAtDealership(vehCfg, dealershipId) then
        lib.notify({ title = 'Preview System', description = 'Invalid vehicle spawncode for this dealership.', type = 'error' })
        return
    end

    clearActiveEdit()

    local model = joaat(vehCfg.spawncode)
    if not lib.requestModel(model, 5000) then
        lib.notify({ title = 'Preview System', description = 'Failed to load vehicle model.', type = 'error' })
        return
    end

    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    local veh = CreateVehicle(model, coords.x, coords.y, coords.z, heading, true, false)
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetModelAsNoLongerNeeded(model)

    activeEditPreview = {
        spawncode = vehCfg.spawncode,
        label = vehCfg.label,
        dealershipId = dealershipId,
        entity = veh,
        coords = vector4(coords.x, coords.y, coords.z, heading)
    }

    lib.notify({
        title = 'Preview Mode Active',
        description = ('Spawned %s at vector4(%.2f, %.2f, %.2f, %.2f). Use /savecarpreview to save.'):format(
            vehCfg.label, coords.x, coords.y, coords.z, heading
        ),
        type = 'inform',
        duration = 7000
    })
end

RegisterCommand('addcarpreview', function(_, args)
    local dealershipId = checkPreviewPermission()
    if not dealershipId then return end

    local spawncode = args[1]
    if not spawncode then
        local input = lib.inputDialog('Add Car Preview', {
            { type = 'input', label = 'Vehicle Spawncode', placeholder = 'e.g. adder', required = true }
        })
        if not input or not input[1] then return end
        spawncode = input[1]
    end

    spawnEditPreview(dealershipId, spawncode)
end, false)

RegisterCommand('editcarpreview', function(_, args)
    local dealershipId = checkPreviewPermission()
    if not dealershipId then return end

    local spawncode = args[1]
    if not spawncode then
        local input = lib.inputDialog('Edit Car Preview', {
            { type = 'input', label = 'Vehicle Spawncode', placeholder = 'e.g. adder', required = true }
        })
        if not input or not input[1] then return end
        spawncode = input[1]
    end

    spawnEditPreview(dealershipId, spawncode)
end, false)

RegisterCommand('savecarpreview', function()
    local dealershipId = checkPreviewPermission()
    if not dealershipId then return end

    if not activeEditPreview or not DoesEntityExist(activeEditPreview.entity) then
        lib.notify({ title = 'Preview System', description = 'No active preview vehicle. Use /addcarpreview first.', type = 'error' })
        return
    end

    local c = GetEntityCoords(activeEditPreview.entity)
    local h = GetEntityHeading(activeEditPreview.entity)

    local res = lib.callback.await('sh_dealership:server:savePreview', false, activeEditPreview.spawncode, { x = c.x, y = c.y, z = c.z }, h)
    clearActiveEdit()

    if res and res.ok then
        lib.notify({ title = 'Preview Saved', description = res.message, type = 'success' })
    else
        lib.notify({ title = 'Preview Error', description = (res and res.message) or 'Failed to save preview', type = 'error' })
    end
end, false)

RegisterCommand('removecarpreview', function(_, args)
    local dealershipId = checkPreviewPermission()
    if not dealershipId then return end

    local spawncode = args[1]
    if not spawncode then
        if activeEditPreview then
            spawncode = activeEditPreview.spawncode
            clearActiveEdit()
        else
            local input = lib.inputDialog('Remove Car Preview', {
                { type = 'input', label = 'Vehicle Spawncode', placeholder = 'e.g. adder', required = true }
            })
            if not input or not input[1] then return end
            spawncode = input[1]
        end
    end

    local res = lib.callback.await('sh_dealership:server:removePreview', false, spawncode)
    if res and res.ok then
        lib.notify({ title = 'Preview Removed', description = res.message, type = 'success' })
    else
        lib.notify({ title = 'Preview Error', description = (res and res.message) or 'Failed to remove preview', type = 'error' })
    end
end, false)

local function refreshSavedPreviews()
    local list = lib.callback.await('sh_dealership:server:getAllPreviews', false)
    if type(list) == 'table' then
        -- Despawn existing ones so updated coords/models reload cleanly
        for id, ent in pairs(spawnedDisplayVehicles) do
            if DoesEntityExist(ent) then DeleteEntity(ent) end
            spawnedDisplayVehicles[id] = nil
        end
        savedPreviews = list
    end
end

RegisterNetEvent('sh_dealership:client:refreshPreviews', function()
    refreshSavedPreviews()
end)

function Preview.Cleanup()
    clearActiveEdit()
    for id, ent in pairs(spawnedDisplayVehicles) do
        if DoesEntityExist(ent) then DeleteEntity(ent) end
        spawnedDisplayVehicles[id] = nil
    end
end

-- Proximity spawner for persistent showroom preview vehicles
CreateThread(function()
    Wait(1500)
    refreshSavedPreviews()

    while true do
        Wait(1500)
        local ped = PlayerPedId()
        local pCoords = GetEntityCoords(ped)

        for _, prev in ipairs(savedPreviews) do
            local pos = vector3(prev.coords_x, prev.coords_y, prev.coords_z)
            local dist = #(pCoords - pos)

            if dist <= 65.0 then
                if not spawnedDisplayVehicles[prev.id] or not DoesEntityExist(spawnedDisplayVehicles[prev.id]) then
                    local model = joaat(prev.spawncode)
                    if IsModelInCdimage(model) and lib.requestModel(model, 3000) then
                        local veh = CreateVehicle(model, prev.coords_x, prev.coords_y, prev.coords_z, prev.heading, false, false)
                        SetEntityAsMissionEntity(veh, true, true)
                        SetVehicleOnGroundProperly(veh)
                        FreezeEntityPosition(veh, true)
                        SetEntityInvincible(veh, true)
                        SetVehicleDoorsLocked(veh, 2)
                        SetModelAsNoLongerNeeded(model)
                        spawnedDisplayVehicles[prev.id] = veh
                    end
                end
            else
                if spawnedDisplayVehicles[prev.id] then
                    if DoesEntityExist(spawnedDisplayVehicles[prev.id]) then
                        DeleteEntity(spawnedDisplayVehicles[prev.id])
                    end
                    spawnedDisplayVehicles[prev.id] = nil
                end
            end
        end
    end
end)
