require "BWOUtils"
-- Followers in the A-Life version. Following, waiting, riding in cars and being remembered are done by A-Life's
-- own companions; this file ties our brains and menus to them.
BWOFollowers = BWOFollowers or {}
BWOFollowers.MAX = 40           -- people one player can keep, those who wait at home included
local TRY = 30                  -- seconds to walk up to the leader before we give up

local function uidOf(id) return "bwo:" .. id end
local function brainOf(id) return id and GetBanditClusterData(id)[id] end
BWOFollowers.wishes, BWOFollowers.died = {}, {}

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
        if brain.kept then brain.kept = nil; pcall(C.write, uidOf(id), function(r) r.memory.persistent = nil end) end
        if entry then
            local owner = BWOFollowers.wishes[id] and BWOFollowers.wishes[id].player
            return owner == nil or C.dismiss(owner, uidOf(id), "order") == true
        end
        return true
    end
    local player = playerNamed(brain.masterName)
    if not player then return false end
    if not entry then
        -- every refusal is shown to the player, so do not ask before they can join
        local shell, reach = C.shellOf(uidOf(id)), C.settings.recruitReach
        -- a partner or a crew that came for the player joins from where they appear and then walks up by itself
        local far = brain.led and 70 or reach
        if not shell or C.flatDistance(shell, player) > far then return false end
        if brain.led and #C.roster(C.playerKey(player)) >= BWOFollowers.MAX then return false end
        ProjectALife.CompanionRules.maxPerPlayer = BWOFollowers.MAX
        C.settings.recruitReach = far
        local ok, err = pcall(C.recruit, player, uidOf(id), {open = true})
        C.settings.recruitReach = reach
        if not ok then print("[BWO][ERR] recruit: " .. tostring(err)) end
        entry = BWOFollowers.Entry(id)
        if not entry then return false end
        brain.led, brain.apart = true, nil
        if BWOGear.Learn then BWOGear.Learn(brain) end
    end
    -- A-Life only keeps people in a save who carry this mark
    if not brain.kept then
        local _, done = pcall(C.write, uidOf(id), function(r) r.memory.persistent = true end)
        brain.kept = done ~= nil and done ~= false or nil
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
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do if p:isDead() then BWOFollowers.died[p:getUsername()] = true end end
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
            local leader, entry = brain.masterName and playerNamed(brain.masterName), brain.masterName and BWOFollowers.Entry(id)
            if brain.masterName and brain.led then
                if not leader or leader:isDead() or BWOFollowers.died[brain.masterName] then brain.apart = true
                elseif entry then brain.apart = nil end
            end
            if brain.masterName and brain.led and not BWOFollowers.wishes[id] then
                if leader and leader:isAlive() then
                    local hold = brain.program.name == "StayPut" or brain.down
                    local move = entry and entry.state and entry.state.move
                    if entry then
                        -- they got up, or were let off, while the leader was away
                        if hold and move == "follow" or not hold and (move == "hold" or move == "wait") then BWOFollowers.Changed(id, leader, true) end
                    elseif brain.apart then
                        -- A-Life lets people go when their leader dies; they join again
                        BWOFollowers.Changed(id, leader, true)
                    else
                        -- they left by themselves, or were sent away
                        if brain.buddy then BWOBuddy.Unset(brain.masterName) end
                        brain.led, brain.master, brain.masterName, brain.program = nil, false, false, {name = "Walker", stage = "Prepare"}
                        sendServerCommand("BWOLayer", "Part", {id = id, master = false, masterName = false, program = brain.program})
                    end
                end
            end
        end
    end
    BWOFollowers.died = {}
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOTalk" or command ~= "Say" or type(args) ~= "table" or type(args.text) ~= "string" then return end
    -- the game that sends this can belong to somebody further away than the ones who should hear it
    local body = BanditZombie.Cache[args.id] or player
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do
        if p ~= player and BanditUtils.DistTo(body:getX(), body:getY(), p:getX(), p:getY()) < 25 then
            sendServerCommand(p, "BWOTalk", "Say", {id = args.id, text = args.text:sub(1, 160),
                anim = type(args.anim) == "string" and args.anim or nil, x = player:getX(), y = player:getY(), z = player:getZ()})
        end
    end
end

if isServer() then
    Events.EveryOneMinute.Add(onMinute)
    Events.OnClientCommand.Add(onClientCommand)
    Events.OnTick.Add(BWOTime.Wrap("followers", BWOFollowers.Update))
end
