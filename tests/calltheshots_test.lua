-- Scenario tests for Titan Panel [Call the Shots] on forever_sim, the headless Forever client from cjber/forever-core, with
-- the real Titan Panel. tests/restricted.lua stands in for Blizzard's secure snippet code, which the sim does not
-- load. Run with tests/run.sh, which sets FOREVER_SIM, TITANCALLTHESHOTS_SIM_CACHE and TITAN_DIR.
local here = debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./"
local SIM = assert(os.getenv("FOREVER_SIM"), "FOREVER_SIM is not set: run tests/run.sh")
local CACHE = assert(os.getenv("TITANCALLTHESHOTS_SIM_CACHE"), "TITANCALLTHESHOTS_SIM_CACHE is not set: run tests/run.sh")
local TITAN = assert(os.getenv("TITAN_DIR"), "TITAN_DIR is not set: run tests/run.sh")
-- TITANCALLTHESHOTS_ADDON_DIR runs the scenarios against another copy, such as an installed one.
local ADDON_DIR = os.getenv("TITANCALLTHESHOTS_ADDON_DIR") or (here .. "..")
-- Titan Panel [Arranger], for the scenario that arranges with it; skipped when it is not there.
local ARRANGER_DIR = os.getenv("TITANARRANGER_DIR") or ((os.getenv("HOME") or "") .. "/scripts/titan-arranger")

local Sim = dofile(SIM .. "sim.lua")
local R = dofile(here .. "restricted.lua")

-- Titan's own addons that boot in the sim (as in Titan Panel [Arranger]'s tests).
local TITAN_ADDONS = {
	"Titan",
	"TitanAlts",
	"TitanBag",
	"TitanGold",
	"TitanLocation",
	"TitanLootType",
	"TitanPerformance",
	"TitanPost",
	"TitanRepair",
	"TitanUI",
	"TitanXP",
}

-- What Titan calls that the sim does not boot or define, and getfenv(0), which Titan reads its globals through.
local function standIns(G)
	G.ChatFrameUtil = G.ChatFrameUtil or {
		DisplayTimePlayed = function() end,
	}
	G.GetAverageItemLevel = G.GetAverageItemLevel or function()
		return 0, 0, 0
	end
	G.GetInventoryItemLink = G.GetInventoryItemLink or function() end
	G.GetAutoCompleteRealms = G.GetAutoCompleteRealms or function()
		return {}
	end
	G.GetText = G.GetText or function(token)
		return token
	end
	G.GetPlayerInfoByGUID = function()
		return "Warrior", "WARRIOR", "Human", "Human", 2, G.UnitName("player"), G.GetRealmName()
	end
	local real = getfenv
	G.getfenv = function(level)
		if level == 0 then
			return G
		end
		return real(level)
	end
end

-- The client runs an addon's files and then puts its saved variables in place; the sim puts them in first, and
-- Titan's TitanGlobal.lua clears TitanSettings at load. Put them back after each addon's files, as the client has them.
local function savedAfterFiles(sim, saved)
	local load = sim.loader.load
	sim.loader.load = function(name, ...)
		local result = load(name, ...)
		for _, entry in ipairs(sim.loader.addons) do
			if entry.name == name then
				for _, var in ipairs(sim.loader.savedVariables(entry)) do
					if saved[var] ~= nil then
						sim.G[var] = saved[var]
						sim.taint.globalTaint[var] = entry.name
					end
				end
			end
		end
		return result
	end
end

local Session = {}
Session.__index = Session

