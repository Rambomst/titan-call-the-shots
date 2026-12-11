-- The Titan plugin: the button on the bar that the click layer covers, its tooltip and its right-click menu.
local addonName, ns = ...

local L = ns.L

local Plugin = {}
ns.Plugin = Plugin

Plugin.ID = "CallTheShots"

local GetMetadata = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata

local function arranger()
	if TitanArranger and TitanArranger.active then
		return TitanArranger
	end
end

local function centerEnabled()
	return Titan_G.plugins.GetVar(Plugin.ID, "CenterOnBar")
end

function Plugin.IsCentered()
	local a = arranger()
	if a then
		return a:CenterFlags()[Plugin.ID] and not Titan_G.plugins.ToRight(Plugin.ID)
	end
	return centerEnabled()
end

function Plugin.Bar()
	local plugins = Titan_G and Titan_G.plugins
	if plugins and plugins.GetWhichBar and TitanPanelSettings and TitanPanelSettings.Location then
		local bar, _, frameName = plugins.GetWhichBar(Plugin.ID)
		if frameName and frameName ~= "" then
			return bar, frameName
		end
	end
end

function TitanCallTheShots_TooltipText()
	return L.HINT_OPEN .. "\n" .. L.HINT_MENU .. "\n" .. L.HINT_COMBAT
end

local function menu(_, root)
	if not arranger() then
		local center = root:CreateCheckbox(L.CENTER_ON_BAR, centerEnabled, function()
			if not InCombatLockdown() then
				Titan_G.plugins.SetVar(Plugin.ID, "CenterOnBar", not centerEnabled())
				Titan_G.bars.ShowPlugins("Call the Shots center placement")
				ns.Overlay.Sync()
			end
		end)
		center:SetEnabled(not InCombatLockdown())
	end

	local keep = root:CreateCheckbox(L.KEEP_OPEN, function()
		return TitanCallTheShotsDB.keepOpen and true or false
	end, function()
		ns.Core.SetKeepOpen(not TitanCallTheShotsDB.keepOpen)
	end)
	if InCombatLockdown() and keep and keep.SetTooltip then
		keep:SetTooltip(function(tooltip)
			GameTooltip_AddNormalLine(tooltip, L.LATER)
		end)
	end
end

-- Titan's template queues the frame for registration when it is made; Titan reads the registry at
-- PLAYER_ENTERING_WORLD.
local button = CreateFrame("Button", "TitanPanel" .. Plugin.ID .. "Button", UIParent, "TitanPanelIconTemplate")
button.registry = {
	id = Plugin.ID,
	category = "Combat",
	version = GetMetadata and GetMetadata(addonName, "Version") or "",
	menuText = L.NAME,
	tooltipTitle = L.TITLE,
	tooltipTextFunction = "TitanCallTheShots_TooltipText",
	menuContextFunction = menu,
	icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",
	iconWidth = 16,
	controlVariables = { DisplayOnRightSide = true },
	savedVariables = {
		ShowIcon = 1,
		DisplayOnRightSide = 1,
		CenterOnBar = false,
	},
}
-- Clicks only reach this button while the click layer is away (arranging, or before it is first laid).
button:SetScript("OnClick", function(self, mouse)
	if mouse == "LeftButton" then
		ns.Popout.Toggle()
	else
		Titan_G.plugins.OnClick(self, mouse)
	end
end)
Plugin.button = button

local function anchor(frame, point, relative, relativePoint, x, y)
	frame:ClearAllPoints()
	frame:SetPoint(point, relative, relativePoint, x, y)
end

local function followingButton(bar, point)
	local settings = TitanPanelSettings
	local index = Titan_G.bars.GetPluginIndex(Plugin.ID)
	for i = index + 1, #settings.Buttons do
		if settings.Location[i] == bar then
			local other = TitanUtils_GetButton(settings.Buttons[i])
			if other then
				local otherPoint, relative = other:GetPoint()
				if otherPoint == point and relative == button then
					return other
				end
			end
		end
	end
end

function Plugin.ApplyCenter()
	if arranger() or not centerEnabled() or not button:IsShown() then
		return
	end
	local bar, frameName = Plugin.Bar()
	if not frameName then
		return
	end
	local frame, data, settings = _G[frameName], TitanBarData[frameName], TitanBarDataVars[frameName]
	local point, relative, relativePoint, x, y = button:GetPoint()
	if not point then
		return
	end
	local nextButton = followingButton(bar, point)
	local firstLeft
	if settings.align == TITAN_PANEL_BUTTONS_ALIGN_CENTER then
		local i = Titan_G.plugins.GetFirstOnBar(bar, TITAN_LEFT)
		firstLeft = TitanUtils_GetButton(TitanPanelSettings.Buttons[i])
		if firstLeft == button then
			firstLeft = nextButton
		end
	end
	if InCombatLockdown() and (button:IsProtected() or (nextButton and nextButton:IsProtected())
		or (firstLeft and firstLeft:IsProtected())) then
		return
	end

	-- Titan chains neighbors to each other. Bypass the skull before moving it.
	if nextButton then
		if relative == frame then
			anchor(nextButton, point, frame, relativePoint, x, y)
		else
			local _, _, nextPoint, nextX, nextY = nextButton:GetPoint()
			anchor(nextButton, point, relative, nextPoint, nextX, nextY)
		end
	end

	local offsetY = data.plugin_y_offset + settings.plugin_off_y
	-- Center Text would put the whole left group in the space claimed by the skull.
	if firstLeft then
		local _, base, basePoint = firstLeft:GetPoint()
		if base == frame and basePoint == "CENTER" then
			anchor(firstLeft, "LEFT", frame, "LEFT", data.plugin_x_offset, offsetY)
		end
	end
	if point ~= "CENTER" or relative ~= frame or y ~= offsetY then
		anchor(button, "CENTER", frame, "CENTER", 0, offsetY)
	end
end

function Plugin.SetupPlacement()
	hooksecurefunc(Titan_G.bars, "Justify", Plugin.ApplyCenter)
	Plugin.ApplyCenter()
end

-- The first time it runs, the button goes on the first shown bar, on its right side. After that it stays wherever it
-- is put, hidden included.
function Plugin.PlaceOnce()
	if TitanCallTheShotsDB.placed or not (Titan_G and Titan_G.plugins and TitanPanelSettings) then
		return
	end
	if not Titan_G.plugins.IsRegistered(Plugin.ID) then
		return
	end
	for _, id in ipairs(TitanPanelSettings.Buttons or {}) do
		if id == Plugin.ID then
			TitanCallTheShotsDB.placed = true
			return
		end
	end
	local bar = Titan_G.plugins.PickBar and Titan_G.plugins.PickBar()
	if bar then
		Titan_G.plugins.AddOnBar(bar, Plugin.ID)
		TitanCallTheShotsDB.placed = true
	end
end
