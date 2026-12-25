require "BWOUtils"
require "BWOBody"

-- Bombs, strafing and gas hurt our people here on the server. A-Life keeps the health of its people
-- itself and puts back whatever a player's game changes on its own.
BWOHarm = BWOHarm or {}

local IMMUNE = {MedicHazmat = true, Sweepers = true, ArmyGreenMask = true, Fireman = true}
local LEAST = 0.15          -- a follower is left with this much; losing one to an air raid is no fun
local clouds = {}

-- how much of their health somebody has left, 0 to 1
BWOHarm.Share = function(zombie) return BWOLayer.HealthShare(zombie) end

-- share: how much of their full health it costs
BWOHarm.Hurt = function(p, share, why)
    local zombie, L = p.zombie, ProjectALife
    if not zombie or not zombie:isAlive() then return false end
    if zombie:getModData().ProjectALifeInvulnerable then return false end
    local S = L.ShellSimulation
    local full = S.maximumFor(zombie)
    local left = S.trueHealth(zombie) - share * full
    if p.brain and p.brain.masterName then left = math.max(left, math.min(S.trueHealth(zombie), LEAST * full)) end
    if left <= 0 then
        S.setHealth(zombie, 0)
        L.AIFence.remoteKill(zombie, zombie, why or "bwo_harm")
    else
        S.setHealth(zombie, left)
        L.Health.syncOwner(zombie)
    end
    return true
end

local function each(test, share, why)
    local hurt = 0
    for _, p in ipairs(BWOLayer.People()) do
        if p.zombie then
            local cost = test(p) and (type(share) == "function" and share(p) or share)
            if cost and cost > 0 then
                local ok, done = pcall(BWOHarm.Hurt, p, cost, why)
                if not ok then print("[BWO][ERR] harm: " .. tostring(done)) elseif done then hurt = hurt + 1 end
            end
        end
    end
    return hurt
end

BWOHarm.Blast = function(x, y, z)
    z = z or 0
    return each(function(p) return math.abs(p.z - z) < 1 and BanditUtils.DistTo(p.x, p.y, x, y) < 7 end, function(p)
        local dist = BanditUtils.DistTo(p.x, p.y, x, y)
        return dist < 3 and 1.1 or (7 - dist) * 0.2
    end, "bwo_blast")
end

BWOHarm.Strafe = function(x, y, size)
    return each(function(p)
        if p.z ~= 0 or p.x < x - 1 or p.x >= x + size + 1 or p.y < y - 1 or p.y >= y + size + 1 then return false end
        local square = p.zombie:getSquare()
        return square ~= nil and square:isOutside() and ZombRand(100) < 60
    end, 1.1, "bwo_strafe")
end

BWOHarm.Gas = function(x, y)
    if #clouds < 60 then table.insert(clouds, {x = x, y = y, till = getTimestamp() + 24}) end
end

local immune
local function isImmune(brain)
    if not immune then
        immune = {}
        for name in pairs(IMMUNE) do if Bandit.clanMap[name] then immune[Bandit.clanMap[name]] = true end end
    end
    return brain and immune[brain.cid]
end

local lastGas = 0
local function onTick()
    if #clouds == 0 or getTimestamp() - lastGas < 2 then return end
    lastGas = getTimestamp()
    for i = #clouds, 1, -1 do if clouds[i].till < lastGas then table.remove(clouds, i) end end
    each(function(p)
        if p.z ~= 0 or isImmune(p.brain) then return false end
        for _, c in ipairs(clouds) do if BanditUtils.DistTo(p.x, p.y, c.x, c.y) < 5 then return true end end
        return false
    end, 0.2, "bwo_gas")
    for _, player in ipairs(BWOUtils.GetAllPlayers()) do
        for _, c in ipairs(clouds) do
            if player:isAlive() and player:getZ() < 1 and BanditUtils.DistTo(player:getX(), player:getY(), c.x, c.y) < 5 then BWOBody.Gas(player); break end
        end
    end
end

BWOHarm.Heal = function(id)
    local zombie = BanditZombie.Cache[id]
    if not zombie or not zombie:isAlive() or (BWOHarm.Share(zombie) >= 0.8 and not zombie:isCrawling()) then return false end
    if zombie:isCrawling() then zombie:setCrawler(false) end
    local S = ProjectALife.ShellSimulation
    ProjectALife.Health.heal(zombie, zombie:getModData())
    S.setHealth(zombie, S.maximumFor(zombie))
    ProjectALife.Health.syncOwner(zombie)
    return true
end

if isServer() then Events.OnTick.Add(BWOTime.Wrap("harm", onTick)) end
