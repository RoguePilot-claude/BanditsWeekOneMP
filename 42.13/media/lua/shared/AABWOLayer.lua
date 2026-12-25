require "AABWOTime"
-- The A-Life version: our own small layer under the names our programs already call (Bandit, BanditUtils, ...).
-- People are Project A-Life actors; what we know about them (the "brain") lives here, in our own mod data.
require "BWOPeopleData"
require "BWOAnimNames"

BWOLayer = BWOLayer or {parts = {}}
Bandit, BanditUtils, BanditBrain, BanditZombie = Bandit or {}, BanditUtils or {}, BanditBrain or {}, BanditZombie or {}
BanditCompatibility, BanditCustom, BanditPlayer = BanditCompatibility or {}, BanditCustom or {}, BanditPlayer or {}
BanditPrograms, BanditWeapons, BanditNames = BanditPrograms or {}, BanditWeapons or {}, BanditNames or {}
BanditPlayerBase, BanditEventMarkerHandler, BanditProjectile = BanditPlayerBase or {}, BanditEventMarkerHandler or {}, BanditProjectile or {}
BanditServer = BanditServer or {Spawner = {}, Commands = {}}
ZombiePrograms, ZombieActions = ZombiePrograms or {}, ZombieActions or {}
Bandit.SoundTab = Bandit.SoundTab or {}
SandboxVars = SandboxVars or {}
SandboxVars.Bandits = SandboxVars.Bandits or {General_ArrivalIcon = true, General_RunAway = true}

-- ---------- the brains, in 32 groups like before ----------
BanditClusterCount = 32
BanditClusters = BanditClusters or {}
for c = 0, BanditClusterCount - 1 do BanditClusters[c] = BanditClusters[c] or {} end
local misc = {Queue = {}}
local LOCAL = {tasks = true, stationary = true, lying = true, held = true, stuck = true, saidUntil = true}      -- belongs to the machine that runs the person

function GetBanditCluster(id) return math.abs(math.floor(id or 0)) % BanditClusterCount end
function GetBanditClusterData(id) return BanditClusters[GetBanditCluster(id)] end
function GetBanditModData() return misc end
function TransmitBanditModData() end

local function key(c) return "BWOPeople" .. c end

if isServer() then
    -- once at start: what was saved
    Events.OnInitGlobalModData.Add(function()
        for c = 0, BanditClusterCount - 1 do
            BanditClusters[c] = ModData.getOrCreate(key(c))
        end
    end)
end

function TransmitBanditClusterExpicit(c)
    if not isServer() then return end
    if BWOLayer.Reconcile then BWOLayer.Reconcile(c) end
    ModData.transmit(key(c))
end
function TransmitBanditCluster(id) TransmitBanditClusterExpicit(GetBanditCluster(id)) end

function BWOLayer.Merge(c, data)
    local old, new = BanditClusters[c] or {}, {}
    for id, brain in pairs(data) do
        id = tonumber(id) or id
        local before = old[id]
        if before then
            for k in pairs(LOCAL) do brain[k] = before[k] end
            -- the programs change by themselves on the player's side; only a new one from the server counts
            if before.program and brain.program and before.sentProgram == brain.program.name then
                brain.sentProgram, brain.program = brain.program.name, before.program
            end
        end
        brain.sentProgram = brain.sentProgram or brain.program and brain.program.name
        brain.tasks = brain.tasks or {}
        new[id] = brain
    end
    BanditClusters[c] = new
end

if isClient() then
    Events.OnReceiveGlobalModData.Add(function(name, data)
        local c = type(name) == "string" and tonumber(string.match(name, "^BWOPeople(%d+)$"))
        if c and type(data) == "table" then BWOLayer.Merge(c, data) end
    end)
    Events.OnGameStart.Add(function()
        for c = 0, BanditClusterCount - 1 do ModData.request(key(c)) end
    end)
end

-- ---------- who is who ----------
function BWOLayer.UidOf(zombie)
    if not zombie or not instanceof(zombie, "IsoZombie") then return nil end
    local data = zombie:getModData()
    if data.ProjectALifeUID then return data.ProjectALifeUID end
    local x = ProjectALife and ProjectALife.Executor
    return x and x.byShell and x.byShell[zombie] or nil
