Employees = {}

function Employees.Validate(src, requiredPermission, targetDealershipId)
    local player = FW.GetPlayer(src)
    if not player then
        return nil, 'Player not found'
    end

    local job = FW.GetJob(player)
    local dealershipId, dealer = ShUtils.GetDealershipByJob(job.name)

    if not dealershipId or not dealer then
        return nil, 'You are not employed at any dealership'
    end

    if targetDealershipId and targetDealershipId ~= dealershipId then
        return nil, 'You do not belong to this dealership'
    end

    if requiredPermission and not ShUtils.HasPermission(dealershipId, job.grade, requiredPermission) then
        return nil, 'Insufficient dealership permissions'
    end

    local identifier = FW.GetIdentifier(player)
    local name = FW.GetPlayerName(player)

    if not identifier then
        return nil, 'Invalid character identifier'
    end

    return {
        source = src,
        player = player,
        identifier = identifier,
        name = name,
        job = job,
        dealershipId = dealershipId,
        dealer = dealer
    }
end

function Employees.EnsureRecord(dealershipId, identifier, name, grade)
    MySQL.query.await(
        [[INSERT INTO sh_dealership_employee_stats
          (dealership_id, employee_identifier, employee_name, job_grade)
          VALUES (?, ?, ?, ?)
          ON DUPLICATE KEY UPDATE
          employee_name = VALUES(employee_name),
          job_grade = VALUES(job_grade),
          last_activity = CURRENT_TIMESTAMP]],
        { dealershipId, identifier, name, tonumber(grade) or 0 }
    )
end

function Employees.LogActivity(dealershipId, identifier, name, action, details)
    MySQL.insert(
        'INSERT INTO sh_dealership_activity_logs (dealership_id, employee_identifier, employee_name, action, details) VALUES (?, ?, ?, ?, ?)',
        { dealershipId, identifier, name, action, tostring(details):sub(1, 250) }
    )
end

function Employees.GetList(dealershipId, search)
    local query = [[
        SELECT
            employee_identifier,
            employee_name,
            job_grade,
            total_sales,
            total_revenue,
            total_commission,
            total_deliveries,
            total_stock_delivered,
            DATE_FORMAT(last_activity, '%Y-%m-%d %H:%i') AS last_activity
        FROM sh_dealership_employee_stats
        WHERE dealership_id = ?
    ]]
    local params = { dealershipId }

    if search and search ~= '' then
        query = query .. ' AND (employee_name LIKE ? OR employee_identifier LIKE ?)'
        local pattern = '%' .. search .. '%'
        params[#params + 1] = pattern
        params[#params + 1] = pattern
    end

    query = query .. ' ORDER BY total_revenue DESC, total_sales DESC'
    return MySQL.query.await(query, params) or {}
end
