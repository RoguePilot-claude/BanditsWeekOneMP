require "AABWOTime"
BWOLights = BWOLights or {}

BWOLights.tab = {}

BWOLights.Add = function(x, y, z, params)
    for _, light in ipairs(BWOLights.tab) do
        if light.x == x and light.y == y and light.z == z then
            light.state = nil       -- the place was loaded again: set it afresh
            return
        end
    end
    local data = {
        x = x, 
        y = y, 
        z = z, 
        params = params,
        upd = getTimestampMs()
    }
    table.insert(BWOLights.tab, data)
end

local getPower = function(x, y, z)
    local square = getCell():getGridSquare(x, y, -2)
    if square then
        local generator = square:getGenerator()
        if generator then
            return generator
        end
    end
    return nil
end

-- A switch makes the game look again at the power of everything within 20 tiles, so only the lights
-- near the player change, and never two in the same moment.
local NEAR, PAUSE_MS, LOOK_MS = 30, 60, 200
local switchedAt, lookedAt = 0, 0
local manageLights = function()
    if #BWOLights.tab == 0 then return end
    local nowMs, player = getTimestampMs(), getSpecificPlayer(0)
    if not player or nowMs - switchedAt < PAUSE_MS or nowMs - lookedAt < LOOK_MS then return end
    -- the map around a driver is loading: the lights wait until the car is slow again
    local car = player:getVehicle()
    if car and math.abs(car:getCurrentSpeedKmHour()) > 20 then return end
    local px, py = player:getX(), player:getY()
    local gameTime = getGameTime()
    local worldAgeHours = gameTime:getWorldAgeHours()
    local dayLengthMinutes = getSandboxOptions():getDayLengthMinutes()
    -- real seconds (a day has 24 hours and dayLengthMinutes real minutes): it was twelve times too fast, and each
    -- light made the game work out the power around it again every 0.8 seconds
    local worldAgeSeconds = math.floor(worldAgeHours * 60 * dayLengthMinutes / 24)

    for _, light in ipairs(BWOLights.tab) do
        if light.params.oscillator then
            local phase = light.params.oscillator
            local desiredState = worldAgeSeconds % phase < phase / 2
            if light.state ~= desiredState and math.abs(light.x - px) < NEAR and math.abs(light.y - py) < NEAR then
                local gen = getPower(light.x, light.y, light.z)
                if gen then
                    light.state = desiredState
                    if gen:isActivated() ~= desiredState then
                        gen:setActivated(desiredState)
                        switchedAt = nowMs
                        return
                    end
                end
            end
        end
    end
    lookedAt = nowMs        -- nothing to switch: look again a little later
end

Events.OnTick.Add(BWOTime.Wrap("lights", manageLights))