require "BWOFollowers"

-- One follower a player can be made their companion: cannot die, only go down for a while.
BWOBuddy = BWOBuddy or {}

BWOBuddy.DOWN = 30              -- seconds on the ground at least
BWOBuddy.LONGEST = 180          -- seconds; up again even with the dead still around
local CROWD, NEAR = 3, 2.5      -- this many zombies this close keep somebody down
local MISSING = 3               -- seconds without a body before the companion is brought back

local function saved()
    local data = BWOGMD.GetServer()
    data.buddies = data.buddies or {}
    return data.buddies
end

local function sync(brain) sendServerCommand("Commands", "UpdateBanditPart", {id = brain.id, buddy = brain.buddy, down = brain.down, infection = 0}) end

local function tell(username, text)
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        if players[i]:getUsername() == username then sendServerCommand(players[i], "BWOTalk", "Ride", {text = text}) end
    end
end

local function name(brain) return brain.fullname or "Your companion" end

local function brainOf(id)
    local cluster = id and GetBanditClusterData(id)
    return cluster and cluster[id]
end

-- everybody who is a companion now, by leader; somebody in a car counts too
local function find()
    local found = {}
    for c = 0, BanditClusterCount - 1 do
        for _, brain in pairs(BanditClusters[c]) do
            if brain.buddy and brain.masterName and not brain.recycle then found[brain.masterName] = {brain = brain} end
        end
    end
    for username, list in pairs(BWOGMD.GetServer().rides or {}) do
        for _, ride in ipairs(list) do if ride.brain.buddy then found[username] = {brain = ride.brain, riding = true} end end
    end
    return found
end

BWOBuddy.Set = function(username, id)
    local brain = brainOf(id)
    if not brain or brain.masterName ~= username or brain.recycle then return false end
    local old = find()[username]
    if old then
        old.brain.buddy, old.brain.down = false, false
        if not old.riding then sync(old.brain) end
    end
    brain.buddy, brain.down, brain.infection = true, false, 0
    saved()[username] = {brain = brain, x = brain.bornCoords.x, y = brain.bornCoords.y, z = brain.bornCoords.z}
    sync(brain)
    return true
end

BWOBuddy.Unset = function(username)
    local old = find()[username]
    if old then
        old.brain.buddy, old.brain.down = false, false
        if not old.riding then sync(old.brain) end
    end
    saved()[username] = nil
end

BWOBuddy.Down = function(id)
    local brain = brainOf(id)
    if not brain or not brain.buddy or brain.down then return false end
    brain.down = getTimestamp()
    sync(brain)
    tell(brain.masterName, name(brain) .. " is down!")
    return true
end

local function bodies()
    local list, byId, dead = getCell():getZombieList(), {}, {}
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        if zombie:isAlive() then
            byId[id] = zombie
            if not (cluster and cluster[id]) then table.insert(dead, zombie) end
        end
    end
    return byId, dead
end

-- the empty body that was left behind, and whatever is still walking around with the old number
local function clean(entry)
    sendServerCommand("BWOGone", "Remove", {id = entry.brain.id})
    local list = getCell():getZombieList()
    for i = list:size() - 1, 0, -1 do
        local zombie = list:get(i)
        if BanditUtils.GetZombieID(zombie) == entry.brain.id then
            zombie:removeFromWorld()
            zombie:removeFromSquare()
        end
    end
    if not entry.online then return end
    for x = -4, 4 do
        for y = -4, 4 do
            local square = getCell():getGridSquare(math.floor(entry.x) + x, math.floor(entry.y) + y, math.floor(entry.z))
            local corpses = square and square:getDeadBodys()
            for i = corpses and corpses:size() - 1 or -1, 0, -1 do
                if corpses:get(i):getCharacterOnlineID() == entry.online then square:removeCorpse(corpses:get(i), false) end
            end
        end
    end
end

