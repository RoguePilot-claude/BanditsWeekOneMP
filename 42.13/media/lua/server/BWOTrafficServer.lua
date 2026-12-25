require "BWOTraffic"

-- Drives the traffic for everybody and tells every player about the cars around them.
BWOTrafficServer = BWOTrafficServer or {}

BWOTrafficServer.cars = {}
BWOTrafficServer.sent = 0

local SHOW = 120                    -- players hear about cars this close
local SPAWN_MIN, SPAWN_MAX, FORGET = 85, 350, 450
local STUCK = 40                    -- seconds before a blocked car goes away

local lastId, last, lastLook, lastSend, lastSpawn = 0, nil, 0, 0, 0
local nodes

-- the sandbox number by day, a third at night, none from the outbreak on
BWOTrafficServer.Target = function()
    local general = BWOGMD.Get().general
    if not general or not general.gameStarted or (general.wa or 0) >= BWOWeek.OUTBREAK then return 0 end
    local max = BWOWeek.Option("TrafficCars", 14)
    local hour = getGameTime():getHour()
    if hour < 6 or hour >= 22 then return math.ceil(max / 3) end
    return max
end

local function closest(players, x, y)
    local best = math.huge
    for i = 1, #players do best = math.min(best, BanditUtils.DistTo(x, y, players[i]:getX(), players[i]:getY())) end
    return best
end

local function spawn(graph, players)
    if not nodes then
        nodes = {}
        for id in pairs(graph) do table.insert(nodes, id) end
    end
    if #nodes == 0 then return end
    for try = 1, 15 do
        local id = nodes[ZombRand(#nodes) + 1]
        local node = graph[id]
        local dist = closest(players, node.x, node.y)
        local free = dist > SPAWN_MIN and dist < SPAWN_MAX
        for _, other in ipairs(BWOTrafficServer.cars) do
            if BanditUtils.DistTo(other.x, other.y, node.x, node.y) < 12 then free = false end
        end
        if free then
            lastId = lastId + 1
            local car = {id = lastId, model = ZombRand(#BWOTraffic.models) + 1, x = node.x, y = node.y, rot = 0, steer = 0, speed = 15, route = {id}, index = 2, stuck = 0}
            BWOTraffic.Extend(car, graph, 6)
            local to = graph[car.route[2] or ""]
            if to then
                car.rot = BWOTraffic.Wrap(math.atan2(to.y - node.y, to.x - node.x), math.pi * 2)
                table.insert(BWOTrafficServer.cars, car)
                return
            end
        end
    end
end

-- people, parked cars and other traffic; attackers and zombies are not a reason to stop
local function obstacles(players)
    local list = {}
    for i = 1, #players do
        if not players[i]:getVehicle() then table.insert(list, {players[i]:getX(), players[i]:getY(), 0.4}) end
    end
    local zombies = getCell():getZombieList()
    for i = 0, zombies:size() - 1 do
        local zombie = zombies:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        local brain = cluster and cluster[id]
        if brain and not brain.hostile and not brain.hostileP and zombie:getZ() < 1 and zombie:isAlive() then
            table.insert(list, {zombie:getX(), zombie:getY(), 0.3})
        end
    end
    -- the game gives a set here, which has no get()
    for _, vehicle in ipairs(getCell():getVehicles():toArray()) do
        table.insert(list, {vehicle:getX(), vehicle:getY(), 1.2})
    end
    return list
end

local function isBlocked(car, list)
    for i = 1, #list do
        local o = list[i]
        if math.abs(o[1] - car.x) < 14 and math.abs(o[2] - car.y) < 14 and BWOTraffic.InFront(car, o[1], o[2], o[3], 6) then return true end
    end
    for _, other in ipairs(BWOTrafficServer.cars) do
        if other ~= car and math.abs(other.x - car.x) < 16 and math.abs(other.y - car.y) < 16 then
            -- the middle of the other car
            local ox, oy = other.x + math.cos(other.rot) * 1.5, other.y + math.sin(other.rot) * 1.5
            if BWOTraffic.InFront(car, ox, oy, 0.9, 6) then
                -- behind another car: wait; at a crossing the older car goes first
                local same = math.cos(other.rot - car.rot) > 0.5
                if same or other.id < car.id then return true end
            end
        end
    end
    return false
end

local function pack(car)
    local nodesAhead = {}
    for n = 0, 5 do nodesAhead[n + 1] = car.route[car.index + n] end
    return {id = car.id, m = car.model, x = car.x, y = car.y, r = car.rot, s = car.speed, i = car.index, n = nodesAhead, b = car.blocked == true, t = car.at or getTimestampMs()}
end

local function send(players, only)
    for i = 1, #players do
        local list = {}
        for _, car in ipairs(only or BWOTrafficServer.cars) do
            if BanditUtils.DistTo(car.x, car.y, players[i]:getX(), players[i]:getY()) < SHOW then table.insert(list, pack(car)) end
        end
        if not only or #list > 0 then
            sendServerCommand(players[i], "BWOTraffic", "Cars", {full = only == nil, cars = list})
            BWOTrafficServer.sent = BWOTrafficServer.sent + 1
        end
    end
end

local function onTick()
    local now = getTimestampMs()
    local dt = last and math.min((now - last) / 1000, 0.5) or 0
    last = now
    local graph = BWOUtils.GetDriveGraph()
    local cars = BWOTrafficServer.cars
    local target = BWOTrafficServer.Target()
    if not graph or (target == 0 and #cars == 0) then return end
    local players = BWOUtils.GetAllPlayers()

    if #players == 0 then
        BWOTrafficServer.cars = {}
        return
    end

    if now - lastLook > 200 then
        local seconds = math.min((now - lastLook) / 1000, 1)
        lastLook = now
        local list = obstacles(players)
        local changed = {}
        for _, car in ipairs(cars) do
            local blocked = isBlocked(car, list)
            if blocked ~= car.blocked then
                car.blocked = blocked
                table.insert(changed, car)
            end
            car.stuck = blocked and car.stuck + seconds or 0
        end
        if #changed > 0 then send(players, changed) end
    end

    for i = #cars, 1, -1 do
        local car = cars[i]
        BWOTraffic.Extend(car, graph, 6)
        BWOTraffic.Move(car, graph, dt, car.blocked)
        car.at = now
        local dist = closest(players, car.x, car.y)
        if car.stuck > STUCK or dist > FORGET or (#cars > target and dist > SPAWN_MIN) then table.remove(cars, i) end
    end

    if #cars < target and now - lastSpawn > 1000 then
        lastSpawn = now
        spawn(graph, players)
    end
    if now - lastSend > 1000 then
        lastSend = now
        send(players)
    end
end

if isServer() then Events.OnTick.Add(BWOTime.Wrap("traffic", onTick)) end
