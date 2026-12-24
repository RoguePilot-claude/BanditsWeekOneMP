ZombiePrograms = ZombiePrograms or {}

-- a follower who was told to wait: stays in place, but defends it
ZombiePrograms.StayPut = {}

ZombiePrograms.StayPut.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

ZombiePrograms.StayPut.Main = function(bandit)
    local target, enemy = BanditUtils.GetTarget(bandit, {mustSee = true, hearDist = 8})
    if target.x and target.y and target.z and target.dist < 9 then
        local walkType = Bandit.GetCombatWalktype(bandit, enemy, target.dist)
        return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTaskTarget(0, target.x, target.y, target.z, target.id, target.player, walkType, target.dist)}}
    end
    -- back to the place where they were told to wait
    local home = BanditBrain.Get(bandit).home
    if home and home.x then
        local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), home.x, home.y)
        if (dist > 2 or math.abs(bandit:getZ() - home.z) >= 1) and dist < 60 then
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, home.x, home.y, home.z, "Walk", dist, false)}}
        end
    end
    return {status = true, next = "Main", tasks = {{action = "Time", anim = BanditUtils.Choice({"ShiftWeight", "ChewNails"}), time = 200}}}
end
