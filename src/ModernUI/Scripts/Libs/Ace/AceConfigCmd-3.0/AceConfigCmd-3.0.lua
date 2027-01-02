--------------------------------------------------------------------------------
-- AceConfigCmd-3.0 (Allods port)
--
-- Drives an AceConfig options table from a slash command — no GUI required. Walks
-- the tree token by token, builds the Ace `info` table, and runs get/set/func with
-- handler resolution and get/set/func/handler/arg inheritance down the tree.
-- Pure Lua; fully testable headless. This alone gives ModernUI/MBM full chat
-- control over their options (`/mbm spell pulse on`).
--------------------------------------------------------------------------------

local MAJOR, MINOR = "AceConfigCmd-3.0", 2
local AceConfigCmd = LibStub:NewLibrary(MAJOR, MINOR)
if not AceConfigCmd then return end

local AceConfigRegistry = LibStub("AceConfigRegistry-3.0")
local AceConsole = LibStub("AceConsole-3.0")
local AceCore = LibStub("AceCore-3.0")

local type, tonumber, tostring, pairs = type, tonumber, tostring, pairs
local strlower, sformat = string.lower, string.format

local function Print(info, msg) AceCore.Print("echo", msg) end

-- value-or-function / value-or-method resolution against the info context
local function callmethod(info, opt, field, ...)
	if field == "set" and not AceConfigRegistry._validateValue(info, ...) then return end
	local v = opt[field]
	if v == nil then v = info[field] end
	if type(v) == "function" then
		return v(info, ...)
	elseif type(v) == "string" then
		local handler = opt.handler or info.handler
		local m = handler and handler[v]
		if type(m) == "function" then return m(handler, info, ...) end
	end
	return nil
end

local function resolve(info, opt, field)
	local v = opt[field]
	if type(v) == "function" then return v(info) end
	if type(v) == "string" and (field == "name" or field == "desc") then return v end
	return v
end

local function flag(info, field)
	local value = info.option[field]
	if type(value) == "boolean" then return value end
	return callmethod(info, info.option, field)
end

