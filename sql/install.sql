-- ============================================================================
-- sh_dealership - Complete SQL Installation Script
-- Compatible with MySQL 8.0+ / MariaDB 10.4+ (oxmysql)
-- ============================================================================

CREATE TABLE IF NOT EXISTS `sh_dealerships` (
    `id` VARCHAR(64) NOT NULL,
    `label` VARCHAR(128) NOT NULL,
    `job` VARCHAR(64) NOT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_dealership_job` (`job`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_accounts` (
    `dealership_id` VARCHAR(64) NOT NULL,
    `balance` BIGINT NOT NULL DEFAULT 0,
    `total_revenue` BIGINT NOT NULL DEFAULT 0,
    `total_deposits` BIGINT NOT NULL DEFAULT 0,
    `total_withdrawals` BIGINT NOT NULL DEFAULT 0,
    `total_stock_spent` BIGINT NOT NULL DEFAULT 0,
    `total_commissions` BIGINT NOT NULL DEFAULT 0,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`dealership_id`),
    CONSTRAINT `fk_accounts_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_inventory` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealership_id` VARCHAR(64) NOT NULL,
    `spawncode` VARCHAR(64) NOT NULL,
    `stock` INT NOT NULL DEFAULT 0,
    `reserved` INT NOT NULL DEFAULT 0,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_inventory_dealer_vehicle` (`dealership_id`, `spawncode`),
    KEY `idx_inventory_dealership` (`dealership_id`),
    CONSTRAINT `fk_inventory_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_previews` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealership_id` VARCHAR(64) NOT NULL,
    `spawncode` VARCHAR(64) NOT NULL,
    `coords_x` DOUBLE NOT NULL,
    `coords_y` DOUBLE NOT NULL,
    `coords_z` DOUBLE NOT NULL,
    `heading` DOUBLE NOT NULL DEFAULT 0.0,
    `updated_by` VARCHAR(128) DEFAULT NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_preview_dealer_vehicle` (`dealership_id`, `spawncode`),
    KEY `idx_previews_dealership` (`dealership_id`),
    CONSTRAINT `fk_previews_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_deliveries` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `delivery_uid` VARCHAR(32) NOT NULL,
    `dealership_id` VARCHAR(64) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `employee_name` VARCHAR(128) NOT NULL,
    `status` ENUM('Pending', 'Collecting', 'Loading', 'In Transit', 'Awaiting Unloading', 'Completed', 'Failed') NOT NULL DEFAULT 'Pending',
    `total_vehicles` INT NOT NULL DEFAULT 0,
    `fail_reason` VARCHAR(255) DEFAULT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    `completed_at` TIMESTAMP NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_delivery_uid` (`delivery_uid`),
    KEY `idx_deliveries_dealership` (`dealership_id`),
    KEY `idx_deliveries_employee` (`employee_identifier`),
    KEY `idx_deliveries_status` (`status`),
    CONSTRAINT `fk_deliveries_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_delivery_vehicles` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `delivery_id` INT UNSIGNED NOT NULL,
    `spawncode` VARCHAR(64) NOT NULL,
    `label` VARCHAR(128) NOT NULL,
    `quantity` INT NOT NULL DEFAULT 1,
    `loaded_count` INT NOT NULL DEFAULT 0,
    `delivered_count` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_delivery_vehicle` (`delivery_id`, `spawncode`),
    CONSTRAINT `fk_dv_delivery` FOREIGN KEY (`delivery_id`) REFERENCES `sh_dealership_deliveries` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_sales` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `sale_uid` VARCHAR(32) NOT NULL,
    `dealership_id` VARCHAR(64) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `employee_name` VARCHAR(128) NOT NULL,
    `customer_identifier` VARCHAR(128) NOT NULL,
    `customer_name` VARCHAR(128) NOT NULL,
    `spawncode` VARCHAR(64) NOT NULL,
    `vehicle_label` VARCHAR(128) NOT NULL,
    `color_name` VARCHAR(64) NOT NULL,
    `color_id` INT NOT NULL DEFAULT 0,
    `plate` VARCHAR(16) NOT NULL,
    `price` BIGINT NOT NULL,
    `commission_amount` BIGINT NOT NULL DEFAULT 0,
    `payment_method` ENUM('bank', 'cash') NOT NULL DEFAULT 'bank',
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_sale_uid` (`sale_uid`),
    KEY `idx_sales_dealership` (`dealership_id`),
    KEY `idx_sales_employee` (`employee_identifier`),
    KEY `idx_sales_customer` (`customer_identifier`),
    KEY `idx_sales_created` (`created_at`),
    CONSTRAINT `fk_sales_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_financial_transactions` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `transaction_uid` VARCHAR(32) NOT NULL,
    `dealership_id` VARCHAR(64) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `employee_name` VARCHAR(128) NOT NULL,
    `tx_type` ENUM('sale_revenue', 'deposit', 'withdrawal', 'stock_purchase', 'commission') NOT NULL,
    `amount` BIGINT NOT NULL,
    `previous_balance` BIGINT NOT NULL,
    `new_balance` BIGINT NOT NULL,
    `reason` VARCHAR(255) NOT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_tx_uid` (`transaction_uid`),
    KEY `idx_ft_dealership` (`dealership_id`),
    KEY `idx_ft_type` (`tx_type`),
    KEY `idx_ft_created` (`created_at`),
    CONSTRAINT `fk_ft_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_employee_stats` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealership_id` VARCHAR(64) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `employee_name` VARCHAR(128) NOT NULL,
    `job_grade` INT NOT NULL DEFAULT 0,
    `total_sales` INT NOT NULL DEFAULT 0,
    `total_revenue` BIGINT NOT NULL DEFAULT 0,
    `total_commission` BIGINT NOT NULL DEFAULT 0,
    `total_deliveries` INT NOT NULL DEFAULT 0,
    `total_stock_delivered` INT NOT NULL DEFAULT 0,
    `last_activity` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_emp_dealer` (`dealership_id`, `employee_identifier`),
    KEY `idx_emp_dealership` (`dealership_id`),
    CONSTRAINT `fk_emp_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_commissions` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `sale_uid` VARCHAR(32) NOT NULL,
    `dealership_id` VARCHAR(64) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `employee_name` VARCHAR(128) NOT NULL,
    `amount` BIGINT NOT NULL,
    `paid_out` TINYINT(1) NOT NULL DEFAULT 1,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_comm_sale` (`sale_uid`),
    KEY `idx_comm_emp` (`employee_identifier`),
    CONSTRAINT `fk_comm_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_activity_logs` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealership_id` VARCHAR(64) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `employee_name` VARCHAR(128) NOT NULL,
    `action` VARCHAR(64) NOT NULL,
    `details` VARCHAR(255) NOT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_act_dealership` (`dealership_id`),
    KEY `idx_act_emp` (`employee_identifier`),
    CONSTRAINT `fk_act_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `sh_dealership_reservations` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `dealership_id` VARCHAR(64) NOT NULL,
    `spawncode` VARCHAR(64) NOT NULL,
    `customer_identifier` VARCHAR(128) NOT NULL,
    `employee_identifier` VARCHAR(128) NOT NULL,
    `expires_at` TIMESTAMP NOT NULL,
    `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    KEY `idx_res_dealer_veh` (`dealership_id`, `spawncode`),
    CONSTRAINT `fk_res_dealership` FOREIGN KEY (`dealership_id`) REFERENCES `sh_dealerships` (`id`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
