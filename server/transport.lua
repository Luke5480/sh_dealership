Transport = {}
Transport.ActiveDeliveries = {} -- [deliveryUid] = { id, uid, dealershipId, src, identifier, name, status, items = { [code] = { spawncode, label, quantity, loaded, price } }, createdAt }

local function getEmployeeActiveDelivery(identifier)
    for uid, d in pairs(Transport.ActiveDeliveries) do
        if d.identifier == identifier then
            return uid, d
        end
    end
    return nil
end

function Transport.CreateOrder(src, rawItems)
    local emp, err = Employees.Validate(src, 'requestStock')
    if not emp then return false, err end

    if type(rawItems) ~= 'table' or #rawItems == 0 then
        return false, 'No vehicles selected for delivery'
    end

    local existingUid = getEmployeeActiveDelivery(emp.identifier)
    if existingUid then
        return false, ('You already have an active delivery (%s). Complete or cancel it first.'):format(existingUid)
    end

    local totalCount = 0
    local cleanItems = {}
    local itemMap = {}

    for _, entry in ipairs(rawItems) do
        local code = string.lower(tostring(entry.spawncode or ''))
        local qty = math.floor(tonumber(entry.quantity) or 0)
        if qty > 0 then
            local vehCfg = ShUtils.GetVehicleConfig(code)
            if not vehCfg or not ShUtils.IsVehicleAllowedAtDealership(vehCfg, emp.dealershipId) then
                return false, ('Invalid vehicle: %s'):format(code)
            end

            -- Check stock cap
            local current = Stock.GetVehicleStock(emp.dealershipId, code)
            local maxStock = emp.dealer.maxStockPerVehicle or 20
            if (current.stock + qty) > maxStock then
                return false, ('%s exceeds max showroom stock limit (%d)'):format(vehCfg.label, maxStock)
            end

            totalCount = totalCount + qty
            if itemMap[code] then
                itemMap[code].quantity = itemMap[code].quantity + qty
            else
                itemMap[code] = {
                    spawncode = vehCfg.spawncode,
                    label = vehCfg.label,
                    quantity = qty,
                    loaded = 0,
                    price = vehCfg.price
                }
                cleanItems[#cleanItems + 1] = itemMap[code]
            end
        end
    end

    if totalCount <= 0 then
        return false, 'Select at least 1 vehicle to order'
    end

    if totalCount > Config.Transport.MaxVehiclesPerOrder then
        return false, ('Maximum %d vehicles allowed per delivery order'):format(Config.Transport.MaxVehiclesPerOrder)
    end

    local deliveryUid = ShUtils.GenerateUID('DEL')
    Employees.EnsureRecord(emp.dealershipId, emp.identifier, emp.name, emp.job.grade)

    local deliveryId = MySQL.insert.await(
        [[INSERT INTO sh_dealership_deliveries
          (delivery_uid, dealership_id, employee_identifier, employee_name, status, total_vehicles)
          VALUES (?, ?, ?, ?, 'Collecting', ?)]],
        { deliveryUid, emp.dealershipId, emp.identifier, emp.name, totalCount }
    )

    if not deliveryId then
        return false, 'Failed to create delivery record'
    end

    for _, item in ipairs(cleanItems) do
        MySQL.insert.await(
            [[INSERT INTO sh_dealership_delivery_vehicles
              (delivery_id, spawncode, label, quantity, loaded_count, delivered_count)
              VALUES (?, ?, ?, ?, 0, 0)]],
            { deliveryId, string.lower(item.spawncode), item.label, item.quantity }
        )
    end

    local deliveryData = {
        id = deliveryId,
        uid = deliveryUid,
        dealershipId = emp.dealershipId,
        src = src,
        identifier = emp.identifier,
        name = emp.name,
        status = 'Collecting',
        totalVehicles = totalCount,
        items = itemMap,
        createdAt = os.time()
    }
    Transport.ActiveDeliveries[deliveryUid] = deliveryData

    Employees.LogActivity(emp.dealershipId, emp.identifier, emp.name, 'DELIVERY_START', ('Started stock delivery %s (%d vehicles)'):format(deliveryUid, totalCount))

    return true, {
        deliveryUid = deliveryUid,
        dealershipId = emp.dealershipId,
        status = 'Collecting',
        totalVehicles = totalCount,
        items = cleanItems
    }
end

function Transport.UpdateStatus(src, deliveryUid, newStatus)
    local emp, err = Employees.Validate(src, 'deliverStock')
    if not emp then return false, err end

    local delivery = Transport.ActiveDeliveries[deliveryUid]
    if not delivery or delivery.identifier ~= emp.identifier then
        return false, 'Active delivery not found'
    end

    local allowed = {
        Collecting = { Loading = true },
        Loading = { ['In Transit'] = true },
        ['In Transit'] = { ['Awaiting Unloading'] = true }
    }

    if not allowed[delivery.status] or not allowed[delivery.status][newStatus] then
        return false, ('Invalid status transition from %s to %s'):format(delivery.status, tostring(newStatus))
    end

    delivery.status = newStatus
    MySQL.update('UPDATE sh_dealership_deliveries SET status = ? WHERE id = ?', { newStatus, delivery.id })
    return true, newStatus
end

function Transport.MarkVehicleLoaded(src, deliveryUid, spawncode)
    local emp, err = Employees.Validate(src, 'deliverStock')
    if not emp then return false, err end

    local delivery = Transport.ActiveDeliveries[deliveryUid]
    if not delivery or delivery.identifier ~= emp.identifier then
        return false, 'Active delivery not found'
    end

    -- Distance check to pickup zone
    local ped = GetPlayerPed(src)
    local pCoords = GetEntityCoords(ped)
    local pickupCoords = emp.dealer.stockPickup.pickupZone
    if #(pCoords - pickupCoords) > (Config.Security.MaxPickupDistance + 15.0) then
        return false, 'You must be at the stock pickup yard to load vehicles'
    end

    local code = string.lower(tostring(spawncode or ''))
    local item = delivery.items[code]
    if not item then
        return false, 'Vehicle is not part of this delivery order'
    end

    if item.loaded >= item.quantity then
        return false, 'All units of this vehicle are already loaded'
    end

    item.loaded = item.loaded + 1
    if delivery.status == 'Collecting' then
        delivery.status = 'Loading'
        MySQL.update('UPDATE sh_dealership_deliveries SET status = ? WHERE id = ?', { 'Loading', delivery.id })
    end

    MySQL.update.await(
        'UPDATE sh_dealership_delivery_vehicles SET loaded_count = ? WHERE delivery_id = ? AND spawncode = ?',
        { item.loaded, delivery.id, code }
    )

    local totalLoaded = 0
    for _, v in pairs(delivery.items) do
        totalLoaded = totalLoaded + v.loaded
    end

    if totalLoaded >= delivery.totalVehicles then
        delivery.status = 'In Transit'
        MySQL.update('UPDATE sh_dealership_deliveries SET status = ? WHERE id = ?', { 'In Transit', delivery.id })
    end

    return true, {
        spawncode = item.spawncode,
        loaded = item.loaded,
        quantity = item.quantity,
        totalLoaded = totalLoaded,
        totalVehicles = delivery.totalVehicles,
        status = delivery.status
    }
end

function Transport.CompleteDelivery(src, deliveryUid)
    local emp, err = Employees.Validate(src, 'deliverStock')
    if not emp then return false, err end

    local delivery = Transport.ActiveDeliveries[deliveryUid]
    if not delivery or delivery.identifier ~= emp.identifier then
        return false, 'Active delivery not found'
    end

    -- Verify proximity to dealership unload zone
    local ped = GetPlayerPed(src)
    local pCoords = GetEntityCoords(ped)
    local unloadZone = emp.dealer.stockLoading.unloadZone
    if #(pCoords - unloadZone) > Config.Security.MaxUnloadDistance then
        return false, 'You must be at the dealership unloading zone'
    end

    local deliveredTotal = 0
    local wholesaleCost = 0
    local queries = {}

    for code, item in pairs(delivery.items) do
        if item.loaded > 0 then
            deliveredTotal = deliveredTotal + item.loaded
            wholesaleCost = wholesaleCost + math.floor(item.price * (Config.Transport.StockCostMultiplier or 0.65) * item.loaded)

            queries[#queries + 1] = {
                query = [[INSERT INTO sh_dealership_inventory (dealership_id, spawncode, stock, reserved)
                          VALUES (?, ?, ?, 0)
                          ON DUPLICATE KEY UPDATE stock = stock + VALUES(stock)]],
                values = { emp.dealershipId, code, item.loaded }
            }
            queries[#queries + 1] = {
                query = 'UPDATE sh_dealership_delivery_vehicles SET delivered_count = ? WHERE delivery_id = ? AND spawncode = ?',
                values = { item.loaded, delivery.id, code }
            }
        end
    end

    if deliveredTotal <= 0 then
        return false, 'No vehicles were loaded onto the transporter'
    end

    if Config.Transport.DeductStockCost and wholesaleCost > 0 then
        local account = MySQL.single.await('SELECT balance FROM sh_dealership_accounts WHERE dealership_id = ?', { emp.dealershipId })
        local prevBal = account and tonumber(account.balance) or 0
        if prevBal >= wholesaleCost then
            local newBal = prevBal - wholesaleCost
            queries[#queries + 1] = {
                query = 'UPDATE sh_dealership_accounts SET balance = balance - ?, total_stock_spent = total_stock_spent + ? WHERE dealership_id = ?',
                values = { wholesaleCost, wholesaleCost, emp.dealershipId }
            }
            queries[#queries + 1] = {
                query = [[INSERT INTO sh_dealership_financial_transactions
                          (transaction_uid, dealership_id, employee_identifier, employee_name, tx_type, amount, previous_balance, new_balance, reason)
                          VALUES (?, ?, ?, ?, 'stock_purchase', ?, ?, ?, ?)]],
                values = { ShUtils.GenerateUID('STK'), emp.dealershipId, emp.identifier, emp.name, wholesaleCost, prevBal, newBal, ('Stock delivery %s (%d vehicles)'):format(deliveryUid, deliveredTotal) }
            }
        end
    end

    queries[#queries + 1] = {
        query = "UPDATE sh_dealership_deliveries SET status = 'Completed', completed_at = CURRENT_TIMESTAMP WHERE id = ?",
        values = { delivery.id }
    }
    queries[#queries + 1] = {
        query = [[UPDATE sh_dealership_employee_stats
                  SET total_deliveries = total_deliveries + 1,
                      total_stock_delivered = total_stock_delivered + ?,
                      last_activity = CURRENT_TIMESTAMP
                  WHERE dealership_id = ? AND employee_identifier = ?]],
        values = { deliveredTotal, emp.dealershipId, emp.identifier }
    }

    local ok = MySQL.transaction.await(queries)
    if not ok then
        return false, 'Database transaction failed while completing delivery'
    end

    Transport.ActiveDeliveries[deliveryUid] = nil
    Employees.LogActivity(emp.dealershipId, emp.identifier, emp.name, 'DELIVERY_COMPLETE', ('Delivered %d vehicles (%s)'):format(deliveredTotal, deliveryUid))

    return true, {
        deliveryUid = deliveryUid,
        deliveredTotal = deliveredTotal
    }
end

function Transport.FailDelivery(src, deliveryUid, reason)
    local delivery = Transport.ActiveDeliveries[deliveryUid]
    if not delivery then return false, 'Delivery not found' end

    if src and delivery.src ~= src then
        local emp = Employees.Validate(src, 'deliverStock')
        if not emp or emp.identifier ~= delivery.identifier then
            return false, 'Unauthorized'
        end
    end

    local cleanReason = tostring(reason or 'Delivery abandoned or failed'):sub(1, 240)
    MySQL.update(
        "UPDATE sh_dealership_deliveries SET status = 'Failed', fail_reason = ? WHERE id = ?",
        { cleanReason, delivery.id }
    )
    Employees.LogActivity(delivery.dealershipId, delivery.identifier, delivery.name, 'DELIVERY_FAILED', ('Delivery %s failed: %s'):format(deliveryUid, cleanReason))
    Transport.ActiveDeliveries[deliveryUid] = nil
    return true
end

function Transport.GetDeliveries(dealershipId)
    local deliveries = MySQL.query.await(
        [[SELECT
            id, delivery_uid, employee_identifier, employee_name, status, total_vehicles, fail_reason,
            DATE_FORMAT(created_at, '%Y-%m-%d %H:%i') AS created_at,
            DATE_FORMAT(completed_at, '%Y-%m-%d %H:%i') AS completed_at
          FROM sh_dealership_deliveries
          WHERE dealership_id = ?
          ORDER BY id DESC
          LIMIT 50]],
        { dealershipId }
    ) or {}

    for _, del in ipairs(deliveries) do
        del.vehicles = MySQL.query.await(
            'SELECT spawncode, label, quantity, loaded_count, delivered_count FROM sh_dealership_delivery_vehicles WHERE delivery_id = ?',
            { del.id }
        ) or {}
    end

    return deliveries
end

AddEventHandler('playerDropped', function()
    local src = source
    for uid, delivery in pairs(Transport.ActiveDeliveries) do
        if delivery.src == src then
            Transport.FailDelivery(nil, uid, 'Employee disconnected during transport')
        end
    end
end)