end
function BWOLayer.IdOfUid(uid) return type(uid) == "string" and tonumber(string.match(uid, "^bwo:(%d+)$")) or nil end

-- our people have their own number; any other body gets a number that can never be one of ours
function BanditUtils.GetCharacterID(chr)
    if not chr then return 0 end
    if instanceof(chr, "IsoPlayer") then return isClient() and chr:getOnlineID() or chr:getOnlineID() end
    return BWOLayer.IdOfUid(BWOLayer.UidOf(chr)) or -(1000 + (chr:getOnlineID() or 0))
end
BanditUtils.GetZombieID = BanditUtils.GetCharacterID

function BanditBrain.Get(zombie)
    local id = BWOLayer.IdOfUid(BWOLayer.UidOf(zombie))
    return id and GetBanditClusterData(id)[id] or nil
end
function BanditBrain.HasTaskType(brain, action)
    for _, task in ipairs(brain and brain.tasks or {}) do if task.action == action then return true end end
    return false
end

-- does this machine move this person?
function BanditUtils.IsController(zombie)
    local x = ProjectALife and ProjectALife.Executor
    if not x or not x.authorityFor then return false end
    return x.authorityFor(zombie) == true
end

-- ---------- small helpers ----------
function BanditUtils.DistTo(x1, y1, x2, y2) local dx, dy = x1 - x2, y1 - y2; return math.sqrt(dx * dx + dy * dy) end
function BanditUtils.DistToManhattan(x1, y1, x2, y2) return math.abs(x1 - x2) + math.abs(y1 - y2) end
function BanditUtils.Choice(list) if not list or #list == 0 then return nil end; return list[ZombRand(#list) + 1] end
function BanditUtils.Lerp(v, a, b, c, d) return c + (v - a) * (d - c) / (b - a) end
function BanditUtils.rgb2dec(r, g, b) return math.floor(r * 255 + 0.5) * 65536 + math.floor(g * 255 + 0.5) * 256 + math.floor(b * 255 + 0.5) end
function BanditUtils.dec2rgb(n)
    n = math.floor(tonumber(n) or 0)
    return {r = math.floor(n / 65536) % 256 / 255, g = math.floor(n / 256) % 256 / 255, b = n % 256 / 255}
end
function BanditUtils.HasAccessSquare(square)
    return square ~= nil and (square:isFree(false) or AdjacentFreeTileFinder.Find(square, getPlayer() or getCell():getFakeZombieForHit()) ~= nil)
end
function BanditUtils.GetAccessSquare(square, zombie)
    if square:isFree(false) then return square end
    return AdjacentFreeTileFinder.Find(square, zombie)
end
function BanditUtils.GetIsoObject(x, y, z, name)
    local square = getCell():getGridSquare(x, y, z)
    if not square then return nil end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        local sprite = object:getSprite()
        local props = sprite and sprite:getProperties()
        if object:getObjectName() == name or object:getName() == name or (props and props:has("CustomName") and props:get("CustomName") == name) then return object end
    end
    return nil
end

function BanditUtils.GetMoveTask(_, x, y, z, walkType, dist, closeSlow)
    return {action = "Move", x = math.floor(x), y = math.floor(y), z = math.floor(z or 0), walkType = walkType or "Walk", dist = dist}
end
function BanditUtils.GetMoveTaskTarget(_, x, y, z, id, isPlayer, walkType, dist)
    if (dist or 0) < 3 then return {action = "Time", anim = "ShiftWeight", time = 50} end
    return BanditUtils.GetMoveTask(0, x, y, z, walkType, dist)
end

-- players on this machine's list
-- a Java list, as our older code expects it
function BanditPlayer.GetPlayers()
    local out = ArrayList.new()
    for _, p in ipairs(BWOLayer.Players()) do out:add(p) end
    return out
end
function BWOLayer.Players()
    local out, list = {}, getOnlinePlayers()
    if list and list:size() > 0 then
        for i = 0, list:size() - 1 do table.insert(out, list:get(i)) end
    elseif not isServer() and getPlayer() then out[1] = getPlayer() end
    return out
end
function BanditPlayer.IsGhost(player) return player:isGhostMode() or player:isInvisible() end
function BanditPlayerBase.GetBase() return nil end

