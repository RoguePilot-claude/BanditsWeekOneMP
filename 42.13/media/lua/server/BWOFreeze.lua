-- a line in the server's log whenever the server stood still, and how much of that was us
if not isServer() then return end
local last, saidAt, ours, kept = nil, 0, 0, 0

Events.OnTick.Add(function()
    local now = getTimestampMs()
    if last and now - last > 300 then
        kept = kept + 1
        if now - saidAt > 5000 then
            local alife = ProjectALife and ProjectALife.SquareLoad
            print("[BWO] server stood still for " .. now - last .. " ms, ours " .. BWOTime.all - ours .. ", stops since the last line " .. kept ..
                ", squares waiting " .. BWOSquareLine.Waiting() .. " and " .. (alife and alife.count or 0) .. ", ms:" .. BWOTime.Text())
            saidAt, kept = now, 0
        end
    end
    last, ours = now, BWOTime.all
    BWOTime.frame = {}
end)
