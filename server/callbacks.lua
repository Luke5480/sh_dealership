local rateLimits = {}

local function isRateLimited(src, action)
    local now = GetGameTimer()
    rateLimits[src] = rateLimits[src] or {}
    local last = rateLimits[src][action] or 0
    if (now - last) < (Config.Security.CallbackCooldownMs or 500) then
        return true
    end
    rateLimits[src][action] = now
    return false
end

AddEventHandler('playerDropped', function()
    rateLimits[source] = nil
end)

RegisterNetEvent('sh_dealership:server:giveVehicleKeys', function(netId, plate)
    local src = source
    if not netId or netId == 0 then return end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end

    if GetResourceState('qbx_vehiclekeys') == 'started' then
        local ok = pcall(function()
            exports.qbx_vehiclekeys:GiveKeys(src, entity)
        end)
        if not ok and plate then
            pcall(function()
                exports.qbx_vehiclekeys:GiveKeys(src, plate)
            end)
        end
    end
end)

-- Showroom & Previews
lib.callback.register('sh_dealership:server:getShowroomData', function(src, dealershipId)
    if isRateLimited(src, 'getShowroomData') then return { ok = false, error = 'Slow down' } end
    local dealer = ShUtils.GetDealership(dealershipId)
    if not dealer then return { ok = false, error = 'Invalid dealership' } end

    return {
        ok = true,
        dealership = {
            id = dealershipId,
            label = dealer.label
        },
        categories = Config.Categories,
        colors = Config.Colors,
        vehicles = Stock.GetShowroomInventory(dealershipId)
    }
end)

lib.callback.register('sh_dealership:server:getAllPreviews', function(src)
    return Stock.GetPreviews(nil)
end)

lib.callback.register('sh_dealership:server:savePreview', function(src, spawncode, coords, heading)
    if isRateLimited(src, 'savePreview') then return { ok = false, error = 'Slow down' } end
    local ok, msg = Stock.SavePreview(src, spawncode, coords, heading)
    return { ok = ok, message = msg }
end)

lib.callback.register('sh_dealership:server:removePreview', function(src, spawncode)
    if isRateLimited(src, 'removePreview') then return { ok = false, error = 'Slow down' } end
    local ok, msg = Stock.RemovePreview(src, spawncode)
    return { ok = ok, message = msg }
end)

-- Test Drive
lib.callback.register('sh_dealership:server:startTestDrive', function(src, dealershipId, spawncode)
    if isRateLimited(src, 'startTestDrive') then return { ok = false, error = 'Slow down' } end
    local ok, dataOrErr = TestDrive.Start(src, dealershipId, spawncode)
    if not ok then
        return { ok = false, error = dataOrErr }
    end
    return { ok = true, data = dataOrErr }
end)

lib.callback.register('sh_dealership:server:endTestDrive', function(src, reason)
    local ok, msg = TestDrive.End(src, reason)
    return { ok = ok, message = msg }
end)

-- MDT Init & Home
lib.callback.register('sh_dealership:server:getMdtInitData', function(src, testMode)
    if isRateLimited(src, 'getMdtInitData') then return { ok = false, error = 'Slow down' } end
    local emp, err = Employees.Validate(src, nil)
    if not emp then return { ok = false, error = err } end

    if not testMode and emp.dealer.showroom and emp.dealer.showroom.interactCoords then
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then
            local dist = #(GetEntityCoords(ped) - emp.dealer.showroom.interactCoords)
            if dist > (Config.Security.MaxMdtDistance or 45.0) then
                return { ok = false, error = 'You must be near your dealership showroom to access the MDT' }
            end
        end
    end

    local permissions = ShUtils.GetAllPermissionsForGrade(emp.dealershipId, emp.job.grade)
    local homeData = Statistics.GetEmployeeHome(
        emp.dealershipId,
        emp.identifier,
        emp.name,
        emp.job.grade,
        emp.job.gradeLabel,
        emp.dealer.label
    )

    -- Check if employee has an active delivery
    local activeDelivery = nil
    for _, d in pairs(Transport.ActiveDeliveries) do
        if d.identifier == emp.identifier then
            local items = {}
            for _, item in pairs(d.items) do
                items[#items + 1] = item
            end
            activeDelivery = {
                deliveryUid = d.uid,
                status = d.status,
                totalVehicles = d.totalVehicles,
                items = items
            }
            break
        end
    end

    return {
        ok = true,
        dealership = {
            id = emp.dealershipId,
            label = emp.dealer.label,
            job = emp.dealer.job,
            maxVehiclesPerOrder = Config.Transport.MaxVehiclesPerOrder
        },
        permissions = permissions,
        home = homeData,
        colors = Config.Colors,
        activeDelivery = activeDelivery
    }
end)

lib.callback.register('sh_dealership:server:getMdtHome', function(src)
    local emp, err = Employees.Validate(src, nil)
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        data = Statistics.GetEmployeeHome(emp.dealershipId, emp.identifier, emp.name, emp.job.grade, emp.job.gradeLabel, emp.dealer.label)
    }
end)