-- ---------- everybody near, refreshed twice a second ----------
BanditZombie.Cache, BanditZombie.CacheLight, BanditZombie.CacheLightB, BanditZombie.CacheLightZ = {}, {}, {}, {}
-- one person with two bodies, or two people who stay on the same tile: say so in the log
local toldTwice, together = {}, {}
local function twice(what, key, a, b)
    local now = getTimestampMs()
    if now - (toldTwice[key] or 0) < 10000 then return end
    toldTwice[key] = now
    local text = ""
    for _, z in ipairs({a, b}) do
        local data = z:getModData()
        text = text .. " | " .. tostring(BWOLayer.UidOf(z)) .. " online " .. tostring(z:getOnlineID()) .. " generation " .. tostring(data.ProjectALifeGeneration)
            .. (z:isFemale() and " female" or " male") .. " character " .. tostring((BanditBrain.Get(z) or {}).n)
            .. " at " .. math.floor(z:getX() * 10) / 10 .. "," .. math.floor(z:getY() * 10) / 10 .. "," .. math.floor(z:getZ()) .. " moved here " .. tostring(BanditUtils.IsController(z))
    end
    print("[BWO][TWICE] " .. what .. text)
end

function BWOLayer.Scan()
    local all, light, ours, zeds = {}, {}, {}, {}
    local tiles, still = {}, {}
    local list = getCell() and getCell():getZombieList()
    for i = 0, list and list:size() - 1 or -1 do
        local z = list:get(i)
        if z:isAlive() then
            local id = BanditUtils.GetCharacterID(z)
            local brain = id > 0 and GetBanditClusterData(id)[id] or nil
            local one = {id = id, x = z:getX(), y = z:getY(), z = z:getZ(), brain = brain}
            if id > 0 and all[id] then twice("one person, two bodies", id, all[id], z) end
            if brain and not all[id] then
                local tile = math.floor(one.x) .. ":" .. math.floor(one.y) .. ":" .. math.floor(one.z)
                local other = tiles[tile]
                if other then
                    local pair = other .. "+" .. id
                    still[pair] = (together[pair] or 0) + 1
                    if still[pair] >= 6 then twice("two people on one tile for 3 seconds", pair, all[other], z) end
                else tiles[tile] = id end
            end
            all[id], light[id] = z, one
            if brain then ours[id] = one elseif not z:getModData().ProjectALifeOwned then zeds[id] = one end
        end
    end
    BanditZombie.Cache, BanditZombie.CacheLight, BanditZombie.CacheLightB, BanditZombie.CacheLightZ = all, light, ours, zeds
    together = still
end
function BanditZombie.GetInstanceById(id) return BanditZombie.Cache[id] end
function BanditZombie.GetAll() return BanditZombie.CacheLight end
function BanditZombie.GetAllB() return BanditZombie.CacheLightB end
local lastScan = 0
Events.OnTick.Add(BWOTime.Wrap("layer", function()
    local now = getTimestampMs()
    if now - lastScan > 500 then lastScan = now; BWOLayer.Scan() end
end))

local function nearest(zombie, list, test)
    local best = {dist = math.huge}
    local x, y, z = zombie:getX(), zombie:getY(), zombie:getZ()
    for id, o in pairs(list) do
        if math.abs(o.z - z) < 1 and (not test or test(o)) then
            local d = BanditUtils.DistTo(x, y, o.x, o.y)
            if d < best.dist then best = {id = id, x = o.x, y = o.y, z = o.z, dist = d} end
        end
    end
    return best
end
function BanditUtils.GetClosestZombieLocation(zombie) return nearest(zombie, BanditZombie.CacheLightZ) end
function BanditUtils.GetClosestPlayerLocation(zombie)
    local list = {}
    for _, p in ipairs(BWOLayer.Players()) do
        if p:isAlive() and not BanditPlayer.IsGhost(p) then list[p:getOnlineID()] = {x = p:getX(), y = p:getY(), z = p:getZ()} end
    end
    return nearest(zombie, list)
