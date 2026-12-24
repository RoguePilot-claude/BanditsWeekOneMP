require "AABWOTime"
require "BWOWeek"
require "BWOActions"

-- People have a zombie's body. It reaches a player's game before the message that says who it is, and
-- until then the game runs it as a zombie: it runs up to the player and grabs. Before the first real
-- zombie of the week, a body that nobody has claimed is kept still.
BWOGuard = BWOGuard or {}
BWOGuard.FIRST_ZOMBIE = 83      -- hour; see BWOWeek.ZombieMax
local held = {}          -- bodies that we keep still
local known = {}         -- bodies of ours, and when to look at them again
local lastLine = 0

local function release(body)
    held[body] = nil
    pcall(function() body:setUseless(false) end)
end

local function noZombiesYet()
    local data = BWOGMD.Get()
    local general = data and data.general
    return general ~= nil and general.wa ~= nil and general.wa < BWOGuard.FIRST_ZOMBIE
end

local function claimed(body)
    return BWOLayer.UidOf(body) ~= nil or body:getModData().ProjectALifeOwned == true
end

local function note(body, what)
    local now = getTimestampMs()
    if now - lastLine < 5000 then return end
    lastLine = now
    print("[BWO] guard: " .. what .. " " .. tostring(BWOLayer.UidOf(body)) .. " state " .. tostring(body:getActionStateName()))
end

local function onTick()
    local cell = getCell()
    if not cell or not getPlayer() then return end
    local quiet = noZombiesYet()
    -- the Lua of this game has no next()
    local any = quiet
    if not any then for _ in pairs(held) do any = true; break end end
    if not any then return end
    local list = cell:getZombieList()
    local now = getTimestampMs()
    for i = 0, list:size() - 1 do
        local body = list:get(i)
        if (known[body] or 0) > now then       -- one of ours, seen a moment ago
        elseif body:isAlive() then
            if claimed(body) then
                held[body] = nil       -- A-Life looks after it now
                known[body] = now + 400 + ZombRand(200)
                local target = quiet and body:getTarget()
                if target and instanceof(target, "IsoPlayer") and not Bandit.IsHostile(body) then note(body, "person aims at a player:") end
            elseif quiet then
                if not body:isUseless() then
                    held[body] = true
                    body:setUseless(true)
                end
                if body:getTarget() then
                    note(body, "unclaimed body held")
                    ProjectALife.AIFence.untarget(body)
                end
            elseif held[body] then
                release(body)
            end
        elseif held[body] then
            release(body)
        end
    end
end

-- residents leave a switch alone for half an hour after a player used it
BWOActions.OnDone(function(action)
    if action.Type ~= "ISToggleLightAction" or not BWOWeek.lightTried then return end
    local at = action.object and action.object:getSquare()
    if at then BWOWeek.lightTried[at:getX() .. "-" .. at:getY() .. "-" .. at:getZ()] = getTimestamp() + 1800 end
end)

local failed = false
local ticks = 0
Events.OnTick.Add(BWOTime.Wrap("guard", function()
    ticks = ticks + 1
    if failed or ticks % 2 == 0 then return end
    local ok, err = pcall(onTick)
    if not ok then
        failed = true
        for body in pairs(held) do release(body) end
        print("[BWO][ERR] guard: " .. tostring(err))
        return
    end
    if ticks % 601 == 0 then
        known = {}
        -- bodies that left the map; the game may use the same body again for a real zombie
        local list, here = getCell() and getCell():getZombieList(), {}
        for i = 0, list and list:size() - 1 or -1 do here[list:get(i)] = true end
        for body in pairs(held) do
            if not here[body] then release(body) end
        end
    end
end))
