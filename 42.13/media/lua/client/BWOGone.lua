require "AABWOTime"
-- Somebody was put away on purpose: a follower who got in a car, or a zombie before the outbreak. Without this the body stays on screen for a few
-- seconds after the brain is gone, as an ordinary zombie that people shoot at.
BWOGone = BWOGone or {}

local WATCH = 8000      -- ms; a late position update can bring the body back
local WATCH_BODY = 1500 -- ms; shorter, because the game uses these numbers again
local gone, bodies = {}, {}

BWOGone.Sweep = function()
    local now, any = getTimestampMs(), false
    for id, till in pairs(gone) do
        if now > till then gone[id] = nil else any = true end
    end
    for id, till in pairs(bodies) do
        if now > till then bodies[id] = nil else any = true end
    end
    if not any then return 0 end
    local removed = 0
    local zombies = getCell():getZombieList()
    for i = zombies:size() - 1, 0, -1 do
        local zombie = zombies:get(i)
        local id = BanditUtils.GetZombieID(zombie)
        local cluster = GetBanditClusterData(id)
        if gone[id] or (bodies[zombie:getOnlineID()] and not (cluster and cluster[id])) then
            zombie:removeFromWorld()
            zombie:removeFromSquare()
            removed = removed + 1
        end
    end
    return removed
end

local function onServerCommand(module, command, args)
    if module ~= "BWOGone" then return end
    if command == "Remove" and args.id then
        gone[args.id] = getTimestampMs() + WATCH
    elseif command == "Bodies" and args.ids then
        for _, id in pairs(args.ids) do bodies[id] = getTimestampMs() + WATCH_BODY end
    end
    BWOGone.Sweep()
end

Events.OnServerCommand.Add(onServerCommand)
local sweptAt = 0
Events.OnTick.Add(BWOTime.Wrap("gone", function()
    if getTimestampMs() - sweptAt < 100 then return end
    sweptAt = getTimestampMs()
    BWOGone.Sweep()
end))