end
-- fighting is done by A-Life itself, before our programs are asked; this is only for finding the
-- player somebody is angry with
function BanditUtils.GetTarget(zombie, config)
    local brain = BanditBrain.Get(zombie)
    if not brain or not brain.angryAt then return {}, nil end
    for _, p in ipairs(BWOLayer.Players()) do
        if p:getOnlineID() == brain.angryAt and p:isAlive() then
            local dist = BanditUtils.DistTo(zombie:getX(), zombie:getY(), p:getX(), p:getY())
            if dist < math.max(40, config and config.hearDist or 0) then return {id = brain.angryAt, player = true, x = p:getX(), y = p:getY(), z = p:getZ(), dist = dist}, p end
        end
    end
    return {}, nil
end
function Bandit.GetCombatWalktype() return "Run" end

-- ---------- items ----------
local INSTEAD = {["Bandits.Book"] = "Base.Book", ["Bandits.Cigarette"] = "Base.CigaretteSingle", ["Bandits.WateringCan"] = "Base.WateredCan", ["Bandits.BeerBottle"] = "Base.BeerBottle", ["Bandits.Extinguisher"] = "Base.Extinguisher"}
function BanditCompatibility.GetLegacyItem(name) return INSTEAD[name] or name end
function BanditCompatibility.InstanceItem(name)
    name = BanditCompatibility.GetLegacyItem(name)
    if not name or not getScriptManager():FindItem(name) then return nil end
    return instanceItem(name)
end
-- 0 to 1; a healthy person has about 3 in A-Life, not 1
function BWOLayer.HealthShare(zombie)
    local S = ProjectALife.ShellSimulation
    local full = S.maximumFor(zombie)
    return full > 0 and S.trueHealth(zombie) / full or 1
end
function BanditCompatibility.GetGuardpostKey() return -1 end
function BanditCompatibility.GetClickedSquare()
    local z = getPlayer() and getPlayer():getZ() or 0
    local x, y = ISCoordConversion.ToWorld(getMouseXScaled(), getMouseYScaled(), z)
    return getCell():getGridSquare(math.floor(x), math.floor(y), z)
end
function BanditCompatibility.GetBodyLocationsOrdered()
    local out, group = {}, BodyLocations.getGroup("Human")
    for i = 0, group:size() - 1 do out[i + 1] = tostring(group:getLocationByIndex(i):getId()) end
    return out
end
-- one zombie; the game wants the number of zombies after the place
function BanditCompatibility.AddZombiesInOutfit(x, y, z, ...) return addZombiesInOutfit(math.floor(x), math.floor(y), math.floor(z), 1, ...) end
function BanditWeapons.Make(name, magazines)
    local item = BanditCompatibility.InstanceItem(name)
    if not item then return {name = name, bulletsLeft = 0, magCount = 0} end
    local size = item.getMaxAmmo and item:getMaxAmmo() or 0
    return {name = name, bulletsLeft = size, magSize = size, magCount = magazines or 0, magName = item.getMagazineType and item:getMagazineType() or nil, racked = true}
end
-- Gunz of Marz wraps Make() to turn every ordinary gun into one of its own; what our people carry is decided by BWOModGear
BWOLayer.MakeGun = BanditWeapons.Make
function BanditUtils.ModifyWeapon(item) return item end

-- ---------- our characters ----------
function BanditCustom.ClanGet(cid) return BWOPeopleData.clans[cid] end
function BanditCustom.ClanGetAll() return BWOPeopleData.clans end
local byClan
function BWOLayer.ClanPeople(cid)
    if not byClan then
        byClan = {}
        for n, person in pairs(BWOPeopleData.people) do
            local c = person.general.cid
            byClan[c] = byClan[c] or {}; table.insert(byClan[c], n)
        end
    end
    if not byClan[cid] then
        -- these groups had their people in another mod; others of ours play them
        for name, other in pairs({ArmyDesert = "ArmyGreen", Officer = "ArmyGreen", Robbers = "CriminalBlack", Redneck = "KentuckianFinest", Baseball = "Polish",
            Hikers = "Survivor", Heretics = "Mental", Trash = "Janitor", Butcher = "Kitchen", Militia = "Veteran"}) do
            if Bandit.clanMap[name] == cid then return byClan[Bandit.clanMap[other]] end
        end
    end
    return byClan[cid]
end
function BanditCustom.GetFromClan(cid)
    local out = {}
    for _, n in ipairs(BWOLayer.ClanPeople(cid) or {}) do local p = BWOPeopleData.people[n]; out[p.general.bid] = p end
    return out
