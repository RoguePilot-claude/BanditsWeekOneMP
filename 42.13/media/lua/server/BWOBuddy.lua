require "BWOFollowers"
-- One follower a player can be made their companion: cannot die, only go down for a while.
BWOBuddy = BWOBuddy or {}
BWOBuddy.DOWN, BWOBuddy.LONGEST = 30, 180
local CROWD, NEAR = 3, 2.5      -- this many zombies this close keep somebody down

local function brainOf(id) return id and GetBanditClusterData(id)[id] end
local function sync(brain) sendServerCommand("BWOLayer", "Part", {id = brain.id, buddy = brain.buddy or false, down = brain.down or false}) end
local function tell(username, text)
    for _, p in ipairs(BWOUtils.GetAllPlayers()) do if p:getUsername() == username then sendServerCommand(p, "BWOTalk", "Ride", {text = text}) end end
end

-- A-Life can protect a person from every harm; it keeps that when the area is unloaded or the server restarts
function BWOBuddy.Protect(id, on)
    local uid = "bwo:" .. id
    local flags = {invulnerable = on == true, persistent = on == true}
    local updated = ProjectALife.Companions.write(uid, function(r) r.memory.admin = flags; r.memory.persistent = on == true and true or nil; if on then r.memory.infectedTurnAtHours = nil end end)
    local shell = ProjectALife.Companions.shellOf(uid)
    if shell then
        local data = shell:getModData()
        data.ProjectALifeInvulnerable = on == true
        if on then data.ProjectALifeTurnAtHours = nil end
    end
    if updated then ProjectALife.DebugService.pushAdminFlags(uid, updated.generation, flags) end
    return updated ~= nil
end

local function each(test)
    for c = 0, BanditClusterCount - 1 do for id, b in pairs(BanditClusters[c]) do if b.buddy and test(b, id) then return b, id end end end
end

BWOBuddy.Unset = function(username)
    local old, id = each(function(b) return b.masterName == username end)
    if old then old.buddy, old.down, old.kept = false, false, nil; BWOBuddy.Protect(id, false); sync(old); BWOFollowers.Settle(id) end
end
BWOBuddy.Set = function(username, id)
    local brain = brainOf(id)
    if not brain or brain.masterName ~= username then return false end
    BWOBuddy.Unset(username)
    if not BWOBuddy.Protect(id, true) then return false end
    brain.buddy, brain.down, brain.permanent = true, false, true
    sync(brain)
    return true
end
BWOBuddy.Down = function(id)
    local brain = brainOf(id)
    if not brain or not brain.buddy or brain.down then return false end
    brain.down = getTimestamp()
    sync(brain); BWOFollowers.Settle(id); tell(brain.masterName, (brain.fullname or "Your companion") .. " is down!")
    return true
end

local last = 0
BWOBuddy.Update = function(force)
    local now = getTimestamp()
    if now == last and not force then return end
    last = now
    each(function(b, id)
        local since = b.down and now - b.down
        if since and since >= BWOBuddy.DOWN then
            local shell, crowd = ProjectALife.Companions.shellOf("bwo:" .. id), 0
            if shell then
                for _, z in pairs(BanditZombie.CacheLightZ) do if math.abs(z.z - shell:getZ()) < 1 and BanditUtils.DistTo(z.x, z.y, shell:getX(), shell:getY()) < NEAR then crowd = crowd + 1 end end
            end
            if crowd < CROWD or since >= BWOBuddy.LONGEST then
                b.down = false; sync(b); BWOFollowers.Settle(id); tell(b.masterName, (b.fullname or "Your companion") .. " is back up")
            end
        end
    end)
end

local BANDAGES = {"Base.AlcoholBandage", "Base.Bandage", "Base.AlcoholRippedSheets", "Base.RippedSheets"}
BWOBuddy.Treat = function(player, id)
    local brain = brainOf(id)
    local shell = brain and brain.masterName == player:getUsername() and ProjectALife.Companions.shellOf("bwo:" .. id)
    if not shell then return false end
    for _, itemType in ipairs(BANDAGES) do
        local item = player:getInventory():getFirstTypeRecurse(itemType)
        local c = item and item:getContainer()
        if c then
            c:Remove(item); sendRemoveItemFromContainer(c, item)
            local S = ProjectALife.ShellSimulation
            ProjectALife.Health.heal(shell, shell:getModData())
            S.setHealth(shell, S.maximumFor(shell))
            ProjectALife.Health.syncOwner(shell)
            return true
        end
    end
    return false
end

if isServer() then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= "BWOBuddy" or type(args) ~= "table" then return end
        args.id = tonumber(args.id)
        if not args.id then return end
        if command == "Set" then BWOBuddy.Set(player:getUsername(), args.id)
        elseif command == "Unset" then BWOBuddy.Unset(player:getUsername())
        elseif command == "Down" then
            -- it comes from the game that moves them, which can be a friend's
            local shell = brainOf(args.id) and ProjectALife.Companions.shellOf("bwo:" .. args.id)
            if shell and BanditUtils.DistTo(player:getX(), player:getY(), shell:getX(), shell:getY()) < 100 then BWOBuddy.Down(args.id) end
        elseif command == "Treat" then BWOBuddy.Treat(player, args.id) end
    end)
    Events.OnTick.Add(function() BWOBuddy.Update() end)
end
