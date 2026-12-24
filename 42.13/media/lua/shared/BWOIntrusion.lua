require "BWOWeek"
require "BWOStories"
require "BWORoomsWeek"

-- People at home or in a back room do not like strangers: first a warning, then some of them attack.
BWOIntrusion = BWOIntrusion or {}

BWOIntrusion.warning = 12     -- real seconds to leave
BWOIntrusion.pause = 90       -- before the same person complains again

local seen = {}

BWOIntrusion.IsPrivate = function(room)
    if BWORooms.IsShop(room) or BWORooms.IsRestaurant(room) or BWORooms.IsMedical(room) or BWORooms.IsEmpty(room) then return false end
    return BWORooms.IsResidential(room:getBuilding()) or BWORooms.IsStorage(room)
end

local function intruder(bandit)
    local square = bandit:getSquare()
    local building = square and square:getBuilding()
    if not building then return nil end
    local players = BanditPlayer.GetPlayers()
    for i = 0, players:size() - 1 do
        local player = players:get(i)
        if player and not BanditPlayer.IsGhost(player) and player:getSquare() and player:getSquare():getBuilding() == building then
            local room = player:getSquare():getRoom()
            local safehouse = SafeHouse.getSafeHouse(player:getSquare())
            local px, py = player:getX(), player:getY()
            if room and BWOIntrusion.IsPrivate(room) and not BWOWeek.InHouse("homes", px, py) and not BWOWeek.InHouse("parties", px, py) and not (safehouse and safehouse:playerAllowed(player))
                and BanditUtils.DistTo(bandit:getX(), bandit:getY(), player:getX(), player:getY()) < 20 and bandit:CanSee(player) then
                return player
            end
        end
    end
    return nil
end

-- tasks for somebody who notices an intruder, or nil
BWOIntrusion.Check = function(bandit, brain)
    if not brain then return nil end
    if BWOWeek.SymptomLevel(BWOGMD.Get().general.wa or 0) >= 3 or brain.hostileP then return nil end
    local now = getTimestamp()
    local player = intruder(bandit)
    if not player then return nil end
    -- every player gets a warning of their own
    local key = brain.id .. "/" .. player:getUsername()
    local s = seen[key]
    if s and now < s.quiet then s.last = now; return nil end
    -- somebody who left and came back is warned again first
    local back = s and now - (s.last or now) > 10
    if s then s.last = now end
    if not s or back or now > s.at + BWOIntrusion.pause then
        seen[key] = {at = now, quiet = 0, last = now}
        Bandit.Say(bandit, "DEFENDER_SPOTTED")
        bandit:addLineChatElement(BanditUtils.Choice({"What are you doing in here? Get out!", "Hey! You can't be in here!", "Who are you? Leave, now!"}), 1, 0.8, 0.2)
    elseif now > s.at + BWOIntrusion.warning then
        s.quiet = now + BWOIntrusion.pause
        s.at = now
        if math.abs(brain.id) % 3 == 0 and BWOWitness then
            BWOWitness.Change(bandit, brain, "Active", true, player)
            return {}
        end
        bandit:addLineChatElement(BanditUtils.Choice({"Please, just take what you want!", "I'm calling the police!", "Please don't hurt us..."}), 1, 0.8, 0.2)
        return nil
    end
    return {{action = "FaceLocation", anim = "Talk1", x = player:getX(), y = player:getY(), z = player:getZ(), time = 100}}
end
