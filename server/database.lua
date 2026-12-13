Database = {}
Database.Ready = false

MySQL.ready(function()
    for id, dealer in pairs(Config.Dealerships) do
        -- Ensure dealership row exists
        MySQL.query.await(
            'INSERT INTO sh_dealerships (id, label, job) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE label = VALUES(label), job = VALUES(job)',
            { id, dealer.label, dealer.job }
        )

        -- Ensure business account exists
        MySQL.query.await(
            'INSERT IGNORE INTO sh_dealership_accounts (dealership_id, balance) VALUES (?, ?)',
            { id, dealer.defaultBalance or 0 }
        )

        -- Seed default stock only if dealership has zero inventory rows yet
        local existingCount = MySQL.scalar.await('SELECT COUNT(*) FROM sh_dealership_inventory WHERE dealership_id = ?', { id })
        if (tonumber(existingCount) or 0) == 0 and dealer.defaultStock then
            for spawncode, qty in pairs(dealer.defaultStock) do
                if ShUtils.GetVehicleConfig(spawncode) then
                    MySQL.query.await(
                        'INSERT IGNORE INTO sh_dealership_inventory (dealership_id, spawncode, stock, reserved) VALUES (?, ?, ?, 0)',
                        { id, string.lower(spawncode), tonumber(qty) or 0 }
                    )
                end
            end
        end
    end

    -- Clean up expired reservations
    MySQL.query.await('DELETE FROM sh_dealership_reservations WHERE expires_at < NOW()')

    -- Recover/fail any deliveries that were left mid-transit before server restart
    MySQL.query.await(
        "UPDATE sh_dealership_deliveries SET status = 'Failed', fail_reason = 'Server/resource restarted during transport' WHERE status IN ('Pending', 'Collecting', 'Loading', 'In Transit', 'Awaiting Unloading')"
    )

    Database.Ready = true
    ShUtils.Debug('Database initialized and ready.')
end)

-- Periodic cleanup of expired reservations
CreateThread(function()
    while true do
        Wait(60000)
        if Database.Ready then
            MySQL.query('DELETE FROM sh_dealership_reservations WHERE expires_at < NOW()')
        end
    end
end)
