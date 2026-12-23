require "BWOWeek"

-- What street workers look for. Used by the client that runs them and by the server that checks.
BWOWeek.BARRICADE = 72      -- after this hour people board up their homes

local MAILBOX = {street_decoration_01_18 = true, street_decoration_01_19 = true, street_decoration_01_20 = true, street_decoration_01_21 = true}
local NAMES = {Janitor = "Trash", Gardener = "Flowerbed"}

BWOWeek.JobObject = function(square, program)
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local sprite = object:getSprite()
        if sprite then
            if program == "Postal" then
                if MAILBOX[sprite:getName() or ""] and object:getContainer() then return object end
            else
                local props = sprite:getProperties()
                if props:has("CustomName") and props:get("CustomName") == NAMES[program] then return object end
            end
        end
    end
    return nil
end

-- three plain wall pieces in a row without anything painted on them
BWOWeek.PaintableWall = function(square, north)
    if not square:isOutside() then return false end
    for i = -1, 1 do
        local at = getCell():getGridSquare(square:getX() + (north and i or 0), square:getY() + (north and 0 or i), square:getZ())
        local wall = at and at:getWall(north)
        local sprite = wall and wall:getSprite()
        if not sprite then return false end
        local props = sprite:getProperties()
        for _, flag in ipairs({IsoFlagType.WallNTrans, IsoFlagType.WallWTrans, IsoFlagType.WindowN, IsoFlagType.WindowW,
                               IsoFlagType.DoorWallN, IsoFlagType.DoorWallW, IsoFlagType.WallSE}) do
            if props:has(flag) then return false end
        end
        local attached = wall:getAttachedAnimSprite()
        for k = 0, attached and attached:size() - 1 or -1 do
            local name = attached:get(k):getName() or ""
            if string.find(name, "graffiti", 1, true) or string.find(name, "message", 1, true) then return false end
        end
    end
    return true
end
