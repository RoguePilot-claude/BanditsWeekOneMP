require "BWOLook"
ZombiePrograms = ZombiePrograms or {}

-- paramedics: look for bodies nearby and try to revive them
ZombiePrograms.Medic = {}

local treated = {}

local function key(x, y, z) return math.floor(x) .. "-" .. math.floor(y) .. "-" .. math.floor(z) end

ZombiePrograms.Medic.Treated = function(x, y, z) treated[key(x, y, z)] = true end

local function untreated(square, x, y, z) return square:getDeadBody() ~= nil and not treated[key(x, y, z)] end

-- the closest untreated body, and whether the answer is still to come
local function findBody(bandit, id)
    local x, y, z = bandit:getX(), bandit:getY(), bandit:getZ()
    local body, waiting = BWOLook.Closest("medic" .. id, x, y, z, 6000, untreated)
    if body and treated[key(body.x, body.y, body.z)] then body, waiting = BWOLook.Closest("medic" .. id, x, y, z, 6000, untreated, true) end
    return body, waiting
end

ZombiePrograms.Medic.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

ZombiePrograms.Medic.Main = function(bandit)
    local id = BanditUtils.GetCharacterID(bandit)
    local body, waiting = findBody(bandit, id)
    if waiting then return {status = true, next = "Main", tasks = {{action = "Time", anim = "ShiftWeight", time = 20}}} end
    if body then
        local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), body.x + 0.5, body.y + 0.5)
        if dist > 1.4 then
            local walkType = BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) >= 3 and "Limp" or "Run"
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, body.x, body.y, body.z, walkType, dist, false)}}
        end
        return {status = true, next = "Main", tasks = {{action = "Heal", time = 1000, x = body.x, y = body.y, z = body.z}}}
    end
    return {status = true, next = "Main", tasks = BanditPrograms.FallbackAction(bandit)}
end
