-- Runs our programs (ZombiePrograms) and their task lists (ZombieActions) on Project A-Life people.
-- A-Life asks our behaviour what to do next, on the machine that moves the person. Walking is A-Life's; the rest is ours.
require "AABWOLayer"
require "ProjectALife/Behaviours/ALifeModuleRegistry"
require "ProjectALife/Shells/ALifeAnimations"

BWOEngine = BWOEngine or {running = {}, stats = {asked = 0, moves = 0, refused = 0, tasks = 0, errors = 0}, errors = {}}
local E = BWOEngine
local TICK = 1000 / 60          -- one unit of task time

local function problem(where, err)
    E.stats.errors = E.stats.errors + 1
    local text = where .. ": " .. tostring(err)
    if not E.errors[text] then E.errors[text] = true; print("[BWO][ERR] " .. text) end
end

-- ---------- animations ----------
local function presetId(anim) return "bwo_" .. string.lower(anim) end
for _, name in ipairs(BWOAnimNames) do
    local ok, why = ProjectALife.Animations.registerPreset({id = presetId(name), bumpType = name, hidden = true, timeoutMs = 60000})
    if not ok and why ~= "preset_duplicate" then print("[BWO][WARN] animation " .. name .. " " .. tostring(why)) end
end
function E.Play(zombie, anim, ms)
    if not anim or anim == "" then return end
    local ok, why = ProjectALife.Animations.apply(zombie, presetId(anim), true, math.max(400, ms or 2800))
    if not ok then E.stats.animRefused = (E.stats.animRefused or 0) + 1; E.stats.animWhy = tostring(anim) .. " " .. tostring(why) end
    return ok
end

-- ---------- the simple actions ----------
local function hold(zombie, task)
    if task.item then
        local item = BanditCompatibility.InstanceItem(task.item)
        if item then
            if not task.left then zombie:setPrimaryHandItem(item) end
            if task.left or not task.right then zombie:setSecondaryHandItem(item) end
        end
    end
end
local function letGo(zombie, task)
    if task.item then zombie:setPrimaryHandItem(nil); zombie:setSecondaryHandItem(nil) end
end
local function timed(work, done)
    return {
        onStart = function(zombie, task)
            hold(zombie, task)
            if task.sound then zombie:playSound(task.sound) end
            return true
        end,
        onWorking = function(zombie, task)
            if task.x and task.y then zombie:faceLocationF(task.x + 0.5, task.y + 0.5) end
            if work then work(zombie, task) end
            return task.time <= 0
        end,
        onComplete = function(zombie, task)
            letGo(zombie, task)
            if done then done(zombie, task) end
            return true
        end}
end
local function add(name, action) if not ZombieActions[name] then ZombieActions[name] = action end end
add("Time", timed())
add("TimeItem", timed())
add("FaceLocation", timed())
add("Wash", timed())
add("Sleep", timed())
add("Equip", {onStart = function(zombie, task)
        local item = task.itemPrimary and BanditCompatibility.InstanceItem(task.itemPrimary)
        if item then zombie:setPrimaryHandItem(item) end
        return true
    end, onWorking = function() return true end, onComplete = function() return true end})
add("LightToggle", timed(nil, function(_, task) BWOLayer.World("Light", task) end))
add("StoveToggle", timed(nil, function(_, task) BWOLayer.World("Stove", task) end))
add("TakeFromContainer", timed(nil, function(_, task) BWOLayer.World("Take", task) end))
function BWOLayer.World(what, task)
    if isClient() then sendClientCommand(getPlayer(), "BWOLayer", what, {x = task.x, y = task.y, z = task.z, active = task.active, itemType = task.itemType})
    elseif BWOLayer.DoWorld then BWOLayer.DoWorld(what, task) end
end

