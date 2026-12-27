-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config

-- Read a single Universe export. Only the fields mapped below can reach AceDB.
-- Universe 3.4.11, ScriptSerialization.lua / Defaults.lua (schema 3.45).

local LIMIT = 512 * 1024
local NIL = {}
local function decode( input )
	if type( input ) ~= "string" or #input > LIMIT then return end
	local pos, budget = input:find( "%S" ), 20000
	if not pos or input:sub( pos, pos ) ~= "{" then return end
	local function take()
		pos = pos + 1
		return input:sub( pos - 1, pos - 1 )
	end
	local function scalar( tag )
		if tag == "t" then return true end
		if tag == "f" then return false end
		if tag == "&" then return NIL end
		if tag ~= "$" and tag ~= "?" and tag ~= "%" then return end
		local parts = {}
		while true do
			local stop = input:find( "[\\,=}]", pos )
			if not stop then return end
			parts[ #parts + 1 ] = input:sub( pos, stop - 1 )
			pos = stop
			if input:sub( pos, pos ) ~= "\\" then break end
			pos = pos + 1
			local escaped = take()
			if not escaped:match( "[\\,=}]" ) then return end
			parts[ #parts + 1 ] = escaped
		end
		local str = table.concat( parts )
		if tag ~= "%" then return str end
		local n = tonumber( str )
		if n and n > -math.huge and n < math.huge then return n end
	end
	local function readTable( depth )
		if depth > 24 then return end
		local values, seen = {}, {}
		if input:sub( pos, pos ) == "}" then pos = pos + 1; return values end
		while budget > 0 do
			budget = budget - 1
			local key = scalar( take() )
			if not key then return end
			if type( key ) ~= "string" and type( key ) ~= "number" then return end
			if seen[ key ] or take() ~= "=" then return end
			seen[ key ] = true
			local tag = take()
			local value
			if tag == "{" then value = readTable( depth + 1 ) else value = scalar( tag ) end
			if value == nil then return end
			if value ~= NIL then values[ key ] = value end
			local sep = take()
			if sep == "}" then return values end
			if sep ~= "," then return end
		end
	end
	pos = pos + 1
	local root = readTable( 1 )
	if root and not input:find( "%S", pos ) then return root end
end

local function nameOf( s )
	if type( s ) ~= "string" or #s > 256 or s:find( "%c" ) then return end
	return s:match( "^%s*(.-)%s*$" )
end

local function number( v )
	if type( v ) == "string" then v = tonumber( v ) end
	if type( v ) == "number" and v > -math.huge and v < math.huge then return v end
end

local function bounded( plan, value, low, high, scale )
	if value == nil then return end
	local n = number( value )
	if not n then plan.invalid = true; return end
	scale = scale or 1
	local out = math.floor( math.min( high, math.max( low, n ) ) * scale + 0.5 ) / scale
	if out ~= n then plan.adjusted = plan.adjusted + 1 end
	return out
end

local function flags( plan, src, dest, fields )
	for key, id in pairs( fields ) do
		local v = src[ key ]
		if v ~= nil then
			if type( v ) ~= "boolean" then plan.invalid = true; return end
			dest[ id ] = v
		end
	end
end

local function orderedIndices( plan, entries )
	if type( entries ) ~= "table" then plan.invalid = true; return end
	local indices = {}
	for i in pairs( entries ) do
		if type( i ) ~= "number" or i < 1 or i % 1 ~= 0 or #indices >= 1024 then plan.invalid = true; return end
		indices[ #indices + 1 ] = i
	end
	table.sort( indices )
	return indices
end

local function auraList( plan, entries, plates )
	local names, result = {}, {}
	for _, i in ipairs( orderedIndices( plan, entries ) or {} ) do
		local entry = entries[ i ]
		local name = type( entry ) == "table" and nameOf( entry.name )
		if not name then plan.invalid = true; return end
		-- Universe can store spell buttons alongside buffs. The plate list
		-- uses plain separators and a colour suffix, with no escaping.
		local unsupported = plates and (entry.isBuff == false or (entry.isSpell and not entry.isBuff)
			or name:find( "[,;]" ) or name:find( "=%s*#%x%x%x%x%x%x$" ))
		if name == "" or unsupported or names[ name:lower() ] then
			plan.skipped = plan.skipped + 1
		else
			names[ name:lower() ] = true
			local item = name
			if entry.useHighlightBuff == true then
				local c, color = entry.highlightColor, {}
				if type( c ) ~= "table" then plan.invalid = true; return end
				for _, field in ipairs( { "r", "g", "b", "a" } ) do
					color[ field ] = bounded( plan, c[ field ], 0, 1, 1000 )
				end
				if not (color.r and color.g and color.b) then plan.invalid = true; return end
				color.a = color.a or 1
				item = { name = name, color = color }
			end
			result[ #result + 1 ] = item
		end
	end
	return result
end

local function readRaid( plan, src )
	local layout, indicators, distance, auras = plan.layout, plan.indicators, plan.distance, plan.auras
	local width = bounded( plan, src.raidWidthText, 100, 320 )
	layout.groupPartyWidth, layout.groupRaidWidth = width, width
	layout.groupPartyHeight = bounded( plan, src.raidHeightText, 36, 100 )
	layout.groupRaidHeight = bounded( plan, src.raidHeightText, 38, 100 )
	flags( plan, src, layout, { gorisontalModeButton = "groupFrameHorizontal" } )
	flags( plan, src, indicators, {
		showManaButton = "groupFrameMana", showClassIconButton = "groupFrameClass",
		showProcentButton = "groupFrameHP", showProcentShieldButton = "groupFrameAbsorb",
		woundsShowButton = "groupFrameWounds", showServerNameButton = "groupFrameShard",
		highlightSelectedButton = "groupFrameTarget",
	} )
	flags( plan, src, distance, { showDistanceButton = "groupFrameDistance", showArrowButton = "groupFrameArrow" } )
	distance.groupFrameRange = bounded( plan, src.distanceText, 0, 100 )
	for _, section in ipairs( { indicators, distance } ) do
		for k, v in pairs( section ) do
			if v == true and k ~= "groupFrameRange" and k ~= "groupFrameTarget" then section.groupFrameDetails = true; break end
		end
	end
	auras.groupAuraSize = bounded( plan, src.buffSize, 10, 32 )
	auras.groupAuraOpacity = bounded( plan, src.buffsOpacityText, 0.1, 1, 100 )
	flags( plan, src, auras, { showBuffTimeButton = "groupAuraTimers" } )
	if src.raidBuffs ~= nil and type( src.raidBuffs ) ~= "table" then plan.invalid = true; return end
	local buffs = src.raidBuffs or {}
	flags( plan, buffs, auras, {
		autoDebuffModeButton = "groupAuraAllDebuffs", showImportantButton = "groupAuraImportant",
		checkControlsButton = "groupAuraControl", checkMovementsButton = "groupAuraSlows",
		checkFriendCleanableButton = "groupAuraDispel", colorDebuffButton = "dispelHighlight",
	} )
	if buffs.customBuffs ~= nil then auras.groupAuraList = auraList( plan, buffs.customBuffs ) end
	if buffs.systemBuffButton then plan.skipped = plan.skipped + 1 end
	if next( auras ) then auras.groupCustomizeAuras = true end
end

local ACTIONS = { [0] = "disabled", "select", "menu", "target", "resurrect" }
local function readClicks( plan, src )
	for _, mod in ipairs( { "Simple", "Shift", "Alt", "Ctrl" } ) do
		for _, button in ipairs( { "Left", "Right" } ) do
			local prefix = "action" .. button
			local code = src[ prefix .. "SwitchRaid" .. mod ]
			local raw = src[ prefix .. "Raid" .. mod .. "Bind" ]
			if code ~= nil or raw ~= nil then
				local name = nameOf( raw == nil and "" or raw )
				local suffix = mod == "Simple" and "" or mod
				local key = "groupClick" .. button .. suffix
				---@type string?
				local action = ACTIONS[ code ]
				if not name then plan.invalid = true; return end
				if code == 5 and name ~= "" then
					action = E.Group.GroupResolveBinding( name )
				elseif name ~= "" and code ~= 0 then
					action = nil -- Universe can combine two actions on one click.
				else
					name = ""
				end
				if action then
					plan.clicks[ key ], plan.clicks[ key .. "Name" ] = action, name
				else
					plan.manual[ #plan.manual + 1 ] = (suffix == "" and "" or suffix .. "+") .. L[ "GROUP_CLICK_" .. button:upper() ]
				end
			end
		end
	end
end

local function plateList( plan, entries )
	local names, bytes = {}, 0
	for _, entry in ipairs( auraList( plan, entries, true ) or {} ) do
		if type( entry ) == "table" then
			local c = entry.color
			entry = entry.name .. string.format( "=#%02X%02X%02X", math.floor(c.r*255+0.5),
				math.floor(c.g*255+0.5), math.floor(c.b*255+0.5) )
		end
		local length = #entry + (#names > 0 and 2 or 0)
		if bytes + length <= 16384 then
			names[ #names+1 ], bytes = entry, bytes+length
		else
			plan.skipped = plan.skipped+1
		end
	end
	-- Preserve the existing list if none of the supplied names could be
	-- represented. Only an explicit empty table requests a clear.
	if not plan.invalid and (#names > 0 or not next( entries )) then return table.concat( names, ", " ) end
end

local function readAboveHead( plan, src )
	if not src or src.buffGroups == nil then return end
	local p = plan.plates
	for _, i in ipairs( orderedIndices( plan, src.buffGroups ) or {} ) do
		local groupInfo = src.buffGroups[ i ]
		if type( groupInfo ) ~= "table" or
				(groupInfo.aboveHeadButton ~= nil and type( groupInfo.aboveHeadButton ) ~= "boolean") then
			plan.invalid = true
			return
		end
		if groupInfo.aboveHeadButton then
			p.npDebuffSize = bounded( plan, groupInfo.size, 12, 32 )
			local rows = bounded( plan, groupInfo.h, 1, 12 ) or 1
			p.npAuraPerRow = bounded( plan, groupInfo.w, 1, 12 )
			if p.npAuraPerRow then p.npMaxDebuffs = bounded( plan, p.npAuraPerRow*rows, 1, 12 ) end
			flags( plan, groupInfo, p, {
				checkControlsButton="npAuraControl", checkMovementsButton="npAuraSlows",
				showImportantButton="npAuraImportant", flipBuffsButton="npAuraReverse",
				aboveHeadFriendPlayersButton="npFriendlyPlayerAuras",
				aboveHeadNotFriendPlayersButton="npEnemyPlayerAuras",
				aboveHeadFriendMobsButton="npFriendlyNpcAuras",
				aboveHeadNotFriendMobsButton="npEnemyNpcAuras",
			} )
			-- Universe groups neutral and hostile mobs under "not friend".
			p.npNeutralNpcAuras = p.npEnemyNpcAuras
			if groupInfo.buffs ~= nil then p.npAuraList = plateList( plan, groupInfo.buffs ) end
			if next( p ) then p.npAuraNames, p.npShowDebuffs = true, true end
			return
		end
	end
end

local SECTIONS = { "layout", "indicators", "distance", "auras", "plates", "clicks" }
function Config.MuiUniversePreview( input )
	local src = decode( input )
	if not src then return nil, "UNI_INVALID" end
	local version = number( src.version )
	if not version or version <= 0 then return nil, "UNI_INVALID" end
	if version > 3.45 then return nil, "UNI_NEWER" end
	for _, key in ipairs( { "mainFormSettings", "raidFormSettings", "bindFormSettings", "buffFormSettings" } ) do
		if src[ key ] ~= nil and type( src[ key ] ) ~= "table" then return nil, "UNI_INVALID" end
	end
	local plan = {
		source = nameOf( src.name ) or "Universe", version = version, active = Config.ProfileActive(), profile = Config.profile,
		layout = {}, indicators = {}, distance = {}, auras = {}, plates = {}, clicks = {}, selected = {}, manual = {},
		adjusted = 0, skipped = 0, bindingsOff = (src.mainFormSettings or {}).useBindSubSystem == false,
	}
	readAboveHead( plan, src.buffFormSettings )
	readRaid( plan, src.raidFormSettings or {} )
	readClicks( plan, src.bindFormSettings or {} )
	if plan.invalid then return nil, "UNI_INVALID" end
	local available = false
	for _, section in ipairs( SECTIONS ) do
		local values = plan[ section ]
		if type( values ) == "table" and next( values ) then
			available = true
			plan.selected[ section ] = section ~= "clicks" and section ~= "plates"
		end
	end
	if not available then return nil, "UNI_EMPTY" end
	return plan
end

local function same( a, b )
	if a == b then return true end
	if type( a ) ~= "table" or type( b ) ~= "table" then return false end
	for k, v in pairs( a ) do if not same( v, b[ k ] ) then return false end end
	for k in pairs( b ) do if a[ k ] == nil then return false end end
	return true
end

function Config.MuiUniverseChanges( plan )
	local merged, count = E.Formatting.DeepCopy( Config.profile ), 0
	for _, section in ipairs( SECTIONS ) do
		if plan.selected[ section ] then
			for k, v in pairs( plan[ section ] ) do
				if not same( v, merged[ k ] ) then
					merged[ k ], count = E.Formatting.DeepCopy( v ), count + 1
				end
			end
		end
	end
	return merged, count
end

function Config.MuiUniverseApply( plan )
	if not Config.muiData or plan.active ~= Config.ProfileActive() or plan.profile ~= Config.profile or plan.applied then
		return false, "UNI_CHANGED"
	end
	local merged, count = Config.MuiUniverseChanges( plan )
	if count == 0 then return false, "UNI_NO_CHANGES" end
	local base = plan.active .. " - " .. L.UNI_BACKUP
	local name, n = base, 1
	while not Config.ProfileSlotEmpty( name ) do
		n = n + 1
		name = base .. " " .. n
	end
	if not Config.ProfileSnapshot( name ) or Config.ProfileSlotEmpty( name ) then return false, "UNI_FAILED" end
	plan.applied = true
	Config.ReplaceActiveProfile( merged )
	return true, name
end
