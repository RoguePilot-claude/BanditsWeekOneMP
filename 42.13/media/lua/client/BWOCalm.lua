require "AABWOTime"
-- The game counts every NPC in sight as a zombie, which fills the panic meter in a peaceful street.
-- Panic only rises when there is a real zombie or an attacker to see.
local NORMAL = 7
local normal, ticks, calm = nil, 0, false

local function onlyFriends(player)
    local px, py = player:getX(), player:getY()
    for id, light in pairs(BanditZombie.CacheLight) do
        local dx, dy = light.x - px, light.y - py
        if dx * dx + dy * dy < 1600 then
            local brain = light.brain
            if not brain or brain.hostile or brain.hostileP then
                local zombie = BanditZombie.Cache[id]
                if zombie and zombie:isAlive() and player:CanSee(zombie) then return false end
            end
        end
    end
    return true
end

local function onPlayerUpdate(player)
    if not player:isLocalPlayer() then return end
    local body = player:getBodyDamage()
    if not normal then
        normal = body:getPanicIncreaseValue()
        if normal <= 0 then normal = NORMAL end
    end
    ticks = ticks + 1
    if ticks % 10 == 0 then
        calm = onlyFriends(player)
        body:setPanicIncreaseValue(calm and 0 or normal)
    end
    -- the game does not lower panic while it sees "zombies", so do that here
    if calm then
        local panic = player:getStats():get(CharacterStat.PANIC)
        if panic > 0 then player:getStats():set(CharacterStat.PANIC, math.max(0, panic - 0.06 * getGameTime():getMultiplier())) end
    end
end

Events.OnPlayerUpdate.Add(BWOTime.Wrap("calm", onPlayerUpdate))
