-- Mark and ping names come from the client's own strings, so they follow the game's language. The rest is English.
local _, ns = ...

local L = {}
ns.L = L

L.TITLE = "Titan Panel [Call the Shots]"
L.NAME = "Call the Shots"
L.HINT_OPEN = "Left-click: raid markers and pings"
L.HINT_MENU = "Right-click: options"
L.HINT_COMBAT = "Opens in combat too."
L.CAPTION_MARK = "Mark"
L.CAPTION_PING = "Ping"
L.CLEAR = "Clear"
L.MARK_LEFT = "Left-click: mark your target, again to remove it"
L.WORLD_PLACE = "Right-click: place this world marker"
L.WORLD_REMOVE = "Right-click: remove this world marker"
L.CLEAR_LEFT = "Left-click: remove your target's mark"
L.CLEAR_SHIFT = "Shift-left-click: remove every mark"
L.CLEAR_RIGHT = "Right-click: remove every world marker"
L.PING_LEFT = "Left-click: ping your target"
L.PING_RIGHT = "Right-click: ping a spot on the ground"
L.AIM_HOW = "Click a spot to ping it"
L.AIM_CANCEL = "Right-click or Esc to cancel"
L.NO_TARGET = "You have no target."
L.CANNOT_MARK = "Your target cannot be marked."
L.KEEP_OPEN = "Keep open after a click"
L.CENTER_ON_BAR = "Center on bar"
L.LATER = "Changes once combat ends."
L.BINDING = "Open or close the markers"

L.MARKS = {}
for i = 1, 8 do
	L.MARKS[i] = _G["RAID_TARGET_" .. i] or ("Marker " .. i)
end

BINDING_HEADER_TITANCALLTHESHOTS = L.TITLE
_G["BINDING_NAME_CLICK TitanCallTheShotsOverlay:LeftButton"] = L.BINDING
