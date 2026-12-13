Sales = {}
Sales.PendingInvoices = {} -- [invoiceUid] = { ... }

local function generateUniquePlate()
    for _ = 1, 15 do
        local plate = ShUtils.GeneratePlate()
        if not FW.DoesPlateExist(plate) then
            return plate
        end
    end
    return ('SH%05d'):format(math.random(10000, 99999))
end

function Sales.SendInvoice(src, targetSrc, spawncode, colorId)
    local emp, err = Employees.Validate(src, 'sellVehicle')
    if not emp then return false, err end

    local custId = tonumber(targetSrc)
    if not custId then
        return false, 'Invalid customer selected'
    end

    local custPlayer = FW.GetPlayer(custId)
    if not custPlayer then
        return false, 'Customer is no longer online'
    end

    -- Proximity check
    local empPed = GetPlayerPed(src)
    local custPed = GetPlayerPed(custId)
    if not empPed or not custPed or empPed == 0 or custPed == 0 then
        return false, 'Unable to verify customer location'
    end
    if #(GetEntityCoords(empPed) - GetEntityCoords(custPed)) > Config.Security.MaxSaleDistance then
        return false, 'Customer is too far away from the dealership'
    end

    local vehCfg = ShUtils.GetVehicleConfig(spawncode)
    if not vehCfg or not ShUtils.IsVehicleAllowedAtDealership(vehCfg, emp.dealershipId) then
        return false, 'Invalid vehicle selected'
    end

    local stockInfo = Stock.GetVehicleStock(emp.dealershipId, vehCfg.spawncode)
    if stockInfo.available <= 0 then
        return false, 'This vehicle is currently out of stock'
    end

    -- Prevent duplicate pending invoices for same customer
    for uid, inv in pairs(Sales.PendingInvoices) do
        if inv.customerSrc == custId and (os.time() - inv.createdAt) < 120 then
            return false, 'Customer already has a pending purchase invoice'
        elseif (os.time() - inv.createdAt) >= 120 then
            Sales.PendingInvoices[uid] = nil
        end
    end

    local colorCfg = ShUtils.GetColorConfig(colorId)
    local custIdentifier = FW.GetIdentifier(custPlayer)
    local custName = FW.GetPlayerName(custPlayer)
    local invoiceUid = ShUtils.GenerateUID('INV')

    local invoice = {
        uid = invoiceUid,
        dealershipId = emp.dealershipId,
        dealershipLabel = emp.dealer.label,
        employeeSrc = src,
        employeeIdentifier = emp.identifier,
        employeeName = emp.name,
        employeeGrade = emp.job.grade,
        customerSrc = custId,
        customerIdentifier = custIdentifier,
        customerName = custName,
        spawncode = vehCfg.spawncode,
        vehicleLabel = vehCfg.label,
        price = vehCfg.price,
        color = colorCfg,
        createdAt = os.time(),
        processing = false
    }

    Sales.PendingInvoices[invoiceUid] = invoice

    TriggerClientEvent('sh_dealership:client:receiveInvoice', custId, {
        invoiceUid = invoiceUid,
        vehicleLabel = vehCfg.label,
        colorName = colorCfg.label,
        colorHex = colorCfg.hex,
        salesmanName = emp.name,
        dealershipLabel = emp.dealer.label,
        price = vehCfg.price,
        customerName = custName
    })

    return true, ('Invoice sent to %s for %s'):format(custName, vehCfg.label)
end