-- MDT Stock & Transport
lib.callback.register('sh_dealership:server:getMdtStock', function(src)
    local emp, err = Employees.Validate(src, nil)
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        vehicles = Stock.GetShowroomInventory(emp.dealershipId)
    }
end)

lib.callback.register('sh_dealership:server:createDeliveryOrder', function(src, items)
    if isRateLimited(src, 'createDeliveryOrder') then return { ok = false, error = 'Slow down' } end
    local ok, dataOrErr = Transport.CreateOrder(src, items)
    if not ok then return { ok = false, error = dataOrErr } end
    return { ok = true, data = dataOrErr }
end)

lib.callback.register('sh_dealership:server:updateDeliveryStatus', function(src, deliveryUid, newStatus)
    local ok, res = Transport.UpdateStatus(src, deliveryUid, newStatus)
    return { ok = ok, status = res }
end)

lib.callback.register('sh_dealership:server:markVehicleLoaded', function(src, deliveryUid, spawncode)
    if isRateLimited(src, 'markVehicleLoaded') then return { ok = false, error = 'Slow down' } end
    local ok, res = Transport.MarkVehicleLoaded(src, deliveryUid, spawncode)
    if not ok then return { ok = false, error = res } end
    return { ok = true, data = res }
end)

lib.callback.register('sh_dealership:server:completeDelivery', function(src, deliveryUid)
    if isRateLimited(src, 'completeDelivery') then return { ok = false, error = 'Slow down' } end
    local ok, res = Transport.CompleteDelivery(src, deliveryUid)
    if not ok then return { ok = false, error = res } end
    return { ok = true, data = res }
end)

lib.callback.register('sh_dealership:server:failDelivery', function(src, deliveryUid, reason)
    local ok, err = Transport.FailDelivery(src, deliveryUid, reason)
    return { ok = ok, error = err }
end)

lib.callback.register('sh_dealership:server:getDeliveries', function(src)
    local emp, err = Employees.Validate(src, nil)
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        deliveries = Transport.GetDeliveries(emp.dealershipId)
    }
end)

-- MDT Sales & Invoices
lib.callback.register('sh_dealership:server:getNearbyPlayers', function(src)
    local emp, err = Employees.Validate(src, 'sellVehicle')
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        players = FW.GetNearbyPlayers(src, Config.Security.MaxSaleDistance)
    }
end)

lib.callback.register('sh_dealership:server:sendSaleInvoice', function(src, targetSrc, spawncode, colorId)
    if isRateLimited(src, 'sendSaleInvoice') then return { ok = false, error = 'Slow down' } end
    local ok, msg = Sales.SendInvoice(src, targetSrc, spawncode, colorId)
    return { ok = ok, message = msg }
end)

lib.callback.register('sh_dealership:server:respondInvoice', function(src, invoiceUid, accepted, paymentMethod)
    if isRateLimited(src, 'respondInvoice') then return { ok = false, error = 'Slow down' } end
    local ok, msg = Sales.RespondInvoice(src, invoiceUid, accepted, paymentMethod)
    return { ok = ok, message = msg }
end)

-- MDT Finance
lib.callback.register('sh_dealership:server:getFinanceDashboard', function(src)
    local emp, err = Employees.Validate(src, 'viewFinance')
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        data = Finance.GetDashboard(emp.dealershipId)
    }
end)

lib.callback.register('sh_dealership:server:depositFinance', function(src, amount, accountType)
    if isRateLimited(src, 'depositFinance') then return { ok = false, error = 'Slow down' } end
    local ok, msg = Finance.Deposit(src, amount, accountType)
    return { ok = ok, message = msg }
end)

lib.callback.register('sh_dealership:server:withdrawFinance', function(src, amount, accountType, reason)
    if isRateLimited(src, 'withdrawFinance') then return { ok = false, error = 'Slow down' } end
    local ok, msg = Finance.Withdraw(src, amount, accountType, reason)
    return { ok = ok, message = msg }
end)

-- MDT Sales History
lib.callback.register('sh_dealership:server:getSalesHistory', function(src)
    local emp, err = Employees.Validate(src, nil)
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        sales = Sales.GetHistory(emp.dealershipId, 60)
    }
end)

-- Boss Management
lib.callback.register('sh_dealership:server:getEmployees', function(src, search)
    local emp, err = Employees.Validate(src, 'manageEmployees')
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        employees = Employees.GetList(emp.dealershipId, search)
    }
end)

lib.callback.register('sh_dealership:server:getAnalytics', function(src)
    local emp, err = Employees.Validate(src, 'viewAnalytics')
    if not emp then return { ok = false, error = err } end
    return {
        ok = true,
        data = Statistics.GetBossAnalytics(emp.dealershipId)
    }
end)
