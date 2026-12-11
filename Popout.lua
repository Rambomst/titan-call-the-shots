-- The popout: a secure frame dressed like the game's tooltips, with two labelled rows: the eight raid marks and
-- Clear, then the four pings with their names. Every button is a SecureActionButton running Blizzard's own
-- raidtarget, worldmarker and macro actions, so it works in combat. Addon code builds it out of combat and after that
-- only repaints it.
local _, ns = ...
local L = ns.L

local Popout = {}
ns.Popout = Popout

-- Left to right, skull first as in Blizzard's raid tools.
Popout.ORDER = { 8, 7, 6, 5, 4, 3, 2, 1 }
-- The world marker with each raid icon's symbol and colour: Blizzard's WORLD_RAID_MARKER_ORDER, which counts the
-- icons from the skull down.
Popout.WORLD = { [1] = 5, [2] = 6, [3] = 3, [4] = 2, [5] = 7, [6] = 1, [7] = 4, [8] = 8 }
-- /ping takes the type as a number too, which works in every client language.
Popout.PINGS = {
	{ token = "1", kit = "Attack", label = PING_TYPE_ATTACK or "Attack" },
	{ token = "2", kit = "Warning", label = PING_TYPE_WARNING or "Warning" },
	{ token = "4", kit = "Assist", label = PING_TYPE_ASSIST or "Assist" },
	{ token = "3", kit = "OnMyWay", label = PING_TYPE_ON_MY_WAY or "On My Way" },
}

local PAD = 9 -- inside the tooltip border
local ROW = 26 -- button height, and the width of a mark button
local ICON = 22
local PING_ICON = 18
local ROW_GAP = 7
local CAPTION_GAP = 8

-- The close runs inside the click, after the action, so it works in combat.
local CLOSE_PRE = [[
	if owner:GetAttribute("keepopen") then
		return
	end
	return nil, true
]]
local CLOSE_POST = [[
	owner:Hide()
]]
-- A right-clicked ping is not sent: it hands its type to the ground aim layer (Aim.lua) instead.
local PING_PRE = [[
	if button == "RightButton" then
		local aim = owner:GetFrameRef("aim")
		aim:SetAttribute("*macrotext1", "/ping [@cursor] " .. self:GetAttribute("ping-token"))
		aim:SetAttribute("ping-kit", self:GetAttribute("ping-kit"))
		owner:Hide()
		aim:Show()
		aim:SetBindingClick(true, "ESCAPE", aim, "RightButton")
		return false
	end
	if owner:GetAttribute("keepopen") then
		return
	end
	return nil, true
]]

local function hasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local function markIcon(texture, mark)
	-- Blizzard numbers these atlases from the skull down.
	local name = "GM-raidMarker" .. (9 - mark)
	if hasAtlas(name) then
		texture:SetAtlas(name)
	else
		texture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
		SetRaidTargetIconTexture(texture, mark)
	end
end

function Popout.SetPingIcon(texture, kit)
	local name = "Ping_Marker_Icon_" .. kit
	if hasAtlas(name) then
		texture:SetAtlas(name)
	else
		texture:SetTexture("Interface\\Minimap\\Ping\\ping5")
	end
end

-- Plain true or false for a readable answer; true when the client hides the answer, so nothing looks unusable.
local function known(fn, ...)
	if not fn then
		return false
	end
	local value = fn(...)
	if issecretvalue and issecretvalue(value) then
		return true
	end
	return value and true or false
end

function Popout.WorldActive(mark)
	if not Popout.worldMarkers or not IsRaidMarkerActive then
		return false
	end
	local active = IsRaidMarkerActive(Popout.WORLD[mark])
	if issecretvalue and issecretvalue(active) then
		return false
	end
	return active and true or false
end

-- Tooltips go beyond the popout's edge, so they never cover a button.
local function tooltipFor(owner)
	local f = Popout.frame
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	if Popout.opensDown then
		GameTooltip:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2)
	else
		GameTooltip:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 2)
	end
end

local function line(text)
	GameTooltip:AddLine(text, 1, 1, 1)
