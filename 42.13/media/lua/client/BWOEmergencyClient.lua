-- marker and siren when an emergency team arrives
local function onServerCommand(module, command, args)
    if module ~= "BWOEmergency" or command ~= "Arrive" then return end
    local player = getSpecificPlayer(0)
    if not player then return end
    local square = getCell():getGridSquare(args.x, args.y, 0)
    if square then
        BWOLayer.SoundHere(getWorld():getFreeEmitter(args.x, args.y, 0), "ZSPoliceCar1")
    end
    if SandboxVars.Bandits.General_ArrivalIcon then
        local color = args.hostile and {r = 1, g = 0, b = 0} or {r = 0, g = 1, b = 0}
        BanditEventMarkerHandler.set(getRandomUUID(), Bandit.cidNotification[args.cid] or "media/ui/bwo_crew.png", 3600, args.x, args.y, color, args.desc)
    end
end

Events.OnServerCommand.Add(onServerCommand)
