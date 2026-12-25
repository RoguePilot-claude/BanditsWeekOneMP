require "BWOScenes"
ZombiePrograms = ZombiePrograms or {}

-- Pedestrians (Walker) and joggers (Runner), adapted from the solo mod.
local function pedestrian(baseWalk)
    local program = {}

    program.Prepare = function(bandit)
        Bandit.ForceStationary(bandit, false)
        return {status = true, next = "Main", tasks = {}}
    end

    program.Main = function(bandit)
        local function go(tasks) return {status = true, next = "Main", tasks = tasks} end
        local id = math.abs(BanditUtils.GetCharacterID(bandit))
        local brain = BanditBrain.Get(bandit)
        local level = brain and brain.cured and 0 or BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0)
        local walkType = level < 2 and baseWalk or "Walk"

        -- run from zombies
        local zombie = BanditUtils.GetClosestZombieLocation(bandit)
        if zombie.dist and zombie.dist < 8 then
            local dx, dy = bandit:getX() - zombie.x, bandit:getY() - zombie.y
            return go({BanditUtils.GetMoveTask(0, bandit:getX() + dx * 3 + ZombRand(5), bandit:getY() + dy * 3 + ZombRand(5), 0, "Run", 12, false)})
        end

        -- three out of four get sick
        if id % 4 > 0 then
            if level == 3 then walkType = "Limp" elseif level >= 4 then walkType = "Scramble" end
            if level > 0 and ZombRand(100) < level * 4 then
                local tasks = BanditPrograms.Symptoms(bandit)
                if #tasks > 0 then return go(tasks) end
            end
        elseif level >= 4 then
            walkType = "Run"
        end
        if BWOLayer.HealthShare(bandit) < 0.8 then walkType = "Limp" end

        -- two people on one spot would take the same way from here on: the one with the higher number waits a moment,
        -- but never while a car comes
        local driver = getSpecificPlayer(0)
        local car = driver and driver:getVehicle()
        local danger = car and not car:isStopped() and BanditUtils.DistTo(car:getX(), car:getY(), bandit:getX(), bandit:getY()) < 25
        if not danger and level < 3 and ZombRand(3) > 0 then
            for other, o in pairs(BanditZombie.CacheLightB) do
                if other < id and math.abs(o.z - bandit:getZ()) < 1 and BanditUtils.DistTo(o.x, o.y, bandit:getX(), bandit:getY()) < 0.8 then
                    return go({{action = "Time", anim = "ShiftWeight", time = 150 + ZombRand(150)}})
                end
            end
        end

        -- the crowd: long walks and long rests, nothing else
        if BWOWeek.Extra(brain) then
            if walkType == "Walk" and ZombRand(8) == 0 then return go({{action = "Time", anim = BanditUtils.Choice({"ShiftWeight", "ChewNails", "PullAtCollar"}), time = 500}}) end
            local tasks = BanditPrograms.FollowRoad(bandit, walkType, 18)
            if not tasks or #tasks == 0 then tasks = BanditPrograms.GoSomewhere(bandit, walkType) end
            return go(tasks)
        end

        local scene = BWOScenes.React(bandit, id)
        if scene and #scene > 0 then return go(scene) end

        -- stop for a moment now and then
        if walkType == "Walk" and ZombRand(60) == 0 then
            return go({{action = "Time", anim = BanditUtils.Choice({"Talk1", "Talk3", "WaveHi", "Shrug"}), time = 200}})
        end

        -- most follow the road, some cut across
        local hour = getGameTime():getHour()
        if math.floor(id / (hour + 1)) % 4 > 0 then
            local tasks = BanditPrograms.FollowRoad(bandit, walkType)
            if tasks and #tasks > 0 then return go(tasks) end
        end
        return go(BanditPrograms.GoSomewhere(bandit, walkType))
    end

    return program
end

ZombiePrograms.Walker = pedestrian("Walk")
ZombiePrograms.Runner = pedestrian("Run")
