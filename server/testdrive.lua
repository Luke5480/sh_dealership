TestDrive = {}
TestDrive.Active = {} -- [src] = { originalBucket, dealershipId, spawncode, expiresAt }

function TestDrive.Start(src, dealershipId, spawncode)
    if not Config.TestDrive.Enabled then
        return false, 'Test drives are currently disabled'
    end

    if TestDrive.Active[src] then
        return false, 'You already have an active test drive'
    end

    local dealer = ShUtils.GetDealership(dealershipId)
    if not dealer then
        return false, 'Invalid dealership'
    end

    local vehCfg = ShUtils.GetVehicleConfig(spawncode)
    if not vehCfg or not ShUtils.IsVehicleAllowedAtDealership(vehCfg, dealershipId) then
        return false, 'Invalid vehicle'
    end

    local originalBucket = GetPlayerRoutingBucket(src)
    local testBucket = (Config.TestDrive.BaseRoutingBucket or 5000) + src
    SetPlayerRoutingBucket(src, testBucket)

    local duration = Config.TestDrive.Duration or 60
    TestDrive.Active[src] = {
        originalBucket = originalBucket,
        dealershipId = dealershipId,
        spawncode = vehCfg.spawncode,
        expiresAt = os.time() + duration
    }

    return true, {
        dealershipId = dealershipId,
        spawncode = vehCfg.spawncode,
        label = vehCfg.label,
        duration = duration,
        spawnCoords = dealer.testDrive.spawnCoords,
        returnCoords = dealer.testDrive.returnCoords
    }
end

function TestDrive.End(src, reason)
    local session = TestDrive.Active[src]
    if not session then
        return false, 'No active test drive'
    end

    SetPlayerRoutingBucket(src, session.originalBucket or 0)
    TestDrive.Active[src] = nil
    return true, reason or 'Test drive ended'
end

-- Server-side authoritative timeout guard
CreateThread(function()
    while true do
        Wait(2000)
        local now = os.time()
        for src, session in pairs(TestDrive.Active) do
            if now >= session.expiresAt then
                SetPlayerRoutingBucket(src, session.originalBucket or 0)
                TestDrive.Active[src] = nil
                if GetPlayerPing(src) > 0 then
                    TriggerClientEvent('sh_dealership:client:forceEndTestDrive', src, 'Test drive time expired')
                end
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if TestDrive.Active[src] then
        TestDrive.Active[src] = nil
    end
end)
