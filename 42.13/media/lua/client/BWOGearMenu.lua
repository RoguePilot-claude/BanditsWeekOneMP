require "AABWOTime"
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

-- new clothes, for everybody who can see the follower
local function onServerCommand(module, command, args)
    if module ~= "BWOGear" or command ~= "Changed" then return end
    local brain = GetBanditClusterData(args.id)[args.id]
    if brain then brain.weapons, brain.clothing, brain.worn, brain.bag = args.weapons, args.clothing, args.worn, args.bag end
    local body = BanditZombie.Cache[args.id]
    if not body or not body:isAlive() then return end
    -- the game that moves the follower also counts their rounds
    if args.added and BanditUtils.IsController(body) then
        for slot, rounds in pairs(args.added) do ProjectALife.Weapons.addReserve(body, slot, rounds) end
    end
    local visuals, on = body:getItemVisuals(), {}
    for i = 0, visuals:size() - 1 do on[visuals:get(i):getItemType()] = true end
    for itemType, tint in pairs(args.worn or {}) do
        local item = not on[itemType] and instanceItem(itemType)
        if item and item:getVisual() then
            if tint.r then item:getVisual():setTint(ImmutableColor.new(tint.r, tint.g, tint.b, 1)) end
            visuals:add(item:getVisual())
        end
    end
    body:resetModelNextFrame()
end

Events.OnServerCommand.Add(onServerCommand)

-- followers this game moves: tell the server how many rounds are left
local told, lastTold, lastAll = {}, 0, 0
Events.OnTick.Add(BWOTime.Wrap("gearmenu", function()
    local now = getTimestampMs()
    if now - lastTold < 4000 or not isClient() then return end
    lastTold = now
    if now - lastAll > 30000 then lastAll, told = now, {} end       -- the server may have ignored one
    for id, one in pairs(BanditZombie.CacheLightB) do
        local body = one.brain and one.brain.masterName and BanditZombie.Cache[id]
        if body and BanditUtils.IsController(body) then
            local data = body:getModData()
            local a, b = tonumber(data.ProjectALifePrimaryAmmoUnits), tonumber(data.ProjectALifeSecondaryAmmoUnits)
            local text = tostring(a) .. "/" .. tostring(b)
            if (a or b) and told[id] ~= text then
                told[id] = text
                sendClientCommand(getPlayer(), "BWOGear", "Rounds", {id = id, primary = a, secondary = b})
            end
        end
    end
end))