function Sales.RespondInvoice(custSrc, invoiceUid, accepted, paymentMethod)
    local invoice = Sales.PendingInvoices[invoiceUid]
    if not invoice then
        return false, 'Invoice not found or expired'
    end

    if invoice.customerSrc ~= custSrc then
        return false, 'Unauthorized invoice response'
    end

    if invoice.processing then
        return false, 'Invoice is already being processed'
    end

    if (os.time() - invoice.createdAt) > 120 then
        Sales.PendingInvoices[invoiceUid] = nil
        return false, 'Invoice has expired'
    end

    if not accepted then
        Sales.PendingInvoices[invoiceUid] = nil
        if GetPlayerPing(invoice.employeeSrc) > 0 then
            TriggerClientEvent('ox_lib:notify', invoice.employeeSrc, {
                title = 'Invoice Declined',
                description = ('%s declined the purchase of %s.'):format(invoice.customerName, invoice.vehicleLabel),
                type = 'error'
            })
        end
        return true, 'Invoice declined'
    end

    invoice.processing = true

    -- Re-verify customer
    local custPlayer = FW.GetPlayer(custSrc)
    if not custPlayer then
        Sales.PendingInvoices[invoiceUid] = nil
        return false, 'Customer session invalid'
    end

    -- Re-verify employee still has job & permission if online
    if GetPlayerPing(invoice.employeeSrc) > 0 then
        local empCheck, empErr = Employees.Validate(invoice.employeeSrc, 'sellVehicle', invoice.dealershipId)
        if not empCheck then
            Sales.PendingInvoices[invoiceUid] = nil
            return false, empErr or 'Salesperson is no longer authorized'
        end
    end

    -- Re-verify stock
    local stockInfo = Stock.GetVehicleStock(invoice.dealershipId, invoice.spawncode)
    if stockInfo.available <= 0 then
        Sales.PendingInvoices[invoiceUid] = nil
        return false, 'Vehicle is no longer in stock'
    end

    local vehCfg = ShUtils.GetVehicleConfig(invoice.spawncode)
    if not vehCfg then
        Sales.PendingInvoices[invoiceUid] = nil
        return false, 'Vehicle configuration missing'
    end

    local price = vehCfg.price -- Always authoritative server config price
    local payMethod = (paymentMethod == 'cash') and 'cash' or 'bank'

    if FW.GetMoney(custPlayer, payMethod) < price then
        invoice.processing = false
        return false, ('Insufficient %s funds (%s required)'):format(payMethod, ShUtils.FormatCurrency(price))
    end

    -- Deduct customer payment first
    if not FW.RemoveMoney(custPlayer, payMethod, price, 'dealership_vehicle_purchase') then
        invoice.processing = false
        return false, 'Payment deduction failed'
    end

    local plate = generateUniquePlate()
    local license = FW.GetLicense(custSrc, custPlayer)
    local ownedQuery = FW.BuildOwnedVehicleQuery(
        invoice.customerIdentifier,
        license,
        vehCfg.spawncode,
        plate,
        invoice.color,
        Config.VehicleOwnership.DefaultGarage
    )

    local commissionAmount = 0
    if Config.Commission.Enabled and (Config.Commission.Percentage or 0) > 0 then
        commissionAmount = math.floor(price * (Config.Commission.Percentage / 100))
    end

    local account = MySQL.single.await('SELECT balance FROM sh_dealership_accounts WHERE dealership_id = ?', { invoice.dealershipId })
    local prevBal = account and tonumber(account.balance) or 0
    local netDeposit = price
    if Config.Commission.Enabled and Config.Commission.DeductFromBusiness and commissionAmount > 0 then
        netDeposit = price - commissionAmount
    end
    local newBal = prevBal + netDeposit

    local saleUid = ShUtils.GenerateUID('SAL')
    local txUid = ShUtils.GenerateUID('REV')
    local code = string.lower(vehCfg.spawncode)

    Employees.EnsureRecord(invoice.dealershipId, invoice.employeeIdentifier, invoice.employeeName, invoice.employeeGrade)

    local queries = {
        {
            query = 'UPDATE sh_dealership_inventory SET stock = stock - 1 WHERE dealership_id = ? AND spawncode = ? AND stock > reserved',
            values = { invoice.dealershipId, code }
        },
        {
            query = [[UPDATE sh_dealership_accounts
                      SET balance = balance + ?,
                          total_revenue = total_revenue + ?,
                          total_commissions = total_commissions + ?
                      WHERE dealership_id = ?]],
            values = { netDeposit, price, commissionAmount, invoice.dealershipId }
        },
        {
            query = [[INSERT INTO sh_dealership_financial_transactions
                      (transaction_uid, dealership_id, employee_identifier, employee_name, tx_type, amount, previous_balance, new_balance, reason)
                      VALUES (?, ?, ?, ?, 'sale_revenue', ?, ?, ?, ?)]],
            values = { txUid, invoice.dealershipId, invoice.employeeIdentifier, invoice.employeeName, price, prevBal, prevBal + price, ('Vehicle sale: %s (%s) to %s'):format(vehCfg.label, plate, invoice.customerName) }
        },
        ownedQuery,
        {
            query = [[INSERT INTO sh_dealership_sales
                      (sale_uid, dealership_id, employee_identifier, employee_name, customer_identifier, customer_name, spawncode, vehicle_label, color_name, color_id, plate, price, commission_amount, payment_method)
                      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]],
            values = { saleUid, invoice.dealershipId, invoice.employeeIdentifier, invoice.employeeName, invoice.customerIdentifier, invoice.customerName, code, vehCfg.label, invoice.color.label, invoice.color.primary, plate, price, commissionAmount, payMethod }
        },
        {
            query = [[UPDATE sh_dealership_employee_stats
                      SET total_sales = total_sales + 1,
                          total_revenue = total_revenue + ?,
                          total_commission = total_commission + ?,
                          last_activity = CURRENT_TIMESTAMP
                      WHERE dealership_id = ? AND employee_identifier = ?]],
            values = { price, commissionAmount, invoice.dealershipId, invoice.employeeIdentifier }
        }
    }

    if Config.Commission.Enabled and commissionAmount > 0 then
        queries[#queries + 1] = {
            query = [[INSERT INTO sh_dealership_commissions
                      (sale_uid, dealership_id, employee_identifier, employee_name, amount, paid_out)
                      VALUES (?, ?, ?, ?, ?, 1)]],
            values = { saleUid, invoice.dealershipId, invoice.employeeIdentifier, invoice.employeeName, commissionAmount }
        }
        if Config.Commission.DeductFromBusiness then
            queries[#queries + 1] = {
                query = [[INSERT INTO sh_dealership_financial_transactions
                          (transaction_uid, dealership_id, employee_identifier, employee_name, tx_type, amount, previous_balance, new_balance, reason)
                          VALUES (?, ?, ?, ?, 'commission', ?, ?, ?, ?)]],
                values = { ShUtils.GenerateUID('COM'), invoice.dealershipId, invoice.employeeIdentifier, invoice.employeeName, commissionAmount, prevBal + price, newBal, ('Sales commission (%s)'):format(saleUid) }
            }
        end
    end

    local ok = MySQL.transaction.await(queries)
    if not ok then
        -- Rollback: refund customer
        FW.AddMoney(custPlayer, payMethod, price, 'dealership_purchase_refund')
        Sales.PendingInvoices[invoiceUid] = nil
        return false, 'Transaction failed; your payment has been refunded'
    end

    -- Pay commission to employee if online
    if Config.Commission.Enabled and commissionAmount > 0 and GetPlayerPing(invoice.employeeSrc) > 0 then
        local empPlayer = FW.GetPlayer(invoice.employeeSrc)
        if empPlayer then
            FW.AddMoney(empPlayer, Config.Commission.PayoutTo or 'bank', commissionAmount, 'dealership_commission')
            TriggerClientEvent('ox_lib:notify', invoice.employeeSrc, {
                title = 'Vehicle Sold!',
                description = ('Sold %s to %s. Commission earned: %s'):format(vehCfg.label, invoice.customerName, ShUtils.FormatCurrency(commissionAmount)),
                type = 'success'
            })
        end
    elseif GetPlayerPing(invoice.employeeSrc) > 0 then
        TriggerClientEvent('ox_lib:notify', invoice.employeeSrc, {
            title = 'Vehicle Sold!',
            description = ('Sold %s to %s (%s).'):format(vehCfg.label, invoice.customerName, plate),
            type = 'success'
        })
    end

    Employees.LogActivity(invoice.dealershipId, invoice.employeeIdentifier, invoice.employeeName, 'VEHICLE_SALE', ('Sold %s (%s) to %s for %s'):format(vehCfg.label, plate, invoice.customerName, ShUtils.FormatCurrency(price)))

    Sales.PendingInvoices[invoiceUid] = nil

    -- Trigger Cinematic Delivery for the customer with the actual purchased vehicle data
    TriggerClientEvent('sh_dealership:client:startDeliveryCinematic', custSrc, {
        dealershipId = invoice.dealershipId,
        spawncode = vehCfg.spawncode,
        label = vehCfg.label,
        plate = plate,
        color = invoice.color
    })

    return true, ('Purchased %s (%s)'):format(vehCfg.label, plate)
end

function Sales.GetHistory(dealershipId, limit)
    return MySQL.query.await(
        [[SELECT
            sale_uid, employee_name, customer_name, spawncode, vehicle_label,
            color_name, plate, price, commission_amount, payment_method,
            DATE_FORMAT(created_at, '%Y-%m-%d %H:%i') AS created_at
          FROM sh_dealership_sales
          WHERE dealership_id = ?
          ORDER BY id DESC
          LIMIT ?]],
        { dealershipId, tonumber(limit) or 50 }
    ) or {}
end
