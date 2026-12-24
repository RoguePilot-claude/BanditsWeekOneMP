require "BWOUtils"

-- The more people there are, the fewer frames a player gets. Every game tells the server its frame
-- rate now and then; the busiest game decides how full the town may be.
BWOCrowd = BWOCrowd or {}
BWOCrowd.level = 0.75        -- share of the normal number of people

local LOW, GOOD = 0.7, 0.9   -- share of the frames that this player's game could show
local LEAST, MOST = 0.35, 1
local UNSEEN = 50            -- tiles; only people this far from every player are taken away
local PER_MINUTE = 6
local reports, changedAt = {}, 0

-- cap: the limit in this player's settings; somebody who chose 30 is not slow at 30
BWOCrowd.Report = function(name, fps, cap)
    fps, cap = tonumber(fps), tonumber(cap) or 60
    if not name or not fps or fps < 1 or fps > 1000 then return end
    local share = fps / math.max(20, math.min(60, cap))
    local old = reports[name]
    -- one bad moment does not count, two in a row do
    reports[name] = {fps = fps, share = share, low = share < LOW, twice = share < LOW and old ~= nil and old.low, at = getTimestamp()}
end

BWOCrowd.Minute = function()
    local now, worst = getTimestamp(), nil
    if now - changedAt < 30 then return end
    for name, r in pairs(reports) do
        if now - r.at > 90 then reports[name] = nil
        elseif not worst or r.share < worst.share then worst = r end
    end
    if not worst then return end
    changedAt = now
    local old = BWOCrowd.level
    if worst.twice then BWOCrowd.level = math.max(LEAST, old - (worst.share < 0.5 and 0.15 or 0.08))
    elseif worst.share >= GOOD then BWOCrowd.level = math.min(MOST, old + 0.03) end
    if old ~= BWOCrowd.level then print("[BWO] crowd " .. math.floor(old * 100 + 0.5) .. "% -> " .. math.floor(BWOCrowd.level * 100 + 0.5) .. "%, lowest fps " .. worst.fps) end
end

-- too many people around this player: the ones nobody can see go home
BWOCrowd.Thin = function(people, players, player, count)
    local left = math.min(count, PER_MINUTE)
    for i = #people, 1, -1 do
        if left <= 0 then return end
        local p = people[i]
        if p.id and not (p.brain and (p.brain.masterName or p.brain.angryAt)) and BanditUtils.DistTo(p.x, p.y, player:getX(), player:getY()) < 70 then
            local seen = false
            for k = 1, #players do
                if BanditUtils.DistTo(p.x, p.y, players[k]:getX(), players[k]:getY()) < UNSEEN then seen = true end
            end
            if not seen then
                BWOLayer.Remove(p.id)
                table.remove(people, i)
                left = left - 1
            end
        end
    end
end
