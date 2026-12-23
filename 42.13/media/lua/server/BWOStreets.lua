require "BWOUtils"
require "BWOWeek"

-- Pedestrians around every player. The solo mod does this on the client for its one player;
-- here the server does it, so that everybody sees the same people.
BWOStreets = BWOStreets or {}

local PROGRAMS = {Walker = true, Runner = true, Postal = true, Gardener = true, Janitor = true, Vandal = true}
local NEAR, FAR = 70, 85        -- counted within NEAR tiles, removed beyond FAR
local MAX_PER_PLAYER = 50
local MAX_PER_MINUTE = 8

-- how busy the streets are by hour of the day, from the solo mod
local HOURS = {[0] = 0.2, 0.15, 0.1, 0.05, 0.05, 0.35, 0.85, 1.2, 1.2, 1, 1, 0.8, 0.8, 0.8, 0.8, 1, 1.2, 1.2, 1, 1, 1, 0.9, 0.7, 0.4}

local function nominal(wa)
    if wa < 128 then return 46 end
    if wa < 133 then return 55 end
    return 0
end

local function pick()
    local rnd = ZombRand(100)
    local map = Bandit.clanMap
    if ZombRand(100) < BWOWeek.Option("Joggers", 2) then return map.Runner, "Runner" end
    if rnd < 4 then return map.Walker, "Walker" end
    if rnd < 8 then return map.Postal, "Postal" end
    if rnd < 12 then return map.Gardener, "Gardener" end
    if rnd < 15 then return map.Janitor, "Janitor" end
    if rnd < 17 then return map.Vandal or map.Walker, "Vandal" end
    if rnd < 25 then return map.Office, "Walker" end
    if rnd < 30 then return map.Student, "Walker" end
    return map.Walker, "Walker"
end

BWOStreets.Target = function(player, wa)
    local density = math.min(BWOUtils.GetDensityScore(player:getX(), player:getY()) * 0.75, 2.2)
    local pop = nominal(wa) * density * HOURS[getGameTime():getHour()]
    -- the setting comes after the limit, otherwise it changes nothing in a busy town
    pop = math.min(pop, MAX_PER_PLAYER) * BWOWeek.Option("StreetsPopMultiplier", 0.6)
    return math.min(math.floor(pop), MAX_PER_PLAYER)
end

-- street people that exist right now, and the zombie objects behind them
BWOStreets.List = function()
    local people = {}
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        local brain = cluster and cluster[id]
        if brain and brain.program and PROGRAMS[brain.program.name] then
            table.insert(people, {id = id, zombie = zombie, x = zombie:getX(), y = zombie:getY()})
        end
    end
    return people
end

local function closest(players, x, y)
    local best = math.huge
    for i = 1, #players do
        best = math.min(best, BanditUtils.DistTo(x, y, players[i]:getX(), players[i]:getY()))
    end
    return best
end

BWOStreets.Update = function(wa)
    local players = BWOUtils.GetAllPlayers()
    if #players == 0 then return 0 end
    local people = BWOStreets.List()

    -- people nobody is near any more
    for i = #people, 1, -1 do
        local p = people[i]
        if closest(players, p.x, p.y) > FAR then
            local cluster = GetBanditClusterData(p.id)
            cluster[p.id] = nil
            TransmitBanditCluster(p.id)
            p.zombie:removeFromWorld()
            p.zombie:removeFromSquare()
            table.remove(people, i)
        end
    end

    local spawned = 0
    for i = 1, #players do
        local player = players[i]
        local px, py = player:getX(), player:getY()
        local count = 0
        for _, p in ipairs(people) do
            if BanditUtils.DistTo(p.x, p.y, px, py) < NEAR then count = count + 1 end
        end
        local missing = math.min(BWOStreets.Target(player, wa) - count, MAX_PER_MINUTE)
        local tries = 0
        while missing > 0 and tries < 60 do
            tries = tries + 1
            local angle, dist = ZombRandFloat(0, 6.283), 32 + ZombRand(24)
            local x, y = math.floor(px + math.cos(angle) * dist), math.floor(py + math.sin(angle) * dist)
            local square = getCell():getGridSquare(x, y, 0)
            if square and square:isOutside() and square:isFree(false) and closest(players, x, y) >= 30 then
                local cid, program = pick()
                BanditServer.Spawner.Clan(player, {cid = cid, program = program, hostile = false, x = x, y = y, z = 0, size = 1})
                table.insert(people, {x = x, y = y})
                missing = missing - 1
                spawned = spawned + 1
            end
        end
    end
    return spawned
end
