require "AABWOTime"
require "BWOWeek"
require "BWOObjects"

-- What townspeople do about things around them, as in the solo mod: they join protests, watch street
-- artists and the preacher, gather round the dead, and try to get their money out of the cash machines.
BWOScenes = BWOScenes or {atms = {}}

local NEAR, STAY, AWAY, MOST = 26, 60, 400, 12     -- tiles, seconds, seconds, people at one scene
local visits, taken = {}, {}                -- per person: until when they look and stay away; cash machines in use
local scenes, scenesAt = {}, 0
local bodies = {}

local function hour()
    local general = BWOGMD.Get().general
    return general and general.wa or 0
end

-- protests and street artists: found by the people who make them
local function findScenes()
    local now = getTimestamp()
    if now - scenesAt < 3 then return scenes end
    scenesAt, scenes = now, {}
    for id, light in pairs(BanditZombie.CacheLightB) do
        local name = light.brain and light.brain.program and light.brain.program.name
        if name == "Entertainer" or name == "Protester" then
            local known = false
            for _, s in ipairs(scenes) do
                if s.kind == name and BanditUtils.DistTo(s.x, s.y, light.x, light.y) < 25 then known = true end
            end
            if not known then table.insert(scenes, {kind = name, key = name .. id, x = light.x, y = light.y, z = math.floor(light.z or 0), count = 0}) end
        end
    end
    -- how full each one is
    for id, visit in pairs(visits) do
        if visit.away < now then visits[id] = nil
        elseif visit.till > now and BanditZombie.CacheLightB[id] then
            for _, s in ipairs(scenes) do
                if BanditUtils.DistTo(s.x, s.y, visit.x, visit.y) < 25 then s.count = s.count + 1 end
            end
        end
    end
    return scenes
end

-- the dead around the player: a few columns of squares each time, so that it never costs a whole frame
local COLUMNS, REACH = 4, 18
local found, column = {}, -REACH
local function lookForBodies()
    local here = isClient() and {getSpecificPlayer(0)} or BWOLayer.Players()
    for _, player in pairs(here) do
        local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
        for x = px + column, px + math.min(column + COLUMNS - 1, REACH) do
            for y = py - REACH, py + REACH do
                local square = #found < 10 and getCell():getGridSquare(x, y, pz)
                if square and square:getDeadBody() then table.insert(found, {x = x, y = y, z = pz, room = square:getRoom()}) end
            end
        end
    end
    column = column + COLUMNS
    if column > REACH then bodies, found, column = found, {}, -REACH end
end
Events.OnTick.Add(BWOTime.Wrap("scenes", function(ticks)
    if ticks % 20 ~= 0 or hour() >= 78 then return end
    local ok, err = pcall(lookForBodies)
    if not ok then column = -REACH; print("[BWO][ERR] bodies: " .. tostring(err)) end
end))

-- a place around the scene, on the side the person comes from
local function walkUp(bandit, at, dist, stop, walk)
    local share = (stop - 0.5) / dist
    local x = math.floor(at.x + (bandit:getX() - at.x) * share) + ZombRand(3) - 1
    local y = math.floor(at.y + (bandit:getY() - at.y) * share) + ZombRand(3) - 1
    local square = getCell():getGridSquare(x, y, at.z)
    if not square or not square:isFree(false) then return {} end
    return {BanditUtils.GetMoveTask(0, x, y, at.z, walk, dist, false)}
end

local function protest(bandit, id, at)
    local anim, sound = "Protest" .. (id % 3 + 1), nil
    if ZombRand(3) == 0 then sound = bandit:isFemale() and "BWOTruthFemale" .. (1 + ZombRand(9)) or "BWOTruthMale" .. (1 + ZombRand(18)) end
    return {{action = "TimeItem", anim = anim, sound = sound, item = anim == "Protest2" and "Base.PaperSign" or anim == "Protest3" and "Base.StopSign" or nil,
        left = true, x = at.x, y = at.y, z = at.z, time = 200 + ZombRand(100)}}
end

local function applaud(bandit, id, at)
    if ZombRand(3) > 0 then return {{action = "FaceLocation", anim = BanditUtils.Choice({"Yes", "ShiftWeight", "ShiftWeight"}), x = at.x, y = at.y, z = at.z, time = 200}} end
    Bandit.Say(bandit, "ADMIRE")
    return {{action = "FaceLocation", anim = "Clap", sound = "BWOClap" .. (1 + ZombRand(13)), x = at.x, y = at.y, z = at.z, time = 200}}
end

