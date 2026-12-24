ZombiePrograms = ZombiePrograms or {}

-- Two programs our stories and menus name. The fighting and the following itself is A-Life's work.
ZombiePrograms.Bandit = {}
ZombiePrograms.Bandit.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end
-- somebody hostile goes looking for the player; A-Life takes over when they see each other
ZombiePrograms.Bandit.Main = function(bandit)
    local x, y, z = bandit:getX(), bandit:getY(), bandit:getZ()
    if Bandit.IsHostile(bandit) then
        local player = BanditUtils.GetClosestPlayerLocation(bandit)
        if player.dist < 70 and player.dist > 6 then
            local step = math.min(1, 25 / player.dist)
            local tx, ty = math.floor(x + (player.x - x) * step) + ZombRand(5) - 2, math.floor(y + (player.y - y) * step) + ZombRand(5) - 2
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, tx, ty, player.dist < 25 and player.z or 0, player.dist > 30 and "Run" or "Walk", player.dist, false)}}
        end
    end
    if ZombRand(3) == 0 then
        return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, math.floor(x) + ZombRand(13) - 6, math.floor(y) + ZombRand(13) - 6, math.floor(z), "Walk", 6, false)}}
    end
    return {status = true, next = "Main", tasks = {{action = "Time", anim = "ShiftWeight", time = 200}}}
end

-- while the leader is away
ZombiePrograms.Companion = {}
ZombiePrograms.Companion.Prepare = function(bandit) return ZombiePrograms.StayPut.Prepare(bandit) end
ZombiePrograms.Companion.Main = function(bandit)
    local brain = BanditBrain.Get(bandit)
    if not brain.masterName then return ZombiePrograms.Bandit.Main(bandit) end
    return {status = true, next = "Main", tasks = {{action = "Time", anim = BanditUtils.Choice({"ShiftWeight", "ChewNails"}), time = 200}}}
end
