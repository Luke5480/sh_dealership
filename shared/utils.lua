ShUtils = {}

function ShUtils.Debug(msg, ...)
    if Config.Debug then
        print(('[sh_dealership] ' .. tostring(msg)):format(...))
    end
end

function ShUtils.Round(num, decimals)
    local mult = 10 ^ (decimals or 0)
    return math.floor(num * mult + 0.5) / mult
end

function ShUtils.FormatCurrency(amount)
    local num = math.floor(tonumber(amount) or 0)
    local formatted = tostring(num)
    local k
    while true do
        formatted, k = string.gsub(formatted, '^(-?%d+)(%d%d%d)', '%1,%2')
        if k == 0 then break end
    end
    if Config.Currency.Format == 'suffix' then
        return formatted .. Config.Currency.Symbol
    end
    return Config.Currency.Symbol .. formatted
end

function ShUtils.GetVehicleConfig(spawncode)
    if not spawncode then return nil end
    local code = string.lower(tostring(spawncode))
    for _, v in ipairs(Config.Vehicles) do
        if string.lower(v.spawncode) == code then
            return v
        end
    end
    return nil
end

function ShUtils.IsVehicleAllowedAtDealership(vehicleCfg, dealershipId)
    if not vehicleCfg then return false end
    if not vehicleCfg.dealerships then return true end
    for _, id in ipairs(vehicleCfg.dealerships) do
        if id == dealershipId then
            return true
        end
    end
    return false
end

function ShUtils.GetDealership(dealershipId)
    if not dealershipId then return nil end
    return Config.Dealerships[dealershipId]
end

function ShUtils.GetDealershipByJob(jobName)
    if not jobName then return nil end
    for id, dealer in pairs(Config.Dealerships) do
        if dealer.job == jobName then
            return id, dealer
        end
    end
    return nil
end

function ShUtils.GetColorConfig(colorId)
    if not colorId then return Config.Colors[1] end
    local target = string.lower(tostring(colorId))
    for _, c in ipairs(Config.Colors) do
        if string.lower(c.id) == target or string.lower(c.label) == target then
            return c
        end
    end
    return Config.Colors[1]
end

function ShUtils.HasPermission(dealershipId, grade, permission)
    local dealer = Config.Dealerships[dealershipId]
    if not dealer then return false end
    local g = tonumber(grade) or 0
    if dealer.bossGrade and g >= dealer.bossGrade then
        return true
    end
    local permsTable = dealer.permissions or Config.DefaultPermissions
    -- Find highest matching grade <= g if exact grade isn't defined
    local gradePerms = permsTable[g]
    if not gradePerms then
        local bestGrade = -1
        for k, v in pairs(permsTable) do
            if k <= g and k > bestGrade then
                bestGrade = k
                gradePerms = v
            end
        end
    end
    if not gradePerms then return false end
    return gradePerms[permission] == true
end

function ShUtils.GetAllPermissionsForGrade(dealershipId, grade)
    local dealer = Config.Dealerships[dealershipId]
    if not dealer then return {} end
    local result = {}
    local allPerms = {
        'viewShowroom', 'testDrive', 'requestStock', 'deliverStock',
        'sellVehicle', 'managePreviews', 'viewFinance', 'manageFinance',
        'manageEmployees', 'viewAnalytics'
    }
    for _, perm in ipairs(allPerms) do
        result[perm] = ShUtils.HasPermission(dealershipId, grade, perm)
    end
    return result
end

function ShUtils.GenerateUID(prefix)
    local chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
    local out = (prefix or 'SH') .. '-'
    for i = 1, 8 do
        local idx = math.random(1, #chars)
        out = out .. chars:sub(idx, idx)
    end
    return out
end

function ShUtils.GeneratePlate()
    local letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    local digits = '0123456789'
    local plate = ''
    for i = 1, 3 do
        local idx = math.random(1, #letters)
        plate = plate .. letters:sub(idx, idx)
    end
    plate = plate .. ' '
    for i = 1, 4 do
        local idx = math.random(1, #digits)
        plate = plate .. digits:sub(idx, idx)
    end
    return plate
end
