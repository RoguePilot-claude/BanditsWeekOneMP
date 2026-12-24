require "BWOUtils"

BWOFollowers = BWOFollowers or {}
BWOFollowers.MAX = 24           -- people one player can keep, those who wait at home included

-- What the Bandits mod forgets when it brings somebody back after the area was unloaded.
local KEEP = {"master", "masterName", "joined", "home", "weapons", "clothing", "tint", "bag", "loot", "inventory",
    "personality", "infection", "exp", "calmProgram", "gearCondition", "buddy"}

local restore
local function restoreAll(player, old)
    local id = restore(player, old)
    local cluster = id and GetBanditClusterData(id)
    local brain = cluster and cluster[id]
    if brain and brain ~= old then
        for _, key in ipairs(KEEP) do
            if old[key] ~= nil then brain[key] = old[key] end
        end
        TransmitBanditCluster(id)
    end
    return id
end

local function name(brain) return brain.program and brain.program.name end

-- the people who joined first leave when a player has too many
local function prune()
    local byMaster = {}
    for c = 0, BanditClusterCount - 1 do
        for id, brain in pairs(BanditClusters[c]) do
            if brain.masterName and not brain.recycle and not brain.loyal and not brain.buddy then
                byMaster[brain.masterName] = byMaster[brain.masterName] or {}
                table.insert(byMaster[brain.masterName], {c = c, id = id, brain = brain, joined = brain.joined or 0})
            end
        end
    end
    for _, list in pairs(byMaster) do
        table.sort(list, function(a, b) return a.joined > b.joined end)
        for i = BWOFollowers.MAX + 1, #list do
            local brain = list[i].brain
            brain.master, brain.masterName, brain.home = false, false, false
            brain.program = {name = "Walker", stage = "Prepare"}
            sendServerCommand("Commands", "UpdateBanditPart", {id = list[i].id, master = false, masterName = false, home = false, program = brain.program})
        end
    end
end
BWOFollowers.Prune = prune

------------------------------------------------
-- Riding along. NPCs have no way to sit in a car that works for everybody, so they are put away
-- while the player drives and step out where the player gets out.
------------------------------------------------
local BOARD, RUN_IN = 4, 15     -- tiles; the second one when the car drives off

BWOFollowers.VehicleOf = function(player) return player:getVehicle() end

local function rides()
    local data = BWOGMD.GetServer()
    data.rides = data.rides or {}
    return data.rides
end

local function count(vehicle)
    local n = 0
    for _, list in pairs(rides()) do
        for _, ride in ipairs(list) do if ride.vehicle == vehicle:getId() then n = n + 1 end end
    end
    return n
end

local function freeSeats(vehicle)
    local free = 0
    for seat = 1, vehicle:getMaxPassengers() - 1 do
        if vehicle:isSeatInstalled(seat) and not vehicle:isSeatOccupied(seat) then free = free + 1 end
    end
    return free - count(vehicle)
end

local function say(player, text)
    sendServerCommand(player, "BWOTalk", "Ride", {text = text})
end

local function board(player, vehicle)
    local username = player:getUsername()
    local vx, vy = vehicle:getX(), vehicle:getY()
    local range = vehicle:getCurrentAbsoluteSpeedKmHour() > 5 and RUN_IN or BOARD
    local zombies = getCell():getZombieList()
    for i = zombies:size() - 1, 0, -1 do
        local zombie = zombies:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        local brain = cluster and cluster[id]
        if brain and brain.masterName == username and name(brain) == "Companion" and not brain.recycle and not brain.hostile and not brain.hostileP
            and zombie:isAlive() and math.abs(zombie:getZ() - vehicle:getZ()) < 1 and BanditUtils.DistTo(zombie:getX(), zombie:getY(), vx, vy) < range then
            if freeSeats(vehicle) <= 0 then return end
            local list = rides()[username] or {}
            rides()[username] = list
            table.insert(list, {brain = brain, vehicle = vehicle:getId()})
            -- first the body, then the brain: a body without a brain is a zombie
            sendServerCommand("BWOGone", "Remove", {id = id})
            cluster[id] = nil
            TransmitBanditCluster(id)
            zombie:removeFromWorld()
            zombie:removeFromSquare()
            say(player, (brain.fullname or "Your follower") .. " got in")
        end
    end
end

local function stepOut(player)
    local username = player:getUsername()
    local list = rides()[username]
    if not list then return end
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local here = getCell():getGridSquare(px, py, pz)
    if not here or player:isDead() then return end
    local spots = {}
    for r = 1, 4 do
        for x = -r, r do
            for y = -r, r do
                if math.max(math.abs(x), math.abs(y)) == r then
                    local square = getCell():getGridSquare(px + x, py + y, pz)
                    -- same side of the walls as the player
                    if square and square:isFree(false) and square:getRoom() == here:getRoom() and not square:isVehicleIntersecting() then table.insert(spots, square) end
                end
            end
        end
    end
    for i = #list, 1, -1 do
        local brain = list[i].brain
        local square = table.remove(spots, 1) or here
        brain.bornCoords = {x = square:getX(), y = square:getY(), z = square:getZ()}
        brain.lastSeen, brain.remote, brain.recycle = nil, nil, nil
        brain.master = BanditUtils.GetCharacterID(player)
        brain.program = {name = "Companion", stage = "Prepare"}
        if BanditServer.Spawner.Restore(player, brain) then table.remove(list, i) end
    end
    if #list == 0 then rides()[username] = nil end
end

local lastCheck = 0
BWOFollowers.Ride = function()
    local now = getTimestampMs()
    if now - lastCheck < 500 then return end
    lastCheck = now
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local player = players[i]
        local vehicle = BWOFollowers.VehicleOf(player)
        if vehicle then
            -- the number of a car changes when it is loaded again
            for _, ride in ipairs(rides()[player:getUsername()] or {}) do ride.vehicle = vehicle:getId() end
            board(player, vehicle)
        else
            stepOut(player)
        end
    end
end

-- Followers know their leader by connection number, which changes with every join; find them again by name.
-- Also passes on what NPCs say, so that everybody near hears the conversation.
local function onMinute()
    local ids = {}
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do ids[players[i]:getUsername()] = BanditUtils.GetCharacterID(players[i]) end
    for c = 0, BanditClusterCount - 1 do
        local dirty = false
        for _, brain in pairs(BanditClusters[c]) do
            local id = brain.masterName and ids[brain.masterName]
            if not brain.masterName and brain.master and brain.program and brain.program.name == "Companion" then
                for name, pid in pairs(ids) do if pid == brain.master then brain.masterName = name end end
            end
            if id and brain.master ~= id then
                brain.master = id
                dirty = true
            end
        end
        if dirty then TransmitBanditClusterExpicit(c) end
    end
    prune()
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOTalk" or command ~= "Say" or type(args) ~= "table" or type(args.text) ~= "string" then return end
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        if players[i] ~= player and BanditUtils.DistTo(player:getX(), player:getY(), players[i]:getX(), players[i]:getY()) < 25 then
            sendServerCommand(players[i], "BWOTalk", "Say", {id = args.id, text = args.text:sub(1, 160)})
        end
    end
end

if isServer() then
    Events.EveryOneMinute.Add(onMinute)
    Events.OnClientCommand.Add(onClientCommand)
    Events.OnTick.Add(BWOFollowers.Ride)
    Events.OnServerStarted.Add(function()
        if restore then return end
        restore = BanditServer.Spawner.Restore
        BanditServer.Spawner.Restore = restoreAll
    end)
end
