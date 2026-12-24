require "BWOTalk"
-- The player's side of the companion who cannot die: enough hits in a short time knock them down.
local HITS, WITHIN = 5, 20000
local hits, asked = {}, {}
local function onHit(zombie)
    local brain = BanditBrain.Get(zombie)
    if not brain or not brain.buddy or brain.down or not BanditUtils.IsController(zombie) then return end
    local now, list = getTimestampMs(), {}
    for _, at in ipairs(hits[brain.id] or {}) do if now - at < WITHIN then table.insert(list, at) end end
    if #list > 0 and now - list[#list] < 200 then return end      -- the same blow, told twice
    table.insert(list, now); hits[brain.id] = list
    if #list >= HITS and (asked[brain.id] or 0) < now then
        asked[brain.id], hits[brain.id] = now + 2000, nil
        sendClientCommand(getSpecificPlayer(0), "BWOBuddy", "Down", {id = brain.id})
    end
end
Events.OnHitZombie.Add(onHit)
if Events.ProjectALife_NpcHit then Events.ProjectALife_NpcHit.Add(onHit) end

BWOBuddyMenu = {}
-- the menu calls with empty places at the end, which the game's own function refuses
local function send(player, command, id) sendClientCommand(player, "BWOBuddy", command, {id = id}) end

BWOBuddyMenu.Fill = function(player, menu, brain, bandit)
    local id = brain.id
    if brain.buddy then menu:addOption("Stop being my companion", player, send, "Unset", id)
    else
        menu:addOption("Be my companion (can't die)", player, send, "Set", id)
        menu:addOption("Bandage wounds", player, send, "Treat", id)
    end
end
