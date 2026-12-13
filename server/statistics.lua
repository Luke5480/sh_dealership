Statistics = {}

function Statistics.GetEmployeeHome(dealershipId, identifier, name, grade, gradeLabel, dealerLabel)
    Employees.EnsureRecord(dealershipId, identifier, name, grade)

    local stats = MySQL.single.await(
        [[SELECT total_sales, total_revenue, total_commission, total_deliveries, total_stock_delivered
          FROM sh_dealership_employee_stats
          WHERE dealership_id = ? AND employee_identifier = ?]],
        { dealershipId, identifier }
    ) or {
        total_sales = 0,
        total_revenue = 0,
        total_commission = 0,
        total_deliveries = 0,
        total_stock_delivered = 0
    }

    local recentSales = MySQL.query.await(
        [[SELECT sale_uid, vehicle_label, customer_name, price, commission_amount, plate,
          DATE_FORMAT(created_at, '%Y-%m-%d %H:%i') AS created_at
          FROM sh_dealership_sales
          WHERE dealership_id = ? AND employee_identifier = ?
          ORDER BY id DESC
          LIMIT 8]],
        { dealershipId, identifier }
    ) or {}

    local recentActivities = MySQL.query.await(
        [[SELECT action, details, DATE_FORMAT(created_at, '%Y-%m-%d %H:%i') AS created_at
          FROM sh_dealership_activity_logs
          WHERE dealership_id = ? AND employee_identifier = ?
          ORDER BY id DESC
          LIMIT 10]],
        { dealershipId, identifier }
    ) or {}

    return {
        employee = {
            name = name,
            identifier = identifier,
            grade = grade,
            rank = gradeLabel or ('Grade ' .. tostring(grade)),
            dealershipId = dealershipId,
            dealershipLabel = dealerLabel
        },
        stats = stats,
        recentSales = recentSales,
        recentActivities = recentActivities
    }
end

function Statistics.GetBossAnalytics(dealershipId)
    local overview = MySQL.single.await(
        [[SELECT
            COUNT(*) AS total_sales,
            COALESCE(SUM(price), 0) AS total_revenue,
            COALESCE(SUM(commission_amount), 0) AS total_commissions
          FROM sh_dealership_sales
          WHERE dealership_id = ?]],
        { dealershipId }
    ) or { total_sales = 0, total_revenue = 0, total_commissions = 0 }

    local deliverySummary = MySQL.single.await(
        [[SELECT
            COUNT(*) AS total_orders,
            COALESCE(SUM(CASE WHEN status = 'Completed' THEN 1 ELSE 0 END), 0) AS completed_orders,
            COALESCE(SUM(CASE WHEN status = 'Failed' THEN 1 ELSE 0 END), 0) AS failed_orders,
            COALESCE(SUM(CASE WHEN status = 'Completed' THEN total_vehicles ELSE 0 END), 0) AS vehicles_delivered
          FROM sh_dealership_deliveries
          WHERE dealership_id = ?]],
        { dealershipId }
    ) or { total_orders = 0, completed_orders = 0, failed_orders = 0, vehicles_delivered = 0 }

    local topVehicles = MySQL.query.await(
        [[SELECT spawncode, vehicle_label, COUNT(*) AS units_sold, COALESCE(SUM(price), 0) AS revenue
          FROM sh_dealership_sales
          WHERE dealership_id = ?
          GROUP BY spawncode, vehicle_label
          ORDER BY units_sold DESC, revenue DESC
          LIMIT 6]],
        { dealershipId }
    ) or {}

    local leaderboard = MySQL.query.await(
        [[SELECT employee_name, job_grade, total_sales, total_revenue, total_commission, total_deliveries
          FROM sh_dealership_employee_stats
          WHERE dealership_id = ?
          ORDER BY total_revenue DESC, total_sales DESC
          LIMIT 10]],
        { dealershipId }
    ) or {}

    local periods = MySQL.single.await(
        [[SELECT
            COALESCE(SUM(CASE WHEN DATE(created_at) = CURDATE() THEN price ELSE 0 END), 0) AS daily_revenue,
            COALESCE(SUM(CASE WHEN DATE(created_at) = CURDATE() THEN 1 ELSE 0 END), 0) AS daily_sales,
            COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY) THEN price ELSE 0 END), 0) AS weekly_revenue,
            COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY) THEN 1 ELSE 0 END), 0) AS weekly_sales,
            COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(NOW(), INTERVAL 30 DAY) THEN price ELSE 0 END), 0) AS monthly_revenue,
            COALESCE(SUM(CASE WHEN created_at >= DATE_SUB(NOW(), INTERVAL 30 DAY) THEN 1 ELSE 0 END), 0) AS monthly_sales
          FROM sh_dealership_sales
          WHERE dealership_id = ?]],
        { dealershipId }
    ) or {
        daily_revenue = 0, daily_sales = 0,
        weekly_revenue = 0, weekly_sales = 0,
        monthly_revenue = 0, monthly_sales = 0
    }

    local dailyChart = MySQL.query.await(
        [[SELECT
            DATE_FORMAT(created_at, '%m-%d') AS day_label,
            COUNT(*) AS sales_count,
            COALESCE(SUM(price), 0) AS revenue
          FROM sh_dealership_sales
          WHERE dealership_id = ? AND created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY)
          GROUP BY DATE(created_at), DATE_FORMAT(created_at, '%m-%d')
          ORDER BY DATE(created_at) ASC]],
        { dealershipId }
    ) or {}

    return {
        overview = overview,
        deliveries = deliverySummary,
        topVehicles = topVehicles,
        leaderboard = leaderboard,
        periods = periods,
        dailyChart = dailyChart
    }
end
