-- The A-Life version, server side: makes our people, keeps their brains saved, takes them away again.
if isClient() then return end
require "AABWOLayer"
require "BWOModGear"

local S = BanditServer.Spawner
local FRIENDLY, HOSTILE = "bwo_town", "bwo_enemy"
BWOLayer.ready, BWOLayer.leaving, BWOLayer.known = false, {}, {}

local HAIR = {"0.07,0.06,0.05", "0.18,0.12,0.08", "0.29,0.19,0.12", "0.38,0.25,0.15", "0.48,0.33,0.19", "0.57,0.42,0.25", "0.67,0.52,0.32", "0.76,0.63,0.42",
    "0.84,0.73,0.53", "0.45,0.18,0.09", "0.24,0.15,0.09", "0.12,0.09,0.07", "0.55,0.55,0.55", "0.78,0.78,0.78", "0.34,0.12,0.08", "0.31,0.23,0.16", "0.60,0.25,0.12", "0.50,0.45,0.40", "0.90,0.85,0.70", "0.20,0.20,0.20"}
-- our clothing places -> A-Life's
local PLACE = {TorsoExtraVestBullet = "Vest", TorsoExtraVest = "Vest", TorsoExtra = "Vest", VestTexture = "ModdedA", Shirt = "Top", ShortSleeveShirt = "Top", FullTop = "Top", BeltExtra = "Belt",
    Boilersuit = "FullSuit", Torso1Legs1 = "FullSuit", Dress = "FullSuit", LongDress = "FullSuit", BathRobe = "Jacket", JacketSuit = "Jacket", JacketHat = "Jacket", Jacket_Bulky = "Jacket", Skirt = "Pants", LongSkirt = "Pants",
    ShortPants = "Pants", ShortsShort = "Pants", Legs1 = "Pants", PantsExtra = "ModdedB", MaskEyes = "Mask", FullHat = "Hat", SweaterHat = "Sweater", EarTop = "ModdedC", UnderwearExtra1 = "UnderwearBottom", UnderwearExtra2 = "UnderwearBottom",
    RightEye = "Eyes", LeftEye = "Eyes", ShoulderpadLeft = "LeftShoulder", ShoulderpadRight = "RightShoulder"}

local function hairName(female, n)
    local list, real = getAllHairStyles(female), {}
    for i = 0, list:size() - 1 do
        local id = list:get(i)
        local style = female and getHairStylesInstance():FindFemaleStyle(id) or not female and getHairStylesInstance():FindMaleStyle(id)
        if style and not style:isNoChoose() then table.insert(real, id) end
    end
    return real[n] or real[1] or ""
end
local function beardName(n)
    local list = getAllBeardStyles()
    return n > 1 and n <= list:size() and list:get(n - 1) or ""
end
local function exists(name) return name ~= nil and getScriptManager():FindItem(name) ~= nil end
local function rgb(n) local c = BanditUtils.dec2rgb(n); return string.format("%.3f,%.3f,%.3f", c.r, c.g, c.b) end

local function profileFrom(n, person)
    local Q, g = ProjectALife.CustomProfiles, person.general
    local p = Q.blank("bwo_p" .. n)
    p.general.name, p.general.faction, p.general.female = string.gsub(g.name or "Person", "_", " "), FRIENDLY, g.female == true
    p.general.skin = math.max(0, math.min(4, (g.skin or 1) - 1))
    p.general.hairStyle, p.general.hairColor = hairName(g.female == true, g.hairType or 1), HAIR[g.hairColor or 1] or HAIR[1]
    if not g.female then p.general.beardStyle, p.general.beardColor = beardName(g.beardType or 1), HAIR[g.hairColor or 1] or HAIR[1] end
    local wear, tints = p.outfitSets.A, p.outfitTints.A
    for slot in pairs(wear) do wear[slot] = "none" end
    for slot, item in pairs(person.clothing or {}) do
        local place = PLACE[slot] or slot
        if exists(item) and (wear[place] == nil or wear[place] == "none") then
            wear[place] = item
            if person.tint and person.tint[slot] then tints[place] = rgb(person.tint[slot]) end
        end
    end
    if person.bag and exists(person.bag.name) then wear.Back = person.bag.name end
    local w = person.weapons or {}
    p.weapons = {primary = exists(w.primary) and w.primary or "none", secondary = exists(w.secondary) and w.secondary or "none", melee = exists(w.melee) and w.melee or "none"}
    -- A-Life counts in magazines and gives none for a pistol by itself
    p.general.primaryMagazines, p.general.secondaryMagazines = p.weapons.primary ~= "none" and 3 or 0, p.weapons.secondary ~= "none" and 3 or 0
    p.ammo = {primary = p.weapons.primary ~= "none" and 60 or 0, secondary = p.weapons.secondary ~= "none" and 30 or 0}
    return p