-- ---------- running one task ----------
local function finish(zombie, id, complete)
    local run = E.running[id]
    if not run then return end
    E.running[id] = nil
    local action = ZombieActions[run.task.action]
    if complete and action.onComplete then
        local ok, err = pcall(action.onComplete, zombie, run.task)
        if not ok then problem(run.task.action .. " end", err) end
    else letGo(zombie, run.task) end
    if run.playing then ProjectALife.Animations.clear(zombie) end
    local tasks = run.brain.tasks
    if tasks and tasks[1] == run.task then table.remove(tasks, 1) end
end
function E.Cancel(zombie)
    local brain = BanditBrain.Get(zombie)
    if brain then finish(zombie, brain.id, false) end
end

local function begin(zombie, brain, task)
    local action = ZombieActions[task.action]
    if not action then problem("no such action", task.action); table.remove(brain.tasks, 1); return end
    task.time = task.time or 100
    task.anim = task.anim or nil
    E.stats.tasks = E.stats.tasks + 1
    local run = {zombie = zombie, brain = brain, task = task, last = getTimestampMs()}
    E.running[brain.id] = run
    if task.anim then run.playing = E.Play(zombie, task.anim, task.time * TICK + 500) end
    local ok, err = pcall(action.onStart, zombie, task)
    if not ok then problem(task.action .. " start", err); finish(zombie, brain.id, false) end
end

-- something else is going on (a fight, a talk, running away): our task is over
local function interrupted(zombie)
    local data = zombie:getModData()
    if data.ProjectALifeBehaviorState and data.ProjectALifeBehaviorState ~= "idle" then return true end
    return data.ProjectALifeBehaviorIntent ~= nil and data.ProjectALifeBehaviorIntent ~= "bwo_task" and data.ProjectALifeBehaviorIntent ~= "bwo_wait"
end

Events.OnTick.Add(function()
    local now = getTimestampMs()
    for id, run in pairs(E.running) do
        local zombie, task = run.zombie, run.task
        local dt = now - run.last
        if not zombie:isAlive() or not zombie:getSquare() then E.running[id] = nil
        elseif run.seen and interrupted(zombie) then finish(zombie, id, false)
        else
            run.last = now
            task.time = task.time - dt / TICK
            local ok, over = pcall(ZombieActions[task.action].onWorking, zombie, task)
            if not ok then problem(task.action .. " work", over) end
            if not ok or over or task.time <= -60 then finish(zombie, id, true) end
        end
    end
end)

-- ---------- deciding ----------
local function think(zombie, brain)
    local name = brain.program and brain.program.name
    local program = name and ZombiePrograms[name]
    if not program then return end
    local stage = program[brain.program.stage or "Prepare"] or program.Main
    if not stage then return end
    local ok, result = pcall(stage, zombie)
    if not ok then problem("program " .. name, result); return end
    if type(result) ~= "table" then return end
    if brain.program.name == name and result.next then brain.program.stage = result.next end
    brain.tasks = brain.tasks or {}
    for _, task in ipairs(result.tasks or {}) do table.insert(brain.tasks, task) end
end

local PACE = {Run = "run", Sprint = "run", SprintToTarget = "run"}
local function wait(actor, context, intent, ms)
    context.setActivity(actor, "idle", intent)
    return {kind = "idle", intent = intent, cooldownUntilMs = getTimestampMs() + ms}
end

local function finishAll(zombie, brain)
    if E.running[brain.id] then finish(zombie, brain.id, false) end
    brain.tasks = {}
end

-- a companion who was knocked down lies there, whatever else is going on
function E.Lie(actor, zombie, context)
    local id = BWOLayer.IdOfUid(actor.uid)
    local brain = id and GetBanditClusterData(id)[id]
    if not brain then return nil end
    if not brain.down then
        if brain.lying then brain.lying = nil; ProjectALife.Animations.clear(zombie) end
        return nil
    end
    local now = getTimestampMs()
    if not brain.lying then brain.lying = now; E.Play(zombie, "Faint", 2500)
    elseif now - brain.lying > 2400 then E.Play(zombie, "Sleep", 60000) end
    return wait(actor, context, "bwo_down", 1200)
