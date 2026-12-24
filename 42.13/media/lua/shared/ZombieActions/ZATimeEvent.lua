ZombieActions = ZombieActions or {}

ZombieActions.TimeEvent = {}
ZombieActions.TimeEvent.onStart = function(zombie, task)
    if task.item then
        local fakeItem = BanditCompatibility.InstanceItem(task.item)
        if not task.left then
            zombie:setPrimaryHandItem(fakeItem)
        end
        if not task.right then
            zombie:setSecondaryHandItem(fakeItem)
        end
        
    end

    if task.sound then
        -- zombie:playSound(task.sound)
    end

    return true
end

ZombieActions.TimeEvent.onWorking = function(zombie, task)

    if task.x and task.y then
        zombie:faceLocationF(task.x, task.y)
    end

    if task.lx and task.ly then
        if BWOEngine.Near(zombie, task.lx, task.ly) then
            zombie:setX(task.lx)
            zombie:setY(task.ly)
        else
            BWOEngine.Glide(zombie, task.lx, task.ly)
        end
    end

    local bumpType = zombie:getBumpType()
    if bumpType ~= task.anim then 
        BWOEngine.Pose(zombie, task.anim, task)
    end

    if task.sound then
        local emitter = zombie:getEmitter()
        if not emitter:isPlaying(task.sound) then
            return true
        end
    end

    return false
end

ZombieActions.TimeEvent.onComplete = function(zombie, task)
    if task.item then
        if task.left then
            zombie:setSecondaryHandItem(nil)
        else
            zombie:setPrimaryHandItem(nil)
        end
    end

    if task.sound then
        local emitter = zombie:getEmitter()
        if emitter:isPlaying(task.sound) then
            emitter:stopSoundByName(task.sound)
        end
    end

    return true
end
