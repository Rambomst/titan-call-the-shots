-- Ground pings. Right-clicking a ping in the popout lays a secure layer over the whole screen; its next click runs
-- "/ping [@cursor] <type>". Blizzard's /ping takes @cursor as the world under the mouse, looking past every UI frame
-- and unit (PingManager:SendMacroPing), so the layer under the mouse does not get in the way. Right-click or Escape
-- cancels. The layer is shown, aimed and taken down by secure snippets, so this works in combat.
local _, ns = ...
local L = ns.L

local Aim = {}
ns.Aim = Aim

local CANCEL = [[
	if button == "RightButton" then
		self:ClearBindings()
		self:Hide()
		return false
	end
	if button == "LeftButton" then
		return nil, true
	end
	return false
]]
local DONE = [[
	self:ClearBindings()
	self:Hide()
]]

local function pingFor(kit)
	for _, ping in ipairs(ns.Popout.PINGS) do
		if ping.kit == kit then
			return ping
		end
	end
end

-- Builds the layer and its cursor note; out of combat only.
function Aim.Create(popout)
	local a = CreateFrame("Button", "TitanCallTheShotsAim", UIParent, "SecureActionButtonTemplate")
	Aim.frame = a
	a:SetAllPoints(UIParent)
	a:SetFrameStrata("FULLSCREEN_DIALOG")
	a:SetFrameLevel(500)
	-- Acting on the release, as the popout's buttons do (see newButton in Popout.lua).
	a:RegisterForClicks("AnyUp")
	a:SetAttribute("useOnKeyDown", false)
	a:SetAttribute("*type1", "macro")
	a:Hide()
	SecureHandlerWrapScript(a, "OnClick", popout, CANCEL, DONE)
	SecureHandlerSetFrameRef(popout, "aim", a)

	-- The note riding on the cursor. It is not secure, so addon code can show and move it in combat.
	local hint = CreateFrame("Frame", "TitanCallTheShotsAimHint", UIParent, "TooltipBackdropTemplate")
	Aim.hint = hint
	hint:SetFrameStrata("TOOLTIP")
	hint:EnableMouse(false)
	hint:Hide()
	hint.icon = hint:CreateTexture(nil, "ARTWORK")
	hint.icon:SetSize(24, 24)
	hint.icon:SetPoint("LEFT", 8, 0)
	hint.title = hint:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	hint.title:SetPoint("TOPLEFT", hint.icon, "TOPRIGHT", 6, 1)
	hint.how = hint:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	hint.how:SetPoint("TOPLEFT", hint.title, "BOTTOMLEFT", 0, -2)
	hint.how:SetText(L.AIM_HOW)
	hint.cancel = hint:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint.cancel:SetPoint("TOPLEFT", hint.how, "BOTTOMLEFT", 0, -1)
	hint.cancel:SetText(L.AIM_CANCEL)
	hint:SetScript("OnUpdate", function(self)
		local x, y = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		x, y = x / scale, y / scale
		local right = x + 18 + self:GetWidth() <= UIParent:GetWidth()
		local below = y - 12 >= self:GetHeight()
		self:ClearAllPoints()
		local corner = (below and "TOP" or "BOTTOM") .. (right and "LEFT" or "RIGHT")
		self:SetPoint(corner, UIParent, "BOTTOMLEFT", x + (right and 18 or -18), y + (below and -12 or 12))
	end)
end

-- Shows the note while aiming, with the ping being aimed. Run by the watcher in Core.lua.
function Aim.Refresh()
	local a, hint = Aim.frame, Aim.hint
	if not a then
		return
	end
	local aiming = a:IsVisible()
	if aiming and not hint:IsShown() then
		local ping = pingFor(a:GetAttribute("ping-kit"))
		if ping then
			ns.Popout.SetPingIcon(hint.icon, ping.kit)
			hint.title:SetText(ping.label)
		end
		local width = math.max(hint.title:GetStringWidth(), hint.how:GetStringWidth(), hint.cancel:GetStringWidth())
		hint:SetSize(8 + 24 + 6 + math.ceil(width) + 10, 52)
		hint:Show()
	elseif not aiming and hint:IsShown() then
		hint:Hide()
	end
end
