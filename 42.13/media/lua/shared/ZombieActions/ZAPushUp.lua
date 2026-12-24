ZombieActions = ZombieActions or {}

ZombieActions.PushUp = {}
ZombieActions.PushUp.onStart = function(zombie, task)
    return true
end

ZombieActions.PushUp.onWorking = function(zombie, task)
    
    if not task.stage then task.stage = 1 end
    
    -- the loops have no end of their own: every step lasts a moment
    if getTimestampMs() >= (task.nextAt or 0) then
        task.nextAt = getTimestampMs() + 1500
        if task.stage == 1 then
            BWOEngine.Pose(zombie, "PushUpIn", task)
        elseif task.stage < 17 then
            BWOEngine.Pose(zombie, "PushUpLoop1", task)
        elseif task.stage < 19 then
            BWOEngine.Pose(zombie, "PushUpLoop2", task)
        else
            BWOEngine.Pose(zombie, "PushUpOut", task)
        end

        task.stage = task.stage + 1
        Bandit.UpdateTask(zombie, task)
    end

    if task.stage == 20 then
        return true
    end

    return false
end

ZombieActions.PushUp.onComplete = function(zombie, task)
    return true
end
