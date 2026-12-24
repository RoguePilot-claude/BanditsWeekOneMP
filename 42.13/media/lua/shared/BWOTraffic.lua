require "BWOWeek"
require "BWOUtils"
require "BWOFakeVehicleParts"

-- How a traffic car moves. The server drives the real cars with this and every client runs the same
-- code between two updates, so all players see the same cars.
BWOTraffic = BWOTraffic or {}

local C, M = BWOFakeVehicleParts.CarLightsTemplate, BWOFakeVehicleParts.ModernCarLightsTemplate
BWOTraffic.models = {
    {C, "Base.CarLightsPolice"}, {C, "Base.CarLightsKST"}, {C, "Base.CarNormalBlack"}, {C, "Base.CarNormalBlue"}, {C, "Base.CarNormalTaxi"},
    {M, "Base.ModernCarLightsWestpoint"}, {M, "Base.ModernCar02Beige"}, {M, "Base.ModernCar02Black"}, {M, "Base.ModernCar02Blue"},
    {M, "Base.ModernCar02Green"}, {M, "Base.ModernCar02Gray"}, {M, "Base.ModernCar02Red"}, {M, "Base.ModernCar02White"},
}

BWOTraffic.CRUISE = 45
BWOTraffic.WHEELBASE = 3
BWOTraffic.FRONT = 3.5              -- from the rear axle to the bumper

local TILES = 0.24                  -- tiles per second for each unit of speed
local ACCELERATE, BRAKE = 15, 103   -- units of speed per second
local TURN_SPEED, SLOW_AT = 15, 10
local PI, TWO_PI = math.pi, math.pi * 2

-- the game's % keeps the minus sign (-89 % 360 is -89), so angles are wrapped with floor
BWOTraffic.Wrap = function(a, full)
    return a - math.floor(a / full) * full
end

BWOTraffic.Angle = function(a)
    return BWOTraffic.Wrap(a + PI, TWO_PI) - PI
end

-- the next junction: not back where the car came from, and forwards if there is a choice
local function nextNode(graph, id, previous)
    local node, from = graph[id], previous and graph[previous]
    if not node or not node.links then return nil end
    local all, ahead = {}, {}
    for linked in pairs(node.links) do
        local to = graph[linked]
        if to and linked ~= previous then
            table.insert(all, linked)
            if not from or (node.x - from.x) * (to.x - node.x) + (node.y - from.y) * (to.y - node.y) >= 0 then table.insert(ahead, linked) end
        end
    end
    if #ahead > 0 then return ahead[ZombRand(#ahead) + 1] end
    if #all > 0 then return all[ZombRand(#all) + 1] end
    return previous
end

-- car.route[n] is the n-th junction of the whole trip and car.index the one it is heading for
BWOTraffic.Extend = function(car, graph, count)
    for n = car.index, car.index + count do
        if not car.route[n] then car.route[n] = nextNode(graph, car.route[n - 1], car.route[n - 2]) end
    end
    car.route[car.index - 3] = nil
end

local function step(car, graph, dt, blocked)
    local target = graph[car.route[car.index] or ""]
    local wanted = BWOTraffic.CRUISE
    local steer = 0
    if target then
        local dx, dy = target.x - car.x, target.y - car.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local behind = dx * math.cos(car.rot) + dy * math.sin(car.rot) < 0
        local after = graph[car.route[car.index + 1] or ""]
        if after and (dist < 3 or (dist < 8 and behind)) then
            car.index = car.index + 1
            dx, dy = after.x - car.x, after.y - car.y
        elseif after and dist < SLOW_AT then
            local turn = math.abs(BWOTraffic.Angle(math.atan2(after.y - target.y, after.x - target.x) - math.atan2(dy, dx)))
            wanted = wanted - (wanted - TURN_SPEED) * math.min(turn / (PI / 2), 1)
        end
        local off = BWOTraffic.Angle(math.atan2(dy, dx) - car.rot)
        steer = math.max(-0.6, math.min(0.6, off * 2.8))
        if math.abs(off) > 0.5 then wanted = math.min(wanted, TURN_SPEED) end
    end
    car.steer = steer
    if blocked then wanted = 0 end
    if car.speed < wanted then car.speed = math.min(wanted, car.speed + ACCELERATE * dt)
    else car.speed = math.max(wanted, car.speed - BRAKE * dt) end
    local move = car.speed * TILES * dt
    car.rot = BWOTraffic.Wrap(car.rot + move / BWOTraffic.WHEELBASE * math.tan(steer), TWO_PI)
    car.x = car.x + move * math.cos(car.rot)
    car.y = car.y + move * math.sin(car.rot)
