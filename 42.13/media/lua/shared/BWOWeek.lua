-- Shared rules for the full week: time-based phases, sandbox toggles, and the
-- state (power, protests, nukes) that the server owns and clients follow.
BWOWeek = BWOWeek or {}

BWOWeek.OUTBREAK = 128      -- hour the infected start to turn
BWOWeek.FALLOUT = 171       -- hour the fallout starts (only if nukes went off)
BWOWeek.FALLOUT_END = 2330

-- option value with a default, so that saves made before the option existed work
BWOWeek.Option = function(name, default)
    local vars = SandboxVars.BanditsWeekOneMP
    if vars and vars[name] ~= nil then return vars[name] end
    return default
end

-- everything gets dearer day by day, as in the solo mod
BWOWeek.PriceFactor = function()
    local general = BWOGMD.Get().general
    local day = math.max(0, math.floor((general and general.wa or 0) / 24))
    return BWOWeek.Option("PriceMultiplier", 1) * (1 + BWOWeek.Option("PriceInflation", 26) / 100) ^ day
end

-- how many vanilla zombies may exist, nil = no limit (numbers from the solo mod)
BWOWeek.ZombieMax = function(wa)
    if wa == 83 or wa == 86 then return 1 end
    if wa >= 91 and wa < 94 then return 2 end
    if (wa >= 105 and wa < 108) or (wa >= 114 and wa < 117) then return 3 end
    if wa >= 120 and wa < 128 then return 8 end
    if wa >= 128 and wa < 133 then return 70 end
    if wa >= 133 then return nil end
    return 0
end

-- percent of the remaining civilians that turn each game minute
BWOWeek.TurnChance = function(wa)
    if wa < BWOWeek.OUTBREAK then return 0 end
    if wa < 133 then return 0.4 end
    return 4
end

-- 0 healthy .. 4 dying; used for coughing and vomiting
BWOWeek.SymptomLevel = function(wa)
    if wa < 34 then return 0 end
    if wa < 60 then return 1 end
    if wa < 100 then return 2 end
    if wa < 132 then return 3 end
    return 4
end

BWOWeek.CivilianPrograms = {Resident = true, Civilian = true, Universal = true, Homeless = true, HipHop = true, Party = true, Entertainer = true, Walker = true, Runner = true, Postal = true, Gardener = true, Janitor = true, Vandal = true, Inhabitant = true, Active = true, Medic = true, Fireman = true}

-- people who are glad about a few dollars
BWOWeek.TipPrograms = {Entertainer = true, Homeless = true}

-- what shop staff pay for jewellery and watches; nil = they do not want it
BWOWeek.BUY_LAST, BWOWeek.BUY_MOST = 80, 200     -- last hour, dollars a day for each player
local PIECES = {"^Ring_", "^Necklace", "^Earring_", "^Bracelet_", "^WristWatch_", "^NoseRing_", "^NoseStud_", "^BellyButton_", "^GoldBar$", "^SilverBar$", "^GoldCoin$", "^SilverCoin$",
    "^GoldCup$", "^SilverCup$", "^Pocketwatch$", "^Diamond$", "^Ruby$", "^Emerald$", "^Sapphire$"}
local WORTH = {GoldBar = 120, SilverBar = 50, Diamond = 60, Ruby = 35, Emerald = 35, Sapphire = 35, Pearl = 20, Expensive = 60, Gold = 20, Silver = 8, Pocketwatch = 25, WristWatch = 5}
BWOWeek.Worth = function(item)
    local name, piece, worth = item:getType(), false, 0
    for _, start in ipairs(PIECES) do if string.find(name, start) then piece = true; break end end
    if not piece then return nil end
    if WORTH[name] then return WORTH[name] end
    for word, dollars in pairs(WORTH) do if string.find(name, word, 1, true) then worth = worth + dollars end end
    return worth > 0 and worth or nil
end
BWOWeek.Buys = function(brain)
    local c = Bandit.clanMap
    return brain.cid ~= nil and (brain.cid == c.ShopAssistant or brain.cid == c.Fossoil or brain.cid == c.Gas2Go) and not brain.masterName
end

-- Most people in town are only there to fill it: they walk about, run from zombies and get sick, but nobody can
-- talk to them and they take no interest in anything. That keeps the game fast. Everybody works it out from the number.
BWOWeek.Extra = function(brain)
    if not brain or not brain.id or brain.masterName or brain.led or brain.cured or brain.hostile or brain.hostileP or brain.angryAt then return false end
    local program = brain.program and brain.program.name
    if program == "Walker" or program == "Runner" then return brain.id % 5 > 0 end
    if program == "Inhabitant" then return brain.id % 5 > 1 and not BWOWeek.Buys(brain) end
    return false
end

-- a bodyguard, ordered by phone
BWOWeek.GuardPrice = function() return math.floor(200 * BWOWeek.PriceFactor()) end

-- the computer in the control room under the military base (same place as in the solo mod)
BWOWeek.LAUNCH = {x = 5556, y = 12446, z = -16}

BWOWeek.AtLaunchComputer = function(x, y, z, range)
    local at = BWOWeek.LAUNCH
    return math.floor(z) == at.z and math.abs(x - at.x) <= range and math.abs(y - at.y) <= range
end

-- true while there are bombs and they have not been launched yet
BWOWeek.CanStopNukes = function()
    local gmd = BWOGMD.Get()
    if not BWOWeek.Option("EventFinalSolution", true) then return false end
    return gmd.general ~= nil and not gmd.general.launched and not gmd.general.nuked and gmd.nukes ~= nil and #gmd.nukes > 0
end

BWOWeek.InNuke = function(x, y)
    local gmd = BWOGMD.Get()
    if not gmd.general or not gmd.general.nuked then return false end
    for _, nuke in pairs(gmd.nukes or {}) do
        if BWOUtils.IsInCircle(x, y, nuke.x, nuke.y, nuke.r) then return true end
    end
    return false
end

-- power is driven through the sandbox option; it has to be set on every machine
BWOWeek.ApplyPower = function(on)
    local options = getSandboxOptions()
    options:getOptionByName("ElecShutModifier"):setValue(on and 2147483646 or 0)
    options:toLua()
    getWorld():setHydroPowerOn(on)
end

-- closest NPC running one of the given programs (client only)
function BanditUtils.GetClosestBanditLocationProgram(character, programs)
    local result = {dist = math.huge, x = false, y = false, z = false, id = false}
    local cid = BanditUtils.GetCharacterID(character)
    for id, other in pairs(BanditZombie.GetAllB()) do
        local name = other.brain and other.brain.program and other.brain.program.name
        for _, program in pairs(programs) do
            if name == program and id ~= cid then
                local dist = BanditUtils.DistTo(character:getX(), character:getY(), other.x, other.y)
                if dist < result.dist then
                    result = {dist = dist, x = other.x, y = other.y, z = other.z, id = id}
                end
            end
        end
    end
    return result
end
