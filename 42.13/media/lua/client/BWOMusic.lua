require "AABWOTime"
-- Our own music (plane crash, the end): fades in while the game's music fades out, and back again afterwards.
-- Follows the player's music volume, and never changes the setting itself.
BWOMusic = BWOMusic or {}

local current          -- {emitter, id, level}
local lastStep = 0

local function wanted() return math.max(0, math.min(1, getCore():getOptionMusicVolume() / 10)) end

BWOMusic.Play = function(sound)
    local player = getSpecificPlayer(0)
    if not player or wanted() == 0 then return end
    if current then current.emitter:stopSound(current.id) end
    local emitter = player:getEmitter()
    local id = BWOLayer.SoundOn(player, sound)
    if not id or id == 0 then return end
    emitter:setVolume(id, 0)
    current = {emitter = emitter, id = id, level = 0}
end

Events.OnTick.Add(BWOTime.Wrap("music", function()
    if not current then return end
    local now = getTimestampMs()
    if now - lastStep < 250 then return end
    lastStep = now
    local full = wanted()
    if current.emitter:isPlaying(current.id) and not current.over then
        current.level = math.min(1, current.level + 0.1)
        current.emitter:setVolume(current.id, current.level * full)
        getSoundManager():setMusicVolume((1 - current.level) * full)
    else
        current.over = true
        current.level = math.max(0, current.level - 0.1)
        getSoundManager():setMusicVolume((1 - current.level) * full)
        if current.level == 0 then current = nil end
    end
end))

-- leaving in the middle must not leave the menu without music
local function restore()
    if not current then return end
    current = nil
    getSoundManager():setMusicVolume(wanted())
end
Events.OnPostSave.Add(restore)
Events.OnDisconnect.Add(restore)
