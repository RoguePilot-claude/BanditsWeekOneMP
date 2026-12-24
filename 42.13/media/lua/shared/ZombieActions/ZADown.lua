ZombieActions = ZombieActions or {}

-- A companion who was overwhelmed lies on the ground until the server says it is over (brain.down).
ZombieActions.Down = {}

ZombieActions.Down.onStart = function(zombie, task)
    return true
end

ZombieActions.Down.onWorking = function(zombie, task)
    local brain = BanditBrain.Get(zombie)
    if not brain or not brain.down then return true end
    task.time = 1000
    if zombie:getBumpType() ~= "Faint" and not task.lying then
        zombie:setBumpType("Faint")
        task.lying = getTimestampMs()
    elseif task.lying and getTimestampMs() - task.lying > 2500 then
        zombie:setBumpType("Sleep")
    end
    return false
end

ZombieActions.Down.onComplete = function(zombie, task)
    return true
end
