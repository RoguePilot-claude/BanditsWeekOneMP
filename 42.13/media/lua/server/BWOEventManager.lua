require "BWOUtils"
require "BWOGMD"
require "BWOServerEvents"
require "Scenarios/SDayOne"
require "Scenarios/SFull"
require "BWOServerEventsWeek"
require "BWOPlaceEvents"
require "BWOWeekServer"
require "BWOStoryServer"

BWOEventGenerator = BWOEventGenerator or {}

-- the main architecture of week one multiplayer events

-- hardcoded for now
local scenarioName = "Full"

local scenario = BWOScenarios[scenarioName]:new()

-- a queue of single events to be fired
local events = {}

-- adds a set of individual events to the queue from the sequence
local function addSequence(sequence)
    dprint("[EVENT_MANAGER][INFO] ADDING SEQUENCE, EVENT NUMBER: " .. #sequence, 3)
    for _, eventConf in ipairs(sequence) do
        local event = eventConf[1]
        local eventDelay = eventConf[2]

        local eventTimed = {
            event,
            BWOUtils.GetTime() + eventDelay
        }
        dprint("[EVENT_MANAGER][INFO] ADDING EVENT: " .. event[1], 3)
        table.insert(events, eventTimed)
    end
end

-- reads the schedule to see if it's the right moment to manage a sequence
local function sequenceProcessor()
    -- the clock does not run while players are in the waiting room
    if not BWOGMD.Get().general.gameStarted then return end

    local worldAge, minute = BWOWeekServer.Now()
    local schedule = scenario:getSchedule()

    -- process every minute since the last one, so that a skipped minute or a
    -- restart cannot lose an event; old fights are dropped, setup events are not
    local data = BWOGMD.GetServer()
    local now = worldAge * 60 + minute
    local last = data.lastMinute or -1
    data.lastMinute = now
    for m = last + 1, now do
        local sequence = BWOStories.Sequence(schedule, m)
        if sequence then
            if now - m <= 10 then
                addSequence(sequence)
            else
                for _, eventConf in ipairs(sequence) do
                    if scenario.stateEvents and scenario.stateEvents[eventConf[1][1]] then addSequence({eventConf}) end
                end
            end
        end
    end
    dprint("[EVENT_MANAGER][INFO] SCHEDULE LOOKUP FOR: [" .. worldAge .. "][" .. minute .. "]", 3)
end

-- some events only happen if a player with a certain job is online
BWOEventGenerator.Allowed = function(params)
    if not params.profession then return true end
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        if tostring(players[i]:getDescriptor():getCharacterProfession()):find(params.profession, 1, true) then return true end
    end
    return false
end

-- fires single event server-side
-- server-side event will call client logic shortafter
local function eventProcessor()
    if isClient() then return end

    for i, eventTimed in ipairs(events) do
        local currentTime = BWOUtils.GetTime()
        local event = eventTimed[1]
        local eventTime = eventTimed[2]

        if eventTime < currentTime then
            -- removed first: an event that fails must not be retried forever
            table.remove(events, i)
            local eventFunction = event[1]
            local eventParams = event[2]
            if eventFunction and eventParams then
                dprint("[EVENT_MANAGER][INFO] EVENT FUNCTION: " .. eventFunction, 3)
                if BWOServerEvents[eventFunction] then
                    dprint("[EVENT_MANAGER][INFO] EXECUTING EVENT", 3)
                    if BWOEventGenerator.Allowed(eventParams) then
                        local ok, err = pcall(BWOServerEvents[eventFunction], eventParams)
                        if not ok then print("[EVENT_MANAGER][ERR] " .. eventFunction .. ": " .. tostring(err)) end
                    end
                else
                    dprint("[EVENT_MANAGER][ERR] NO SUCH EVENT!", 1)
                end
            end
            break -- deliberately consuming only one event at a time to avoid spikes
        end
    end

end

local function waitingRoomManager()
    local gmd = BWOGMD.Get()

    if gmd.general.gameStarted then return end
    dprint("[EVENT_MANAGER][INFO] GAME STARTED: NO", 3)

    local gt = getGameTime()
    local startHour = gt:getStartTimeOfDay()
    gt:setTimeOfDay(startHour)

    -- update player status
    for id, player in pairs(gmd.players) do
        player.online = false
    end

    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local player = players[i]
        local id = player:getUsername()

        if not gmd.players[id] then
            dprint("[EVENT_MANAGER][INFO] REGISTERING PLAYER " .. id, 3)
            local pdata = {
                sx = player:getX(),
                sy = player:getY(),
                sz = player:getZ(),
                id = id,
                status = false,
                online = true,
            }
            gmd.players[id] = pdata
        else
            gmd.players[id].online = true
        end
    end
    BWOGMD.Transmit()

    -- teleport to waiting room
    for i = 1, #players do
        local player = players[i]
        if player:getY() > 970 then
            local teleportCoords = {
                x1 = 11788,
                y1 = 955,
                x2 = 11795,
                y2 = 958,
                z = 0
            }

            local x = teleportCoords.x1 + ZombRand(teleportCoords.x2 - teleportCoords.x1)
            local y = teleportCoords.y1 + ZombRand(teleportCoords.y2 - teleportCoords.y1)
            local z = 0
            dprint("[EVENT_MANAGER][INFO] TELEPORTING TO X: " .. x .. " Y: " .. y, 3)

            local paramsClient = {
                pid = player:getOnlineID(),
                x = x,
                y = y,
                z = z,
            }
            sendServerCommand("Events", "Teleport", paramsClient)

        end
    end

    if not gmd.general.waitingRoomBuilt then
        local testCoords = {
            x = 11782,
            y = 947,
            z = 0
        }

        local square = getCell():getGridSquare(testCoords.x, testCoords.y, testCoords.z)
        if square then
            dprint("[EVENT_MANAGER][INFO] BUILDING THE WAITING ROOM NOW", 3)
            scenario:waitingRoom()
            gmd.general.waitingRoomBuilt = true
            BWOGMD.Transmit()
        else
            dprint("[EVENT_MANAGER][WARN] CANNOT REACH SQUARE TO BUILD WAITING ROOM", 2)
        end
    end


    -- check if everyone is ready
    local allReady = true
    local playerCnt = 0
    for id, player in pairs(gmd.players) do
        if player.online then
            playerCnt = playerCnt + 1
            if not player.status then
                allReady = false
            end
        end
    end

    if allReady and playerCnt > 0 then
        dprint("[EVENT_MANAGER][INFO] ALL PLAYERS READY!", 3)
        local spawn = BWOStoryServer.Begin(scenario:getRandomPlayerSpawn())
        for i = 1, #players do
            local player = players[i]
            local id = player:getUsername()
            dprint("[EVENT_MANAGER][INFO] TELEPORTING " .. id .. " TO X: " .. spawn.x .. " Y: " .. spawn.y .. " Z: " .. spawn.z, 3)


            local paramsClient = {
                pid = player:getOnlineID(),
                x = spawn.x,
                y = spawn.y,
                z = spawn.z,
            }
            sendServerCommand("Events", "Teleport", paramsClient)
        end

        gmd.general.gameStarted = true
        BWOGMD.Transmit()
    end
end

local function scenarioController()
    scenario:controller()
end

-- sets player ready/not ready status for the waiting room
local function setPlayerStatus(args)
    local gmd = BWOGMD.Get()
    local id = args.id
    local status = args.status

    if gmd.players[id] then
        gmd.players[id].status = status
        BWOGMD.Transmit()
        if status then
            dprint("[EVENT_MANAGER][INFO] PLAYER " .. id .. " IS NOW READY", 3)
        else
            dprint("[EVENT_MANAGER][INFO] PLAYER " .. id .. " IS NOW NOT READY", 3)
        end
    end
end

-- main processor
local function mainProcessor()
    if not isServer() then return end

    waitingRoomManager()

    scenarioController()

    sequenceProcessor()

    -- roomSpawner()

    -- BWOServerEvents.MetaSound()
end

BWOEventGenerator.ProcessSchedule = sequenceProcessor
BWOEventGenerator.ProcessEvents = eventProcessor

-- direct API to allow chaining events from other events
BWOEventGenerator.AddSequence = function(sequence)
    addSequence(sequence)
end

local onClientCommand = function(module, command, player, args)
    if module == "EventManager" then
        if command == "AddSequence" or command == "AddEvent" then
            -- developer tools: these can start any event, so only for admins
            local access = string.lower(tostring(player:getAccessLevel()))
            if access == "admin" then addSequence(command == "AddEvent" and {{args, 1}} or args) end
        elseif command == "SetPlayerStatus" then
            -- players set their own status, admins anybody's
            local access = player:getAccessLevel()
            if args.id == player:getUsername() or access == "admin" or access == "Admin" then
                setPlayerStatus(args)
            end
        elseif command == "BomberExplode" then
            -- sent by the client that controls a suicide bomber; the NPC must exist
            local cluster = args.id and GetBanditClusterData(args.id)
            local brain = cluster and cluster[args.id]
            if brain and brain.program and brain.program.name == "Shahid" and not brain.exploded then
                brain.exploded = true
                BWOServerEvents.ExplodeAt({x = args.x, y = args.y})
            end
        end
    end
end

-- this works only when a new character is created for a joing player
-- while it seems redundant it allows server-side teleport which works better

local function newPlayerManager(playerNum, player)
    dprint("[EVENT_MANAGER][INFO] NEW PLAYER JOINED IN", 3)

    local gmd = BWOGMD.Get()
    if gmd.general.gameStarted then return end

    local teleportCoords = {
        x1 = 11788,
        y1 = 955,
        x2 = 11795,
        y2 = 958,
        z = 0
    }
    
    local x = teleportCoords.x1 + ZombRand(teleportCoords.x2 - teleportCoords.x1)
    local y = teleportCoords.y1 + ZombRand(teleportCoords.y2 - teleportCoords.y1)
    local z = 0
    dprint("[EVENT_MANAGER][INFO] SERVER TELEPORTING TO X: " .. x .. " Y: " .. y, 3)

    player:setX(x)
    player:setY(y)
    player:setZ(z)
    -- player:setLastX(x)
    -- player:setLastY(y)
    -- player:setLastZ(z)

end

Events.OnCreatePlayer.Remove(newPlayerManager)
Events.OnCreatePlayer.Add(newPlayerManager)

Events.EveryOneMinute.Remove(mainProcessor)
Events.EveryOneMinute.Add(BWOTime.Wrap("events", mainProcessor))

Events.OnTick.Remove(eventProcessor)
Events.OnTick.Add(BWOTime.Wrap("events", eventProcessor))

Events.OnClientCommand.Remove(onClientCommand)
Events.OnClientCommand.Add(onClientCommand)