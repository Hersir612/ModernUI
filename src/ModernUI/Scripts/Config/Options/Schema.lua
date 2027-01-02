-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local DataBars = E.DataBars
local Group = E.Group
local Minimap = E.Minimap
local Portraits = E.Portraits

local dependencies = {
	classPanels = "class anchors",
	aceTheme = "theme", decimalLength = "units data", numberPrefixStyle = "units data",
	readyCheckFlash = "ready", showParty = "groupVisible partySwitch", showPet = "pet", showToT = "tot",
	showPlayer = "player", showThreat = "target", maxBuffs = "slots player target tot anchors",
	showPortraits = "portraits units anchors", showPortraitsParty = "partyLayout layout",
	portraitSideParty = "partyLayout layout", groupFrameShowSelf = "roster layout",
	groupFrameHorizontal = "layout", groupFrameDetails = "layout",
	groupPartyWidth = "partyLayout layout", groupPartyHeight = "partyLayout layout",
	groupBg = "background", barBg = "background",
	groupRaidWidth = "layout", groupRaidHeight = "layout", groupAuraSize = "layout groupAuras",
	groupAuraTimers = "layout groupAuras", groupCustomizeAuras = "layout groupAuras",
	auraWatchEnabled = "groupAuras", auraWatchList = "watch groupAuras", groupAuraOpacity = "opacity",
	hideStockProgressBars = "progress", useStockCastbar = "stock cast",
	useStockBuffs = "stock units", useStockRaid = "stock groupVisible raidSwitch",
	useStockParty = "stock groupVisible partySwitch", useStockTarget = "stock target auras",
	useStockToT = "stock tot", useStockPet = "stock pet", useStockMount = "stock",
	useStockMinimap = "stock map anchors", useStockPlayer = "stock player auras",
}
local categories = {
	general = "", nameplates = "plates", bags = "bags", maps = "map",
	datatexts = "texts", databars = "data", classPanels = "bard", tooltip = "",
}
local tabs = {
	general = "units", colors = "units cast", group = "group", groupclicks = "",
	cast = "cast", range = "target group",
}
local function effects( row, key )
	if row.tab == "fonts" then return "fonts units data bard class texts" end
	if key == "mpMana" then return "units cast class" end
	if key:find( "^classBar" ) then return "class anchors" end
	if key:find( "^groupAura" ) or key == "dispelHighlight" then return "groupAuras" end
	if key:find( "AuraBar" ) or key:find( "^auraBar" ) then
		if key:find( "Width" ) or key:find( "Height" ) or key:find( "Spacing" ) or key:find( "Max$" ) then
			return "auraLayout auras anchors"
		end
		return "auras"
	end
	if key:find( "^customText" ) then return "custom" end
	if key:find( "PvpFlag" ) then return "pvp" end
	if row.tab == "single" then
		if key:lower():find( "portrait" ) or key:find( "FrameW" ) then
			return "portraits anchors " .. row.unit
		end
		return row.unit
	end
	if key == "minimapSize" then return "map anchors" end
	if key == "bardBuffsIconSize" then return "bard anchors" end
	if row.category == "databars" and (key:find( "Orient" ) or key:find( "Length" ) or key:find( "Thickness" )) then
		return "barLayout anchors"
	end
	return categories[ row.category ] or tabs[ row.tab ]
end
---@class MuiOption
---@field key string
---@field kind string
---@field label string
---@field category string
---@field tab? string
---@field tracker? boolean
---@field profileKey? string
---@field effects string
---@field defaultValue any
---@field min? number
---@field max? number

---@class MuiSchema
---@field fields table<string, MuiOption>
---@field sections table<string, table<string, MuiOption>>
---@field rows MuiOption[]
---@field defaults table
---@type MuiSchema
local schema = Config.schema
for _, row in ipairs( schema.rows ) do
	local key = row.key
	if key and row.kind ~= "action" then
		local section = row.category or "general"
		local fields = Config.schema.sections[ section ] or {}
		Config.schema.sections[ section ] = fields
		local defaults = row.kind == "color" and Config.schema.defaults.colors or Config.schema.defaults
		if row.tracker then defaults = Config.schema.defaults.classPanels.BARD.tracker end
		if row.defaultValue ~= nil then defaults[ key ] = row.defaultValue end
		row.defaultValue = defaults[ key ]
		row.effects = dependencies[ key ] or effects( row, key )
		Config.schema.fields[ key ], fields[ row.profileKey or key ] = row, row
	end
end

-- Layout captures are optional and have no value until the wizard runs.
-- Keep unconfigured group bindings absent from v77 as well.
local profileTypes = { moverLayout = "table", modernPositions = "table", classicPositions = "table" }
for key, value in pairs( schema.defaults ) do profileTypes[ key ] = type( value ) end
for _, row in ipairs( schema.rows ) do
	if row.tab == "groupclicks" and row.key then profileTypes[ row.key ] = "string" end
end

---@param profile table
---@return table
function Config:ExportProfile( profile )
	local data = {}
	for key in pairs( profileTypes ) do
		if profile[ key ] ~= nil then data[ key ] = E.Formatting.DeepCopy( profile[ key ] ) end
	end
	return data
