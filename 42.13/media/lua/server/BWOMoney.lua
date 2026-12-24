require "BWOUtils"
require "BWOHarm"

-- The server owns every inventory: money that only the client adds or removes is not real.
BWOMoney = BWOMoney or {}
BWOMoney.MAX = 500      -- the most that one job can pay

local function amount(value)
    value = math.floor(tonumber(value) or 0)
    return value > 0 and value or nil
end

BWOMoney.Earn = function(player, value)
    local cnt = amount(value)
    if not cnt then return 0 end
    cnt = math.min(cnt, BWOMoney.MAX)
    local inventory = player:getInventory()
    for _ = 1, cnt do
        local item = inventory:AddItem("Base.Money")
        if item then sendAddItemToContainer(inventory, item) end
    end
    return cnt
end

-- also takes money out of bags; returns how much was paid
BWOMoney.Pay = function(player, value)
    local cnt = amount(value)
    if not cnt then return 0 end
    local items = ArrayList.new()
    player:getInventory():getAllEvalRecurse(BWOUtils.predicateMoney, items)
    local paid = 0
    for i = items:size() - 1, 0, -1 do
        if paid >= cnt then break end
        local item = items:get(i)
        local container = item:getContainer()
        if container then
            container:Remove(item)
            sendRemoveItemFromContainer(container, item)
            paid = paid + 1
        end
    end
    return paid
end

local healed = {}

local function onClientCommand(module, command, player, args)
    if module ~= "BWOMoney" or type(args) ~= "table" then return end
    if command == "Earn" then
        BWOMoney.Earn(player, args.cnt)
    elseif command == "Pay" then
        BWOMoney.Pay(player, args.cnt)
    elseif command == "Heal" and args.id then
        local cluster = GetBanditClusterData(args.id)
        if not cluster or not cluster[args.id] then return end
        if not BWOHarm.Heal(args.id) then return end
        -- every client gets it, because one of them is in charge of the patient
        sendServerCommand("BWOMoney", "Heal", {id = args.id})
        local now = getTimestamp()
        if args.pay == true and now - (healed[args.id] or 0) > 300 then
            healed[args.id] = now
            BWOMoney.Earn(player, 50)
        end
    end
end

if isServer() then
    Events.OnClientCommand.Add(onClientCommand)
end
