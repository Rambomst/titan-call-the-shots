-- Start-up, settings and the watcher that keeps the click layer on the Titan button out of combat.
local addonName, ns = ...

local Core = { ns = ns }
ns.Core = Core
TitanCallTheShots = Core

local DEFAULTS = {
	keepOpen = false,
}

local watcher = CreateFrame("Frame")
local waited = 0

-- Secure frames can only be made and set out of combat; a /reload in combat builds them when it ends.
function Core.Setup()
	if Core.ready then
		return
	end
	if InCombatLockdown() then
		Core.setupPending = true
		return
	end
	ns.Popout.Create()
	ns.Aim.Create(ns.Popout.frame)
	ns.Overlay.Create(ns.Popout.frame)
	ns.Plugin.SetupPlacement()
	Core.ready = true
	Core.ApplySettings()
	watcher:SetScript("OnUpdate", Core.OnUpdate)
end

function Core.ApplySettings()
	if not Core.ready then
		return
	end
	if InCombatLockdown() then
		Core.settingsPending = true
		return
	end
	ns.Popout.frame:SetAttribute("keepopen", TitanCallTheShotsDB.keepOpen and true or nil)
end

function Core.SetKeepOpen(on)
	TitanCallTheShotsDB.keepOpen = on and true or false
	Core.ApplySettings()
end

function Core.OnUpdate(_, elapsed)
	waited = waited + elapsed
	if waited < 0.1 then
		return
	end
	waited = 0
	ns.Plugin.PlaceOnce()
	ns.Overlay.Sync()
	ns.Popout.Refresh()
	ns.Aim.Refresh()
end

watcher:RegisterEvent("ADDON_LOADED")
watcher:RegisterEvent("PLAYER_REGEN_DISABLED")
watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
watcher:RegisterEvent("PLAYER_TARGET_CHANGED")
watcher:RegisterEvent("RAID_TARGET_UPDATE")
watcher:SetScript("OnEvent", function(_, event, arg)
	if event == "ADDON_LOADED" then
		if arg == addonName then
			TitanCallTheShotsDB = TitanCallTheShotsDB or {}
			for key, value in pairs(DEFAULTS) do
				if TitanCallTheShotsDB[key] == nil then
					TitanCallTheShotsDB[key] = value
				end
			end
			Core.Setup()
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- Combat lockdown starts after this event: the last moment the layer can still be moved.
		ns.Overlay.Sync()
		ns.Overlay.CombatStart()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if Core.setupPending then
			Core.setupPending = nil
			Core.Setup()
		end
		if Core.settingsPending then
			Core.settingsPending = nil
			Core.ApplySettings()
		end
		ns.Plugin.ApplyCenter()
		ns.Overlay.Sync()
	else
		ns.Popout.Refresh()
	end
end)
