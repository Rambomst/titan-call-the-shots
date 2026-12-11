-- A stand-in for the parts of Blizzard_RestrictedAddOnEnvironment that Titan Panel [Call the Shots] uses. forever_sim does
-- not load that addon (its snippet code needs client natives the sim lacks), so the scenarios install this instead,
-- following SecureHandlers.lua, RestrictedFrames.lua and SecureHoverDriver.lua of the Blizzard UI source the sim
-- runs (1.60.1.70425):
--   * SecureHandlerBaseTemplate and SecureHandlerClickTemplate come from Blizzard's own SecureHandlerTemplates.xml;
--   * snippets run secure, with self, owner and control as frame handles and the handler's arguments;
--   * in combat a handle reaches protected frames only (RestrictedFrames.lua's GetHandleFrame);
--   * WrapScript runs the pre-body, the original handler, then the post-body if the pre-body returned a message;
--   * RegisterAutoHide and AddToAutoHide are recorded, and R.autoHideExpire hides a registered frame the way the
--     hover driver does once the cursor has been away for its delay.
-- It also gives SecureActionButtons the client's modified attribute lookup, GetAttribute(prefix, name, suffix),
-- which the sim's GetAttribute lacks, and SpellCanTargetItemID, which SecureActionButton_OnClick calls.
local R = {}

function R.install(sim)
	local G = sim.G
	local Taint = sim.taint
	R.autohide = {}

	-- The client checks these in this order (SecureButton_GetModifiedAttribute's frame:GetAttribute(prefix, name,
	-- suffix)): a plain "type1" does not answer a shift-click, "*type1" does.
	G.SecureButton_GetModifiedAttribute = function(frame, name, button, prefix, suffix)
		prefix = prefix or G.SecureButton_GetModifierPrefix(frame)
		suffix = suffix or G.SecureButton_GetButtonSuffix(button)
		for _, key in ipairs({ prefix .. name .. suffix, "*" .. name .. suffix, prefix .. name .. "*",
			"*" .. name .. "*", name }) do
			local value = frame:GetAttribute(key)
			if value ~= nil then
				return value
			end
		end
		-- One nil, not none: callers pass the result straight to tonumber.
		return nil
	end
	G.SpellCanTargetItemID = G.SpellCanTargetItemID or function()
		return false
	end

	local HANDLE = {}
	HANDLE.__index = HANDLE
	local handles = setmetatable({}, { __mode = "k" })

	local function handle(frame)
		if frame == nil then
			return nil
		end
		local h = handles[frame]
		if not h then
			h = setmetatable({ frame = frame }, HANDLE)
			handles[frame] = h
		end
		return h
	end
	R.handle = handle

	local function reach(h)
		local frame = rawget(h, "frame")
		if G.InCombatLockdown() and not frame:IsProtected() then
			error("Invalid frame handle", 3)
		end
		return frame
	end

	function HANDLE:GetName()
		return rawget(self, "frame"):GetName()
	end
	function HANDLE:IsShown()
		return reach(self):IsShown()
	end
	function HANDLE:IsVisible()
		return reach(self):IsVisible()
	end
	function HANDLE:GetAttribute(name)
		return reach(self):GetAttribute(name)
	end
	function HANDLE:SetAttribute(name, value)
		reach(self):SetAttribute(name, value)
	end
	function HANDLE:GetFrameRef(label)
		return reach(self):GetAttribute("frameref-" .. label)
	end
	function HANDLE:Show()
		local frame = reach(self)
		frame:Show()
		frame:SetAttribute("statehidden", nil)
	end
	function HANDLE:Hide()
		local frame = reach(self)
		frame:Hide()
		frame:SetAttribute("statehidden", true)
	end
	-- Override bindings a snippet sets, by owning frame then key: { target = frame name, button = mouse button }.
	R.bindings = {}
	function HANDLE:SetBindingClick(priority, key, target, button)
		local frame = reach(self)
		if type(target) == "table" then
			target = rawget(target, "frame"):GetName()
		end
		R.bindings[frame] = R.bindings[frame] or {}
		R.bindings[frame][key] = { target = target, button = button }
	end
	function HANDLE:ClearBindings()
		R.bindings[reach(self)] = nil
	end
	function HANDLE:RegisterAutoHide(ttl)
		R.autohide[reach(self)] = { ttl = tonumber(ttl), also = {} }
	end
	function HANDLE:UnregisterAutoHide()
		R.autohide[reach(self)] = nil
	end
	function HANDLE:AddToAutoHide(other)
		local entry = R.autohide[reach(self)]
		if not entry then
			error("Parent frame is not registered for auto-hide", 2)
		end
		local child = rawget(other, "frame")
		if not child:IsProtected() then
			error("Invalid frame handle for AddToAutoHide", 2)
		end
		entry.also[#entry.also + 1] = child
	end

	-- The restricted environment's globals that these snippets can reach.
	local SAFE = {
		type = type,
		tostring = tostring,
		tonumber = tonumber,
		select = select,
		pairs = pairs,
		ipairs = ipairs,
		math = math,
		string = string,
		table = table,
	}

	local function run(header, frame, body, signature, ...)
		if type(body) ~= "string" then
			return
		end
		local chunk = assert(loadstring("local " .. signature .. " = ...\n" .. body, "=(snippet)"))
		setfenv(chunk, setmetatable({ owner = handle(header), control = handle(header) }, { __index = SAFE }))
		local args = { n = select("#", ...), ... }
		local results = {}
		Taint.dispatch(nil, function()
			results = { chunk(handle(frame), unpack(args, 1, args.n)) }
		end)
		return unpack(results, 1, table.maxn(results))
	end
	R.run = run

	G.SecureHandler_OnLoad = function(self)
		self.Execute = function(header, body)
			run(header, header, body, "self")
		end
		self.WrapScript = function(header, frame, script, preBody, postBody)
			G.SecureHandlerWrapScript(frame, script, header, preBody, postBody)
		end
		self.SetFrameRef = function(frame, label, ref)
			G.SecureHandlerSetFrameRef(frame, label, ref)
		end
	end

	G.SecureHandler_OnClick = function(self, snippetAttr, button, down)
		run(self, self, self:GetAttribute(snippetAttr), "self,button,down", button, down)
	end

	G.SecureHandlerSetFrameRef = function(frame, label, ref)
		frame:SetAttribute("frameref-" .. label, handle(ref))
	end

	G.SecureHandlerWrapScript = function(frame, script, header, preBody, postBody)
		assert(select(2, header:IsProtected()), "Header frame must be explicitly protected")
		assert(script == "OnClick", "the stand-in wraps OnClick only")
		local original = frame:GetScript(script)
		local function wrapped(self, button, down, ...)
			local newbutton, message
			if not G.InCombatLockdown() or self:IsProtected() then
				newbutton, message = run(header, self, preBody, "self,button,down", button, down)
				if newbutton == false then
					return
				end
				if newbutton then
					button = tostring(newbutton)
				end
			end
			if original then
				original(self, button, down, ...)
			end
			if postBody and message ~= nil then
				run(header, self, postBody, "self,message,button,down", message, button, down)
			end
		end
		-- The client sets the wrapper from secure code, so the click it handles starts secure.
		Taint.dispatch(nil, function()
			frame:SetScript(script, wrapped)
		end)
	end

	-- What the hover driver does once the cursor has been off a registered frame and its additions for the delay.
	function R.autoHideExpire(frame)
		if R.autohide[frame] then
			R.autohide[frame] = nil
			Taint.dispatch(nil, function()
				frame:Hide()
				frame:SetAttribute("statehidden", true)
			end)
		end
	end

	assert(sim.loader.blizzard("Blizzard_RestrictedAddOnEnvironment/SecureHandlerTemplates.xml"),
		"SecureHandlerTemplates.xml did not load")
end

return R
