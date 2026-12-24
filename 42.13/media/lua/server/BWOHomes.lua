require "BWOUtils"
require "BWOWeek"
require "BWOStories"

-- Houses that matter: where the players live, and where somebody throws a party.
-- Also the changes that people make to the world; the client that runs them asks, the server checks and does it.
BWOHomes = BWOHomes or {}

BWOHomes.Register = function(kind, bdef, hours, music)
    local general = BWOGMD.Get().general
    general[kind] = general[kind] or {}
    local wa = general.wa or 0
    for i = #general[kind], 1, -1 do
        local h = general[kind][i]
        if h.x == bdef:getX() and h.y == bdef:getY() or h.till and h.till <= wa then table.remove(general[kind], i) end
    end
    table.insert(general[kind], {x = bdef:getX(), y = bdef:getY(), x2 = bdef:getX2(), y2 = bdef:getY2(), till = hours and wa + hours or nil, music = music})
    BWOGMD.Transmit()
end

-- red light bulbs, and beer in the fridge
local function decorate(bdef)
    local beers = 12 + ZombRand(10)
    for x = bdef:getX(), bdef:getX2() do
        for y = bdef:getY(), bdef:getY2() do
            local square = getCell():getGridSquare(x, y, 0)
            local objects = square and square:getRoom() and square:getObjects()
            for i = 0, objects and objects:size() - 1 or -1 do
                local object = objects:get(i)
                if instanceof(object, "IsoLightSwitch") then
                    if object:hasLightBulb() and object:getCanBeModified() then
                        object:setBulbItemRaw("Base.LightBulbRed")
                        object:setPrimaryR(1)
                        object:setPrimaryG(0)
                        object:setPrimaryB(0)
                        object:setActive(true)
                        object:syncCustomizedSettings(nil)
                    else
                        object:setActive(false)
                    end
                end
                local fridge = beers > 0 and object:getContainerByType("fridge")
                if fridge then
                    for _ = 1, beers do
                        local beer = fridge:AddItem("Base.BeerBottle")
                        if beer then sendAddItemToContainer(fridge, beer) end
                    end
                    beers = 0
                end
            end
        end
    end
end

-- a party in the biggest ground floor room of the house
BWOHomes.Party = function(player, bdef, intensity)
    local best, bestSize
    local defs = bdef:getRooms()
    for i = 0, defs:size() - 1 do
        local def = defs:get(i)
        local size = (def:getX2() - def:getX()) * (def:getY2() - def:getY())
        if def:getZ() == 0 and (not best or size > bestSize) then best, bestSize = def, size end
    end
    if not best then return nil end

    local points = {}
    for _ = 1, intensity do
        local square = best:getFreeSquare()
        if square then table.insert(points, {x = square:getX(), y = square:getY(), z = square:getZ()}) end
    end
    if #points == 0 then return nil end
    BanditServer.Spawner.Clan(player, {cid = Bandit.clanMap.Party, program = "Party", hostile = false, hostileP = false,
        spawnPoints = points, size = #points})

    local square = best:getFreeSquare()
    if square then
        square:AddWorldInventoryItem("Base.PizzaWhole", 0.6, 0.6, 0)
        for _ = 1, 6 do square:AddWorldInventoryItem("Base.BeerBottle", ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0) end
    end
    decorate(bdef)
    local mx, my = (best:getX() + best:getX2()) / 2, (best:getY() + best:getY2()) / 2
    -- every game plays the music by itself for as long as the party lasts (BWOWeekClient)
    BWOHomes.Register("parties", bdef, 5, {x = mx, y = my, song = "JukeboxParty" .. (1 + ZombRand(5))})
    return mx, my
end

-- planks go on the inside
BWOHomes.Board = function(object, planks)
    local count = 0
    for _, b in ipairs({object:getBarricadeOnSameSquare() or false, object:getBarricadeOnOppositeSquare() or false}) do
        if b then
            if b:isMetal() or b:isMetalBar() then return false end
            count = count + b:getNumPlanks()
        end
    end
    if count >= 4 then return false end
    local square = object:getSquare()
    local barricade = IsoBarricade.AddBarricadeToObject(object, square ~= nil and square:isOutside())
    if not barricade then return false end
    local before = barricade:getNumPlanks()
    for _ = 1, math.min(planks, 4 - count) do
        local plank = BanditCompatibility.InstanceItem("Base.Plank")
        plank:setCondition(100)
        barricade:addPlank(nil, plank)
    end
    if before == 0 then barricade:transmitCompleteItemToClients() else barricade:sendObjectChange(IsoObjectChange.STATE) end
    return true
end

local graffiti = {
    N = {{16, 17, 18}, {21, 22, 23}, {24, 25, 26}, {32, 33, 34}, {37, 38, 39}, {48, 49, 50}, {96, 97, 98}},
    W = {{2, 1, 0}, {5, 4, 3}, {43, 42, 41}, {46, 45, 44}, {58, 57, 56}, {76, 75, 74}, {82, 81, 80}, {93, 92, 91}},
}

BWOHomes.jobs = {
    Barricade = {programs = {Inhabitant = true}, run = function(square)
        if (BWOGMD.Get().general.wa or 0) <= BWOWeek.BARRICADE then return false end
        local objects = square:getObjects()
        for i = 0, objects:size() - 1 do
            local object = objects:get(i)
            if instanceof(object, "IsoWindow") or instanceof(object, "IsoDoor") and not object:IsOpen() then return BWOHomes.Board(object, 1) end
        end
        return false
    end},
    Trash = {programs = {Janitor = true}, run = function(square)
        local object = BWOWeek.JobObject(square, "Janitor")
        if not object then return false end
        square:transmitRemoveItemFromSquare(object)
        return true
    end},
    Mail = {programs = {Postal = true}, run = function(square)
        local object = BWOWeek.JobObject(square, "Postal")
        local box = object and object:getContainer()
        if not box or box:getCountType("Base.Newspaper") >= 3 then return false end
        local paper = box:AddItem("Base.Newspaper")
        if paper then sendAddItemToContainer(box, paper) end
        return paper ~= nil
    end},
    Graffiti = {programs = {Vandal = true}, run = function(square, args)
        local north = args.north == true
        if not BWOWeek.PaintableWall(square, north) then return false end
        local set = BanditUtils.Choice(north and graffiti.N or graffiti.W)
        for i = -1, 1 do
            local at = getCell():getGridSquare(square:getX() + (north and i or 0), square:getY() + (north and 0 or i), square:getZ())
            local wall = at and at:getWall(north)
            if wall then
                wall:addAttachedAnimSpriteByName("overlay_graffiti_wall_01_" .. set[i + 2])
                wall:transmitUpdatedSpriteToClients()
            end
        end
        return true
    end},
}

local function onClientCommand(module, command, player, args)
    if module ~= "BWOHomes" or type(args) ~= "table" then return end
    local job = BWOHomes.jobs[command]
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if not job or not args.id or not x or not y or not z then return end
    local cluster = GetBanditClusterData(args.id)
    local brain = cluster and cluster[args.id]
    if not brain or not brain.program or not job.programs[brain.program.name] then return end
    if BanditUtils.DistTo(player:getX(), player:getY(), x, y) > 120 then return end
    local square = getCell():getGridSquare(x, y, z)
    if square then job.run(square, args) end
end

if isServer() then
    Events.OnClientCommand.Add(onClientCommand)
end
