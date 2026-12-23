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
    return {status = true, next = "Main", tasks = {{action = "Time", anim = BanditUtils.Choice({"ShiftWeight", "ChewNails"}), time = 200}}}
end
