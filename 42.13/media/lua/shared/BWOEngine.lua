require "AABWOTime"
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
    local ok, why = ProjectALife.Animations.registerPreset({id = presetId(name), bumpType = name, hidden = true, looped = not BWOAnimOnce[name], timeoutMs = 60000})
    if not ok and why ~= "preset_duplicate" then print("[BWO][WARN] animation " .. name .. " " .. tostring(why)) end
end
-- things in the hand belong to the animation: every player's game then shows them by itself
local FOOD = {"Base.Burger", "Base.Burrito", "Base.CakeCarrot", "Base.CakeCheeseCake", "Base.CakeChocolate", "Base.ChickenFried", "Base.ConeIcecream", "Base.DoughnutFrosted", "Base.DoughnutJelly", "Base.DoughnutPlain", "Base.EggOmelette", "Base.FishFried", "Base.FriedOnionRings", "Base.Fries", "Base.MeatDumpling", "Base.Pancakes", "Base.Perogies", "Base.PieApple", "Base.PiePumpkin", "Base.Pizza", "Base.PotatoPancakes", "Base.ShrimpFriedCraft", "Base.TofuFried", "farming.Salad"}
local PROPS = {{{"SitInChairEat", "Cashier", "Eat1Hand"}, FOOD}, {{"SitInChairEat"}, {"Base.Plate", "Base.Fork"}}, {{"ReadBook", "SitInChairRead"}, {"Bandits.Book"}},
    {{"Drink", "SitInChairDrink", "Cashier"}, {"Bandits.BeerBottle", "Base.BeerBottle"}}, {{"Smoke", "SitInChairSmoke"}, {"Bandits.Cigarette"}},
    {{"PourWateringCan"}, {"Bandits.WateringCan"}}, {{"Extinguish"}, {"Bandits.Extinguisher"}},
    {{"Protest2"}, {"Base.PaperSign"}}, {{"Protest3"}, {"Base.StopSign"}}}
local props = {}
for _, group in ipairs(PROPS) do
    for _, anim in ipairs(group[1]) do
        for _, item in ipairs(group[2]) do
            for hand, tag in pairs({primary = "r", secondary = "l"}) do
                local id = string.sub("bwo_" .. tag .. "_" .. string.lower(string.gsub(item, "^%w+%.", "")) .. "_" .. string.lower(anim), 1, 40)
                local ok, why = ProjectALife.Animations.registerPreset({id = id, bumpType = anim, hidden = true, looped = true, timeoutMs = 60000, handsFree = true, prop = BanditCompatibility.GetLegacyItem(item), hand = hand})
                if ok or why == "preset_duplicate" then
                    props[anim .. item .. tag] = id
                end
            end
        end
    end
end
local INSTEAD = {No = "GestNo", Clap = "WaveHi", PainHead = "WipeHead", SmellBad = "PullAtCollar", SmellGag = "Cough", Surrender = "Shrug"}
function E.Play(zombie, anim, ms, item, left)
    if not anim or anim == "" then return end
    anim = INSTEAD[anim] or anim
    local ok, why = ProjectALife.Animations.apply(zombie, item and props[anim .. item .. (left and "l" or "r")] or presetId(anim), true, math.max(400, ms or 2800))
    if not ok then E.stats.animRefused = (E.stats.animRefused or 0) + 1; E.stats.animWhy = tostring(anim) .. " " .. tostring(why) end
    return ok
end

-- ---------- small moves without a jump ----------
local GLIDE = 2.5               -- tiles per second
local glides, loose = {}, {}
function E.Near(zombie, x, y) return math.abs(zombie:getX() - x) < 0.05 and math.abs(zombie:getY() - y) < 0.05 end
function E.Glide(zombie, x, y)
    local g, now = glides[zombie], getTimestampMs()
    if g and g.x == x and g.y == y then return end
    glides[zombie] = {x = x, y = y, last = now, till = now + 1500}
