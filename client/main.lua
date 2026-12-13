ClientMain = {}
local spawnedPeds = {}
local createdBlips = {}
local createdZones = {}

local function useOxTarget()
    return Config.UseTarget and GetResourceState('ox_target') == 'started'
end

local function spawnDealershipEntities()
    for id, dealer in pairs(Config.Dealerships) do
        -- Blip
        if dealer.blip and dealer.blip.enabled then
            local blip = AddBlipForCoord(dealer.blip.coords.x, dealer.blip.coords.y, dealer.blip.coords.z)
            SetBlipSprite(blip, dealer.blip.sprite or 326)
            SetBlipDisplay(blip, 4)
            SetBlipScale(blip, dealer.blip.scale or 0.85)
            SetBlipColour(blip, dealer.blip.color or 3)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentString(dealer.blip.label or dealer.label)
            EndTextCommandSetBlipName(blip)
            createdBlips[#createdBlips + 1] = blip
        end

        -- NPC
        if dealer.npc and dealer.npc.enabled then
            local model = joaat(dealer.npc.model)
            if lib.requestModel(model, 5000) then
                local ped = CreatePed(4, model, dealer.npc.coords.x, dealer.npc.coords.y, dealer.npc.coords.z, dealer.npc.coords.w, false, true)
                SetEntityHeading(ped, dealer.npc.coords.w)
                FreezeEntityPosition(ped, true)
                SetEntityInvincible(ped, true)
                SetBlockingOfNonTemporaryEvents(ped, true)
                if dealer.npc.scenario then
                    TaskStartScenarioInPlace(ped, dealer.npc.scenario, 0, true)
                end
                spawnedPeds[#spawnedPeds + 1] = ped
                SetModelAsNoLongerNeeded(model)

                if useOxTarget() then
                    exports.ox_target:addLocalEntity(ped, {
                        {
                            name = 'sh_showroom_' .. id,
                            icon = 'fa-solid fa-car',
                            label = ('Browse %s'):format(dealer.label),
                            onSelect = function()
                                Showroom.Open(id)
                            end
                        }
                    })
                end
            end
        end

        -- Showroom GTA VI-Style Hold-[E] Zone (no NPC / no ox_target)
        if dealer.showroom and dealer.showroom.interactCoords then
            local showingHold = false
            local holdStart = 0
            local holdDuration = 900

            local zone = lib.zones.sphere({
                coords = dealer.showroom.interactCoords,
                radius = dealer.showroom.interactRadius or 2.5,
                debug = Config.Debug,
                onEnter = function()
                    if not Showroom.IsOpen then
                        showingHold = true
                        holdStart = 0
                        SendNUIMessage({
                            action = 'showHoldInteract',
                            data = { label = ('Browse %s'):format(dealer.label) }
                        })
                    end
                end,
                onExit = function()
                    showingHold = false
                    holdStart = 0
                    SendNUIMessage({ action = 'hideHoldInteract' })
                end,
                inside = function()
                    local ic = dealer.showroom.interactCoords
                    DrawMarker(2, ic.x, ic.y, ic.z + 0.15, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.28, 0.28, 0.28, 255, 69, 0, 180, true, true, 2, false, nil, nil, false)

                    if Showroom.IsOpen then
                        if showingHold then
                            showingHold = false
                            holdStart = 0
                            SendNUIMessage({ action = 'hideHoldInteract' })
                        end
                        return
                    end

                    if not showingHold then
                        showingHold = true
                        holdStart = 0
                        SendNUIMessage({
                            action = 'showHoldInteract',
                            data = { label = ('Browse %s'):format(dealer.label) }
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
                            SendNUIMessage({ action = 'hideHoldInteract' })
                            Showroom.Open(id)
                        end
                    elseif holdStart ~= 0 then
                        holdStart = 0
                        SendNUIMessage({
                            action = 'updateHoldInteract',
                            data = { progress = 0 }
                        })
                    end
                end
            })
            createdZones[#createdZones + 1] = zone
        end
    end
end

CreateThread(function()
    Wait(500)
    spawnDealershipEntities()
end)

AddEventHandler('onResourceStop', function(resName)
    if resName ~= GetCurrentResourceName() then return end
    for _, ped in ipairs(spawnedPeds) do
        if DoesEntityExist(ped) then DeleteEntity(ped) end
    end
    for _, blip in ipairs(createdBlips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    if Showroom and Showroom.IsOpen then
        Showroom.Close()
    end
    SendNUIMessage({ action = 'hideHoldInteract' })
    if Preview and Preview.Cleanup then
        Preview.Cleanup()
    end
    if Transport and Transport.Cleanup then
        Transport.Cleanup()
    end
    SetNuiFocus(false, false)
    lib.hideTextUI()
end)
