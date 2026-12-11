-- The click layer: a secure button laid over the Titan plugin's button. Titan's buttons are insecure, and addon code
-- cannot show the secure popout in combat, so the click that opens it has to land on a secure frame. Hovering and
-- right-clicking are passed on to the Titan button underneath. The layer is only moved out of combat, so during a
-- fight it stays where the Titan button was when the fight started.
local _, ns = ...

local Overlay = {}
ns.Overlay = Overlay

-- Opens on the press, so a key binding opens it at once too.
local TOGGLE = [[
	if button ~= "LeftButton" or not down then
		return
	end
	local popout = self:GetFrameRef("popout")
	if popout:IsShown() then
		popout:Hide()
	else
		popout:Show()
		-- Closes once the cursor has been off the popout and this button for that many seconds.
		popout:RegisterAutoHide(self:GetAttribute("autohide") or 1)
		popout:AddToAutoHide(self)
	end
]]

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local RANK = {}
for i, s in ipairs(STRATA) do
	RANK[s] = i
end

-- One strata above the Titan button: the same strata would let Titan raise its bar over the layer.
local function above(strata)
	return STRATA[math.min((RANK[strata] or 3) + 1, #STRATA)]
end

local function titanButton()
	return ns.Plugin.button
end

local function keepBarShown(action)
	local _, frameName = ns.Plugin.Bar()
	if frameName and Titan_G.bars and Titan_G.bars.HideTimers and TitanBarData and TitanBarData[frameName] then
		Titan_G.bars.HideTimers(frameName, action)
	end
end

local function placeFallback(popout)
	popout:ClearAllPoints()
	popout:SetPoint("CENTER", UIParent, "CENTER")
	ns.Popout.opensDown = true
end

function Overlay.Create(popout)
	local o = CreateFrame("Button", "TitanCallTheShotsOverlay", UIParent, "SecureHandlerClickTemplate")
	Overlay.frame = o
	o:RegisterForClicks("AnyDown", "AnyUp")
	o:SetFrameRef("popout", popout)
	o:SetAttribute("_onclick", TOGGLE)
	o:SetAttribute("autohide", 1)
	o:SetSize(16, 16)
	o:SetPoint("CENTER")
	o:Hide()
	placeFallback(popout)

	o:HookScript("OnEnter", function()
		local b = titanButton()
		if b and Titan_G and Titan_G.plugins then
			Titan_G.plugins.OnEnter(b)
		end
		keepBarShown("Enter")
	end)
	o:HookScript("OnLeave", function()
		local b = titanButton()
		if b and Titan_G and Titan_G.plugins then
			Titan_G.plugins.OnLeave(b)
		end
		keepBarShown("Leave")
	end)
	o:HookScript("OnClick", function(_, mouse, down)
		local b = titanButton()
		if mouse == "RightButton" then
			if not down and b and Titan_G and Titan_G.plugins then
				Titan_G.plugins.OnClick(b, "RightButton")
			end
		elseif TitanPanelTooltip then
			TitanPanelTooltip:Hide()
		end
	end)
end

-- Arranging needs the clicks on the Titan button itself.
function Overlay.Paused()
	if TitanArranger and TitanArranger.arranging then
		return true
	end
	local editMode = EditModeManagerFrame
	return editMode and editMode.IsEditModeActive and editMode:IsEditModeActive() or false
end

local function placePopout(left, bottom, width, height, centered)
	local o, popout = Overlay.frame, ns.Popout.frame
	local down = bottom + height / 2 > UIParent:GetHeight() / 2
	local fromRight = left + width / 2 > UIParent:GetWidth() / 2
	local side = centered and "" or (fromRight and "RIGHT" or "LEFT")
	popout:ClearAllPoints()
	if down then
		popout:SetPoint("TOP" .. side, o, "BOTTOM" .. side, 0, -2)
	else
		popout:SetPoint("BOTTOM" .. side, o, "TOP" .. side, 0, 2)
	end
	ns.Popout.opensDown = down
end

local last = {}

local function hideOverlay()
	Overlay.frame:Hide()
	local popout = ns.Popout.frame
	if last.left and not popout:IsShown() then
		placeFallback(popout)
		last.left = nil
	end
end

-- Out of combat only: lays the layer over the Titan button, or hides it when the button is not on screen.
function Overlay.Sync()
	local o = Overlay.frame
	if not o or InCombatLockdown() then
		return
	end
	local b = titanButton()
	local paused = Overlay.Paused()
	if not (b and b:IsVisible()) or paused then
		if paused then
			ns.Popout.frame:Hide()
		end
		hideOverlay()
		return
	end
	local left, bottom, width, height = b:GetRect()
	if not left then
		hideOverlay()
		return
	end
	local k = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
	left, bottom, width, height = left * k, bottom * k, width * k, height * k
	-- Titan hides bars by moving them offscreen, so IsVisible() can still be true.
	if left + width <= 0 or left >= UIParent:GetWidth() or bottom + height <= 0 or bottom >= UIParent:GetHeight() then
		hideOverlay()
		return
	end
	local strata = above(b:GetFrameStrata())
	local centered = ns.Plugin.IsCentered()
	if left ~= last.left or bottom ~= last.bottom or width ~= last.width or height ~= last.height
		or strata ~= last.strata or centered ~= last.centered then
		o:ClearAllPoints()
		o:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
		o:SetSize(width, height)
		o:SetFrameStrata(strata)
		local popout = ns.Popout.frame
		popout:SetFrameStrata((RANK[strata] or 0) > RANK.DIALOG and strata or "DIALOG")
		placePopout(left, bottom, width, height, centered)
		last.left, last.bottom, last.width, last.height = left, bottom, width, height
		last.strata, last.centered = strata, centered
	end
	if not o:IsShown() then
		o:Show()
	end
end

-- Titan hides a bar set to "hide in combat" as the fight starts; the layer goes with it while it still can.
function Overlay.CombatStart()
	local o = Overlay.frame
	if not o or InCombatLockdown() then
		return
	end
	local _, frameName = ns.Plugin.Bar()
	local vars = frameName and TitanBarDataVars and TitanBarDataVars[frameName]
	if vars and vars.hide_in_combat then
		ns.Popout.frame:Hide()
		hideOverlay()
	end
end
