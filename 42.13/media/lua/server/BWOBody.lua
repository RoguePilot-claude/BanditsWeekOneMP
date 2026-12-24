require "BWOUtils"
require "BWOWeek"

-- How players feel. In multiplayer the server owns it: what only the client sets is lost again.
BWOBody = BWOBody or {}

BWOBody.Set = function(player, stat, value)
    player:getStats():set(stat, value)
    syncPlayerStats(player, SyncPlayerStatsPacket.getBitMaskForStat(stat))
end

BWOBody.Add = function(player, stat, more, most)
    local now = player:getStats():get(stat)
    if now < most then BWOBody.Set(player, stat, math.min(most, now + more)) end
end

BWOBody.Less = function(player, stat, less)
    local now = player:getStats():get(stat)
    if now > 0 then BWOBody.Set(player, stat, math.max(0, now - less)) end
end

local function wears(player, location, tag)
    local item = player:getWornItem(location)
    return item ~= nil and item:hasTag(tag)
end

BWOBody.Protected = function(player, gasOnly)
    if wears(player, ItemBodyLocation.FULL_SUIT_HEAD, ItemTag.HAZMAT_SUIT) then return true end
    local mask = wears(player, ItemBodyLocation.MASK_EYES, ItemTag.GAS_MASK)
    return mask and (gasOnly or wears(player, ItemBodyLocation.BOILERSUIT, ItemTag.HAZMAT_SUIT))
end

-- every two seconds, by the gas of the jets (BWOHarm)
BWOBody.Gas = function(player)
    if player:isGodMod() or BWOBody.Protected(player, true) then return end
    BWOBody.Add(player, CharacterStat.INTOXICATION, 6, 90)
    BWOBody.Add(player, CharacterStat.FOOD_SICKNESS, 3, 90)
end

local last = 0
local function fallout()
    if getTimestamp() - last < 2 then return end
    last = getTimestamp()
    local general = BWOGMD.Get().general
    local wa = general and general.nuked and general.wa or 0
    if wa < BWOWeek.FALLOUT or wa >= BWOWeek.FALLOUT_END then return end
    for _, player in ipairs(BWOUtils.GetAllPlayers()) do
        if player:isAlive() and player:getZ() >= 0 and not player:isGodMod() and BWOWeek.InNuke(player:getX(), player:getY()) and not BWOBody.Protected(player) then
            local factor = player:isOutside() and 2 or 1
            BWOBody.Add(player, CharacterStat.INTOXICATION, 2.2 * factor, 90)
            BWOBody.Add(player, CharacterStat.FOOD_SICKNESS, 0.2 * factor, 99)
        end
    end
end

if isServer() then
    Events.OnTick.Add(function()
        local ok, err = pcall(fallout)
        if not ok then last = getTimestamp() + 600; print("[BWO][ERR] fallout: " .. tostring(err)) end
    end)
end
