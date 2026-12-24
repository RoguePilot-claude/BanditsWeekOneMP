require "BWOFollowers"
require "BWOGunParts"

-- Followers wear and use what their leader gives them, and give back what they are asked for.
BWOGear = BWOGear or {}

local RANGE = 6
local ENOUGH = 300              -- rounds; nobody opens another box after that
local CARTON = 12               -- boxes

-- rounds in a box, by the name of the box; the rest have 20
local BOXES = {{"Bullets9mmBox", 50}, {"Bullets45Box", 50}, {"Bullets38Box", 50}, {"Bullets357Box", 50}, {"ShotgunShellsBox", 25},
    {"MarzGuns.9x19_Box", 50}, {"MarzGuns.45_Box", 50}, {"MarzGuns.38_Box", 50}, {"MarzGuns.357_Box", 50},
    {"MarzGuns.12Gauge_Box", 25}, {"MarzGuns.44_Box", 25}, {"MarzGuns.50_Box", 25}, {"MarzGuns.40mm_Box", 10}}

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

local function boxOf(gun)
    local item = gun.name and instanceItem(gun.name)
    local box = item and item:getAmmoBox()
    if not box then return nil end
    if not string.find(box, ".", 1, true) then box = item:getModule() .. "." .. box end
    if not getScriptManager():FindItem(box) then return nil end
    for _, entry in ipairs(BOXES) do
        if string.find(box, entry[1], 1, true) then return box, entry[2] end
    end
    return box, 20
end

local function spareRounds(gun)
    if gun.type == "mag" then return (gun.magCount or 0) * (gun.magSize or 0) + (gun.loose or 0) end
    return gun.ammoCount or 0
end

local function setSpare(gun, count)
    if gun.type ~= "mag" then
        gun.ammoCount = count
        return
    end
    -- the Bandits mod only knows full magazines: the last few rounds go straight into an empty gun
    if (gun.bulletsLeft or 0) <= 0 and count > 0 then
        gun.bulletsLeft = math.min(count, gun.magSize)
        gun.clipIn = true
        count = count - gun.bulletsLeft
    end
    gun.magCount = math.floor(count / gun.magSize)
    gun.loose = count % gun.magSize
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
        BWOGunParts.Fit(item, gun.parts)
        if worn[itemType] then item:setCondition(worn[itemType], false) end
        add(player, item)
        local rounds = roundsOf(gun)
        local spare = spareRounds(gun)
        local box, size = boxOf(gun)
        while box and spare >= size do
            add(player, instanceItem(box))
            spare = spare - size
        end
        for _ = 1, rounds and spare or 0 do add(player, instanceItem(rounds)) end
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
            gun.parts = BWOGunParts.Read(item)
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

-- loose rounds first, then loaded magazines, then boxes and cartons
local function giveAmmo(player, brain)
    local total = 0
    for _, slot in ipairs({"primary", "secondary"}) do
        local gun = brain.weapons[slot]
        local rounds = gun and gun.name and roundsOf(gun)
        if rounds then
            local box, size = boxOf(gun)
            local carton = box and string.gsub(box, "Box", "Carton") or nil
            local spare = spareRounds(gun)
            local before = spare
            local kinds = {
                {rounds, function() return 1 end},
                {gun.type == "mag" and gun.magName, function(item) return item:getCurrentAmmoCount() end},
                {box, function() return size end},
                {carton, function() return size * CARTON end},
            }
            for _, kind in ipairs(kinds) do
                if kind[1] then
                    local found = ArrayList.new()
                    player:getInventory():getAllEvalRecurse(function(item) return item:getFullType() == kind[1] and not item:isFavorite() end, found)
                    for i = 0, found:size() - 1 do
                        if spare >= ENOUGH then break end
                        local count = kind[2](found:get(i))
                        if count > 0 and remove(found:get(i)) then spare = spare + count end
                    end
                end
            end
            if spare > before then
                setSpare(gun, spare)
                total = total + spare - before
            end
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
