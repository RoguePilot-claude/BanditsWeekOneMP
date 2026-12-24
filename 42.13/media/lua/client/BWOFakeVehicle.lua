require "AABWOTime"
require "BWOWeek"
require "BWOTraffic"

-- Draws the traffic. The server drives the cars (BWOTrafficServer); this moves them smoothly
-- between two updates and makes them hit people.
BWOFakeVehicle = BWOFakeVehicle or {}
BWOFakeVehicle.tab = {}

local floor, sin, cos, deg = math.floor, math.sin, math.cos, math.deg
local LIGHT_COLOR = {r = 1, g = 1, b = 0.8}
local PLAYER_CLOSE_DISTANCE = 70

local function newCar(id, model, x, y, rot)
    local m = BWOTraffic.models[model] or BWOTraffic.models[1]
    return {id = id, parts = BWOFakeVehicleParts.InstanceParts(m[1], m[2]), x = x, y = y, z = 0, rot = rot, steer = 0, speed = 0,
            route = {}, index = 1}
end

-- a car that only this player sees, for the debug menu
function BWOFakeVehicle.Add(params)
    local graph = BWOUtils.GetDriveGraph()
    local x, y = params.startX or params.x, params.startY or params.y
    if not graph or not x or not y then return end
    local car = newCar("own" .. ZombRand(1000000), 1, x, y, 0)
    car.parts = params.parts or car.parts
    car.own = true
    car.route = {(BWOUtils.GetNearestDriveNodeId(x, y, graph))}
    table.insert(BWOFakeVehicle.tab, car)
end

-- the game takes a free emitter back when its sound is over, so every sound gets a new one
local function play(vehicle, slot, soundName)
    local s = vehicle[slot]
    if s and s.emitter:isPlaying(s.id) then
        s.emitter:setPos(vehicle.x, vehicle.y, vehicle.z)
        if s.name == soundName then return end
    end
    local emitter = getWorld():getFreeEmitter(vehicle.x, vehicle.y, vehicle.z)
    vehicle[slot] = {emitter = emitter, name = soundName, id = BWOLayer.SoundHere(emitter, soundName)}
end
local function playSoundVehicle(vehicle, soundName) play(vehicle, "sound", soundName) end

local function horn(vehicle)
    local now = getTimestampMs()
    if (vehicle.hornAt or 0) > now then return end
    vehicle.hornAt = now + 5000 + ZombRand(8000)
    play(vehicle, "horn", "BWOCarHorn")
end

------------------------------------------------
-- Transform local offsets into world coordinates
------------------------------------------------
local function transformPart(part, vehicle)
    local rot = vehicle.rot or 0
    local s, c = cos(rot), sin(rot)
    local lx, ly = part.xoffset or 0, part.yoffset or 0
    local wx = vehicle.x + (lx * c) + (ly * s)
    local wy = vehicle.y - (lx * s) + (ly * c)
    local wz = vehicle.z + (part.zoffset or 0)
    return wx, wy, wz
end

------------------------------------------------
-- Every part is drawn afresh in every frame, at its exact place and angle, the way the game draws a
-- fishing float. Nothing lies on the map, so the map never has to be drawn again for a car.
-- Drawn like this, an item can only turn around its upright axis: the wheels have a model that stands up.
------------------------------------------------
local ticks = 0
local EDGE = 300                -- a car just outside the screen can still reach into it

local function isOnScreen(x, y, z, edge)
    local core = getCore()
    local sx, sy = isoToScreenX(0, x, y, z), isoToScreenY(0, x, y, z)
    return sx > -edge and sy > -edge and sx < core:getScreenWidth() + edge and sy < core:getScreenHeight() + edge
end

local function drawCar(vehicle)
    local cell = getCell()
    for _, part in pairs(vehicle.parts) do
        part.item = part.item or BanditCompatibility.InstanceItem(part.itemType)
        local x, y, z = transformPart(part, vehicle)
        local square = part.item and (cell:getGridSquare(floor(x), floor(y), floor(z)) or cell:getGridSquare(floor(vehicle.x), floor(vehicle.y), 0))
        if square then
            Render3DItem(part.item, square, x, y, z, BWOTraffic.Wrap(90 + deg(vehicle.rot + (part.steerRot and vehicle.steer or 0)) + (part.zrot or 0), 360))
        end
    end
end

