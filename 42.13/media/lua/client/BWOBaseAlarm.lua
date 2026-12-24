require "AABWOTime"
require "BWOClientEvents"
require "BWOWeek"

-- Red lights and an alarm in the military base for as long as the bombs can still be stopped.
local places = {{5572, 12489, 0}, {5575, 12473, 0}, {5562, 12464, 0}, {5556, 12446, -16}}
local LENGTH = 2460
local playing = {}
local tick = 0

local function silence(i)
    if playing[i] then
        playing[i].emitter:stopSound(playing[i].id)
        playing[i] = nil
    end
end

local function onTick()
    tick = tick + 1
    if tick % 8 ~= 0 then return end
    local player = getSpecificPlayer(0)
    if not player then return end
    local px, py = player:getX(), player:getY()
    if math.abs(px - 5565) > 90 or math.abs(py - 12470) > 90 or not BWOWeek.CanStopNukes() then
        for i = 1, #places do silence(i) end
        return
    end
    local now = getTimestampMs()
    for i, p in ipairs(places) do
        if not playing[i] or now - playing[i].start > LENGTH then
            silence(i)
            if getCell():getGridSquare(p[1], p[2], p[3]) then
                local emitter = getWorld():getFreeEmitter(p[1], p[2], p[3])
                playing[i] = {emitter = emitter, id = BWOLayer.SoundHere(emitter, "ZSBuildingBaseAlert"), start = now}
                getCell():addLamppost(IsoLightSource.new(p[1], p[2], p[3], 1, 0, 0, 12, 10))
            end
        end
    end
end

BWOClientEvents.NukesStopped = function(params)
    local player = getSpecificPlayer(0)
    if not player then return end
    BWOLayer.SoundOn(player, "ZSCompSuccess")
    player:addLineChatElement(tostring(params.name or "Somebody") .. " has disabled the launch sequence. The bombs will not fall.", 0.4, 1, 0.4)
end

Events.OnTick.Remove(onTick)
Events.OnTick.Add(BWOTime.Wrap("basealarm", onTick))
