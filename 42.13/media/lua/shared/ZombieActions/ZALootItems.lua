ZombieActions = ZombieActions or {}

local function predicateAll(item)
    -- item:getType()
	return true
end

ZombieActions.LootItems = {}
ZombieActions.LootItems.onStart = function(zombie, task)
    return true
end

ZombieActions.LootItems.onWorking = function(zombie, task)
    zombie:faceLocation(task.x, task.y)
    if task.time <= 0 then return true end

    if zombie:getBumpType() ~= task.anim then 
        BWOEngine.Pose(zombie, task.anim, task)
    end

    return false
end

ZombieActions.LootItems.onComplete = function(zombie, task)
    local cell = getCell()
    local csquare = cell:getGridSquare(task.x, task.y, task.z)
    local zinventory = zombie:getInventory()

    if csquare then
        local objects = csquare:getObjects()
        for i=0, objects:size() - 1 do
            local object = objects:get(i)
            local container = object:getContainer()
            if container and not container:isEmpty() then

                local items = ArrayList.new()
                container:getAllEvalRecurse(predicateAll, items)
                for i=0, items:size()-1 do
                    local item = items:get(i)
                    local name = item:getFullType() 
                    -- print ("ITEM: " .. name)
                    container:Remove(item)
                    sendRemoveItemFromContainer(container, item)
                    if BWOUtils.IsUsefulItem(item) then
                        zinventory:AddItem(item)
                    else
                        local bsquare = zombie:getSquare()
                        bsquare:AddWorldInventoryItem(item, ZombRandFloat(0.1, 0.9), ZombRandFloat(0.1, 0.9), 0)
                    end
                end

                BWOInteractables.Remove(task.x, task.y, task.z)
                ItemPicker.updateOverlaySprite(container:getParent())
            end
        end
        
    end
    return true
end

