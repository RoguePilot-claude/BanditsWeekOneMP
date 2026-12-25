-- parts of a brain that changed, sent by the server; and a short report of how our people are doing
Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "BWOLayer" or command ~= "Part" then return end
    local brain = GetBanditClusterData(args.id)[args.id]
    if not brain then return end
    local changed = args.program and brain.program and brain.program.name ~= args.program.name
    for k, v in pairs(args) do
        if k == "program" then brain.sentProgram = v.name end
        if k ~= "id" and not (k == "program" and brain.program and brain.program.name == v.name) then brain[k] = v end
    end
    -- ordered or frightened by another player: do not finish the old work first
    local body = changed and BanditZombie.Cache[args.id]
    if body and BanditUtils.IsController(body) then Bandit.ClearTasks(body) end
end)
local last, frames = 0, 0
local lastFrame, longest, over50, over100 = 0, 0, 0, 0
local seen, came, went, drove = {}, 0, 0, false
local oursBefore, cameBefore, saidAt = 0, 0, 0
Events.OnTick.Add(function()
    local now = getTimestampMs()
    frames = frames + 1
    local ms = lastFrame > 0 and now - lastFrame or 0
    lastFrame = now
    if ms > longest then longest = ms end
    if ms > 50 then over50 = over50 + 1 end
    if ms > 100 then over100 = over100 + 1 end
    -- people who got or lost a body; the list is a new one after every look around (twice a second)
    local around = BanditZombie.CacheLightB
    if around ~= seen then
        for id in pairs(around) do if not seen[id] then came = came + 1 end end
        for id in pairs(seen) do if not around[id] then went = went + 1 end end
        seen = around
        drove = drove or getPlayer() ~= nil and getPlayer():getVehicle() ~= nil
    end
    -- a single long frame: was it us?
    if ms > 60 and now - saidAt > 1000 and getPlayer() then
        saidAt = now
        local car, fresh = getPlayer():getVehicle(), BWOSquares and BWOSquares.waiting() or 0
        local parts = ""
        for name, spent in pairs(BWOTime.frame) do if spent >= 3 then parts = parts .. " " .. name .. " " .. spent end end
        print("[BWO] long frame " .. ms .. " ms, ours " .. BWOTime.all - oursBefore .. parts .. ", new people " .. came - cameBefore .. ", driving " .. tostring(car ~= nil and not car:isStopped()) .. ", squares waiting " .. fresh)
    end
    oursBefore, cameBefore = BWOTime.all, came
    BWOTime.frame = {}
    if now - last < 30000 or not getPlayer() then return end
    local fps = last > 0 and math.floor(frames * 1000 / (now - last) + 0.5) or nil
    last, frames = now, 0
    local people, s = 0, BWOEngine.stats
    for _ in pairs(BanditZombie.CacheLightB) do people = people + 1 end
    local cars, bodies = BWOFakeVehicle and #BWOFakeVehicle.tab or 0, getCell():getZombieList():size()
    local text = "fps " .. tostring(fps) .. " longest " .. longest .. " over50 " .. over50 .. " over100 " .. over100 .. " cars " .. cars .. " drawn " .. (BWOFakeVehicle and BWOFakeVehicle.drawn or 0) .. " bodies " .. bodies .. " people " .. people .. " asked " .. s.asked .. " walks " .. s.moves .. " refused " .. s.refused .. " tasks " .. s.tasks .. " errors " .. s.errors .. " anim refused " .. tostring(s.animRefused) .. " " .. tostring(s.animWhy) .. " | ms:" .. BWOTime.Text()
    local ok, more = pcall(function() return BWOSmooth.Text() end)
    if ok then text = text .. more end
    text = text .. " | came " .. came .. " went " .. went .. " driving " .. tostring(drove)
    came, went, drove, cameBefore = 0, 0, false, 0
    longest, over50, over100 = 0, 0, 0
    if BWOFakeVehicle then BWOFakeVehicle.drawn = 0 end
    print("[BWO] " .. text)
    if isClient() then sendClientCommand(getPlayer(), "BWOLayer", "Stats", {text = text, fps = fps, cap = getPerformance():isFramerateUncapped() and 60 or getPerformance():getFramerate()}) end
end)
