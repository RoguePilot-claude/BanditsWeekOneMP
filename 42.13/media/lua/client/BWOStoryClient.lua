require "AABWOTime"
require "BWOClientEvents"
require "BWOStories"

-- Client side of the starting stories: how the character feels, and arriving high up in a building.

-- params: headache, stagger (the rest is set by the server)
BWOClientEvents.StoryBody = function(params)
    local player = getSpecificPlayer(0)
    if not player then return end
    if params.headache then player:getBodyDamage():getBodyPart(BodyPartType.Head):setAdditionalPain(params.headache) end
    if params.stagger then
        player:clearVariable("BumpFallType")
        player:setBumpType("stagger")
        player:setBumpFall(true)
        player:setBumpFallType("pushedBehind")
    end
end

-- after a jump to an upper floor, stay there until the floor is loaded, instead of falling through
local held
local teleport = BWOClientEvents.Teleport
BWOClientEvents.Teleport = function(params)
    teleport(params)
    held = params.z and params.z > 0 and {x = params.x, y = params.y, z = params.z, ticks = 0, loaded = 0} or nil
end

local function hold(player)
    if not held or not player:isLocalPlayer() then return end
    held.ticks = held.ticks + 1
    local square = getCell():getGridSquare(held.x, held.y, held.z)
    if square and square:getFloor() then held.loaded = held.loaded + 1 end
    if held.loaded > 30 or held.ticks > 3600 then
        held = nil
        return
    end
    player:setX(held.x)
    player:setY(held.y)
    player:setZ(held.z)
    player:setLastX(held.x)
    player:setLastY(held.y)
    player:setLastZ(held.z)
    player:setFallTime(0)
    player:setbFalling(false)
end
Events.OnPlayerUpdate.Add(BWOTime.Wrap("storyclient", hold))