end
local function dropPose(zombie)
    local l = loose[zombie]
    loose[zombie] = nil
    if l and zombie:isAlive() and ProjectALife.Animations.current[zombie] == l.id then ProjectALife.Animations.clear(zombie) end
end
local function glideAll()
    local now = getTimestampMs()
    for zombie, g in pairs(glides) do
        local dx, dy = g.x - zombie:getX(), g.y - zombie:getY()
        local d, step = math.sqrt(dx * dx + dy * dy), GLIDE * math.min(now - g.last, 100) / 1000
        g.last = now
        if d < 0.02 or d > 4 or now > g.till or not zombie:isAlive() then glides[zombie] = nil
        elseif step > 0 then
            local k = math.min(1, step / d)
            ProjectALife.AIFence.moveBody(zombie, zombie:getX() + dx * k, zombie:getY() + dy * k, "BWO.glide")
        end
    end
    -- a pose that nothing followed
    for zombie, l in pairs(loose) do if now >= l.at then dropPose(zombie) end end
end
local glideFails = 0
Events.OnTick.Add(BWOTime.Wrap("people", function()
    local ok, err = pcall(glideAll)
    if not ok then
        glides, loose, glideFails = {}, {}, glideFails + 1
        if glideFails <= 3 then print("[BWO][ERR] glide: " .. tostring(err)) end
    end
end))

-- The game never moves somebody else's person while they hold a pose, unless they are more than 3 tiles
-- off: they would sit next to the chair. So once the true place stands still, they glide there.
local steady, settledAt, settleFails = {}, 0, false
local function number(v) return tonumber(tostring(v)) end
local function settle()
    local seen = {}
    for id in pairs(BanditZombie.CacheLightB) do
        local zombie = BanditZombie.Cache[id]
        if zombie and zombie:isRemoteZombie() and zombie:isAlive() and zombie:isBumped() and not zombie:isOnFloor() then
            local info, old = getZombieInfo(zombie), steady[id]
            local x, y = number(info.RealX), number(info.RealY)
            if x and y then
                seen[id] = {x = x, y = y}
                if old and math.abs(old.x - x) < 0.05 and math.abs(old.y - y) < 0.05 and not E.Near(zombie, x, y) then E.Glide(zombie, x, y) end
            end
        end
    end
    steady = seen
end
if isClient() then
    Events.OnTick.Add(BWOTime.Wrap("people", function()
        local now = getTimestampMs()
        if settleFails or now - settledAt < 400 then return end
        settledAt = now
        local ok, err = pcall(settle)
        if not ok then settleFails = true; print("[BWO][ERR] settle: " .. tostring(err)) end
    end))
end

-- the actions ask for a pose, again and again while they last; the item in the hand stays with it
function E.Pose(zombie, anim, task)
    if not anim or anim == "" then return end
    anim = INSTEAD[anim] or anim
    local brain = BanditBrain.Get(zombie)
    local run = brain and E.running[brain.id]
    if run and run.shown and run.shown.anim == anim then
        if zombie:getBumpType() == anim then return end
    elseif run then run.shown = {anim = anim, item = task and task.item, left = task and task.left} end
    local shown = run and run.shown or {}
    local now = getTimestampMs()
    if run and (run.poseAt or 0) > now then return end          -- not more than twice a second: each one is sent to everybody
    if run then run.poseAt = now + 500 end
    local ok = E.Play(zombie, anim, math.max(BWOAnimOnce[anim] and 1500 or 5000, ((task and task.time or 0) + 60) * TICK), shown.item, shown.left)
    if ok then loose[zombie] = nil end
    if run and ok then run.playing = true end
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
    if not complete then glides[zombie] = nil end
    if run.playing then
        -- the next task mostly starts at once with another pose; without this they stand up in between
        if complete then loose[zombie] = {id = ProjectALife.Animations.current[zombie], at = getTimestampMs() + 700}
        else ProjectALife.Animations.clear(zombie) end
    end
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
    local run = {zombie = zombie, brain = brain, task = task, last = getTimestampMs(), started = getTimestampMs()}
    E.running[brain.id] = run
    if task.anim then
        E.Pose(zombie, task.anim, task)
        if run.playing and task.item and props[task.anim .. task.item .. (task.left and "l" or "r")] then task.item = nil end
    end
    local ok, err = pcall(action.onStart, zombie, task)
    if not ok then problem(task.action .. " start", err); finish(zombie, brain.id, false) end
