require "BWOUtils"
require "BWOWeek"
require "BWOServerEvents"

-- Events of the full week that the multiplayer mod did not have, ported from the
-- solo mod. Same rules as BWOServerEvents.lua: the server decides, then tells
-- every player with sendServerCommand("Events", ...).

local function sendAll(command, params)
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local args = {}
        for k, v in pairs(params) do args[k] = v end
        args.pid = players[i]:getOnlineID()
        sendServerCommand("Events", command, args)
    end
end
BWOServerEvents.SendAll = sendAll

local function marker(icon, desc, x, y, color, time)
    sendAll("Marker", {icon = icon, desc = desc, cx = x, cy = y, r = color.r, g = color.g, b = color.b, time = time or 3600})
end

local RED = {r = 1, g = 0, b = 0}
local GREEN = {r = 0, g = 1, b = 0}
local PINK = {r = 1, g = 0.7, b = 0.8}

-- runs fn once per player group, for a random member
local function forGroups(fn)
    local groups = BWOUtils.GetPlayerGroups()
    for i = 1, #groups do
        fn(BanditUtils.Choice(groups[i]), groups[i])
    end
end

-- params: on
BWOServerEvents.SetHydroPower = function(params)
    local on = params.on and true or false
    BWOGMD.Get().general.power = on
    BWOWeek.ApplyPower(on)
    BWOGMD.Transmit()
end

-- params: len
BWOServerEvents.WeatherStorm = function(params)
    getClimateManager():triggerCustomWeatherStage(WeatherPeriod.STAGE_STORM, params.len or 1440)
end

BWOServerEvents.Start = function(params)
    BWOServerEvents.SetHydroPower({on = true})
end

-- the solo mod marks the player's house as a base here; residents respect it
BWOServerEvents.BuildingHome = function(params)
    local done = {}
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local building = players[i]:getBuilding()
        if building then
            local def = building:getDef()
            local key = def:getX() .. "-" .. def:getY()
            if not done[key] then
                done[key] = true
                BanditServer.Commands.BaseUpdate(players[i], {x = def:getX(), y = def:getY(), x2 = def:getX2(), y2 = def:getY2()})
            end
        end
    end
    TransmitBanditModData()
end

BWOServerEvents.ChopperFliers = function(params)
    if not BWOWeek.Option("EventFinalSolution", true) then return end
    BWOServerEvents.ChopperAlert({name = "heli2", sound = "BWOChopperCDC2", dir = 90, speed = 1.7})
    forGroups(function(player)
        local at = {x = math.floor(player:getX()), y = math.floor(player:getY())}
        BWOEventGenerator.AddSequence({
            {{"ChopperFliersStage2", at}, 9000}, {{"ChopperFliersStage2", at}, 11000}, {{"ChopperFliersStage2", at}, 12600},
        })
    end)
end

-- params: x, y
BWOServerEvents.ChopperFliersStage2 = function(params)
    if not params.x or not params.y then return end
    local cell = getCell()
    for _ = 1, 130 do
        local x, y = params.x - 60 + ZombRand(121), params.y - 60 + ZombRand(121)
        for z = 7, 0, -1 do
            local square = cell:getGridSquare(x, y, z)
            if square and square:isOutside() and square:getFloor() then
                local item = BanditCompatibility.InstanceItem("Base.Flier")
                if item then
                    item:setName("Flier: CDC URGENT PUBLIC NOTICE")
                    local md = item:getModData()
                    md.printMedia = {id = "CDC1", info = "Print_Media_CDC1_info", text = "Print_Text_CDC1_info", title = "Print_Media_CDC1_title"}
                    square:AddWorldInventoryItem(item, ZombRandFloat(0.2, 0.8), ZombRandFloat(0.2, 0.8), 0)
                end
                break
            end
        end
    end
end

BWOServerEvents.Entertainer = function(params)
    forGroups(function(player)
        local points = BWOUtils.GenerateSpawnPoints(player:getX(), player:getY(), 0, ZombRand(28, 35), 1)
        if #points == 0 then return end
        BanditServer.Spawner.Clan(player, {cid = Bandit.clanMap.Priest, program = "Entertainer", occupation = "Priest",
            size = 1, hostile = false, hostileP = false, x = points[1].x, y = points[1].y, z = points[1].z})
        marker("media/ui/cross.png", "Preacher", points[1].x, points[1].y, PINK)
    end)
end

