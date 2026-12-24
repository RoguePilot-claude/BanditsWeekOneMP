require "BWOFollowers"

-- Followers wear and use what their leader gives them, and give back what they are asked for.
BWOGear = BWOGear or {}

local RANGE = 6
local MAX_ROUNDS = 200

local places
local function place(item)
    local location = item:getBodyLocation() or (instanceof(item, "InventoryContainer") and item:canBeEquipped())
    if not location then return nil end
    if not places then
        places = {}
        for _, name in pairs(BanditCompatibility.GetBodyLocationsOrdered()) do places["base:" .. string.lower(string.gsub(name, "_", ""))] = name end
    end
    local wanted = string.lower(string.gsub(tostring(location), "_", ""))
    return places[wanted] or places["base:" .. wanted]
end

local function add(player, item)
    local inventory = player:getInventory()
    item = inventory:AddItem(item)
    if item then sendAddItemToContainer(inventory, item) end
end

local function remove(item)
    local container = item:getContainer()
    if not container then return false end
    container:Remove(item)
    sendRemoveItemFromContainer(container, item)
    return true
end

local function roundsOf(gun)
    local item = gun.name and instanceItem(gun.name)
    return item and item:getAmmoType() and item:getAmmoType():getItemKey()
end

-- the things of a slot, as real items again
local function giveBack(player, brain, slot, key)
    local worn = brain.gearCondition or {}
    local itemType
    if slot == "clothing" then
        itemType = brain.clothing and brain.clothing[key]
        if not itemType then return nil end
        local item = instanceItem(itemType)
        if item then
            local tint = brain.tint and brain.tint[key]
            if tint and item:getVisual() then
                local color = BanditUtils.dec2rgb(tint)
                item:getVisual():setTint(ImmutableColor.new(color.r, color.g, color.b, 1))
            end
            if worn[itemType] then item:setCondition(worn[itemType], false) end
            add(player, item)
        end
        brain.clothing[key] = nil
        if brain.tint then brain.tint[key] = nil end
    elseif slot == "bag" then
        itemType = brain.bag and brain.bag.name
        local item = itemType and instanceItem(itemType)
        if not item then return nil end
        add(player, item)
        brain.bag = false
    elseif slot == "melee" then
        itemType = brain.weapons.melee
        if not itemType or itemType == "Base.BareHands" then return nil end
        local item = instanceItem(itemType)
        if item then
            if worn[itemType] then item:setCondition(worn[itemType], false) end
            add(player, item)
        end
        brain.weapons.melee = "Base.BareHands"
    elseif slot == "primary" or slot == "secondary" then
        local gun = brain.weapons[slot]
        itemType = gun and gun.name
        local item = itemType and instanceItem(itemType)
        if not item then return nil end
        local loaded = math.max(0, math.floor(gun.bulletsLeft or 0))
        if gun.type == "mag" and loaded > 0 then item:setContainsClip(true) end
        item:setCurrentAmmoCount(loaded)
        if worn[itemType] then item:setCondition(worn[itemType], false) end
        add(player, item)
        local rounds = roundsOf(gun)
        local spare = gun.type == "mag" and (gun.magCount or 0) * (gun.magSize or 0) or gun.ammoCount or 0
        for _ = 1, rounds and math.min(spare, MAX_ROUNDS) or 0 do add(player, instanceItem(rounds)) end
        brain.weapons[slot] = {bulletsLeft = 0, magCount = 0}
    end
    return itemType
end