end

-- something else is going on (a fight, a talk, running away): our task is over
local function interrupted(zombie)
    local data = zombie:getModData()
    if data.ProjectALifeBehaviorState and data.ProjectALifeBehaviorState ~= "idle" then return true end
    return data.ProjectALifeBehaviorIntent ~= nil and data.ProjectALifeBehaviorIntent ~= "bwo_task" and data.ProjectALifeBehaviorIntent ~= "bwo_wait"
end

-- whatever A-Life has them doing ends: the walk, the fight, the plan
function E.StopAll(zombie, data, now)
    local uid, P = data.ProjectALifeUID, ProjectALife
    pcall(function() P.Movement.stop(zombie) end)
    pcall(function() P.ActionLedger.cancelActor(uid, data.ProjectALifeGeneration, "bwo_down") end)
    pcall(function() P.DecisionLoop.states[uid] = {kind = "idle", intent = "bwo_down", cooldownUntilMs = now + 1500} end)
    pcall(function() P.AIFence.untarget(zombie) end)
end

-- somebody knocked down takes no new decisions: A-Life treats them like a badly hurt person
local lastDown = 0
Events.OnTick.Add(BWOTime.Wrap("people", function()
    local now = getTimestampMs()
    if now - lastDown < 500 then return end
    lastDown = now
    for id, one in pairs(BanditZombie.CacheLightB) do
        local zombie = one.brain and (one.brain.down or one.brain.held) and BanditZombie.Cache[id]
        if zombie and BanditUtils.IsController(zombie) then
            local data = zombie:getModData()
            if one.brain.down then
                one.brain.held = true
                if not one.brain.lying then E.StopAll(zombie, data, now) end
                E.LieDown(zombie, one.brain)
                data.ProjectALifeInjuryHoldUntilMs, data.ProjectALifeDownedUntilMs = now + 1500, now + 1500
            else
                one.brain.held, one.brain.lying = nil, nil
                data.ProjectALifeInjuryHoldUntilMs, data.ProjectALifeDownedUntilMs = nil, nil
                ProjectALife.Animations.clear(zombie)
                ProjectALife.Animations.apply(zombie, "get_up_back", true, 1500)
            end
        end
    end
end))

Events.OnTick.Add(BWOTime.Wrap("people", function()
    local now = getTimestampMs()
    for id, run in pairs(E.running) do
        local zombie, task = run.zombie, run.task
        local dt = now - run.last
        local look = now - (run.looked or 0) >= 200      -- asking A-Life who moves them is dear
        if dt < 60 and not task.nx and not task.lx then      -- 15 times a second is enough, there can be a hundred of them
        elseif not zombie:isAlive() or not zombie:getSquare() then E.running[id] = nil
        elseif look and not BanditUtils.IsController(zombie) then      -- another player's game moves them now
            E.running[id] = nil; run.brain.tasks = {}
            glides[zombie] = nil
            if run.playing then loose[zombie] = {id = ProjectALife.Animations.current[zombie], at = now} end
        elseif (run.seen or now - run.started > 600) and interrupted(zombie) then finish(zombie, id, false)
        else
            if look then run.looked = now end
            run.last = now
            task.time = task.time - dt / TICK
            local ok, over = pcall(ZombieActions[task.action].onWorking, zombie, task)
            if not ok then problem(task.action .. " work", over) end
            if not ok or over or task.time <= -60 then finish(zombie, id, ok) end
        end
    end
end))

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

