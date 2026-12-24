require "BWOFollowers"
-- Followers wear and use what their leader gives them, and give it back. In the A-Life version these are the real items:
-- they sit in the follower's own bag, so parts, rounds and wear stay as they are.
BWOGear = BWOGear or {}
BWOGear.gaveAt = {}
local RANGE, ENOUGH, CARTON = 6, 300, 12
local BOXES = {{"Bullets9mmBox", 50}, {"Bullets45Box", 50}, {"Bullets38Box", 50}, {"Bullets357Box", 50}, {"ShotgunShellsBox", 25},
    {"MarzGuns.9x19_Box", 50}, {"MarzGuns.45_Box", 50}, {"MarzGuns.38_Box", 50}, {"MarzGuns.357_Box", 50},
    {"MarzGuns.12Gauge_Box", 25}, {"MarzGuns.44_Box", 25}, {"MarzGuns.50_Box", 25}, {"MarzGuns.40mm_Box", 10}}

local function move(from, to, item)
    from:Remove(item); sendRemoveItemFromContainer(from, item)
    to:AddItem(item); sendAddItemToContainer(to, item)
end
local function remove(item)
    local c = item:getContainer()
    if not c then return false end
    c:Remove(item); sendRemoveItemFromContainer(c, item)
    return true
end
local function held(shell, itemType) return shell:getInventory():getFirstType(itemType) end
local function send(brain, added) sendServerCommand("BWOGear", "Changed", {id = brain.id, weapons = brain.weapons, clothing = brain.clothing, worn = brain.worn, bag = brain.bag, added = added}) end

-- the first time somebody joins: what do they have on them
function BWOGear.Learn(brain)
    local shell = ProjectALife.Companions.shellOf("bwo:" .. brain.id)
    if not shell or brain.learned then return end
    brain.learned, brain.weapons, brain.clothing = true, {}, {}
    local worn = shell:getWornItems()
    for i = 0, worn:size() - 1 do
        local item = worn:getItemByIndex(i)
        if item then brain.clothing[tostring(ProjectALife.ProfileHydrator.wornLocation(item))] = item:getFullType() end
    end
    local items = shell:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local item = items:get(i)
        if instanceof(item, "HandWeapon") then
            local slot = item:isRanged() and (item:isTwoHandWeapon() and "primary" or "secondary") or "melee"
            if slot == "melee" then brain.weapons.melee = brain.weapons.melee or item:getFullType()
            else brain.weapons[slot] = brain.weapons[slot] or {name = item:getFullType()} end
        end
    end
    send(brain)
end

-- the list A-Life dresses the body from, for everybody and again later
function BWOGear.Listed(shell, item)
    local data, itemType = shell:getModData(), item:getFullType()
    local types, tints = {}, {}
    for i, t in ipairs(data.ProjectALifeClothingTypes or {}) do types[i] = t; tints[i] = data.ProjectALifeClothingTints and data.ProjectALifeClothingTints[i] or "" end
    for _, t in ipairs(types) do if t == itemType then return end end
    local tint = item:getVisual() and item:getVisual():getTint()
    table.insert(types, itemType)
    table.insert(tints, tint and string.format("%.3f,%.3f,%.3f", tint:getRedFloat(), tint:getGreenFloat(), tint:getBlueFloat()) or "")
    data.ProjectALifeClothingTypes, data.ProjectALifeClothingTints = types, tints
end

-- everybody near has to see new clothes; A-Life only tells them about clothes coming off
local function wear(shell, brain, item)
    if not ProjectALife.ProfileHydrator.wear(shell, item) then return false end
    BWOGear.Listed(shell, item)
    local tint = item:getVisual() and item:getVisual():getTint()
    brain.worn = brain.worn or {}
    brain.worn[item:getFullType()] = tint and {r = tint:getRedFloat(), g = tint:getGreenFloat(), b = tint:getBlueFloat()} or {}
    return true
end

