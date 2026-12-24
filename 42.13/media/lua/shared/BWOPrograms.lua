BanditPrograms = BanditPrograms or {}

-- this is a collection of universal subprograms that are shared by main npc programs.

BanditPrograms.GoAndDo = function(bandit, point, task, precision, checkCollision, run)
    local tasks = {}

    if precision == nil then precision = 0.7 end
    if checkCollision == nil then checkCollision = true end
    if run == nil then run = false end

    local square = getCell():getGridSquare(point.x, point.y, point.z)
    if not square then return tasks end

    local asquare = square
    if not square:isNotBlocked(false) then
        asquare = BanditUtils.GetAccessSquare(square, bandit)
    end
    if not asquare then return tasks end

    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()
    local ax, ay, az = asquare:getX(), asquare:getY(), asquare:getZ()

    local collide
    if checkCollision then
        collide = LosUtil.lineClearCollide(
            math.floor(bx), math.floor(by), math.floor(bz),
            math.floor(ax), math.floor(ay), math.floor(az),
            false
        ) 
    else
        collide = false
    end

    local walkType = "Walk"
    if run then walkType = "Run" end
    local dist = BanditUtils.DistTo(bx, by, ax + 0.5, ay + 0.5)
    if dist > precision or collide then
        table.insert(tasks, BanditUtils.GetMoveTask(0, ax, ay, az, walkType, dist, false))
        return tasks
    else
        table.insert(tasks, task)
        return tasks
    end
end

BanditPrograms.MetalDrum = function(bandit)
    local tasks = {}
    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()
    local metaldrum, dist = BWOMap.InteractableFind("metaldrum", bx, by, bz)
    if metaldrum and dist < 20 then
        local isoMetaldrum = BanditUtils.GetIsoObject(metaldrum.x, metaldrum.y, metaldrum.z, "Metal Drum")
        if isoMetaldrum then
            if isoMetaldrum:isLit() then
                local anim = BanditUtils.Choice({"WarmHands", "Gest1", "GestNo", "GestYes"})
                local task = {action="FaceLocation", x=metaldrum.x, y=metaldrum.y, time=500, anim=anim}
                local subTasks = BanditPrograms.GoAndDo(bandit, metaldrum, task, 0.7, true, false)
                if #subTasks > 0 then return subTasks end
            else
                isoMetaldrum:addFuel(100)
                isoMetaldrum:setLit(true)
            end
        end
    end
    return tasks
end

BanditPrograms.Boombox = function(bandit)
    local tasks = {}
    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()
    local boombox, dist = BWOMap.InteractableFind("boombox", bx, by, bz)
    if boombox and dist < 20 then
        local isoBoombox = BanditUtils.GetIsoObject(boombox.x, boombox.y, boombox.z, "Boombox")
        if isoBoombox then
            local jukebox = BWOJukebox.Get(boombox.x, boombox.y, boombox.z)
            if not jukebox then
                jukebox = BWOJukebox.Add(boombox.x, boombox.y, boombox.z)
            end
            if jukebox.on then
                local anim = BanditUtils.Choice({"Smoke", "Gest1", "GestNo", "GestYes", "WipeBrow", "WipeHead"})
                local task = {action="FaceLocation", x=boombox.x, y=boombox.y, time=500, anim=anim}
                local subTasks = BanditPrograms.GoAndDo(bandit, boombox, task, 1.7, true, false)
                if #subTasks > 0 then return subTasks end
            else
                BWOJukebox.TurnOn(boombox.x, boombox.y, boombox.z)
            end
        end
    end
    return tasks
end

BanditPrograms.Symptoms = function(bandit)
    local tasks = {}

    local id = BanditUtils.GetCharacterID(bandit)
    local gameTime = getGameTime()
    local hour = gameTime:getHour()
    local minute = gameTime:getMinutes()

    local rn = ZombRand(20)
    if rn < 14 then
        local sound 
        if bandit:isFemale() then
            sound = "ZSCoughF" .. (1 + ZombRand(4))
        else
            sound = "ZSCoughM" .. (1 + ZombRand(4))
        end
        local task = {action="Time", anim="Cough", sound=sound, time=100}
        table.insert(tasks, task)
        return tasks
    elseif rn == 14 then
        local task = {action="Time", anim="PainTorso", time=100}
        table.insert(tasks, task)
        return tasks
    elseif rn == 15 then
        local task = {action="Time", anim="PainStomach1", time=100}
        table.insert(tasks, task)
        return tasks
    elseif rn == 16 then
        local task = {action="Time", anim="PainStomach2", time=100}
        table.insert(tasks, task)
        return tasks
    elseif rn == 17 then
        local task = {action="Time", anim="FeelFeint", time=100}
        table.insert(tasks, task)
        return tasks
    else
        local sound = "ZSVomit" .. (1 + ZombRand(4))
        local task = {action="Vomit", anim="Vomit", sound=sound, time=100}
        table.insert(tasks, task)

        return tasks
    end

    return tasks
