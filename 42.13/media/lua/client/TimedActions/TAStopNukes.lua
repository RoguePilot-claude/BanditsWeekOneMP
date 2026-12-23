require "TimedActions/ISBaseTimedAction"

-- Disabling the launch sequence. It has no complete() on purpose: the action runs on this
-- computer only, and the server checks the request (BWOServerEventsWeek).
TAStopNukes = ISBaseTimedAction:derive("TAStopNukes")

function TAStopNukes:isValid()
    return BWOWeek.CanStopNukes()
end

function TAStopNukes:start()
    self:setActionAnim("Loot")
    self.sound = self.character:playSound("ZSCompProgress")
end

function TAStopNukes:stop()
    self.character:stopOrTriggerSound(self.sound)
    ISBaseTimedAction.stop(self)
end

function TAStopNukes:perform()
    self.character:stopOrTriggerSound(self.sound)
    sendClientCommand(self.character, "BWOWeek", "StopNukes", {})
    ISBaseTimedAction.perform(self)
end

function TAStopNukes:new(character)
    local o = ISBaseTimedAction.new(self, character)
    o.stopOnWalk = true
    o.stopOnRun = true
    o.maxTime = 600
    return o
end