local drawFails = 0
BWOFakeVehicle.drawn = 0        -- for the fps line
local function drawCars()
    local now = getTimestampMs()
    for _, vehicle in ipairs(BWOFakeVehicle.tab) do
        if vehicle.near and (vehicle.skipUntil or 0) < now then
            local ok, err = pcall(drawCar, vehicle)
            if ok then BWOFakeVehicle.drawn = BWOFakeVehicle.drawn + 1
            else
                vehicle.skipUntil = now + 5000
                drawFails = drawFails + 1
                if drawFails <= 5 then print("[BWO][ERR] car drawing: " .. tostring(err)) end
            end
        end
    end
end

------------------------------------------------
-- Collision check for body only
------------------------------------------------
local function inBoundary(body, vehicle, px, py)
    local halfW = body.width / 2
    local wheelbase = body.wheelbase or 4.0
    local frontOverhang = body.frontOverhang or 0.5
    local rearOverhang  = body.rearOverhang  or 0.5
    local rot = vehicle.rot or 0

    local s, c = cos(rot), sin(rot)
    local localCorners = {
        {-halfW, -rearOverhang},                -- rear-left
        { halfW, -rearOverhang},                -- rear-right
        { halfW, wheelbase + frontOverhang},    -- front-right
        {-halfW, wheelbase + frontOverhang},    -- front-left
    }

    local corners = {}
    for i = 1, 4 do
        local lx, ly = localCorners[i][1], localCorners[i][2]
        local wx = vehicle.x + (lx * c) + (ly * s)
        local wy = vehicle.y - (lx * s) + (ly * c)
        corners[i] = {wx, wy}
    end

    for i = 1, 4 do
        local j = (i % 4) + 1
        local x1, y1 = corners[i][1], corners[i][2]
        local x2, y2 = corners[j][1], corners[j][2]

        local ex, ey = x2 - x1, y2 - y1
        local pxv, pyv = px - x1, py - y1
        if (ex * pyv - ey * pxv) < 0 then
            return false
        end
    end

    return true
end

local function getFrontPosition(vehicle, offset)
    local body = vehicle.parts.body
    local rot = vehicle.rot
    local dirX, dirY = math.cos(rot), math.sin(rot)

    -- distance from ref point to the front bumper
    local dist = (body.wheelbase or 3) + (body.frontOverhang or 0.5) + offset

    -- world coords of front center
    local fx = math.floor(vehicle.x + dirX * dist)
    local fy = math.floor(vehicle.y + dirY * dist)
    local fz = math.floor(vehicle.z + (body.zoffset or 0))

    return fx, fy, fz
end

------------------------------------------------
-- Updates from the server
------------------------------------------------
local function remove(index)
    local vehicle = BWOFakeVehicle.tab[index]
    for _, slot in ipairs({"sound", "horn"}) do
        local s = vehicle[slot]
        if s then s.emitter:stopSound(s.id) end
    end
    table.remove(BWOFakeVehicle.tab, index)
end

local function onServerCommand(module, command, args)
    if module ~= "BWOTraffic" or command ~= "Cars" then return end
    local byId, seen = {}, {}
    local graph, now = BWOUtils.GetDriveGraph(), getTimestampMs()
    for _, vehicle in ipairs(BWOFakeVehicle.tab) do byId[vehicle.id] = vehicle end
    for _, data in pairs(args.cars or {}) do
        seen[data.id] = true
        local vehicle = byId[data.id]
        if not vehicle then
            vehicle = newCar(data.id, data.m, data.x, data.y, data.r)
            vehicle.index, vehicle.speed = data.i, data.s
            table.insert(BWOFakeVehicle.tab, vehicle)
        end
        for n, id in pairs(data.n) do vehicle.route[data.i + n - 1] = id end
        if graph then
            BWOTraffic.Receive(vehicle, graph, {x = data.x, y = data.y, rot = data.r, speed = data.s, index = data.i, blocked = data.b}, BWOTraffic.Age(data.t, now))
        end
    end
    if args.full then
        for i = #BWOFakeVehicle.tab, 1, -1 do
            local vehicle = BWOFakeVehicle.tab[i]
            if not vehicle.own and not seen[vehicle.id] then remove(i) end
        end
    end
end

------------------------------------------------
-- Headlights. Every new light makes the game work out the light of the whole screen again, so they
-- are only there in the dark, for cars near the screen, and all change at the same moment.
------------------------------------------------
local LIGHT_MS, LIGHT_LIFE = 300, 14        -- the life is in 1/30 s, a little longer than the pause
local lightsAt = 0

