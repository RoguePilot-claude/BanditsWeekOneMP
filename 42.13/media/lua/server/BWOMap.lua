require "AAABWOSquares"
BWOMap = BWOMap or {}

local lightPairs             -- [name of a tile] = its old and new name
local NO_LIGHT = {}
local clearObjects = function(square)
    local objects = square:getObjects()
    local destroyList = {}
    local legalSprites = {}
    table.insert(legalSprites, "fencing_01_88")
    table.insert(legalSprites, "fencing_01_90")
    table.insert(legalSprites, "fencing_01_90")
    table.insert(legalSprites, "fencing_01_91")
    table.insert(legalSprites, "carpentry_02_13")
    table.insert(legalSprites, "carpentry_02_12")
    table.insert(legalSprites, "fencing_01_96")
    table.insert(legalSprites, "location_community_park_01_44")

    for i=0, objects:size()-1 do
        local object = objects:get(i)
        if object then
            local sprite = object:getSprite()
            if sprite then 
                local spriteName = sprite:getName()
                local spriteProps = sprite:getProperties()

                local isSolidFloor = spriteProps:has(IsoFlagType.solidfloor)
                local isAttachedFloor = spriteProps:has(IsoFlagType.attachedFloor)
                local isWall = object:isWall()

                isLegalSprite = false
                --[[
                for _, sp in pairs(legalSprites) do
                    if sp == spriteName then
                        isLegalSprite = true
                        break
                    end
                end
                ]]

                if not isSolidFloor and not isLegalSprite and not isWall then
                    table.insert(destroyList, object)
                end
            end
        end
    end

    for k, obj in pairs(destroyList) do
        square:transmitRemoveItemFromSquare(obj)
        square:RecalcProperties()
        square:RecalcAllWithNeighbours(true)
        square:setSquareChanged()
    end
end

local addObject = function(square, objectList)
    for _, sprite in pairs(objectList) do
        local obj = IsoObject.new(square, sprite, "")
        square:AddSpecialObject(obj)
        obj:transmitCompleteItemToClients()
    end
    -- print ("[BWO] Added " .. #objectList .. " objects to square " .. square:getX() .. ", " .. square:getY() .. ", " .. square:getZ())
end

local addFire = function(square, objectList)
    for _, sprite in pairs(objectList) do
        local obj = IsoFireplace.new(getCell(), square, getSprite(sprite))
        square:AddSpecialObject(obj)
        obj:addFuel(100)
        obj:setLit(true)
        obj:transmitCompleteItemToClients()
        square:setSquareChanged()
    end
end

local clearAttachments = function(square)
    local objects = square:getObjects()
    for i=0, objects:size()-1 do
        local object = objects:get(i)
        if object then
            object:setAttachedAnimSprite(ArrayList.new())
        end
    end
    square:setSquareChanged()
end

local addAttachment = function(square, attachmentList)
    local floor = square:getFloor()
    for _, sprite in pairs(attachmentList) do
        floor:getAttachedAnimSprite():add(getSprite(sprite):newInstance())
    end
    floor:transmitUpdatedSpriteToClients()
    square:setSquareChanged()
    -- print ("[BWO] Added " .. #attachmentList .. " attachments to square " .. square:getX() .. ", " .. square:getY() .. ", " .. square:getZ())
end

-- Thousands of squares load at once when somebody drives, so an ordinary one must cost next to nothing.
local columns                -- the x of every square that gets something of ours
local function findColumns()
    columns = {}
    for _, list in ipairs({BWOMap.map, BWOMap.att, BWOMap.fire}) do
        for id in pairs(list) do columns[tonumber(string.match(id, "^(%d+)"))] = true end
    end
end

local processSquare = function(square)
    if isClient() then return end
    if not columns then findColumns() end

    local x = square:getX()
    if columns[x] then
        local id = x .. "-" .. square:getY() .. "-" .. square:getZ()
        local map, att, fire = BWOMap.map, BWOMap.att, BWOMap.fire
        if map[id] then
            clearObjects(square)
            addObject(square, map[id])
            map[id] = nil
        end
        if att[id] then
            clearAttachments(square)
            addAttachment(square, att[id])
            att[id] = nil
        end
        if fire[id] then
            clearObjects(square)
            addFire(square, fire[id])
            fire[id] = nil
        end
    end

    -- a traffic light never stands on a square with nothing but a floor
    local objects = square:getObjects()
    if objects:size() < 2 then return end
    local cell, y, z = square:getCell(), nil, nil
    if not lightPairs then
        lightPairs = {}
        for old, new in pairs(BWOMap.trafficLights) do
            lightPairs[old] = {[old] = new}
            lightPairs[new] = {[old] = new}
        end
    end
    for i=0, objects:size()-1 do
        local object = objects:get(i)

        -- traffic lights
        local sprite = object:getSprite()
        if sprite then
            local name = sprite:getName()

            -- replace if needed and register
            for old, new in pairs(name and lightPairs[name] or NO_LIGHT) do
                local register = false
                y, z = square:getY(), square:getZ()
                if name == old  then
                    if isClient() then
                        sledgeDestroy(object)
                    else
                        square:transmitRemoveItemFromSquare(object)
                    end
                    
                    local sprite = getSprite(new)
                    local ls = IsoClothingDryer.new(cell, square, sprite)
                    square:AddSpecialObject(ls)
                    square:setSquareChanged()

                    local genSquare = cell:getOrCreateGridSquare(x, y, -2)
                    if genSquare and genSquare:getChunk() then
                        local generator = genSquare:getGenerator()
                        if not generator then
                            local genItem = BanditCompatibility.InstanceItem("Base.Generator_Old")
                            local generator = IsoGenerator.new(genItem, cell, genSquare)
                            generator:setCondition(100)
                            generator:setFuel(100)
                            generator:setConnected(true)
                            cell:addToProcessIsoObjectRemove(generator)

                            -- local props = generator:getProperties()
                            -- props:set("GeneratorSound", "silenced")
                        end
                    end

                    register = true
                end

                -- its already replaced, ensure registration
                if name == new then
                    register = true
                end

                if register then
                    if BWOLights then BWOLights.Add(x, y, z, {oscillator = 20}) end
                    break
                end
            end
        end
    end
end

if not isClient() then BWOSquareLine.AddEvery(processSquare) end
