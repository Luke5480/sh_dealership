Stock = {}

function Stock.GetShowroomInventory(dealershipId)
    local dealer = ShUtils.GetDealership(dealershipId)
    if not dealer then return {} end

    local rows = MySQL.query.await(
        'SELECT spawncode, stock, reserved FROM sh_dealership_inventory WHERE dealership_id = ?',
        { dealershipId }
    ) or {}

    local invMap = {}
    for _, row in ipairs(rows) do
        invMap[string.lower(row.spawncode)] = {
            stock = tonumber(row.stock) or 0,
            reserved = tonumber(row.reserved) or 0
        }
    end

    local result = {}
    for _, veh in ipairs(Config.Vehicles) do
        if ShUtils.IsVehicleAllowedAtDealership(veh, dealershipId) then
            local code = string.lower(veh.spawncode)
            local inv = invMap[code] or { stock = 0, reserved = 0 }
            local available = math.max(0, inv.stock - inv.reserved)
            local status = 'Out of Stock'
            if available > 0 then
                status = 'Available'
            elseif inv.reserved > 0 then
                status = 'Reserved'
            end

            result[#result + 1] = {
                spawncode = veh.spawncode,
                label = veh.label,
                price = veh.price,
                category = veh.category,
                stock = inv.stock,
                reserved = inv.reserved,
                available = available,
                status = status
            }
        end
    end

    return result
end

function Stock.GetVehicleStock(dealershipId, spawncode)
    local code = string.lower(tostring(spawncode or ''))
    local row = MySQL.single.await(
        'SELECT stock, reserved FROM sh_dealership_inventory WHERE dealership_id = ? AND spawncode = ?',
        { dealershipId, code }
    )
    local stock = row and tonumber(row.stock) or 0
    local reserved = row and tonumber(row.reserved) or 0
    local available = math.max(0, stock - reserved)
    local status = 'Out of Stock'
    if available > 0 then
        status = 'Available'
    elseif reserved > 0 then
        status = 'Reserved'
    end

    return {
        stock = stock,
        reserved = reserved,
        available = available,
        status = status
    }
end

function Stock.GetPreviews(dealershipId)
    if dealershipId then
        return MySQL.query.await(
            'SELECT id, dealership_id, spawncode, coords_x, coords_y, coords_z, heading FROM sh_dealership_previews WHERE dealership_id = ?',
            { dealershipId }
        ) or {}
    end
    return MySQL.query.await(
        'SELECT id, dealership_id, spawncode, coords_x, coords_y, coords_z, heading FROM sh_dealership_previews'
    ) or {}
end

function Stock.SavePreview(src, spawncode, coords, heading)
    local emp, err = Employees.Validate(src, 'managePreviews')
    if not emp then return false, err end
    if emp.job.grade < (emp.dealer.bossGrade or 4) then
        return false, 'Only the highest dealership rank can manage previews'
    end

    local vehCfg = ShUtils.GetVehicleConfig(spawncode)
    if not vehCfg or not ShUtils.IsVehicleAllowedAtDealership(vehCfg, emp.dealershipId) then
        return false, 'Invalid vehicle model for this dealership'
    end

    if not coords or not coords.x or not coords.y or not coords.z then
        return false, 'Invalid coordinates'
    end

    local code = string.lower(vehCfg.spawncode)
    local h = tonumber(heading) or 0.0

    MySQL.query.await(
        [[INSERT INTO sh_dealership_previews (dealership_id, spawncode, coords_x, coords_y, coords_z, heading, updated_by)
          VALUES (?, ?, ?, ?, ?, ?, ?)
          ON DUPLICATE KEY UPDATE
          coords_x = VALUES(coords_x),
          coords_y = VALUES(coords_y),
          coords_z = VALUES(coords_z),
          heading = VALUES(heading),
          updated_by = VALUES(updated_by)]],
        { emp.dealershipId, code, coords.x, coords.y, coords.z, h, emp.name }
    )

    Employees.LogActivity(emp.dealershipId, emp.identifier, emp.name, 'PREVIEW_SAVE', ('Saved preview for %s'):format(vehCfg.label))
    TriggerClientEvent('sh_dealership:client:refreshPreviews', -1, emp.dealershipId)
    return true, ('Saved preview position for %s'):format(vehCfg.label)
end

function Stock.RemovePreview(src, spawncode)
    local emp, err = Employees.Validate(src, 'managePreviews')
    if not emp then return false, err end
    if emp.job.grade < (emp.dealer.bossGrade or 4) then
        return false, 'Only the highest dealership rank can manage previews'
    end

    local code = string.lower(tostring(spawncode or ''))
    local affected = MySQL.update.await(
        'DELETE FROM sh_dealership_previews WHERE dealership_id = ? AND spawncode = ?',
        { emp.dealershipId, code }
    )

    if not affected or affected == 0 then
        return false, 'No saved preview found for this vehicle at your dealership'
    end

    Employees.LogActivity(emp.dealershipId, emp.identifier, emp.name, 'PREVIEW_REMOVE', ('Removed preview for %s'):format(code))
    TriggerClientEvent('sh_dealership:client:refreshPreviews', -1, emp.dealershipId)
    return true, ('Removed preview for %s'):format(code)
end
