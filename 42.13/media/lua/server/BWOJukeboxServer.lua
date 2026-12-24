require "BWOGMD"
require "BWOUtils"

-- Which jukeboxes and boomboxes are playing, for everybody and for those who join later.
if isServer() then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= "BWOJukebox" or command ~= "Set" or type(args) ~= "table" then return end
        local x, y, z = tonumber(args.x), tonumber(args.y), tonumber(args.z)
        if not x or not y or not z or BanditUtils.DistTo(player:getX(), player:getY(), x, y) > 120 then return end
        local general = BWOGMD.Get().general
        general.jukeboxes = general.jukeboxes or {}
        local id = tostring(args.x) .. "." .. tostring(args.y) .. "." .. tostring(args.z)
        if (general.jukeboxes[id] ~= nil) == (args.on == true) then return end
        general.jukeboxes[id] = args.on == true and {x = x, y = y, z = z} or nil
        BWOGMD.Transmit()
    end)
end
