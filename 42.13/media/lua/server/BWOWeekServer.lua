require "BWOGMD"
require "BWOAreas"
require "BWOUtils"
require "BWOWeek"
require "BWOStreets"
require "BWOInhabitants"
require "BWOEmergency"
require "BWOFollowers"
require "BWOSurvivors"
require "BWOClimateWeek"
require "BWOTrafficServer"
require "BWOShopDoors"

-- Server side of the full week: population, outbreak and nuke damage over time.
BWOWeekServer = BWOWeekServer or {}

-- hours since the scenario start; 0 while everybody is still in the waiting room
BWOWeekServer.WorldAge = function()
    return math.floor(BWOUtils.GetWorldAge())
end

-- hour and minute of the scenario
BWOWeekServer.Now = function()
    return BWOWeekServer.WorldAge(), getGameTime():getMinutes()
end

local function started()
    local gmd = BWOGMD.Get()
    return gmd.general and gmd.general.gameStarted
end

-- removes vanilla zombies above the limit for the current hour
BWOWeekServer.LimitZombies = function()
    local max = 0
    if started() then max = BWOWeek.ZombieMax(BWOWeekServer.WorldAge()) end
    if not max then return 0 end

    local queue = GetBanditModData().Queue or {}
    local list = getCell():getZombieList()
    local cnt, removed, bodies = 0, 0, {}
    for i = list:size() - 1, 0, -1 do
        local zombie = list:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        if not BWOLayer.UidOf(zombie) and not (cluster and cluster[id]) and not queue[id] and zombie:isAlive() and not zombie:isReanimatedPlayer() then
            cnt = cnt + 1
            if cnt > max then
                table.insert(bodies, zombie:getOnlineID())
                zombie:removeFromWorld()
                zombie:removeFromSquare()
                removed = removed + 1
            end
        end
    end
    -- else the players keep seeing them for a few seconds, and the NPCs shoot at them
    if removed > 0 then sendServerCommand("BWOGone", "Bodies", {ids = bodies}) end
    return removed
end

-- the outbreak: a civilian falls dead and gets up again as a zombie. A-Life raises everybody who was
-- infected when they died; remoteKill also tells the player's game that moves this body
local function infect(zombie)
    local L = ProjectALife
    zombie:getModData().ProjectALifeTurnAtHours = L.ShellSimulation.worldHours()
    L.ShellSimulation.setHealth(zombie, 0)
    L.AIFence.remoteKill(zombie, zombie, "bwo_outbreak")
    return true
end

BWOWeekServer.TurnCivilians = function(wa)
    local chance = BWOWeek.TurnChance(wa)
    if chance <= 0 then return 0 end
    local turned = 0
    for _, p in ipairs(BWOLayer.People()) do
        local brain = p.brain
        local program = brain.program and brain.program.name
        -- followers are safe, also the ones told to wait
        if p.zombie and program and BWOWeek.CivilianPrograms[program] and not brain.masterName and not brain.cured and (brain.infection or 0) < 100 and ZombRandFloat(0, 100) < chance then
            local ok, done = pcall(infect, p.zombie)
            if not ok then print("[BWO][ERR] turning: " .. tostring(done)) end
            if ok then brain.infection = 100; turned = turned + 1 end
        end
    end
    return turned
end

-- event groups leave after a while, but never while a player can see them; residents stay
-- hours each program lives for
BWOWeekServer.lifetime = {Party = 4, Entertainer = 8, Protester = 8, Patrol = 10, Police = 12, RiotPolice = 8, Shahid = 3, Bandit = 12, Walker = 12, Runner = 12, Postal = 12, Gardener = 12, Janitor = 12, Vandal = 12, Inhabitant = 24, Active = 12, Medic = 3, Fireman = 3, Survivor = 24}

BWOWeekServer.Cleanup = function()
    local now = getGameTime():getWorldAgeHours()
    local loaded = {}
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        loaded[BanditUtils.GetZombieID(zombie)] = zombie
    end

    local players = BWOUtils.GetAllPlayers()
    local removed = 0
    for c = 0, BanditClusterCount - 1 do
        local old = {}
        for id, brain in pairs(BanditClusters[c]) do
            local hours = brain.program and BWOWeekServer.lifetime[brain.program.name]
            if hours and not brain.permanent and not brain.cured and brain.born and now - brain.born > hours then
                local zombie = loaded[id]
                local at = zombie and {x = zombie:getX(), y = zombie:getY()} or brain.lastSeen or brain.bornCoords
                local seen = false
                for i = 1, #players do
                    if at and BanditUtils.DistTo(at.x, at.y, players[i]:getX(), players[i]:getY()) < 45 then seen = true end
                end
                if not seen then table.insert(old, id) end
            end
        end
        for _, id in ipairs(old) do
            BanditClusters[c][id] = nil
            removed = removed + 1
        end
        if #old > 0 then TransmitBanditClusterExpicit(c) end
    end
    return removed
