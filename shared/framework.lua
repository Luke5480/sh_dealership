SharedFW = {}
SharedFW.Name = nil

local function detectFramework()
    if Config.Framework == 'esx' then
        return 'esx'
    elseif Config.Framework == 'qbox' then
        return 'qbox'
    end

    if GetResourceState('qbx_core') == 'started' then
        return 'qbox'
    elseif GetResourceState('es_extended') == 'started' then
        return 'esx'
    elseif GetResourceState('qb-core') == 'started' then
        return 'qbox' -- QBCore-compatible fallback
    end

    return 'qbox'
end

SharedFW.Name = detectFramework()

if not IsDuplicityVersion() then
    -- Client-side framework helpers
    local ESX = nil

    CreateThread(function()
        if SharedFW.Name == 'esx' and GetResourceState('es_extended') == 'started' then
            ESX = exports['es_extended']:getSharedObject()
        end
    end)

    function SharedFW.GetClientJob()
        if SharedFW.Name == 'qbox' then
            if GetResourceState('qbx_core') == 'started' then
                local playerData = exports.qbx_core:GetPlayerData()
                if playerData and playerData.job then
                    return {
                        name = playerData.job.name,
                        grade = (playerData.job.grade and playerData.job.grade.level) or 0,
                        gradeLabel = (playerData.job.grade and playerData.job.grade.name) or 'Employee'
                    }
                end
            elseif GetResourceState('qb-core') == 'started' then
                local QBCore = exports['qb-core']:GetCoreObject()
                local playerData = QBCore.Functions.GetPlayerData()
                if playerData and playerData.job then
                    return {
                        name = playerData.job.name,
                        grade = (playerData.job.grade and playerData.job.grade.level) or 0,
                        gradeLabel = (playerData.job.grade and playerData.job.grade.name) or 'Employee'
                    }
                end
            end
        elseif SharedFW.Name == 'esx' then
            if not ESX and GetResourceState('es_extended') == 'started' then
                ESX = exports['es_extended']:getSharedObject()
            end
            if ESX then
                local playerData = ESX.GetPlayerData()
                if playerData and playerData.job then
                    return {
                        name = playerData.job.name,
                        grade = playerData.job.grade or 0,
                        gradeLabel = playerData.job.grade_label or 'Employee'
                    }
                end
            end
        end
        return { name = 'unemployed', grade = 0, gradeLabel = 'Unemployed' }
    end

    function SharedFW.GetVehicleProperties(vehicle)
        if not DoesEntityExist(vehicle) then return {} end
        if lib and lib.getVehicleProperties then
            return lib.getVehicleProperties(vehicle)
        end
        return {}
    end

    function SharedFW.SetVehicleProperties(vehicle, props)
        if not DoesEntityExist(vehicle) or not props then return end
        if lib and lib.setVehicleProperties then
            lib.setVehicleProperties(vehicle, props)
        end
    end

    function SharedFW.GiveVehicleKeys(vehicle, plate)
        if not DoesEntityExist(vehicle) then return end
        SetVehicleDoorsLocked(vehicle, 1)
        SetVehicleDoorsLockedForAllPlayers(vehicle, false)
        SetVehicleNeedsToBeHotwired(vehicle, false)

        if GetResourceState('qbx_vehiclekeys') == 'started' then
            CreateThread(function()
                NetworkRegisterEntityAsNetworked(vehicle)
                local timeout = 0
                local netId = NetworkGetNetworkIdFromEntity(vehicle)
                while (not netId or netId == 0) and timeout < 20 do
                    Wait(50)
                    timeout = timeout + 1
                    netId = NetworkGetNetworkIdFromEntity(vehicle)
                end
                if netId and netId ~= 0 then
                    SetNetworkIdCanMigrate(netId, true)
                    TriggerServerEvent('sh_dealership:server:giveVehicleKeys', netId, plate)
                end
                TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
                TriggerEvent('vehiclekeys:client:SetOwner', plate)
            end)
        elseif GetResourceState('qb-vehiclekeys') == 'started' then
            TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', plate)
            TriggerEvent('vehiclekeys:client:SetOwner', plate)
        end
    end
end
