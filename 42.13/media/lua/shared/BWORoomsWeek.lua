require "BWORooms"
require "BWOWeek"

-- occupants per room, from the solo mod

BWORooms.GetRealRoomName = function(room)
    -- overwrites for buildings which are not zoned properly
    local name
    local building = room:getBuilding()
    if building:containsRoom("firestorage") then
        name = "firestorage"
    elseif building:containsRoom("church") then
        name = "church"
    elseif building:containsRoom("stripclub") then
        name = "stripclub"
    elseif building:containsRoom("bar") then
        name = "bar"
    else
        name = room:getName()
    end
    return name
end

BWORooms.Get = function(room)

    local name = BWORooms.GetRealRoomName(room)

    local data = BWORooms.tab[name]
    if data then data.name = name end
    return data
end

BWORooms.GetRoomMaxPop = function(room)
    local size = BWORooms.GetRoomSize(room)
    size = size * BWORooms.GetRoomPopMod(room)
    if size < 20 then
        return 1
    else
        return math.floor(size / 20)
    end
end

BWORooms.GetRoomPopMod = function(room)
    local popMod = 1
    local gameTime = getGameTime()
    local hour = gameTime:getHour()
    local minute = gameTime:getMinutes()
    local building = room:getBuilding()
    local roomName = room:getName()
    
    if BWORooms.IsResidential(building) then 
        if hour < 6 then
            popMod = 0.9
        elseif hour < 17 then
            popMod = 0.5
        elseif hour < 19 then
            popMod = 0.6
        elseif hour < 21 then
            popMod = 0.7
        else
            popMod = 0.8
        end
    elseif BWORooms.IsStorage(room) then
        popMod = 0.5
    elseif BWORooms.IsShop(room) then
        if hour < 7 then
            popMod = 0
        elseif hour < 10 then
            popMod = 1.5
        elseif hour < 19 then
            popMod = 2.0
        elseif hour < 20 then
            popMod = 1.75
        else
            popMod = 0
        end

    elseif BWORooms.IsRestaurant(room) then
        if hour < 8 then
            popMod = 0
        elseif hour < 12 then
            popMod = 2
        elseif hour < 14 then
            popMod = 2.5
        elseif hour < 19 then
            popMod = 2
        elseif hour < 23 then
            popMod = 2.5
        elseif hour < 24 then
            popMod = 1
        end
        if BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) >= 2 then
            popMod = popMod * 0.5
        end
    elseif BWORooms.IsEmpty(room) then
        popMod = 0
    elseif BWORooms.IsMedical(room) then
        if BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) == 1 then
            popMod = 1.5
        elseif BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) == 2 then
            popMod = 3
        elseif BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) == 3 then
            popMod = 4
        elseif BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) == 4 then
            popMod = 4.5
        end

    elseif roomName == "church" or roomName == "classroom" then
        if hour < 6 then
            popMod = 0
        elseif hour < 18 then
            popMod = 2
        else
            popMod = 0
        end
        if BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) >= 2 then
            popMod = popMod * 2
        end
    elseif roomName == "hall" then
        popMod = 0.2
    end
    return popMod
end

-- a home: a small building with a bedroom, a bathroom and a kitchen; remembered per building
local residential = {}
BWORooms.IsResidential = function(building)
    local def = building:getDef()
    local key = def:getX() .. "-" .. def:getY()
    if residential[key] == nil then
        residential[key] = def:getRooms():size() <= 30 and building:containsRoom("bedroom")
            and building:containsRoom("bathroom") and building:containsRoom("kitchen") or false
    end
    return residential[key]
end
