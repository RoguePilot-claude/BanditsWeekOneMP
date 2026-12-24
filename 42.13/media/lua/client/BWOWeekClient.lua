require "AABWOTime"
require "BWOClientEvents"
require "BWOWeek"
require "BWOScenes"

-- Client side of the full week: effects sent by the server, and the lasting state
-- (power, fallout) that is read from synced mod data, so late joiners get it too.

BWOClientEvents.Marker = function(params)
    if not params.cx or not params.cy or not params.icon then return end
    if not SandboxVars.Bandits.General_ArrivalIcon then return end
    -- only a few markers fit; one too far away to be drawn must not push out a near one
    local player = getSpecificPlayer(0)
    if not player or BanditUtils.DistTo(player:getX(), player:getY(), params.cx, params.cy) >= 1000 then return end
    BanditEventMarkerHandler.set(getRandomUUID(), params.icon, params.time or 3600, params.cx, params.cy,
        {r = params.r or 1, g = params.g or 0, b = params.b or 0}, params.desc or "")
end

BWOClientEvents.Nuke = function(params)
    local player = getSpecificPlayer(0)
    if not player then return end
    BWOTex.tex = getTexture("media/textures/mask_white.png")
    BWOTex.speed = 0.018
    BWOTex.mode = "full"
    BWOTex.alpha = 3
    BWOLayer.SoundOn(player, "DOKaboom")
    if player:getZ() >= 0 and not player:isGodMod() then player:SetOnFire() end
end

BWOClientEvents.NukeDist = function(params)
    local player = getSpecificPlayer(0)
    if not player then return end
    BWOTex.tex = getTexture("media/textures/mask_white.png")
    BWOTex.speed = 0.05
    BWOTex.mode = "full"
    BWOTex.alpha = 1.1
    BWOLayer.SoundOn(player, "BWOKaboomDist")
    for id, _ in pairs(BanditZombie.CacheLightB) do
        local bandit = BanditZombie.GetInstanceById(id)
        if bandit and BanditUtils.IsController(bandit) then Bandit.Say(bandit, "STREETCHATFINAL") end
    end
end

-- parties: music while they last; and once after joining, markers for what began before
local music, caughtUp = {}, false
local function parties(general)
    local wa, on = general.wa or 0, {}
    for _, h in pairs(general.parties or {}) do
        if h.music and h.till and wa < h.till then
            local key = h.music.x .. "-" .. h.music.y
            on[key] = true
            if not music[key] then
                music[key] = {x = h.music.x, y = h.music.y, z = 0, sound = h.music.song, maxDist = 35}
                BWOSound.AddToObject(music[key])
            end
            if not caughtUp then
                BWOClientEvents.Marker({icon = "media/ui/concert.png", desc = "Party", cx = h.music.x, cy = h.music.y, r = 1, g = 0.7, b = 0.8})
            end
        end
    end
    for key, tab in pairs(music) do
        if not on[key] then
            BWOSound.RemoveFromObject(tab)
            music[key] = nil
        end
    end
    if not caughtUp and wa < (BWOGMD.Get().protestsTill or 0) then
        for _, p in pairs(BWOGMD.Get().protests or {}) do
            BWOClientEvents.Marker({icon = "media/ui/protests.png", desc = "Protests", cx = p.x, cy = p.y, r = 0, g = 1, b = 0, time = 28800})
        end
    end
    caughtUp = true
end

local appliedPower = nil

local function everyOneMinute()
    local general = BWOGMD.Get().general
    if not general then return end
    if general.gameStarted and general.wa and getSpecificPlayer(0) then parties(general) end

    if general.power ~= nil and general.power ~= appliedPower then
        BWOWeek.ApplyPower(general.power)
        appliedPower = general.power
    end
end

local tick = 0
local function fallout(player)
    tick = tick + 1
    if tick % 16 ~= 0 or not player:isLocalPlayer() then return end
    local general = BWOGMD.Get().general
    if not general or not general.nuked then return end
    local wa = general.wa or 0
    if wa < BWOWeek.FALLOUT or wa >= BWOWeek.FALLOUT_END then return end
    if player:getZ() < 0 or not BWOWeek.InNuke(player:getX(), player:getY()) then return end

    local outside = player:isOutside()
    BWOTex.tex = getTexture("media/textures/fallout.png")
    BWOTex.speed = 0.0005
    BWOTex.mode = "full"
    BWOTex.alpha = math.min(BWOTex.alpha + 0.02, outside and 0.4 or 0.3)
    -- getting sick from it is the work of the server (BWOBody)
end

Events.EveryOneMinute.Remove(everyOneMinute)
Events.EveryOneMinute.Add(everyOneMinute)
Events.OnPlayerUpdate.Remove(fallout)
Events.OnPlayerUpdate.Add(BWOTime.Wrap("weekclient", fallout))