-- The marking and ping APIs, answered and recorded.
local function world(sim, s)
	s.calls = {}
	s.active = {}
	s.shift = false
	local function record(text)
		s.calls[#s.calls + 1] = text
	end
	sim.impl["SetRaidTarget"] = function(unit, index)
		record("SetRaidTarget " .. tostring(unit) .. " " .. tostring(index))
		s.targetMark = index ~= 0 and index or nil
	end
	-- The sim veils this documented secret return even for secure code, where comparing it is always false. The
	-- client's own raidtarget toggle (SecureTemplates.lua) and raid manager compare it in secure code, so there it
	-- reads plain: answer it as the client does for them.
	sim.G.GetRaidTargetIndex = function()
		return s.targetMark
	end
	sim.impl["CanBeRaidTarget"] = function(unit)
		return unit == "target" and sim.world.units.target ~= nil
	end
	sim.impl["RemoveRaidTargets"] = function()
		record("RemoveRaidTargets")
	end
	sim.impl["PlaceRaidMarker"] = function(index)
		record("PlaceRaidMarker " .. tostring(index))
		s.active[index] = true
	end
	sim.impl["ClearRaidMarker"] = function(index)
		record("ClearRaidMarker " .. tostring(index))
		if index then
			s.active[index] = nil
		else
			s.active = {}
		end
	end
	sim.impl["IsRaidMarkerActive"] = function(index)
		return s.active[index] == true
	end
	sim.impl["C_Macro.RunMacroText"] = function(text)
		record("RunMacroText " .. text)
	end
	sim.impl["IsShiftKeyDown"] = function()
		return s.shift
	end
end

-- Every client gets the stand-ins, the fresh one the sim's own /reload makes included.
local newClient = Sim.new
Sim.new = function(opts)
	local sim = newClient(opts)
	standIns(sim.G)
	R.install(sim)
	return sim
end

local function boot(opts)
	opts = opts or {}
	local sim = Sim.new({ cache = CACHE })
	if opts.saved then
		savedAfterFiles(sim, opts.saved)
	end
	for _, name in ipairs(TITAN_ADDONS) do
		sim:addon(TITAN .. "/" .. name)
	end
	if opts.arranger then
		sim:addon(ARRANGER_DIR)
	end
	sim:addon(ADDON_DIR)
	local s = setmetatable({ sim = sim, G = sim.G }, Session)
	world(sim, s)
	if opts.combatAtLogin then
		sim:enterCombat()
	end
	if opts.afterEnterWorld then
		sim.onEvent = function(event)
			if event == "PLAYER_ENTERING_WORLD" then
				sim.run(function()
					opts.afterEnterWorld(s)
				end)
			end
		end
	end
	sim:login({ savedVariables = opts.saved })
	sim.onEvent = nil
	-- The sim's own boot errors in Blizzard code (gamepad bars, splash frame) are not under test.
	s.bootErrors = sim:takeErrors()
	s:advance(0.3)
	return s
end

function Session:reload()
	return boot({ saved = self.sim:savedState() })
end

function Session:advance(t)
	self.sim:advance(t or 0.05)
end

function Session:button()
	return self.G.TitanPanelCallTheShotsButton
end

function Session:overlay()
	return self.G.TitanCallTheShotsOverlay
end

function Session:popout()
	return self.G.TitanCallTheShotsPopout
end

function Session:take()
	local calls = self.calls
	self.calls = {}
	return table.concat(calls, "; ")
end

function Session:expect(calls, what)
	local got = self:take()
	if got ~= calls then
		local errors = {}
		for _, e in ipairs(self.sim:takeErrors()) do
			errors[#errors + 1] = tostring(e.message or e[1])
		end
		error(what .. ": got '" .. got .. "', wanted '" .. calls .. "'"
			.. (#errors > 0 and ("\nclient errors:\n" .. table.concat(errors, "\n")) or ""), 2)
	end
end

function Session:target(def)
	self.sim.world.units.target = def
	self.sim.events.fire("PLAYER_TARGET_CHANGED")
	self:advance(0.15)
end

-- A mouse click as the client delivers it: the press and the release, each only if the button listens for it.
function Session:click(frame, button)
	button = button or "LeftButton"
	local clicks = self.sim.widgets.st(frame).clicks or { "LeftButtonUp" }
	local function listens(down)
		for _, c in ipairs(clicks) do
			if c == (down and "AnyDown" or "AnyUp") or c == button .. (down and "Down" or "Up") then
				return true
			end
		end
	end
	self.sim:input(function()
		if listens(true) then
			frame:Click(button, true)
		end
		if listens(false) then
			frame:Click(button, false)
		end
	end)
	self:advance(0.05)
end

-- A key pressed with an override binding a snippet set: the click it is bound to.
function Session:pressKey(key)
	for _, keys in pairs(R.bindings) do
		local bound = keys[key]
		if bound then
			self:click(self.G[bound.target], bound.button or "LeftButton")
			return
		end
	end
	error("nothing is bound to " .. key, 2)
end

function Session:open()
	if not self:popout():IsShown() then
		self:click(self:overlay())
	end
	assert(self:popout():IsShown(), "the popout did not open")
end

function Session:menu()
	local G = self.G
	local entries = {}
	local function ignore() end
	local root = {
		CreateTitle = function() return { AddInitializer = ignore } end,
		CreateDivider = ignore,
		CreateSpacer = ignore,
		CreateButton = ignore,
	}
	function root:CreateCheckbox(text, selected, change)
		local entry = { selected = selected, change = change, enabled = true }
		function entry:SetEnabled(enabled)
			self.enabled = enabled
		end
		function entry:SetTooltip() end
		assert(not entries[text], "duplicate menu checkbox " .. text)
		entries[text] = entry
		return entry
	end
	local create = G.MenuUtil.CreateContextMenu
	G.MenuUtil.CreateContextMenu = function(owner, generate, ...)
		generate(owner, root, ...)
		return root
	end
	self:click(self:overlay(), "RightButton")
	G.MenuUtil.CreateContextMenu = create
	return entries
end

local function near(a, b)
	return math.abs(a - b) < 0.01
end

local function middle(frame)
	return (frame:GetLeft() + frame:GetRight()) / 2 * frame:GetEffectiveScale()
end

local function rect(frame)
	local l, b, w, h = frame:GetRect()
	return { l = l, b = b, w = w, h = h }
end

local scenarios = {}
local function scenario(name, fn)
	scenarios[#scenarios + 1] = { name = name, fn = fn }
end

---------------------------------------------------------------------------------------------------------------------

scenario("Titan boots with the plugin, which goes on the first bar's right side once", function()
	local s = boot()
	local G = s.G
	assert(G.Titan_G.plugins.IsRegistered("CallTheShots"), "Titan did not register the plugin")
	local count = 0
	for _, id in ipairs(G.TitanPanelSettings.Buttons) do
		if id == "CallTheShots" then
			count = count + 1
		end
	end
	assert(count == 1, "plugin listed " .. count .. " times")
	assert(G.Titan_G.plugins.GetWhichBar("CallTheShots") == "Bar", "plugin not on the top bar")
	assert(G.Titan_G.plugins.ToRight("CallTheShots"), "plugin not on the right")
	assert(s:button():IsVisible(), "plugin button not drawn")
	assert(G.TitanCallTheShotsDB.placed, "placement not remembered")
	local again = s:reload()
	count = 0
	for _, id in ipairs(again.G.TitanPanelSettings.Buttons) do
		if id == "CallTheShots" then
			count = count + 1
		end
	end
	assert(count == 1, "plugin listed " .. count .. " times after a reload")
	again.sim:expectNoErrors("TitanCallTheShots")
	return s
end)

scenario("first placement waits for a visible Titan bar", function()
	local s = boot({ afterEnterWorld = function(session)
		local G = session.G
		for _, vars in pairs(G.TitanBarDataVars) do
			vars.show = false
		end
		G.Titan_G.bars.DisplayBarsWanted("test: hide all bars")
	end })
	local G = s.G
	assert(not G.TitanCallTheShotsDB.placed, "placement was recorded before a bar was available")
	s.sim.run(function()
		G.TitanBarDataVars[G.Titan_G.vars.GetFrameName("Bar")].show = true
		G.Titan_G.bars.DisplayBarsWanted("test: show top bar")
	end)
	s:advance(0.2)
	assert(G.TitanCallTheShotsDB.placed and s:overlay():IsShown(), "the skull was not added when the bar appeared")
	return s
end)

scenario("Center on bar places the skull and popout without pulling the next Titan plugin", function()
	local s = boot()
	local G = s.G
	local bar = G[G.Titan_G.vars.GetFrameName("Bar")]
	local bag = G.TitanUtils_GetButton("Bag")
	s.sim.run(function()
		G.Titan_G.bars.RemovePlugin("Bag")
		G.Titan_G.plugins.SetVar("Bag", "DisplayOnRightSide", true)
		G.Titan_G.plugins.AddOnBar("Bar", "Bag")
	end)
	local option = assert(s:menu()["Center on bar"], "center missing from skull menu")
	assert(not option.selected(), "center is enabled by default")
	s.sim.run(option.change)
	assert(near(middle(s:button()), middle(bar)), "the skull is not in the center of its bar")
	assert(bag:GetLeft() > s:button():GetRight(), "the skull pulled its right-hand neighbor into the center")
	assert(near(middle(s:button()), middle(s:overlay())), "overlay missed the centered skull")
	s.sim:enterCombat()
	assert(not s:menu()["Center on bar"].enabled, "the center setting can move the skull in combat")
	s.sim.run(function()
		G.Titan_G.bars.ShowPlugins("test: reflow in combat")
	end)
	assert(near(middle(s:button()), middle(s:overlay())), "Titan reflow split the centered skull and its hitbox")
	s:open()
	assert(near(middle(s:popout()), middle(s:button())), "popout is not centered on the skull")
	s.sim:leaveCombat()
	local again = s:reload()
	assert(again:menu()["Center on bar"].selected(), "center setting was lost on reload")
	assert(near(middle(again:button()), middle(again.G[bar:GetName()])), "reload moved the skull out of the center")
	again.sim.run(again:menu()["Center on bar"].change)
	assert(middle(again:button()) > middle(again.G[bar:GetName()]), "turning center off did not restore the right side")
	again.sim:expectNoErrors("TitanCallTheShots")
	return s
end)

scenario("a centered skull can come from the left group and Titan restores Center Text when it leaves", function()
	local s = boot()
	local G = s.G
	local bars, plugins = G.Titan_G.bars, G.Titan_G.plugins
	local frameName = G.Titan_G.vars.GetFrameName("Bar")
	local nativeFirst
	s.sim.run(function()
		bars.RemovePlugin("CallTheShots")
		plugins.SetVar("CallTheShots", "DisplayOnRightSide", false)
		plugins.AddOnBar("Bar", "CallTheShots")
		G.TitanBarDataVars[frameName].align = G.TITAN_PANEL_BUTTONS_ALIGN_CENTER
		bars.Justify()
		nativeFirst = G.TitanUtils_GetButton(G.TitanPanelSettings.Buttons[plugins.GetFirstOnBar("Bar", G.TITAN_LEFT)])
	end)
	local option = assert(s:menu()["Center on bar"])
	s.sim.run(option.change)
	assert(near(middle(s:button()), middle(G[frameName])), "skull from left group missed the center")
	local _, _, leftAnchor = nativeFirst:GetPoint()
	assert(leftAnchor == "LEFT" and nativeFirst:GetRight() < s:button():GetLeft(), "left group intrudes on the center")
	s.sim.run(option.change)
	local _, _, restoredAnchor = nativeFirst:GetPoint()
	assert(restoredAnchor == "CENTER", "Titan's Center Text alignment was not restored")
	assert(near(middle(s:button()), middle(s:overlay())), "overlay missed the restored skull")
	return s
end)

scenario("the click layer lies over the Titan button, one strata up, and is secure", function()
	local s = boot()
	local o, b = s:overlay(), s:button()
	assert(o:IsShown(), "the layer is not shown")
	local ro, rb = rect(o), rect(b)
	assert(near(ro.l, rb.l) and near(ro.b, rb.b) and near(ro.w, rb.w) and near(ro.h, rb.h),
		string.format("layer at %.1f,%.1f %.1fx%.1f, button at %.1f,%.1f %.1fx%.1f", ro.l, ro.b, ro.w, ro.h,
			rb.l, rb.b, rb.w, rb.h))
	local order = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
		FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
	assert(order[o:GetFrameStrata()] == order[b:GetFrameStrata()] + 1,
		"layer strata " .. o:GetFrameStrata() .. ", button " .. b:GetFrameStrata())
	assert(o:IsProtected() and s:popout():IsProtected(), "layer or popout not protected")
	return s
end)

scenario("a left-click opens the popout below a top bar, and another closes it", function()
	local s = boot()
	local o, p = s:overlay(), s:popout()
	assert(not p:IsShown(), "popout open at login")
	s:click(o)
	assert(p:IsShown(), "click did not open the popout")
	assert(R.autohide[p] and R.autohide[p].ttl == 1, "popout not set to close when the cursor leaves")
	assert(R.autohide[p].also[1] == o, "the layer is not part of the popout's hover area")
	assert(p:GetTop() <= o:GetBottom() + 0.01, "popout does not open below the bar")
	s.sim:expectOnScreen(p)
	s:click(o)
	assert(not p:IsShown(), "second click did not close the popout")
	return s
end)

scenario("in combat the click layer still opens and closes the popout", function()
	local s = boot()
	s.sim:enterCombat()
	s:click(s:overlay())
	assert(s:popout():IsShown(), "popout did not open in combat")
	s:click(s:overlay())
	assert(not s:popout():IsShown(), "popout did not close in combat")
	s.sim:leaveCombat()
	return s
end)

scenario("a mark marks the target and closes the popout, in combat too", function()
	local s = boot()
	s:target({ name = "Defias Bandit", level = 12, friendly = false })
	s:open()
	s:click(s.G.TitanCallTheShotsMark8)
	s:expect("SetRaidTarget target 8", "skull did not mark the target")
	assert(not s:popout():IsShown(), "popout stayed open after marking")
	s.sim:enterCombat()
	s:open()
	s:click(s.G.TitanCallTheShotsMark7)
	s:expect("SetRaidTarget target 7", "cross did not mark the target in combat")
	assert(not s:popout():IsShown(), "popout stayed open after marking in combat")
	s:open()
	s:click(s.G.TitanCallTheShotsMark7)
	s:expect("SetRaidTarget target 0", "a second cross did not take the mark off")
	s.sim:leaveCombat()
	return s
end)

scenario("a right-click places that symbol's world marker, and removes it when placed", function()
	local s = boot()
	s.sim:enterCombat()
	s:open()
	s:click(s.G.TitanCallTheShotsMark8, "RightButton")
	s:expect("PlaceRaidMarker 8", "skull did not place the white skull world marker")
	s:open()
	s:click(s.G.TitanCallTheShotsMark6, "RightButton")
	s:expect("PlaceRaidMarker 1", "square did not place the blue square world marker")
	s:open()
	s:click(s.G.TitanCallTheShotsMark7, "RightButton")
	s:expect("PlaceRaidMarker 4", "cross did not place the red cross world marker")
	s:open()
	s:click(s.G.TitanCallTheShotsMark7, "RightButton")
	s:expect("ClearRaidMarker 4", "cross did not remove its placed world marker")
	s.sim:leaveCombat()
	return s
end)

scenario("Clear takes the target's mark, every mark with Shift, every world marker with a right-click", function()
	local s = boot()
	s:target({ name = "Defias Bandit", level = 12, friendly = false })
	s.sim:enterCombat()
	s:open()
	s:click(s.G.TitanCallTheShotsClear)
	s:expect("SetRaidTarget target 0", "Clear did not take the target's mark")
	s.shift = true
	s:open()
	s:click(s.G.TitanCallTheShotsClear)
	s:expect("RemoveRaidTargets", "Shift-Clear did not remove every mark")
	s.shift = false
	s:open()
	s:click(s.G.TitanCallTheShotsClear, "RightButton")
	s:expect("ClearRaidMarker nil", "right-click Clear did not remove every world marker")
	s.sim:leaveCombat()
	return s
end)

scenario("the pings send /ping on the target, in combat too", function()
	local s = boot()
	s:target({ name = "Defias Bandit", level = 12, friendly = false })
	s.sim:enterCombat()
	local expect = { Attack = "1", Warning = "2", Assist = "4", OnMyWay = "3" }
	for kit, token in pairs(expect) do
		s:open()
		s:click(s.G["TitanCallTheShotsPing" .. kit])
		local got = s:take()
		assert(got == "RunMacroText /ping [@target,exists] " .. token, kit .. " sent: " .. got)
		assert(not s:popout():IsShown(), kit .. " left the popout open")
	end
	s.sim:leaveCombat()
	return s
end)

scenario("a right-clicked ping waits for a spot: the next click pings the ground under the mouse, in combat too", function()
	local s = boot()
	local G = s.G
	local aim, hint = G.TitanCallTheShotsAim, G.TitanCallTheShotsAimHint
	s.sim:enterCombat()
	s:open()
	s:click(G.TitanCallTheShotsPingAttack, "RightButton")
	s:expect("", "a right-clicked ping went out at once")
	assert(not s:popout():IsShown(), "popout still open while aiming")
	assert(aim:IsShown(), "no aim layer")
	assert(aim:GetAttribute("*macrotext1") == "/ping [@cursor] 1",
		"aim set to " .. tostring(aim:GetAttribute("*macrotext1")))
	local ra, ru = rect(aim), rect(G.UIParent)
	assert(near(ra.w, ru.w) and near(ra.h, ru.h), "aim layer does not cover the screen")
	local esc = R.bindings[aim] and R.bindings[aim].ESCAPE
	assert(esc and esc.target == aim:GetName() and esc.button == "RightButton", "Escape is not bound to cancel")
	s:advance(0.15)
	assert(hint:IsShown(), "no note on the cursor")
	assert(hint.title:GetText() == "Attack", "the note names " .. tostring(hint.title:GetText()))
	s:click(aim)
	s:expect("RunMacroText /ping [@cursor] 1", "the click did not ping the ground")
	assert(not aim:IsShown(), "aim layer stayed after the ping")
	assert(not R.bindings[aim], "Escape still bound after the ping")
	s:advance(0.15)
	assert(not hint:IsShown(), "note stayed on the cursor")
	s.sim:leaveCombat()
	return s
end)

scenario("right-click or Escape cancels a ground ping without sending it", function()
	local s = boot()
	local G = s.G
	local aim = G.TitanCallTheShotsAim
	s:open()
	s:click(G.TitanCallTheShotsPingWarning, "RightButton")
	assert(aim:IsShown(), "no aim layer")
	s:click(aim, "RightButton")
	s:expect("", "a right-click sent the ping")
	assert(not aim:IsShown() and not R.bindings[aim], "right-click did not cancel")
	s.sim:enterCombat()
	s:open()
	s:click(G.TitanCallTheShotsPingOnMyWay, "RightButton")
	assert(aim:GetAttribute("*macrotext1") == "/ping [@cursor] 3",
		"On My Way aims " .. tostring(aim:GetAttribute("*macrotext1")))
	s:pressKey("ESCAPE")
	s:expect("", "Escape sent the ping")
	assert(not aim:IsShown() and not R.bindings[aim], "Escape did not cancel")
	s.sim:leaveCombat()
	return s
end)

scenario("ground ping aim survives other mouse buttons and the hint stays inside the screen", function()
	local s = boot()
	local G = s.G
	local aim, hint = G.TitanCallTheShotsAim, G.TitanCallTheShotsAimHint
	s:open()
	s:click(G.TitanCallTheShotsPingAssist, "RightButton")
	s:click(aim, "MiddleButton")
	assert(aim:IsShown() and R.bindings[aim], "middle click cancelled the pending ping")
	s:expect("", "middle click sent a ping")
	local scale = G.UIParent:GetEffectiveScale()
	s.sim.mouseX = (G.UIParent:GetWidth() - 2) * scale
	s.sim.mouseY = 2 * scale
	s:advance(0.2)
	assert(hint:IsShown(), "cursor hint missing")
	s.sim:expectOnScreen(hint)
	s:click(aim)
	s:expect("RunMacroText /ping [@cursor] 4", "left click did not finish the ping")
	return s
end)

scenario("Keep open leaves the popout up after a click, and a change in combat waits for the end", function()
	local s = boot()
	local G = s.G
	s.sim.run(function()
		G.TitanCallTheShots.SetKeepOpen(true)
	end)
	s:open()
	s:click(G.TitanCallTheShotsMark8)
	assert(s:popout():IsShown(), "popout closed with Keep open on")
	s.sim:enterCombat()
	s.sim.run(function()
		G.TitanCallTheShots.SetKeepOpen(false)
	end)
	s:click(G.TitanCallTheShotsMark8)
	assert(s:popout():IsShown(), "the setting changed in combat")
	s.sim:leaveCombat()
	s:click(G.TitanCallTheShotsMark8)
	assert(not s:popout():IsShown(), "Keep open still on after combat")
	return s
end)

scenario("hovering the layer shows the plugin's Titan tooltip, and a right-click opens its Titan menu", function()
	local s = boot()
	local G = s.G
	local clicked
	local original = G.Titan_G.plugins.OnClick
	G.Titan_G.plugins.OnClick = function(frame, mouse)
		clicked = { frame = frame, mouse = mouse }
		return original(frame, mouse)
	end
	s.sim:hover(s:overlay())
	assert(G.TitanPanelTooltip:IsShown(), "Titan's tooltip did not show")
	s:click(s:overlay(), "RightButton")
	assert(clicked and clicked.frame == s:button() and clicked.mouse == "RightButton",
		"right-click did not reach the Titan button")
	assert(not s:popout():IsShown(), "right-click opened the popout")
	s.sim:leave()
	return s
end)

scenario("the layer follows the Titan button out of combat and holds still in combat", function()
	local s = boot()
	local G, o, b = s.G, s:overlay(), s:button()
	local function moveButton(x)
		s.sim.run(function()
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", G.UIParent, "TOPLEFT", x, -4)
		end)
		s:advance(0.2)
	end
	moveButton(300)
	assert(near(o:GetLeft(), b:GetLeft()), "layer did not follow the button")
	s.sim:enterCombat()
	moveButton(340)
	assert(near(o:GetLeft(), 300), "layer moved in combat")
	s:click(o)
	assert(s:popout():IsShown(), "layer did not open the popout in combat after the button moved")
	s.sim:leaveCombat()
	s:advance(0.2)
	assert(near(o:GetLeft(), b:GetLeft()), "layer did not catch up after combat")
	return s
end)

scenario("the layer steps aside while plugins are being arranged", function()
	local s = boot()
	local G = s.G
	G.TitanArranger = { arranging = true }
	s:advance(0.2)
	assert(not s:overlay():IsShown(), "layer still over the button while arranging")
	s:click(s:button())
	assert(s:popout():IsShown(), "the Titan button itself did not open the popout")
	s:click(s:button())
	G.TitanArranger.arranging = false
	s:advance(0.2)
	assert(s:overlay():IsShown(), "layer did not come back after arranging")
	return s
end)

scenario("arranging with Titan Panel [Arranger] reaches the plugin's own box, and the layer comes back after", function()
	local f = io.open(ARRANGER_DIR .. "/TitanArranger.toc")
	if not f then
		print("     (skipped: no Titan Panel [Arranger] at " .. ARRANGER_DIR .. ")")
		return
	end
	f:close()
	local s = boot({ arranger = true })
	local G = s.G
	local A = G.TitanArranger
	local centerLabel = A.ns.L.DISPLAY_IN_CENTRE
	local menu = s:menu()
	assert(not menu["Center on bar"], "standalone center menu is duplicated with Arranger")
	local centerOption = assert(menu[centerLabel], "Arranger's center option is missing from Call the Shots")
	s.sim.run(function()
		A:MoveToSide("Bag", "center")
		centerOption.change()
	end)
	s:advance(0.2)
	assert(s:menu()[centerLabel].selected(), "Arranger did not put the skull in its center group")
	assert(near(middle(s:button()), middle(s:overlay())), "the overlay did not follow Arranger")
	s:open()
	assert(near(middle(s:popout()), middle(s:button())), "the popout did not align to the skull in Arranger's center group")
	s:click(s:overlay())
	s.sim.run(function()
		A:Enter("manual")
	end)
	s:advance(0.2)
	assert(A.arranging, "arranging did not start")
	assert(not s:overlay():IsShown(), "layer still over the button while arranging")
	local box = A.ns.Overlays.Box("CallTheShots")
	assert(box and box:IsShown(), "Arranger drew no box over the plugin")
	s.sim.run(function()
		A:Exit()
	end)
	s:advance(0.2)
	assert(s:overlay():IsShown(), "layer did not come back after arranging")
	s.sim:expectNoErrors("TitanArranger")
	return s
end)

scenario("a hidden plugin takes the layer with it, and the key binding still opens the popout", function()
	local s = boot()
	local G = s.G
	s.sim.run(function()
		G.Titan_G.bars.RemovePlugin("CallTheShots")
	end)
	s:advance(0.2)
	assert(not s:button():IsVisible(), "Titan still shows the plugin")
	assert(not s:overlay():IsShown(), "layer left behind")
	s.sim:enterCombat()
	-- A CLICK binding clicks the named button: the press, then the release.
	s.sim:input(function()
		s:overlay():Click("LeftButton", true)
		s:overlay():Click("LeftButton", false)
	end)
	s:advance(0.05)
	assert(s:popout():IsShown(), "the binding did not open the popout")
	s.sim:leaveCombat()
	return s
end)

scenario("the binding has an on-screen popout when Titan hides its bar or the skull was hidden at login", function()
	local s = boot()
	local G = s.G
	s.sim.run(function()
		G.Titan_G.bars.Hide(G.Titan_G.vars.GetFrameName("Bar"))
	end)
	s:advance(0.2)
	assert(s:button():IsVisible() and not s:overlay():IsShown(), "an offscreen Titan bar still has an active click layer")
	s:open()
	s.sim:expectOnScreen(s:popout())
	s.sim.run(function()
		G.Titan_G.bars.RemovePlugin("CallTheShots")
	end)
	local again = s:reload()
	assert(not again:overlay():IsShown(), "the hidden plugin returned on reload")
	again:open()
	local p = again:popout()
	assert(p:GetNumPoints() > 0, "no popout anchor after login with the skull hidden")
	again.sim:expectOnScreen(p)
	again.sim:expectNoErrors("TitanCallTheShots")
	return s
end)

scenario("a reload in combat builds the frames when combat ends", function()
	local s = boot({ combatAtLogin = true })
	assert(s:overlay() == nil and s:popout() == nil, "secure frames made in combat")
	s.sim:leaveCombat()
	s:advance(0.2)
	assert(s:overlay() and s:overlay():IsShown(), "layer missing after combat")
	s:click(s:overlay())
	assert(s:popout():IsShown(), "popout did not open after the late build")
	return s
end)

scenario("marks stay bright without a target, pings fade, and a placed world marker gets a gold line", function()
	local s = boot()
	local G = s.G
	s:open()
	s:advance(0.15)
	local skull, attack = G.TitanCallTheShotsMark8, G.TitanCallTheShotsPingAttack
	assert(not skull.icon:IsDesaturated() and skull.icon:GetAlpha() == 1, "skull dimmed without a target")
	assert(attack.icon:GetAlpha() < 0.6 and attack.label:GetAlpha() < 0.6, "ping not faded without a target")
	s:target({ name = "Defias Bandit", level = 12, friendly = false })
	assert(attack.icon:GetAlpha() == 1 and attack.label:GetAlpha() == 1, "ping still faded with a target")
	assert(not G.TitanCallTheShotsMark7.placed:IsShown(), "gold line before any world marker")
	s.keepOpen = true
	s.sim.run(function()
		G.TitanCallTheShots.SetKeepOpen(true)
	end)
	s:click(G.TitanCallTheShotsMark7, "RightButton")
	s:advance(0.15)
	assert(G.TitanCallTheShotsMark7.placed:IsShown(), "no gold line under the cross with its world marker down")
	assert(not G.TitanCallTheShotsMark8.placed:IsShown(), "gold line under the skull, whose marker is not down")
	return s
end)

scenario("hovering a button lights it up without covering its icon", function()
	local s = boot()
	local G = s.G
	s:open()
	local names = { "TitanCallTheShotsMark8", "TitanCallTheShotsClear", "TitanCallTheShotsPingAttack", "TitanCallTheShotsPingOnMyWay" }
	for _, name in ipairs(names) do
		local b = G[name]
		local found
		for _, region in ipairs({ b:GetRegions() }) do
			if region:GetObjectType() == "Texture" and region:GetDrawLayer() == "HIGHLIGHT" then
				found = region
				assert(region:GetBlendMode() == "ADD", name .. " highlight is drawn over the icon, not added to it")
			end
		end
		assert(found, name .. " has no hover highlight")
	end
	return s
end)

scenario("leaving the popout lets the hover driver close it", function()
	local s = boot()
	s.sim:enterCombat()
	s:open()
	R.autoHideExpire(s:popout())
	assert(not s:popout():IsShown(), "popout still open")
	s:click(s:overlay())
	assert(s:popout():IsShown(), "popout did not open again after closing itself")
	s.sim:leaveCombat()
	return s
end)

scenario("the popout has two labelled rows inside the screen: marks and Clear, then named pings", function()
	local s = boot()
	local G = s.G
	s:open()
	local p = s:popout()
	local function row(list)
		for i, b in ipairs(list) do
			assert(b:GetLeft() >= p:GetLeft() and b:GetRight() <= p:GetRight() and b:GetBottom() >= p:GetBottom()
				and b:GetTop() <= p:GetTop(), b:GetName() .. " sticks out of the popout")
			assert(near(b:GetTop(), list[1]:GetTop()), b:GetName() .. " is not in its row")
			if i > 1 then
				assert(b:GetLeft() >= list[i - 1]:GetRight() - 0.01, b:GetName() .. " overlaps the one before")
			end
		end
	end
	local marks = {}
	for _, mark in ipairs({ 8, 7, 6, 5, 4, 3, 2, 1 }) do
		marks[#marks + 1] = G["TitanCallTheShotsMark" .. mark]
	end
	marks[#marks + 1] = G.TitanCallTheShotsClear
	local pings = {}
	for _, kit in ipairs({ "Attack", "Warning", "Assist", "OnMyWay" }) do
		pings[#pings + 1] = G["TitanCallTheShotsPing" .. kit]
	end
	row(marks)
	row(pings)
	assert(pings[1]:GetTop() < marks[1]:GetBottom(), "the pings are not below the marks")
	assert(near(pings[1]:GetLeft(), marks[1]:GetLeft()), "the rows do not start at the same place")
	assert(near(pings[#pings]:GetRight(), marks[#marks]:GetRight()), "the rows do not end at the same place")
	for _, b in ipairs(pings) do
		assert(b.label:GetRight() <= b:GetRight() + 0.01, b:GetName() .. " name runs out of its button")
	end
	s.sim:expectOnScreen(p)
	return s
end)

scenario("every client surface, in and out of combat and across a reload, with the popout open", function()
	local s = boot()
	s:open()
	s.sim:exercise({ addons = { "TitanCallTheShots" } })
	return s
end)

---------------------------------------------------------------------------------------------------------------------

local filter = arg[1]
local passed, failed = 0, 0
for _, sc in ipairs(scenarios) do
	if not filter or sc.name:find(filter, 1, true) then
		local ok, result = pcall(sc.fn)
		if ok and type(result) == "table" and result.sim then
			ok, result = pcall(result.sim.expectNoErrors, result.sim, "TitanCallTheShots")
		end
		if ok then
			passed = passed + 1
			print("PASS " .. sc.name)
		else
			failed = failed + 1
			print("FAIL " .. sc.name .. "\n     " .. tostring(result):gsub("\n", "\n     "))
		end
	end
end
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