function E.LieDown(zombie, brain)
    local now = getTimestampMs()
    if not brain.lying then brain.lying = now; finishAll(zombie, brain); E.Play(zombie, "Faint", 2500)
    elseif now - brain.lying > 2400 then E.Play(zombie, "Sleep", 200000) end
end

-- a companion who was knocked down lies there, whatever else is going on
function E.Lie(actor, zombie, context)
    local id = BWOLayer.IdOfUid(actor.uid)
    local brain = id and GetBanditClusterData(id)[id]
    if not brain then return nil end
    if not brain.down then return nil end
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
        for _, p in ipairs(BWOLayer.Players()) do
            if p:getUsername() == brain.masterName and BanditUtils.DistTo(p:getX(), p:getY(), zombie:getX(), zombie:getY()) > 3 then
                finishAll(zombie, brain)
                brain.stationary = false
                return context.startMovement(actor, zombie, {x = p:getX(), y = p:getY(), z = p:getZ()}, "bwo_join", {pace = "walk", tolerance = 2, timeoutMs = 15000, homeOk = true}) or wait(actor, context, "bwo_wait", 500)
            elseif p:getUsername() == brain.masterName then return wait(actor, context, "bwo_wait", 500) end
        end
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
                E.Glide(zombie, walk.x + 0.5, walk.y + 0.5)
                brain.stuck = 0
                return wait(actor, context, "bwo_wait", 400)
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
    -- a place somebody could not reach is closed to them for a minute: a few steps to the side, then they try again
    local goal, M = {x = task.x + 0.5, y = task.y + 0.5, z = task.z}, ProjectALife.Movement
    if M and M.goalRefused and M.goalRefused(actor.uid, goal, getTimestampMs()) then
        E.stats.detours = (E.stats.detours or 0) + 1
        for _ = 1, 6 do
            local square = getCell():getGridSquare(math.floor(zombie:getX()) + ZombRand(13) - 6, math.floor(zombie:getY()) + ZombRand(13) - 6, math.floor(zombie:getZ()))
            local side = square and square:isFree(false) and {x = square:getX() + 0.5, y = square:getY() + 0.5, z = square:getZ()}
            if side and not M.goalRefused(actor.uid, side, getTimestampMs()) then
                goal = side
                task.x, task.y, task.z = square:getX(), square:getY(), square:getZ()
                break
            end
        end
    end
    glides[zombie] = nil
    dropPose(zombie)
    local state, why = context.startMovement(actor, zombie, goal, "bwo_walk",
        {pace = PACE[task.walkType] or "walk", tolerance = 0.6, timeoutMs = 45000, homeOk = true})
    if state then E.stats.moves = E.stats.moves + 1; return state end
    E.stats.refused = E.stats.refused + 1
    E.why = E.why or {}
    local far = BanditUtils.DistTo(zombie:getX(), zombie:getY(), task.x, task.y)
    local key = tostring(why) .. " " .. tostring(brain.program.name) .. (far > 60 and " far" or far < 1 and " here" or "")
    E.why[key] = (E.why[key] or 0) + 1
    table.remove(brain.tasks, 1)
    return wait(actor, context, "bwo_wait", 1500 + ZombRand(1500))
end

function E.Register()
    local R = ProjectALife.ModuleRegistry
    if R.get("bwo") then return end
    local ok, why = R.register({id = "bwo", kind = "orders", priority = 20, evaluate = BWOTime.Wrap("think", E.Evaluate)})
    R.register({id = "bwo_down", kind = "orders", priority = 2, evaluate = E.Lie})
    print("[BWO] A-Life behaviour " .. tostring(ok) .. " " .. tostring(why or ""))
end
E.Register()
Events.OnGameStart.Add(E.Register)
if isServer() then Events.OnServerStarted.Add(E.Register) end
