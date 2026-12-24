require "BWOTalk"
require "BWOChatData"

-- Type something in the normal chat (or use an emote) and the closest person answers, as in the solo mod.
BWOChat = BWOChat or {}

local RANGE, PAUSE = 8, 1500
local entries

-- the words of each entry, the longest entries first: "hey you" is a better match than "hey"
local function prepare()
    entries = {}
    for i, row in ipairs(BWOChatData) do
        local words = {}
        for word in string.gmatch(row[1], "%S+") do table.insert(words, word) end
        table.insert(entries, {words = words, row = row, order = i})
    end
    table.sort(entries, function(a, b)
        if #a.words ~= #b.words then return #a.words > #b.words end
        return a.order < b.order
    end)
end

local function wordsOf(text)
    local said = {}
    text = string.gsub(string.lower(text), "[%.,!%?;:\"%(%)]", " ")
    for word in string.gmatch(text, "%S+") do
        said[word] = true
        for part in string.gmatch(word, "[^']+") do said[part] = true end
        said[(string.gsub(word, "'", ""))] = true
        for _, ending in ipairs({"s", "ing", "ed"}) do         -- "guns" also counts as "gun"
            if #word > #ending + 2 and string.sub(word, -#ending) == ending then said[string.sub(word, 1, -#ending - 1)] = true end
        end
    end
    return said
end

BWOChat.Find = function(text)
    if not entries then prepare() end
    local said = wordsOf(text)
    for _, entry in ipairs(entries) do
        local all = true
        for _, word in ipairs(entry.words) do
            if not said[word] then all = false; break end
        end
        if all then return entry.row end
    end
    return nil
end

-- the followers of other players do not listen to us
local function closest(player)
    local best, bandit, brain, id = RANGE, nil, nil, nil
    for i, light in pairs(BanditZombie.CacheLightB) do
        local dist = BanditUtils.DistTo(light.x, light.y, player:getX(), player:getY())
        if dist < best then
            local b, br = BWOTalk.Alive(i)
            if b and not BWOWeek.Extra(br) and math.floor(b:getZ()) == math.floor(player:getZ()) and (not br.masterName or br.masterName == player:getUsername()) then
                best, bandit, brain, id = dist, b, br, i
            end
        end
    end
    return bandit, brain, id
end

local function fill(text, player, bandit, brain)
    local values = {
        NAME = function() return brain.fullname or "nobody" end,
        HOUR = function() return tostring(getGameTime():getHour()) end,
        MINUTE = function() return string.format("%02d", getGameTime():getMinutes()) end,
        CITY = function() return BWOTalk.Place(player) or "nowhere special" end,
        RAIN = function() return getClimateManager():isRaining() and "It's raining" or "It's not raining" end,
        SNOW = function() return getClimateManager():isSnowing() and "It's snowing" or "It's not snowing" end,
        SEASON = function() return tostring(getClimateManager():getSeasonName()) end,
        TEMPERATURE = function() return tostring(math.floor(getClimateManager():getTemperature())) end,
        INTRUSION = function()
            local room = bandit:getSquare() and bandit:getSquare():getRoom()
            return room and BWORooms.IsIntrusion and BWORooms.IsIntrusion(room) and "NOT welcome" or "very welcome"
        end,
        MOOD = function() return (BWOTalk.topics[2][2](bandit, brain)) end,
        WEAPONS = function() return (BWOTalk.topics[6][2](bandit, brain)) end,
    }
    return (string.gsub(text, "%%(%u+)", function(name) return values[name] and values[name]() or "%" .. name end))
end

local last = 0
BWOChat.Say = function(text)
    local player = getSpecificPlayer(0)
    if not player or player:isDead() or player:isAsleep() or getTimestampMs() - last < PAUSE then return end
    local bandit, brain, id = closest(player)
    if not bandit then return end
    local row = BWOChat.Find(text)
    if not row then return end
    last = getTimestampMs()

    local action = row[4]
    local program = brain.program.name
    local mine = brain.masterName == player:getUsername()
    if action == "JOIN" then
        if mine and program == "Companion" then return end
        if program == "Survivor" or mine or BWOWeek.CivilianPrograms[program] then return BWOTalk.Follow(player, id) end
        return BWOTalk.Reply(bandit, brain, "Sorry, I have work to do.", nil, "No")
    elseif action == "GUARD" or action == "BASE" then
        if mine then BWOTalk.Stay(player, id) end
        return
    elseif action == "LEAVE" then
        if mine then BWOTalk.Leave(player, id) end
        return
    elseif action == "RELAX" and program == "Active" then
        return BWOTalk.Apologise(player, id)
    elseif action == "HOSTILE" then
        if not mine then BWOTalk.Insult(player, id) end
        return
    end
    BWOTalk.Reply(bandit, brain, fill(row[2], player, bandit, brain), nil, row[3] or BanditUtils.Choice({"Talk1", "Talk2", "Talk3", "Talk4", "Talk5"}))
end

local function guarded(text)
    local ok, err = pcall(BWOChat.Say, text)
    if not ok then print("[BWO][ERR] chat: " .. tostring(err)) end
end

-- only what is said or shouted aloud, never whispers or group chat
Events.OnGameStart.Add(function()
    if BWOChat.hooked or not processSayMessage then return end
    BWOChat.hooked = true
    local say, shout = processSayMessage, processShoutMessage
    processSayMessage = function(text) say(text); guarded(text) end
    processShoutMessage = function(text) shout(text); guarded(text) end
end)

local EMOTES = {wavehi = "hello", wavebye = "bye", thankyou = "thank you", followme = "follow me", comehere = "follow me",
    stop = "wait here", surrender = "sorry", insult = "asshole", clap = "well done"}
require "ISUI/ISEmoteRadialMenu"
local emote = ISEmoteRadialMenu.emote
function ISEmoteRadialMenu:emote(name)
    emote(self, name)
    if EMOTES[name] then guarded(EMOTES[name]) end
end
