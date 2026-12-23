require "BWOClientEvents"
require "BWOWeek"

-- Client side of the full week: effects sent by the server, and the lasting state
-- (power, fallout) that is read from synced mod data, so late joiners get it too.

BWOClientEvents.Marker = function(params)
    if not params.cx or not params.cy or not params.icon then return end
    if not SandboxVars.Bandits.General_ArrivalIcon then return end
    BanditEventMarkerHandler.set(getRandomUUID(), params.icon, params.time or 3600, params.cx, params.cy,
        {r = params.r or 1, g = params.g or 0, b = params.b or 0}, params.desc or "")
end

BWOClientEvents.Nuke = function(params)
    local player = getSpecificPlayer(0)
    if not player then return end
    BWOTex.tex = getTexture("media/textures/mask_white.png")
    BWOTex.speed = 0.018
    BWOTex.mode = "full"
    BWOTex.alpha = 3
    player:playSound("DOKaboom")
    if player:getZ() >= 0 and not player:isGodMod() then player:SetOnFire() end
end

BWOClientEvents.NukeDist = function(params)
    local player = getSpecificPlayer(0)
    if not player then return end
    BWOTex.tex = getTexture("media/textures/mask_white.png")
    BWOTex.speed = 0.05
    BWOTex.mode = "full"
    BWOTex.alpha = 1.1
    player:playSound("BWOKaboomDist")
    for id, _ in pairs(BanditZombie.CacheLightB) do
        local bandit = BanditZombie.GetInstanceById(id)
        if bandit then Bandit.Say(bandit, "STREETCHATFINAL") end
    end
end

local function hasTag(player, location, tag)
    local item = player:getWornItem(location)
    return item and item:hasTag(tag)
end

local function isProtected(player)
    if hasTag(player, ItemBodyLocation.FULL_SUIT_HEAD, ItemTag.HAZMAT_SUIT) then return true end
    return hasTag(player, ItemBodyLocation.BOILERSUIT, ItemTag.HAZMAT_SUIT) and hasTag(player, ItemBodyLocation.MASK_EYES, ItemTag.GAS_MASK)
end

local appliedPower = nil

local function everyOneMinute()
    local general = BWOGMD.Get().general
    if not general then return end

    if general.power ~= nil and general.power ~= appliedPower then
        BWOWeek.ApplyPower(general.power)
        appliedPower = general.power
    end
end

local tick = 0
local function fallout(player)
    tick = tick + 1
    if tick % 16 ~= 0 or not player:isLocalPlayer() then return end
    local general = BWOGMD.Get().general
    if not general or not general.nuked then return end
    local wa = general.wa or 0
    if wa < BWOWeek.FALLOUT or wa >= BWOWeek.FALLOUT_END then return end
    if player:getZ() < 0 or not BWOWeek.InNuke(player:getX(), player:getY()) then return end

    local outside = player:isOutside()
    BWOTex.tex = getTexture("media/textures/fallout.png")
    BWOTex.speed = 0.0005
    BWOTex.mode = "full"
    BWOTex.alpha = math.min(BWOTex.alpha + 0.02, outside and 0.4 or 0.3)

    if isProtected(player) then return end
    local factor = outside and 2 or 1
    local stats = player:getStats()
    local sick = stats:get(CharacterStat.FOOD_SICKNESS)
    local drunk = stats:get(CharacterStat.INTOXICATION)
    if sick < 160 then stats:set(CharacterStat.FOOD_SICKNESS, sick + 0.025 * factor) end
    if drunk < 90 then stats:set(CharacterStat.INTOXICATION, drunk + 0.3 * factor) end
end

Events.EveryOneMinute.Remove(everyOneMinute)
Events.EveryOneMinute.Add(everyOneMinute)
Events.OnPlayerUpdate.Remove(fallout)
Events.OnPlayerUpdate.Add(fallout)

-- the server swaps the traffic light tiles; the light itself only exists on clients
local function trafficLight(square)
    if not isClient() or not BWOMap or not BWOMap.trafficLights then return end
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local sprite = objects:get(i):getSprite()
        local name = sprite and sprite:getName()
        if name then
            for _, new in pairs(BWOMap.trafficLights) do
                if name == new then
                    BWOLights.Add(square:getX(), square:getY(), square:getZ(), {oscillator = 20})
                    return
                end
            end
        end
    end
end

Events.LoadGridsquare.Remove(trafficLight)
Events.LoadGridsquare.Add(trafficLight)
