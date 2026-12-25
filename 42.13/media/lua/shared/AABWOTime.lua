-- How long our own code takes, for the fps line: milliseconds since the last line, by part.
-- One call is often shorter than a millisecond; over thousands of calls the clock still adds up right.
BWOTime = BWOTime or {spent = {}, all = 0}

BWOTime.Wrap = function(name, f)
    return function(...)
        local from = getTimestampMs()
        local a, b = f(...)
        local ms = getTimestampMs() - from
        if ms > 0 then BWOTime.spent[name], BWOTime.all = (BWOTime.spent[name] or 0) + ms, BWOTime.all + ms end
        return a, b
    end
end

BWOTime.Text = function()
    local text = ""
    for name, ms in pairs(BWOTime.spent) do text = text .. " " .. name .. " " .. ms end
    BWOTime.spent = {}
    return text
end