end
function BanditNames.GenerateName(female)
    local desc = SurvivorFactory.CreateSurvivor(nil, female == true)
    return desc:getForename() .. " " .. desc:getSurname()
end

-- ---------- what programs do with a person ----------
function Bandit.GetTask(z) local b = BanditBrain.Get(z); return b and b.tasks and b.tasks[1] end
function Bandit.AddTask(z, task) local b = BanditBrain.Get(z); if b then b.tasks = b.tasks or {}; table.insert(b.tasks, task) end end
function Bandit.UpdateTask(z, task) local b = BanditBrain.Get(z); if b and b.tasks and b.tasks[1] then b.tasks[1] = task end end
function Bandit.HasTaskType(z, action) return BanditBrain.HasTaskType(BanditBrain.Get(z), action) end
function Bandit.ClearTasks(z)
    local b = BanditBrain.Get(z)
    if not b then return end
    if BWOEngine then BWOEngine.Cancel(z) end
    b.tasks = {}
end
function Bandit.ForceStationary(z, on) local b = BanditBrain.Get(z); if b then b.stationary = on end end
function Bandit.IsForceStationary(z) local b = BanditBrain.Get(z); return b ~= nil and b.stationary == true end
function Bandit.IsHostile(z) local b = BanditBrain.Get(z); return b ~= nil and (b.hostile or b.hostileP) == true end
function Bandit.GetWeapons(z) local b = BanditBrain.Get(z); return b and b.weapons or {} end
function Bandit.PickVoice(z) return 1 + ZombRand(3) end
function Bandit.SetProgram(z, name, params)
    local b = BanditBrain.Get(z)
    if b then b.program = {name = name, stage = "Prepare"} end
end
function Bandit.SetHostileP(z, on, at)
    local b = BanditBrain.Get(z)
    if b and b.hostileP ~= on then b.hostileP, b.angryAt = on, on and at; Bandit.ForceSyncPart(z, {id = b.id, hostileP = on, at = at}) end
end
function Bandit.ForceSyncPart(z, part)
    if isClient() then sendClientCommand(getPlayer(), "BWOLayer", "Part", part)
    elseif BWOLayer.Part then BWOLayer.Part(part) end
end
function Bandit.SayLocation() end
-- playSound() of the game also plays it for every other player near. What every game starts by itself goes through these.
function BWOLayer.SoundHere(emitter, sound) return emitter:playSoundImpl(sound, false, nil) end
function BWOLayer.SoundOn(character, sound) return character:getEmitter():playSoundImpl(sound, nil) end
-- words above somebody's head, for everybody near
function Bandit.Line(z, text, r, g, b)
    z:addLineChatElement(text, r, g, b)
    local brain = BanditBrain.Get(z)
    if not brain then return end
    if isClient() then sendClientCommand(getPlayer(), "BWOTalk", "Say", {id = brain.id, text = text})
    elseif isServer() then sendServerCommand("BWOTalk", "Say", {id = brain.id, text = text}) end
end
-- a line of speech is a sound file; only the ones that come with this mod exist here
function Bandit.Say(z, phrase, force)
    local tab, b = Bandit.SoundTab[phrase], BanditBrain.Get(z)
    if not tab or not b then return end
    local now = getTimestampMs()
    if not force and (b.saidUntil or 0) > now then return end
    if not force and ZombRand(100) >= (tab.chance or 100) then return end
    b.saidUntil = now + (tab.length or 4) * 1000 + 2000
    z:playSound(tab.prefix .. (z:isFemale() and "Female_" or "Male_") .. (b.voice or 1) .. "_" .. (1 + ZombRand(tab.randMax or 1)))
end
function BanditPrograms.Idle(z)
    return {{action = "Time", anim = BanditUtils.Choice({"ShiftWeight", "WipeBrow", "ChewNails", "PullAtCollar"}), time = 200}}
end
function BanditEventMarkerHandler.set(id, icon, time, x, y, color, desc)
    if BWOMarkers then BWOMarkers.Set(id, icon, time, x, y, color, desc) end
end
function BanditProjectile.Add() end
-- changing clothes at work is not in the A-Life version yet
function Bandit.ApplyClothing() end
function Bandit.ApplyAttachments() end