local function takeBack(player, shell, brain, slot, key)
    local itemType
    if slot == "clothing" then itemType = brain.clothing and brain.clothing[key]
    elseif slot == "melee" then itemType = brain.weapons and brain.weapons.melee
    else itemType = brain.weapons and brain.weapons[slot] and brain.weapons[slot].name end
    if not itemType then return nil end
    local item = held(shell, itemType)
    if not item then
        -- clothes somebody was made with are only a picture on them
        item = slot == "clothing" and instanceItem(itemType) or nil
        if not item then return nil end
        shell:getInventory():AddItem(item)
    end
    if slot == "clothing" then
        ProjectALife.CompanionGear.strip(shell, itemType, held(shell, itemType) and item or nil)
        ProjectALife.CompanionGear.strip(shell, itemType)
        ProjectALife.CompanionGear.broadcast(shell, "bwo:" .. brain.id, {itemType})
        brain.clothing[key] = nil
        if brain.worn then brain.worn[itemType] = nil end
    elseif slot == "melee" then brain.weapons.melee = nil
    else
        brain.weapons[slot] = nil
        local name = slot == "primary" and "ProjectALifePrimaryAmmoUnits" or "ProjectALifeSecondaryAmmoUnits"
        local rounds, data = item:getAmmoType() and item:getAmmoType():getItemKey(), shell:getModData()
        for _ = 1, rounds and math.min(ENOUGH, math.floor(tonumber(data[name]) or 0)) or 0 do
            local round = player:getInventory():AddItem(rounds)
            if round then sendAddItemToContainer(player:getInventory(), round) end
        end
        data[name] = 0
    end
    move(shell:getInventory(), player:getInventory(), item)
    ProjectALife.CompanionGear.removed("bwo:" .. brain.id, shell, shell:getInventory(), {item})
    return itemType
end

local function give(player, shell, brain, item)
    if item:isEquipped() or item:isBroken() then return "I can't use that." end
    local uid, itemType, slot, key = "bwo:" .. brain.id, item:getFullType(), nil, nil
    if instanceof(item, "HandWeapon") then
        slot = item:isRanged() and (item:isTwoHandWeapon() and "primary" or "secondary") or "melee"
    elseif instanceof(item, "InventoryContainer") and not item:getInventory():isEmpty() then return "Empty it first, please."
    else
        key = ProjectALife.ProfileHydrator.wornLocation(item)
        if not key then return "I can't wear that." end
        slot, key = "clothing", tostring(key)
    end
    brain.weapons, brain.clothing = brain.weapons or {}, brain.clothing or {}
    takeBack(player, shell, brain, slot, key)
    move(item:getContainer(), shell:getInventory(), item)
    ProjectALife.CompanionGear.given(uid, shell:getInventory(), {item})
    if slot == "clothing" then
        if not wear(shell, brain, item) then
            move(shell:getInventory(), player:getInventory(), item)
            ProjectALife.CompanionGear.removed(uid, shell, shell:getInventory(), {item})
            return "I can't wear that.", true
        end
        ProjectALife.Companions.write(uid, function(r) r.memory.outfitPinned = true end)
        brain.clothing[key] = itemType
    else
        if slot == "melee" then brain.weapons.melee = itemType else brain.weapons[slot] = {name = itemType} end
        ProjectALife.Weapons.select(shell, item, slot)
    end
    return nil, true
end

local function boxOf(gun)
    local box = gun:getAmmoBox()
    if not box then return nil end
    if not string.find(box, ".", 1, true) then box = gun:getModule() .. "." .. box end
    if not getScriptManager():FindItem(box) then return nil end
    for _, e in ipairs(BOXES) do if string.find(box, e[1], 1, true) then return box, e[2] end end
    return box, 20
end

