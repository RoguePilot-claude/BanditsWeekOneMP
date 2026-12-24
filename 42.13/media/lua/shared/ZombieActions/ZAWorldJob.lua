ZombieActions = ZombieActions or {}

-- Work that changes the world (planks, trash, mail, graffiti). Everybody sees it being done;
-- the client in charge of the person then asks the server for the change.
ZombieActions.WorldJob = {}

ZombieActions.WorldJob.onStart = function(zombie, task)
    if task.job == "Barricade" and BanditUtils.IsController(zombie) then
        local square = getCell():getGridSquare(task.x, task.y, task.z)
        local objects = square and square:getObjects()
        for i = 0, objects and objects:size() - 1 or -1 do
            local object = objects:get(i)
            if instanceof(object, "IsoDoor") and object:IsOpen() then
                sendClientCommand(getSpecificPlayer(0), "Commands", "CloseDoor", {x = task.x, y = task.y, z = task.z, index = object:getObjectIndex()})
                break
            end
        end
    end
    return true
end

ZombieActions.WorldJob.onWorking = function(zombie, task)
    local fx, fy = task.x + 0.5, task.y + 0.5
    if task.north == true then fy = task.y - 0.2 elseif task.north == false then fx = task.x - 0.2 end
    zombie:faceLocationF(fx, fy)
    if task.time <= 0 then return true end
    if zombie:getBumpType() ~= task.anim then
        BWOEngine.Pose(zombie, task.anim, task)
        if task.sound and not zombie:getEmitter():isPlaying(task.sound) then zombie:getEmitter():playSound(task.sound) end
    end
    return false
end

ZombieActions.WorldJob.onComplete = function(zombie, task)
    if task.sound then zombie:getEmitter():stopSoundByName(task.sound) end
    if BanditUtils.IsController(zombie) then
        sendClientCommand(getSpecificPlayer(0), "BWOHomes", task.job, {id = BanditBrain.Get(zombie).id, x = task.x, y = task.y, z = task.z, north = task.north})
    end
    return true
end
