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

BWOTraffic.Angle = function(a)
    return (a + PI) % TWO_PI - PI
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
    car.rot = (car.rot + move / BWOTraffic.WHEELBASE * math.tan(steer)) % TWO_PI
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

-- is something with this radius on the road in front of the car?
BWOTraffic.InFront = function(car, x, y, radius, distance)
    local c, s = math.cos(car.rot), math.sin(car.rot)
    local dx, dy = x - car.x, y - car.y
    local ahead = dx * c + dy * s
    if ahead < 0.5 or ahead > BWOTraffic.FRONT + distance then return false end
    return math.abs(dy * c - dx * s) < 0.9 + radius
end
