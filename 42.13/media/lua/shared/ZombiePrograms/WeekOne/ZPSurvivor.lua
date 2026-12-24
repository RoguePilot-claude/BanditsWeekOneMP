ZombiePrograms = ZombiePrograms or {}

-- armed people after the outbreak: they fight what they see and keep moving otherwise
ZombiePrograms.Survivor = {}

local headings = {}

ZombiePrograms.Survivor.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

ZombiePrograms.Survivor.Main = function(bandit)
    local target, enemy = BanditUtils.GetTarget(bandit, {mustSee = true, hearDist = 7})
    if target.x and target.y and target.z and target.dist < 30 then
        local tx, ty = target.x, target.y
        if enemy and target.fx and target.fy and (enemy:isRunning() or enemy:isSprinting()) then tx, ty = target.fx, target.fy end
        local walkType = Bandit.GetCombatWalktype(bandit, enemy, target.dist)
        return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTaskTarget(0, tx, ty, target.z, target.id, target.player, walkType, target.dist)}}
    end
    if ZombRand(4) == 0 then return {status = true, next = "Main", tasks = BanditPrograms.FallbackAction(bandit)} end

    local id = BanditUtils.GetCharacterID(bandit)
    if not headings[id] or ZombRand(8) == 0 then headings[id] = ZombRandFloat(0, 6.283) end
    local x = bandit:getX() + math.cos(headings[id]) * 12
    local y = bandit:getY() + math.sin(headings[id]) * 12
    local walkType = BWOLayer.HealthShare(bandit) < 0.8 and "Limp" or "Walk"
    return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, x, y, 0, walkType, 12, false)}}
end
