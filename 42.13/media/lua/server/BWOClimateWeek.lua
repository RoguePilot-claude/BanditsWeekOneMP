require "BWOWeek"

-- Nuclear winter: after the bombs it gets colder every hour, and ash falls. The server sets the
-- weather through the admin values, which the game sends to every player.
local DROP, STEP = 60, 0.5
local active = false

local function offset(wa)
    if wa < BWOWeek.FALLOUT or wa >= BWOWeek.FALLOUT_END then return 0 end
    return -math.min(DROP, (wa - BWOWeek.FALLOUT + 1) * STEP, (BWOWeek.FALLOUT_END - wa) * STEP)
end

local function onMinute()
    local general = BWOGMD.Get().general
    if not general then return end
    local climate = getClimateManager()
    local temp, snow = climate:getClimateFloat(4), climate:getClimateBool(0)
    local wa = general.wa or 0
    local drop = general.nuked and BWOWeek.Option("NuclearWinter", true) and offset(wa) or 0
    if drop == 0 then
        if active then
            temp:setEnableAdmin(false)
            snow:setEnableAdmin(false)
            active = false
        end
        return
    end
    active = true
    local value = temp:getInternalValue() + drop
    temp:setEnableAdmin(true)
    temp:setAdminValue(value)
    local ash = wa < 190 or value < 0
    snow:setEnableAdmin(ash)
    if ash then snow:setAdminValue(true) end
end

if isServer() then Events.EveryOneMinute.Add(onMinute) end
