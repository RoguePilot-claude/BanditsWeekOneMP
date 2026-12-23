require "BWOUtils"

-- Followers know their leader by connection number, which changes with every join; find them again by name.
-- Also passes on what NPCs say, so that everybody near hears the conversation.
local function onMinute()
    local ids = {}
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do ids[players[i]:getUsername()] = BanditUtils.GetCharacterID(players[i]) end
    for c = 0, BanditClusterCount - 1 do
        local dirty = false
        for _, brain in pairs(BanditClusters[c]) do
            local id = brain.masterName and ids[brain.masterName]
            if not brain.masterName and brain.master and brain.program and brain.program.name == "Companion" then
                for name, pid in pairs(ids) do if pid == brain.master then brain.masterName = name end end
            end
            if id and brain.master ~= id then
                brain.master = id
                dirty = true
            end
        end
        if dirty then TransmitBanditClusterExpicit(c) end
    end
end

local function onClientCommand(module, command, player, args)
    if module ~= "BWOTalk" or command ~= "Say" or type(args) ~= "table" or type(args.text) ~= "string" then return end
    local players = BWOUtils.GetAllPlayers()
    for i = 1, #players do
        if players[i] ~= player and BanditUtils.DistTo(player:getX(), player:getY(), players[i]:getX(), players[i]:getY()) < 25 then
            sendServerCommand(players[i], "BWOTalk", "Say", {id = args.id, text = args.text:sub(1, 160)})
        end
    end
end

if isServer() then
    Events.EveryOneMinute.Add(onMinute)
    Events.OnClientCommand.Add(onClientCommand)
end