end

-- small steps, so that a slow server takes the same corners as a fast client
BWOTraffic.Move = function(car, graph, seconds, blocked)
    while seconds > 0.001 do
        local dt = math.min(seconds, 0.04)
        step(car, graph, dt, blocked)
        seconds = seconds - dt
    end
end

-- ---------- what a player sees ----------
-- Updates come late, and not all equally late. car.real is the car as it should be at this moment; the
-- car on the screen has its own small distance from it. That distance only shrinks while the car drives,
-- slower than it drives: a car runs a little faster or slower for a moment, but never slides, jumps
-- or goes backwards.
local CATCH_UP, SNAP = 0.35, 14
local delay                          -- the shortest way from the server's clock to ours, in ms

-- how old is an update that was sent at this time of the server's clock? In seconds.
BWOTraffic.Age = function(sentAt, now)
    local way = now - sentAt
    -- creeps up, in case the clocks drift apart
    delay = delay and math.min(delay + 0.5, way) or way
    if way - delay > 5000 then delay = way end
    return math.min((way - delay) / 1000, 1.5)
end

-- data: x, y, rot, speed, index and blocked from the server
BWOTraffic.Receive = function(car, graph, data, age)
    local real = {x = data.x, y = data.y, rot = data.rot, speed = data.speed, steer = 0, index = data.index, route = car.route}
    BWOTraffic.Move(real, graph, age, data.blocked)
    car.real, car.blocked = real, data.blocked
    car.ox, car.oy, car.orot = car.x - real.x, car.y - real.y, BWOTraffic.Angle(car.rot - real.rot)
    if car.ox * car.ox + car.oy * car.oy > SNAP * SNAP then car.ox, car.oy, car.orot = 0, 0, 0 end
end

BWOTraffic.Show = function(car, graph, dt, blocked)
    local real = car.real
    if not real then
        real = {x = car.x, y = car.y, rot = car.rot, speed = car.speed, steer = 0, index = car.index, route = car.route}
        car.real, car.ox, car.oy, car.orot = real, 0, 0, 0
    end
    BWOTraffic.Move(real, graph, dt, blocked)
    local off = math.sqrt(car.ox * car.ox + car.oy * car.oy)
    local way = real.speed * TILES * dt
    if off > 0.001 then
        local keep = 1 - math.min(off * math.min(1, dt * 2.5), way * CATCH_UP) / off
        car.ox, car.oy = car.ox * keep, car.oy * keep
    end
    car.orot = car.orot * (1 - math.min(1, way * 0.5))
    car.x, car.y, car.rot = real.x + car.ox, real.y + car.oy, BWOTraffic.Wrap(real.rot + car.orot, TWO_PI)
    car.speed, car.steer, car.index = real.speed, real.steer, real.index
end

-- is something with this radius on the road in front of the car?
BWOTraffic.InFront = function(car, x, y, radius, distance)
    local c, s = math.cos(car.rot), math.sin(car.rot)
    local dx, dy = x - car.x, y - car.y
    local ahead = dx * c + dy * s
    if ahead < 0.5 or ahead > BWOTraffic.FRONT + distance then return false end
    return math.abs(dy * c - dx * s) < 0.9 + radius
end
