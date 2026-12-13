# sh_dealership — Advanced FiveM Dealership & Physical Stock Transport System

A complete, production-ready FiveM dealership management and business simulation resource for **ESX Legacy** and **Qbox (QBX)**.

---

## Dependencies

- **Framework**: `qbx_core` (Qbox) **or** `es_extended` (ESX Legacy)
- **Required**:
  - `ox_lib`
  - `oxmysql`
- **Optional**:
  - `ox_target` (automatically used when `Config.UseTarget = true` and `ox_target` is started; otherwise falls back to `ox_lib` TextUI + `E` interaction)
  - `qbx_vehiclekeys` / `qb-vehiclekeys` (for automatic key distribution on test drives, transporters, and purchased vehicles)

---

## Installation

1. **Import the SQL schema**:
   Run `sql/install.sql` against your FiveM server's MySQL/MariaDB database.
2. **Place the resource**:
   Ensure the folder `sh_dealership` is inside your `resources` directory.
3. **Configure `server.cfg`**:
   Ensure `ox_lib` and `oxmysql` start before `sh_dealership`:
   ```cfg
   ensure oxmysql
   ensure ox_lib
   ensure sh_dealership
   ```
4. **Configure Jobs**:
   Make sure the dealership jobs defined in `Config.Dealerships` (default: `cardealer` and `luxurydealer`) exist in your framework's jobs configuration (`qbx_core/shared/jobs.lua` or ESX `jobs` / `job_grades` tables) with grades `0` through `4`.

---

## Configuration Guide (`config.lua`)

- **`Config.Framework`**: `'auto'`, `'esx'`, or `'qbox'`.
- **`Config.Vehicles`**: Adding a new vehicle requires editing **only** `Config.Vehicles`:
  ```lua
  { spawncode = 'adder', label = 'Truffade Adder', price = 1000000, category = 'Super' }
  ```
- **`Config.Dealerships`**: Add or customize independent dealerships. Each has its own `job`, `bossGrade`, `blip`, `npc`, `showroom`, `mdt`, `testDrive`, `stockLoading`, `stockPickup`, `delivery` (cinematic), and `defaultStock`.
- **`Config.Transport`**: Configure `MaxVehiclesPerOrder` (default `4`), `TruckModel` (`hauler`), `TrailerModel` (`tr4`), `DeductStockCost`, and `TrailerSlots` attachment offsets.
- **`Config.Commission`**: Enable/disable sales commission (`Enabled`, `Percentage`, `PayoutTo`, `DeductFromBusiness`).
- **`Config.Cinematic`**: Configure `Enabled`, `Duration`, `AllowSkip`, `RolloutSpeed`, and `FadeTime`.

---

## Commands

| Command | Description | Permission Required |
|---|---|---|
| `/dealermdt` | Opens the personalized Dealer MDT | Any dealership employee |
| `/addcarpreview [spawncode]` | Spawns a vehicle preview at your exact `vector4` | `managePreviews` |
| `/editcarpreview [spawncode]` | Repositions an existing vehicle preview to your current `vector4` | `managePreviews` |
| `/savecarpreview` | Saves the active preview position persistently to SQL | `managePreviews` |
| `/removecarpreview [spawncode]` | Removes a saved preview position from SQL | `managePreviews` |

---

## Permissions Guide

Permissions are configured per job grade in `Config.DefaultPermissions` (or per dealership via `dealer.permissions`):

- **Grade 0 (Trainee)**: `viewShowroom`, `testDrive`, `deliverStock`, `viewFinance`
- **Grade 1 (Employee)**: + `requestStock`, `sellVehicle`
- **Grade 2 (Supervisor)**: + `managePreviews`, `manageEmployees`
- **Grade 3 (Manager)**: + `viewAnalytics`
- **Grade 4 (Owner / `bossGrade`)**: Full access including `manageFinance` (Deposit / Withdraw business funds)

All privileged actions are validated server-side via `Employees.Validate(src, permission)`.

---

## Testing Checklist

- [ ] Import `sql/install.sql` and verify all 12 `sh_dealership_*` tables are created.
- [ ] Start server and verify `sh_dealerships` and `sh_dealership_accounts` auto-seed from `Config.Dealerships`.
- [ ] Interact with Showroom NPC / zone: verify 3D vehicle preview, smooth rotation, specs, color swatches, and stock status badges (`Available`, `Out of Stock`, `Reserved`).
- [ ] Start a Test Drive: verify routing bucket isolation, 60s HUD countdown, exit-vehicle termination, and return to dealership.
- [ ] Run `/addcarpreview`, `/savecarpreview`, `/editcarpreview`, `/removecarpreview` as an authorized employee and verify persistence after resource restart.
- [ ] Open `/dealermdt` > **Stock**: order up to 4 vehicles, drive spawned `hauler` + `tr4` trailer to pickup yard, load each vehicle onto trailer, return to unload zone, press `E`, and confirm inventory increments.
- [ ] Open `/dealermdt` > **Give Car**: select nearby customer, in-stock vehicle, and color; send invoice.
- [ ] Customer receives **CAR PURCHASE** invoice: select `BANK` or `CASH`, verify signature, click `ACCEPT & PAY`.
- [ ] Verify atomic SQL updates: customer funds deducted, business balance increased, stock decremented, owned vehicle inserted (`player_vehicles` / `owned_vehicles`), commission paid, and **Cinematic Vehicle Delivery** plays using the actual purchased vehicle.
- [ ] Test **Finance** (owner deposit & withdrawal with required reason), **Sales History**, **Deliveries**, **My Profile**, **Employees**, and **Analytics** tabs.
