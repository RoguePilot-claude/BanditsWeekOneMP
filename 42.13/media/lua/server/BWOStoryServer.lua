require "BWOUtils"
require "BWOWeek"
require "BWOStories"
require "BWOHomes"
require "BWOBody"

-- Starting stories: picks the place and time, gives everybody their things and brings the first people in.
BWOStoryServer = BWOStoryServer or {}

local function give(player, itemType, container)
    local item = BanditCompatibility.InstanceItem(itemType)
    if not item then return nil end
    if container then
        container:AddItem(item)
    else
        player:getInventory():AddItem(item)
    end
    return item
end

-- players only see items once they are sent, a bag together with what is in it
local function send(player, item)
    if item then sendAddItemToContainer(player:getInventory(), item) end
    return item
end

local function hold(player, item, both)
    if not item then return end
    player:setPrimaryHandItem(item)
    if both then player:setSecondaryHandItem(item) end
    sendEquip(player)
end

local function rifle(player)
    hold(player, send(player, give(player, "Base.AssaultRifle")), true)
    for _ = 1, 6 do
        local clip = give(player, "Base.556Clip")
        if clip then
            clip:setCurrentAmmoCount(clip:getMaxAmmo())
            send(player, clip)
        end
    end
end

local function spawn(player, x, y, z, size, program, cid, extra)
    local args = {cid = cid, size = size, program = program, x = x, y = y, z = z, hostile = false, hostileP = false}
    for k, v in pairs(extra or {}) do args[k] = v end
    BanditServer.Spawner.Clan(player, args)
end

