require "BWOUtils"
require "BWOWeek"
require "BWOGMD"

-- Police, SWAT, paramedics, hazmat teams and firefighters who drive in after a crime or a fire.
-- Clients report crimes; the server decides who comes, finds fires and puts them out.
BWOEmergency = BWOEmergency or {}

-- until: last scenario hour; cooldown: game minutes; delay: real seconds
BWOEmergency.services = {
    Police = {untilHour = 110, cooldown = 30, delay = 12, size = 2, program = "Police", occupation = "Police", desc = "Cops",
              cids = {Bandit.clanMap.PoliceBlue, Bandit.clanMap.PoliceGray}, vehicle = "Base.PickUpVanLightsPolice"},
    SWAT = {untilHour = 110, cooldown = 120, delay = 20, size = 6, program = "Police", occupation = "Police", desc = "SWAT",
            cids = {Bandit.clanMap.SWAT}, vehicle = "Base.StepVan_LouisvilleSWAT"},
    Medics = {untilHour = 90, cooldown = 45, delay = 15, size = 2, program = "Medic", occupation = "Medic", desc = "Paramedics",
              cids = {Bandit.clanMap.Medic}, vehicle = "Base.VanAmbulance"},
    Hazmats = {untilHour = 120, cooldown = 50, delay = 15, size = 3, program = "Medic", occupation = "Medic", desc = "Paramedics",
               cids = {Bandit.clanMap.MedicHazmat}, vehicle = "Base.VanAmbulance"},
    Fireman = {untilHour = 110, cooldown = 25, delay = 10, size = 4, program = "Fireman", occupation = "Fireman", desc = "Firemen",
               cids = {Bandit.clanMap.Fireman}, vehicle = "Base.PickUpTruckLightsFire"},
}

local AREA = 150         -- a team on its way covers this many tiles
local MAX_VEHICLES = 6

BWOEmergency.calls = {}      -- teams still on their way
BWOEmergency.answered = {}   -- recent calls, for the cooldown
BWOEmergency.vehicles = {}

-- phoned: somebody rang; that must not keep the police from coming for a crime afterwards
BWOEmergency.Call = function(kind, x, y, hostile, who, phoned)
    local service = BWOEmergency.services[kind]
    if not service or BWOWeek.Option("EmergencyServices", true) == false then return false end
    local general = BWOGMD.Get().general
    if not general.gameStarted or (general.wa or 0) >= service.untilHour then return false end

    local now = getGameTime():getWorldAgeHours()
    for i = #BWOEmergency.answered, 1, -1 do
        local a = BWOEmergency.answered[i]
        if now - a.at >= BWOEmergency.services[a.kind].cooldown * BWOWeek.Option("EmergencyCooldown", 1) / 60 then
            table.remove(BWOEmergency.answered, i)
        elseif a.kind == kind and BanditUtils.DistTo(a.x, a.y, x, y) < AREA and not (hostile and a.phoned) then
            return false, "busy"
        end
    end
    local answer = {kind = kind, x = x, y = y, at = now, phoned = phoned}
    table.insert(BWOEmergency.answered, answer)
    table.insert(BWOEmergency.calls, {answer = answer, kind = kind, x = x, y = y, hostile = hostile == true, who = who, due = getTimestamp() + service.delay})
    return true
end

-- a free piece of loaded road near the call, out of the players' faces
local function findRoad(x, y, players)
    for try = 1, 8 do
        local spot = BWOUtils.FindVehicleSpawnPoint(x, y, 15 + try * 3, 60)
        if not spot.valid then return nil end
        local sx, sy = math.floor(spot.x), math.floor(spot.y)
        local square = getCell():getGridSquare(sx, sy, 0)
        local free = square ~= nil
        for dx = -3, 3 do
            for dy = -3, 3 do
                local s = free and getCell():getGridSquare(sx + dx, sy + dy, 0)
                if not s or not s:isFree(false) or s:getVehicleContainer() then free = false end
            end
        end
        for i = 1, #players do
            if BanditUtils.DistTo(sx, sy, players[i]:getX(), players[i]:getY()) < 18 then free = false end
        end
        if free then return square end
    end
    return nil
end

-- old service vehicles go away, unless somebody moved them or is close
local function tidyVehicles(players)
    for i = #BWOEmergency.vehicles, 1, -1 do
        local v = BWOEmergency.vehicles[i]
        if BanditUtils.DistTo(v.vehicle:getX(), v.vehicle:getY(), v.x, v.y) > 5 then
            table.remove(BWOEmergency.vehicles, i)
        elseif getGameTime():getWorldAgeHours() - v.at > 3 then
            local near = false
            for j = 1, #players do
                if BanditUtils.DistTo(v.x, v.y, players[j]:getX(), players[j]:getY()) < 60 then near = true end
            end
            if not near then
                v.vehicle:permanentlyRemove()
                table.remove(BWOEmergency.vehicles, i)
            end
        end
    end
