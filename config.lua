Config = {}

-- Framework selection: 'auto', 'esx', or 'qbox'
Config.Framework = 'auto'

-- Use ox_target when available; falls back to ox_lib TextUI + E key
Config.UseTarget = true

-- Enable debug logging
Config.Debug = false

-- Currency formatting
Config.Currency = {
    Symbol = '$',
    Format = 'prefix', -- 'prefix' ($100,000) or 'suffix' (100,000$)
    Locale = 'en-US'
}

-- Test Drive Configuration
Config.TestDrive = {
    Enabled = true,
    Duration = 60, -- seconds
    BaseRoutingBucket = 5000, -- Each player gets BaseRoutingBucket + source
    ReturnToDealership = true
}

-- Physical Stock Transportation Configuration
Config.Transport = {
    MaxVehiclesPerOrder = 4,
    TruckModel = 'hauler',
    TrailerModel = 'tr2', -- Empty multi-car carrier trailer (tr4 has baked-in cars)
    AbandonTimeout = 1800, -- 30 minutes before inactive delivery is marked failed
    UnloadInteractKey = 38, -- E
    DeductStockCost = false, -- Set true to charge business account wholesale cost on delivery
    StockCostMultiplier = 0.65, -- Wholesale cost = retail price * 0.65
    TrailerSlots = {
        vector3(0.0, 4.2, 0.85),
        vector3(0.0, -0.4, 0.85),
        vector3(0.0, -4.8, 0.85),
        vector3(0.0, 2.0, 2.75)
    }
}

-- Cinematic Vehicle Delivery Configuration
Config.Cinematic = {
    Enabled = true,
    Duration = 8500, -- milliseconds
    AllowSkip = true,
    RolloutSpeed = 4.5, -- m/s
    FadeTime = 500
}

-- Sales Commission Configuration
Config.Commission = {
    Enabled = true,
    Percentage = 5, -- 5% of vehicle price
    PayoutTo = 'bank', -- 'bank' or 'cash'
    DeductFromBusiness = true -- Deduct commission from dealership business account
}

-- Vehicle Ownership Database Integration
Config.VehicleOwnership = {
    Table = 'auto', -- 'auto' ('player_vehicles' for Qbox, 'owned_vehicles' for ESX), or custom table name
    DefaultGarage = 'pillboxgarage',
    StoredState = 1
}

-- Rate limiting & Security
Config.Security = {
    CallbackCooldownMs = 500,
    MaxMdtDistance = 45.0, -- Max distance from dealership showroom to use /dealermdt
    MaxSaleDistance = 15.0, -- Max distance between employee and customer
    MaxUnloadDistance = 25.0, -- Max distance from unload zone
    MaxPickupDistance = 30.0, -- Max distance from pickup zone
    AllowReservations = true,
    ReservationMinutes = 15
}

-- Configurable Vehicle Colours
Config.Colors = {
    { id = 'black',  label = 'Black',  hex = '#141414', primary = 0,   secondary = 0,   rgb = { 20, 20, 20 } },
    { id = 'white',  label = 'White',  hex = '#F4F4F5', primary = 111, secondary = 111, rgb = { 244, 244, 245 } },
    { id = 'red',    label = 'Red',    hex = '#DC2626', primary = 27,  secondary = 27,  rgb = { 220, 38, 38 } },
    { id = 'blue',   label = 'Blue',   hex = '#2563EB', primary = 64,  secondary = 64,  rgb = { 37, 99, 235 } },
    { id = 'green',  label = 'Green',  hex = '#16A34A', primary = 53,  secondary = 53,  rgb = { 22, 163, 74 } },
    { id = 'yellow', label = 'Yellow', hex = '#EAB308', primary = 88,  secondary = 88,  rgb = { 234, 179, 8 } },
    { id = 'silver', label = 'Silver', hex = '#CBD5E1', primary = 4,   secondary = 4,   rgb = { 203, 213, 225 } },
    { id = 'grey',   label = 'Grey',   hex = '#475569', primary = 10,  secondary = 10,  rgb = { 71, 85, 105 } },
    { id = 'orange', label = 'Orange', hex = '#EA580C', primary = 38,  secondary = 38,  rgb = { 234, 88, 12 } }
}

-- Vehicle Categories
Config.Categories = {
    'Super',
    'Sports',
    'Sports Classics',
    'Muscle',
    'Sedans',
    'SUVs',
    'Coupes',
    'Motorcycles',
    'Off-Road',
    'Compacts'
}

