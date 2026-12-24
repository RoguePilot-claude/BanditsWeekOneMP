ZombieActions = ZombieActions or {}

ZombieActions.Heal = {}
ZombieActions.Heal.onStart = function(zombie, task)
    return true
end

ZombieActions.Heal.onWorking = function(zombie, task)
    zombie:faceLocationF(task.x, task.y)
    if not task.stage then task.stage = 1 end
    
    -- the loops have no end of their own: every step lasts a moment
    if getTimestampMs() >= (task.nextAt or 0) then
        task.nextAt = getTimestampMs() + 1500
        if task.stage == 1 then
            BWOEngine.Pose(zombie, "CPRStart", task)
        elseif task.stage < 20 then
            BWOEngine.Pose(zombie, "CPRLoop", task)
            -- zombie:addLineChatElement(tostring(task.stage - 1), 0, 1, 0)
        else
            BWOEngine.Pose(zombie, "CPREnd", task)
        end

        task.stage = task.stage + 1
        Bandit.UpdateTask(zombie, task)
    end

    if task.stage == 20 then
        return true
    end

    return false
end

ZombieActions.Heal.onComplete = function(zombie, task)
    ZombiePrograms.Medic.Treated(task.x, task.y, task.z)
    local square = getCell():getGridSquare(task.x, task.y, task.z)
    if square then
        local corpse = square:getDeadBody()
        if corpse then
            Bandit.Say(zombie, "CPRFAILED")
        end
    end
    return true
end
