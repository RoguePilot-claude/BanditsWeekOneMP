require "BWOWeek"
require "BWOWitness"
require "BWOWork"

-- Right-click somebody to talk to them.
BWOTalk = BWOTalk or {}

BWOTalk.maxFollowers = 3
local RANGE = 8
local GREEN, RED = {0.4, 1, 0.4}, {1, 0.3, 0.3}

local function pick(list) return list[ZombRand(#list) + 1] end

local function hour() return BWOGMD.Get().general.wa or 0 end

-- shows the words above the NPC, here and for the players around
BWOTalk.Reply = function(bandit, brain, text, color, anim)
    color = color or GREEN
    bandit:addLineChatElement(text, color[1], color[2], color[3])
    sendClientCommand(getSpecificPlayer(0), "BWOTalk", "Say", {id = brain.id, text = text, anim = anim})
    if anim and BanditUtils.IsController(bandit) then
        local player = getSpecificPlayer(0)
        Bandit.ClearTasks(bandit)
        Bandit.AddTask(bandit, {action = "FaceLocation", anim = anim, x = player:getX(), y = player:getY(), z = player:getZ(), time = 150})
    end
end

BWOTalk.Place = function(player)
    local zones = getZones(player:getX(), player:getY(), 0)
    for i = 0, zones and zones:size() - 1 or -1 do
        if zones:get(i):getType() == "Region" then return zones:get(i):getName() end
    end
    return nil
end

BWOTalk.topics = {
    {"Say hello", function() return pick({"Hey there!", "Hello!", "Hi! Lovely day, isn't it?", "Howdy."}), "WaveHi" end},
    {"How are you?", function(bandit)
        if BWOLayer.HealthShare(bandit) < 0.4 then return pick({"I think I'm going to die!", "Please... I need help!"}) end
        local mine = BanditBrain.Get(bandit)
        if mine and mine.cured then return "Much better, thanks to your medicine!" end
        local level = BWOWeek.SymptomLevel(hour())
        if level == 0 then return pick({"I'm great! A little stressed lately...", "Good, thanks! People are acting strangely, though.", "Excellent, how are you?"}) end
        if level == 1 then return pick({"Fine... just a slight headache.", "Ugh, a headache, and I feel sick..."}) end
        if level == 2 then return pick({"Not well, honestly. This cough won't stop.", "I'm coughing up a lung here..."}) end
        return pick({"I'm really sick...", "Yesterday I was okay. Today I feel terrible!", "I've never felt this bad in my life..."})
    end},
    {"What's your name?", function(bandit, brain) return "I'm " .. (brain.fullname or "nobody") .. "." end},
    {"Heard any news?", function()
        local wa = hour()
        if wa < 24 then return pick({"Same old, same old.", "They say it's going to be a warm week.", "Some fools were fighting in town last night."}) end
        if wa < 48 then return pick({"Half my office called in sick.", "There's something going around. Wash your hands."}) end
        if wa < 72 then return pick({"More police than usual, don't you think?", "People are angry. Stay away from the crowds."}) end
        if wa < 96 then return pick({"I saw soldiers on the road out of town.", "The hospital is full, my sister works there."}) end
        if wa < 128 then return pick({"They're not telling us something.", "I'm packing my car. You should too."}) end
        return pick({"Run! What are you standing here for?", "They're eating people!"})
    end},
    {"Where are we?", function()
        local place = BWOTalk.Place(getSpecificPlayer(0))
        return place and "This is " .. place .. ". Are you lost?" or "The middle of nowhere, friend."
    end},
    {"Are you armed?", function(bandit)
        local weapons = Bandit.GetWeapons(bandit) or {}
        for _, slot in ipairs({"primary", "secondary"}) do
            if weapons[slot] and weapons[slot].name then return "I carry a gun, so don't try anything." end
        end
        return pick({"No! Why do you ask?", "Do I look like I need a weapon?"})
    end},
}

local function sync(bandit, brain) Bandit.ForceSyncPart(bandit, {id = brain.id, master = brain.master, masterName = brain.masterName, joined = brain.joined, home = brain.home, program = brain.program, hostileP = brain.hostileP}) end

local function setProgram(bandit, brain, program)
    Bandit.ClearTasks(bandit)
    Bandit.SetProgram(bandit, program, {})
    sync(bandit, brain)
end

local function followers(name)
    local count = 0
    for _, light in pairs(BanditZombie.CacheLightB) do
        -- those who wait somewhere do not count
        if light.brain and light.brain.masterName == name and light.brain.program and light.brain.program.name == "Companion" then count = count + 1 end
    end
    return count
end

-- the NPC may have died, left or turned while the menu was open
local function alive(id)
    local bandit = BanditZombie.Cache[id]
    local brain = bandit and bandit:isAlive() and BanditBrain.Get(bandit)
    if not brain or not brain.program or brain.hostile or brain.hostileP then return nil end
    return bandit, brain
end
BWOTalk.Alive = alive

BWOTalk.Topic = function(player, id, topic)
    local bandit, brain = alive(id)
    if not bandit then return end
    local text, anim = topic[2](bandit, brain)
    BWOTalk.Reply(bandit, brain, text, GREEN, anim or pick({"Talk1", "Talk2", "Talk3", "Talk4", "Talk5"}))
end

BWOTalk.Follow = function(player, id)
    local bandit, brain = alive(id)
    if not bandit then return end
    local name = player:getUsername()
    -- those who came along before may always follow again
    if brain.masterName ~= name and not brain.cured and followers(name) >= BWOTalk.maxFollowers then
        return BWOTalk.Reply(bandit, brain, "You have enough people with you. Ask one of them to wait first.", GREEN)
    end
    brain.master = BanditUtils.GetCharacterID(player)
    if brain.masterName ~= name then brain.joined = getTimestamp() end
    brain.masterName = name
    brain.home = false
    setProgram(bandit, brain, "Companion")
    BWOTalk.Reply(bandit, brain, pick({"Got it, I'll follow.", "Okay, lead the way.", "I'm right behind you."}))
end

BWOTalk.Stay = function(player, id)
    local bandit, brain = alive(id)
    if not bandit then return end
    brain.home = {x = bandit:getX(), y = bandit:getY(), z = math.floor(bandit:getZ())}
    setProgram(bandit, brain, "StayPut")
    BWOTalk.Reply(bandit, brain, pick({"Alright, I'll stay here.", "I should have brought a book."}))
end

BWOTalk.Leave = function(player, id)
    local bandit, brain = alive(id)
    if not bandit then return end
    if brain.buddy then sendClientCommand(player, "BWOBuddy", "Unset", {id = id}) end
    brain.master, brain.masterName, brain.home = false, false, false
    setProgram(bandit, brain, "Walker")
    BWOTalk.Reply(bandit, brain, pick({"Fine, I thought you needed me!", "Okay. Take care."}))
end

BWOTalk.Apologise = function(player, id)
    local bandit, brain = alive(id)
    if not bandit then return end
    setProgram(bandit, brain, brain.calmProgram or "Walker")
    BWOTalk.Reply(bandit, brain, pick({"It's okay... I forgive you.", "Just don't do that again."}))
end

BWOTalk.Tip = function(player, id)
    local bandit, brain = alive(id)
    if not bandit or BWOItemTransfer.GetCash(player) < 5 then return end
    sendClientCommand(player, "BWOServices", "Tip", {id = id})
    BWOTalk.Reply(bandit, brain, pick({"Thank you! That is very kind.", "Bless you, friend.", "You made my day!"}), GREEN, brain.program.name == "Homeless" and "Yes" or nil)
end

BWOTalk.Heal = function(player, id)
    local bandit, brain = alive(id)
    if not bandit or not BWOWork.CanHeal(player, bandit) then return end
    BWOWork.Heal(player, id)
    BWOTalk.Reply(bandit, brain, pick({"Thank you, doctor!", "That feels much better.", "You saved my life."}), GREEN, "Yes")
end

BWOTalk.Insult = function(player, id)
    local bandit, brain = alive(id)
    if not bandit then return end
    if ZombRand(3) == 0 and BWOWeek.CivilianPrograms[brain.program.name] then
        BWOTalk.Reply(bandit, brain, "Say that again! Come on!", RED)
        BWOWitness.Change(bandit, brain, "Active", true)
    else
        BWOTalk.Reply(bandit, brain, pick({"What is wrong with you?", "Same to you!", "Leave me alone."}), RED, "Talk3")
    end
end

local function onMenu(playerNum, context, worldobjects, test)
    local player = getSpecificPlayer(playerNum)
    local square = BanditCompatibility.GetClickedSquare()
    if test or not player or not square or player:getVehicle() then return end

    local best, bandit, brain = 2.2, nil, nil
    for id, light in pairs(BanditZombie.CacheLightB) do
        local dist = BanditUtils.DistTo(light.x, light.y, square:getX() + 0.5, square:getY() + 0.5)
        if dist < best and BanditUtils.DistTo(light.x, light.y, player:getX(), player:getY()) < RANGE then
            local b, br = alive(id)
            if b and not BWOWeek.Extra(br) and math.floor(b:getZ()) == math.floor(player:getZ()) then best, bandit, brain = dist, b, br end
        end
    end
    if not bandit then return end

    local id = brain.id
    local program = brain.program.name
    local name = brain.fullname or "stranger"
    -- replaces the bare entry of the Bandits mod
    if brain.fullname then context:removeOptionByName(brain.fullname) end
    local option = context:addOptionOnTop("Talk to " .. name)
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(option, menu)

    local mine = brain.masterName == player:getUsername()
    if mine then
        if program == "StayPut" then menu:addOption("Follow me", player, BWOTalk.Follow, id)
        else menu:addOption("Wait here", player, BWOTalk.Stay, id) end
        BWOGearMenu.Fill(player, context, menu, brain)
        BWOBuddyMenu.Fill(player, menu, brain, bandit)
        menu:addOption("Go your own way", player, BWOTalk.Leave, id)
    elseif program == "Active" then
        menu:addOption("Sorry about that", player, BWOTalk.Apologise, id)
    elseif not brain.masterName and (program == "Survivor" or BWOWeek.CivilianPrograms[program]) then
        menu:addOption("Follow me", player, BWOTalk.Follow, id)
    end
    if BWOWeek.TipPrograms[program] then
        local tip = menu:addOption("Give $5", player, BWOTalk.Tip, id)
        if BWOItemTransfer.GetCash(player) < 5 then tip.notAvailable = true end
    end
    if BWOWork.CanHeal(player, bandit) then menu:addOption("Treat wounds", player, BWOTalk.Heal, id) end
    BWOFavoursMenu.Fill(player, context, menu, brain)
    for _, topic in ipairs(BWOTalk.topics) do menu:addOption(topic[1], player, BWOTalk.Topic, id, topic) end
    if not mine then menu:addOption("Insult", player, BWOTalk.Insult, id) end
end

local function onServerCommand(module, command, args)
    if module == "BWOTalk" and command == "Ride" then
        local player = getSpecificPlayer(0)
        if player then player:setHaloNote(args.text, 120, 255, 120, 250) end
        return
    end
    if module ~= "BWOTalk" or command ~= "Say" then return end
    local bandit = BanditZombie.Cache[args.id]
    if not bandit then return end
    bandit:addLineChatElement(args.text, GREEN[1], GREEN[2], GREEN[3])
    -- somebody else talks to a person that this game moves
    if args.anim and bandit:isAlive() and BanditUtils.IsController(bandit) then
        Bandit.ClearTasks(bandit)
        Bandit.AddTask(bandit, {action = "FaceLocation", anim = args.anim, x = args.x, y = args.y, z = args.z, time = 150})
    end
end

Events.OnFillWorldObjectContextMenu.Add(onMenu)
Events.OnServerCommand.Add(onServerCommand)
