ZombiePrograms = ZombiePrograms or {}

ZombiePrograms.Shahid = {}

ZombiePrograms.Shahid.Prepare = function(bandit)
    local tasks = {}

    Bandit.ForceStationary(bandit, false)
  
    return {status=true, next="Main", tasks=tasks}
end

ZombiePrograms.Shahid.Main = function(bandit)
    local tasks = {}
    local health = BWOLayer.HealthShare(bandit)
    local endurance = 0
    local walkType = "Run"

    local brain = BanditBrain.Get(bandit)
    local cx = brain.bornCoords.x
    local cy = brain.bornCoords.y
    local x
    local y

    -- the busiest piece of 10 x 10 tiles around where they came from
    local counts, cntMax = {}, 4
    for _, one in pairs(BanditZombie.GetAll()) do
        local bx, by = math.floor((one.x - cx + 5) / 10), math.floor((one.y - cy + 5) / 10)
        if math.abs(bx) <= 6 and math.abs(by) <= 6 then
            local key = bx * 100 + by
            counts[key] = (counts[key] or 0) + 1
            if counts[key] > cntMax then x, y, cntMax = cx + bx * 10, cy + by * 10, counts[key] end
        end
    end

    if x and y then
        -- print ("X: " .. x .. " Y: " .. y .. " M:" .. cntMax)
        local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), x, y)
        if dist > 4 then
            if dist < 6 then Bandit.Say(bandit, "DRAGDOWN") end
            bandit:addLineChatElement("I will not become one of them!", 1, 0, 0)
            table.insert(tasks, BanditUtils.GetMoveTask(endurance, x, y, 0, walkType, 12, false))
            return {status=true, next="Main", tasks=tasks}
        else
            -- the server checks this and makes the blast for everybody
            sendClientCommand(getSpecificPlayer(0), "EventManager", "BomberExplode", {id = brain.id, x = bandit:getX(), y = bandit:getY()})
            return {status=true, next="Main", tasks=tasks}
        end
        
    end

    local config = {}
    config.mustSee = false
    config.hearDist = 40

    local closestPlayer = BanditUtils.GetClosestPlayerLocation(bandit, config)

    if closestPlayer.x and closestPlayer.y and closestPlayer.z then
        
        table.insert(tasks, BanditUtils.GetMoveTask(endurance, closestPlayer.x, closestPlayer.y, closestPlayer.z, walkType, 12, false))
        return {status=true, next="Main", tasks=tasks}
    end
    return {status=true, next="Main", tasks=tasks}
end