end

BanditPrograms.FallbackAction = function(bandit)
    local tasks = {}
    local action = ZombRand(10)

    if action == 0 then
        local task = {action="Time", anim="ShiftWeight", time=200}
        table.insert(tasks, task)
    elseif action == 1 then
        local task = {action="Time", anim="ChewNails", time=200}
        table.insert(tasks, task)
    elseif action == 2 then
        local task = {action="Time", anim="Smoke", time=200}
        table.insert(tasks, task)
        table.insert(tasks, task)
        table.insert(tasks, task)
    elseif action == 3 then
        local task = {action="Time", anim="PullAtCollar", time=200}
        table.insert(tasks, task)
    elseif action == 4 then
        local task = {action="Time", anim="Sneeze", time=200}
        table.insert(tasks, task)
        addSound(getPlayer(), bandit:getX(), bandit:getY(), bandit:getZ(), 7, 60)
    elseif action == 5 then
        local task = {action="Time", anim="WipeBrow", time=200}
        table.insert(tasks, task)
    elseif action == 6 then
        local task = {action="Time", anim="WipeHead", time=200}
        table.insert(tasks, task)
    else
        local task = {action="Time", anim="ChewNails", time=200}
        table.insert(tasks, task)
    end

    return tasks
end

-- length: tiles in one go, 8 if not given
BanditPrograms.FollowRoad = function(bandit, walkType, length)

    local function getGroundQuality(square)
        local quality
        local objects = square:getObjects()
        for i=0, objects:size()-1 do
            local object = objects:get(i)
            if object then
                local sprite = object:getSprite()
                if sprite then
                    local spriteName = sprite:getName()
                    if spriteName then
                        
                        if string.find(spriteName, "tilesandstone", 1, true) then
                            -- best quality pedestrian pavements
                            quality = 1
                            break
                        elseif string.find(spriteName, "street", 1, true) then
                            local spriteProps = sprite:getProperties()
                            if spriteProps:has(IsoFlagType.attachedFloor) then
                                local material = spriteProps:get("FootstepMaterial")
                                if material == "Gravel" then
                                    -- gravel path
                                    quality = 1 -- 2
                                else
                                    -- probably main road
                                    quality = 4
                                end
                            else
                                -- probably parking
                                quality = 1 -- 3
                            end

                            break
                        end
                    end
                end
            end
        end
        return quality
    end

    local tasks = {}

    local player = getSpecificPlayer(0)
    if not player then return {} end

    local cell = bandit:getCell()
    local bx = bandit:getX()
    local by = bandit:getY()
    local bz = bandit:getZ()

    -- react to cars

    local vehicleList = {}
    --[[
    local npcVehicles = BWOVehicles.tab
    for k, v in pairs(npcVehicles) do
        if v:getController() and not v:isStopped() then
            vehicleList[k] = v
        end
    end]]

    local playerVehicle = player:getVehicle()
    if playerVehicle and not playerVehicle:isStopped() then
        vehicleList[playerVehicle:getId()] = playerVehicle
    end

    for id, vehicle in pairs(vehicleList) do
        local vx = vehicle:getX()
        local vy = vehicle:getY()
        local dist = BanditUtils.DistTo(bx, by, vx, vy)
        if dist < 10 then
            local vay = vehicle:getAngleY()
            local ba = bandit:getDirectionAngle()

            -- angles of cars are 90 degrees rotated compared to character angles
            -- normalize this
            vay = vay - 90
            if vay < -180 then vay = vay + 360 end

            local escapeAngle = vay - 90
            if escapeAngle < 180 then escapeAngle = escapeAngle + 360 end 

            local theta = escapeAngle * math.pi * 0.00555555--/ 180
            local lx = math.floor(10 * math.cos(theta) + 0.5)
            if bx > vx then 
                lx = math.abs(lx) 
            else
                lx = -math.abs(lx) 
            end

            local ly = math.floor(10 * math.sin(theta) + 0.5)
            if by > vy then 
                ly = math.abs(ly) 
            else
                ly = -math.abs(ly) 
            end
            
            -- print ("should escape to lx: " .. lx .. " ly: " .. ly)
            table.insert(tasks, BanditUtils.GetMoveTask(0, bx + lx, by + ly, 0, "Run", 10, false))
            return tasks
            
        end
    end

    local direction = bandit:getForwardDirection()
    local angle = direction:getDirection()
    direction:setLength(length or 8)

    local options = {}
    options[1] = {} -- pavements
    options[2] = {} -- gravel roads
    options[3] = {} -- parkings
    options[4] = {} -- main roads
    options[5] = {} -- unused

    local step = 0.785398163 / 2 -- 22.5 deg
    for i = 0, 14 do
        for j=-1, 1, 2 do
            local newangle = angle + (i * j * step)
            if newangle > 6.283185304 then newangle = newangle - 6.283185304 end
            direction:setDirection(newangle)

            local vx = bx + direction:getX()
            local vy = by + direction:getY()
            local vz = bz
            local square = cell:getGridSquare(vx, vy, vz)
            if square and square:isOutside() then
                local groundQuality = getGroundQuality(square)
                if groundQuality == 1 then       -- nothing better can come, do not look at the rest
                    return {BanditUtils.GetMoveTask(0, vx, vy, vz, walkType, 2, false)}
                elseif groundQuality then
                    table.insert(options[groundQuality], {x=vx, y=vy, z=vz})
                end
            end
        end
    end

    for _, opts in pairs(options) do
        for _, opt in pairs(opts) do
            table.insert(tasks, BanditUtils.GetMoveTask(0, opt.x, opt.y, opt.z, walkType, 2, false))
            return tasks
        end
    end
    
    return tasks
