require "BWOIntrusion"
ZombiePrograms = ZombiePrograms or {}

-- People inside shops, restaurants, offices and homes; adapted from the solo mod.
-- What they do in a room comes from BWORoomPrograms.
ZombiePrograms.Inhabitant = {}

local lightTried, lightWalks = {}, {}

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
        local intrusion = BWOIntrusion.Check(bandit, BanditBrain.Get(bandit))
        if intrusion then return {status = true, next = #intrusion > 0 and "Main" or "Prepare", tasks = intrusion} end

        -- lights: on while people are up, off in bedrooms at night
        local hour = getGameTime():getHour()
        local switch = getWorld():isHydroPowerOn() and BWOObjects.FindLightSwitch(bandit, room)
        if switch then
            local on = not ((hour < 6 or hour > 22) and room:getName() == "bedroom")
            local at = switch:getSquare()
            local key = at:getX() .. "-" .. at:getY() .. "-" .. at:getZ()
            if on ~= switch:isActivated() and (lightTried[key] or 0) < getTimestamp() then
                local stand = at:isFree(false) and at or AdjacentFreeTileFinder.Find(at, bandit)
                if stand then
                    local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), stand:getX() + 0.5, stand:getY() + 0.5)
                    if dist > 0.7 and dist < 15 then
                        lightWalks[key] = (lightWalks[key] or 0) + 1
                        if lightWalks[key] > 10 then lightTried[key], lightWalks[key] = getTimestamp() + 300, 0 end
                        return go({BanditUtils.GetMoveTask(0, stand:getX(), stand:getY(), stand:getZ(), "Walk", dist, false)})
                    elseif dist <= 0.7 then
                        lightTried[key] = getTimestamp() + 60
                        return go({{action = "LightToggle", anim = "Loot", active = on, x = at:getX(), y = at:getY(), z = at:getZ()}})
                    end
                end
            end
        end

        local def = room:getRoomDef()
        local program = BWORoomPrograms[room:getName()]
        if def and program then
            local tasks = program(bandit, def)
            if tasks and #tasks > 0 then return go(tasks) end
        end
    end

    return go(BanditPrograms.FallbackAction(bandit))
end
