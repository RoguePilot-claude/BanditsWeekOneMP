-- In multiplayer the Bandits mod leaves the zombie senses of its people switched on, so everybody walks to
-- where a player makes a noise. It also freezes friendly people within three tiles of a player.
-- Peaceful people of the week ignore noise, and may walk on when they are leaving.
BWONoise = BWONoise or {}

local FOLLOWERS = {Companion = true, CompanionGuard = true}
local STATES = {idle = true, bumped = true, pathfind = true, walktoward = true, turnalerted = true}
local NEAR = 3

-- does this walk end further away from every player who is close by?
local function leaving(bandit, task)
    local bx, by = bandit:getX(), bandit:getY()
    local players = BanditPlayer.GetPlayers()
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        if player then
            local px, py = player:getX(), player:getY()
            local now = BanditUtils.DistTo(bx, by, px, py)
            if now < NEAR and BanditUtils.DistTo(task.x, task.y, px, py) <= now + 0.5 then return false end
        end
    end
    return true
end

BWONoise.Update = function(bandit)
    if not isClient() or not bandit:getVariableBoolean("Bandit") then return end
    local brain = BanditBrain.Get(bandit)
    if not brain or brain.hostile or brain.hostileP or brain.inVehicle then return end
    if not brain.program or FOLLOWERS[brain.program.name] then return end
    if bandit:isDead() or not STATES[bandit:getActionStateName()] then return end
    -- the Bandits mod keeps distant people switched off
    if not BanditZombie.CacheLightB[brain.id] then return end

    local task = Bandit.GetTask(bandit)
    if not (task and (task.action == "GoTo" or task.action == "Move") and task.x and task.y) then
        bandit:setUseless(true)
        return
    end
    if Bandit.IsForceStationary(bandit) then return end
    if bandit:isUseless() and leaving(bandit, task) then bandit:setUseless(false) end
    -- a noise replaced the way they were going: back to the old plan
    if BanditUtils.IsController(bandit) and bandit:getPathFindBehavior2():isGoalSound() then
        bandit:pathToLocationF(task.x, task.y, task.z or 0)
    end
end

-- added when the game starts, so that it runs after the update of the Bandits mod
local function start()
    Events.OnZombieUpdate.Remove(BWONoise.Update)
    Events.OnZombieUpdate.Add(BWONoise.Update)
end

Events.OnGameStart.Remove(start)
Events.OnGameStart.Add(start)