local function rescue(username, entry)
    local x, y, z = math.floor(entry.x), math.floor(entry.y), math.floor(entry.z)
    if not getCell():getGridSquare(x, y, z) then return false end
    local brain = Bandit.MakeDeathSnapshot(entry.brain)
    clean(entry)
    brain.bornCoords = {x = x, y = y, z = z}
    brain.infection = 0
    local id = BanditServer.Spawner.Restore(nil, brain)
    if not id then return false end
    local new = brainOf(id)
    new.buddy, new.masterName = true, username
    entry.brain, entry.missing, entry.online = new, nil, nil
    BWOBuddy.Down(id)
    return true
end

local lastCheck = 0
BWOBuddy.Update = function(force)
    local now = getTimestamp()
    if now == lastCheck and not force then return end
    lastCheck = now
    local list, any = saved(), false
    for _ in pairs(list) do any = true end
    if not any then return end

    local found, byId, dead = find(), bodies()
    for username, entry in pairs(list) do
        local here = found[username]
        if here then
            entry.brain, entry.missing = here.brain, nil
            local body = not here.riding and byId[here.brain.id]
            if body then
                entry.x, entry.y, entry.z, entry.online = body:getX(), body:getY(), body:getZ(), body:getOnlineID()
                if body:getHealth() < 1.5 then body:setHealth(2) end
                local since = here.brain.down and now - here.brain.down
                if since and since >= BWOBuddy.DOWN then
                    local crowd = 0
                    for _, zombie in ipairs(dead) do
                        if BanditUtils.DistTo(zombie:getX(), zombie:getY(), entry.x, entry.y) < NEAR then crowd = crowd + 1 end
                    end
                    if crowd < CROWD or since >= BWOBuddy.LONGEST then
                        here.brain.down = false
                        sync(here.brain)
                        tell(username, name(here.brain) .. " is back up")
                    end
                end
            elseif here.brain.down then
                here.brain.down = false
            end
        else
            entry.missing = entry.missing or now
            if now - entry.missing >= MISSING then rescue(username, entry) end
        end
    end
end

-- first aid from the leader, with a real bandage
local BANDAGES = {"Base.AlcoholBandage", "Base.Bandage", "Base.AlcoholRippedSheets", "Base.RippedSheets"}
BWOBuddy.Treat = function(player, id)
    local brain = brainOf(id)
    if not brain or brain.masterName ~= player:getUsername() or brain.recycle then return false end
    for _, itemType in ipairs(BANDAGES) do
        local item = player:getInventory():getFirstTypeRecurse(itemType)
        local container = item and item:getContainer()
        if container then
            container:Remove(item)
            sendRemoveItemFromContainer(container, item)
            sendServerCommand("BWOMoney", "Heal", {id = id})
            return true
        end
    end
    return false
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOBuddy" or type(args) ~= "table" then return end
    if command == "Set" then BWOBuddy.Set(player:getUsername(), args.id)
    elseif command == "Unset" then BWOBuddy.Unset(player:getUsername())
    elseif command == "Down" then BWOBuddy.Down(args.id)
    elseif command == "Treat" then BWOBuddy.Treat(player, args.id) end
end

-- should a companion die all the same, the body has nothing: the gear comes back with them
local function onZombieDead(zombie)
    local id = BanditUtils.GetZombieID(zombie)
    for _, entry in pairs(saved()) do
        if entry.brain.id == id then
            zombie:getInventory():clear()
            zombie:getWornItems():clear()
            zombie:clearAttachedItems()
            entry.x, entry.y, entry.z, entry.online = zombie:getX(), zombie:getY(), zombie:getZ(), zombie:getOnlineID()
        end
    end
end

-- the game asks this in the middle of every hit: the next damage to this body does not count
local function onHit(zombie)
    local brain = brainOf(BanditUtils.GetZombieID(zombie))
    if brain and brain.buddy then zombie:setAvoidDamage(true) end
end

if isServer() then
    Events.OnHitZombie.Add(onHit)
    Events.OnClientCommand.Add(onClientCommand)
    Events.OnZombieDead.Add(onZombieDead)
    Events.OnTick.Add(function() BWOBuddy.Update() end)
end