-- people in some rooms of a building, on every floor
local function fill(player, bdef, max)
    local defs, rooms = bdef:getRooms(), {}
    for i = 0, defs:size() - 1 do table.insert(rooms, defs:get(i)) end
    local count = 0
    while #rooms > 0 and count < max do
        local def = table.remove(rooms, ZombRand(#rooms) + 1)
        local square = def:getFreeSquare()
        local rnd = ZombRand(20)
        if square and rnd < 6 and rnd > 0 then
            local police = rnd == 1
            local size = police and 2 or 1 + ZombRand(5)
            spawn(player, square:getX(), square:getY(), square:getZ(), size, "BanditSimple", police and Bandit.clanMap.PoliceBlue or Bandit.clanMap.Office)
            count = count + size
        end
    end
    return count
end

-- share: how many of a group of the given size belong to this player
local function share(total, players) return math.max(math.floor(total / #players + 0.5), 1) end

local starts = {}

starts.drunk = {each = function(player)
    BWOBody.Set(player, CharacterStat.INTOXICATION, 80)
    BWOBody.Set(player, CharacterStat.THIRST, 0.9)
    BWOBody.Set(player, CharacterStat.FOOD_SICKNESS, 25)
    sendServerCommand(player, "Events", "StoryBody", {pid = player:getOnlineID(), headache = 92, stagger = true})
end, once = function(player)
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    for _, junk in ipairs({{"Base.BeerEmpty", 12}, {"Base.BeerCanEmpty", 10}}) do
        for _ = 1, junk[2] do
            local square = getCell():getGridSquare(px - 3 + ZombRand(7), py - 3 + ZombRand(7), pz)
            if square and square:getRoom() then square:AddWorldInventoryItem(junk[1], ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0) end
        end
    end
end}

starts.party = {each = function(player)
    BWOBody.Set(player, CharacterStat.INTOXICATION, 55)
end}

starts.money = {each = function(player)
    local case = give(player, "Base.Briefcase")
    if not case then return end
    for _ = 1, 1000 do give(player, "Base.Money", case:getItemContainer()) end
    send(player, case)
    player:setSecondaryHandItem(case)
    sendEquip(player)
end}

starts.hiker = {each = function(player)
    local bag = give(player, "Base.Bag_BigHikingBag")
    if not bag then return end
    for _, itemType in ipairs({"Base.Bread", "Base.Pot", "Base.Book", "Base.Pillow", "Base.KnifePocket", "Base.Sausage", "Base.WaterBottle",
        "Base.Socks_Long", "Base.ToiletPaper", "Base.HandTorch", "Base.HandAxe_Old", "Base.Lighter", "Base.Tweezers", "Base.SutureNeedle",
        "Base.SutureNeedle", "Base.SutureNeedle", "Base.Bandage", "Base.Bandage", "Base.Bandage"}) do
        give(player, itemType, bag:getItemContainer())
    end
    send(player, bag)
    player:setSecondaryHandItem(bag)
    sendEquip(player)
end, once = function(player)
    for i = 0, 7 do
        BanditBasePlacements.IsoObject("camping_04_" .. (112 + math.floor(i / 2) + (i % 2) * 4), 11783 + math.floor(i / 2), 6608 + i % 2, 0)
    end
    BanditBasePlacements.IsoObject("camping_01_6", 11788, 6608, 0)
end}

starts.bandit = {each = function(player, players)
    rifle(player)
    -- spread out, because one spot has no room for the whole crew
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local left, tries = share(24, players), 0
    while left > 0 and tries < 400 do
        tries = tries + 1
        local x, y = px - 10 + ZombRand(21), py - 10 + ZombRand(21)
        local square = getCell():getGridSquare(x, y, pz)
        if square and square:isFree(false) then
            spawn(player, x, y, pz, 1, "Companion", Bandit.clanMap.CriminalClassy, {loyal = true, permanent = true})
            left = left - 1
        end
    end
end}

starts.swat = {each = function(player, players)
    for _, itemType in ipairs({"Base.Belt2", "Base.Glasses_SafetyGoggles", "Base.Hat_SWAT", "Base.Boilersuit_SWAT", "Base.Vest_BulletSWAT", "Base.Shoes_ArmyBoots"}) do
        local item = send(player, give(player, itemType))
        if item then
            player:setWornItem(item:getBodyLocation(), item)
            sendClothing(player, item:getBodyLocation(), item)
        end
    end
    rifle(player)
    spawn(player, 12565, 1535, 0, share(8, players), "Companion", Bandit.clanMap.SWAT)
end, once = function(player)
    local building = getCell():getGridSquare(12554, 1534, 0):getBuilding()
    if not building then return end
    local bdef = building:getDef()
    local x1, y1, x2, y2 = bdef:getX(), bdef:getY(), bdef:getX2(), bdef:getY2()
    local boarded = 0
    for x = x1 - 1, x2 + 1 do
        for y = y1 - 1, y2 + 1 do
            local square = getCell():getGridSquare(x, y, 0)
            local objects = square and square:getObjects()
            for i = 0, objects and objects:size() - 1 or -1 do
                local object = objects:get(i)
                if instanceof(object, "IsoWindow") and BWOHomes.Board(object, 2 + ZombRand(3)) then boarded = boarded + 1 end
            end
        end
    end
    print("[BWO] city hall: " .. boarded .. " windows boarded")
    local function area(count, z, cid)
        for _ = 1, count do
            spawn(player, x1 + 10 + ZombRand(math.max(x2 - x1 - 20, 1)), y1 + 10 + ZombRand(math.max(y2 - y1 - 20, 1)), z, 1, "BanditSimple", cid)
        end
    end
    area(16, 1, Bandit.clanMap.Office)
    area(9, 0, Bandit.clanMap.PoliceBlue)
    area(6, 1, Bandit.clanMap.PoliceBlue)
    local px, py, pid = 12554, 1534, player:getOnlineID()
    local waves, delay = {}, 100
    for _, w in ipairs({{12582, 1533, 20}, {12583, 1533, 30}, {12588, 1533, 50}, {px + 25, py, 35}, {px + 25, py + 10, 30}, {px + 25, py - 10, 25},
        {px - 25, py - 10, 20}, {px - 25, py, 20}, {px - 25, py + 10, 20}, {px + 30, py + 15, 20}, {px + 30, py - 15, 20}}) do
        local left = math.floor(w[3] * BWOWeek.Option("HordeMultiplier", 1))
        while left > 0 do
            table.insert(waves, {{"HordeBatch", {pid = pid, x = w[1], y = w[2], cnt = math.min(left, 10)}}, delay})
            left, delay = left - 10, delay + 150
        end
    end
    BWOEventGenerator.AddSequence(waves)
end}

starts.tower = {each = function(player, players)
    hold(player, send(player, give(player, "Base.Axe")))
    spawn(player, 12715, 1609, 12, share(10, players), "Companion", Bandit.clanMap.Office)
end, once = function(player)
    local square = getCell():getGridSquare(12715, 1609, 11)
    local building = square and square:getBuilding()
    if building then print("[BWO] tower: " .. fill(player, building:getDef(), 70) .. " people on the floors below") end
end}

-- the closest house with a living room, read from the map data, so it works before the place is loaded
local function findHome(x, y)
    local grid = getWorld():getMetaGrid()
    for r = 0, 120, 3 do
        for dx = -r, r, 3 do
            for dy = -r, r, math.abs(dx) == r and 3 or math.max(2 * r, 1) do
                local bdef = grid:getBuildingAt(x + dx, y + dy)
                if bdef and bdef:getRooms():size() <= 30 and bdef:containsRoom("bedroom") and bdef:containsRoom("bathroom") and bdef:containsRoom("kitchen") then
                    local def = bdef:getRoom("livingroom") or bdef:getRoom("kitchen")
                    if def and def:getZ() == 0 then
                        return {x = math.floor((def:getX() + def:getX2()) / 2), y = math.floor((def:getY() + def:getY2()) / 2), z = 0}
                    end
                end
            end
        end
    end
    return nil
end

-- everybody is ready: sets the clock and returns where to go
BWOStoryServer.Begin = function(default)
    local story = BWOStories.Get()
    local gt = getGameTime()
    if story.day > 0 or story.time ~= 9 then
        local days = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31}
        local day, month = gt:getDay() + story.day, gt:getMonth()
        local length = days[month + 1] or 31
        if day >= length then
            day, month = day - length, month + 1
            if month > 11 then
                month = 0
                gt:setYear(gt:getYear() + 1)
            end
            gt:setMonth(month)
        end
        gt:setDay(day)
        gt:setTimeOfDay(story.time)
    end
    local wa, minute = BWOWeekServer.Now()
    BWOGMD.GetServer().lastMinute = wa * 60 + minute - 1
    BWOGMD.Get().general.wa = wa
    local at = story.at or (story.home and findHome(default.x, default.y)) or default
    BWOStoryServer.setup = {at = at, tries = 0}
    print("[BWO] story " .. BWOStories.Id() .. " begins at hour " .. wa .. ":" .. minute .. " x " .. at.x .. " y " .. at.y .. " z " .. at.z)
    return at
end

-- waits until the place is loaded and the players have arrived
local function finishSetup()
    local setup = BWOStoryServer.setup
    setup.tries = setup.tries + 1
    local at = setup.at
    local square = getCell():getGridSquare(at.x, at.y, at.z)
    local all, players = BWOUtils.GetAllPlayers(), {}
    for i = 1, #all do
        if BanditUtils.DistTo(all[i]:getX(), all[i]:getY(), at.x, at.y) < 40 then table.insert(players, all[i]) end
    end
    if not square or #players == 0 or (#players < #all and setup.tries < 30) then
        if setup.tries >= 120 then
            print("[BWO][ERR] story setup gave up, place loaded: " .. tostring(square ~= nil) .. " players there: " .. #players)
            BWOStoryServer.setup = nil
        end
        return
    end
    BWOStoryServer.setup = nil

    -- the middle of a living room may be a table
    local room = square:getRoom()
    local story = BWOStories.Get()
    if story.home and room then
        BWOHomes.Register("homes", room:getBuilding():getDef())
        for _, player in ipairs(players) do
            local free = room:getRoomDef():getFreeSquare()
            if free then sendServerCommand(player, "Events", "Teleport", {pid = player:getOnlineID(), x = free:getX() + 0.5, y = free:getY() + 0.5, z = free:getZ()}) end
        end
    end
    local start = starts[story.start or ""]
    if start then
        for _, player in ipairs(players) do
            local ok, err = pcall(start.each, player, players)
            if not ok then print("[BWO][ERR] story start: " .. tostring(err)) end
        end
        if start.once then
            local ok, err = pcall(start.once, players[1])
            if not ok then print("[BWO][ERR] story start: " .. tostring(err)) end
        end
    end
    print("[BWO] story " .. BWOStories.Id() .. " is set up for " .. #players .. " players")
end

-- cash, tools of the trade, home key, a car and a partner; once for everybody, also for people who join later
local kits = {
    FIRE_OFFICER = {items = {"Base.Axe", "Base.Extinguisher"}, cars = {"Base.PickUpTruckLightsFire"}},
    PARK_RANGER = {items = {"Base.Bag_SurvivorBag"}},
    MECHANICS = {bag = "Base.Toolbox_Mechanic", inside = {"Base.Wrench", "Base.TireIron", "Base.Ratchet", "Base.Jack", "Base.LightBulbBox"}, cars = {"Base.SportsCar", "Base.StepVan_Mechanic"}},
    LUMBERJACK = {items = {"Base.WoodAxe"}, cars = {"Base.PickUpVanYingsWood"}},
    DOCTOR = {bag = "Base.Bag_Satchel_Medical", inside = {"Base.Bandage", "Base.Bandage", "Base.Bandage", "Base.Bandage", "Base.AlcoholWipes", "Base.SutureNeedle", "Base.SutureNeedle", "Base.Tweezers"}, cars = {"Base.CarLuxury"}},
    POLICE_OFFICER = {items = {"Base.Nightstick"}, cars = {"Base.PickUpVanLightsPolice"}},
    VETERAN = {items = {"Base.HuntingRifle", "Base.308Box"}},
    CARPENTER = {cars = {"Base.PickUpVanLightsCarpenter", "Base.VanMicheles"}},
    CONSTRUCTION_WORKER = {cars = {"Base.PickUpVanKimbleKonstruction", "Base.StepVan_Masonry", "Base.VanBeckmans", "Base.VanPennSHam"}},
    METALWORKER = {cars = {"Base.PickUpVanHeltonMetalWorking", "Base.PickUpVanMetalworker", "Base.PickUpVanWeldingbyCamille"}},
    FARMER = {cars = {"Base.VanOvoFarm"}},
    REPAIRMAN = {cars = {"Base.StepVan_CompleteRepairShop", "Base.VanBrewsterHarbin"}},
    ENGINEER = {cars = {"Base.StepVan_CompleteRepairShop", "Base.VanBrewsterHarbin"}},
    ELECTRICIAN = {cars = {"Base.VanKnoxCom", "Base.VanPluggedInElectrics"}},
    CHEF = {cars = {"Base.VanSpiffo"}},
}

local function kitFor(player)
    local profession = player:getDescriptor():getCharacterProfession()
    for name, kit in pairs(kits) do
        if CharacterProfession[name] and profession == CharacterProfession[name] then return kit end
    end
    return {}
end

-- the map also marks places for traffic jams in the middle of the road, and for wrecks
local function isWreckZone(zone)
    local name = string.lower(zone:getName() or "")
    return string.find(name, "trafficjam", 1, true) ~= nil or string.find(name, "burnt", 1, true) ~= nil or string.find(name, "junkyard", 1, true) ~= nil
end

-- a parking space nearby that nobody uses yet
local function parkCar(player, types)
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    local best, bestDist
    for x = px - 40, px + 40, 2 do
        for y = py - 40, py + 40, 2 do
            local zone = getVehicleZoneAt(x, y, 0)
            local dist = BanditUtils.DistTo(px, py, x, y)
            if zone and (not best or dist < bestDist) and not isWreckZone(zone) then
                local long = zone:getWidth() > zone:getHeight()
                local sx, sy = zone:getX() + (long and 3 or 2), zone:getY() + (long and 2 or 3)
                local free = true
                for dx = -3, 3 do
                    for dy = -3, 3 do
                        local at = getCell():getGridSquare(sx + dx, sy + dy, 0)
                        if not at or at:getVehicleContainer() then free = false end
                    end
                end
                if free then best, bestDist = {x = sx, y = sy, dir = long and "E" or "S"}, dist end
            end
        end
    end
    if not best then return false end
    local vehicle = addVehicleDebug(BanditUtils.Choice(types), IsoDirections[best.dir], nil, getCell():getGridSquare(best.x, best.y, 0))
    if not vehicle then return false end
    vehicle:repair()
    local key = vehicle:createVehicleKey()
    if key then
        player:getInventory():AddItem(key)
        send(player, key)
    end
    return true
end

BWOStoryServer.Kit = function(player)
    local kit = kitFor(player)
    for _ = 1, 25 + ZombRand(60) do send(player, give(player, "Base.Money")) end
    for _, itemType in ipairs(kit.items or {}) do send(player, give(player, itemType)) end
    if kit.bag then
        local bag = give(player, kit.bag)
        if bag then
            for _, itemType in ipairs(kit.inside or {}) do give(player, itemType, bag:getItemContainer()) end
            send(player, bag)
        end
    end
    local building = player:getBuilding()
    if building and BWORooms.IsResidential(building) then
        -- also for somebody who joins later in the week
        if not BWOWeek.InHouse("homes", player:getX(), player:getY()) then BWOHomes.Register("homes", building:getDef()) end
        local key = give(player, "Base.Key1")
        if key then
            key:setKeyId(building:getDef():getKeyId())
            key:setName("Home Key")
            send(player, key)
        end
    end
    local car = BWOWeek.Option("StartRide", true) and parkCar(player, kit.cars or {"Base.SmallCar"})
    if BWOWeek.Option("StartPartner", true) then
        spawn(player, math.floor(player:getX()) + 1, math.floor(player:getY()) + 1, math.floor(player:getZ()), 1, "Companion",
            player:isFemale() and "303cd279-a36a-4e4a-b448-ac1ef1c83b7d" or "a3bd90b9-aa08-44b2-8be3-a6dfcf15f9e1", {loyal = true, permanent = true, occupation = "Babe"})
    end
    print("[BWO] starting kit given, car " .. tostring(car))
end

-- called every game minute
BWOStoryServer.Minute = function()
    local story = BWOStories.Id()
    if BWOStoryServer.setup or story == "barricaded" or story == "tower" then return end
    local data = BWOGMD.GetServer()
    data.kits = data.kits or {}
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local player = players[i]
        local name = player:getUsername()
        if not data.kits[name] and player:getY() > 970 and getCell():getGridSquare(player:getX(), player:getY(), player:getZ()) then
            data.kits[name] = true
            local ok, err = pcall(BWOStoryServer.Kit, player)
            if not ok then print("[BWO][ERR] starting kit: " .. tostring(err)) end
        end
    end
end

-- the players are everybody's enemy in one of the stories, except for their own crew
local function install()
    if BWOStoryServer.clan then return end
    local clan = BanditServer.Spawner.Clan
    BWOStoryServer.clan = clan
    BanditServer.Spawner.Clan = function(player, args)
        if BWOStories.Get().hostile and BWOGMD.Get().general.gameStarted and not args.loyal then
            args.hostileP = true
            if args.program == "Companion" then args.program = "Bandit" end
        end
        return clan(player, args)
    end
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOStory" or command ~= "Pick" or type(args) ~= "table" then return end
    local gmd = BWOGMD.Get()
    if gmd.general.gameStarted or not BWOStories.list[args.id or ""] or BWOStories.Id() == args.id then return end
    gmd.general.story = args.id
    -- everybody has to agree to the new story
    for _, p in pairs(gmd.players) do p.status = false end
    BWOGMD.Transmit()
end

local function onTick(ticks)
    if ticks % 20 == 0 and BWOStoryServer.setup then finishSetup() end
end

if isServer() then
    Events.OnServerStarted.Add(install)
    Events.OnClientCommand.Add(onClientCommand)
    Events.OnTick.Add(BWOTime.Wrap("story", onTick))
end
