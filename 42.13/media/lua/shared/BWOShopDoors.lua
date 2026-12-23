require "BWOUtils"
require "BWOWeek"
require "BWORoomsWeek"

-- Shops and restaurants lock up at closing time. The server and every client follow the same clock,
-- so they agree without messages. A door is only touched when its shop opens or closes.
BWOShopDoors = BWOShopDoors or {}

local state = {}
local RANGE = 60

BWOShopDoors.IsOpen = function(room)
    local hour = getGameTime():getHour()
    if BWORooms.IsShop(room) then return hour >= 8 and hour < 21 end
    if BWORooms.IsRestaurant(room) then return hour >= 8 end
    return true
end

local function apply(square, open)
    local door = square and square:getIsoDoor()
    if not door or not door:isExterior() then return end
    local key = square:getX() .. "-" .. square:getY() .. "-" .. square:getZ()
    if state[key] == open then return end
    if open then
        door:setLockedByKey(false)
        door:setLocked(false)
    else
        if door:IsOpen() then return end
        door:setLockedByKey(true)
    end
    state[key] = open
end

BWOShopDoors.Update = function()
    local general = BWOGMD.Get().general
    if not general or not general.gameStarted or (general.wa or 0) >= 128 then return end
    local players
    if isServer() then players = BWOUtils.GetAllPlayers() else players = {getSpecificPlayer(0)} end
    if #players == 0 then return end
    local cell = getCell()
    local rooms = cell:getRoomList()
    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i)
        local def = room and room:getRoomDef()
        if def and def:getZ() == 0 and (BWORooms.IsShop(room) or BWORooms.IsRestaurant(room)) then
            local x1, y1, x2, y2 = def:getX(), def:getY(), def:getX2(), def:getY2()
            local near = false
            for p = 1, #players do
                if BanditUtils.DistTo((x1 + x2) / 2, (y1 + y2) / 2, players[p]:getX(), players[p]:getY()) < RANGE then near = true end
            end
            if near then
                local open = BWOShopDoors.IsOpen(room)
                for x = x1, x2 do
                    apply(cell:getGridSquare(x, y1, 0), open)
                    apply(cell:getGridSquare(x, y2, 0), open)
                end
                for y = y1, y2 do
                    apply(cell:getGridSquare(x1, y, 0), open)
                    apply(cell:getGridSquare(x2, y, 0), open)
                end
            end
        end
    end
end

Events.EveryOneMinute.Add(BWOShopDoors.Update)
