require "BWOScenes"
require "BWOMarkers"
require "BWOWeek"
require "BWOItemTransfer"

-- Right-click a phone to call for help, a cash machine for money, or anywhere to give orders to all of your people.
local function use(player, square, command, args, time)
    args.x, args.y, args.z = square:getX(), square:getY(), square:getZ()
    if luautils.walkAdj(player, square) then ISTimedActionQueue.add(TAService:new(player, command, args, time)) end
end
local function phone(player, square, kind) use(player, square, "Phone", {kind = kind}, 200) end
local function guard(player, square) use(player, square, "Guard", {}, 200) end
local function withdraw(player, square) use(player, square, "Withdraw", {}, 150) end
local function order(player, wait) sendClientCommand(player, "BWOServices", "Order", {wait = wait}) end
local function where(player) sendClientCommand(player, "BWOServices", "Where", {}) end

local function find(worldobjects)
    local seen = {}
    local phoneAt, atmAt
    for _, clicked in ipairs(worldobjects or {}) do
        local square = clicked.getSquare and clicked:getSquare()
        if square and not seen[square] then
            seen[square] = true
            local objects = square:getObjects()
            for i = 0, objects:size() - 1 do
                local object = objects:get(i)
                if BWOScenes.IsPhone(object) then phoneAt = square elseif BWOScenes.IsAtm(object) then atmAt = square end
            end
        end
    end
    return phoneAt, atmAt
end

local function hasPeople(player)
    local name = player:getUsername()
    for c = 0, BanditClusterCount - 1 do
        for _, brain in pairs(BanditClusters[c] or {}) do if brain.masterName == name then return true end end
    end
    return false
end

local function onMenu(playerNum, context, worldobjects, test)
    local player = getSpecificPlayer(playerNum)
    if test or not player or player:isDead() or player:getVehicle() then return end
    local general = BWOGMD.Get().general
    if not general or not general.gameStarted then return end

    local phoneAt, atmAt = find(worldobjects)
    if phoneAt then
        local menu = ISContextMenu:getNew(context)
        context:addSubMenu(context:addOption("Call for help"), menu)
        menu:addOption("Police", player, phone, phoneAt, "Police")
        menu:addOption("Ambulance", player, phone, phoneAt, "Medics")
        menu:addOption("Fire department", player, phone, phoneAt, "Fireman")
        local price = BWOWeek.GuardPrice()
        local hire = context:addOption("Hire a bodyguard ($" .. price .. ")", player, guard, phoneAt)
        if BWOItemTransfer.GetCash(player) < price then hire.notAvailable = true end
    end
    if atmAt then context:addOption("Withdraw money", player, withdraw, atmAt) end
    if hasPeople(player) then
        local menu = ISContextMenu:getNew(context)
        context:addSubMenu(context:addOption("My people"), menu)
        menu:addOption("Everybody follow me", player, order, false)
        menu:addOption("Everybody wait here", player, order, true)
        menu:addOption("Where is everybody?", player, where)
        BWOFavoursMenu.Orders(player, context, menu)
    end
end

local function onServerCommand(module, command, args)
    local player = getSpecificPlayer(0)
    if module ~= "BWOServices" or not player then return end
    if command == "Answer" then
        if args.good then player:setHaloNote(args.text, 120, 255, 120, 300) else player:setHaloNote(args.text, 255, 200, 120, 300) end
    elseif command == "Where" then
        for _, p in ipairs(args.list or {}) do
            BWOMarkers.Set("mine" .. p.id, "media/ui/bwo_crew.png", 1800, p.x, p.y, {r = 0.5, g = 1, b = 0.5}, (p.name or "Follower") .. (p.wait and " (waiting)" or ""))
        end
        player:setHaloNote((args.all or 0) == 0 and "You have nobody with you." or "People with you: " .. args.all, 120, 255, 120, 300)
    end
end

Events.OnFillWorldObjectContextMenu.Add(onMenu)
Events.OnServerCommand.Add(onServerCommand)
