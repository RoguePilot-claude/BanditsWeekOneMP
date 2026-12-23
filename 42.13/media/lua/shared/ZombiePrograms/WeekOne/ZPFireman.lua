ZombiePrograms = ZombiePrograms or {}

-- firefighters: run to the closest fire and put it out
ZombiePrograms.Fireman = {}

ZombiePrograms.Fireman.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

local searches = {}

local function findFire(bandit)
    local id = BanditUtils.GetCharacterID(bandit)
    local search = searches[id]
    if search and search.at > getTimestampMs() then
        if not search.square then return nil end
        if search.square:haveFire() then return search.square end
    end
    local bx, by, bz = math.floor(bandit:getX()), math.floor(bandit:getY()), math.floor(bandit:getZ())
    local best, found = math.huge, nil
    for x = bx - 45, bx + 45 do
        for y = by - 45, by + 45 do
            local dist = (x - bx) * (x - bx) + (y - by) * (y - by)
            if dist < best then
                local square = getCell():getGridSquare(x, y, bz)
                if square and square:hasFireObject() and not square:hasFireplace() and not square:hasLitCampfire() then
                    best, found = dist, square
                end
            end
        end
    end
    searches[id] = {at = getTimestampMs() + 3000, square = found}
    return found
end

ZombiePrograms.Fireman.Main = function(bandit)
    local fire = findFire(bandit)
    if fire then
        local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), fire:getX() + 0.5, fire:getY() + 0.5)
        if dist > 3.5 then
            local square = AdjacentFreeTileFinder.Find(fire, bandit) or fire
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, square:getX(), square:getY(), square:getZ(), "Run", dist, false)}}
        end
        return {status = true, next = "Main", tasks = {{action = "Extinguish", anim = "Extinguish", sound = "BWOExtinguish", time = 120,
            item = "Bandits.Extinguisher", right = true, x = fire:getX(), y = fire:getY(), z = fire:getZ()}}}
    end
    return {status = true, next = "Main", tasks = BanditPrograms.FallbackAction(bandit)}
end
