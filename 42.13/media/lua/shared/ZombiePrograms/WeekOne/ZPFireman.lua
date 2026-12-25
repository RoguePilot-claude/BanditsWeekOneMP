require "BWOLook"
ZombiePrograms = ZombiePrograms or {}

-- firefighters: run to the closest fire and put it out
ZombiePrograms.Fireman = {}

ZombiePrograms.Fireman.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

local function burning(square) return square:haveFire() end

-- the closest burning square, and whether the answer is still to come
local function findFire(bandit)
    local id = "fire" .. BanditUtils.GetCharacterID(bandit)
    local x, y, z = bandit:getX(), bandit:getY(), bandit:getZ()
    local at, waiting = BWOLook.Closest(id, x, y, z, 3000, burning)
    local square = at and getCell():getGridSquare(at.x, at.y, at.z)
    if at and not (square and square:haveFire()) then
        square, at, waiting = nil, BWOLook.Closest(id, x, y, z, 3000, burning, true)
    end
    return square, waiting
end

ZombiePrograms.Fireman.Main = function(bandit)
    local fire, waiting = findFire(bandit)
    if waiting then return {status = true, next = "Main", tasks = {{action = "Time", anim = "ShiftWeight", time = 20}}} end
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