end

-- nuke damage, spread over many ticks: a full blast is over 150,000 squares
local burns = {}

BWOWeekServer.BurnArea = function(x, y, r)
    for _, b in ipairs(burns) do
        if BWOUtils.IsInCircle(x, y, b.x, b.y, r / 2) then return end
    end
    -- a place burns once: what the players repair or build there afterwards stays
    local gmd = BWOGMD.GetServer()
    gmd.burnt = gmd.burnt or {}
    local before = {}
    for _, b in ipairs(gmd.burnt) do
        if BWOUtils.IsInCircle(x, y, b.x, b.y, r + b.r) then table.insert(before, {x = b.x, y = b.y, r = b.r}) end
    end
    table.insert(gmd.burnt, {x = x, y = y, r = r})
    table.insert(burns, {x = x, y = y, r = r, row = -r, before = before})
end

-- parts of the bombed cities that were not loaded when the bombs fell burn when somebody gets there
local function burnNew()
    if not BWOGMD.Get().general.nuked or #burns > 0 then return end
    for _, player in ipairs(BWOUtils.GetAllPlayers()) do
        local x, y = math.floor(player:getX()), math.floor(player:getY())
        if BWOWeek.InNuke(x, y) then
            local known = false
            for _, b in ipairs(BWOGMD.GetServer().burnt or {}) do
                if BWOUtils.IsInCircle(x, y, b.x, b.y, 45) then known = true; break end
            end
            if not known then BWOWeekServer.BurnArea(x, y, 80); return end
        end
    end
end

-- the first name that fits counts, so the special ones come first
local WRECKS = {{"NormalCarPolice", "NormalCarBurntPolice"}, {"CarLights", "NormalCarBurntPolice"}, {"Taxi", "TaxiBurnt"}, {"CarLuxury", "LuxuryCarBurnt"},
    {"LuxuryCar", "LuxuryCarBurnt"}, {"CarNormal", "CarNormalBurnt"}, {"CarStationWagon", "CarNormalBurnt"}, {"ModernCar", "ModernCar02Burnt"},
    {"SmallCar02", "SmallCar02Burnt"}, {"CarSmall02", "SmallCar02Burnt"}, {"SmallCar", "SmallCarBurnt"}, {"CarSmall", "SmallCarBurnt"},
    {"SportsCar", "SportsCarBurnt"}, {"OffRoad", "OffRoadBurnt"}, {"SUV", "SUVBurnt"}, {"PickUpVanLights", "PickUpVanLightsBurnt"},
    {"PickUpVan", "PickUpVanBurnt"}, {"PickUpTruck", "PickupBurnt"}, {"VanAmbulance", "AmbulanceBurnt"}, {"VanRadio", "VanRadioBurnt"},
    {"VanSeats", "VanSeatsBurnt"}, {"Van", "VanBurnt"}}

-- cars that stood in the blast are burnt out; the ones with somebody in them are left alone
BWOWeekServer.BurnCars = function(x, y, r)
    local found, list = {}, {}
    for sx = x - r, x + r, 2 do
        for sy = y - r, y + r, 2 do
            local square = getCell():getGridSquare(sx, sy, 0)
            local vehicle = square and square:getVehicleContainer()
            if vehicle then list[vehicle] = true end
        end
    end
    for vehicle in pairs(list) do
        local name = vehicle:getScriptName() or ""
        if not string.find(name, "Burnt", 1, true) and BWOUtils.IsInCircle(vehicle:getX(), vehicle:getY(), x, y, r) then
            local empty = true
            for seat = 0, vehicle:getMaxPassengers() - 1 do
                if vehicle:getCharacter(seat) then empty = false end
            end
            for _, wreck in ipairs(WRECKS) do
                if empty and string.find(name, wreck[1], 1, true) then table.insert(found, {vehicle, "Base." .. wreck[2]}); break end
            end
        end
    end
    local burnt = 0
    for _, f in ipairs(found) do
        local vehicle, square = f[1], f[1]:getSquare()
        if square then
            local ax, ay, az = vehicle:getAngleX(), vehicle:getAngleY(), vehicle:getAngleZ()
            vehicle:permanentlyRemove()
            local wreck = addVehicleDebug(f[2], IsoDirections.S, nil, square)
            if wreck then
                wreck:setAngles(ax, ay, az)
                burnt = burnt + 1
            end
        end
    end
    print("[BWO] " .. burnt .. " cars burnt out")
    return burnt