local function giveAmmo(player, shell, brain)
    local total, added = 0, {}
    for _, slot in ipairs({"primary", "secondary"}) do
        local name = brain.weapons and brain.weapons[slot] and brain.weapons[slot].name
        local gun = name and (held(shell, name) or instanceItem(name))
        local rounds = gun and gun:getAmmoType() and gun:getAmmoType():getItemKey()
        if rounds then
            local box, size = boxOf(gun)
            local spare, before = 0, tonumber(shell:getModData()[slot == "primary" and "ProjectALifePrimaryAmmoUnits" or "ProjectALifeSecondaryAmmoUnits"]) or 0
            for _, kind in ipairs({{rounds, function() return 1 end}, {gun:getMagazineType(), function(i) return i:getCurrentAmmoCount() end},
                {box, function() return size end}, {box and string.gsub(box, "Box", "Carton") or nil, function() return size * CARTON end}}) do
                if kind[1] then
                    local found = ArrayList.new()
                    player:getInventory():getAllEvalRecurse(function(i) return i:getFullType() == kind[1] and not i:isFavorite() end, found)
                    for i = 0, found:size() - 1 do
                        if before + spare >= ENOUGH then break end
                        local count = kind[2](found:get(i))
                        if count > 0 and remove(found:get(i)) then spare = spare + count end
                    end
                end
            end
            if spare > 0 then ProjectALife.Weapons.addReserve(shell, slot, spare); BWOGear.gaveAt[brain.id] = getTimestamp(); added[slot] = spare; total = total + spare end
        end
    end
    return total, added
end

-- the game that moves the follower knows how many rounds were fired; it can only lower our count
function BWOGear.Rounds(args)
    args.id = tonumber(args.id)
    local shell = args.id and ProjectALife.Companions.shellOf("bwo:" .. args.id)
    if not shell or getTimestamp() - (BWOGear.gaveAt[args.id] or 0) < 8 then return end
    local data = shell:getModData()
    for name, key in pairs({primary = "ProjectALifePrimaryAmmoUnits", secondary = "ProjectALifeSecondaryAmmoUnits"}) do
        local left = tonumber(args[name])
        if left and left >= 0 and left < (tonumber(data[key]) or 0) then data[key] = math.floor(left) end
    end
end

function BWOGear.Command(command, player, args)
    args.id = tonumber(args.id)
    local brain = args.id and GetBanditClusterData(args.id)[args.id]
    if not brain or brain.masterName ~= player:getUsername() then return end
    local shell = ProjectALife.Companions.shellOf("bwo:" .. args.id)
    if not shell or BanditUtils.DistTo(shell:getX(), shell:getY(), player:getX(), player:getY()) > RANGE then return end
    local text, changed, added
    if command == "Give" and args.item then
        local item = player:getInventory():getItemWithIDRecursiv(args.item)
        if not item then return end
        text, changed = give(player, shell, brain, item)
        text = text or "Thanks, I'll use it."
    elseif command == "Take" and args.slot then
        changed = takeBack(player, shell, brain, args.slot, args.key)
        text = changed and "Here you are." or nil
    elseif command == "Ammo" then
        local count
        count, added = giveAmmo(player, shell, brain)
        changed = count > 0
        text = changed and "Thanks, that's " .. count .. " rounds." or "You have nothing that fits my gun."
    end
    if changed then send(brain, added); ProjectALife.Animations.syncPresentation(shell) end
    if text then sendServerCommand(player, "BWOTalk", "Say", {id = args.id, text = text}) end
    return changed, text
end

if isServer() then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module == "BWOGear" and command == "Rounds" and type(args) == "table" then BWOGear.Rounds(args)
        elseif module == "BWOGear" and type(args) == "table" then BWOGear.Command(command, player, args) end
    end)
    -- a new body (after a restart, or coming back from far away) has the gifts in the bag: put them on again
    if Events.ProjectALife_NpcSpawned then
        Events.ProjectALife_NpcSpawned.Add(function(body, uid)
            local id = BWOLayer.IdOfUid(uid)
            local brain = id and GetBanditClusterData(id)[id]
            if not brain or not brain.worn or not body then return end
            for itemType in pairs(brain.worn) do
                local item = held(body, itemType)
                if item and ProjectALife.ProfileHydrator.wear(body, item) then BWOGear.Listed(body, item) end
            end
            ProjectALife.Animations.syncPresentation(body)
            send(brain)
        end)
    end
end