local function give(player, brain, item)
    if item:isEquipped() or item:isBroken() then return "I can't use that." end
    local itemType = item:getFullType()
    local slot, key, new
    if instanceof(item, "HandWeapon") then
        if item:isRanged() then
            local gun = item:getAmmoType() and BanditWeapons.Make(itemType, 1)
            if not gun or not gun.type then return "I don't know how to use that." end
            slot = item:isTwoHandWeapon() and "primary" or "secondary"
            local loaded = item:getCurrentAmmoCount()
            if gun.type == "mag" and not item:isContainsClip() then loaded = 0 end
            gun.bulletsLeft = loaded
            gun.clipIn = gun.type == "mag" and loaded > 0 or gun.clipIn
            if gun.type == "mag" then gun.magCount = 0 else gun.ammoCount = 0 end
            new = function() brain.weapons[slot] = gun end
        else
            slot = "melee"
            new = function() brain.weapons.melee = itemType end
        end
    elseif instanceof(item, "InventoryContainer") then
        if not item:getInventory():isEmpty() then return "Empty it first, please." end
        local where = place(item)
        if where ~= "Back" and where ~= "Satchel" then return "I can't wear that." end
        slot = "bag"
        new = function() brain.bag = {name = itemType} end
    else
        key = item:getClothingItem() and place(item)
        if not key then return "I can't wear that." end
        slot = "clothing"
        local tint = item:getVisual() and item:allowRandomTint() and item:getVisual():getTint()
        new = function()
            brain.clothing = brain.clothing or {}
            brain.clothing[key] = itemType
            brain.tint = brain.tint or {}
            brain.tint[key] = tint and BanditUtils.rgb2dec(tint:getRedFloat(), tint:getGreenFloat(), tint:getBlueFloat()) or nil
        end
    end
    local condition = item:getCondition()
    if not remove(item) then return "I can't use that." end
    giveBack(player, brain, slot, key)
    new()
    brain.gearCondition = brain.gearCondition or {}
    brain.gearCondition[itemType] = condition
    return nil, true
end

local function giveAmmo(player, brain)
    local total = 0
    for _, slot in ipairs({"primary", "secondary"}) do
        local gun = brain.weapons[slot]
        local rounds = gun and gun.name and roundsOf(gun)
        if rounds then
            local found = ArrayList.new()
            player:getInventory():getAllEvalRecurse(function(item) return item:getFullType() == rounds end, found)
            local count = math.min(found:size(), MAX_ROUNDS)
            if gun.type == "mag" then
                if (gun.bulletsLeft or 0) <= 0 and count >= gun.magSize then gun.clipIn = true end
                count = count - count % gun.magSize
            end
            for i = 0, count - 1 do remove(found:get(i)) end
            if gun.type == "mag" then
                local mags = count / gun.magSize
                if mags > 0 and (gun.bulletsLeft or 0) <= 0 then
                    gun.bulletsLeft = gun.magSize
                    mags = mags - 1
                end
                gun.magCount = (gun.magCount or 0) + mags
            else
                gun.ammoCount = (gun.ammoCount or 0) + count
            end
            total = total + count
        end
    end
    return total
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOGear" or type(args) ~= "table" or not args.id then return end
    local cluster = GetBanditClusterData(args.id)
    local brain = cluster and cluster[args.id]
    if not brain or brain.masterName ~= player:getUsername() or brain.recycle or not brain.weapons then return end
    local body
    local zombies = getCell():getZombieList()
    for i = 0, zombies:size() - 1 do
        if BanditUtils.GetZombieID(zombies:get(i)) == args.id then body = zombies:get(i) end
    end
    if not body or not body:isAlive() or BanditUtils.DistTo(body:getX(), body:getY(), player:getX(), player:getY()) > RANGE then return end

    -- only the players see how much has been fired; never more than the server knows of
    for slot, left in pairs(type(args.ammo) == "table" and args.ammo or {}) do
        local gun = (slot == "primary" or slot == "secondary") and brain.weapons[slot]
        for _, key in ipairs({"bulletsLeft", "magCount", "ammoCount"}) do
            if gun and type(gun[key]) == "number" and type(left[key]) == "number" then gun[key] = math.max(0, math.min(gun[key], math.floor(left[key]))) end
        end
    end

    local text, changed
    if command == "Give" and args.item then
        local item = player:getInventory():getItemWithIDRecursiv(args.item)
        if not item then return end
        text, changed = give(player, brain, item)
        text = text or "Thanks, I'll use it."
    elseif command == "Take" and args.slot then
        changed = giveBack(player, brain, args.slot, args.key)
        text = changed and "Here you are." or nil
    elseif command == "Ammo" then
        local count = giveAmmo(player, brain)
        changed = count > 0
        text = changed and "Thanks, that's " .. count .. " rounds." or "You have nothing that fits my gun."
    end
    if changed then
        sendServerCommand("BWOGear", "Changed", {id = args.id, weapons = brain.weapons, clothing = brain.clothing, tint = brain.tint,
            bag = brain.bag, gearCondition = brain.gearCondition})
    end
    if text then sendServerCommand(player, "BWOTalk", "Say", {id = args.id, text = text}) end
end

if isServer() then Events.OnClientCommand.Add(onClientCommand) end
