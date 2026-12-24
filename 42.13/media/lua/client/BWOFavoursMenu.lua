require "BWOTalk"
require "BWOMarkers"

-- The player's side of BWOFavours: asking for news, giving food and medicine, and orders for a fight.
BWOFavoursMenu = BWOFavoursMenu or {}

local function ask(player, id) sendClientCommand(player, "BWOFavours", "Rumour", {id = id}) end
local function give(player, id, item) sendClientCommand(player, "BWOFavours", "Give", {id = id, item = item}) end
local function sell(player, id, item) sendClientCommand(player, "BWOFavours", "Sell", {id = id, item = item}) end
local function fight(player, order) sendClientCommand(player, "BWOFavours", "Fight", {order = order}) end

local function sub(context, parent, text)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(parent:addOption(text), menu)
    return menu
end

local MOST = 12     -- foods or valuables in the menu
BWOFavoursMenu.Fill = function(player, context, menu, brain)
    local id, program = brain.id, brain.program.name
    local hour = BWOGMD.Get().general.wa or 0
    menu:addOption("Heard any news?", player, ask, id)
    if BWOWeek.CivilianPrograms[program] and not brain.cured and BWOWeek.SymptomLevel(hour) > 0 then
        local pills = ArrayList.new()
        player:getInventory():getAllEvalRecurse(function(item)
            return item:getFullType() == "Base.Antibiotics" and not item:isEquipped() and not item:isFavorite()
        end, pills)
        if pills:size() > 0 then menu:addOption("Give antibiotics", player, give, id, pills:get(0):getID()) end
    end
    if BWOWeek.Buys(brain) and hour <= BWOWeek.BUY_LAST then
        local found, seen, count, buys = ArrayList.new(), {}, 0, nil
        player:getInventory():getAllEvalRecurse(function(item)
            if item:isEquipped() or item:isFavorite() or BWOWeek.Worth(item) == nil then return false end
            -- not what was just taken from a shelf
            local tag = item:getModData().BWO
            return not (tag and tag.shopping)
        end, found)
        for i = 0, found:size() - 1 do
            local item = found:get(i)
            if count < MOST and not seen[item:getFullType()] then
                seen[item:getFullType()], count = true, count + 1
                buys = buys or sub(context, menu, "Sell valuables")
                buys:addOption(item:getDisplayName() .. " ($" .. BWOWeek.Worth(item) .. ")", player, sell, id, item:getID())
            end
        end
    end
    if program == "Homeless" then
        local found, seen, count = ArrayList.new(), {}, 0
        player:getInventory():getAllEvalRecurse(function(item)
            return instanceof(item, "Food") and not item:isEquipped() and not item:isFavorite() and not item:isRotten() and (item:getHungerChange() or 0) < 0
        end, found)
        local foods
        for i = 0, found:size() - 1 do
            local item = found:get(i)
            if count < MOST and not seen[item:getFullType()] then
                seen[item:getFullType()], count = true, count + 1
                foods = foods or sub(context, menu, "Give food")
                foods:addOption(item:getDisplayName(), player, give, id, item:getID())
            end
        end
    end
end

BWOFavoursMenu.Orders = function(player, context, menu)
    local orders = sub(context, menu, "In a fight")
    orders:addOption("Hold your fire", player, fight, "hold_fire")
    orders:addOption("Shoot when you have to", player, fight, "fire_free")
    orders:addOption("No guns, stay quiet", player, fight, "melee_only")
    orders:addOption("Use your guns", player, fight, "guns_needed")
    local things = sub(context, menu, "Things on the ground")
    things:addOption("Pick up what you can use", player, fight, "pickup_use")
    things:addOption("Leave them", player, fight, "pickup_off")
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "BWOFavours" or command ~= "Rumour" then return end
    BWOMarkers.Set("rumour" .. args.x .. "," .. args.y, args.icon, 14400, args.x, args.y, {r = 1, g = 0.9, b = 0.4}, args.desc)
end)
