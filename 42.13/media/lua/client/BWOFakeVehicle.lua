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
            route = {}, index = 1, ex = 0, ey = 0, er = 0,
            emitter = getWorld():getFreeEmitter(x, y, 0), emitter2 = getWorld():getFreeEmitter(x, y, 0)}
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

local function playSoundVehicle(vehicle, soundName)
    vehicle.emitter:setPos(vehicle.x, vehicle.y, vehicle.z)
    if not vehicle.emitter:isPlaying(soundName) then
        vehicle.emitter:playSound(soundName)
    end
end

local function playSoundVehicle2(vehicle, soundName)
    vehicle.emitter2:setPos(vehicle.x, vehicle.y, vehicle.z)
    if not vehicle.emitter2:isPlaying(soundName) then
        vehicle.emitter2:playSound(soundName)
    end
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
-- The game draws an item from a picture that it makes once for every angle, and draws nothing at
-- all until that picture is ready. So a part that turns to a new angle keeps its old picture for a
-- moment, while a second copy at the new angle gets its picture made; then the copies swap.
------------------------------------------------
local ANGLE_STEP = 4          -- degrees between two pictures
local PICTURE_MS, PICTURE_TICKS = 120, 5
local pictures = {}           -- angles that are ready, for each item type and zoom
local ticks = 0

local function takeAway(copy)
    if copy and copy.obj then
        local square = getCell():getGridSquare(copy.gx, copy.gy, copy.gz)
        if square then square:removeWorldObject(copy.obj) end
        copy.obj = nil
    end
end

local function removePart(part, vehicle)
    takeAway(part._front)
    takeAway(part._back)
    part._turning = nil
end

local function newCopy(part)
    local item = BanditCompatibility.InstanceItem(part.itemType)
    if not item then return nil end
    return {item = item, xrot = part.xrot or 0, yrot = part.yrot or 0}
end

local function setAngle(copy, angle)
    copy.angle = angle
    copy.item:setWorldZRotation(angle)
end

-- the copy keeps its item from tile to tile, so its model does not have to load again
local function putCopy(copy, square, gx, gy, gz, offX, offY, offZ)
    if copy.obj and (copy.gx ~= gx or copy.gy ~= gy or copy.gz ~= gz) then takeAway(copy) end
    if not copy.obj then
        square:AddWorldInventoryItem(copy.item, offX, offY, offZ, false)
        -- the game lays every item flat when it is put down; without this the wheels lie on their side
        copy.item:setWorldXRotation(copy.xrot)
        copy.item:setWorldYRotation(copy.yrot)
        copy.item:setWorldZRotation(copy.angle)
        copy.obj = copy.item:getWorldItem()
        copy.gx, copy.gy, copy.gz = gx, gy, gz
    end
    if not copy.obj then return end
    copy.obj:setOffX(offX)
    copy.obj:setOffY(offY)
    copy.obj:setOffZ(offZ)
    copy.obj:update()
end

-- pictures are only made for things that are on the screen
local function isOnScreen(x, y, z, edge)
    edge = edge or 0
    local core = getCore()
    local zoom = core:getZoom(0)
    local sx, sy = isoToScreenX(0, x, y, z), isoToScreenY(0, x, y, z)
    return sx > -edge and sy > -edge and sx < core:getScreenWidth() + edge and sy < core:getScreenHeight() + edge, zoom
end

local function angleBetween(a, b)
    local d = math.abs(a - b) % 360
    return d > 180 and 360 - d or d
end

------------------------------------------------
-- Update a single part (spawn/move/rotate)
------------------------------------------------
local function updatePart(part, vehicle)
    local wx, wy, wz = transformPart(part, vehicle)
    local gx, gy, gz = floor(wx), floor(wy), floor(wz)
    local square = getCell():getGridSquare(gx, gy, gz)
    if not square then
        removePart(part)            -- driven out of the loaded part of the map
        return
    end
    local offX, offY, offZ = wx - gx, wy - gy, wz - gz

    local wanted = (90 + deg(vehicle.rot + (part.steerRot and vehicle.steer or 0)) + (part.zrot or 0)) % 360
    local angle = (floor(wanted / ANGLE_STEP + 0.5) * ANGLE_STEP) % 360

    local front = part._front
    if not front then
        front = newCopy(part)
        if not front then return end
        setAngle(front, angle)
        part._front = front
    end

    local visible, zoom = isOnScreen(wx, wy, wz)
    -- close up, the game can use a second, sharper set of pictures
    local key = part.itemType .. (zoom < 0.75 and "+" or "")
    local ready = pictures[key]
    if not ready then ready = {}; pictures[key] = ready end
    local now = getTimestampMs()

    if part._turning then
        -- the time only counts while the new picture is really being drawn
        if not visible then
            part._turning.at, part._turning.tick = now, ticks
        elseif now - part._turning.at >= PICTURE_MS and ticks - part._turning.tick >= PICTURE_TICKS then
            ready[part._back.angle] = true
            part._front, part._back = part._back, front
            takeAway(part._back)
            front = part._front
            part._turning = nil
        end
    -- a little slack, so that a car between two angles does not jump back and forth
    elseif angle ~= front.angle and angleBetween(wanted, front.angle) > ANGLE_STEP * 0.7 then
        if ready[angle] or not visible then
            setAngle(front, angle)
        else
            part._back = part._back or newCopy(part)
            if part._back then
                setAngle(part._back, angle)
                part._turning = {at = now, tick = ticks}
            end
        end
    end

    putCopy(front, square, gx, gy, gz, offX, offY, offZ)
    if part._turning then putCopy(part._back, square, gx, gy, gz, offX, offY, offZ) end