end

BWOEmergency.Arrive = function(call)
    local service = BWOEmergency.services[call.kind]
    local players = BWOUtils.GetAllPlayers()
    local player, best = nil, 120
    for i = 1, #players do
        local dist = BanditUtils.DistTo(call.x, call.y, players[i]:getX(), players[i]:getY())
        if dist < best then player, best = players[i], dist end
    end
    if not player then return false end
    tidyVehicles(players)

    local square = findRoad(call.x, call.y, players)
    if not square then return false end
    local x, y = square:getX(), square:getY()

    if #BWOEmergency.vehicles < MAX_VEHICLES then
        local vehicle = addVehicleDebug(service.vehicle, IsoDirections.S, nil, square)
        if vehicle then
            vehicle:repair()
            if vehicle:hasLightbar() then
                vehicle:setLightbarLightsMode(3)
                vehicle:setLightbarSirenMode(0)
            end
            table.insert(BWOEmergency.vehicles, {vehicle = vehicle, x = x, y = y, at = getGameTime():getWorldAgeHours()})
        end
    end

    local cid = BanditUtils.Choice(service.cids)
    BanditServer.Spawner.Clan(player, {cid = cid, size = service.size, program = service.program, occupation = service.occupation,
        hostile = false, hostileP = call.hostile and not call.who, angryName = call.hostile and call.who or nil, x = x + 3, y = y + 3, z = 0})

    for i = 1, #players do
        if BanditUtils.DistTo(x, y, players[i]:getX(), players[i]:getY()) < AREA then
            sendServerCommand(players[i], "BWOEmergency", "Arrive", {cid = cid, desc = service.desc, hostile = call.hostile, x = x, y = y})
        end
    end
    return true
end

-- called by the week server every game minute
local turn = 0
BWOEmergency.Minute = function()
    turn = turn + 1
    local odd = turn % 2
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        local px, py = math.floor(players[i]:getX()), math.floor(players[i]:getY())
        local found = false
        -- every second square, the others a minute later
        for z = 0, 3 do
            if found then break end
            for x = px - 40 + odd, px + 40, 2 do
                if found then break end
                for y = py - 40 + math.floor(turn / 2) % 2, py + 40, 2 do
                    local square = not found and getCell():getGridSquare(x, y, z)
                    if square and square:haveFire() then
                        found = true
                        BWOEmergency.Call("Fireman", x, y, false)
                    end
                end
            end
        end
    end
end

local function onTick(ticks)
    if ticks % 10 ~= 0 then return end
    for i = #BWOEmergency.calls, 1, -1 do
        local call = BWOEmergency.calls[i]
        if getTimestamp() >= call.due then
            table.remove(BWOEmergency.calls, i)
            if not BWOEmergency.Arrive(call) then
                call.tries = (call.tries or 0) + 1
                if call.tries < 4 then
                    call.due = getTimestamp() + 5
                    table.insert(BWOEmergency.calls, call)
                else
                    -- nobody came, so the next call may be answered
                    for k = #BWOEmergency.answered, 1, -1 do if BWOEmergency.answered[k] == call.answer then table.remove(BWOEmergency.answered, k) end end
                end
            end
        end
    end
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOEmergency" or type(args) ~= "table" then return end
    if command == "Crime" then
        local x, y = tonumber(args.x), tonumber(args.y)
        if not x or not y or BanditUtils.DistTo(x, y, player:getX(), player:getY()) > 60 then return end
        if args.witnessed then BWOEmergency.Call(args.law and "SWAT" or "Police", x, y, true, player:getUsername()) end
        if args.minor then return end        -- nobody is hurt
        if not BWOEmergency.Call("Medics", x, y, false) and (BWOGMD.Get().general.wa or 0) >= BWOEmergency.services.Medics.untilHour then
            BWOEmergency.Call("Hazmats", x, y, false)
        end
    elseif command == "Extinguish" then
        local cluster = args.id and GetBanditClusterData(args.id)
        local brain = cluster and cluster[args.id]
        if not brain or not brain.program or brain.program.name ~= "Fireman" then return end
        if not tonumber(args.x) or not tonumber(args.y) or BanditUtils.DistTo(args.x, args.y, player:getX(), player:getY()) > 120 then return end
        for dx = -1, 1 do
            for dy = -1, 1 do
                local square = getCell():getGridSquare(args.x + dx, args.y + dy, args.z)
                if square and square:haveFire() then
                    square:stopFire()
                    square:transmitStopFire()
                end
            end
        end
    end
end

if isServer() then
    Events.OnTick.Add(BWOTime.Wrap("emergency", onTick))
    Events.OnClientCommand.Add(onClientCommand)
end
