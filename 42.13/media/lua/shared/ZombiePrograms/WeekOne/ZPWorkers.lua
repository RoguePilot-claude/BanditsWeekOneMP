require "AABWOTime"
require "BWOJobs"
require "ZombiePrograms/WeekOne/ZPWalker"
ZombiePrograms = ZombiePrograms or {}

-- Mail carriers, gardeners, street sweepers and vandals: pedestrians who stop to do something.
local RANGE = 14

local jobs = {
    Postal = {find = function(square)
        local object = BWOWeek.JobObject(square, "Postal")
        return object ~= nil and object:getContainer():getCountType("Base.Newspaper") < 3
    end, task = {action = "WorldJob", job = "Mail", anim = "Loot", time = 120}},
    Janitor = {find = function(square) return BWOWeek.JobObject(square, "Janitor") ~= nil end,
        task = {action = "WorldJob", job = "Trash", anim = "Rake", sound = "CleanBloodScrub", time = 300}, tool = "Base.Broom"},
    Gardener = {find = function(square) return BWOWeek.JobObject(square, "Gardener") ~= nil end,
        task = {action = "TimeItem", item = "Bandits.WateringCan", left = true, anim = "PourWateringCan", sound = "WaterCrops", time = 200}},
    Vandal = {find = function(square)
        if BWOWeek.PaintableWall(square, true) then return true, true end
        if BWOWeek.PaintableWall(square, false) then return true, false end
        return false
    end, task = {action = "WorldJob", job = "Graffiti", anim = "Paint", sound = "TIsnd_TakingM", time = 300}},
}

local plans, done = {}, {}

-- 841 squares are too many for one frame: everybody who looks for work waits in a line, three columns are done in each frame
local queue, COLUMNS = {}, 3
local function lookOn()
    local q = queue[1]
    for _ = 1, COLUMNS do
        if q.column > RANGE then break end
        local x = q.x + q.column
        for y = q.y - RANGE, q.y + RANGE do
            local dist = BanditUtils.DistTo(q.x, q.y, x, y)
            if (not q.best or dist < q.bestDist) and (done[x .. "-" .. y] or 0) < getTimestamp() then
                local square = getCell():getGridSquare(x, y, 0)
                if square then
                    local ok, north = jobs[q.name].find(square)
                    if ok then q.best, q.bestDist = {x = x, y = y, north = north, tries = 0}, dist end
                end
            end
        end
        q.column = q.column + 1
    end
    if q.column <= RANGE then return end
    table.remove(queue, 1)
    -- taken from now on, so that nobody else walks to the same one
    if q.best then done[q.best.x .. "-" .. q.best.y] = getTimestamp() + 120 end
    plans[q.id] = q.best or {again = getTimestamp() + 15 + ZombRand(10)}
end
Events.OnTick.Add(BWOTime.Wrap("jobsearch", function()
    if not queue[1] then return end
    local ok, err = pcall(lookOn)
    if not ok then table.remove(queue, 1); print("[BWO][ERR] looking for work: " .. tostring(err)) end
end))

local function worker(name)
    local job = jobs[name]
    local program = {Prepare = ZombiePrograms.Walker.Prepare}
    program.Main = function(bandit)
        local general = BWOGMD.Get().general
        local zombie = BanditUtils.GetClosestZombieLocation(bandit)
        local calm = BWOWeek.SymptomLevel(general.wa or 0) < 3 and bandit:isOutside() and BWOLayer.HealthShare(bandit) >= 0.8
            and not (zombie.dist and zombie.dist < 8)
        if calm then
            local id = BanditUtils.GetCharacterID(bandit)
            local plan = plans[id]
            if not plan or (not plan.x and plan.again < getTimestamp()) then
                plan = {again = getTimestamp() + 60}        -- they walk on until the line has an answer
                plans[id] = plan
                table.insert(queue, {id = id, name = name, x = math.floor(bandit:getX()), y = math.floor(bandit:getY()), column = -RANGE})
            end
            if plan.x then
                local dist = BanditUtils.DistTo(bandit:getX(), bandit:getY(), plan.x + 0.5, plan.y + 0.5)
                plan.tries = plan.tries + 1
                if dist > 1.3 and plan.tries < 12 then
                    return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTask(0, plan.x, plan.y, 0, "Walk", dist, false)}}
                end
                -- finished or out of reach: nobody tries this one again for a while
                done[plan.x .. "-" .. plan.y] = getTimestamp() + 600
                plans[id] = {again = getTimestamp() + 20 + ZombRand(20)}
                if dist <= 1.3 then
                    local tasks = {}
                    if job.tool then table.insert(tasks, {action = "Equip", itemPrimary = job.tool}) end
                    local task = {x = plan.x, y = plan.y, z = 0, north = plan.north}
                    for k, v in pairs(job.task) do task[k] = v end
                    table.insert(tasks, task)
                    return {status = true, next = "Main", tasks = tasks}
                end
            end
        end
        return ZombiePrograms.Walker.Main(bandit)
    end
    return program
end

for name in pairs(jobs) do ZombiePrograms[name] = worker(name) end

-- somebody who holds a place and fights what comes near
ZombiePrograms.BanditSimple = {Prepare = ZombiePrograms.Walker.Prepare}
ZombiePrograms.BanditSimple.Main = function(bandit)
    local target, enemy = BanditUtils.GetTarget(bandit, {mustSee = false, hearDist = 25})
    if target.x and target.y and target.z then
        local tx, ty = target.x, target.y
        if enemy and target.fx and target.fy and (enemy:isRunning() or enemy:isSprinting()) then tx, ty = target.fx, target.fy end
        local walkType = Bandit.GetCombatWalktype(bandit, enemy, target.dist)
        return {status = true, next = "Main", tasks = {BanditUtils.GetMoveTaskTarget(0, tx, ty, target.z, target.id, target.player, walkType, target.dist)}}
    end
    return {status = true, next = "Main", tasks = {{action = "Time", anim = "Shrug", time = 200}}}
end
