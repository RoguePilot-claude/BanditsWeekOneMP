-- A-Life remembers people who are far away by itself; this is only kept for reference and does not run.
BWORemote = {}

-- BanditZombie is a client module, so the server builds its own list of loaded NPCs
local function getLoaded()
    local loaded = {}
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local zombie = list:get(i)
        loaded[BanditUtils.GetZombieID(zombie)] = zombie
    end
    return loaded
end

local manageRemotePopulation = function()
    if not isServer() then return end
    local cell = getCell()
    local loaded = getLoaded()

    local countRemote = 0
    local countRemoved = 0
    local countRespawned = 0
    for i = 0, BanditClusterCount - 1 do
        local globalData = BanditClusters[i]
        local toRemove = {}
        -- snapshot: Restore adds new brains while we iterate
        local ids = {}
        for id, _ in pairs(globalData) do table.insert(ids, id) end
        for _, id in ipairs(ids) do
            local data = globalData[id]
            if not loaded[id] then
                if data.lastSeen and not data.recycle then
                    local square = cell:getGridSquare(data.lastSeen.x, data.lastSeen.y, data.lastSeen.z)
                    if data.remote and square then -- phase 3
                        data.remote = nil
                        data.recycle = true
                        data.bornCoords = {x = data.lastSeen.x, y = data.lastSeen.y, z = data.lastSeen.z}
                        local player = BWOUtils.GetClosestPlayer(data.lastSeen.x, data.lastSeen.y)
                        BanditServer.Spawner.Restore(player, data)
                        countRespawned = countRespawned + 1
                    else -- phase 1
                        data.remote = true
                        local program = data.program
                        local programName = program and program.name
                        local programStage = program and program.stage
                        if RemotePrograms[programName] and RemotePrograms[programName][programStage] then
                            RemotePrograms[programName][programStage](data)
                        end
                        countRemote = countRemote + 1
                    end
                end
            else
                local bandit = loaded[id]
                if data.recycle then -- phase 4
                    table.insert(toRemove, id)
                    bandit:removeFromWorld()
                    bandit:removeFromSquare()
                    countRemoved = countRemoved + 1
                else -- phase 0
                    data.lastSeen = {x = bandit:getX(), y = bandit:getY(), z = bandit:getZ()}
                    data.remote = nil
                    data.recycle = nil
                end
            end
        end
        for _, id in ipairs(toRemove) do
            globalData[id] = nil
        end
    end
end