end

local function finite( value )
	return type( value ) == "number" and value > -math.huge and value < math.huge
end

local function validTune( race, tune )
	return type( race ) == "string" and race:find( "%S" ) ~= nil and type( tune ) == "table"
		and finite( tune.scale ) and finite( tune.posZ )
end

-- Only user-supplied fields can identify a profile. Migrations fill in
-- defaults even for arbitrary AceSerializer tables.
local function tableHasSetting( key, value )
	if key == "classPanels" then
		for class, panel in pairs( value ) do
			if Config.classResources[ class ] and type( panel ) == "table" then
				for _, item in pairs( panel ) do
					if type( item ) ~= "table" or next( item ) then return true end
				end
			end
		end
		return false
	end
	if key == "colors" or key == "classColors" then
		for name, color in pairs( value ) do
			local known = schema.defaults[ key ][ name ]
			if known and type( color ) == "table" then
				for component in pairs( color ) do
					if known[ component ] ~= nil then return true end
				end
			end
		end
		return false
	end
	if key == "modernPositions" or key == "classicPositions" then
		for name in pairs( value ) do
			if name ~= "_captureSize" then return true end
		end
		return false
	end
	if key == "portraits3DTune" then
		for race, tune in pairs( value ) do
			if validTune( race, tune ) then return true end
		end
		return false
	end
	-- Remaining table settings are ordered aura lists or a retired stash.
	if key == "npStockBarsPrev" then return false end
	for _, entry in ipairs( value ) do
		local name = type( entry ) == "table" and entry.name or entry
		if type( name ) == "string" and name:find( "%S" ) then return true end
	end
	return false
end

---@param data table
---@param version number
---@return boolean
function Config:IsProfileSource( data, version )
	local found = false
	-- v74 ignores inactive preset sizes. When enabled, missing dimensions
	-- are normal because AceDB strips values equal to the old defaults.
	if version <= 74 then
		local enabled = data.groupUseUniverseSize
		if enabled ~= nil and type( enabled ) ~= "boolean" then return false end
		local w, h = data.groupUniverseWidth, data.groupUniverseHeight
		if w ~= nil and not finite( tonumber( w ) ) then return false end
		if h ~= nil and not finite( tonumber( h ) ) then return false end
		found = enabled == true
	end
	-- Check every known field before a migration can coerce or discard it.
	-- Finding a setting establishes the source, but never ends validation.
	for key, value in pairs( data ) do
		local alias = self.legacyProfileAliases[ key ]
		local target = alias and version <= alias.last and alias.target or key
		local expected = profileTypes[ target ]
		if version < 80 and target == "classPanels" then return false end
		if version < 80 and schema.defaults.classPanels.BARD.tracker[ key ] ~= nil then
			expected = type( schema.defaults.classPanels.BARD.tracker[ key ] )
		end
		if expected and target ~= "version" then
			if version <= 42 and expected == "table" and type( value ) == "string" and target:match( "^auraBar" ) then
				-- Empty CSV lists were normal defaults, but cannot identify a profile.
				found = found or value:find( "[^,%s]" ) ~= nil
			elseif type( value ) ~= expected or (expected == "number" and not finite( value )) then
				return false
			else
				found = found or expected ~= "table" or tableHasSetting( target, value )
			end
		end
	end
	return found
end

-- Legacy snapshots can omit the screen size and either high endpoint.
-- Only the frames present in the snapshot need coordinates.
local function validLayout( layout, movers )
	if type( layout ) ~= "table" then return false end
	for name, entry in pairs( layout ) do
		if type( name ) ~= "string" or type( entry ) ~= "table" then return false end
		if movers and name == "MoverAnchors" then
			for id, link in pairs( entry ) do
				if type( id ) ~= "string" or type( link ) ~= "table" or type( link.parent ) ~= "string"
					or type( link.side ) ~= "string" or not finite( link.x ) or not finite( link.y ) then return false end
			end
		elseif movers and not name:match( "^DnD:" ) then return false
		elseif name == "_captureSize" then
			if not finite( entry.sw ) or entry.sw <= 0 or not finite( entry.sh ) or entry.sh <= 0 then return false end
		else
			if not finite( entry.posX ) or not finite( entry.posY ) then return false end
			if entry.sw ~= nil and (not finite( entry.sw ) or entry.sw <= 0) then return false end
			if entry.sh ~= nil and (not finite( entry.sh ) or entry.sh <= 0) then return false end
			if entry.highPosX ~= nil and not finite( entry.highPosX ) then return false end
			if entry.highPosY ~= nil and not finite( entry.highPosY ) then return false end
		end
	end
	return true
end

