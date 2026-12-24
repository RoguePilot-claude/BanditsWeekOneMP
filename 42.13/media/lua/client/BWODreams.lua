require "AABWOTime"
require "BWOWeek"

-- After a night's sleep the character remembers a dream; together they tell how the bombs can be stopped.
local DREAMS = {
    {"I had a strange dream.", "I was fiddling with an old radio, and I caught fragments of a broadcast.", "The voice was shaky, cutting in and out,",
        "but I remember hearing words like 'emergency' and 'stay indoors'.", "The static grew louder, drowning out the rest."},
    {"I was dreaming again.", "I was walking through a park.", "I remember looking around, calling out, but my voice echoed back at me.",
        "Suddenly I saw a stranger, trying to tell me something important."},
    {"Another dream.", "The sky was overcast, and everything felt heavy, like before a storm.", "In the distance I saw this faint, flickering glow. Maybe a fire?",
        "It made me want to walk the other way.", "Still, I couldn't stop staring at it."},
    {"Dream again.", "I found myself inside a big building I didn't recognize.", "I saw red light flickering and heard a terrible noise.",
        "Then I saw a man from my first dream.", "He took his sword and wanted to give it to me."},
    {"His name is Michael... I saw him again in my dream.", "It didn't feel like a dream at all this time.", "He gave me clear instructions to follow.",
        "Military Base, that's where I have to go.", "In the control room, I have to stop it."},
    {"Military Base, that's where I have to go.", "In the control room, floor -16, I have to stop it.", "I feel that it's urgent."},
}

local wasAsleep, lines, nextAt = false, nil, 0

local function wake(player)
    local general = BWOGMD.Get().general
    if not general or not general.gameStarted or general.launched or general.nuked or general.nukesStopped or not BWOWeek.Option("EventFinalSolution", true) then return end
    -- the week begins at 9 in the morning: how many midnights have passed
    local night = math.floor(((general.wa or 0) + 9) / 24)
    if night < 1 then return end
    local md = player:getModData()
    if md.BWODream == night then return end        -- one dream a night
    md.BWODream = night
    lines = {}
    for _, text in ipairs(DREAMS[math.min(night, #DREAMS)]) do table.insert(lines, text) end
    nextAt = getTimestampMs() + 2500
end

Events.OnTick.Add(BWOTime.Wrap("dreams", function()
    local player = getSpecificPlayer(0)
    if not player then return end
    local asleep = player:isAsleep()
    if wasAsleep and not asleep then wake(player) end
    wasAsleep = asleep
    if not lines or getTimestampMs() < nextAt then return end
    local text = table.remove(lines, 1)
    if #lines == 0 then lines = nil end
    nextAt = getTimestampMs() + 3000
    local color = player:getSpeakColour()
    if not player:isDead() then player:addLineChatElement(text, color:getR(), color:getG(), color:getB()) end
end))
