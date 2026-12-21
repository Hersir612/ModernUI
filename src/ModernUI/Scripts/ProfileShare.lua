-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: ProfileShare — Distributor-lite. Export/import the ACTIVE
-- profile as an AceSerializer string through a copy-paste window (AceGUI
-- MultiLineEditBox). No network half: AceComm is a stub on Allods, so the
-- string travels through chat/Discord/notepad instead.
--
-- Import is gated by the only-up version rule: a string written by a NEWER
-- addon is refused (downgrading would corrupt one-shot migrations), an older
-- one is run through migrateSettings + stamped to CURRENT.
--------------------------------------------------------------------------------

function muiProfileExportString()
	if type( settings ) ~= "table" then return nil end
	local Ser = LibStub and LibStub( "AceSerializer-3.0", true )
	if not Ser then return nil end
	local t = deepCopy( settings )
	t.version = t.version or CURRENT_SETTINGS_VERSION
	return Ser:Serialize( t )
end

function muiProfileImportString( str )
	if type( str ) ~= "string" or str == "" then return false, "empty" end
	local Ser = LibStub and LibStub( "AceSerializer-3.0", true )
	if not Ser then return false, "no serializer" end
	local ok, t = Ser:Deserialize( str )
	-- A scoped export must never be migrated as a complete profile. That
	-- would replace the user's unrelated settings with the defaults.
	if not ok or type( t ) ~= "table" or t.format ~= nil then return false, "bad string" end
	local v = tonumber( t.version ) or 0
	if v > CURRENT_SETTINGS_VERSION then return false, "newer addon" end
	if v < CURRENT_SETTINGS_VERSION and migrateSettings then migrateSettings( t ) end
	t.version = CURRENT_SETTINGS_VERSION
	replaceActiveProfile( t )
	return true
end