end

------------------------------------------------
-- The game keeps a drawing of every piece of the map (8 x 8 tiles) and only draws it again when it is
-- told that something changed. The body and the wheels can be in two pieces, so all of them are
-- told at the same moment; or the wheels move on while the old picture of the body stays.
------------------------------------------------
local REDRAW_MS = 100
local redrawFails = false
local function redraw(vehicle, now)
    if redrawFails or now - (vehicle.drawnAt or 0) < REDRAW_MS then return end
    local body = vehicle.parts.body and vehicle.parts.body._front
    local angle = body and body.angle
    if vehicle.drawnX and math.abs(vehicle.x - vehicle.drawnX) + math.abs(vehicle.y - vehicle.drawnY) < 0.02
        and vehicle.drawnRot == vehicle.rot and vehicle.drawnAngle == angle and vehicle.drawnSteer == vehicle.steer then return end
    if not isOnScreen(vehicle.x, vehicle.y, vehicle.z) and not (body and body.obj and isOnScreen(body.gx, body.gy, body.gz)) then return end
    vehicle.drawnAt, vehicle.drawnX, vehicle.drawnY = now, vehicle.x, vehicle.y
    vehicle.drawnRot, vehicle.drawnAngle, vehicle.drawnSteer = vehicle.rot, angle, vehicle.steer
    local told = {}
    for _, part in pairs(vehicle.parts) do
        for _, copy in pairs({part._front, part._back}) do
            if copy.obj then
                local piece = floor(copy.gx / 8) .. "," .. floor(copy.gy / 8) .. "," .. copy.gz
                if not told[piece] then
                    told[piece] = true
                    local ok, err = pcall(function() copy.obj:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_REDRAW) end)
                    if not ok then
                        redrawFails = true
                        print("[BWO][ERR] car redraw: " .. tostring(err))
                        return
                    end
                end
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
    for _, part in pairs(vehicle.parts) do removePart(part, vehicle) end
    vehicle.emitter:stopAll()
    vehicle.emitter2:stopAll()
    table.remove(BWOFakeVehicle.tab, index)
end

local function onServerCommand(module, command, args)
    if module ~= "BWOTraffic" or command ~= "Cars" then return end
    local byId, seen = {}, {}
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
        local dx, dy = data.x - vehicle.x, data.y - vehicle.y
        if dx * dx + dy * dy > 100 or vehicle.index > data.i + 2 then
            -- too far off to hide
            vehicle.x, vehicle.y, vehicle.rot, vehicle.index = data.x, data.y, data.r, data.i
            vehicle.ex, vehicle.ey, vehicle.er = 0, 0, 0
        else
            vehicle.ex, vehicle.ey, vehicle.er = dx, dy, BWOTraffic.Angle(data.r - vehicle.rot)
            vehicle.index = math.max(vehicle.index, data.i)
        end
        vehicle.speed = data.s
        vehicle.blocked = data.b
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
            if chr and (vehicle.hits[id] or 0) < getTimestampMs() and chr:isAlive() and BanditUtils.IsController(chr) and chr:getActionStateName() ~= "hitreaction" then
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
    local dt = last and math.min((now - last) / 1000, 0.25) or 0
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
        local blocked = vehicle.blocked or (not player:getVehicle() and BWOTraffic.InFront(vehicle, px, py, 0.4, 6))
        if blocked then
            if vehicle.speed > 3 then playSoundVehicle(vehicle, "VehicleHandBrake") end
            playSoundVehicle2(vehicle, "BWOCarHorn")
        end
        if vehicle.own then BWOTraffic.Extend(vehicle, graph, 6) end
        BWOTraffic.Move(vehicle, graph, dt, blocked)

        -- drift to where the server has the car
        local share = math.min(1, dt * 2.5)
        vehicle.x, vehicle.ex = vehicle.x + vehicle.ex * share, vehicle.ex * (1 - share)
        vehicle.y, vehicle.ey = vehicle.y + vehicle.ey * share, vehicle.ey * (1 - share)
        vehicle.rot, vehicle.er = (vehicle.rot + vehicle.er * share) % (math.pi * 2), vehicle.er * (1 - share)

        local dx, dy = px - vehicle.x, py - vehicle.y
        local close = dx * dx + dy * dy < PLAYER_CLOSE_DISTANCE * PLAYER_CLOSE_DISTANCE
        local near = close and isOnScreen(vehicle.x, vehicle.y, vehicle.z, 500)
        -- a car that nobody sees only has to be about right
        -- and the screen only shows a new place after redraw(), so the parts move at the same moment
        local due = redrawFails or now - (vehicle.placedAt or 0) >= REDRAW_MS
        if not close or (near and due) or (not near and (ticks + n) % 15 == 0) then
            vehicle.placedAt = now
            for _, part in pairs(vehicle.parts) do
                if close then updatePart(part, vehicle) else removePart(part, vehicle) end
            end
            if near then redraw(vehicle, now) end
        end
        if near and lit then headlights(vehicle) end
        if close and (ticks + n) % 3 == 0 then hitPeople(vehicle, player) end
    end
end

Events.OnServerCommand.Add(onServerCommand)
Events.OnTick.Add(onTick)
