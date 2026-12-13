MDT = {}
MDT.IsOpen = false

function MDT.Open(initialTab, testMode)
    if MDT.IsOpen then return end

    if not testMode then
        local job = SharedFW.GetClientJob()
        local dId, dealer = ShUtils.GetDealershipByJob(job.name)
        if dId and dealer and dealer.showroom and dealer.showroom.interactCoords then
            local pCoords = GetEntityCoords(PlayerPedId())
            if #(pCoords - dealer.showroom.interactCoords) > (Config.Security.MaxMdtDistance or 45.0) then
                lib.notify({
                    title = 'Dealer MDT',
                    description = 'You must be near your dealership showroom to use the MDT.',
                    type = 'error'
                })
                return
            end
        end
    end

    local res = lib.callback.await('sh_dealership:server:getMdtInitData', false, testMode == true)
    if not res or not res.ok then
        lib.notify({
            title = 'Dealer MDT',
            description = (res and res.error) or 'Access denied',
            type = 'error'
        })
        return
    end

    MDT.IsOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openMdt',
        data = {
            dealership = res.dealership,
            permissions = res.permissions,
            home = res.home,
            colors = res.colors,
            activeDelivery = res.activeDelivery,
            currency = Config.Currency,
            initialTab = initialTab or 'home',
            testMode = testMode == true
        }
    })
end

function MDT.Close()
    if not MDT.IsOpen then return end
    MDT.IsOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeAll' })
end

RegisterCommand('dealermdt', function()
    MDT.Open()
end, false)

RegisterCommand('testgivecaremployee', function()
    MDT.Open('givecar', true)
end, false)

RegisterNUICallback('mdt:close', function(_, cb)
    MDT.Close()
    cb({ ok = true })
end)

RegisterNUICallback('mdt:getHome', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getMdtHome', false)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:getStock', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getMdtStock', false)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:createDeliveryOrder', function(data, cb)
    local items = data and data.items or {}
    local res = lib.callback.await('sh_dealership:server:createDeliveryOrder', false, items)
    if res and res.ok then
        MDT.Close()
        Transport.Start(res.data)
    end
    cb(res or { ok = false, error = 'Failed to create order' })
end)

RegisterNUICallback('mdt:getDeliveries', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getDeliveries', false)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:getNearbyPlayers', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getNearbyPlayers', false)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:sendSaleInvoice', function(data, cb)
    if not data then
        cb({ ok = false, message = 'Invalid payload' })
        return
    end
    local res = lib.callback.await('sh_dealership:server:sendSaleInvoice', false, data.targetSrc, data.spawncode, data.colorId)
    cb(res or { ok = false, message = 'Failed to send invoice' })
end)

RegisterNUICallback('mdt:getFinance', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getFinanceDashboard', false)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:depositFinance', function(data, cb)
    if not data then cb({ ok = false, message = 'Invalid payload' }) return end
    local res = lib.callback.await('sh_dealership:server:depositFinance', false, data.amount, data.accountType)
    cb(res or { ok = false, message = 'Deposit failed' })
end)

RegisterNUICallback('mdt:withdrawFinance', function(data, cb)
    if not data then cb({ ok = false, message = 'Invalid payload' }) return end
    local res = lib.callback.await('sh_dealership:server:withdrawFinance', false, data.amount, data.accountType, data.reason)
    cb(res or { ok = false, message = 'Withdrawal failed' })
end)

RegisterNUICallback('mdt:getSalesHistory', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getSalesHistory', false)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:getEmployees', function(data, cb)
    local search = data and data.search or ''
    local res = lib.callback.await('sh_dealership:server:getEmployees', false, search)
    cb(res or { ok = false })
end)

RegisterNUICallback('mdt:getAnalytics', function(_, cb)
    local res = lib.callback.await('sh_dealership:server:getAnalytics', false)
    cb(res or { ok = false })
end)
