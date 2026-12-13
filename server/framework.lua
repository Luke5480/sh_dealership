FW = {}

local ESX = nil
local QBCore = nil

CreateThread(function()
    if SharedFW.Name == 'esx' and GetResourceState('es_extended') == 'started' then
        ESX = exports['es_extended']:getSharedObject()
        ShUtils.Debug('Framework adapter initialized: ESX Legacy')
    elseif SharedFW.Name == 'qbox' then
        if GetResourceState('qbx_core') == 'started' then
            ShUtils.Debug('Framework adapter initialized: Qbox (qbx_core)')
        elseif GetResourceState('qb-core') == 'started' then
            QBCore = exports['qb-core']:GetCoreObject()
            ShUtils.Debug('Framework adapter initialized: QBCore fallback')
        end
    end
end)

function FW.GetPlayer(src)
    if not src then return nil end
    if SharedFW.Name == 'qbox' then
        if GetResourceState('qbx_core') == 'started' then
            return exports.qbx_core:GetPlayer(src)
        elseif QBCore then
            return QBCore.Functions.GetPlayer(src)
        end
    elseif SharedFW.Name == 'esx' then
        if not ESX and GetResourceState('es_extended') == 'started' then
            ESX = exports['es_extended']:getSharedObject()
        end
        if ESX then
            return ESX.GetPlayerFromId(src)
        end
    end
    return nil
end

function FW.GetIdentifier(player)
    if not player then return nil end
    if SharedFW.Name == 'qbox' then
        return player.PlayerData and player.PlayerData.citizenid or nil
    elseif SharedFW.Name == 'esx' then
        return player.identifier or (player.getIdentifier and player.getIdentifier()) or nil
    end
    return nil
end

function FW.GetLicense(src, player)
    if SharedFW.Name == 'qbox' and player and player.PlayerData then
        return player.PlayerData.license or GetPlayerIdentifierByType(src, 'license')
    end
    return GetPlayerIdentifierByType(src, 'license') or ''
end

function FW.GetPlayerName(player)
    if not player then return 'Unknown' end
    if SharedFW.Name == 'qbox' then
        local ci = player.PlayerData and player.PlayerData.charinfo
        if ci then
            return ('%s %s'):format(ci.firstname or '', ci.lastname or ''):gsub('^%s*(.-)%s*$', '%1')
        end
        return player.PlayerData and player.PlayerData.name or 'Unknown'
    elseif SharedFW.Name == 'esx' then
        if player.getName then
            return player.getName()
        end
        return player.name or 'Unknown'
    end
    return 'Unknown'
end

function FW.GetJob(player)
    if not player then
        return { name = 'unemployed', grade = 0, gradeLabel = 'Unemployed' }
    end
    if SharedFW.Name == 'qbox' then
        local job = player.PlayerData and player.PlayerData.job
        if job then
            return {
                name = job.name or 'unemployed',
                grade = (job.grade and job.grade.level) or 0,
                gradeLabel = (job.grade and job.grade.name) or 'Employee'
            }
        end
    elseif SharedFW.Name == 'esx' then
        local job = player.job or (player.getJob and player.getJob())
        if job then
            return {
                name = job.name or 'unemployed',
                grade = tonumber(job.grade) or 0,
                gradeLabel = job.grade_label or 'Employee'
            }
        end
    end
    return { name = 'unemployed', grade = 0, gradeLabel = 'Unemployed' }
end

function FW.GetMoney(player, account)
    if not player then return 0 end
    local acc = (account == 'cash' or account == 'money') and 'cash' or 'bank'

    if SharedFW.Name == 'qbox' then
        if player.Functions and player.Functions.GetMoney then
            return tonumber(player.Functions.GetMoney(acc)) or 0
        elseif player.PlayerData and player.PlayerData.money then
            return tonumber(player.PlayerData.money[acc]) or 0
        end
    elseif SharedFW.Name == 'esx' then
        local esxAcc = acc == 'cash' and 'money' or 'bank'
        if player.getAccount then
            local a = player.getAccount(esxAcc)
            return a and tonumber(a.money) or 0
        end
    end
    return 0
end

