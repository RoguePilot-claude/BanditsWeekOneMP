require "BWOWeek"
require "BWOStorySchedules"

-- The ways a week can begin, from the solo mod. The players pick one in the waiting room.
-- day, time: when it starts; at: where (otherwise the normal place); home: start inside a house
BWOStories = BWOStories or {}

BWOStories.order = {"original", "drunkard", "hiker", "moneygrab", "partier", "armytrust", "bandit", "barricaded", "tower"}

BWOStories.list = {
    original = {name = "Original", level = "Normal", day = 0, time = 9,
        desc = "You knew what was coming and stayed. Nothing is prepared, and the week starts on Friday morning."},
    drunkard = {name = "The Drunkard", level = "Normal", day = 0, time = 9, home = true, start = "drunk",
        desc = "Wake up at home with a terrible hangover among the empties. You owe money, and people come to collect."},
    hiker = {name = "The Hiker", level = "Normal", day = 0, time = 6, at = {x = 11786, y = 6605, z = 0}, start = "hiker",
        desc = "Start at a camp outside town with a full backpack. Beware of the gang that has been tracking you."},
    moneygrab = {name = "The Cash-Out", level = "Normal", day = 0, time = 2, home = true, start = "money",
        desc = "You emptied your account in the middle of the night. Gangsters saw it, and they are on their way."},
    partier = {name = "The Hedonist", level = "Normal", day = 0, time = 2, home = true, start = "party",
        desc = "It is 2 in the morning and your party is still going. The neighbors have had enough."},
    armytrust = {name = "The Protected", level = "Insane", day = 0, time = 9,
        desc = "Soldiers everywhere, on your side. Later the jets come, and they do not care who is below."},
    bandit = {name = "You're the Bandit", level = "Hard", day = 3, time = 20.75, start = "bandit", hostile = true,
        desc = "Start on day 4 with a mafia crew at your back. Everybody else is your enemy."},
    barricaded = {name = "Barricaded", level = "Hard", day = 5, time = 23.9, at = {x = 12554, y = 1534, z = 0}, start = "swat",
        desc = "You are SWAT, holding Louisville City Hall as the horde arrives."},
    tower = {name = "The Tower", level = "Pain Enthusiast", day = 5, time = 21.9, at = {x = 12715, y = 1609, z = 12}, start = "tower",
        desc = "The helicopter never came. Fight your way down a skyscraper, floor by floor."},
}

BWOStories.Id = function()
    local general = BWOGMD.Get().general
    local id = general and general.story
    return id and BWOStories.list[id] and id or "original"
end

BWOStories.Get = function() return BWOStories.list[BWOStories.Id()] end

-- what happens in one minute of the week; minutes before the first normal morning are negative
BWOStories.Sequence = function(schedule, minute)
    local own = BWOStorySchedules[BWOStories.Id()]
    if own and own[minute] ~= nil then return own[minute] or nil end
    local hour = math.floor(minute / 60)
    return schedule[hour] and schedule[hour][minute - hour * 60]
end

-- houses the server keeps track of: "homes" of the players and "parties"
BWOWeek.InHouse = function(kind, x, y)
    local general = BWOGMD.Get().general
    for _, h in pairs(general and general[kind] or {}) do
        if x >= h.x and x < h.x2 and y >= h.y and y < h.y2 and (not h.till or (general.wa or 0) < h.till) then return true end
    end
    return false
end
