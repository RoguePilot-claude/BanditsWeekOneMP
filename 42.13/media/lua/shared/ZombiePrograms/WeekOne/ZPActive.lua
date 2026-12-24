ZombiePrograms = ZombiePrograms or {}

-- Somebody who saw or suffered an attack: runs away or fights back, then calms down.
ZombiePrograms.Active = {}

ZombiePrograms.Active.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

ZombiePrograms.Active.Main = function(bandit)
    local brain = BanditBrain.Get(bandit)
    local left = (brain.calmAt or 0) - getTimestamp()

    -- the clock of another PC may differ, so never wait much longer than planned
    if left <= 0 or left > 300 then
        Bandit.ClearTasks(bandit)
        Bandit.SetHostileP(bandit, false)
        Bandit.SetProgram(bandit, brain.calmProgram or "Walker", {})
        Bandit.ForceSyncPart(bandit, {id = brain.id, hostileP = false, program = brain.program})
        return {status = true, next = "Prepare", tasks = {}}
    end

    if brain.hostileP then
        local target, enemy = BanditUtils.GetTarget(bandit, {mustSee = false, hearDist = 20})
        if target.x and target.y and target.z and target.dist < 30 then
            local walkType = Bandit.GetCombatWalktype(bandit, enemy, target.dist)
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTaskTarget(0, target.x, target.y, target.z, target.id, target.player, walkType, target.dist)}}
        end
    else
        local player = BanditUtils.GetClosestPlayerLocation(bandit, {mustSee = false, hearDist = 40})
        if player.x and player.y and player.dist < 35 then
            local bx, by = bandit:getX(), bandit:getY()
            local dx, dy = bx - player.x, by - player.y
            local len = math.max(math.sqrt(dx * dx + dy * dy), 0.5)
            local x = bx + dx / len * 15 + ZombRand(9) - 4
            local y = by + dy / len * 15 + ZombRand(9) - 4
            local walkType = BWOLayer.HealthShare(bandit) < 0.8 and "Limp" or "Run"
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, x, y, 0, walkType, 15, false)}}
        end
    end

    return {status = true, next = "Main", tasks = BanditPrograms.FallbackAction(bandit)}
end
