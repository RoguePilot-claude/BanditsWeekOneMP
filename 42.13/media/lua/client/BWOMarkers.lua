require "AABWOTime"
-- Icons that show where something is going on: over the place itself, or at the edge of the screen in its direction.
BWOMarkers = BWOMarkers or {}

local SIZE, EDGE, MOST = 32, 70, 8
local list, textures = {}, {}

-- time counts 60 a second
BWOMarkers.Set = function(id, icon, time, x, y, color, desc)
    for i = #list, 1, -1 do
        local m = list[i]
        if m.id == id or (m.desc == desc and BanditUtils.DistTo(m.x, m.y, x, y) < 10) then table.remove(list, i) end
    end
    if #list >= MOST then table.remove(list, 1) end
    textures[icon] = textures[icon] or getTexture(icon) or false
    table.insert(list, {id = id, tex = textures[icon], x = x, y = y, color = color or {r = 1, g = 1, b = 1}, desc = desc or "",
        till = getTimestampMs() + math.min((time or 3600) / 60, 480) * 1000})
end

local function draw()
    local player = getSpecificPlayer(0)
    if not player or player:isDead() then list = {}; return end
    local now = getTimestampMs()
    local width, height = getCore():getScreenWidth(), getCore():getScreenHeight()
    local text = getTextManager()
    for i = #list, 1, -1 do
        local m = list[i]
        local left = m.till - now
        local dist = BanditUtils.DistTo(m.x, m.y, player:getX(), player:getY())
        if left <= 0 or dist < 5 then
            table.remove(list, i)
        elseif dist < 1000 then
            local sx = (isoToScreenX(0, m.x, m.y, 0))
            local sy = (isoToScreenY(0, m.x, m.y, 0))
            local cx, cy = width / 2, height / 2
            local dx, dy = sx - cx, sy - cy
            local scale = math.min(1, (cx - EDGE) / math.max(math.abs(dx), 1), (cy - EDGE) / math.max(math.abs(dy), 1))
            local x, y = math.floor(cx + dx * scale), math.floor(cy + dy * scale)
            local alpha = math.min(1, left / 3000) * 0.85
            local c = m.color
            if m.tex then UIManager.DrawTexture(m.tex, x - SIZE / 2, y - SIZE / 2, SIZE, SIZE, alpha)
            else text:DrawStringCentre(UIFont.Large, x, y - SIZE / 2, "!", c.r, c.g, c.b, alpha) end
            text:DrawStringCentre(UIFont.Small, x, y + SIZE / 2 + 2, m.desc, c.r, c.g, c.b, alpha)
            text:DrawStringCentre(UIFont.Small, x, y + SIZE / 2 + 16, math.floor(dist) .. " m", 1, 1, 1, alpha * 0.8)
        end
    end
end

local failed = false
Events.OnPreUIDraw.Add(BWOTime.Wrap("markers", function()
    if failed or #list == 0 then return end
    local ok, err = pcall(draw)
    if not ok then failed = true; print("[BWO][ERR] markers: " .. tostring(err)) end
end))
