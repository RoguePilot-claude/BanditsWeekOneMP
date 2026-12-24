ZombiePrograms = ZombiePrograms or {}

ZombiePrograms.Patrol = {}

ZombiePrograms.Patrol.Prepare = function(bandit)
    local tasks = {}

    Bandit.ForceStationary(bandit, false)
  
    return {status=true, next="Main", tasks=tasks}
end

ZombiePrograms.Patrol.Main = function(bandit)
    local tasks = {}
    local walkType = "Walk"
    local endurance = 0

    local health = BWOLayer.HealthShare(bandit)
    if health < 0.8 then
        walkType = "Limp"
        endurance = 0
    end 
    
    local subTasks = BanditPrograms.FollowRoad(bandit, walkType) or {}
    if #subTasks > 0 then
        for _, subTask in pairs(subTasks) do
            table.insert(tasks, subTask)
        end
        return {status=true, next="Main", tasks=tasks}
    end

    local subTasks = BanditPrograms.GoSomewhere(bandit, walkType)
    if #subTasks > 0 then
        for _, subTask in pairs(subTasks) do
            table.insert(tasks, subTask)
        end
        return {status=true, next="Main", tasks=tasks}
    end

    -- fallback
    local subTasks = BanditPrograms.FallbackAction(bandit)
    if #subTasks > 0 then
        for _, subTask in pairs(subTasks) do
            table.insert(tasks, subTask)
        end
    end

    return {status=true, next="Main", tasks=tasks}
end

