require "BWOWeek"

-- The engine lets every NPC kick down doors and smash windows that are in the way.
-- Ordinary people do not do that; they give up and go somewhere else.
local function peaceful(zombie)
    local brain = BanditBrain.Get(zombie)
    if not brain or not brain.program or brain.hostile or brain.hostileP then return false end
    local name = brain.program.name
    return BWOWeek.CivilianPrograms[name] or name == "Patrol" or name == "Police" or name == "StayPut" or name == "ArmyGuard"
end

local function wrap(name)
    local action = ZombieActions and ZombieActions[name]
    if not action or action.bwoPeaceful then return end
    action.bwoPeaceful = true
    for _, step in ipairs({"onStart", "onWorking", "onComplete"}) do
        local original = action[step]
        if original then
            action[step] = function(zombie, task)
                if peaceful(zombie) then return true end
                return original(zombie, task)
            end
        end
    end
end

Events.OnGameStart.Add(function()
    wrap("Destroy")
    wrap("SmashWindow")
end)
