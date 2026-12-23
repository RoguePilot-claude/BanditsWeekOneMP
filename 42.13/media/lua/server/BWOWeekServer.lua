require "BWOGMD"
require "BWOAreas"
require "BWOUtils"
require "BWOWeek"

-- Server side of the full week: population, outbreak and nuke damage over time.
BWOWeekServer = BWOWeekServer or {}

-- hours since the scenario start; 0 while everybody is still in the waiting room
BWOWeekServer.WorldAge = function()
    return math.floor(BWOUtils.GetWorldAge())
end

-- hour and minute of the scenario
BWOWeekServer.Now = function()
    return BWOWeekServer.WorldAge(), getGameTime():getMinutes()
end

local function started()
    local gmd = BWOGMD.Get()
    return gmd.general and gmd.general.gameStarted
end

-- removes vanilla zombies above the limit for the current hour
BWOWeekServer.LimitZombies = function()
    local max = 0
    if started() then max = BWOWeek.ZombieMax(BWOWeekServer.WorldAge()) end
    if not max then return 0 end

    local queue = GetBanditModData().Queue or {}
    local list = getCell():getZombieList()
    local cnt, removed = 0, 0
    for i = list:size() - 1, 0, -1 do
        local zombie = list:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        if not (cluster and cluster[id]) and not queue[id] and zombie:isAlive() and not zombie:isReanimatedPlayer() then
            cnt = cnt + 1
            if cnt > max then
                zombie:removeFromWorld()
                zombie:removeFromSquare()
                removed = removed + 1
            end
        end
    end
    return removed
end

-- the outbreak: civilians get a full infection, which makes their client turn them
BWOWeekServer.TurnCivilians = function(wa)
    local chance = BWOWeek.TurnChance(wa)
    if chance <= 0 then return 0 end
    local turned = 0
    for c = 0, BanditClusterCount - 1 do
        local dirty = false
        for _, brain in pairs(BanditClusters[c]) do
            local program = brain.program and brain.program.name
            if program and BWOWeek.CivilianPrograms[program] and (brain.infection or 0) < 100 and ZombRandFloat(0, 100) < chance then
                brain.infection = 100
                dirty = true
                turned = turned + 1
            end
        end
        if dirty then TransmitBanditClusterExpicit(c) end
    end
    return turned
end

-- nuke damage, spread over many ticks: a full blast is over 150,000 squares
local burns = {}

BWOWeekServer.BurnArea = function(x, y, r)
    for _, b in ipairs(burns) do
        if BWOUtils.IsInCircle(x, y, b.x, b.y, r / 2) then return end
    end
    table.insert(burns, {x = x, y = y, r = r, row = -r})
end

local function processBurns()
    local burn = burns[1]
    if not burn then return end
    local cell = getCell()
    local y = burn.y + burn.row
    for x = burn.x - burn.r, burn.x + burn.r do
        if BWOUtils.IsInCircle(x, y, burn.x, burn.y, burn.r) then
            for z = 0, 7 do
                local square = cell:getGridSquare(x, y, z)
                if square then square:BurnWalls(false, true) end
            end
        end
    end
    burn.row = burn.row + 1
    if burn.row > burn.r then table.remove(burns, 1) end
end

local function setVar(name, value)
    getSandboxOptions():set(name, value)
    SandboxVars[name] = value
end

-- on a dedicated server OnGameStart never fires, so residents had no homes or jobs
local function onServerStarted()
    BWOAreas.ExtendData()
    for name, value in pairs({Alarm = 1, VehicleStoryChance = 1, ZoneStoryChance = 1, SurvivorHouseChance = 1,
                              MaximumLootedBuildingRooms = 0, MaximumRatIndex = 0, RuralLooted = 0, Helicopter = 1, MetaEvent = 1}) do
        local ok = pcall(setVar, name, value)
        if not ok then print("[BWO][WARN] sandbox option not available: " .. name) end
    end
    local power = BWOGMD.Get().general.power
    BWOWeek.ApplyPower(power == nil or power)
    print("[BWO] week server ready, hour " .. BWOWeekServer.WorldAge())
end

-- called by the scenario every game minute
BWOWeekServer.Minute = function()
    if not started() then return end
    local wa = BWOWeekServer.WorldAge()
    local general = BWOGMD.Get().general
    if general.wa ~= wa then
        general.wa = wa
        if general.nuked and wa >= BWOWeek.FALLOUT and general.power ~= false then
            general.power = false
            BWOWeek.ApplyPower(false)
        end
        BWOGMD.Transmit()
        print("[BWO] hour " .. wa .. ", zombie limit " .. tostring(BWOWeek.ZombieMax(wa)))
    end
    BWOWeekServer.TurnCivilians(wa)
    BWOPlaceEvents.Process()
end

local function onTick(ticks)
    if not isServer() then return end
    processBurns()
    if ticks % 10 == 0 then BWOWeekServer.LimitZombies() end
end

Events.OnServerStarted.Remove(onServerStarted)
Events.OnServerStarted.Add(onServerStarted)
Events.OnTick.Remove(onTick)
Events.OnTick.Add(onTick)
