require "BWOTalk"

-- The gear part of the talk menu, and showing what somebody has changed into.
BWOGearMenu = BWOGearMenu or {}

local function send(player, command, args)
    local bandit = BanditZombie.GetInstanceById(args.id)
    local brain = bandit and BanditBrain.Get(bandit)
    args.ammo = {}
    for _, slot in ipairs({"primary", "secondary"}) do
        local gun = brain and brain.weapons and brain.weapons[slot]
        if gun then args.ammo[slot] = {bulletsLeft = gun.bulletsLeft, magCount = gun.magCount, ammoCount = gun.ammoCount} end
    end
    sendClientCommand(player, "BWOGear", command, args)
end

local function label(itemType)
    local item = getScriptManager():FindItem(itemType)
    return item and item:getDisplayName() or itemType
end

local function sub(context, parent, text)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(parent:addOption(text), menu)
    return menu
end

BWOGearMenu.Fill = function(player, context, menu, brain)
    local id = brain.id
    local gear = sub(context, menu, "Change gear")

    local take = sub(context, gear, "Take back")
    local weapons, count = brain.weapons or {}, 0
    for _, slot in ipairs({"primary", "secondary"}) do
        if weapons[slot] and weapons[slot].name then
            take:addOption(label(weapons[slot].name), player, send, "Take", {id = id, slot = slot})
            count = count + 1
        end
    end
    if weapons.melee and weapons.melee ~= "Base.BareHands" then
        take:addOption(label(weapons.melee), player, send, "Take", {id = id, slot = "melee"})
        count = count + 1
    end
    if brain.bag and brain.bag.name then
        take:addOption(label(brain.bag.name), player, send, "Take", {id = id, slot = "bag"})
        count = count + 1
    end
    for key, itemType in pairs(brain.clothing or {}) do
        take:addOption(label(itemType), player, send, "Take", {id = id, slot = "clothing", key = key})
        count = count + 1
    end
    if count == 0 then take:addOption("Nothing").notAvailable = true end

    local lists = {{name = "Give weapon", items = {}}, {name = "Give clothes or bag", items = {}}}
    local found = ArrayList.new()
    player:getInventory():getAllEvalRecurse(function(item)
        if item:isEquipped() or item:getAttachedSlot() > -1 or item:isFavorite() or item:isBroken() then return false end
        return instanceof(item, "HandWeapon") or item:getClothingItem() ~= nil or (instanceof(item, "InventoryContainer") and item:canBeEquipped() ~= nil)
    end, found)
    for i = 0, found:size() - 1 do
        local item = found:get(i)
        table.insert(lists[instanceof(item, "HandWeapon") and 1 or 2].items, item)
    end
    for _, list in ipairs(lists) do
        local give = sub(context, gear, list.name)
        for _, item in ipairs(list.items) do give:addOption(item:getDisplayName(), player, send, "Give", {id = id, item = item:getID()}) end
        if #list.items == 0 then give:addOption("Nothing in your bags").notAvailable = true end
    end
    if (weapons.primary and weapons.primary.name) or (weapons.secondary and weapons.secondary.name) then
        gear:addOption("Give ammo", player, send, "Ammo", {id = id})
    end
end

local function onServerCommand(module, command, args)
    if module ~= "BWOGear" or command ~= "Changed" then return end
    local bandit = BanditZombie.GetInstanceById(args.id)
    local cluster = GetBanditClusterData(args.id)
    local known = cluster and cluster[args.id]
    local brain = bandit and BanditBrain.Get(bandit)
    for _, target in ipairs({known or {}, brain or {}}) do
        target.weapons, target.clothing, target.tint, target.bag, target.gearCondition = args.weapons, args.clothing, args.tint, args.bag, args.gearCondition
    end
    if not bandit or not brain or not bandit:isAlive() then return end
    -- empty hands: the Bandits mod takes the right weapon when it is needed
    Bandit.ClearTasks(bandit)
    bandit:setPrimaryHandItem(nil)
    bandit:setSecondaryHandItem(nil)
    bandit:setVariable("BanditPrimary", "")
    bandit:setVariable("BanditPrimaryType", "")
    bandit:setVariable("BanditSecondary", "")
    bandit:resetEquippedHandsModels()
    Bandit.ApplyClothing(bandit, brain)
    Bandit.ApplyAttachments(bandit, brain)
end

Events.OnServerCommand.Add(onServerCommand)
