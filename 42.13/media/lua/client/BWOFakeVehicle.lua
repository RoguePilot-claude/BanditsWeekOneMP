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

local function round(num, decimals)
    local mult = 10 ^ decimals
    return floor(num * mult + 0.5) / mult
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

local function removePart(part, vehicle)
    if part._obj then
        local oldSquare = getCell():getGridSquare(part._gx, part._gy, part._gz)
        if oldSquare then
            oldSquare:removeWorldObject(part._obj)
            part._obj = nil
            part._item = nil
        end
    end
end

------------------------------------------------
-- Update a single part (spawn/move/rotate)
------------------------------------------------
local function updatePart(part, vehicle)
    local wx_raw, wy_raw, wz_raw = transformPart(part, vehicle)

    -- integer square pos (stable carry method)
    local gx = floor(wx_raw)
    local gy = floor(wy_raw)
    local gz = floor(wz_raw)

    local square = getCell():getGridSquare(gx, gy, gz)
    if not square then 
        return 
    end

    local offX = round(wx_raw - gx, 2)
    local offY = round(wy_raw - gy, 2)
    local offZ = round(wz_raw - gz, 2)

    local offX = wx_raw - gx
    local offY = wy_raw - gy
    local offZ = wz_raw - gz

    -- force into [0,1)
    if offX < 0 then gx, offX = gx - 1, offX + 1 end
    if offY < 0 then gy, offY = gy - 1, offY + 1 end
    if offZ < 0 then gz, offZ = gz - 1, offZ + 1 end
    if offX > 1 then gx, offX = gx + 1, offX - 1 end
    if offY > 1 then gy, offY = gy + 1, offY - 1 end
    if offZ > 1 then gz, offZ = gz + 1, offZ - 1 end

    -- detect square change
    if part._gx ~= gx or part._gy ~= gy or part._gz ~= gz then
        if part._obj then
            local oldSquare = getCell():getGridSquare(part._gx, part._gy, part._gz)
            if oldSquare then
                oldSquare:removeWorldObject(part._obj)
                part._obj = nil
                part._item = nil
            end
        end
    end

    if not part._obj or not part._item then
        local partSquare = getCell():getGridSquare(gx, gy, gz) or square
        -- every part owns one item and keeps it, so its model does not have to load again on every
        -- tile, and two cars never share a wheel
        part._item = part._item or part._keep or BanditCompatibility.InstanceItem(part.itemType)
        part._keep = part._item
        partSquare:AddWorldInventoryItem(part._item, offX, offY, offZ, false)
        part._obj = part._item:getWorldItem()
        part._gx, part._gy, part._gz = gx, gy, gz
    end

    local obj, item = part._obj, part._item
    if not (obj and item) then 
        return 
    end

    -- Apply offsets (no quantize, just stable carry)
    obj:setOffX(offX)
    obj:setOffY(offY)
    obj:setOffZ(offZ)

    -- Rotations
    item:setWorldXRotation(part.xrot or 0)
    item:setWorldYRotation(part.yrot or 0)

    local visualRot = vehicle.rot 
    local visualSteer = part.steerRot and vehicle.steer or 0

    local angleDeg = deg(visualRot + visualSteer)
    if part.zrot then
        angleDeg = angleDeg + part.zrot
    end
    angleDeg = round(angleDeg, 0)

    local gameRot = (90 + angleDeg) % 360
    if gameRot == 360 then gameRot = 0 end
    item:setWorldZRotation(gameRot)
    -- item:setWorldZRotation(gameRot)

    obj:update()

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
            if chr and chr:isAlive() and BanditUtils.IsController(chr) and chr:getActionStateName() ~= "hitreaction" then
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
    local player = getSpecificPlayer(0)
    local graph = BWOUtils.GetDriveGraph()
    if not player or not graph then return end
    local cell = getCell()
    local px, py = player:getX(), player:getY()

    for _, vehicle in ipairs(BWOFakeVehicle.tab) do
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
        for _, part in pairs(vehicle.parts) do
            if close then updatePart(part, vehicle) else removePart(part, vehicle) end
        end
        if close then
            for i = 1, 4 do
                local lx, ly, lz = getFrontPosition(vehicle, i * i + 2)
                cell:addLamppost(IsoLightSource.new(lx, ly, lz, LIGHT_COLOR.r, LIGHT_COLOR.g, LIGHT_COLOR.b, i * i, 1))
            end
            hitPeople(vehicle, player)
        end
    end
end

Events.OnServerCommand.Add(onServerCommand)
Events.OnTick.Add(onTick)
