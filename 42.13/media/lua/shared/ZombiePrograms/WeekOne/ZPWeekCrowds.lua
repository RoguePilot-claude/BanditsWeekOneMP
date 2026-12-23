ZombiePrograms = ZombiePrograms or {}

-- Party guests and protesters of the full week.
local function crowd(anims, sounds)
    local program = {}
    program.Prepare = function(bandit)
        Bandit.ForceStationary(bandit, false)
        return {status = true, next = "Main", tasks = {}}
    end
    program.Main = function(bandit)
        local zombie = BanditUtils.GetClosestZombieLocation(bandit)
        if zombie.dist and zombie.dist < 8 then
            local dx, dy = bandit:getX() - zombie.x, bandit:getY() - zombie.y
            return {status = true, next = "Main", tasks = {
                BanditUtils.GetMoveTask(0, bandit:getX() + dx * 3 + ZombRand(5), bandit:getY() + dy * 3 + ZombRand(5), 0, "Run", 12, false)}}
        end
        if sounds and ZombRand(4) == 0 then Bandit.Say(bandit, sounds) end
        return {status = true, next = "Main", tasks = {{action = "Time", anim = BanditUtils.Choice(anims), time = 200 + ZombRand(200)}}}
    end
    return program
end

ZombiePrograms.Party = crowd({"Dance1", "Dance2", "Dance3", "Dance4", "DanceHipHop3", "DanceRaiseTheRoof", "DanceShuffling", "DanceHouseDancing", "Talk1", "Talk3"})
ZombiePrograms.Protester = crowd({"Protest1", "Protest2", "Protest3", "Protest1", "Talk5"}, "REACTCRIME")