-- params: roomName, intensity
BWOServerEvents.BuildingParty = function(params)
    local intensity = params.intensity or 8
    forGroups(function(player)
        local px, py = player:getX(), player:getY()
        local rooms = getCell():getRoomList()
        local list, seen = {}, {}
        for i = 0, rooms:size() - 1 do
            local room = rooms:get(i)
            local def = room:getRoomDef()
            local building = room:getBuilding()
            if def and building and room:getName() == (params.roomName or "bedroom") then
                local bdef = building:getDef()
                local key = bdef:getKeyId()
                local dist = BanditUtils.DistTo(px, py, (bdef:getX() + bdef:getX2()) / 2, (bdef:getY() + bdef:getY2()) / 2)
                if not seen[key] and building ~= player:getBuilding() and dist > 20 and dist < 80 then
                    seen[key] = true
                    table.insert(list, bdef)
                end
            end
        end
        if #list == 0 then return end
        local bdef = BanditUtils.Choice(list)

        -- the party is in the biggest ground floor room
        local best, bestSize
        local defs = bdef:getRooms()
        for i = 0, defs:size() - 1 do
            local def = defs:get(i)
            local size = (def:getX2() - def:getX()) * (def:getY2() - def:getY())
            if def:getZ() == 0 and (not best or size > bestSize) then best, bestSize = def, size end
        end
        if not best then return end

        local points = {}
        for _ = 1, intensity do
            local square = best:getFreeSquare()
            if square then table.insert(points, {x = square:getX(), y = square:getY(), z = square:getZ()}) end
        end
        if #points == 0 then return end
        BanditServer.Spawner.Clan(player, {cid = Bandit.clanMap.Party, program = "Party", hostile = false, hostileP = false,
            spawnPoints = points, size = #points})

        local square = best:getFreeSquare()
        if square then
            square:AddWorldInventoryItem("Base.PizzaWhole", 0.6, 0.6, 0)
            for _ = 1, 6 do square:AddWorldInventoryItem("Base.BeerBottle", ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0) end
        end

        local mx, my = (best:getX() + best:getX2()) / 2, (best:getY() + best:getY2()) / 2
        sendAll("WorldSound", {cx = mx, cy = my, cz = 0, sound = "JukeboxParty" .. (1 + ZombRand(5)), volume = 1})
        marker("media/ui/concert.png", "Party", mx, my, PINK)
    end)
end

-- params: cnt, x, y (offset from the player)
BWOServerEvents.Horde = function(params)
    local cnt = math.floor((params.cnt or 100) * BWOWeek.Option("HordeMultiplier", 1))
    local ox, oy = params.x or 45, params.y or 45
    forGroups(function(player)
        local at = {pid = player:getOnlineID(), x = player:getX() + ox, y = player:getY() + oy}
        local sequence = {}
        -- in batches, so the server does not stall on 100 spawns in one tick
        for i = 1, math.ceil(cnt / 10) do
            table.insert(sequence, {{"HordeBatch", {pid = at.pid, x = at.x, y = at.y, cnt = 10}}, i})
        end
        BWOEventGenerator.AddSequence(sequence)
    end)
end

-- params: pid, x, y, cnt
BWOServerEvents.HordeBatch = function(params)
    if not params.x or not params.y then return end
    local player = BWOUtils.GetPlayerById(params.pid)
    local outfits = {"Generic01", "Generic02", "Generic03", "Generic04", "Generic05", "Classy", "Student", "Student", "Teacher", "Police", "Young", "Tourist"}
    for _ = 1, params.cnt or 10 do
        local x, y = params.x + ZombRand(-5, 6), params.y + ZombRand(-5, 6)
        if getCell():getGridSquare(x, y, 0) then
            local list = BanditCompatibility.AddZombiesInOutfit(x, y, 0, BanditUtils.Choice(outfits), 51, false, false, false, false, false, false, 1)
            if player and list then
                for i = 0, list:size() - 1 do
                    list:get(i):pathToLocationF(player:getX(), player:getY(), player:getZ())
                end
            end
        end
    end
    if player then
        addSound(player, math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ()), 100, 100)
    end
end

BWOServerEvents.protests = {
    {10590, 10670}, {10590, 9172}, {10590, 9737}, {10653, 9940}, {10740, 10340}, {10760, 10160}, {10634, 10431}, -- muldraugh
    {12160, 6900}, {12050, 6883}, {11955, 6805}, {11927, 6893}, {11933, 6871}, {11109, 6898}, {11920, 6963}, -- west point
    {6992, 5468}, {6399, 5427}, {6381, 5283}, {6090, 5280}, {6545, 5261}, {5881, 5445}, -- riverside
    {8100, 11740}, {8100, 11645}, {8093, 11363}, {8313, 15583}, -- rosewood
    {10362, 12416}, {10007, 12692}, {10326, 12768}, -- march ridge
    {12611, 1522}, {12506, 1800}, {12964, 1357}, {13790, 2560}, {13220, 3105}, {12500, 1571}, -- louisville
}

BWOServerEvents.ProtestAll = function(params)
    local gmd = BWOGMD.Get()
    gmd.protests = {}
    for _, p in ipairs(BWOServerEvents.protests) do
        table.insert(gmd.protests, {x = p[1], y = p[2], z = 0})
        marker("media/ui/protests.png", "Protests", p[1], p[2], GREEN, 28800)
        -- a crowd appears once somebody is near
        BWOPlaceEvents.Add({phase = "Protest", x = p[1], y = p[2], z = 0})
    end
    BWOGMD.Transmit()
end

BWOServerEvents.SetupNukes = function(params)
    local gmd = BWOGMD.Get()
    gmd.nukes = {}
    for _, n in ipairs({
        {10800, 9800, 700}, {10040, 12760, 700}, {8160, 11550, 700}, {7267, 8320, 700}, {6350, 5430, 700},
        {11740, 6900, 700}, {646, 9734, 600}, {12980, 2256, 1200}, {2060, 5930, 700}, {2336, 14294, 800},
    }) do
        table.insert(gmd.nukes, {x = n[1], y = n[2], r = n[3]})
    end
    BWOGMD.Transmit()
end

BWOServerEvents.SetupPlaceEvents = function(params)
    BWOPlaceEvents.Setup()
end

-- every city is hit; players inside a blast radius get the full effect, others see a distant flash
BWOServerEvents.FinalSolution = function(params)
    if not BWOWeek.Option("EventFinalSolution", true) then return end
    local gmd = BWOGMD.Get()
    if not gmd.nukes or #gmd.nukes == 0 then return end
    -- from here on the launch computer is useless
    gmd.general.launched = true
    BWOGMD.Transmit()

    sendAll("PlayerSound", {sound = "BWOMusicOutro"})
    local sequence = {{{"WeatherStorm", {len = 1440}}, 1000}}
    local delay = 100
    for i = 1, #gmd.nukes do
        local nuke = gmd.nukes[i]
        local hit = false
        local players = BWOUtils.GetAllPlayers()
        for j = 1, #players do
            if BWOUtils.IsInCircle(players[j]:getX(), players[j]:getY(), nuke.x, nuke.y, nuke.r) then hit = true end
        end
        if hit then
            table.insert(sequence, {{"Nuke", nuke}, 50000})
        else
            table.insert(sequence, {{"Nuke", nuke}, delay})
            delay = delay + 4000 + ZombRand(10000)
        end
    end
    BWOEventGenerator.AddSequence(sequence)
end

-- somebody used the launch computer in the military base in time
BWOServerEvents.StopNukes = function(params)
    if not BWOWeek.CanStopNukes() then return end
    local gmd = BWOGMD.Get()
    gmd.nukes = {}
    gmd.general.nukesStopped = true
    BWOGMD.Transmit()
    print("[BWO] launch sequence disabled by a player")
    sendAll("NukesStopped", {name = params.name})
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOWeek" or command ~= "StopNukes" then return end
    if player:isAlive() and BWOWeek.AtLaunchComputer(player:getX(), player:getY(), player:getZ(), 4) then
        BWOServerEvents.StopNukes({name = player:getUsername()})
    end
end

if isServer() then
    Events.OnClientCommand.Remove(onClientCommand)
    Events.OnClientCommand.Add(onClientCommand)
end

-- params: x, y, r
BWOServerEvents.Nuke = function(params)
    if not params.x or not params.y or not params.r then return end
    local gmd = BWOGMD.Get()
    gmd.general.nuked = true
    BWOGMD.Transmit()

    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local player = players[i]
        local px, py = player:getX(), player:getY()
        local inside = BWOUtils.IsInCircle(px, py, params.x, params.y, params.r)
        sendServerCommand("Events", inside and "Nuke" or "NukeDist", {pid = player:getOnlineID(), cx = params.x, cy = params.y})
        if inside then BWOWeekServer.BurnArea(math.floor(px), math.floor(py), 80) end
    end

    local zombies = getCell():getZombieList()
    for i = zombies:size() - 1, 0, -1 do
        local zombie = zombies:get(i)
        if zombie:getZ() >= 0 and BWOUtils.IsInCircle(zombie:getX(), zombie:getY(), params.x, params.y, params.r) then
            zombie:SetOnFire()
        end
    end
end

-- a suicide bomber reached a crowd; the client that runs the NPC reports it
-- params: x, y
BWOServerEvents.ExplodeAt = function(params)
    if not params.x or not params.y then return end
    local x, y = math.floor(params.x), math.floor(params.y)
    BWOUtils.Explode(x, y, 0)
    sendAll("PlaneCrashPart", {cx = x, cy = y, cz = 0})
end