-- Default Grade Permissions (can be overridden per dealership)
-- Grades: 0 = Trainee, 1 = Employee, 2 = Supervisor, 3 = Manager, 4 = Owner
Config.DefaultPermissions = {
    [0] = {
        viewShowroom = true,
        testDrive = true,
        requestStock = false,
        deliverStock = true,
        sellVehicle = false,
        managePreviews = false,
        viewFinance = true,
        manageFinance = false,
        manageEmployees = false,
        viewAnalytics = false
    },
    [1] = {
        viewShowroom = true,
        testDrive = true,
        requestStock = true,
        deliverStock = true,
        sellVehicle = true,
        managePreviews = false,
        viewFinance = true,
        manageFinance = false,
        manageEmployees = false,
        viewAnalytics = false
    },
    [2] = {
        viewShowroom = true,
        testDrive = true,
        requestStock = true,
        deliverStock = true,
        sellVehicle = true,
        managePreviews = false,
        viewFinance = true,
        manageFinance = false,
        manageEmployees = true,
        viewAnalytics = false
    },
    [3] = {
        viewShowroom = true,
        testDrive = true,
        requestStock = true,
        deliverStock = true,
        sellVehicle = true,
        managePreviews = false,
        viewFinance = true,
        manageFinance = false,
        manageEmployees = true,
        viewAnalytics = true
    },
    [4] = {
        viewShowroom = true,
        testDrive = true,
        requestStock = true,
        deliverStock = true,
        sellVehicle = true,
        managePreviews = true,
        viewFinance = true,
        manageFinance = true,
        manageEmployees = true,
        viewAnalytics = true
    }
}

-- Vehicles Configuration: Adding a new vehicle only requires adding an entry here.
Config.Vehicles = {
    { spawncode = 'adder',      label = 'Truffade Adder',       price = 1000000, category = 'Super' },
    { spawncode = 't20',        label = 'Progen T20',           price = 1250000, category = 'Super' },
    { spawncode = 'zentorno',   label = 'Pegassi Zentorno',     price = 725000,  category = 'Super' },
    { spawncode = 'osiris',     label = 'Pegassi Osiris',       price = 950000,  category = 'Super' },
    { spawncode = 'infernus',   label = 'Pegassi Infernus',     price = 500000,  category = 'Super' },
    { spawncode = 'turismor',   label = 'Grotti Turismo R',     price = 580000,  category = 'Super' },
    { spawncode = 'sultanrs',   label = 'Karin Sultan RS',      price = 250000,  category = 'Sports' },
    { spawncode = 'elegy',      label = 'Annis Elegy RH8',      price = 145000,  category = 'Sports' },
    { spawncode = 'jester',     label = 'Dinka Jester',         price = 240000,  category = 'Sports' },
    { spawncode = 'comet2',     label = 'Pfister Comet',        price = 185000,  category = 'Sports' },
    { spawncode = 'massacro',   label = 'Dewbauchee Massacro',  price = 275000,  category = 'Sports' },
    { spawncode = 'kuruma',     label = 'Karin Kuruma',         price = 120000,  category = 'Sports' },
    { spawncode = 'stinger',    label = 'Grotti Stinger',       price = 380000,  category = 'Sports Classics' },
    { spawncode = 'monroe',     label = 'Pegassi Monroe',       price = 420000,  category = 'Sports Classics' },
    { spawncode = 'dominator',  label = 'Vapid Dominator',      price = 75000,   category = 'Muscle' },
    { spawncode = 'gauntlet',   label = 'Bravado Gauntlet',     price = 68000,   category = 'Muscle' },
    { spawncode = 'sabregt',    label = 'Declasse Sabre Turbo', price = 55000,   category = 'Muscle' },
    { spawncode = 'tailgater',  label = 'Obey Tailgater',       price = 65000,   category = 'Sedans' },
    { spawncode = 'schafter2',  label = 'Benefactor Schafter',  price = 82000,   category = 'Sedans' },
    { spawncode = 'baller2',    label = 'Gallivanter Baller',   price = 95000,   category = 'SUVs' },
    { spawncode = 'dubsta',     label = 'Benefactor Dubsta',    price = 115000,  category = 'SUVs' },
    { spawncode = 'exemplar',   label = 'Dewbauchee Exemplar',  price = 175000,  category = 'Coupes' },
    { spawncode = 'bati',       label = 'Pegassi Bati 801',     price = 45000,   category = 'Motorcycles' },
    { spawncode = 'hakuchou',   label = 'Shitzu Hakuchou',      price = 82000,   category = 'Motorcycles' },
    { spawncode = 'bifta',      label = 'BF Bifta',             price = 38000,   category = 'Off-Road' },
    { spawncode = 'sandking',   label = 'Vapid Sandking XL',    price = 62000,   category = 'Off-Road' },
    { spawncode = 'blista',     label = 'Dinka Blista',         price = 25000,   category = 'Compacts' }
}

