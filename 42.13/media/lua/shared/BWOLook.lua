require "AABWOTime"

-- The closest place of some kind around a person. 91 x 91 squares are too many for one frame, so everybody who
-- searches waits in a line and a few columns are done in each frame. Until then the last answer counts.
BWOLook = BWOLook or {}

local RANGE, COLUMNS = 45, 6
local entries, queue = {}, {}

-- test(square, x, y, z) says whether this is one. Returns the place or nil, and whether the first answer is still to come.
-- again: look anew at once, because the last place is of no use any more
BWOLook.Closest = function(key, x, y, z, every, test, again)
    local now = getTimestampMs()
    local e = entries[key]
    if not e then e = {nextAt = 0}; entries[key] = e end
    e.usedAt = now
    if again then e.place, e.known, e.nextAt = nil, false, 0 end
    if not e.column and now >= e.nextAt then
        e.x, e.y, e.z, e.every, e.test = math.floor(x), math.floor(y), math.floor(z), every, test
        e.column, e.best, e.found = -RANGE, math.huge, nil
        table.insert(queue, e)
    end
    return e.place, not e.known
end

local function step()
    local e = queue[1]
    for _ = 1, COLUMNS do
        if e.column > RANGE then break end
        local dx = e.column
        for dy = -RANGE, RANGE do
            local dist = dx * dx + dy * dy
            if dist < e.best then
                local square = getCell():getGridSquare(e.x + dx, e.y + dy, e.z)
                if square and e.test(square, e.x + dx, e.y + dy, e.z) then
                    e.best, e.found = dist, {x = e.x + dx, y = e.y + dy, z = e.z}
                end
            end
        end
        e.column = dx + 1
    end
    if e.column <= RANGE then return end
    table.remove(queue, 1)
    e.column, e.place, e.known, e.nextAt = nil, e.found, true, getTimestampMs() + e.every
end

local prunedAt = 0
Events.OnTick.Add(BWOTime.Wrap("look", function()
    if queue[1] then
        local ok, err = pcall(step)
        if not ok then
            local e = table.remove(queue, 1)
            e.column, e.known, e.nextAt = nil, true, getTimestampMs() + 10000
            print("[BWO][ERR] looking around: " .. tostring(err))
        end
    end
    local now = getTimestampMs()
    if now - prunedAt < 60000 then return end
    prunedAt = now
    for key, e in pairs(entries) do if not e.column and now - e.usedAt > 60000 then entries[key] = nil end end
end))
