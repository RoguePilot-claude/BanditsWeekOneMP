require "BWOWeek"

-- Works together with Gunz of Marz and Brita's Armor Pack (Build 42) when the server has them:
-- some of the people get a gun or clothes from those mods instead of the ordinary ones.
-- Nothing here is needed: an item that does not exist is never used.
BWOModGear = BWOModGear or {}

local function marz(...)
    local list = {...}
    for i = 1, #list do list[i] = "MarzGuns." .. list[i] end
    return list
end

local function brita(...)
    local list = {...}
    for i = 1, #list do list[i] = "Base." .. list[i] end
    return list
end

BWOModGear.weapons = {
    ["Base.AssaultRifle"] = marz("M16A1", "M16A2", "M16A3", "CAR15", "XM177", "AR15"),
    ["Base.AssaultRifle2"] = marz("M14", "FAL", "G3", "M1_GARAND"),
    ["Base.HuntingRifle"] = marz("M24", "REMINGTON_700", "MODEL_70"),
    ["Base.VarmintRifle"] = marz("MINI_14", "REMINGTON_700", "SKS"),
    ["Base.Shotgun"] = marz("MOSSBERG_590", "REMINGTON_870", "BENELLI_M4", "SPAS12"),
    ["Base.DoubleBarrelShotgun"] = marz("DOUBLEBARREL", "STEVENS_555"),
    ["Base.Pistol"] = marz("M92FS", "GLOCK17", "P226", "HIPOWER"),
    ["Base.Pistol2"] = marz("M1911", "USP"),
    ["Base.Pistol3"] = marz("DEAGLE"),
    ["Base.Revolver"] = marz("PYTHON", "COLT_SINGLE"),
    ["Base.Revolver_Long"] = marz("SW629", "PYTHON"),
    ["Base.Revolver_Short"] = marz("DETECTIVE_38"),
}

-- always something for the same place on the body, so that it fits the rest of the outfit
BWOModGear.clothing = {
    ["Base.Vest_BulletArmy"] = brita("Armor_PSGT", "Armor_Flak", "Armor_PTOA_Woodland", "Armor_PTOA_Olive"),
    ["Base.Vest_BulletDesert"] = brita("Armor_PSGT_Desert", "Armor_PTOA_Tan"),
    ["Base.Vest_BulletSWAT"] = brita("Armor_SWAT", "Armor_PSGT_Black"),
    ["Base.Vest_BulletPolice"] = brita("Armor_PSGT_Riot", "Armor_SWAT"),
    ["Base.Vest_BulletBlack"] = brita("Armor_PSGT_Black", "Armor_VBSS"),
    ["Base.Hat_GasMask"] = brita("Gasmask_M17", "Gasmask_M40", "Gasmask_MCU"),
    ["Base.Shoes_ArmyBoots"] = brita("OD_Boots", "OD_Boots_Black"),
    ["Base.Shoes_ArmyBootsDesert"] = brita("OD_Boots_Tan"),
}

local usable

-- keeps only what the installed mods really have
local function load()
    usable = {weapons = {}, clothing = {}, count = 0}
    for _, kind in ipairs({"weapons", "clothing"}) do
        for vanilla, list in pairs(BWOModGear[kind]) do
            local good = {}
            for _, itemType in ipairs(list) do
                if getScriptManager():FindItem(itemType) and (kind ~= "weapons" or BanditWeapons.Make(itemType, 2)) then table.insert(good, itemType) end
            end
            if #good > 0 then usable[kind][vanilla] = good end
            usable.count = usable.count + #good
        end
    end
    print("[BWO] gear from other mods: " .. usable.count)
end

local function swap(kind, itemType, chance)
    local list = usable[kind][itemType]
    if list and ZombRand(100) < chance then return list[ZombRand(#list) + 1] end
    return itemType
end

-- a changed copy; the list of the Bandits mod itself stays as it is
BWOModGear.Dress = function(bandit)
    local chance = BWOWeek.Option("ModGear", 50)
    local ret = {}
    for k, v in pairs(bandit) do ret[k] = v end
    for _, kind in ipairs({"weapons", "clothing"}) do
        if bandit[kind] then
            ret[kind] = {}
            for slot, itemType in pairs(bandit[kind]) do ret[kind][slot] = swap(kind, itemType, chance) end
        end
    end
    return ret
end

local function install()
    if BWOModGear.original then return end
    load()
    if usable.count == 0 then return end
    BWOModGear.original = BanditCustom.GetFromClan
    BanditCustom.GetFromClan = function(cid)
        local list = BWOModGear.original(cid)
        local ret = {}
        for bid, bandit in pairs(list) do ret[bid] = BWOModGear.Dress(bandit) end
        return ret
    end
end

if isServer() then
    Events.OnServerStarted.Add(install)
end