BWOScenes.React = function(bandit, id)
    local wa = hour()
    if wa >= 129 then return nil end
    local now, visit = getTimestamp(), visits[id]
    if visit and visit.away < now then visits[id], visit = nil, nil end
    if visit and visit.till < now then return nil end        -- has seen enough for a while
    local bx, by, bz = bandit:getX(), bandit:getY(), math.floor(bandit:getZ())

    if bandit:isOutside() and id % 3 > 0 then
        for _, s in ipairs(findScenes()) do
            local dist = BanditUtils.DistTo(bx, by, s.x, s.y)
            if dist < NEAR and s.z == bz and (visit or s.count < MOST) and (s.kind == "Protester" or wa < 71) then
                if not visit then
                    visit = {till = now + STAY + ZombRand(STAY), away = now + AWAY + ZombRand(AWAY), x = s.x, y = s.y}
                    visits[id] = visit
                    s.count = s.count + 1
                end
                local stop = s.kind == "Protester" and 7 or 4 + id % 2
                if dist > stop + 1.5 then return walkUp(bandit, s, dist, stop, "Walk") end
                return s.kind == "Protester" and protest(bandit, id, s) or applaud(bandit, id, s)
            end
        end
    end

    if wa < 78 and id % 2 == 0 then
        local square = bandit:getSquare()
        local room = square and square:getRoom()
        for _, body in ipairs(bodies) do
            local dist = BanditUtils.DistTo(bx, by, body.x + 0.5, body.y + 0.5)
            if body.z == bz and dist < 16 and body.room == room then
                if not visit then
                    visit = {till = now + 20 + ZombRand(25), away = now + AWAY, x = body.x, y = body.y}
                    visits[id] = visit
                end
                if dist > 3.5 then return walkUp(bandit, {x = body.x + 0.5, y = body.y + 0.5, z = body.z}, dist, 2.5, "Run") end
                Bandit.Say(bandit, "CORPSE")
                return {{action = "FaceLocation", anim = BanditUtils.Choice({"SmellBad", "SmellGag", "PainHead", "ChewNails", "No", "No", "WipeBrow"}),
                    x = body.x, y = body.y, z = body.z, time = 150}}
            end
        end
    end

    if wa > 67 and wa < 87 and id % 3 == 0 then return BWOScenes.Bank(bandit, id, visit, now) end
    return nil
end

-- the run on the banks: the machines have nothing left
BWOScenes.Bank = function(bandit, id, visit, now)
    local best, atm, key = 25, nil, nil
    for k, a in pairs(BWOScenes.atms) do
        local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), a.sx + 0.5, a.sy + 0.5)
        local busy = taken[k] and taken[k].id ~= id and taken[k].till > now
        if not busy and dist < best and a.z == math.floor(bandit:getZ()) then best, atm, key = dist, a, k end
    end
    if not atm then return nil end
    taken[key] = {id = id, till = now + 30}
    if not visit then visits[id] = {till = now + 45, away = now + AWAY, x = atm.x, y = atm.y} end
    if best > 0.7 then return {BanditUtils.GetMoveTask(0, atm.sx, atm.sy, atm.z, "Walk", best, false)} end
    Bandit.Say(bandit, "ATMFAIL")
    visits[id].till = now       -- one try is enough
    return {{action = "FaceLocation", anim = "Loot", sound = "ZSObjectATMFail", x = atm.x + atm.fx, y = atm.y + atm.fy, z = atm.z, time = 300}}
end

-- which way each machine faces, and where to stand
local ATMS = {
    location_business_bank_01_67 = {0, 0, 0, -1.5},
    location_business_bank_01_66 = {0, 0, -1.5, 0},
    location_business_bank_01_65 = {0, 1, -1.5, 0},
    location_business_bank_01_64 = {1, 0, -1.5, 0},
}
BWOScenes.Sprite = function(name, square)
    local a = ATMS[name]
    if not a then return end
    local x, y, z = square:getX(), square:getY(), square:getZ()
    BWOScenes.atms[x .. "-" .. y .. "-" .. z] = {x = x, y = y, z = z, sx = x + a[1], sy = y + a[2], fx = a[3], fy = a[4]}
end

-- machines and phones that players use (BWOServices)
BWOScenes.IsAtm = function(object)
    local sprite = object:getSprite()
    return sprite ~= nil and sprite:getName() ~= nil and ATMS[sprite:getName()] ~= nil
end
BWOScenes.IsPhone = function(object)
    local sprite = object:getSprite()
    local props = sprite and sprite:getProperties()
    if not props or not props:has("CustomName") then return false end
    local name = props:get("CustomName")
    return name == "Phone" or name == "Phones"
end
