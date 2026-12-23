ZombiePrograms = ZombiePrograms or {}

-- paramedics: look for bodies nearby and try to revive them
ZombiePrograms.Medic = {}

local treated = {}
local searches = {}

local function key(x, y, z) return math.floor(x) .. "-" .. math.floor(y) .. "-" .. math.floor(z) end

ZombiePrograms.Medic.Treated = function(x, y, z) treated[key(x, y, z)] = true end

-- the closest untreated body; a full search is only made every few seconds
local function findBody(bandit, id)
    local search = searches[id]
    if search and search.at > getTimestampMs() then
        if not search.x or not treated[key(search.x, search.y, search.z)] then return search end
    end
    local bx, by, bz = math.floor(bandit:getX()), math.floor(bandit:getY()), math.floor(bandit:getZ())
    local found = {at = getTimestampMs() + 6000}
    local best = math.huge
    for x = bx - 45, bx + 45 do
        for y = by - 45, by + 45 do
            local dist = (x - bx) * (x - bx) + (y - by) * (y - by)
            if dist < best then
                local square = getCell():getGridSquare(x, y, bz)
                if square and square:getDeadBody() and not treated[key(x, y, bz)] then
                    best = dist
                    found.x, found.y, found.z = x, y, bz
                end
            end
        end
    end
    searches[id] = found
    return found
end

ZombiePrograms.Medic.Prepare = function(bandit)
    Bandit.ForceStationary(bandit, false)
    return {status = true, next = "Main", tasks = {}}
end

ZombiePrograms.Medic.Main = function(bandit)
    local id = BanditUtils.GetCharacterID(bandit)
    local body = findBody(bandit, id)
    if body.x then
        local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), body.x + 0.5, body.y + 0.5)
        if dist > 1.4 then
            local walkType = BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) >= 3 and "Limp" or "Run"
            return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, body.x, body.y, body.z, walkType, dist, false)}}
        end
        return {status = true, next = "Main", tasks = {{action = "Heal", time = 1000, x = body.x, y = body.y, z = body.z}}}
    end
    return {status = true, next = "Main", tasks = BanditPrograms.FallbackAction(bandit)}
end
