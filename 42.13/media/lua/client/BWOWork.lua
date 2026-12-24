require "BWOActions"
require "BWOWeek"
require "BWOItemTransfer"
require "BWOWitness"

-- Paid work and paying for fuel, as in the solo mod. It stops when society does.
BWOWork = BWOWork or {}
BWOWork.LAST_HOUR = 80
BWOWork.FUEL = 1.11     -- dollars for a litre

local function open()
    local general = BWOGMD.Get().general
    return general and general.gameStarted and (general.wa or 0) <= BWOWork.LAST_HOUR
end

local function isJob(player, name)
    return CharacterProfession[name] ~= nil and player:getDescriptor():getCharacterProfession() == CharacterProfession[name]
end

-- the room list writes "policeofficer" where the game says POLICE_OFFICER
local ALL = {"BURGER_FLIPPER", "CARPENTER", "CHEF", "CONSTRUCTION_WORKER", "DOCTOR", "ELECTRICIAN", "FARMER", "FIRE_OFFICER", "FISHERMAN",
    "FITNESS_INSTRUCTOR", "LUMBERJACK", "MECHANICS", "METALWORKER", "NURSE", "POLICE_OFFICER", "REPAIRMAN", "SECURITY_GUARD", "VETERAN"}

local function jobName(player)
    for _, name in ipairs(ALL) do
        if isJob(player, name) then
            if name == "MECHANICS" then return "mechanic" end
            return (string.lower(name):gsub("_", ""))
        end
    end
    return nil
end

BWOWork.CanHeal = function(player, bandit)
    return (isJob(player, "DOCTOR") or isJob(player, "NURSE")) and (BWOLayer.HealthShare(bandit) < 0.8 or bandit:isCrawling())
end

BWOWork.Heal = function(player, id)
    sendClientCommand(player, "BWOMoney", "Heal", {id = id, pay = open() == true})
end

-- being at your workplace pays every five minutes of the day
local function onMinute()
    local player = getSpecificPlayer(0)
    if not player or player:isDead() or player:isAsleep() or not open() or getGameTime():getMinutes() % 5 > 0 then return end
    local square = player:getSquare()
    if not square then return end
    local payment
    if isJob(player, "PARK_RANGER") then
        local zone = square:getZoneType()
        payment = zone == "Forest" and 1 or zone == "DeepForest" and 3 or nil
    end
    local room = square:getRoom()
    local data = room and BWORooms.tab[room:getName()]
    local job = data and data.income and data.occupations and jobName(player)
    if job then
        for _, occupation in pairs(data.occupations) do
            if string.lower(occupation) == job then payment = data.income end
        end
    end
    if payment then BWOItemTransfer.Earn(player, payment) end
end

local function payFuel(player, litres)
    local due = math.min(math.floor(litres * BWOWork.FUEL * BWOWeek.PriceFactor()), BWOItemTransfer.GetCash(player))
    if due > 0 then BWOItemTransfer.Pay(player, due) end
end

local repaired = {}
local JUNK = {Junk = true, Trash = true, Ammunition = true, JunkFood = true, JunkWeapons = true}
local function onAction(data)
    local player = data.character
    if not player or not instanceof(player, "IsoPlayer") or not player:isLocalPlayer() or not open() then return end
    local action = data.action and data.action:getMetaType()
    if action == "ISRefuelFromGasPump" and data.tankStart and data.tankTarget then
        payFuel(player, data.tankTarget - data.tankStart)
    elseif action == "ISTakeFuel" and data.itemStart and data.itemTarget then
        payFuel(player, data.itemTarget - data.itemStart)
    elseif action == "ISMoveablesAction" and data.mode == "pickup" and string.find(data.origSpriteName or "", "^trash_") then
        BWOItemTransfer.Earn(player, 1)
    elseif isJob(player, "MECHANICS") and (action == "ISFixVehiclePartAction" or action == "ISRepairEngine" or action == "ISInstallVehiclePart") then
        -- each car pays once a day for each kind of repair
        local part = data.vehiclePart or data.part
        local vehicle = part and part:getVehicle()
        local key = vehicle and vehicle:getId() .. action .. (action == "ISRepairEngine" and "" or part:getId()) .. getGameTime():getNightsSurvived()
        if key and not repaired[key] then
            repaired[key] = true
            local skill = player:getPerkLevel(action == "ISFixVehiclePartAction" and Perks.MetalWelding or Perks.Mechanics)
            BWOItemTransfer.Earn(player, action == "ISRepairEngine" and math.max(skill, 1) * 20 or math.max(skill, 1) * 5)
        end
    elseif action == "ISForageAction" and isJob(player, "PARK_RANGER") then
        local def = data.itemType and forageSystem and forageSystem.itemDefs and forageSystem.itemDefs[data.itemType]
        for _, category in ipairs(def and def.categories or {}) do
            if JUNK[category] then BWOItemTransfer.Earn(player, 25); break end
        end
    elseif action == "ISPutOutFire" and isJob(player, "FIRE_OFFICER") then
        BWOItemTransfer.Earn(player, 25)
    end