-- Full v77 profiles can contain values outside the current slider ranges
-- (including older tick periods). Validate their storage shape before
-- replacing the active table. Scoped MUI-NP-1 imports use editor limits.
---@param data table
---@return boolean
function Config:ValidateProfile( data )
	for key, expected in pairs( profileTypes ) do
		local value = data[ key ]
		if value ~= nil and type( value ) ~= expected then return false end
		if expected == "number" and value ~= nil and not finite( value ) then return false end
	end
	for race, tune in pairs( data.portraits3DTune or {} ) do
		if not validTune( race, tune ) then return false end
	end
	if data.classPanels and not Config.ValidClassPanels( data.classPanels ) then return false end
	if data.moverLayout ~= nil and not validLayout( data.moverLayout, true ) then return false end
	if data.modernPositions ~= nil and not validLayout( data.modernPositions ) then return false end
	if data.classicPositions ~= nil and not validLayout( data.classicPositions ) then return false end
	for _, palette in ipairs( { "colors", "classColors" } ) do
		for _, color in pairs( data[ palette ] or {} ) do
			if type( color ) ~= "table" then return false end
			for _, component in pairs( color ) do
				if type( component ) ~= "number" or not (component >= 0 and component <= 1) then return false end
			end
		end
	end
	return true
end

---@param section string
---@return table
function Config:View( section )
	local values = {}
	for _, row in pairs( self.schema.sections[ section ] or {} ) do
		local storage = row.kind == "color" and Config.profile.colors or Config.profile
		if row.tracker then storage = Config.profile.classPanels.BARD.tracker end
		values[ row.profileKey or row.key ] = storage[ row.key ]
	end
	return values
end

function Config:CancelChanges()
	if self.pendingRef then common.CancelDelayedCall( self.pendingRef ) end
	self.pendingRef, self.pendingKeys = nil, nil
end

local function applyFrames( flags )
	if flags.stock then E.Stock.ApplyStockAddons()
	elseif flags.progress then E.Stock.ApplyHideStockProgress() end
	if flags.theme then
		Config.ApplyAceTheme()
		local dialog = E.Libs.ACD
		if not flags.full and dialog.OpenFrames.ModernUI then dialog:Open( "ModernUI" ) end
	end
	if flags.fonts and E.Fonts.ApplyFontSettings then E.Fonts.ApplyFontSettings() end
	if flags.slots then E.Auras.RebindBuffSlots() end
	if flags.background then E.Interface:ApplySettings() end
	if flags.portraits and Portraits.ApplyPortraitLayout then Portraits.ApplyPortraitLayout()
	elseif flags.partyLayout then Portraits.ApplyPartyPortraitLayout() end
	if flags.player or flags.units or flags.bard then E.Player:ApplySettings( flags ) end
	if flags.target or flags.units or flags.pet or flags.tot then E.Target:ApplySettings( flags ) end
	if flags.opacity then Group.GroupToolsApplyOpacity() end
	if flags.watch and Group.InvalidateAuraWatch then Group.InvalidateAuraWatch() end
	if flags.group or flags.units or flags.layout or flags.groupVisible or flags.groupAuras or flags.ready then
		Group:ApplySettings( flags )
	end
end

---@param flags table<string, boolean>
function Config:ApplySettings( flags )
	applyFrames( flags )
	if flags.auras then E.AuraBars:ApplySettings( flags ) end
	if flags.class then E.ClassBar:ApplySettings() end
	if flags.cast then E.Cast.CastOnFrameTick( common.GetAbsTimeMs() ) end
	if flags.custom and DataBars.ApplyCustomTexts then DataBars.ApplyCustomTexts() end
	if flags.pvp and E.Pvp.RefreshPvpFlag then E.Pvp.RefreshPvpFlag() end
	if flags.data or flags.barLayout then DataBars:ApplySettings( flags ) end
	if flags.texts then DataBars.InitDataTexts() end
	if flags.map then Minimap:ApplySettings()
	elseif flags.full and Minimap.ApplyMinimapStockSettings then Minimap.ApplyMinimapStockSettings() end
	if flags.plates then E.Nameplates:ApplySettings() end
	if flags.bags then E.Bags:ApplySettings() end
	if E.TestMode.active and (flags.units or flags.player or flags.target or flags.cast or flags.bard
		or flags.class or flags.auras or flags.data or flags.barLayout or flags.plates) then E.TestMode.MuiTestRefresh( true ) end
	if (flags.anchors or flags.layout or flags.groupVisible) and E.Fixators.RefreshFixatorAnchors then E.Fixators.RefreshFixatorAnchors() end
end

local function flushChanges()
	local config = E.Config
	local keys = config.pendingKeys
	config.pendingRef, config.pendingKeys = nil, nil
	local flags = {}
	for key in pairs( keys ) do
		local row = Config.schema.fields[ key ]
		local changes = row and row.effects or dependencies[ key ]
		if not changes then Config.ApplyAllRefresh(); return end
		for flag in changes:gmatch( "%S+" ) do flags[ flag ] = true end
	end
	config:ApplySettings( flags )
end

function Config:ApplyChanges( keys )
	self.pendingKeys = self.pendingKeys or {}
	for key, value in pairs( keys ) do
		self.pendingKeys[ type( key ) == "number" and value or key ] = true
	end
	if not self.pendingRef then self.pendingRef = common.DelayedCall( 1, flushChanges ) end
end