end

function E.Evaluate(actor, zombie, context)
    local id = BWOLayer.IdOfUid(actor.uid)
    if not id then return nil end
    E.stats.asked = E.stats.asked + 1
    local brain = GetBanditClusterData(id)[id]
    if not brain then return wait(actor, context, "bwo_wait", 2000) end
    brain.id = id
    -- followers are led by A-Life's own companion behaviour; until it has them they walk up to their leader
    if brain.masterName then
        if actor.memory and actor.memory.companion then finishAll(zombie, brain); return nil end
        for _, p in ipairs(BanditPlayer.GetPlayers()) do
            if p:getUsername() == brain.masterName and BanditUtils.DistTo(p:getX(), p:getY(), zombie:getX(), zombie:getY()) > 3 then
                finishAll(zombie, brain)
                return context.startMovement(actor, zombie, {x = p:getX(), y = p:getY(), z = p:getZ()}, "bwo_join", {pace = "walk", tolerance = 2, timeoutMs = 15000, homeOk = true}) or wait(actor, context, "bwo_wait", 500)
            end
        end
        return wait(actor, context, "bwo_wait", 500)
    end
    if E.running[id] then E.running[id].seen = true; return wait(actor, context, "bwo_task", 250) end

    -- the end of a walk: stand in the middle of the square, the programs measure from there
    local tasks = brain.tasks or {}
    brain.tasks = tasks
    local walk = tasks[1]
    if walk and walk.action == "Move" and walk.started then
        table.remove(tasks, 1)
        local dist = BanditUtils.DistTo(zombie:getX(), zombie:getY(), walk.x + 0.5, walk.y + 0.5)
        if dist > 0.4 and dist < 1.4 and math.floor(zombie:getZ()) == walk.z then
            local square = getCell():getGridSquare(walk.x, walk.y, walk.z)
            if square and square:isFree(false) and zombie:getSquare() and not zombie:getSquare():isBlockedTo(square) then
                zombie:setX(walk.x + 0.5); zombie:setY(walk.y + 0.5)
            end
        end
        if dist > 3 then brain.stuck = (brain.stuck or 0) + 1 else brain.stuck = 0 end
    end

    if #tasks == 0 then think(zombie, brain) end
    local task = brain.tasks[1]
    if not task then return wait(actor, context, "bwo_wait", 1200 + ZombRand(800)) end
    if task.action ~= "Move" then
        begin(zombie, brain, task)
        if E.running[id] then E.running[id].seen = false end
        return wait(actor, context, "bwo_task", 250)
    end
    if brain.stationary then table.remove(brain.tasks, 1); return wait(actor, context, "bwo_wait", 1500) end
    task.started = true
    local state = context.startMovement(actor, zombie, {x = task.x + 0.5, y = task.y + 0.5, z = task.z}, "bwo_walk",
        {pace = PACE[task.walkType] or "walk", tolerance = 0.6, timeoutMs = 45000, homeOk = true})
    if state then E.stats.moves = E.stats.moves + 1; return state end
    E.stats.refused = E.stats.refused + 1
    table.remove(brain.tasks, 1)
    return wait(actor, context, "bwo_wait", 1500 + ZombRand(1500))
end

function E.Register()
    local R = ProjectALife.ModuleRegistry
    if R.get("bwo") then return end
    local ok, why = R.register({id = "bwo", kind = "orders", priority = 20, evaluate = E.Evaluate})
    R.register({id = "bwo_down", kind = "orders", priority = 2, evaluate = E.Lie})
    print("[BWO] A-Life behaviour " .. tostring(ok) .. " " .. tostring(why or ""))
end
E.Register()
Events.OnGameStart.Add(E.Register)
if isServer() then Events.OnServerStarted.Add(E.Register) end
