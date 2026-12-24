require "BWOTalk"

-- The player's side of the companion who cannot die: falling down instead of dying, and staying healthy.
local HITS, WITHIN = 5, 20000   -- this many hits in this time (ms) put a companion down
local hits, asked = {}, {}

local function down(brain)
    local now = getTimestampMs()
    if brain.down or (asked[brain.id] or 0) > now then return end
    asked[brain.id] = now + 2000
    hits[brain.id] = nil
    sendClientCommand(getSpecificPlayer(0), "BWOBuddy", "Down", {id = brain.id})
end

-- dying and turning become going down
local function wrap(name)
    local action = ZombieActions[name]
    local start, complete = action.onStart, action.onComplete
    action.onStart = function(zombie, task)
        local brain = BanditBrain.Get(zombie)
        if brain and brain.buddy then
            down(brain)
            task.time = 1
            return true
        end
        return start(zombie, task)
    end
    action.onComplete = function(zombie, task)
        local brain = BanditBrain.Get(zombie)
        if brain and brain.buddy then return true end
        return complete(zombie, task)
    end
end

local function onUpdate(zombie)
    if not zombie:getVariableBoolean("Bandit") then return end
    local brain = BanditBrain.Get(zombie)
    if not brain then return end
    if not brain.buddy then return end
    brain.infection = 0
    if zombie:getHealth() < 1.5 then zombie:setHealth(2) end
    if brain.down and not BanditBrain.HasTaskType(brain, "Down") then
        brain.tasks = {}
        Bandit.AddTask(zombie, {action = "Down", lock = true, time = 1000})
    end
end

local function onHit(zombie)
    local brain = zombie:getVariableBoolean("Bandit") and BanditBrain.Get(zombie)
    if not brain or not brain.buddy then return end
    zombie:setAvoidDamage(true)     -- the hit that is going on does no damage
    if brain.down then return end
    local now = getTimestampMs()
    local list = {now}
    for _, at in ipairs(hits[brain.id] or {}) do if now - at < WITHIN then table.insert(list, at) end end
    hits[brain.id] = list
    if #list >= HITS then down(brain) end
end

BWOBuddyMenu = {}

BWOBuddyMenu.Fill = function(player, menu, brain, bandit)
    local id = brain.id
    if brain.buddy then
        menu:addOption("Stop being my companion", player, sendClientCommand, "BWOBuddy", "Unset", {id = id})
    else
        menu:addOption("Be my companion (can't die)", player, sendClientCommand, "BWOBuddy", "Set", {id = id})
    end
    if bandit:getHealth() < 1 and not brain.buddy then
        menu:addOption("Bandage wounds", player, sendClientCommand, "BWOBuddy", "Treat", {id = id})
    end
end

Events.OnGameStart.Add(function()
    if BWOBuddyMenu.installed then return end
    BWOBuddyMenu.installed = true
    wrap("Die")
    wrap("Zombify")
end)
Events.OnZombieUpdate.Add(onUpdate)
Events.OnHitZombie.Add(onHit)