local function universeWindow( gui, f, plan )
	f:ReleaseChildren()
	f:SetHeight( 375 + (plan.selected.plates ~= nil and 28 or 0) + (#plan.manual > 0 and 64 or 0) )
	f:SetTitle( L.UNI_TITLE .. " " .. plan.version )
	f:SetStatusText( "" )
	local function label( caption )
		local w = gui:Create( "Label" )
		w:SetFullWidth( true )
		f:AddChild( w )
		w:SetText( caption )
		return w
	end
	label( string.format( L.UNI_TARGET, plan.source, plan.active ) )
	local update
	for _, section in ipairs( { "layout", "indicators", "distance", "auras", "plates", "clicks" } ) do
		if plan.selected[ section ] ~= nil then
			local check = gui:Create( "CheckBox" )
			local title = L[ "UNI_" .. section:upper() ]
			if section == "clicks" and plan.bindingsOff then title = title .. L.UNI_OFF end
			if section == "auras" and plan.auras.groupAuraList then
				title = title .. string.format( L.UNI_LIST, #plan.auras.groupAuraList )
			end
			check:SetLabel( title )
			check:SetValue( plan.selected[ section ] )
			check:SetFullWidth( true )
			f:AddChild( check )
			check:SetCallback( "OnValueChanged", function( _, _, value )
				plan.selected[ section ] = value
				update()
			end )
		end
	end
	local core, size, counts, detail = label( "" ), label( "" ), label( "" ), label( "" )
	if #plan.manual > 0 then aceAddText( f, string.format( L.UNI_MANUAL, table.concat( plan.manual, ", " ) ), 500 ) end
	aceAddText( f, L.UNI_SKIPPED, 500 )
	aceAddText( f, L.UNI_BACKUP_HINT, 500 )
	local apply = aceAddButton( f, L.UNI_APPLY, 1, function()
		local ok, result = muiUniverseApply( plan )
		if not ok then f:SetStatusText( L[ result ] ); return end
		f:ReleaseChildren()
		-- Rebuild the profile dropdowns once the result is dismissed so the
		-- new backup can be copied without first closing the settings window.
		f:SetCallback( "OnClose", function()
			gui:Release( f )
			local dialog = E.Libs.ACD
			if dialog and dialog.OpenFrames.ModernUI then
				dialog:SelectGroup( "ModernUI", "profiles" )
				dialog:Open( "ModernUI" )
			end
		end )
		f:SetHeight( 152 )
		aceAddText( f, string.format( L.UNI_DONE, result ), 500 )
		aceAddText( f, L.UNI_RESTORE, 500 )
		f:DoLayout()
	end )
	update = function()
		local merged, changes = muiUniverseChanges( plan )
		local pWidth, pHeight = groupFrameCoreSize( "party", merged )
		local rWidth, rHeight = groupFrameCoreSize( "raid", merged )
		core:SetText( string.format( L.UNI_CORE, pWidth, pHeight, rWidth, rHeight ) )
		local pw, ph = groupFrameSize( "party", merged )
		local rw, rh = groupFrameSize( "raid", merged )
		size:SetText( string.format( L.UNI_SIZE, pw, ph, rw, rh ) )
		local stats = string.format( L.UNI_COUNTS, changes )
		if plan.adjusted > 0 then stats = stats .. string.format( L.UNI_ADJUSTED, plan.adjusted ) end
		local skipped = plan.skipped + #plan.manual
		if skipped > 0 then stats = stats .. string.format( L.UNI_OMITTED, skipped ) end
		counts:SetText( stats )
		local extra = merged.groupFrameDetails and not settings.groupFrameDetails
		detail:SetText( extra and L.UNI_DETAILS or L.UNI_KEEP )
		if apply then apply:SetDisabled( changes == 0 ) end
		f:SetStatusText( changes == 0 and L.UNI_NO_CHANGES or "" )
	end
	update()
	f:DoLayout()
end

-- Shared copy-paste window for native profiles and Universe exports.
local function shareWindow( mode, plates )
	local AceGUI = LibStub and LibStub( "AceGUI-Allods", true )
	local be = AceGUI and AceGUI.AllodsBackend
	if not (AceGUI and be) then
		if chatSay then chatSay( "notice", L.MSG_PS_NO_HOST ) end
		return
	end
	local f = AceGUI:Create( "Frame" )
	f:SetTitle( mode == "export" and (L.CFG_PROF_EXPORT or "Export profile")
		or (L.CFG_PROF_IMPORT or "Import profile") )
	if plates then f:SetTitle( mode == "export" and L.NP_EXPORT or L.NP_IMPORT ) end
	f:SetStatusText( "" )
	f:SetWidth( 550 ); f:SetHeight( mode == "export" and 275 or 325 ); f:SetLayout( "List" )
	f.LayoutAutoHeight = false
	f:SetCallback( "OnClose", function() AceGUI:Release( f ) end )
	-- Materialize the frame BEFORE adding children: AddChild materializes a
	-- child immediately, and an unmaterialized parent yields a blank widget
	-- (this was the empty export window).
	be:Open( f )
	if f.SetTopLevel then f:SetTopLevel() end  -- float above the /mui dialog scroll
	local sw, sh = aceScreenSize()
	f:SetPosition( math.max( 0, math.floor( (sw - 550) / 2 ) ), math.max( 0, math.floor( (sh - 410) / 2 ) ) )
	if not plates and mode == "import" then aceAddText( f, L.UNI_HINT, 500 ) end

	local eb = AceGUI:Create( "MultiLineEditBox" )
	eb:SetLabel( "" ); eb:SetFullWidth( true )
	if eb.SetNumLines then eb:SetNumLines( 9 ) end
	f:AddChild( eb )
	eb:DisableButton( true )
	eb:SetMaxLetters( 524288 )

	if mode == "export" then
		local str
		if plates then str = npExportString() else str = muiProfileExportString() end
		eb:SetText( str or "" )
		f:SetStatusText( str and string.format( "%d chars", #str ) or "export failed" )
	else
		local owner, active = settings, profileActive()
		local apply = AceGUI:Create( "Button" )
		apply:SetText( L.UNI_NEXT ); apply:SetFullWidth( true )
		apply:SetCallback( "OnClick", function()
			local input = eb:GetText() or ""
			if plates then
				if settings ~= owner or active ~= profileActive() then f:SetStatusText( L.UNI_CHANGED ); return end
				local success, count = npImportString( input )
				if not success then f:SetStatusText( L.NP_BAD_IMPORT ); return end
				f:SetStatusText( count == 0 and L.UNI_NO_CHANGES or string.format( L.NP_APPLIED, count ) )
				return
			end
			if input:find( "^%s*{" ) then
				local plan, err = muiUniversePreview( input )
				if not plan then f:SetStatusText( L[ err ] ); return end
				universeWindow( AceGUI, f, plan )
				return
			end
			local ok, err = muiProfileImportString( input )
			f:SetStatusText( ok and "OK" or (err == "newer addon" and L.UNI_NEW_MUI or L.UNI_BAD_MUI) )
		end )
		f:AddChild( apply )
	end

	f:DoLayout()
end

function muiProfileShareExport() shareWindow( "export" ) end
function muiProfileShareImport() shareWindow( "import" ) end

function npShareWindow( mode ) shareWindow( mode, true ) end

local function platesUpdated()
	saveSettings()
	applyNameplatesSettings()
	if muiTest then muiTestRefresh() end
	local dialog = E.Libs.ACD
	if dialog and dialog.OpenFrames.ModernUI then dialog:Open( "ModernUI" ) end
end

local presets = {
	MINIMAL = { npTexture="flat", npBorder=0, npNameFont=13, npHpFont=11, npNameAlign="center", npArrows="off" },
	CLASSIC = { npTexture="shine", npBorder=1, npNameFont=16, npHpFont=12, npNameAlign="left", npArrows="top" },
	CONTRAST = { npTexture="stripes", npBorder=2, npNameFont=18, npHpFont=14, npNameAlign="center", npArrows="both" },
	TANK = { npThreat=true, npThreatTank=true, npThreatMode="border", npThreatRoles=true,
		npThreatScale=1.15, npShowCast=true, npCastName=true, npCastTimer=true, npPrioritizeCast=true },
	HEAL = { npFriendlyPlayerEnabled=true, npFriendlyPlayerNameOnly=true, npInjured=true,
		npGroupOnly=true, npShowDebuffs=true, npFriendlyPlayerAuras=true, npAbsorb=true, npAuraMagic=true, npAuraNames=true, npAuraTimers=true },
	PVP = { npShowDebuffs=true, npWarFlag=true, npClassBadge=true, npTeam=true, npAuraControl=true, npAuraSlows=true,
		npAuraTimers=true, npArrows="sides", npHoverBright=true },
	WORLD_MODE = { npObjective=true, npQuestCount=true, npQuestCurrent=true, npQuestPriority=true,
		npQuestColor=true, npHideCritters=true, npFadeDistance=true },
}

function npExportString()
	local data = { format="MUI-NP-1", values={} }
	for k, row in pairs( npProfileFields() ) do
		local src = row.kind == "color" and settings.colors or settings
		data.values[k] = src[row.key]
	end
	return LibStub( "AceSerializer-3.0" ):Serialize( data )
end

local function validField( row, v )
	if row.kind == "toggle" then return type(v) == "boolean" end
	if row.kind == "input" then return type(v) == "string" and #v <= 16384 end
	if row.kind == "stepper" then
		local max = row.key == "npDimAlpha" and 1 or row.max
		local min = row.key == "npDimAlpha" and row.min/100 or row.min
		return type(v) == "number" and v >= min and v <= max and (row.step < 1 or row.key == "npDimAlpha" or v%1 == 0)
	end
	if row.kind == "dropdown" then
		for _, option in ipairs( row.options ) do if option.value == v then return true end end
	end
	if row.kind == "color" and type(v) == "table" then
		for channel in pairs( v ) do
			if channel ~= "r" and channel ~= "g" and channel ~= "b" and channel ~= "a" then return false end
		end
		for _, channel in ipairs( { "r", "g", "b", "a" } ) do
			local f = v[channel]
			if type(f) ~= "number" or not (f >= 0 and f <= 1) then return false end
		end
		return true
	end
	return false
end

-- One undo record per active session. Profile replacement can also update
-- the same AceDB table in place, so the profile lifecycle clears this too.
local lastPatch
function npClearUndo() lastPatch = nil end

local function sameValue( a, b )
	if a == b then return true end
	-- The only structured fields in a nameplate export are RGBA values.
	return type( a ) == "table" and type( b ) == "table"
		and a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a
end

local function applyPatch( values )
	local fields = npProfileFields()
	local changes = {}
	for key, value in pairs( values ) do
		local row = fields[ key ]
		if not row or not validField( row, value ) then return false end
		local color = row.kind == "color"
		local target = color and settings.colors or settings
		if not sameValue( target[ row.key ], value ) then
			changes[ #changes+1 ] = { key=row.key, color=color, before=deepCopy( target[ row.key ] ), after=value }
		end
	end
	if #changes == 0 then return true, 0 end
	-- Keep the applied values independent of settings. The colour picker
	-- edits the live table in place.
	for _, entry in ipairs( changes ) do
		local target = entry.color and settings.colors or settings
		target[ entry.key ] = deepCopy( entry.after )
	end
	lastPatch = { owner=settings, active=profileActive(), changes=changes }
	platesUpdated()
	return true, #changes
end

local function undoPatch()
	local patch = lastPatch
	npClearUndo()
	if not patch or patch.owner ~= settings or patch.active ~= profileActive() then
		chatSay( "notice", L.NP_UNDO_EMPTY )
		return false, 0, 0
	end
	local restored = 0
	for _, entry in ipairs( patch.changes ) do
		local target = entry.color and settings.colors or settings
		if sameValue( target[ entry.key ], entry.after ) then
			target[ entry.key ] = entry.before
			restored = restored+1
		end
	end
	if restored > 0 then platesUpdated() end
	local skipped = #patch.changes-restored
	chatSay( "notice", string.format( L.NP_UNDONE, restored, skipped ) )
	return restored > 0, restored, skipped
end

local function applyAction( values )
	local success, count = applyPatch( values )
	if success then
		chatSay( "notice", count == 0 and L.UNI_NO_CHANGES or string.format( L.NP_APPLIED, count ) )
	end
	return success, count
end

function npCopyType( source )
	local prefixes = { "npEnemyNpc", "npNeutralNpc", "npFriendlyNpc", "npEnemyPlayer", "npFriendlyPlayer" }
	local patch, found = {}, false
	for _, prefix in ipairs( prefixes ) do
		if prefix == source then found = true end
	end
	if not found then return false end
	for _, prefix in ipairs( prefixes ) do
		for _, field in ipairs( { "Width", "BarHeight", "HealthText", "Auras" } ) do
			patch[ prefix..field ] = settings[ source..field ]
		end
	end
	return applyAction( patch )
end

function npAction( key )
	if key == "EXPORT" or key == "IMPORT" then npShareWindow( key:lower() ); return end
	if key == "UNDO" then return undoPatch() end
	if not presets[ key ] then return false end
	return applyAction( presets[ key ] )
end

function npImportString( text )
	if type( text ) ~= "string" or #text > 524288 then return false end
	-- AceSerializer normally accepts a stream of values. A plate export is
	-- exactly one table, including its terminator. Permit paste whitespace.
	-- Nil tokens are never part of a plate table and could otherwise hide
	-- a second nil result or silently drop a key during deserialization.
	text = text:gsub( "[%c ]", "" )
	if text:sub( 1, 4 ) ~= "^1^T" or text:find( "^^", 1, true ) ~= #text-1
			or text:find( "^Z", 1, true ) then return false end
	local ok, data, extra = LibStub( "AceSerializer-3.0" ):Deserialize( text )
	if not ok or extra ~= nil or type(data) ~= "table" or data.format ~= "MUI-NP-1"
			or type(data.values) ~= "table" or not next(data.values) then return false end
	for key in pairs( data ) do
		if key ~= "format" and key ~= "values" then return false end
	end
	return applyPatch( data.values )
end
