require "BWOUtils"
require "BWOWeek"

-- After the outbreak a few armed survivors roam around every player, until the bombs fall.
BWOSurvivors = BWOSurvivors or {}

local FAR = 95

BWOSurvivors.Target = function(wa)
    local base = 0
    if wa == 129 then base = 2 elseif wa == 130 then base = 3 elseif wa == 131 then base = 5 elseif wa == 132 then base = 8
    elseif wa >= 133 and wa < 170 then base = 6
    elseif wa >= 170 and not BWOGMD.Get().general.nuked then base = 3 end
    return math.floor(base * BWOWeek.Option("SurvivorsPopMultiplier", 1) + 0.5)
end

BWOSurvivors.List = function()
    local mine = {}
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        local brain = cluster and cluster[id]
        if brain and brain.program and brain.program.name == "Survivor" then
            table.insert(mine, {id = id, zombie = zombie, x = zombie:getX(), y = zombie:getY()})
        end
    end
    return mine
end

local function closest(players, x, y)
    local best = math.huge
    for i = 1, #players do best = math.min(best, BanditUtils.DistTo(x, y, players[i]:getX(), players[i]:getY())) end
    return best
end

BWOSurvivors.Update = function(wa)
    if wa < 129 then return 0 end
    local players = BWOUtils.GetAllPlayers()
    if #players == 0 then return 0 end
    local mine = BWOSurvivors.List()
    for i = #mine, 1, -1 do
        local s = mine[i]
        if closest(players, s.x, s.y) > FAR then
            GetBanditClusterData(s.id)[s.id] = nil
            TransmitBanditCluster(s.id)
            s.zombie:removeFromWorld()
            s.zombie:removeFromSquare()
            table.remove(mine, i)
        end
    end

    local target, spawned = BWOSurvivors.Target(wa), 0
    for i = 1, #players do
        local px, py = players[i]:getX(), players[i]:getY()
        local count = 0
        for _, s in ipairs(mine) do if BanditUtils.DistTo(s.x, s.y, px, py) < FAR then count = count + 1 end end
        -- one small group at a time, now and then
        if count < target and ZombRand(5) == 0 then
            for try = 1, 20 do
                local angle, dist = ZombRandFloat(0, 6.283), 45 + ZombRand(20)
                local x, y = math.floor(px + math.cos(angle) * dist), math.floor(py + math.sin(angle) * dist)
                local square = getCell():getGridSquare(x, y, 0)
                if square and square:isOutside() and square:isFree(false) and closest(players, x, y) > 40 then
                    local size = math.min(1 + ZombRand(3), target - count)
                    BanditServer.Spawner.Clan(players[i], {cid = Bandit.clanMap.Survivor, program = "Survivor", hostile = false, x = x, y = y, z = 0, size = size})
                    for k = 1, size do table.insert(mine, {x = x, y = y}) end
                    spawned = spawned + size
                    break
                end
            end
        end
    end
    return spawned
end