end

local FISH = {Bass = true, SmallmouthBass = true, LargemouthBass = true, SpottedBass = true, StripedBass = true, WhiteBass = true,
    Catfish = true, BlueCatfish = true, ChannelCatfish = true, FlatheadCatfish = true, Panfish = true, RedearSunfish = true, Crayfish = true,
    Crappie = true, BlackCrappie = true, WhiteCrappie = true, Perch = true, Paddlefish = true, YellowPerch = true, Pike = true, Trout = true}

-- lumberjacks sell logs and planks, fishermen sell fish to kitchens
local sold = {}
local function onTransfer(data, item)
    local player, from, to = data.character, data.srcContainer, data.destContainer
    if not player or not from or not to or not item or not open() then return end
    if not from:isInCharacterInventory(player) or to:isInCharacterInventory(player) or sold[item:getID()] then return end
    local kind, itemType, pay = to:getType(), item:getFullType(), nil
    if isJob(player, "LUMBERJACK") then
        pay = itemType == "Base.Log" and kind == "logs" and 10 or itemType == "Base.Plank" and kind == "crate" and 6 or nil
    elseif isJob(player, "FISHERMAN") and (kind == "fridge" or kind == "freezer") and FISH[item:getType()] then
        local parent = to:getParent()
        local square = parent and parent:getSquare()
        local room = square and square:getRoom()
        if room and BWORooms.IsKitchen(room) and (BWORooms.IsRestaurant(room) or BWORooms.IsShop(room)) then
            pay = math.floor(item:getActualWeight() * 4)
        end
    end
    if pay and pay > 0 then
        sold[item:getID()] = true
        BWOItemTransfer.Earn(player, pay)
    end
end

-- people near a fitness instructor join in and pay a dollar each
local function onExercise(player)
    if not player:isLocalPlayer() or not isJob(player, "FITNESS_INSTRUCTOR") or not open() then return end
    local count = 0
    for id, light in pairs(BanditZombie.CacheLightB) do
        local bandit = BanditZombie.Cache[id]
        local brain = bandit and BanditBrain.Get(bandit)
        if brain and brain.program and BWOWeek.CivilianPrograms[brain.program.name] and not brain.hostile and not brain.hostileP
            and BanditUtils.DistTo(light.x, light.y, player:getX(), player:getY()) < 5 and not Bandit.HasTaskType(bandit, "PushUp") then
            Bandit.ClearTasks(bandit)
            Bandit.AddTask(bandit, {action = "PushUp", time = 2000})
            count = count + 1
        end
    end
    if count > 0 then BWOItemTransfer.Earn(player, count) end
end

local function onServerCommand(module, command, args)
    if module ~= "BWOMoney" or command ~= "Heal" then return end
    local bandit = BanditZombie.GetInstanceById(args.id)
    if bandit and bandit:isAlive() then
        if bandit:isCrawling() then bandit:setCrawler(false) end
    end
end

local function install()
    if BWOWork.fitnessEvent or not ISFitnessAction then return end
    BWOWork.fitnessEvent = ISFitnessAction.animEvent
    function ISFitnessAction:animEvent(event, parameter)
        BWOWork.fitnessEvent(self, event, parameter)
        if event == "ActiveAnimLooped" then
            local ok, err = pcall(onExercise, self.character)
            if not ok then print("[BWO][ERR] exercise: " .. tostring(err)) end
        end
    end
end

Events.OnGameStart.Add(install)
Events.EveryOneMinute.Add(onMinute)
BWOActions.OnDone(onAction)
BWOActions.OnMoved(onTransfer)
Events.OnServerCommand.Add(onServerCommand)
