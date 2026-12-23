require "BanditPlayer"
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

local function change(actor, brain, program, hostile)
    local before = brain.program.name
    Bandit.ClearTasks(actor)
    Bandit.SetProgram(actor, program, {})
    Bandit.SetHostileP(actor, hostile)
    local sync = {id = brain.id, hostileP = hostile, program = {name = program, stage = "Prepare"}}
    if program == "Active" then
        brain.calmProgram = before
        brain.calmAt = getTimestamp() + BWOWitness.seconds
        sync.calmProgram, sync.calmAt = brain.calmProgram, brain.calmAt
    end
    Bandit.ForceSyncPart(actor, sync)
end

BWOWitness.Change = change

BWOWitness.CheckFriendlyFire = function(bandit, attacker)
    if not attacker or not instanceof(attacker, "IsoPlayer") or attacker:isNpc() or not attacker:isLocalPlayer() then return end
    if not bandit:getVariableBoolean("Bandit") then return end
    local victim = BanditBrain.Get(bandit)
    if not victim or not victim.program or victim.hostile or victim.hostileP then return end
    -- defending your own home is fine
    if BanditPlayerBase.GetBase(attacker) then return end

    local x, y = bandit:getX(), bandit:getY()
    local helpers = 0
    local witnessed = false
    local law = isLaw(victim)
    for id, witness in pairs(BanditZombie.CacheLightB) do
        local actor = BanditZombie.Cache[id]
        local brain = actor and BanditBrain.Get(actor)
        if brain and brain.program and not brain.hostile and not brain.hostileP then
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

local function install()
    BanditPlayer.CheckFriendlyFire = BWOWitness.CheckFriendlyFire
end

install()
Events.OnGameStart.Add(install)
