require "BWOGMD"
require "BWOUtils"

-- One-off events tied to a place (road blocks, guards, protest crowds). They wait
-- in server mod data and fire the first time any player comes near.
BWOPlaceEvents = BWOPlaceEvents or {}

local RANGE = 70

-- somebody already stands there: they come once that player has walked off
local function close(player, event) return BanditUtils.DistTo(player:getX(), player:getY(), event.x, event.y) < 25 end

local function guards(cid, size, extra)
    return function(player, event)
        local args = {cid = cid, size = event.intensity or size, program = "ArmyGuard", x = event.x, y = event.y, z = event.z, natural = close(player, event)}
        for k, v in pairs(extra or {}) do args[k] = v end
        BanditServer.Spawner.Clan(player, args)
    end
end

local cars = {"Base.CarNormal", "Base.CarStationWagon", "Base.SmallCar", "Base.PickUpTruck", "Base.PickUpVan", "Base.VanSeats", "Base.SUV", "Base.ModernCar"}

local function spawnCar(event, condition)
    local square = getCell():getGridSquare(event.x, event.y, 0)
    if not square or square:getVehicleContainer() then return end
    local vehicle = addVehicleDebug(BanditUtils.Choice(cars), IsoDirections[event.dir or "S"], nil, square)
    if vehicle then
        vehicle:repair()
        vehicle:setGeneralPartCondition(condition, 80)
    end
end

BWOPlaceEvents.phases = {
    ArmyGuards = guards(Bandit.clanMap.ArmyGreen, 3, {hostile = false, hostileP = false}),
    GunshopGuard = guards(Bandit.clanMap.Veteran, 1, {hostile = false, hostileP = false}),
    PolishHooligans = guards(Bandit.clanMap.Polish, 4, {voice = 101, hostile = false, hostileP = false}),
    BaseDefenders = guards(Bandit.clanMap.SecretLab, 4),
    AbandonedVehicle = function(player, event) spawnCar(event, 0.7) end,
    CarMechanic = function(player, event) spawnCar(event, 0.4) end,
    Protest = function(player, event)
        if (BWOGMD.Get().general.wa or 0) >= BWOWeek.OUTBREAK then return end      -- nobody came by in time
        BanditServer.Spawner.Clan(player, {cid = Bandit.clanMap.Walker, size = 14, program = "Protester", x = event.x, y = event.y, z = 0, hostile = false, hostileP = false, natural = close(player, event)})
    end,
}

BWOPlaceEvents.Add = function(event)
    local data = BWOGMD.GetServer()
    data.placeEvents = data.placeEvents or {}
    table.insert(data.placeEvents, event)
end

BWOPlaceEvents.Setup = function()
    BWOGMD.GetServer().placeEvents = {}
    local function add(phase, list, extra)
        for _, p in ipairs(list) do
            local event = {phase = phase, x = p[1], y = p[2], z = p[3] or 0, intensity = p[4]}
            for k, v in pairs(extra or {}) do event[k] = v end
            BWOPlaceEvents.Add(event)
        end
    end
    local function jam(x, y, step, count, dir)
        for i = 0, count do BWOPlaceEvents.Add({phase = "AbandonedVehicle", x = x, y = y + i * step, z = 0, dir = dir}) end
    end

    add("ArmyGuards", {{10592, 10675}, {10790, 10706}, {11091, 9317}, {10962, 8932}, {10591, 9152}, {10579, 9736}, -- muldraugh
        {10361, 12419}, {10363, 12397}, {11405, 8764}, {11643, 8694}, -- march ridge, dixie
        {11753, 7182}, {11708, 7147}, {11094, 6900}, {12165, 7182}, {12166, 6899}}) -- west point
    jam(10587, 10660, -6, 14, "S")
    jam(10597, 10685, 6, 3, "N")
    jam(10587, 9140, -6, 4, "S")
    jam(10597, 9153, 6, 10, "N")
    add("GunshopGuard", {{12085, 6785}, {12088, 6782}})
    add("PolishHooligans", {{10670, 9995}, {10995, 9644}, {11412, 6785}, {2595, 10911}, {13063, 1646}, {6521, 5344}, {13511, 1286}})
    add("CarMechanic", {{5467, 9652}, {5467, 9661}, {10610, 9405}, {10610, 9410}, {5430, 5960}, {5430, 5964}}, {dir = "E"})
    add("CarMechanic", {{10179, 10936}, {10179, 10945}, {8151, 11322}, {8151, 11331}, {12274, 6927}, {12274, 6934}}, {dir = "W"})
    add("CarMechanic", {{11897, 6809}}, {dir = "N"})
    add("BaseDefenders", {{5572, 12489, 0, 2}, {5582, 12486, 0, 3}, {5582, 12480, 0, 3}, {5586, 12483, 0, 2}, {5573, 12484, 0, 1},
        {5609, 12483, 0, 4}, {5833, 12490, 0, 2}, {5831, 12484, 0, 4}, {5530, 12489, 0, 5}, {5543, 12466, -4, 1}, {5542, 12475, -13, 5},
        {5572, 12493, -13, 2}, {5545, 12481, -15, 3}, {5557, 12447, -16, 3}, {5562, 12446, -16, 6}})
end

-- called every game minute; fires at most a few per call to avoid spikes
BWOPlaceEvents.Process = function()
    local list = BWOGMD.GetServer().placeEvents
    if not list then return end
    local fired = 0
    for i = #list, 1, -1 do
        local event = list[i]
        local player = BWOUtils.GetClosestPlayer(event.x, event.y)
        if player and BanditUtils.DistToManhattan(player:getX(), player:getY(), event.x, event.y) < RANGE
                and getCell():getGridSquare(event.x, event.y, event.z) then
            table.remove(list, i)
            local ok, err = pcall(BWOPlaceEvents.phases[event.phase], player, event)
            if not ok then print("[BWO][ERR] place event " .. tostring(event.phase) .. ": " .. tostring(err)) end
            fired = fired + 1
            if fired >= 3 then return end
        end
    end
end
