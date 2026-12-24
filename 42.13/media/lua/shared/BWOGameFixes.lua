require "Vehicles/TimedActions/ISFixVehiclePartAction"

-- Mistakes in the game's own code that get in our way.

-- Repairing a part that holds something but has no item container (a fuel tank): the game looks for the part under a name
-- that does not exist, so the server stops halfway and never tells anybody that the part is better.
if ISFixVehiclePartAction and ISFixVehiclePartAction.complete and not ISFixVehiclePartAction.bwoFixed then
    ISFixVehiclePartAction.bwoFixed = true
    local complete = ISFixVehiclePartAction.complete
    function ISFixVehiclePartAction:complete()
        local before = part
        part = self.vehiclePart
        local ok, result = pcall(complete, self)
        part = before
        if not ok then
            print("[BWO][ERR] repair: " .. tostring(result))
            return false
        end
        return result
    end
end