function FW.RemoveMoney(player, account, amount, reason)
    if not player then return false end
    local amt = math.floor(tonumber(amount) or 0)
    if amt <= 0 then return false end
    local acc = (account == 'cash' or account == 'money') and 'cash' or 'bank'

    if FW.GetMoney(player, acc) < amt then
        return false
    end

    if SharedFW.Name == 'qbox' then
        if player.Functions and player.Functions.RemoveMoney then
            return player.Functions.RemoveMoney(acc, amt, reason or 'dealership') == true
        elseif GetResourceState('qbx_core') == 'started' then
            return exports.qbx_core:RemoveMoney(player.PlayerData.source, acc, amt, reason or 'dealership') == true
        end
    elseif SharedFW.Name == 'esx' then
        local esxAcc = acc == 'cash' and 'money' or 'bank'
        if player.removeAccountMoney then
            player.removeAccountMoney(esxAcc, amt, reason or 'dealership')
            return true
        end
    end
    return false
end

function FW.AddMoney(player, account, amount, reason)
    if not player then return false end
    local amt = math.floor(tonumber(amount) or 0)
    if amt <= 0 then return false end
    local acc = (account == 'cash' or account == 'money') and 'cash' or 'bank'

    if SharedFW.Name == 'qbox' then
        if player.Functions and player.Functions.AddMoney then
            return player.Functions.AddMoney(acc, amt, reason or 'dealership') == true
        elseif GetResourceState('qbx_core') == 'started' then
            return exports.qbx_core:AddMoney(player.PlayerData.source, acc, amt, reason or 'dealership') == true
        end
    elseif SharedFW.Name == 'esx' then
        local esxAcc = acc == 'cash' and 'money' or 'bank'
        if player.addAccountMoney then
            player.addAccountMoney(esxAcc, amt, reason or 'dealership')
            return true
        end
    end
    return false
end

-- Returns { query = string, values = table } for atomic SQL transaction insertion
function FW.BuildOwnedVehicleQuery(identifier, license, spawncode, plate, colorCfg, garage)
    local tableMode = Config.VehicleOwnership.Table
    if tableMode == 'auto' then
        tableMode = (SharedFW.Name == 'esx') and 'owned_vehicles' or 'player_vehicles'
    end

    local mods = json.encode({
        model = joaat(spawncode),
        plate = plate,
        color1 = colorCfg.primary,
        color2 = colorCfg.secondary
    })

    if tableMode == 'owned_vehicles' then
        return {
            query = 'INSERT INTO owned_vehicles (owner, plate, vehicle, type, stored, parking) VALUES (?, ?, ?, ?, ?, ?)',
            values = {
                identifier,
                plate,
                mods,
                'car',
                Config.VehicleOwnership.StoredState or 1,
                garage or Config.VehicleOwnership.DefaultGarage or 'SanAndreasAvenue'
            }
        }
    else
        -- Qbox / QBCore player_vehicles schema
        return {
            query = 'INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            values = {
                license or '',
                identifier,
                spawncode,
                tostring(joaat(spawncode)),
                mods,
                plate,
                garage or Config.VehicleOwnership.DefaultGarage or 'pillboxgarage',
                Config.VehicleOwnership.StoredState or 1
            }
        }
    end
end

function FW.DoesPlateExist(plate)
    local tableMode = Config.VehicleOwnership.Table
    if tableMode == 'auto' then
        tableMode = (SharedFW.Name == 'esx') and 'owned_vehicles' or 'player_vehicles'
    end
    local count = MySQL.scalar.await(('SELECT COUNT(*) FROM %s WHERE plate = ?'):format(tableMode), { plate })
    return (tonumber(count) or 0) > 0
end

function FW.GetNearbyPlayers(src, maxDist)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return {} end
    local coords = GetEntityCoords(ped)
    local players = GetPlayers()
    local nearby = {}

    for _, pidStr in ipairs(players) do
        local pid = tonumber(pidStr)
        if pid then
            local targetPed = GetPlayerPed(pid)
            if targetPed and targetPed ~= 0 then
                local dist = #(coords - GetEntityCoords(targetPed))
                if dist <= (maxDist or Config.Security.MaxSaleDistance) then
                    local targetPlayer = FW.GetPlayer(pid)
                    if targetPlayer then
                        local pName = FW.GetPlayerName(targetPlayer)
                        nearby[#nearby + 1] = {
                            serverId = pid,
                            name = (pid == src) and (pName .. ' (Self)') or pName,
                            identifier = FW.GetIdentifier(targetPlayer),
                            distance = ShUtils.Round(dist, 1)
                        }
                    end
                end
            end
        end
    end

    table.sort(nearby, function(a, b) return a.distance < b.distance end)
    return nearby
end