end

local function warnTarget(forMarking)
	if not known(UnitExists, "target") then
		GameTooltip:AddLine(L.NO_TARGET, 1, 0.3, 0.3)
	elseif forMarking and not known(CanBeRaidTarget, "target") then
		GameTooltip:AddLine(L.CANNOT_MARK, 1, 0.3, 0.3)
	end
end

local function markTooltip(self)
	tooltipFor(self)
	GameTooltip:SetText(L.MARKS[self.mark])
	line(L.MARK_LEFT)
	if Popout.worldMarkers then
		line(Popout.WorldActive(self.mark) and L.WORLD_REMOVE or L.WORLD_PLACE)
	end
	warnTarget(true)
	GameTooltip:Show()
end

local function clearTooltip(self)
	tooltipFor(self)
	GameTooltip:SetText(L.CLEAR)
	line(L.CLEAR_LEFT)
	line(L.CLEAR_SHIFT)
	if Popout.worldMarkers then
		line(L.CLEAR_RIGHT)
	end
	GameTooltip:Show()
end

local function pingTooltip(self)
	tooltipFor(self)
	GameTooltip:SetText(self.ping.label)
	line(L.PING_LEFT)
	line(L.PING_RIGHT)
	warnTarget(false)
	GameTooltip:Show()
end

local function newButton(name, width, preBody)
	local b = CreateFrame("Button", name, Popout.frame, "SecureActionButtonTemplate")
	b:SetSize(width, ROW)
	-- Blizzard's template acts on the key-down half of a click unless told otherwise (ActionButtonUseKeyDown), and
	-- this button only listens for the release, which also leaves the click whole before the popout closes.
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("useOnKeyDown", false)
	-- The highlight Blizzard's menus use, added on top so the icon and text stay in view.
	local hover = b:CreateTexture(nil, "HIGHLIGHT")
	hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	hover:SetBlendMode("ADD")
	hover:SetAllPoints()
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b:SetScript("OnLeave", GameTooltip_Hide)
	SecureHandlerWrapScript(b, "OnClick", Popout.frame, preBody or CLOSE_PRE, CLOSE_POST)
	return b
end

local function caption(f, text)
	local fs = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	fs:SetText(text)
	return fs
end

