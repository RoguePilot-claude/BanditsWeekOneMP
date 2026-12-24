require "BWOUtils"
require "BWOWeek"
require "BWOBody"
require "BWOMoney"
require "BWOEmergency"
require "BWOFollowers"
require "BWOScenes"

-- What players can ask for around town: calling for help, cash machines, a tip, and orders to all of their people at once.
BWOServices = BWOServices or {}
BWOServices.CASH = 100          -- dollars from the machines on the first day, more as everything gets dearer
BWOServices.BANK_LAST = 67      -- from here on the machines are empty: the run on the banks
BWOServices.TIP = 5
BWOServices.GUARD_LAST = 110
local REACH, EARSHOT = 4, 60

local function answer(player, text, good) sendServerCommand(player, "BWOServices", "Answer", {text = text, good = good == true}) end

-- is there really such an object where the player says, and is the player next to it?
local function objectAt(player, args, test)
    local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
    if not x or not y or not z or math.floor(player:getZ()) ~= z or BanditUtils.DistTo(x + 0.5, y + 0.5, player:getX(), player:getY()) > REACH then return nil end
    local square = getCell():getGridSquare(x, y, z)
    local objects = square and square:getObjects()
    for i = 0, objects and objects:size() - 1 or -1 do if test(objects:get(i)) then return objects:get(i) end end
    return nil
end

local CALLS = {
    Police = {kinds = {"Police"}, text = "Police: a car is on its way."},
    Medics = {kinds = {"Medics", "Hazmats"}, text = "Ambulance: we are on our way."},
    Fireman = {kinds = {"Fireman"}, text = "Fire department: a truck is on its way."},
}
BWOServices.Phone = function(player, args)
    local call = CALLS[args.kind]
    if not call or not objectAt(player, args, BWOScenes.IsPhone) then return end
    local busy = false
    for _, kind in ipairs(call.kinds) do
        local ok, why = BWOEmergency.Call(kind, math.floor(player:getX()), math.floor(player:getY()), false, nil, true)
        if ok then return answer(player, call.text, true) end
        busy = busy or why == "busy"
    end
    answer(player, busy and "\"We have already sent somebody to you.\"" or "It rings and rings. Nobody answers.")
end

-- one a day comes to the player and follows them like any other follower
BWOServices.Guard = function(player, args)
    if not objectAt(player, args, BWOScenes.IsPhone) then return end
    local general, data = BWOGMD.Get().general, BWOGMD.GetServer()
    local wa = general.wa or 0
    if not general.gameStarted then return end
    if wa >= BWOServices.GUARD_LAST then return answer(player, "It rings and rings. Nobody answers.") end
    data.guards = data.guards or {}
    local day, name, price = math.floor(wa / 24), player:getUsername(), BWOWeek.GuardPrice()
    if data.guards[name] == day then return answer(player, "\"We have nobody left for you today.\"") end
    if #ProjectALife.Companions.roster(ProjectALife.Companions.playerKey(player)) >= BWOFollowers.MAX then return answer(player, "You have too many people already.") end
    if player:getInventory():getCountTypeRecurse("Base.Money") < price then return answer(player, "You need $" .. price .. ".") end
    local points = BWOUtils.GenerateSpawnPoints(player:getX(), player:getY(), 0, ZombRand(20, 26), 1)
    if #points == 0 or not BanditServer.Spawner.Clan(player, {cid = Bandit.clanMap.Security, size = 1, program = "Companion", occupation = "Security",
        hostile = false, hostileP = false, x = points[1].x, y = points[1].y, z = points[1].z}) then return answer(player, "\"We cannot get to you out there.\"") end
    data.guards[name] = day
    BWOMoney.Pay(player, price)
    answer(player, "\"Your bodyguard is on the way.\"", true)
end

BWOServices.Withdraw = function(player, args)
    if not objectAt(player, args, BWOScenes.IsAtm) then return end
    local general, data = BWOGMD.Get().general, BWOGMD.GetServer()
    local wa = general.wa or 0
    if not general.gameStarted then return end
    if general.power == false then return answer(player, "The machine is off.") end
    if wa >= BWOServices.BANK_LAST then return answer(player, "\"Out of cash.\"") end
    data.bank = data.bank or {}
    local day, name = math.floor(wa / 24), player:getUsername()
    if data.bank[name] == day then return answer(player, "\"Daily limit reached.\"") end
    data.bank[name] = day
    local paid = BWOMoney.Earn(player, BWOServices.CASH * BWOWeek.PriceFactor())
    answer(player, "You take out $" .. paid .. ".", true)
end

BWOServices.Tip = function(player, args)
    local id = tonumber(args.id)
    local brain, body = id and GetBanditClusterData(id)[id], id and BanditZombie.Cache[id]
    if not brain or not body or not brain.program or not BWOWeek.TipPrograms[brain.program.name] then return end
    if BanditUtils.DistTo(body:getX(), body:getY(), player:getX(), player:getY()) > 10 then return end
    if player:getInventory():getCountTypeRecurse("Base.Money") < BWOServices.TIP then return end
    BWOMoney.Pay(player, BWOServices.TIP)
    -- it feels good
    BWOBody.Less(player, CharacterStat.BOREDOM, 20)
    BWOBody.Less(player, CharacterStat.UNHAPPINESS, 10)
end

-- the people of this player, the closest first
local function mine(player)
    local list = {}
    for _, p in ipairs(BWOLayer.People()) do
        if p.brain.masterName == player:getUsername() then
            p.dist = BanditUtils.DistTo(p.x, p.y, player:getX(), player:getY())
            table.insert(list, p)
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

-- those further away were left there on purpose and do not hear it
BWOServices.Order = function(player, wait)
    local count = 0
    for _, p in ipairs(mine(player)) do
        local name = wait and "StayPut" or "Companion"
        if p.dist < EARSHOT and p.brain.program.name ~= name then
            BWOLayer.Part({id = p.id, program = {name = name, stage = "Prepare"}, home = wait and {x = p.x, y = p.y, z = p.z} or false})
            BWOFollowers.Changed(p.id, player)
            count = count + 1
        end
    end
    answer(player, count == 0 and (wait and "Everybody near you waits already." or "Everybody near you follows already.")
        or count .. (count == 1 and " person " or " people ") .. (wait and "told to wait here." or "told to follow you."), count > 0)
    return count
end

BWOServices.Where = function(player)
    local list, out = mine(player), {}
    -- the closest few, so that the markers of events still have room
    for i = 1, math.min(#list, 5) do
        local p = list[i]
        table.insert(out, {id = p.id, x = p.x, y = p.y, name = p.brain.fullname, wait = p.brain.program.name == "StayPut"})
    end
    sendServerCommand(player, "BWOServices", "Where", {list = out, all = #list})
end

if isServer() then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= "BWOServices" or player:isDead() then return end
        if type(args) ~= "table" then args = {} end       -- the game sends an empty table as nothing at all
        if command == "Phone" then BWOServices.Phone(player, args)
        elseif command == "Guard" then BWOServices.Guard(player, args)
        elseif command == "Withdraw" then BWOServices.Withdraw(player, args)
        elseif command == "Tip" then BWOServices.Tip(player, args)
        elseif command == "Order" then BWOServices.Order(player, args.wait == true)
        elseif command == "Where" then BWOServices.Where(player) end
    end)
end