local function descend(parent, child, key)
	-- Each candidate's name and visibility may inspect the entire child path.
	local info = AceCore.tcopy(parent)
	info[#info + 1] = key
	info.type, info.option = child.type, child
	if child.handler ~= nil then info.handler = child.handler end
	if child.get ~= nil then info.get = child.get end
	if child.set ~= nil then info.set = child.set end
	if child.func ~= nil then info.func = child.func end
	if child.arg ~= nil then info.arg = child.arg end
	if child.validate ~= nil then info.validate = child.validate end
	return info
end

--------------------------------------------------------------------- value parsing
local function parseBool(s, current)
	if s == nil or s == "" then return not current end
	s = strlower(s)
	if s == "on" or s == "1" or s == "true" or s == "yes" then return true end
	if s == "off" or s == "0" or s == "false" or s == "no" then return false end
	return nil
end

--------------------------------------------------------------------- leaf handlers
local function showGroup(info, opt)
	local title = resolve(info, opt, "name") or info.appName
	Print(info, sformat("== %s ==", tostring(title)))
	for k, child in pairs(opt.args) do
		local ci = descend(info, child, k)
		if not flag(ci, "hidden") then
			local nm = resolve(ci, child, "name") or k
			Print(info, sformat("  %s  (%s)", tostring(nm), child.type))
		end
	end
end

local function handleLeaf(info, opt, input, pos)
	local t = opt.type

	if t == "execute" then
		callmethod(info, opt, "func")
		return
	elseif t == "header" or t == "description" then
		Print(info, tostring(resolve(info, opt, "name") or ""))
		return
	end

	-- the remaining raw string is the value argument
	local rest = (pos and input:sub(pos)) or ""
	local firstArg, nextPos = AceConsole.GetArgs(nil, input, 1, pos or 1)

	if t == "toggle" then
		local cur = callmethod(info, opt, "get")
		local value = parseBool(firstArg, cur)
		if value == nil then Print(info, "expected on or off"); return end
		callmethod(info, opt, "set", value)
	elseif t == "range" then
		local n = tonumber(firstArg)
		if not n or n ~= n or math.abs(n) == math.huge then Print(info, "expected a number"); return end
		if type(opt.min) == "number" and n < opt.min then n = opt.min end
		if type(opt.max) == "number" and n > opt.max then n = opt.max end
		callmethod(info, opt, "set", n)
	elseif t == "input" then
		callmethod(info, opt, "set", rest)
	elseif t == "keybinding" then
		callmethod(info, opt, "set", firstArg)
	elseif t == "select" or t == "multiselect" then
		local values = opt.values
		if type(values) == "function" then values = values(info) end
		if type(values) ~= "table" then Print(info, "no values"); return end
		local want = firstArg and strlower(firstArg)
		local matchKey
		for k, label in pairs(values) do
			if strlower(tostring(k)) == want or strlower(tostring(label)) == want then matchKey = k; break end
		end
		if matchKey == nil then
			Print(info, "valid values:")
			for k, label in pairs(values) do Print(info, sformat("  %s = %s", tostring(k), tostring(label))) end
			return
		end
		if t == "select" then
			callmethod(info, opt, "set", matchKey)
		else
			local stateArg = AceConsole.GetArgs(nil, input, 1, nextPos)
			local value = parseBool(stateArg, callmethod(info, opt, "get", matchKey))
			if value == nil then Print(info, "expected on or off"); return end
			callmethod(info, opt, "set", matchKey, value)
		end
	elseif t == "color" then
		local channels = { 1, 1, 1, 1 }
		local token = firstArg
		for i = 1, 4 do
			if i > 1 and not token then break end
			local value = tonumber(token)
			if not value or not (value >= 0 and value <= 1) then
				Print(info, "expected color channels between 0 and 1")
				return
			end
			channels[i] = value
			token, nextPos = AceConsole.GetArgs(nil, input, 1, nextPos)
		end
		if token then Print(info, "too many color channels"); return end
		callmethod(info, opt, "set", unpack(channels))
	else
		Print(info, "cannot set option of type " .. tostring(t))
	end
end

--------------------------------------------------------------------- traversal
local function handle(info, opt, input, parampos)
	local arg, nextpos = AceConsole.GetArgs(nil, input, 1, parampos)
	if not arg or arg == "" then
		showGroup(info, opt)
		return
	end

	local want = strlower(arg)
	for k, child in pairs(opt.args) do
		local ci = descend(info, child, k)
		if not flag(ci, "hidden") then
			local nm = resolve(ci, child, "name")
			if strlower(tostring(k)) == want or (nm and strlower(tostring(nm)) == want) then
				if flag(ci, "disabled") then Print(ci, "option disabled"); return end
				if child.type == "group" then handle(ci, child, input, nextpos)
				else handleLeaf(ci, child, input, nextpos) end
				return
			end
		end
	end
	Print(info, "unknown option: " .. arg)
	showGroup(info, opt)
end

--------------------------------------------------------------------- public
-- HandleCommand(slash, appName, input)  — input is the args string (no command word)
function AceConfigCmd:HandleCommand(slash, appName, input)
	local getter = AceConfigRegistry:GetOptionsTable(appName)
	if not getter then
		AceCore.Print("echo", sformat("AceConfigCmd: no options registered for %q.", tostring(appName)))
		return
	end
	local options = getter("cmd", MAJOR)
	if type(options) ~= "table" then return end

	local info = {
		[0] = slash, options = options, uiType = "cmd", uiName = MAJOR, appName = appName,
		handler = options.handler, get = options.get, set = options.set, func = options.func,
		arg = options.arg, option = options, type = options.type, validate = options.validate,
	}
	if not flag(info, "hidden") and not flag(info, "disabled") then handle(info, options, input or "", 1) end
end

-- convenience: register a slash command that drives the options table
function AceConfigCmd:CreateChatCommand(slashcmd, appName)
	AceConsole:RegisterChatCommand(slashcmd, function(input)
		AceConfigCmd:HandleCommand(slashcmd, appName, input)
	end)
end

return AceConfigCmd