local function headlights(vehicle)
    for _, light in ipairs({{5, 6}, {13, 11}}) do
        local x, y, z = getFrontPosition(vehicle, light[1])
        getCell():addLamppost(IsoLightSource.new(x, y, z, LIGHT_COLOR.r, LIGHT_COLOR.g, LIGHT_COLOR.b, light[2], LIGHT_LIFE))
    end
end

------------------------------------------------
-- Every frame
------------------------------------------------
local last

local function hitPeople(vehicle, player)
    local body = vehicle.parts.body
    if vehicle.speed <= 1 then return end
    for id, light in pairs(BanditZombie.CacheLight) do
        if math.abs(light.x - vehicle.x) < 6 and math.abs(light.y - vehicle.y) < 6 and light.z < 1 and inBoundary(body, vehicle, light.x, light.y) then
            local chr = BanditZombie.GetInstanceById(id)
            -- one client owns each NPC; only that one does the damage
            vehicle.hits = vehicle.hits or {}
            if chr and not chr:getVehicle() and (vehicle.hits[id] or 0) < getTimestampMs() and chr:isAlive() and BanditUtils.IsController(chr) and chr:getActionStateName() ~= "hitreaction" then
                vehicle.hits[id] = getTimestampMs() + 1500
                if vehicle.speed > 6 then
                    chr:Hit(BanditCompatibility.InstanceItem("Base.AssaultRifle"), getCell():getFakeZombieForHit(), floor(vehicle.speed * 0.1), false, 1, false)
                    playSoundVehicle(vehicle, "VehicleHitCharacter")
                else
                    chr:changeState(ZombieOnGroundState.instance())
                    playSoundVehicle(vehicle, "VehicleRunOverBody")
                end
            end
        end
    end
    -- everybody handles being hit on their own computer
    if vehicle.speed > 6 and not player:getVehicle() and player:getZ() < 1 and not player:isGhostMode()
        and inBoundary(body, vehicle, player:getX(), player:getY()) and (vehicle.hitAt or 0) < getTimestampMs() then
        vehicle.hitAt = getTimestampMs() + 1500
        player:Hit(BanditCompatibility.InstanceItem("Base.AssaultRifle"), getCell():getFakeZombieForHit(), floor(vehicle.speed * 0.1), false, 1, false)
        player:clearVariable("BumpFallType")
        player:setBumpType("stagger")
        player:setBumpFall(true)
        player:setBumpFallType("pushedBehind")
        playSoundVehicle(vehicle, "VehicleHitCharacter")
    end
end

local function onTick()
    local now = getTimestampMs()
    local dt = last and math.min((now - last) / 1000, 1) or 0
    last = now
    ticks = ticks + 1
    local player = getSpecificPlayer(0)
    local graph = BWOUtils.GetDriveGraph()
    if not player or not graph then return end
    local px, py = player:getX(), player:getY()
    local lit = now - lightsAt >= LIGHT_MS and getClimateManager():getNightStrength() > 0.35
    if lit then lightsAt = now end

    for n, vehicle in ipairs(BWOFakeVehicle.tab) do
        -- stop for this player at once, without waiting for the server
        local blocked = vehicle.blocked or BWOTraffic.InFront(vehicle, px, py, player:getVehicle() and 1.2 or 0.4, 6)
        if blocked then
            if vehicle.speed > 3 then playSoundVehicle(vehicle, "VehicleHandBrake") end
            horn(vehicle)
        end
        if vehicle.own then BWOTraffic.Extend(vehicle, graph, 6) end
        BWOTraffic.Show(vehicle, graph, dt, blocked)

        local dx, dy = px - vehicle.x, py - vehicle.y
        local close = dx * dx + dy * dy < PLAYER_CLOSE_DISTANCE * PLAYER_CLOSE_DISTANCE
        local near = close and isOnScreen(vehicle.x, vehicle.y, vehicle.z, EDGE)
        vehicle.near = near
        if near and lit then headlights(vehicle) end
        if close and (ticks + n) % 3 == 0 then hitPeople(vehicle, player) end
    end
end

Events.OnServerCommand.Add(onServerCommand)
Events.OnTick.Add(BWOTime.Wrap("cars", onTick))
Events.RenderOpaqueObjectsInWorld.Add(BWOTime.Wrap("draw", drawCars))
