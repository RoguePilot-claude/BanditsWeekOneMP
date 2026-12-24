-- A-Life looks after every person in every frame. It can leave out frames for people who are calm or far away, but by
-- itself it starts that below 20 frames a second. Here it starts as soon as the game is not quite smooth. People who
-- fight, fall, were just hit, follow a player or stand next to one are always done in every frame.
BWOSmooth = BWOSmooth or {}

BWOSmooth.Start = function()
    local perf = ProjectALife and ProjectALife.Perf
    local b = perf and perf.budget
    if not perf or type(perf.pin) ~= "function" or type(b) ~= "table" or not b.fpsBelow then
        print("[BWO][WARN] this A-Life has no frame saver we know")
        return false
    end
    perf.pin("Low")
    b.fpsBelow, b.shareAbove = 56, 0.06         -- one step more below this many frames, if A-Life takes this share of them
    b.downFps, b.downShare = 1000, 0.03         -- and one step less only when it takes hardly anything
    b.upHoldMs = 2000
    b.nearN = 8                                 -- at the last step the nearest ones still get every frame
    print("[BWO] frame saver on")
    return true
end
Events.OnGameStart.Add(BWOSmooth.Start)

-- for the fps line: what A-Life itself takes in one frame, dearest part first
BWOSmooth.Text = function()
    local perf, probe = ProjectALife and ProjectALife.Perf, ProjectALife and ProjectALife.Profiler
    if not perf or not probe or not perf.budget then return "" end
    local text = " | alife " .. tostring(perf.tier()) .. " step " .. tostring(perf.budget.step)
    local live = probe.live()
    if live.on and live.frameMs then
        text = text .. " ms/frame " .. string.format("%.1f", live.frameMs)
        for i = 1, math.min(6, #live.rows) do text = text .. " " .. live.rows[i].name .. " " .. string.format("%.2f", live.rows[i].ms) end
    end
    return text
end
