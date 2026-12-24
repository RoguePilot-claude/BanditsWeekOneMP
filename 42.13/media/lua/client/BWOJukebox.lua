BWOJukebox = BWOJukebox or {}

BWOJukebox.jukeboxes = {}

BWOJukebox.playlist = {
    {clip = "JukeboxRaps", title = "Rhythm of 93"},
    {clip = "JukeboxParty2", title = "Neon Rewind"},
    {clip = "JukeboxRaps", title = "Neon Nights"},
}

BWOJukebox.Add = function (x, y, z)
    local id = tostring(x) .. "." .. tostring(y) .. "." .. tostring(z)
    BWOJukebox.jukeboxes[id] = {
        x = x, 
        y = y, 
        z = z,
        sound = nil,
        on = false
    }
    return BWOJukebox.jukeboxes[id]
end

BWOJukebox.FindClosest = function (x, y, z)
    local closest
    local distBest = math.huge
    for id, jukebox in pairs(BWOJukebox.jukeboxes) do
        if jukebox.on then
            local distSq = ((jukebox.x - x) * (jukebox.x - x)) + ((jukebox.y - y) * (jukebox.y - y)) + ((jukebox.z - z) * (jukebox.z - z))
            if distSq < distBest then
                closest = jukebox
                distBest = distSq
            end
        end
    end
    return closest, math.sqrt(distBest)
end

BWOJukebox.Remove = function (x, y, z)
    local id = tostring(x) .. "." .. tostring(y) .. "." .. tostring(z)
    BWOJukebox.jukeboxes[id] = nil
end

BWOJukebox.Get = function (x, y, z)
    local id = tostring(x) .. "." .. tostring(y) .. "." .. tostring(z)
    return BWOJukebox.jukeboxes[id]
end

BWOJukebox.TurnOn = function (x, y, z)
    local jukeboxes = BWOJukebox.jukeboxes
    local id = tostring(x) .. "." .. tostring(y) .. "." .. tostring(z)
    if jukeboxes[id] then
        jukeboxes[id].on = true
        sendClientCommand(getPlayer(), "BWOJukebox", "Set", {x = x, y = y, z = z, on = true})
    end
end

BWOJukebox.TurnOff = function (x, y, z)
    local jukeboxes = BWOJukebox.jukeboxes
    local id = tostring(x) .. "." .. tostring(y) .. "." .. tostring(z)
    if jukeboxes[id] then
        jukeboxes[id].on = false
        sendClientCommand(getPlayer(), "BWOJukebox", "Set", {x = x, y = y, z = z, on = false})
    end
end

local function everyOneMinute()
    local jukeboxes = BWOJukebox.jukeboxes
    local playlist = BWOJukebox.playlist
    -- what the other players switched, also before we joined
    local general = BWOGMD.Get().general
    local shared = general and general.jukeboxes or {}
    for id, at in pairs(shared) do
        if not jukeboxes[id] then BWOJukebox.Add(at.x, at.y, at.z) end
    end
    for id, jukebox in pairs(jukeboxes) do jukebox.on = shared[id] ~= nil end
    for id, jukebox in pairs(jukeboxes) do
        -- ensure it exists
        local square = getCell():getGridSquare(jukebox.x, jukebox.y, jukebox.z)
        if square then
            local boombox = BanditUtils.GetIsoObject(jukebox.x, jukebox.y, jukebox.z, "Boombox")
            local isoJukebox = boombox or BanditUtils.GetIsoObject(jukebox.x, jukebox.y, jukebox.z, "Jukebox")
            if not isoJukebox then
                if jukebox.on then BWOJukebox.TurnOff(jukebox.x, jukebox.y, jukebox.z) end
                BWOSound.RemoveFromObject({x = jukebox.x, y = jukebox.y, z = jukebox.z, sound = jukebox.sound})
                BWOJukebox.Remove(jukebox.x, jukebox.y, jukebox.z)
                return
            end
            -- a boombox has batteries, a jukebox needs power
            if jukebox.on and (boombox or getWorld():isHydroPowerOn() or square:haveElectricity()) then
                local song = jukebox.sound
                if not song or (jukebox.till or 0) < getTimestamp() then
                    jukebox.sound = BanditUtils.Choice(playlist).clip
                    jukebox.till = getTimestamp() + 180
                end
                BWOSound.AddToObject({x = jukebox.x, y = jukebox.y, z = jukebox.z, sound = jukebox.sound, maxDist=21, volume = 0.4})
            else
                BWOSound.RemoveFromObject({x = jukebox.x, y = jukebox.y, z = jukebox.z, sound = jukebox.sound})
            end
        end
    end
end

Events.EveryOneMinute.Remove(everyOneMinute)
Events.EveryOneMinute.Add(everyOneMinute)