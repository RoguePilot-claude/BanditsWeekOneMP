-- How long our own code takes, for the fps line: milliseconds since the last line, by part: all of it / the longest call.
-- One call is often shorter than a millisecond; over thousands of calls the clock still adds up right.
BWOTime = BWOTime or {spent = {}, all = 0, worst = {}, frame = {}}

BWOTime.Wrap = function(name, f)
    return function(...)
        local from = getTimestampMs()
        local a, b = f(...)
        local ms = getTimestampMs() - from
        if ms > 0 then
            BWOTime.spent[name], BWOTime.all = (BWOTime.spent[name] or 0) + ms, BWOTime.all + ms
            BWOTime.frame[name] = (BWOTime.frame[name] or 0) + ms
            if ms > (BWOTime.worst[name] or 0) then BWOTime.worst[name] = ms end
        end
        return a, b
    end
end

BWOTime.Text = function()
    local text = ""
    for name, ms in pairs(BWOTime.spent) do text = text .. " " .. name .. " " .. ms .. "/" .. (BWOTime.worst[name] or 0) end
    BWOTime.spent, BWOTime.worst = {}, {}
    return text
end
