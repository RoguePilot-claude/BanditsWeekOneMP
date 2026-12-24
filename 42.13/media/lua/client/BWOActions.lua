-- Tells our code when the player finished an action or moved an item. The game has no event for either.
require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISInventoryTransferAction"

BWOActions = BWOActions or {done = {}, moved = {}}

function BWOActions.OnDone(call) table.insert(BWOActions.done, call) end
function BWOActions.OnMoved(call) table.insert(BWOActions.moved, call) end

-- a mistake in our code must never break the player's action
local function tell(list, ...)
    for _, call in ipairs(list) do
        local ok, err = pcall(call, ...)
        if not ok then print("[BWO][ERR] player action: " .. tostring(err)) end
    end
end

if not BWOActions.installed then
    BWOActions.installed = true
    local finish = ISBaseTimedAction.perform
    function ISBaseTimedAction:perform()
        finish(self)
        tell(BWOActions.done, self)
    end
    local move = ISInventoryTransferAction.transferItem
    function ISInventoryTransferAction:transferItem(item)
        move(self, item)
        tell(BWOActions.moved, self, item)
    end
    -- in multiplayer the server moves the item; the game then plays this sound for every item that arrived
    local sound = ISInventoryTransferAction.playTransferCompleteSound
    function ISInventoryTransferAction:playTransferCompleteSound(item)
        sound(self, item)
        if isClient() and item and self.destContainer then
            tell(BWOActions.moved, self, self.destContainer:getItemWithID(item:getID()) or item)
        end
    end
end
