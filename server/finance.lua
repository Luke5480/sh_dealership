Finance = {}

function Finance.GetDashboard(dealershipId)
    local account = MySQL.single.await(
        'SELECT balance, total_revenue, total_deposits, total_withdrawals, total_stock_spent, total_commissions FROM sh_dealership_accounts WHERE dealership_id = ?',
        { dealershipId }
    )

    if not account then
        account = {
            balance = 0,
            total_revenue = 0,
            total_deposits = 0,
            total_withdrawals = 0,
            total_stock_spent = 0,
            total_commissions = 0
        }
    end

    local transactions = MySQL.query.await(
        [[SELECT
            transaction_uid,
            employee_identifier,
            employee_name,
            tx_type,
            amount,
            previous_balance,
            new_balance,
            reason,
            DATE_FORMAT(created_at, '%Y-%m-%d %H:%i:%s') AS created_at
          FROM sh_dealership_financial_transactions
          WHERE dealership_id = ?
          ORDER BY id DESC
          LIMIT 50]],
        { dealershipId }
    ) or {}

    return {
        account = account,
        transactions = transactions
    }
end

function Finance.Deposit(src, amount, accountType)
    local emp, err = Employees.Validate(src, 'manageFinance')
    if not emp then return false, err end

    local amt = math.floor(tonumber(amount) or 0)
    if amt <= 0 or amt > 1000000000 then
        return false, 'Invalid deposit amount'
    end

    local accType = (accountType == 'cash') and 'cash' or 'bank'
    if FW.GetMoney(emp.player, accType) < amt then
        return false, ('Insufficient %s funds'):format(accType)
    end

    local account = MySQL.single.await('SELECT balance FROM sh_dealership_accounts WHERE dealership_id = ?', { emp.dealershipId })
    if not account then return false, 'Dealership account not found' end

    -- Deduct from player first to prevent race-condition duplication
    if not FW.RemoveMoney(emp.player, accType, amt, 'dealership_deposit') then
        return false, 'Failed to deduct funds from your account'
    end

    local prevBal = tonumber(account.balance) or 0
    local newBal = prevBal + amt
    local txUid = ShUtils.GenerateUID('DEP')

    local ok = MySQL.transaction.await({
        {
            query = 'UPDATE sh_dealership_accounts SET balance = balance + ?, total_deposits = total_deposits + ? WHERE dealership_id = ?',
            values = { amt, amt, emp.dealershipId }
        },
        {
            query = [[INSERT INTO sh_dealership_financial_transactions
                (transaction_uid, dealership_id, employee_identifier, employee_name, tx_type, amount, previous_balance, new_balance, reason)
                VALUES (?, ?, ?, ?, 'deposit', ?, ?, ?, ?)]],
            values = { txUid, emp.dealershipId, emp.identifier, emp.name, amt, prevBal, newBal, ('Owner deposit (%s)'):format(accType) }
        }
    })

    if not ok then
        -- Refund player on SQL failure
        FW.AddMoney(emp.player, accType, amt, 'dealership_deposit_refund')
        return false, 'Database transaction failed'
    end

    Employees.LogActivity(emp.dealershipId, emp.identifier, emp.name, 'FINANCE_DEPOSIT', ('Deposited %s (%s)'):format(ShUtils.FormatCurrency(amt), accType))
    return true, ('Deposited %s into dealership account'):format(ShUtils.FormatCurrency(amt))
end

function Finance.Withdraw(src, amount, accountType, reason)
    local emp, err = Employees.Validate(src, 'manageFinance')
    if not emp then return false, err end

    local amt = math.floor(tonumber(amount) or 0)
    if amt <= 0 or amt > 1000000000 then
        return false, 'Invalid withdrawal amount'
    end

    local cleanReason = tostring(reason or ''):gsub('^%s*(.-)%s*$', '%1')
    if #cleanReason < 3 then
        return false, 'A withdrawal reason is required (minimum 3 characters)'
    end
    cleanReason = cleanReason:sub(1, 200)

    local accType = (accountType == 'cash') and 'cash' or 'bank'

    local account = MySQL.single.await('SELECT balance FROM sh_dealership_accounts WHERE dealership_id = ?', { emp.dealershipId })
    if not account then return false, 'Dealership account not found' end

    local prevBal = tonumber(account.balance) or 0
    if prevBal < amt then
        return false, 'Insufficient dealership business funds'
    end

    local newBal = prevBal - amt
    local txUid = ShUtils.GenerateUID('WDR')

    -- Atomic conditional update ensures balance >= amt even under concurrent requests
    local affected = MySQL.update.await(
        'UPDATE sh_dealership_accounts SET balance = balance - ?, total_withdrawals = total_withdrawals + ? WHERE dealership_id = ? AND balance >= ?',
        { amt, amt, emp.dealershipId, amt }
    )

    if not affected or affected == 0 then
        return false, 'Insufficient dealership business funds'
    end

    MySQL.insert.await(
        [[INSERT INTO sh_dealership_financial_transactions
          (transaction_uid, dealership_id, employee_identifier, employee_name, tx_type, amount, previous_balance, new_balance, reason)
          VALUES (?, ?, ?, ?, 'withdrawal', ?, ?, ?, ?)]],
        { txUid, emp.dealershipId, emp.identifier, emp.name, amt, prevBal, newBal, cleanReason }
    )

    FW.AddMoney(emp.player, accType, amt, 'dealership_withdrawal')
    Employees.LogActivity(emp.dealershipId, emp.identifier, emp.name, 'FINANCE_WITHDRAW', ('Withdrew %s: %s'):format(ShUtils.FormatCurrency(amt), cleanReason))
    return true, ('Withdrew %s to your %s'):format(ShUtils.FormatCurrency(amt), accType)
end