-- Independent Dealerships Configuration
Config.Dealerships = {
    pdm = {
        id = 'pdm',
        label = 'Premium Deluxe Motorsport',
        job = 'police',
        bossGrade = 4,
        maxStockPerVehicle = 15,
        defaultBalance = 50000,
        blip = {
            enabled = true,
            coords = vector3(-56.85, -1096.65, 26.42),
            sprite = 326,
            color = 3,
            scale = 0.85,
            label = 'Premium Deluxe Motorsport'
        },
        npc = {
            enabled = false,
            model = 'cs_siemonyetarian',
            coords = vector4(-56.85, -1096.65, 25.42, 25.0),
            scenario = 'WORLD_HUMAN_CLIPBOARD'
        },
        showroom = {
            interactCoords = vector3(-56.85, -1096.65, 26.42),
            interactRadius = 2.5,
            vehicleSpawn = vector4(-31.9553, -1090.9513, 26.4223, 345.6159),
            cameraCoords = vector4(-27.7387, -1087.3740, 26.5543, 135.1649),
            cameraLookAt = vector4(-31.9553, -1090.9513, 26.8223, 345.6159),
            rotateSpeed = 0.35
        },
        testDrive = {
            spawnCoords = vector4(-47.1782, -1080.4270, 26.7105, 68.9368),
            returnCoords = vector4(-42.7794, -1076.5422, 26.6612, 244.3514)
        },
        stockLoading = {
            truckSpawn = vector4(-16.5365, -1104.8503, 26.6720, 157.4500),
            trailerSpawn = vector4(-52.9400, -1074.4944, 27.0872, 249.9690),
            unloadZone = vector3(-19.5, -1103.5, 26.67),
            unloadRadius = 6.0
        },  
        stockPickup = {
            pickupZone = vector3(154.9317, -1295.0303, 29.0154),
            pickupRadius = 20.0,
            vehicleSpawns = {
                vector4(157.6934, -1299.1560, 29.1855, 126.8170),
                vector4(154.9317, -1295.0303, 29.0154, 127.8660),
                vector4(150.7979, -1317.4667, 28.9686, 53.9957),
                vector4(142.4094, -1301.6097, 29.0802, 127.1164)
            }
        },
        delivery = {
            spawnCoords = vector4(-31.1, -1090.4, 26.42, 340.0),
            stopCoords = vector3(-23.5, -1082.2, 26.67),
            cameraStart = vector3(-18.0, -1088.0, 29.2),
            cameraEnd = vector3(-16.0, -1076.0, 28.5),
            doorHash = -1018697504, -- v_ilev_csr_door_l (optional showroom door)
            doorCoords = vector3(-37.0, -1095.0, 26.42)
        },
        defaultStock = {
            adder = 2,
            sultanrs = 4,
            elegy = 5,
            infernus = 2,
            dominator = 3,
            bati = 4
        }
    },
    luxury = {
        id = 'luxury',
        label = 'Luxury Autos',
        job = 'luxurydealer',
        bossGrade = 4,
        maxStockPerVehicle = 10,
        defaultBalance = 100000,
        blip = {
            enabled = true,
            coords = vector3(-795.8, -220.4, 37.07),
            sprite = 326,
            color = 5,
            scale = 0.85,
            label = 'Luxury Autos'
        },
        npc = {
            enabled = false,
            model = 'a_m_y_business_02',
            coords = vector4(-795.8, -220.4, 36.07, 120.0),
            scenario = 'WORLD_HUMAN_STAND_IMPATIENT'
        },
        showroom = {
            interactCoords = vector3(-795.8, -220.4, 37.07),
            interactRadius = 2.5,
            vehicleSpawn = vector4(-783.5, -223.8, 37.32, 115.0),
            cameraCoords = vector4(-788.2, -220.5, 38.4, 235.0),
            cameraLookAt = vector4(-783.5, -223.8, 37.6, 115.0),
            rotateSpeed = 0.35
        },
        testDrive = {
            spawnCoords = vector4(-773.2, -234.8, 37.15, 205.0),
            returnCoords = vector4(-794.0, -219.5, 37.07, 120.0)
        },
        stockLoading = {
            truckSpawn = vector4(-766.5, -244.0, 37.15, 205.0),
            trailerSpawn = vector4(-761.0, -233.5, 37.15, 205.0),
            unloadZone = vector3(-768.0, -240.0, 37.15),
            unloadRadius = 6.0
        },
        stockPickup = {
            pickupZone = vector3(1204.5, -3116.8, 5.54),
            pickupRadius = 20.0,
            vehicleSpawns = {
                vector4(1196.2, -3110.5, 5.54, 180.0),
                vector4(1201.2, -3110.5, 5.54, 180.0),
                vector4(1206.2, -3110.5, 5.54, 180.0),
                vector4(1211.2, -3110.5, 5.54, 180.0)
            }
        },
        delivery = {
            spawnCoords = vector4(-776.0, -238.0, 37.15, 205.0),
            stopCoords = vector3(-768.5, -252.0, 37.15),
            cameraStart = vector3(-763.0, -242.0, 39.2),
            cameraEnd = vector3(-761.0, -256.0, 38.8),
            doorHash = nil,
            doorCoords = nil
        },
        defaultStock = {
            t20 = 2,
            osiris = 2,
            zentorno = 2,
            turismor = 3
        }
    }
}
