-- When somebody drives, thousands of squares load in one moment, and every mod looks at every one of them right
-- then: the server stood still for a second or two each time. Looks that can wait a moment go through this line
-- instead and are done a few milliseconds at a time. The other mods are not asked about a square with nothing but a floor.
-- This file has to come before the others, so that it sees them ask for the event.
require "AABWOTime"
BWOSquareLine = BWOSquareLine or {looks = {}, every = {}, from = {}}

local L = BWOSquareLine
-- mods whose looks only search for their own furniture and tell the players about every change themselves
local CAN_WAIT = {"KentuckyCannabis"}
local EACH_TICK = isServer() and 15 or 2        -- milliseconds; the server has 10 ticks a second, a game 60
local line, first, last = {}, 1, 0
local fails = 0

L.Add = function(look) table.insert(L.looks, look) end
L.AddEvery = function(look) table.insert(L.every, look) end      -- bare floors too
L.Waiting = function() return last - first + 1 end

local event = Events.LoadGridsquare
local add, remove = event.Add, event.Remove
event.Add = function(look)
    local ok, file = pcall(getFilenameOfClosure, look)
    if ok and type(file) == "string" then
        for _, name in ipairs(CAN_WAIT) do
            if string.find(file, name, 1, true) then L.Add(look); table.insert(L.from, string.match(file, "([^/\\]+)$") or file); return end
        end
    end
    return add(look)
end
event.Remove = function(look)
    for i = #L.looks, 1, -1 do if L.looks[i] == look then table.remove(L.looks, i); return end end
    return remove(look)
end

add(function(square) last = last + 1; line[last] = square end)

local function ask(looks, square)
    for i = 1, #looks do
        local ok, err = pcall(looks[i], square)
        if not ok then
            fails = fails + 1
            if fails <= 5 then print("[BWO][ERR] look at a square: " .. tostring(err)) end
        end
    end
end

local function lookAt(square)
    if not square:getChunk() then return end        -- gone again
    ask(L.every, square)
    if square:getObjects():size() > 1 then ask(L.looks, square) end
end

L.Tick = function()
    if first > last then return end
    local stop = getTimestampMs() + (last - first > 20000 and EACH_TICK * 2 or EACH_TICK)
    while first <= last do
        for _ = 1, 20 do
            local square = line[first]
            if first > last then break end
            line[first], first = nil, first + 1
            if square then lookAt(square) end
        end
        if getTimestampMs() >= stop then break end
    end
    if first > last then first, last = 1, 0 end
end
Events.OnTick.Add(BWOTime.Wrap("squares", L.Tick))

-- A-Life has a line like this too, but only for 4096 squares: all the others were looked at right when they load.
-- Its line is a ring, so its size may only change while nothing is in it.
local function longerLine()
    local alife = ProjectALife and ProjectALife.SquareLoad
    if not alife or not alife.capacity or alife.capacity >= 200000 or alife.count ~= 0 then return end
    alife.head, alife.tail, alife.capacity = 1, 1, 200000
    if isServer() then alife.baseBudgetMs = 12 end
end
Events.OnGameBoot.Add(longerLine)
Events.OnInitGlobalModData.Add(longerLine)
Events.OnTick.Add(longerLine)
