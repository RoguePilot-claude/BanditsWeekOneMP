-- Guns that a player gave to a follower keep what is fitted to them. The Bandits mod makes a new gun from its name
-- for every shot, and always passes it through ModifyWeapon: the parts go back on there, silencers included.
BWOGunParts = BWOGunParts or {}

-- Gunz of Marz: silencers and the like change the gun through this module of its framework
local function restat(weapon)
    local ok, factory = pcall(require, "WeaponSystems/Utils/StatsFactory")
    if ok and type(factory) == "table" and factory.ReapplyAllModifiers then factory.ReapplyAllModifiers(weapon) end
end

BWOGunParts.Read = function(weapon)
    local parts, list = {}, weapon:getAllWeaponParts()
    for i = 0, list:size() - 1 do
        local part = list:get(i)
        table.insert(parts, {name = part:getFullType(), condition = part:getCondition()})
    end
    return #parts > 0 and parts or nil
end

BWOGunParts.Fit = function(weapon, parts)
    if not parts then return weapon end
    for _, entry in pairs(parts) do
        local part = instanceItem(entry.name)
        if part and instanceof(part, "WeaponPart") then
            part:setCondition(entry.condition, false)
            weapon:attachWeaponPart(part)
        end
    end
    restat(weapon)
    return weapon
end

local function install()
    if BWOGunParts.modify then return end
    BWOGunParts.modify = BanditUtils.ModifyWeapon
    BanditUtils.ModifyWeapon = function(weapon, brain)
        weapon = BWOGunParts.modify(weapon, brain)
        local guns = weapon and brain and brain.weapons
        if not guns then return weapon end
        for _, slot in ipairs({"primary", "secondary"}) do
            local gun = guns[slot]
            if gun and gun.parts and gun.name == weapon:getFullType() then return BWOGunParts.Fit(weapon, gun.parts) end
        end
        return weapon
    end
end

Events.OnGameStart.Add(install)
Events.OnServerStarted.Add(install)
