require "BWOServices"
require "BWOAnger"
require "BWOPlaceEvents"

-- Small favours: what people have heard, food and medicine for them, orders for a fight, and what the police pay for criminals.
BWOFavours = BWOFavours or {}
BWOFavours.REWARD = 25
BWOFavours.POLICE_LAST = 110        -- the same hour the police stop answering calls
BWOFavours.FAR = 900                -- tiles; a marker further away than 1000 is not drawn

local function answer(player, text, good) sendServerCommand(player, "BWOServices", "Answer", {text = text, good = good == true}) end
local function hour() return BWOGMD.Get().general.wa or 0 end

-- somebody friendly within reach, with their brain
local function person(player, args)
    local id = tonumber(args.id)
    local brain, body = id and GetBanditClusterData(id)[id], id and BanditZombie.Cache[id]
    if not brain or not brain.program or brain.hostile or brain.hostileP or not body or not body:isAlive() then return nil end
    if BanditUtils.DistTo(body:getX(), body:getY(), player:getX(), player:getY()) > 10 then return nil end
    return brain, body
end

local function say(brain, text) sendServerCommand("BWOTalk", "Say", {id = brain.id, text = text}) end

-- ---------- what have you heard? ----------
local RUMOURS = {
    ArmyGuards = {text = "The army has closed a road.", icon = "media/ui/bwo_army.png", desc = "Army road block"},
    GunshopGuard = {text = "They put a guard at the gun shop.", icon = "media/ui/sheriff.png", desc = "Guarded gun shop"},
    PolishHooligans = {text = "Stay away from there, that gang is looking for trouble.", icon = "media/ui/bwo_crew.png", desc = "Hooligans"},
    CarMechanic = {text = "Somebody left a car to be repaired.", icon = "media/ui/bwo_crew.png", desc = "Car at the garage"},
    Protest = {text = "People want to protest there.", icon = "media/ui/protests.png", desc = "Protest"},
}
local asked = {}
BWOFavours.Rumour = function(player, args)
    local brain = person(player, args)
    if not brain then return end
    local name, now = player:getUsername(), getTimestamp()
    if now - (asked[name] or 0) < 2 then return end
    asked[name] = now
    -- one person knows one thing
    if hour() >= BWOWeek.OUTBREAK then return say(brain, "I only know that we have to get away from here!") end
    if brain.rumour then return say(brain, "I already told you all I know.") end
    local told = BWOGMD.GetServer().rumours or {}
    BWOGMD.GetServer().rumours = told
    told[name] = told[name] or {}
    local best, dist = nil, BWOFavours.FAR
    for _, event in ipairs(BWOGMD.GetServer().placeEvents or {}) do
        local d = RUMOURS[event.phase] and BanditUtils.DistTo(event.x, event.y, player:getX(), player:getY())
        if d and d < dist and not told[name][event.phase .. event.x .. "," .. event.y] then best, dist = event, d end
    end
    if not best then return say(brain, "Nothing new around here.") end
    told[name][best.phase .. best.x .. "," .. best.y] = true
    brain.rumour = true
    local r = RUMOURS[best.phase]
    say(brain, r.text)
    sendServerCommand(player, "BWOFavours", "Rumour", {x = best.x, y = best.y, icon = r.icon, desc = r.desc})
end

-- ---------- food and medicine ----------
local function isFood(item) return instanceof(item, "Food") and not item:isRotten() and (item:getHungerChange() or 0) < 0 end
BWOFavours.Give = function(player, args)
    local brain = person(player, args)
    local item = brain and tonumber(args.item) and player:getInventory():getItemWithIDRecursiv(tonumber(args.item))
    local container = item and item:getContainer()
    if not container or item:isEquipped() or item:isFavorite() then return end
    local text
    if item:getFullType() == "Base.Antibiotics" then
        if brain.cured or not BWOWeek.CivilianPrograms[brain.program.name] or BWOWeek.SymptomLevel(hour()) == 0 then return end
        -- whoever took them does not turn, and will always come along
        brain.cured = true
        text = "Thank you... I will never forget this. If you need me, just ask."
    elseif isFood(item) and brain.program.name == "Homeless" then
        if brain.fed == math.floor(hour() / 24) then return say(brain, "Thank you, but I have enough for today.") end
        brain.fed = math.floor(hour() / 24)
        text = "Food! Bless you, friend."
    else return end
    container:Remove(item)
    sendRemoveItemFromContainer(container, item)
    sendServerCommand("BWOLayer", "Part", {id = brain.id, cured = brain.cured, fed = brain.fed})
    say(brain, text)
    BWOBody.Less(player, CharacterStat.BOREDOM, 20)
    BWOBody.Less(player, CharacterStat.UNHAPPINESS, 15)
end

-- ---------- orders for a fight, to everybody who follows this player ----------
local ORDERS = {
    hold_fire = "Your people hold their fire.", fire_free = "Your people shoot when they have to.",
    melee_only = "Your people fight without guns.", guns_needed = "Your people may use their guns.",
    pickup_use = "Your people pick up what they can use.", pickup_off = "Your people leave things where they are.",
}
BWOFavours.Fight = function(player, args)
    local text, C = ORDERS[args.order], ProjectALife.Companions
    if not text then return end
    if #C.roster(C.playerKey(player)) == 0 then return answer(player, "You have nobody with you.") end
    if C.order(player, {uid = "all", order = args.order}) == true then answer(player, text, true) end
end

-- ---------- the police pay for criminals ----------
local wanted
local function isWanted(brain)
    if not wanted then
        wanted = {}
        for _, name in ipairs({"CriminalWhite", "CriminalBlack", "CriminalClassy", "BanditSpike", "Biker", "SuicideBomber"}) do
            if Bandit.clanMap[name] then wanted[Bandit.clanMap[name]] = true end
        end
    end
    -- townspeople who only defended themselves are nobody's enemy, and never "hostile"
    return brain.hostile == true and not brain.masterName and wanted[brain.cid] == true
end
BWOFavours.Killed = function(player, uid)
    if not player or not instanceof(player, "IsoPlayer") or hour() >= BWOFavours.POLICE_LAST or not BWOGMD.Get().general.gameStarted then return end
    local id = BWOLayer.IdOfUid(uid)
    local brain = id and (GetBanditClusterData(id)[id] or BWOAnger.gone[id] and BWOAnger.gone[id].brain)
    if not brain or brain.paid or not isWanted(brain) then return end
    brain.paid = true
    local paid = BWOMoney.Earn(player, BWOFavours.REWARD * BWOWeek.PriceFactor())
    answer(player, "The police pay you $" .. paid .. " for stopping a criminal.", true)
end

if isServer() then
    Events.OnClientCommand.Add(function(module, command, player, args)
        if module ~= "BWOFavours" or player:isDead() or type(args) ~= "table" then return end
        if command == "Rumour" then BWOFavours.Rumour(player, args)
        elseif command == "Give" then BWOFavours.Give(player, args)
        elseif command == "Fight" then BWOFavours.Fight(player, args) end
    end)
end