end

local function litter(square)
    if ZombRand(40) > 0 or not square:isOutside() or not square:isFree(false) then return end
    local object = IsoObject.new(square, ZombRand(3) == 0 and "floors_burnt_01_1" or "trash_01_" .. ZombRand(54), "")
    square:AddSpecialObject(object)
    object:transmitCompleteItemToClients()
end

local function processBurns()
    local burn = burns[1]
    if not burn then return end
    local cell = getCell()
    local y = burn.y + burn.row
    for x = burn.x - burn.r, burn.x + burn.r do
        local fresh = BWOUtils.IsInCircle(x, y, burn.x, burn.y, burn.r)
        for _, b in ipairs(fresh and burn.before or {}) do
            if BWOUtils.IsInCircle(x, y, b.x, b.y, b.r) then fresh = false; break end
        end
        if fresh then
            for z = 0, 7 do
                local square = cell:getGridSquare(x, y, z)
                if square then
                    pcall(square.BurnWalls, square, false, true)       -- the game can fail on one tile: go on with the others
                    if z == 0 then litter(square) end
                end
            end
        end
    end
    burn.row = burn.row + 1
    if burn.row > burn.r then
        table.remove(burns, 1)
        local ok, err = pcall(BWOWeekServer.BurnCars, burn.x, burn.y, burn.r)
        if not ok then print("[BWO][ERR] burnt cars: " .. tostring(err)) end
    end
end

local function setVar(name, value)
    getSandboxOptions():set(name, value)
    SandboxVars[name] = value
end

-- on a dedicated server OnGameStart never fires, so residents had no homes or jobs
local function onServerStarted()
    BWOAreas.ExtendData()
    for name, value in pairs({Alarm = 1, VehicleStoryChance = 1, ZoneStoryChance = 1, SurvivorHouseChance = 1,
                              MaximumLootedBuildingRooms = 0, MaximumRatIndex = 0, RuralLooted = 0, Helicopter = 1, MetaEvent = 1}) do
        local ok = pcall(setVar, name, value)
        if not ok then print("[BWO][WARN] sandbox option not available: " .. name) end
    end
    local power = BWOGMD.Get().general.power
    BWOWeek.ApplyPower(power == nil or power)
    print("[BWO] week server ready, hour " .. BWOWeekServer.WorldAge())
end

-- called by the scenario every game minute
-- the engine sends its own raiders on a timer; keep them out until the week is over
BWOWeekServer.HoldRaiders = function()
    for _, clan in pairs(BanditCustom.ClanGetAll() or {}) do
        local spawn = clan.spawn
        if spawn and spawn.dayStart and spawn.spawnChance then
            spawn.dayStart = math.max(tonumber(spawn.dayStart) or 0, 8)
            spawn.spawnChance = math.min(tonumber(spawn.spawnChance) or 0, 7)
        end
    end
end

BWOWeekServer.Minute = function()
    BWOWeekServer.HoldRaiders()
    if not started() then return end
    local wa = BWOWeekServer.WorldAge()
    local general = BWOGMD.Get().general
    if general.wa ~= wa then
        general.wa = wa
        if general.nuked and wa >= BWOWeek.FALLOUT and general.power ~= false then
            general.power = false
            BWOWeek.ApplyPower(false)
        end
        BWOGMD.Transmit()
        print("[BWO] hour " .. wa .. ", zombie limit " .. tostring(BWOWeek.ZombieMax(wa)))
    end
    BWOWeekServer.TurnCivilians(wa)
    BWOCrowd.Minute()
    BWOPlaceEvents.Process()
    BWOStreets.Update(wa)
    BWOInhabitants.Update(wa)
    burnNew()
    BWOEmergency.Minute()
    BWOSurvivors.Update(wa)
    BWOStoryServer.Minute()
    if getGameTime():getMinutes() % 10 == 0 then BWOWeekServer.Cleanup() end
end

local function onTick(ticks)
    if not isServer() then return end
    processBurns()
    BWOWeekServer.LimitZombies()       -- every tick: most are gone before anybody has seen them
end

Events.OnServerStarted.Remove(onServerStarted)
Events.OnServerStarted.Add(onServerStarted)
Events.OnTick.Remove(onTick)
Events.OnTick.Add(BWOTime.Wrap("week", onTick))
