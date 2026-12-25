require "AABWOTime"
-- Looks through every square that loads for things that only exist on clients: traffic lights (the server
-- swaps the tiles) and cash machines. Hundreds of squares can load in one frame, so they wait in a line.
-- A square with nothing but a floor has neither.
local EACH_MS, AT_ONCE = 1, 25
local line, first, last = {}, 1, 0
local lights
BWOSquares = {waiting = function() return last - first + 1 end}

local function look(square)
    local objects = square:getObjects()
    if objects:size() < 2 then return end
    for i = 0, objects:size() - 1 do
        local sprite = objects:get(i):getSprite()
        local name = sprite and sprite:getName()
        if name then
            if lights[name] then BWOLights.Add(square:getX(), square:getY(), square:getZ(), {oscillator = 20}) end
            BWOScenes.Sprite(name, square)
        end
    end
end

local function onTick()
    if first > last then return end
    if not lights then
        lights = {}
        for _, new in pairs(BWOMap and BWOMap.trafficLights or {}) do lights[new] = true end
    end
    local stop = getTimestampMs() + EACH_MS
    repeat
        for i = first, math.min(last, first + AT_ONCE - 1) do
            local square = line[i]
            line[i], first = nil, i + 1
            local ok, err = pcall(look, square)
            if not ok and not BWOLights.failed then BWOLights.failed = true; print("[BWO][ERR] square: " .. tostring(err)) end
        end
    until first > last or getTimestampMs() >= stop
    if first > last then first, last = 1, 0 end
end

if isClient() then
    Events.LoadGridsquare.Add(function(square) last = last + 1; line[last] = square end)
    Events.OnTick.Add(BWOTime.Wrap("squareclient", onTick))
end
