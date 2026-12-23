require "BWOUtils"
require "BWOWeek"
require "BWOAreas"
require "BWORoomsWeek"

-- Staff and customers inside buildings around every player, owned by the server.
-- Homes that already have residents of their own are left alone.
BWOInhabitants = BWOInhabitants or {}

local NEAR, FAR = 60, 85
local MAX_PER_PLAYER = 45
local MAX_PER_MINUTE = 8

-- numbers per hour from the solo mod
local function nominal(wa)
    if wa < 128 then return 75 end
    if wa == 128 then return 50 end
    if wa == 129 then return 40 end
    if wa == 130 then return 30 end
    if wa < 133 then return 15 end
    if wa < 170 then return 4 end
    return 0
end

BWOInhabitants.Target = function(player, wa)
    local density = math.min(BWOUtils.GetDensityScore(player:getX(), player:getY()) * 0.75, 2.2)
    return math.min(math.floor(math.min(nominal(wa) * density, MAX_PER_PLAYER) * BWOWeek.Option("InhabitantsPopMultiplier", 1)), MAX_PER_PLAYER)
end

local function closest(players, x, y)
    local best = math.huge
    for i = 1, #players do
        best = math.min(best, BanditUtils.DistTo(x, y, players[i]:getX(), players[i]:getY()))
    end
    return best
end

-- every NPC with a position, and which of them are inhabitants
BWOInhabitants.List = function()
    local all, mine = {}, {}
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        local brain = cluster and cluster[id]
        if brain then
            local p = {id = id, zombie = zombie, cid = brain.cid, x = zombie:getX(), y = zombie:getY(), z = math.floor(zombie:getZ())}
            table.insert(all, p)
            if brain.program and brain.program.name == "Inhabitant" then table.insert(mine, p) end
        end
    end
    return mine, all
end

-- the clan of the next person this room needs, or nil when it is full
local function needed(room, def, data, all)
    local max = BWORooms.GetRoomMaxPop(room)
    if max <= 0 then return nil end
    local present, count = {}, 0
    for _, p in ipairs(all) do
        if p.z == def:getZ() and p.x >= def:getX() and p.x <= def:getX2() and p.y >= def:getY() and p.y <= def:getY2() then
            present[p.cid] = true
            count = count + 1
        end
    end
    -- staff first
    for _, cid in pairs(data.cidSpecial or {}) do
        if cid ~= "" and not present[cid] then return cid end
    end
    if count >= max then return nil end
    local cid = BanditUtils.Choice(data.cids)
    if cid == "" then return nil end
    return cid
end

BWOInhabitants.Update = function(wa)
    local players = BWOUtils.GetAllPlayers()
    if #players == 0 then return 0 end
    local mine, all = BWOInhabitants.List()

    for i = #mine, 1, -1 do
        local p = mine[i]
        local square = p.zombie:getSquare()
        local room = square and square:getRoom()
        -- closed shops empty out, unless a player is close enough to see it
        local closed = room and not BWOShopDoors.IsOpen(room) and closest(players, p.x, p.y) > 20
        if closed or closest(players, p.x, p.y) > FAR then
            GetBanditClusterData(p.id)[p.id] = nil
            TransmitBanditCluster(p.id)
            p.zombie:removeFromWorld()
            p.zombie:removeFromSquare()
            table.remove(mine, i)
        end
    end

    local rooms = getCell():getRoomList()
    local spawned = 0
    for i = 1, #players do
        local player = players[i]
        local px, py = player:getX(), player:getY()
        local count = 0
        for _, p in ipairs(mine) do
            if BanditUtils.DistTo(p.x, p.y, px, py) < NEAR then count = count + 1 end
        end
        local missing = math.min(BWOInhabitants.Target(player, wa) - count, MAX_PER_MINUTE)

        if missing > 0 then
            -- public rooms first, everything else after that
            local public, other = {}, {}
            for r = 0, rooms:size() - 1 do
                local room = rooms:get(r)
                local def = room and room:getRoomDef()
                if def and def:getZ() >= 0 and room:getBuilding() then
                    local cx, cy = (def:getX() + def:getX2()) / 2, (def:getY() + def:getY2()) / 2
                    if BanditUtils.DistTo(cx, cy, px, py) < NEAR and closest(players, cx, cy) > 14 then
                        local free = def:getFreeSquare()
                        local data = not (free and (SafeHouse.getSafeHouse(free) or BWOWeek.InHouse("homes", free:getX(), free:getY()))) and BWORooms.Get(room)
                        if data and data.cids then
                            local open = BWORooms.IsShop(room) or BWORooms.IsRestaurant(room) or BWORooms.IsMedical(room)
                            table.insert(open and public or other, {room = room, def = def, data = data})
                        end
                    end
                end
            end
            for _, pool in ipairs({public, other}) do
                for k = #pool, 2, -1 do
                    local j = ZombRand(k) + 1
                    pool[k], pool[j] = pool[j], pool[k]
                end
                for _, entry in ipairs(pool) do
                    if missing <= 0 then break end
                    local cid = needed(entry.room, entry.def, entry.data, all)
                    local square = cid and entry.def:getFreeSquare()
                    if square and not square:isOutside() and not square:getZombie() then
                        local area = BWOAreas.Find(square)
                        if not (area and area.pop and #area.pop > 0) then
                            local x, y, z = square:getX(), square:getY(), square:getZ()
                            BanditServer.Spawner.Clan(player, {cid = cid, program = "Inhabitant", hostile = false, x = x, y = y, z = z, size = 1})
                            table.insert(all, {cid = cid, x = x, y = y, z = z})
                            table.insert(mine, {cid = cid, x = x, y = y, z = z})
                            missing = missing - 1
                            spawned = spawned + 1
                        end
                    end
                end
            end
        end
    end
    return spawned
end
