require "AABWOTime"
require "BWOWeek"

-- Sounds of the world, from the solo mod: music in shops and restaurants while there is power,
-- and the hum of the fallout. Every client plays its own.
BWOAmbience = BWOAmbience or {}

BWOAmbience.places = {
    {sound = "ZSBuildingGigamart", length = 110000, at = {{13458, 3043}, {6505, 5345}, {12024, 6856}}},
    {sound = "ZSBuildingPharmabug", length = 42000, at = {{6472, 5266}, {13235, 1284}, {13120, 2126}, {11932, 6804}}},
    {sound = "ZSBuildingZippee", length = 62000, at = {{12228, 3029}, {12998, 3115}, {13065, 1923}, {12660, 1366}, {13523, 1670}, {12520, 1482}, {12646, 2290}, {10604, 9612}, {8088, 11560}, {13656, 5764}, {11660, 7067}}},
    {sound = "ZSBuildingRestaurant", length = 73700, at = {{10619, 10527}, {10605, 10112}, {10647, 9927}, {10615, 9646}, {10616, 9565}, {10620, 9513}, {12078, 7076}, {11976, 6812}, {11930, 6917}, {11663, 7085}, {6395, 5303}, {6189, 5338}, {6121, 5303}, {5422, 5914}, {7232, 8202}, {10103, 12749}, {8076, 11455}, {8072, 11344}}},
}

local RANGE = 45
local playing = {}
local fallout = {volume = 0}

local function stop(key)
    if playing[key] then
        playing[key].emitter:stopSound(playing[key].id)
        playing[key] = nil
    end
end

local function places(player)
    local general = BWOGMD.Get().general
    local on = general and general.gameStarted and getWorld():isHydroPowerOn() and (general.wa or 0) < 133
    for _, place in ipairs(BWOAmbience.places) do
        for _, at in ipairs(place.at) do
            local key = at[1] .. "-" .. at[2]
            local near = on and BanditUtils.DistTo(player:getX(), player:getY(), at[1], at[2]) < RANGE and getCell():getGridSquare(at[1], at[2], 0)
            if not near then
                stop(key)
            elseif not playing[key] or getTimestampMs() - playing[key].since > place.length then
                stop(key)
                local emitter = getWorld():getFreeEmitter(at[1], at[2], 0)
                local id = BWOLayer.SoundHere(emitter, place.sound)
                emitter:setVolumeAll(0.2)
                playing[key] = {emitter = emitter, id = id, since = getTimestampMs()}
            end
        end
    end
end

local sides = {{name = "BWOAmbientRadiationLeft", dx = -10, dy = 10}, {name = "BWOAmbientRadiationRight", dx = 10, dy = -10}}

local function radiation(player)
    local general = BWOGMD.Get().general
    local wa = general and general.wa or 0
    local on = BWOAmbience.test or general and general.nuked and wa >= BWOWeek.FALLOUT and wa < BWOWeek.FALLOUT_END
        and player:getZ() >= 0 and BWOWeek.InNuke(player:getX(), player:getY())
    fallout.volume = math.max(0, math.min(1, fallout.volume + (on and 0.02 or -0.02)))
    for _, side in ipairs(sides) do
        if fallout.volume == 0 then
            if side.emitter then
                side.emitter:stopAll()
                side.emitter = nil
            end
        else
            local x, y, z = player:getX() + side.dx, player:getY() + side.dy, player:getZ()
            side.emitter = side.emitter or getWorld():getFreeEmitter(x, y, z)
            side.emitter:setPos(x, y, z)
            if not side.emitter:isPlaying(side.name) then side.emitter:playAmbientSound(side.name) end
            side.emitter:setVolumeAll(fallout.volume)
            side.emitter:tick()
        end
    end
end

-- for the developer menu
BWOAmbience.Enable = function() BWOAmbience.test = true end
BWOAmbience.Disable = function() BWOAmbience.test = nil end

local tick = 0
local function onPlayerUpdate(player)
    if not player:isLocalPlayer() then return end
    tick = tick + 1
    if tick % 8 == 0 then radiation(player) end
    if tick % 60 == 0 then places(player) end
end
Events.OnPlayerUpdate.Add(BWOTime.Wrap("ambience", onPlayerUpdate))
