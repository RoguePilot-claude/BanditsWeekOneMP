require "BWOUtils"
-- Followers in the A-Life version. Following, waiting, riding in cars and being remembered are done by A-Life's
-- own companions; this file ties our brains and menus to them.
BWOFollowers = BWOFollowers or {}
BWOFollowers.MAX = 24           -- people one player can keep, those who wait at home included
local TRY = 30                  -- seconds to walk up to the leader before we give up

local function uidOf(id) return "bwo:" .. id end
local function brainOf(id) return id and GetBanditClusterData(id)[id] end
BWOFollowers.wishes = {}

function BWOFollowers.Entry(id)
    local actor = ProjectALife.ActorRegistry.peek(uidOf(id))
    return actor and actor.memory and actor.memory.companion
end

local function playerNamed(username)
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do if p:getUsername() == username then return p end end
end

-- what the brain says is made true in A-Life; it can take a moment, somebody new first has to walk up to the player
function BWOFollowers.Settle(id)
    local brain, C = brainOf(id), ProjectALife.Companions
    local entry = BWOFollowers.Entry(id)
    if not brain then return true end
    if not brain.masterName then
        if entry then
            local owner = BWOFollowers.wishes[id] and BWOFollowers.wishes[id].player
            return owner == nil or C.dismiss(owner, uidOf(id), "order") == true
        end
        return true
    end
    local player = playerNamed(brain.masterName)
    if not player then return false end
    if not entry then
        ProjectALife.CompanionRules.maxPerPlayer = BWOFollowers.MAX
        C.recruit(player, uidOf(id), {open = true})
        entry = BWOFollowers.Entry(id)
        if not entry then return false end
        brain.led = true
        if BWOGear.Learn then BWOGear.Learn(brain) end
    end
    local order = (brain.program.name == "StayPut" or brain.down) and "hold" or "follow"
    if not (entry.state and entry.state.order == order) then C.order(player, {uid = uidOf(id), order = order}) end
    return true
end

function BWOFollowers.Changed(id, player, again) BWOFollowers.wishes[id] = {player = player, till = getTimestamp() + TRY, again = again} end

local lastCheck = 0
function BWOFollowers.Update()
    local now = getTimestampMs()
    if now - lastCheck < 400 then return end
    lastCheck = now
    for id, wish in pairs(BWOFollowers.wishes) do
        local ok, done = pcall(BWOFollowers.Settle, id)
        if not ok then print("[BWO][ERR] follower " .. id .. ": " .. tostring(done)) end
        if not ok or done then BWOFollowers.wishes[id] = nil
        elseif getTimestamp() > wish.till then
            BWOFollowers.wishes[id] = nil
            local brain = brainOf(id)
            if brain and brain.masterName and not BWOFollowers.Entry(id) and not wish.again then
                brain.master, brain.masterName, brain.program = false, false, {name = "Walker", stage = "Prepare"}
                sendServerCommand("BWOLayer", "Part", {id = id, master = false, masterName = false, program = brain.program})
            end
        end
    end
end

-- a leader's connection number changes with every join; the name does not
local function onMinute()
    local ids = {}
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do ids[p:getUsername()] = BanditUtils.GetCharacterID(p) end
    for c = 0, BanditClusterCount - 1 do
        for id, brain in pairs(BanditClusters[c]) do
            local master = brain.masterName and ids[brain.masterName]
            if master and brain.master ~= master then
                brain.master = master
                sendServerCommand("BWOLayer", "Part", {id = id, master = master})
            end
            -- A-Life lets people go when their leader dies; they join again when the leader is back
            if master and brain.led and not BWOFollowers.wishes[id] and not BWOFollowers.Entry(id) then
                local leader = playerNamed(brain.masterName)
                if leader and leader:isAlive() then BWOFollowers.Changed(id, leader, true) end
            end
        end
    end
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOTalk" or command ~= "Say" or type(args) ~= "table" or type(args.text) ~= "string" then return end
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do
        if p ~= player and BanditUtils.DistTo(player:getX(), player:getY(), p:getX(), p:getY()) < 25 then
            sendServerCommand(p, "BWOTalk", "Say", {id = args.id, text = args.text:sub(1, 160)})
        end
    end
end

if isServer() then
    Events.EveryOneMinute.Add(onMinute)
    Events.OnClientCommand.Add(onClientCommand)
    Events.OnTick.Add(BWOFollowers.Update)
end
