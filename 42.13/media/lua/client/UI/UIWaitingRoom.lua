require "BWOStories"
UIWaitingRoom = ISPanel:derive("UIWaitingRoom")

local FONT_HGT_SMALL = getTextManager():getFontHeight(UIFont.Small)
local FONT_HGT_MEDIUM = getTextManager():getFontHeight(UIFont.Medium)
local UI_BORDER_SPACING = 10
local PADDING = 12
local BUTTON_HGT = FONT_HGT_SMALL + 6

function UIWaitingRoom:initialise()
    ISPanel.initialise(self)

    -- which story to play; anybody can change it, and then everybody has to click ready again
    self.story = ISComboBox:new(PADDING, PADDING + FONT_HGT_MEDIUM + PADDING, self:getWidth() - (2 * PADDING), BUTTON_HGT + 4, self, UIWaitingRoom.onStory)
    self.story:initialise()
    for _, id in ipairs(BWOStories.order) do
        local story = BWOStories.list[id]
        self.story:addOptionWithData(story.name .. " (" .. story.level .. ")", id)
    end
    self:addChild(self.story)
    self.storyText = ISRichTextPanel:new(PADDING, self.story:getBottom() + 4, self:getWidth() - (2 * PADDING), FONT_HGT_SMALL * 6)
    self.storyText:initialise()
    self.storyText.background = false
    self.storyText.autosetheight = false
    self.storyText.marginLeft, self.storyText.marginRight, self.storyText.marginTop = 0, 0, 0
    self:addChild(self.storyText)

    local top = self.storyText:getBottom() + PADDING
    self.playerListBox = ISScrollingListBox:new(PADDING, top, self:getWidth() - (2 * PADDING), math.max(self:getHeight() - top - PADDING, 100))
    self.playerListBox.itemheight = FONT_HGT_MEDIUM + PADDING
    self.playerListBox.backgroundColor.a = 0
    self.playerListBox.borderColor = {r=1, g=0, b=0, a=1}
    self:addChild(self.playerListBox)
    
end

function UIWaitingRoom:onStory(combo)
    sendClientCommand(getSpecificPlayer(0), "BWOStory", "Pick", {id = combo:getOptionData(combo.selected)})
    self.waitForServer = getTimestamp() + 3
end

-- follow what the server says, unless this player has just picked something
function UIWaitingRoom:showStory()
    if self.story.expanded or (self.waitForServer or 0) > getTimestamp() then return end
    local id = BWOStories.Id()
    if self.shownStory == id and self.story:getOptionData(self.story.selected) == id then return end
    self.shownStory = id
    self.story:selectData(id)
    self.storyText:setText(BWOStories.list[id].desc)
    self.storyText:paginate()
end

function UIWaitingRoom:update()
    ISPanel.update(self)
    self:showStory()

    self.playerListBox:clear()

    local gmd = BWOGMD.Get()
    local players = gmd.players

    for id, player in pairs(players) do
        self.playerListBox:addItem(id, { index = id, id = id, status = player.status, online = player.online})
    end

    self.maxWidth = 0
    self.playerListBox.doDrawItem = function(list, y, item, alt)
        local h = list.itemheight

        if (list.mouseoverselected == item.index) and list:isMouseOver() and not list:isMouseOverScrollBar() then
            list:drawMouseOverHighlight(0, y, list:getWidth(), item.height-1);
            list.realSelected = item.item.id
            list.realStatus = item.item.status
            list.realOnline = item.item.online
        end
        
        local width = getTextManager():MeasureStringX(UIFont.Medium, item.item.id)
        self.maxWidth = math.max(width, self.maxWidth)

        local c
        if item.item.online then
            if item.item.status then
                c = {r=0, g=1, b=0}
            else
                c = {r=1, g=0, b=0}
            end
        else
            c = {r=0.3, g=0.3, b=0.3}
        end

        list:drawText(item.item.id, 4, y + 6, c.r, c.g, c.b, 1, UIFont.Medium)
        list:drawRect(0, y + h - 1, list:getWidth(), 1, 1, 0.4, 0.4, 0.4)
        
        return y + h
    end

    self.playerListBox.onMouseUp = function(listBox, x, y)
        local id = listBox.realSelected
        local status = listBox.realStatus
        local online = listBox.realOnline
        local isMe = getSpecificPlayer(0):getUsername() == id

        if online then
            if isDebugEnabled() or isAdmin() or isMe then
                local args = {
                    id = id,
                    status = not status
                }
                sendClientCommand(getSpecificPlayer(0), "EventManager", "SetPlayerStatus", args)
            end
        end

    end
end

function UIWaitingRoom:prerender()
    ISPanel.prerender(self)
    self:drawText("Click your name when ready", 10, 10, 1, 1, 1, 1, UIFont.Medium);
end

function UIWaitingRoom:new(x, y, width, height)
    local o = {}
    o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.borderColor = {r=0, g=0, b=0, a=0}
    o.backgroundColor = {r=0, g=0, b=0, a=0.3}
    o.width = width
    o.height = height
    o.moveWithMouse = true
    UIWaitingRoom.instance = o
    ISDebugMenu.RegisterClass(self)
    return o
end