end

BanditPrograms.GoSomewhere = function(bandit, walkType)
    local tasks = {}
    local bx = bandit:getX()
    local by = bandit:getY()
    local bz = bandit:getZ()
    local id = BanditUtils.GetCharacterID(bandit)

    local rnd = math.abs(id) % 4
    local dx = 0
    local dy = 0
    if rnd == 0 then
        dx = 8
    elseif rnd == 1 then
        dy = 8
    elseif rnd == 2 then
        dx = -8
    elseif rnd == 3 then
        dy = -8
    end

    local gameTime = getGameTime()
    local hour = gameTime:getHour()
    if hour % 2 == 0 then
        dx = -dx
        dy = -dy
    end

    table.insert(tasks, BanditUtils.GetMoveTask(0, bx + dx, by + dy, 0, walkType, 10, false))
    return tasks
end

BanditPrograms.Hide = function(bandit)
    local tasks = {}

    if bandit:getSquare():getRoom() then 
        local anim = BanditUtils.Choice({"Spooked1", "Spooked2"})
        local task = {action="Time", anim=anim, time=200}
        table.insert(tasks, task)
        return tasks 
    end

    local rooms = getCell():getRoomList()
    local bx, by = bandit:getX(), bandit:getY()
    local distBest = math.huge
    local tx, ty

    for i = 0, rooms:size() - 1 do
        local room = rooms:get(i)
        if room then
            local roomDef = room:getRoomDef()
            if roomDef then
                local x1, y1, x2, y2 = roomDef:getX(), roomDef:getY(), roomDef:getX2(), roomDef:getY2()

                local cx = (x1 + x2) / 2
                local cy = (y1 + y2) / 2
                local dist = math.abs(bx - cx) + math.abs(by - cy)

                if dist <= distBest then
                    tx, ty = cx, cy
                    distBest = dist
                end
            end
        end
    end

    if tx and ty then
        table.insert(tasks, BanditUtils.GetMoveTask(0, tx, ty, 0, "SneakWalk", distBest, false))
        return tasks
    end

    return tasks
end

BanditPrograms.Cry = function(bandit)
    local tasks = {}

    local task = {action="Cry", time=500}
    table.insert(tasks, task)

    return tasks
end

BanditPrograms.Fallback = function(bandit)
    local tasks = {}

    local anim = BanditUtils.Choice({"WipeBrow", "WipeHead"})
    local task = {action="Time", anim=anim, time=100}
    table.insert(tasks, task)

    return tasks
end

BanditPrograms.WorkArea = {}

BanditPrograms.WorkArea.Cashier = function(bandit, workArea)
    local tasks = {}
    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()
    local register = BWOAreas.FindInteractable("Register", workArea, bx, by, bz)
    if register then
        local isoRegister = BanditUtils.GetIsoObject(register.x, register.y, register.z, "Register")
        if isoRegister then
            local anim = BanditUtils.Choice({"WarmHands", "Gest1", "GestNo", "GestYes"})
            local task = {action="FaceLocation", x=register.x, y=register.y, time=500, anim=anim}
            local subTasks = BanditPrograms.GoAndDo(bandit, register, task, 0.7, true, false)
            if #subTasks > 0 then return subTasks end
        end
    end
    return tasks
