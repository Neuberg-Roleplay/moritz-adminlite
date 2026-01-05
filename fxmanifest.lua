fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'moritz-adminlite'
author 'Moritz & Zen'
description 'ESX Legacy minimal admin tools: blips, outfits(groups), noclip(4 speeds), ghostmode. ESX group permission.'
version '2.1.0'

shared_scripts {
    'config.lua',
}

client_scripts {
    'client.lua',
}

server_scripts {
    'server.lua',
}

dependencies {
    'es_extended'
}
