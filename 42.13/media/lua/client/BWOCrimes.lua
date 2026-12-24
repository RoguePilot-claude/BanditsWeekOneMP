require "AABWOTime"
require "BWOWitness"
require "BWOActions"
require "BWOItemTransfer"

-- Smaller crimes that people react to, as in the solo mod: breaking in, stealing cars and fuel, taking things
-- from homes, leaving a shop without paying, and pointing a weapon at somebody.
BWOCrimes = BWOCrimes or {}
BWOCrimes.LAST_HOUR = 110

local ILLEGAL = {ISSmashWindow = true, ISSmashVehicleWindow = true, ISHotwireVehicle = true, ISTakeGasolineFromVehicle = true}

local function lawful(player)
    local general = BWOGMD.Get().general
    return player and not player:isDead() and general and general.gameStarted and (general.wa or 0) <= BWOCrimes.LAST_HOUR
        and not BWOStories.Get().hostile and not player:isGhostMode()
end

-- somebody saw it: people get upset, police and guards act, and patrols may be called
BWOCrimes.Seen = function(player, radius, what)
    if not lawful(player) then return end
    -- carrying out a whole cupboard is one crime, not twenty
    local now = getTimestampMs()
    if now - (BWOCrimes.last or 0) < 10000 then return end
    BWOCrimes.last = now
    if BWOWitness.Minor(player, radius, true) then
        sendClientCommand(player, "BWOEmergency", "Crime", {x = player:getX(), y = player:getY(), witnessed = true, minor = true, what = what})
    end
end

BWOActions.OnDone(function(data)
    local player = data.character
    local action = data.action and data.action:getMetaType()
    if not action or not ILLEGAL[action] or not instanceof(player, "IsoPlayer") or not player:isLocalPlayer() then return end
    -- your own house is yours
    if action == "ISSmashWindow" and not data.vehiclePart then
        local at = data.window and data.window:getSquare()
        for dx = -1, 1 do
            for dy = -1, 1 do
                if at and BWOWeek.InHouse("homes", at:getX() + dx, at:getY() + dy) then return end
            end
        end
    end
    -- and so is a car you have the key of
    local car = data.vehicle or (data.vehiclePart and data.vehiclePart:getVehicle())
    if car and player:getInventory():haveThisKeyId(car:getKeyId()) then return end
    BWOCrimes.Seen(player, 18, action)
end)

-- things taken from other people's homes
local TRASH = {Trash = true, Garbage = true, Bin = true}
BWOActions.OnMoved(function(data, item)
    local player, from, to = data.character, data.srcContainer, data.destContainer
    if not player or not from or not to or not item or not player:isLocalPlayer() then return end
    if from:isInCharacterInventory(player) or not to:isInCharacterInventory(player) then return end
    local parent = from:getParent()
    local square = parent and not instanceof(parent, "IsoGameCharacter") and not instanceof(parent, "IsoDeadBody") and not instanceof(parent, "BaseVehicle") and parent:getSquare()
    local room = square and square:getRoom()
    if not room or square:getZ() < 0 or not BWORooms.IsResidential(room:getBuilding()) then return end
    if BWOWeek.InHouse("homes", square:getX(), square:getY()) or BWOWeek.InHouse("parties", square:getX(), square:getY()) then return end
    local sprite = parent:getSprite()
    local props = sprite and sprite:getProperties()
    if props and props:has("CustomName") and TRASH[props:get("CustomName")] then return end
    BWOCrimes.Seen(player, 15, "theft")
end)

-- leaving the shop with things that are not paid
local shop, outSince = nil, nil
local function shoplifting(player)
    if BWOItemTransfer.GetShoppingCartValue(player) <= 0 then outSince = nil; return end
    local square = player:getCurrentSquare()
    if not square then return end
    local area = BWOAreas.Find(square)
    if area and BWOAreas.IsShopping(area) then shop, outSince = area, nil; return end
    -- the back room, the car park in front: only really walking away counts
    local x, y = square:getX(), square:getY()
    if shop and x >= shop.x - 6 and x <= shop.x2 + 6 and y >= shop.y - 6 and y <= shop.y2 + 6 then outSince = nil; return end
    outSince = outSince or getTimestampMs()
    if getTimestampMs() - outSince < 6000 then return end
    outSince = nil
    BWOItemTransfer.PayShoppingCart(player)        -- the price tags come off, the things are yours now
    if lawful(player) then player:setHaloNote("You left without paying", 255, 120, 80, 250) end
    BWOCrimes.Seen(player, 22, "shoplifting")
end

-- pointing a gun is no crime while there is something to shoot at
local function defending(player)
    local zombie = BanditUtils.GetClosestZombieLocation(player)
    if zombie.dist and zombie.dist < 20 then return true end
    for _, light in pairs(BanditZombie.CacheLightB) do
        local b = light.brain
        if b and (b.hostile or b.hostileP) and BanditUtils.DistTo(light.x, light.y, player:getX(), player:getY()) < 20 then return true end
    end
    return false
end

local aiming, lastLook, lastShop = 0, 0, 0
Events.OnPlayerUpdate.Add(BWOTime.Wrap("crimes", function(player)
    if not player:isLocalPlayer() then return end
    local now = getTimestampMs()
    if now - lastShop > 3000 then
        lastShop = now
        local ok, err = pcall(shoplifting, player)
        if not ok then print("[BWO][ERR] shoplifting: " .. tostring(err)); lastShop = now + 600000 end
    end
    if now - lastLook < 500 then return end
    lastLook = now
    local weapon = player:isAiming() and player:getPrimaryHandItem()
    if not weapon or not weapon:IsWeapon() or not weapon:isRanged() or defending(player) then aiming = 0; return end
    aiming = aiming + 1
    -- a moment is an accident; after two seconds people run, after six the police mean it
    if aiming == 4 or aiming == 12 then
        if lawful(player) then
            BWOWitness.Minor(player, weapon:isTwoHandWeapon() and 12 or 8, aiming == 12, true)
        end
    end
end))
