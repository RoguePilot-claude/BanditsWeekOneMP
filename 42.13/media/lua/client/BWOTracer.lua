require "AABWOTime"
-- Tracer fire of jets and helicopters: short bright lines that fly on for a moment. Only to look at;
-- the damage is done by the server.
BWOTracer = BWOTracer or {}

local SPEED, LENGTH, LIFE = 90, 2.5, 450       -- tiles per second, tiles, ms
local MOST = 80
local shots = {}
local white

-- dir in degrees, 0 = east, 90 = south
BWOTracer.Add = function(x, y, z, dir)
    if #shots >= MOST then return end
    local a = dir * math.pi / 180
    table.insert(shots, {x = x, y = y, z = z or 0, dx = math.cos(a), dy = math.sin(a), at = getTimestampMs()})
end

local function draw()
    if #shots == 0 then return end
    local now = getTimestampMs()
    local renderer = getRenderer()
    white = white or getTexture("media/textures/mask_white.png")
    if not white then return end
    for i = #shots, 1, -1 do
        local s = shots[i]
        local age = now - s.at
        if age > LIFE then
            table.remove(shots, i)
        else
            local d = age / 1000 * SPEED
            local x, y = s.x + s.dx * d, s.y + s.dy * d
            local x2, y2 = x + s.dx * LENGTH, y + s.dy * LENGTH
            renderer:renderline(white, math.floor(isoToScreenX(0, x, y, s.z)), math.floor(isoToScreenY(0, x, y, s.z)),
                math.floor(isoToScreenX(0, x2, y2, s.z)), math.floor(isoToScreenY(0, x2, y2, s.z)), 1, 0.85, 0.4, 0.7 * (1 - age / LIFE))
        end
    end
end

local failed = false
Events.OnPreUIDraw.Add(BWOTime.Wrap("tracer", function()
    if failed then return end
    local ok, err = pcall(draw)
    if not ok then
        failed = true
        print("[BWO][ERR] tracer: " .. tostring(err))
    end
end))
