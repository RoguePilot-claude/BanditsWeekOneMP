require "TimedActions/ISBaseTimedAction"

-- Standing at a phone or a cash machine for a moment. No complete(), like TAStopNukes: the server checks what is asked for.
TAService = ISBaseTimedAction:derive("TAService")

function TAService:isValid() return true end
function TAService:start()
    self:setActionAnim("Loot")
    self.character:faceLocation(self.args.x, self.args.y)
end
function TAService:perform()
    sendClientCommand(self.character, "BWOServices", self.command, self.args)
    ISBaseTimedAction.perform(self)
end
function TAService:new(character, command, args, time)
    local o = ISBaseTimedAction.new(self, character)
    o.command, o.args = command, args
    o.stopOnWalk, o.stopOnRun = true, true
    o.maxTime = time
    return o
end