end

BanditPrograms.WorkArea.Police = function(bandit, workArea)
    local tasks = {}
    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()
    local cm = getClimateManager()
    local temp = cm:getClimateFloat(4):getFinalValue()

    local outfit = {
        Hat = {"Base.Hat_Police"},
        Shirt = {"Base.Shirt_OfficerWhite", "Base.Shirt_PoliceBlue"},
        Pants = {"Base.Trousers_Police"},
        BeltExtra = {"Base.HolsterSimple_Black"},
        Socks = {"Base.Socks_Ankle_Black"},
        Shoes = {"Base.Shoes_Black"},
    }

    if temp < 20 then
        outfit.Jacket = {"Base.Jacket_Police"}
    end

    local weapons = {
        melee = "Base.Nightstick",
        secondary = BWOLayer.MakeGun("Base.Pistol", 1)
    }
  
    local transformTask = BWOUtils.GetTransformTask(bandit, outfit, weapons)
    if transformTask then
        table.insert(tasks, transformTask)
        return tasks
    end

    return tasks
end

BanditPrograms.WorkArea.Cook = function(bandit, workArea)
    local tasks = {}
    local bx, by, bz = bandit:getX(), bandit:getY(), bandit:getZ()

    local outfit = {
        Hat = {"Base.Hat_ChefHat"},
        Tshirt = {"Base.Tshirt_WhiteLongSleeve"},
        Pants = {"Base.Trousers_Chef"},
        Jacket = {"Base.Jacket_Chef"},
        Socks = {"Base.Socks_Ankle_Black"},
        Shoes = {"Base.Shoes_TrainerTINT"},
    }

    local weapons = {
        melee = "Base.MeatCleaver",
    }

    local recipes = {
        [1] = {
            prepare = {
                ingredients = {"Base.Flour2", "Base.Yeast", "Base.Salt"},
                output = "Base.BreadDough",
                count = 4,
                time = 400,
                anim = "Making"

            },
            cook = {
                ingredients = {"Base.BreadDough"},
                output = {"Base.BreadDough"},
            }
        }
    }
    
  
    local transformTask = BWOUtils.GetTransformTask(bandit, outfit, weapons)
    if transformTask then
        table.insert(tasks, transformTask)
        return tasks
    end

    local selectedRecipe = recipes[1]

    if selectedRecipe.prepare then
        local hasAllIngredients = true
        for _, ingredient in ipairs(selectedRecipe.prepare.ingredients) do
            if not BWOPermaInv.HasType(bandit, ingredient) then
                hasAllIngredients = false
                local itemData = BWOItems.Find(workArea, ingredient)
                if itemData then
                    local task = {action="Collect", time=300, item=itemData}
                    local subTasks = BanditPrograms.GoAndDo(bandit, itemData, task, 0.7, true, false)
                    if #subTasks > 0 then 
                        local itemIso = BanditCompatibility.InstanceItem(ingredient)
                        if itemIso then
                            BWOThinking.AddThinking(bandit, itemIso:getTexture(), "Collect")
                        end
                        return subTasks 
                    end
                end
            end
        end

        if hasAllIngredients then
            local counter = BWOAreas.FindInteractable("Counter", workArea, bx, by, bz)
            if counter then
                local isoCounter = BanditUtils.GetIsoObject(counter.x, counter.y, counter.z, "Counter")
                if isoCounter then
                    local task = {action="Craft", time=selectedRecipe.prepare.time, surface=counter, craftData=selectedRecipe.prepare}
                    local subTasks = BanditPrograms.GoAndDo(bandit, counter, task, 0.7, true, false)
                    if #subTasks > 0 then 
                        local itemIso = BanditCompatibility.InstanceItem(selectedRecipe.prepare.output)
                        if itemIso then
                            BWOThinking.AddThinking(bandit, itemIso:getTexture(), "Craft")
                        end
                        return subTasks 
                    end
                end
            end
        end
    end


    local oven = BWOAreas.FindInteractable("Oven", workArea, bx, by, bz)
    if oven then
        local isoOven = BanditUtils.GetIsoObject(oven.x, oven.y, oven.z, "Oven")
        if isoOven then
            local anim = BanditUtils.Choice({"WarmHands", "Gest1", "GestNo", "GestYes"})
            local task = {action="FaceLocation", x=oven.x, y=oven.y, time=500, anim=anim}
            local subTasks = BanditPrograms.GoAndDo(bandit, oven, task, 0.7, true, false)
            if #subTasks > 0 then return subTasks end
        end
    end

    return tasks
end