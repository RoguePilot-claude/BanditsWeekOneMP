require "BWOWeek"

-- What people do when a player hits someone who was peaceful. The engine turns every witness into
-- a hostile bandit; here, as in the solo mod, most of them run, the victim may fight back and
-- only police and guards come after the player.
BWOWitness = BWOWitness or {}

BWOWitness.radius = 15
BWOWitness.seconds = 40      -- how long people stay scared or angry
BWOWitness.maxHelpers = 2    -- bystanders who join in, at most

local lawPrograms = {Patrol = true, Police = true, ArmyGuard = true, RiotPolice = true}

local function isLaw(brain)
    local c = Bandit.clanMap
    local cid = brain.cid
    return cid ~= nil and (cid == c.PoliceBlue or cid == c.PoliceGray or cid == c.PoliceRiot or cid == c.SWAT
        or cid == c.ArmyGreen or cid == c.ArmyGreenMask or cid == c.Security)
end

local function change(actor, brain, program, hostile, player)
    local before = brain.program.name
    Bandit.ClearTasks(actor)
    Bandit.SetProgram(actor, program, {})
    local at = (player or getPlayer()):getOnlineID()
    brain.hostileP, brain.angryAt = hostile, hostile and at
    local sync = {id = brain.id, hostileP = hostile, at = at, program = {name = program, stage = "Prepare"}}
    if program == "Active" then
        brain.calmProgram = before
        brain.calmAt = getTimestamp() + BWOWitness.seconds
        sync.calmProgram, sync.calmAt = brain.calmProgram, brain.calmAt
    end
    Bandit.ForceSyncPart(actor, sync)
end

BWOWitness.Change = change

-- the server says that this player hit or killed one of our people (BWOAnger)
BWOWitness.Crime = function(attacker, victim)
    local x, y = victim.x, victim.y
    local helpers = 0
    local witnessed = false
    local law = isLaw(victim)
    for id, witness in pairs(BanditZombie.CacheLightB) do
        local dead = victim.killed and id == victim.id
        local actor = not dead and BanditZombie.Cache[id]
        local brain = actor and BanditBrain.Get(actor)
        -- the followers of other players stay out of it
        if brain and brain.program and not brain.hostile and not brain.hostileP and not brain.masterName then
            local isVictim = brain.id == victim.id
            local name = brain.program.name
            local dx, dy = witness.x - x, witness.y - y
            if isVictim or (dx * dx + dy * dy < BWOWitness.radius ^ 2 and actor:CanSee(attacker)) then
                if not isVictim then witnessed = true end
                if isLaw(brain) or lawPrograms[name] then
                    change(actor, brain, "Police", true)
                    Bandit.Say(actor, "SPOTTED")
                elseif name ~= "Active" and BWOWeek.CivilianPrograms[name] then
                    local fights = false
                    if isVictim then
                        fights = ZombRand(2) == 0
                    elseif helpers < BWOWitness.maxHelpers and ZombRand(15) == 0 then
                        fights = true
                        helpers = helpers + 1
                    end
                    change(actor, brain, "Active", fights)
                    Bandit.Say(actor, "REACTCRIME")
                elseif isVictim and name ~= "Active" then
                    -- anybody else, such as a companion or an armed group, defends themselves
                    change(actor, brain, "Bandit", true)
                end
            end
        end
    end
    sendClientCommand(attacker, "BWOEmergency", "Crime", {x = x, y = y, witnessed = witnessed, law = law})
end

-- a crime without a victim, or a threat: most people run, police and guards come. Returns whether somebody saw it.
BWOWitness.Minor = function(player, radius, serious, facing)
    local seen, angry = false, 0
    for id, witness in pairs(BanditZombie.CacheLightB) do
        local dx, dy = witness.x - player:getX(), witness.y - player:getY()
        local actor = dx * dx + dy * dy < radius ^ 2 and BanditZombie.Cache[id]
        local brain = actor and BanditBrain.Get(actor)
        if brain and brain.program and not brain.hostile and not brain.hostileP and not brain.masterName
            and actor:CanSee(player) and (not facing or player:isFacingObject(actor, 0.9)) then
            local name = brain.program.name
            if isLaw(brain) or lawPrograms[name] then
                seen = true
                if serious then change(actor, brain, "Police", true); Bandit.Say(actor, "SPOTTED") end
            elseif name ~= "Active" and BWOWeek.CivilianPrograms[name] then
                seen = true
                local fights = serious and angry < 1 and ZombRand(12) == 0
                if fights then angry = angry + 1 end
                change(actor, brain, "Active", fights)
                Bandit.Say(actor, "REACTCRIME")
            end
        end
    end
    return seen
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "BWOLayer" or command ~= "Hit" or not getPlayer() then return end
    local ok, err = pcall(BWOWitness.Crime, getPlayer(), args)
    if not ok then print("[BWO][ERR] witness: " .. tostring(err)) end
end)
