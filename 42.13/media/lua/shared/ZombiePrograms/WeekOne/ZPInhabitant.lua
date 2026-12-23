ZombiePrograms = ZombiePrograms or {}

-- People inside shops, restaurants, offices and homes; adapted from the solo mod.
-- What they do in a room comes from BWORoomPrograms.
ZombiePrograms.Inhabitant = {}

ZombiePrograms.Inhabitant.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

ZombiePrograms.Inhabitant.Main = function(bandit)
    local function go(tasks) return {status = true, next = "Main", tasks = tasks} end

    -- somebody who has gone outside is a pedestrian from now on
    if bandit:isOutside() then
        Bandit.ClearTasks(bandit)
        Bandit.SetProgram(bandit, "Walker", {})
        local brain = BanditBrain.Get(bandit)
        Bandit.ForceSyncPart(bandit, {id = brain.id, program = brain.program})
        return go({})
    end

    local zombie = BanditUtils.GetClosestZombieLocation(bandit)
    if zombie.dist and zombie.dist < 8 then
        local dx, dy = bandit:getX() - zombie.x, bandit:getY() - zombie.y
        return go({BanditUtils.GetMoveTask(0, bandit:getX() + dx * 3 + ZombRand(5), bandit:getY() + dy * 3 + ZombRand(5), 0, "Run", 12, false)})
    end

    local id = math.abs(BanditUtils.GetCharacterID(bandit))
    local level = BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0)
    if id % 4 > 0 and level > 0 and ZombRand(100) < level * 4 then
        local tasks = BanditPrograms.Symptoms(bandit)
        if #tasks > 0 then return go(tasks) end
    end

    local square = bandit:getSquare()
    local room = square and square:getRoom()
    if room then
        local def = room:getRoomDef()
        local program = BWORoomPrograms[room:getName()]
        if def and program then
            local tasks = program(bandit, def)
            if tasks and #tasks > 0 then return go(tasks) end
        end
    end

    return go(BanditPrograms.FallbackAction(bandit))
end
