require "BWOWeek"

-- Who is angry with which player. Our programs only decide that somebody is angry; A-Life does the
-- fighting, and only against that one player. A-Life also sees every hit; it is passed on to the
-- player's game, where the witnesses decide what to do (BWOWitness).
BWOAnger = BWOAnger or {}
BWOAnger.list = BWOAnger.list or {}      -- [id] = {name = the player, untilT = real seconds}
BWOAnger.gone = BWOAnger.gone or {}      -- brains of people who just died
BWOAnger.SECONDS = {Active = 40, Police = 180, RiotPolice = 180, Bandit = 180}

local told = {}

local function playerNamed(name)
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do if p:getUsername() == name then return p end end
    return nil
end

local function brainOf(id) return GetBanditClusterData(id)[id] end

local function changeMemory(id, change)
    local R = ProjectALife.ActorRegistry
    local actor = R.read("bwo:" .. id)
    if actor then R.update(actor.uid, actor.revision, function(record) if type(record.memory) == "table" then change(record.memory) end end) end
end

-- keep: an enemy of every player, who never calms down (from a story)
function BWOAnger.Set(id, player, seconds, keep)
    local brain = id and brainOf(id)
    if not brain or not player or brain.masterName == player:getUsername() then return false end
    if BWOAnger.list[id] and BWOAnger.list[id].name ~= player:getUsername() then BWOAnger.Calm(id) end
    -- to A-Life a townsperson stays a friend until they hold a grudge
    local key = ProjectALife.HostileAct.keyOf(player)
    if key then
        changeMemory(id, function(memory)
            memory.hostileToPlayerKeys = type(memory.hostileToPlayerKeys) == "table" and memory.hostileToPlayerKeys or {}
            memory.hostileToPlayerKeys[key] = true
        end)
    end
    -- an enemy of everybody stays one
    if keep then brain.foe = true end
    BWOAnger.list[id] = {keep = brain.foe, key = key, name = player:getUsername(), untilT = getTimestamp() + (seconds or BWOAnger.SECONDS[brain.program and brain.program.name] or 60)}
    BWOLayer.Part({id = id, hostileP = true, angryAt = player:getOnlineID()})
    return true
end

function BWOAnger.Calm(id)
    local one = BWOAnger.list[id]
    if not one then return end
    BWOAnger.list[id] = nil
    local key = one.key
    if key then
        changeMemory(id, function(memory)
            if type(memory.hostileAct) == "table" then memory.hostileAct[key] = nil end
            ProjectALife.Executor.clearGrudge(memory, key)
        end)
    end
    if brainOf(id) then BWOLayer.Part({id = id, hostileP = one.keep == true, angryAt = false}) end
    local brain = brainOf(id)
    if brain and not one.keep and brain.program and brain.program.name == "Bandit" then
        BWOLayer.Part({id = id, program = {name = brain.calmProgram or "Walker", stage = "Prepare"}})
    end
end

-- after a restart nobody is angry with a player any more
local function forget()
    for c = 0, BanditClusterCount - 1 do
        for id, brain in pairs(BanditClusters[c]) do
            if brain.angryAt then
                brain.hostileP, brain.angryAt = brain.foe == true, false
                changeMemory(id, function(memory) memory.hostileToPlayerKeys, memory.hostileAct = nil, nil end)
            end
        end
    end
end

-- enemies of the players who are not angry with anybody yet pick the nearest one
local function pickPlayer()
    for id, light in pairs(BanditZombie.CacheLightB) do
        local brain = light.brain
        if brain and brain.hostileP and not brain.hostile and not BWOAnger.list[id] then
            local best, dist = nil, 35
            for _, p in ipairs(BWOUtils.GetAllPlayers()) do
                local d = BanditUtils.DistTo(light.x, light.y, p:getX(), p:getY())
                if p:isAlive() and not BanditPlayer.IsGhost(p) and d < dist then best, dist = p, d end
            end
            if best then BWOAnger.Set(id, best, 120, true) end
        end
    end
end

local function tick()
    local now = getTimestamp()
    pickPlayer()
    for id, one in pairs(BWOAnger.list) do
        local brain, player = brainOf(id), playerNamed(one.name)
        if not brain then BWOAnger.list[id] = nil
        elseif not player or not player:isAlive() or now > one.untilT then BWOAnger.Calm(id)
        else
            local zombie = BanditZombie.Cache[id]
            if zombie and BanditUtils.DistTo(zombie:getX(), zombie:getY(), player:getX(), player:getY()) < 40 then
                local actor = ProjectALife.ActorRegistry.read("bwo:" .. id)
                if actor then ProjectALife.HostileAct.turn(actor, zombie, player, "bwo", getTimestampMs()) end
            end
        end
    end
    for id, one in pairs(BWOAnger.gone) do if now > one.at + 30 then BWOAnger.gone[id] = nil end end
    for key, at in pairs(told) do if now > at + 30 then told[key] = nil end end
end

-- a player hit or killed one of our people
function BWOAnger.Hit(player, uid, killed)
    if not player or not instanceof(player, "IsoPlayer") then return end
    local id = BWOLayer.IdOfUid(uid)
    local brain = id and (brainOf(id) or BWOAnger.gone[id] and BWOAnger.gone[id].brain)
    if not brain or not brain.program or brain.masterName == player:getUsername() then return end
    -- somebody who was already fighting this player, or who is an enemy of everybody
    if brain.hostile or brain.hostileP then return end
    local key = id .. "/" .. player:getUsername() .. (killed and "k" or "")
    if (told[key] or 0) + 3 > getTimestamp() then return end
    told[key] = getTimestamp()
    local zombie = BanditZombie.Cache[id]
    local dead = BWOAnger.gone[id]
    local x, y = player:getX(), player:getY()
    if zombie then x, y = zombie:getX(), zombie:getY() elseif dead and dead.x then x, y = dead.x, dead.y end
    sendServerCommand(player, "BWOLayer", "Hit", {id = id, cid = brain.cid, program = brain.program.name, killed = killed == true, x = x, y = y})
end

local installed = false
local function install()
    installed = true
    forget()
    local Act = ProjectALife and ProjectALife.HostileAct
    if not Act then print("[BWO][ERR] A-Life has no HostileAct; people will not react to attacks"); return end
    local hit, kill = Act.noteHit, Act.noteKill
    Act.noteHit = function(player, record, shell, now)
        local ok, err = pcall(BWOAnger.Hit, player, record and record.uid, false)
        if not ok then print("[BWO][ERR] hit: " .. tostring(err)) end
        return hit(player, record, shell, now)
    end
    Act.noteKill = function(player, record, now)
        local ok, err = pcall(BWOAnger.Hit, player, record and record.uid, true)
        if not ok then print("[BWO][ERR] kill: " .. tostring(err)) end
        ok, err = pcall(BWOFavours.Killed, player, record and record.uid)
        if not ok then print("[BWO][ERR] reward: " .. tostring(err)) end
        return kill(player, record, now)
    end
end

local last = 0
if isServer() then
    Events.OnTick.Add(function()
        if not BWOLayer.ready then return end
        if not installed then install() end
        if getTimestampMs() - last < 2000 then return end
        last = getTimestampMs()
        local ok, err = pcall(tick)
        if not ok then print("[BWO][ERR] anger: " .. tostring(err)) end
    end)
end