end

local function faction(id, name, relation)
    local F = ProjectALife.CustomFactions
    local f = F.blank(id)
    f.general.name = name
    f.relations.player, f.relations.unknown = relation, relation
    f.spawn.peaceable, f.spawn.natural = relation == "friendly", false
    return f
end

-- civilians carry nothing, so there is a second, unarmed copy of everybody who has a weapon
function BWOLayer.Setup()
    local L, t0 = ProjectALife, getTimestampMs()
    local ok1, why1 = L.CustomFactionAuthority.replace(L.CustomFactions.serializeFactions({faction(FRIENDLY, "Townspeople", "friendly"), faction(HOSTILE, "Bandits", "hostile")}))
    local all = {}
    for n, one in pairs(BWOPeopleData.people) do
        local person = BWOModGear.Dress(one, n)
        local p = profileFrom(n, person)
        local q = profileFrom(n, person)
        q.id = q.id .. "u"; q.weapons = {primary = "none", secondary = "none", melee = "none"}; q.ammo = {primary = 0, secondary = 0}; q.general.primaryMagazines, q.general.secondaryMagazines = 0, 0
        table.insert(all, p); table.insert(all, q)
    end
    local text = L.CustomProfiles.serializeProfiles(all)
    local ok2, why2 = L.CustomProfileAuthority.replace(text)
    BWOLayer.ready = ok1 == true and ok2 == true
    print("[BWO] A-Life people: factions " .. tostring(ok1) .. " " .. tostring(why1 or "") .. ", " .. #all .. " characters " .. tostring(ok2) .. " " .. tostring(why2 or "") .. ", " .. math.floor(#text / 1024) .. " KB, " .. (getTimestampMs() - t0) .. " ms")
end

local ARMED = {Police = true, RiotPolice = true, Bandit = true, BanditSimple = true, ArmyGuard = true, Patrol = true, Survivor = true, StayPut = true, Active = true, Companion = true, Shahid = true}

local function newId()
    local store = ModData.getOrCreate("BWOLayer")
    store.last = (store.last or 1000) + 1
    return store.last
end

-- A-Life gives nobody a body within about 43 tiles of a player, unless somebody asked for them right there.
-- natural = true keeps that rule, for people who would otherwise appear in plain sight.
-- A-Life saves its whole list of people for each new one. Here the save waits for the next round of A-Life or ours,
-- so that a whole group costs one save.
local savedAt = 0
local function saveLater(what)
    local R = ProjectALife.ActorRegistry
    local held, free = R.held, R.freeWrites
    R.hold(0)
    local ok, actor, why = pcall(R.create, what)
    R.held, R.freeWrites = held, free
    if not ok then return nil, actor end
    return actor, why
end
local function saveNow()
    local R = ProjectALife.ActorRegistry
    if not R or R.owed ~= true or R.held == true or getTimestampMs() - savedAt < 1000 then return end
    savedAt = getTimestampMs()
    if not R.release() then print("[BWO][WARN] A-Life could not save its people, trying again") end
end
if not isClient() then Events.OnTick.Add(BWOTime.Wrap("save", saveNow)) end

-- Everything else that A-Life saves (a body given, a body taken away, up to ten times a second) waits as well: the
-- list goes to the world's data every two seconds, and always at the end of A-Life's own save, also when the server stops.
local WRITE_MS = 2000
local function slowWrites()
    local R, runtime = ProjectALife.ActorRegistry, ProjectALife.Runtime
    local write = R.adapters.persist
    if type(write) ~= "function" then return end
    -- A-Life keeps 3 groups by default, and each follower counts as one
    local plain = write
    write = BWOTime.Wrap("savewrite", function(snapshot, owned)
        local P = ProjectALife.Persistence
        if P and (P.squadCap or 0) < 100 then P.squadCap = 100 end
        return plain(snapshot, owned)
    end)
    local wroteAt, waiting = 0, false
    local function writeNow()
        wroteAt = getTimestampMs()
        waiting = write(R.persistSnapshot(), true) ~= true
        return not waiting
    end
    R.adapters.persist = function(snapshot, owned)
        if getTimestampMs() - wroteAt < WRITE_MS then waiting = true; return true end
        wroteAt, waiting = getTimestampMs(), false
        return write(snapshot, owned)
    end
    for _, name in ipairs({"save", "flush"}) do
        local before = runtime and runtime[name]
        if type(before) == "function" then
            runtime[name] = function(...)
                local a, b, c = before(...)
                if waiting then pcall(writeNow) end    -- last of all, so nothing that happened in there is missing
                return a, b, c
            end
        end
    end
    Events.OnTick.Add(function()
        if waiting and getTimestampMs() - wroteAt >= WRITE_MS then
            local ok, err = pcall(writeNow)
            if not ok then print("[BWO][ERR] saving the people: " .. tostring(err)) end
        end
    end)
end

local function create(id, brain, x, y, z, natural)
    local armed = brain.hostile or ARMED[brain.program.name]
    local uid, pos = "bwo:" .. id, {x = math.floor(x) + 0.5, y = math.floor(y) + 0.5, z = math.floor(z or 0)}
    local actor, why = saveLater({uid = uid, operationId = uid, fingerprint = uid, profileId = "bwo_p" .. brain.n .. (armed and "" or "u"),
        factionId = brain.hostile and HOSTILE or FRIENDLY, worldPosition = pos, memory = {home = pos, spawnOrigin = pos, explicitSpawn = not natural or nil, moduleOverrides = {bwo = "on", bwo_down = "on"}}})
    if not actor then print("[BWO][ERR] person not made: " .. tostring(why)); return false end
    return true
end

-- everybody gets a tile of their own, also next to people of another group who came a moment ago
local taken = {}
local function ownTile(x, y, z)
    local now, cell = getTimestamp(), getCell()
    local function key(a, b) return math.floor(a) .. ":" .. math.floor(b) .. ":" .. z end
    local from = cell:getGridSquare(math.floor(x), math.floor(y), z)
    local nx, ny = x, y
    for try = 1, 90 do
        local at = taken[key(nx, ny)]
        local free = not at or now - at > 10
        if free and try > 1 and from then
            local square = cell:getGridSquare(math.floor(nx), math.floor(ny), z)
            free = square ~= nil and square:isFree(false) and (square:getRoom() == from:getRoom()
                or try > 30 and from:getBuilding() ~= nil and square:getBuilding() == from:getBuilding())
        end
        if free then taken[key(nx, ny)] = now; return nx, ny end
        local reach = 2 + math.floor(try / 12)         -- a full room: look further and further away
        nx, ny = x + ZombRand(-reach, reach + 1), y + ZombRand(-reach, reach + 1)
    end
    return x, y
end
Events.EveryTenMinutes.Add(function()
    local now = getTimestamp()
    for k, at in pairs(taken) do if now - at > 10 then taken[k] = nil end end
end)

-- same arguments as before: cid, program, hostile, x, y, z, size and anything else the brain should know
S.Clan = function(player, args)
    if not BWOLayer.ready then return end
    local options = BWOLayer.ClanPeople(args.cid)
    if not options then print("[BWO][WARN] nobody in group " .. tostring(args.cid)); return end
    local touched, last, angry = {}, nil, {}
    local points = args.spawnPoints
    if not (args.x and args.y) and not (points and points[1]) then return end
    for i = 1, math.max(1, math.floor(args.size or 1)) do
        local at = points and points[1] and points[(i - 1) % #points + 1] or args
        local n = BanditUtils.Choice(options)
        local g, id = BWOPeopleData.people[n].general, newId()
        local brain = {id = id, n = n, cid = args.cid, clan = args.cid, bid = g.bid, female = g.female == true, fullname = BanditNames.GenerateName(g.female == true),
            born = getGameTime():getWorldAgeHours(), bornCoords = {x = at.x, y = at.y, z = at.z or 0}, health = 1, infection = 0,
            hostile = args.hostile == true, hostileP = args.hostileP == true, program = {name = args.program or "Civilian", stage = "Prepare"},
            occupation = args.occupation, loyal = args.loyal == true, permanent = args.permanent, voice = args.voice or 1 + ZombRand(3), key = args.key, crawler = args.crawler,
            rnd = {ZombRand(2), ZombRand(10), ZombRand(100), ZombRand(1000), ZombRand(10000)}, weapons = {}, clothing = {}, tint = {}, tasks = {},
            personality = {alcoholic = ZombRand(50) == 0, smoker = ZombRand(4) == 0, compulsiveCleaner = ZombRand(90) == 0, comicsCollector = ZombRand(80) == 0,
                gameCollector = ZombRand(220) == 0, hottieCollector = ZombRand(100) == 0, toyCollector = ZombRand(220) == 0, videoCollector = ZombRand(220) == 0, underwearCollector = ZombRand(150) == 0}}
        local x, y = at.x, at.y
        x, y = ownTile(x, y, math.floor(at.z or 0))
        brain.bornCoords.x, brain.bornCoords.y = x, y        -- after a restart they start here again, each on their own tile
        if create(id, brain, x, y, at.z, args.natural) then
            GetBanditClusterData(id)[id] = brain
            BWOLayer.known[id] = true
            -- a partner or a crew belongs to the player they came for
            if brain.program.name == "Companion" and not brain.hostile and not brain.hostileP and player and instanceof(player, "IsoPlayer") then
                brain.master, brain.masterName, brain.joined = BanditUtils.GetCharacterID(player), player:getUsername(), getTimestamp()
                brain.led, brain.apart = true, true        -- tried again every minute until they have joined
                BWOFollowers.Changed(id, player, true)
            end
            touched[GetBanditCluster(id)] = true; last = id
            if args.angryName then table.insert(angry, id) end
        end
    end
    for _, id in ipairs(angry) do
        for _, p in ipairs(BWOUtils.GetAllPlayers()) do if p:getUsername() == args.angryName then BWOAnger.Set(id, p, 240) end end
    end
    for c in pairs(touched) do ModData.transmit("BWOPeople" .. c) end
    return last
end

-- somebody who was away comes back with everything the brain remembers
S.Restore = function(player, brain)
    if not BWOLayer.ready or not brain or not brain.n then return end
    local at = brain.bornCoords or brain.lastSeen
    local id = newId()
    brain.id, brain.tasks = id, {}
    -- the anger of last time is over
    if brain.angryAt then brain.hostileP, brain.angryAt = brain.foe == true, false end
    if not create(id, brain, at.x, at.y, at.z) then return end
    GetBanditClusterData(id)[id] = brain; BWOLayer.known[id] = true
    ModData.transmit("BWOPeople" .. GetBanditCluster(id))
    return id
end

-- a brain that was taken out means the person has to go
function BWOLayer.Reconcile(c)
    for id in pairs(BWOLayer.known) do
        if GetBanditCluster(id) == c and not BanditClusters[c][id] then BWOLayer.known[id] = nil; BWOLayer.leaving[id] = true end
    end
end
local function sendAway()
    local R = ProjectALife.ActorRegistry
    local held, free = R.held, R.freeWrites
    R.hold(0)                -- one save for everybody who leaves
    for id in pairs(BWOLayer.leaving) do
        local ok, gone = pcall(ProjectALife.SpawnService.retire, "bwo:" .. id, "bwo_left")
        if ok and gone then BWOLayer.leaving[id] = nil end
    end
    R.held, R.freeWrites = held, free
end

-- everybody we have, with a body or still on the way
function BWOLayer.People()
    local out = {}
    for c = 0, BanditClusterCount - 1 do
        for id, brain in pairs(BanditClusters[c]) do
            local zombie, at = BanditZombie.Cache[id], nil
            if zombie then at = {x = zombie:getX(), y = zombie:getY(), z = zombie:getZ()}
            else
                local actor = ProjectALife.ActorRegistry.peek("bwo:" .. id)
                at = actor and actor.worldPosition
            end
            if at then table.insert(out, {id = id, brain = brain, zombie = zombie, cid = brain.cid, x = at.x, y = at.y, z = math.floor(at.z)}) end
        end
    end
    return out
end
function BWOLayer.Remove(id)
    local c = GetBanditCluster(id)
    -- whoever got medicine from a player stays in the world
    if BanditClusters[c][id] and not BanditClusters[c][id].cured then BanditClusters[c][id] = nil; TransmitBanditClusterExpicit(c) end
end

local ALLOWED = {program = true, hostileP = true, stationary = true, saidUntil = true, permaInv = true, hunger = true, master = true, masterName = true, joined = true, home = true, calmProgram = true, calmAt = true}
function BWOLayer.Part(part, from)
    local id = tonumber(part.id)
    local brain = id and GetBanditClusterData(id)[id]
    if not brain then return end
    local out = {id = id}
    if from then
        local name = from:getUsername()
        if brain.masterName and brain.masterName ~= name then return end
        if part.masterName and part.masterName ~= name then return end
        if part.masterName and not brain.masterName then
            local zombie = BanditZombie.Cache[id]
            if brain.hostile or brain.hostileP or not zombie or BanditUtils.DistTo(zombie:getX(), zombie:getY(), from:getX(), from:getY()) > 20 then return end
        end
        -- anger is always with one player: the one named here, or whoever sent this
        if part.hostileP ~= nil then
            local on, at = part.hostileP == true, part.at == nil and from or nil
            for _, p in ipairs(BWOUtils.GetAllPlayers()) do
                if part.at == p:getOnlineID() and BanditUtils.DistTo(p:getX(), p:getY(), from:getX(), from:getY()) < 120 then at = p end
            end
            part.hostileP = nil
            if type(part.program) == "table" and ZombiePrograms[part.program.name] then brain.program = part.program end
            if on then if at then BWOAnger.Set(id, at) end elseif BWOAnger.list[id] then BWOAnger.Calm(id) else part.hostileP = false end
        end
    end
    local follow = part.masterName ~= nil
    for k, v in pairs(part) do
        if (ALLOWED[k] or not from and k == "angryAt") and (k ~= "program" or type(v) == "table" and ZombiePrograms[v.name]) then brain[k] = v; out[k] = v end
    end
    sendServerCommand("BWOLayer", "Part", out)
    if follow and (brain.masterName or BWOFollowers.Entry(id)) then BWOFollowers.Changed(id, from) end
end

function BWOLayer.DoWorld(what, a)
    local square = a.x and getCell():getGridSquare(a.x, a.y, a.z or 0)
    if not square then return end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if what == "Light" and instanceof(o, "IsoLightSwitch") then o:setActive(a.active == true)
        elseif what == "Stove" and instanceof(o, "IsoStove") then
            if o:Activated() ~= (a.active == true) then o:Toggle(); o:sendObjectChange("isActivated") end
        elseif what == "Take" and type(a.itemType) == "string" then
            local container = o:getContainer()
            local item = container and container:getFirstType(a.itemType)
            if item then
                container:Remove(item)
                sendRemoveItemFromContainer(container, item)
                return
            end
        end
    end
end

Events.OnClientCommand.Add(function(module, command, player, args)
    if module == "Commands" and command == "CloseDoor" and type(args) == "table" and tonumber(args.x) and tonumber(args.y) then
        local square = BanditUtils.DistTo(player:getX(), player:getY(), args.x, args.y) < 120 and getCell():getGridSquare(args.x, args.y, args.z or 0)
        local objects = square and square:getObjects()
        for i = 0, objects and objects:size() - 1 or -1 do
            local o = objects:get(i)
            if instanceof(o, "IsoDoor") and o:IsOpen() then o:ToggleDoor(player) end
        end
        return
    end
    if module ~= "BWOLayer" or type(args) ~= "table" then return end
    if command == "Part" then BWOLayer.Part(args, player)
    elseif command == "Light" or command == "Stove" or command == "Take" then
        if tonumber(args.x) and tonumber(args.y) and BanditUtils.DistTo(player:getX(), player:getY(), args.x, args.y) < 120 then BWOLayer.DoWorld(command, args) end
    elseif command == "Stats" then BWOCrowd.Report(player:getUsername(), args.fps, args.cap); print("[BWO] player's game: " .. tostring(args.text)) end
end)

local REFILLED = {Walker = true, Runner = true, Postal = true, Janitor = true, Gardener = true, Vandal = true, Inhabitant = true, Survivor = true}
-- who is made again after a restart; followers are kept by A-Life itself
local function comesBack(brain)
    local name = brain.program and brain.program.name
    -- somebody who was angry goes back to what they did before
    if brain.calmProgram and not brain.foe and (name == "Bandit" or name == "Active") then
        name = brain.calmProgram
        brain.program = {name = name, stage = "Prepare"}
    end
    if not name or brain.master or (brain.infection or 0) >= 100 then return false end        -- 100: already turning
    if brain.cured or brain.permanent then return true end
    local hours = BWOWeekServer.lifetime[name]
    if hours and brain.born and getGameTime():getWorldAgeHours() - brain.born > hours then return false end
    return not REFILLED[name]
end
local tick, tries = 0, 0
Events.OnTick.Add(function()
    tick = tick + 1
    if not BWOLayer.ready then
        if tick > 20 and tick % 50 == 0 and tries < 3 then
            tries = tries + 1
            local ok, err = pcall(BWOLayer.Setup)
            if not ok then print("[BWO][ERR] people setup: " .. tostring(err)) end
            if BWOLayer.ready then
                -- after a restart: people without a brain leave, brains without a person are dropped
                slowWrites()
                local R = ProjectALife.ActorRegistry
                -- A-Life only keeps people of a group in a save. Residents and guards are placed a single time, so they
                -- are made again where they started; the streets and shops fill up by themselves.
                local again, alone = {}, 0
                for c = 0, BanditClusterCount - 1 do
                    for id, brain in pairs(BanditClusters[c]) do
                        if R.peek("bwo:" .. id) then BWOLayer.known[id] = true
                        else
                            if brain.master then alone = alone + 1 end
                            if not (brain.permanent and brain.master) then
                                BanditClusters[c][id] = nil
                                if comesBack(brain) then table.insert(again, brain) end
                            end
                        end
                    end
                end
                local back = 0
                for _, brain in ipairs(again) do
                    local fine, id = pcall(S.Restore, nil, brain)
                    if fine and id then back = back + 1 elseif not fine then print("[BWO][ERR] person not made again: " .. tostring(id)) end
                end
                if #again + alone > 0 then print("[BWO] people made again after the restart: " .. back .. " of " .. #again .. ", followers A-Life did not keep: " .. alone) end
                for _, actor in ipairs(R.list()) do
                    local id = BWOLayer.IdOfUid(actor.uid)
                    if id and not BWOLayer.known[id] then BWOLayer.leaving[id] = true end
                end
            end
        end
        return
    end
    if tick % 10 == 0 then sendAway() end
end)

if Events.ProjectALife_NpcDied then
    Events.ProjectALife_NpcDied.Add(function(body, uid)
        local id = BWOLayer.IdOfUid(uid)
        if id then BWOLayer.known[id] = nil; local c = GetBanditCluster(id); BWOAnger.gone[id] = {brain = BanditClusters[c][id], at = getTimestamp(), x = body and body:getX(), y = body and body:getY()}; BanditClusters[c][id] = nil; ModData.transmit("BWOPeople" .. c) end
    end)
end