-- Builds the popout; out of combat only.
function Popout.Create()
	Popout.worldMarkers = PlaceRaidMarker ~= nil

	local f = CreateFrame("Frame", "TitanCallTheShotsPopout", UIParent, "SecureHandlerBaseTemplate")
	Popout.frame = f
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	-- Clicks between the buttons stay on the popout instead of reaching the world behind it.
	f:EnableMouse(true)
	f:Hide()
	-- The game's own tooltip frame, so the popout matches the tooltips beside it.
	local backdrop = CreateFrame("Frame", nil, f, "TooltipBackdropTemplate")
	backdrop:SetAllPoints()
	backdrop:SetFrameLevel(f:GetFrameLevel())

	local markCaption = caption(f, L.CAPTION_MARK)
	local pingCaption = caption(f, L.CAPTION_PING)
	local left = PAD + math.ceil(math.max(markCaption:GetStringWidth(), pingCaption:GetStringWidth())) + CAPTION_GAP
	local row1 = -PAD
	local row2 = row1 - ROW - ROW_GAP
	markCaption:SetPoint("LEFT", f, "TOPLEFT", PAD, row1 - ROW / 2)
	pingCaption:SetPoint("LEFT", f, "TOPLEFT", PAD, row2 - ROW / 2)

	Popout.pings = {}
	local x = left
	for _, ping in ipairs(Popout.PINGS) do
		local b = newButton("TitanCallTheShotsPing" .. ping.kit, ROW, PING_PRE)
		b.ping = ping
		Popout.SetPingIcon(b.icon, ping.kit)
		b.icon:SetSize(PING_ICON, PING_ICON)
		b.icon:SetPoint("LEFT", 4, 0)
		b.label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		b.label:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
		b.label:SetText(ping.label)
		b:SetWidth(4 + PING_ICON + 4 + math.ceil(b.label:GetStringWidth()) + 8)
		b:SetPoint("TOPLEFT", f, "TOPLEFT", x, row2)
		b:SetAttribute("*type1", "macro")
		-- [@target,exists] makes /ping do nothing without a target, instead of guessing one.
		b:SetAttribute("*macrotext1", "/ping [@target,exists] " .. ping.token)
		b:SetAttribute("ping-token", ping.token)
		b:SetAttribute("ping-kit", ping.kit)
		b:SetScript("OnEnter", pingTooltip)
		Popout.pings[#Popout.pings + 1] = b
		x = x + b:GetWidth()
	end

	-- The marks spread over the width of the pings, so both rows end together.
	local slots = #Popout.ORDER + 1
	local markWidth = math.max(ROW, (x - left) / slots)
	Popout.marks = {}
	x = left
	for _, mark in ipairs(Popout.ORDER) do
		local b = newButton("TitanCallTheShotsMark" .. mark, markWidth)
		b:SetPoint("TOPLEFT", f, "TOPLEFT", x, row1)
		b.mark = mark
		markIcon(b.icon, mark)
		b.icon:SetSize(ICON, ICON)
		b.icon:SetPoint("CENTER")
		-- A gold line under a mark whose world marker is down.
		b.placed = b:CreateTexture(nil, "OVERLAY")
		b.placed:SetColorTexture(1, 0.77, 0.16)
		b.placed:SetSize(ICON - 6, 2)
		b.placed:SetPoint("TOP", b.icon, "BOTTOM", 0, -1)
		b.placed:Hide()
		b:SetAttribute("*type1", "raidtarget")
		b:SetAttribute("*action1", "toggle")
		b:SetAttribute("*marker1", mark)
		if Popout.worldMarkers then
			b:SetAttribute("*type2", "worldmarker")
			b:SetAttribute("*action2", "toggle")
			b:SetAttribute("*marker2", Popout.WORLD[mark])
		end
		b:SetScript("OnEnter", markTooltip)
		Popout.marks[#Popout.marks + 1] = b
		x = x + markWidth
	end

	local clear = newButton("TitanCallTheShotsClear", markWidth)
	clear:SetPoint("TOPLEFT", f, "TOPLEFT", x, row1)
	if hasAtlas("GM-raidMarker-remove") then
		clear.icon:SetAtlas("GM-raidMarker-remove")
	else
		clear.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
	end
	clear.icon:SetSize(ICON, ICON)
	clear.icon:SetPoint("CENTER")
	clear:SetAttribute("*type1", "raidtarget")
	clear:SetAttribute("*action1", "clear")
	clear:SetAttribute("shift-action1", "clear-all")
	if Popout.worldMarkers then
		clear:SetAttribute("*type2", "worldmarker")
		-- No marker number: every world marker goes.
		clear:SetAttribute("*action2", "clear")
	end
	clear:SetScript("OnEnter", clearTooltip)
	Popout.clear = clear
	local right = x + markWidth

	local divider = f:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(0.5, 0.5, 0.55, 0.35)
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, row1 - ROW - ROW_GAP / 2)
	divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, row1 - ROW - ROW_GAP / 2)

	f:SetSize(right + PAD, PAD + ROW + ROW_GAP + ROW + PAD)
end

-- Repaints what can change while it is open: which world markers are down, and whether there is a target to ping.
function Popout.Refresh()
	local f = Popout.frame
	if not (f and f:IsVisible()) then
		return
	end
	for _, b in ipairs(Popout.marks) do
		b.placed:SetShown(Popout.WorldActive(b.mark))
	end
	local alpha = known(UnitExists, "target") and 1 or 0.45
	for _, b in ipairs(Popout.pings) do
		b.icon:SetAlpha(alpha)
		b.label:SetAlpha(alpha)
	end
end

-- Out of combat only: the overlay's snippet does this in combat.
function Popout.Toggle()
	local f = Popout.frame
	if f and not InCombatLockdown() then
		f:SetShown(not f:IsShown())
	end
end
