ZombieActions = ZombieActions or {}

ZombieActions.Extinguish = {}
ZombieActions.Extinguish.onStart = function(zombie, task)
    if task.item then
        local fakeItem = BanditCompatibility.InstanceItem(task.item)
        if not task.left then
            zombie:setPrimaryHandItem(fakeItem)
        end
        if not task.right then
            zombie:setSecondaryHandItem(fakeItem)
        end
    end

    local effect = {}
    effect.x = task.x
    effect.y = task.y
    effect.z = task.z
    effect.size = 600
    effect.name = "mist"
    effect.frameCnt = 60
    effect.repCnt = 2
    effect.colors = {r=0.9, g=0.9, b=1.0, a=0.2}

    if BWOEffects2 then table.insert(BWOEffects2.tab, effect) end

    


    return true
end

ZombieActions.Extinguish.onWorking = function(zombie, task)

    local cell = getCell()
    local square = cell:getGridSquare(task.x, task.y, task.z)
    if not square or not square:haveFire() then
        return true
    end

    zombie:faceLocationF(task.x, task.y)
    if task.time <= 0 then
        return true
    else
        local bumpType = zombie:getBumpType()
        if bumpType ~= task.anim then 
            BWOEngine.Pose(zombie, task.anim, task)

            if task.sound then
                local emitter = zombie:getEmitter()
                if not emitter:isPlaying(task.sound) then
                    emitter:playSound(task.sound)
                end
            end
            
        end
    end
    return false
end

ZombieActions.Extinguish.onComplete = function(zombie, task)
    -- the server puts the fire out for everybody
    if BanditUtils.IsController(zombie) then
        sendClientCommand(getSpecificPlayer(0), "BWOEmergency", "Extinguish", {id = BanditBrain.Get(zombie).id, x = task.x, y = task.y, z = task.z})
    end
    if task.item then
        if task.left then
            zombie:setSecondaryHandItem(nil)
        else
            zombie:setPrimaryHandItem(nil)
        end
    end
    return true
end
