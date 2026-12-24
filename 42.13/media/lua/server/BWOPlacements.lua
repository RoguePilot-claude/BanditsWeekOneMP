-- small building helpers the events use
BanditBaseGroupPlacements, BanditBasePlacements = BanditBaseGroupPlacements or {}, BanditBasePlacements or {}
function BanditBasePlacements.IsoObject(sprite, x, y, z)
    local square = getCell():getGridSquare(x, y, z)
    if not square then return nil end
    local object = IsoObject.new(square, sprite, "")
    square:AddTileObject(object)
    if isServer() then object:transmitCompleteItemToClients() end
    return object
end
function BanditBaseGroupPlacements.ClearSpace(x, y, z, w, h)
    for sx = x, x + w do for sy = y, y + h do
        local square = getCell():getGridSquare(sx, sy, z)
        local objects = square and square:getObjects()
        for i = objects and objects:size() - 1 or -1, 0, -1 do
            local o = objects:get(i)
            local sprite = o:getSprite()
            if sprite and not (sprite:getProperties() and sprite:getProperties():has(IsoFlagType.solidfloor)) then
                if isServer() then square:transmitRemoveItemFromSquare(o) else square:RemoveTileObject(o) end
            end
        end
    end end
end
function BanditBaseGroupPlacements.Junk(x, y, z, w, h, chance)
    for sx = x, x + w do for sy = y, y + h do
        if ZombRand(100) < chance then
            local square = getCell():getGridSquare(sx, sy, z)
            if square and square:isFree(false) then BanditBasePlacements.IsoObject("trash_01_" .. ZombRand(50), sx, sy, z) end
        end
    end end
end
BanditServer.Commands.BaseUpdate = BanditServer.Commands.BaseUpdate or function() end
