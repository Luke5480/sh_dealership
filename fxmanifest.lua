fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'sh_dealership'
author 'Shadow Development'
description 'Complete Advanced FiveM Dealership Management & Physical Stock Transport System (ESX Legacy + Qbox)'
version '1.0.0'

dependencies {
    'ox_lib',
    'oxmysql'
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/utils.lua',
    'shared/framework.lua'
}

client_scripts {
    'client/main.lua',
    'client/showroom.lua',
    'client/preview.lua',
    'client/testdrive.lua',
    'client/transport.lua',
    'client/sales.lua',
    'client/mdt.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/framework.lua',
    'server/database.lua',
    'server/employees.lua',
    'server/finance.lua',
    'server/stock.lua',
    'server/transport.lua',
    'server/sales.lua',
    'server/testdrive.lua',
    'server/statistics.lua',
    'server/callbacks.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js'
}
