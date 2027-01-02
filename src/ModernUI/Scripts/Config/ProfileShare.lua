-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Formatting = E.Formatting
local Group = E.Group
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: ProfileShare — Distributor-lite. Share profiles
-- as AceSerializer strings through a copy-paste window (AceGUI
-- MultiLineEditBox). No network half: AceComm is a stub on Allods, so the
-- string travels through chat/Discord/notepad instead.
--
-- Import is gated by the only-up version rule: a string written by a NEWER
-- addon is refused (downgrading would corrupt one-shot migrations), an older
-- one is run through migrateSettings + stamped to CURRENT.
--------------------------------------------------------------------------------

function Config.MuiProfileExportString()
	if type( Config.profile ) ~= "table" then return nil end
	local Ser = LibStub and LibStub( "AceSerializer-3.0", true )
	if not Ser then return nil end
	local t = Config:ExportProfile( Config.profile )
	t.version = t.version or Config.CURRENT_SETTINGS_VERSION
	return Ser:Serialize( t )
end

local function readProfile( str )
	if type( str ) ~= "string" or str == "" then return false, "empty" end
	local Ser = LibStub and LibStub( "AceSerializer-3.0", true )
	if not Ser then return false, "no serializer" end
	local ok, t, extra = Ser:Deserialize( str )
	if not ok then return false, "decode" end
	-- A scoped export must never be migrated as a complete profile. That
	-- would replace the user's unrelated settings with the defaults.
	if extra ~= nil or type( t ) ~= "table" or t.format ~= nil then return false, "bad string" end
	local v = t.version == nil and 1 or tonumber( t.version )
	if not v or v < 1 or v % 1 ~= 0 then return false, "bad string" end
	if v > Config.CURRENT_SETTINGS_VERSION then return false, "newer addon" end
	if not Config:IsProfileSource( t, v ) then return false, "bad string" end
	t.version = v
	if v < Config.CURRENT_SETTINGS_VERSION then
		if t.colors ~= nil and type( t.colors ) ~= "table" then return false, "bad string" end
		Config.MigrateSettings( t )
	end
	if not Config:ValidateProfile( t ) then return false, "bad string" end
	t.version = Config.CURRENT_SETTINGS_VERSION
	t.buildProfiles = nil
	return t
end

-- Programmatic callers explicitly restore the active profile in place.
function Config.MuiProfileImportString( str )
	local data, err = readProfile( str )
	if not data then return false, err end
	Config.ReplaceActiveProfile( data )
	return true
end

local activeShare

function Config.IsProfileShareOpen()
	return activeShare ~= nil
end

local function refreshProfilesOnClose( gui, f )
	f:SetCallback( "OnClose", function()
		activeShare = nil
		gui:Release( f )
		local dialog = E.Libs.ACD
		if dialog and dialog.OpenFrames.ModernUI then
			dialog:SelectGroup( "ModernUI", "profiles" )
			dialog:Open( "ModernUI" )
		end
	end )
end

local function confirmProfile( gui, f, data, unchanged )
	-- A profile name is a persistent settings key. Keep it portable
	-- across both UTF-8 and Windows-1251 packages, like "Default".
	local base = "Imported"
	local name, index = base, 1
	while not Config.ProfileSlotEmpty( name ) do
		index = index + 1
		name = base .. " " .. index
	end
	local createLabel = string.format( L.PROF_CREATE, name )
	local replaceLabel = string.format( L.PROF_REPLACE, Config.ProfileActive() )
	f:ReleaseChildren()
	f:SetHeight( 225 )
	f:SetStatusText( "" )
	local replace = gui:Create( "CheckBox" )
	replace:SetFullWidth( true )
	f:AddChild( replace )
	replace:SetLabel( replaceLabel )
	replace:SetValue( false )
	Widgets.AceAddText( f, L.PROF_REPLACE_WARNING, 500 )
	local apply = Widgets.AceAddButton( f, createLabel, 1, function()
		if not unchanged() then f:SetStatusText( L.UNI_CHANGED ); return end
		if replace:GetValue() then
			Config.ReplaceActiveProfile( data )
		elseif not Config.CreateImportedProfile( name, data ) then
			f:SetStatusText( L.PROF_TAKEN )
			return
		end
		f:ReleaseChildren()
		refreshProfilesOnClose( gui, f )
		f:SetHeight( 136 )
		Widgets.AceAddText( f, string.format( L.PROF_APPLIED, Config.ProfileActive() ), 500 )
		f:SetStatusText( "OK" )
		f:DoLayout()
	end )
	replace:SetCallback( "OnValueChanged", function( _, _, value )
		apply:SetText( value and replaceLabel or createLabel )
	end )
	f:DoLayout()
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
	if #plan.manual > 0 then Widgets.AceAddText( f, string.format( L.UNI_MANUAL, table.concat( plan.manual, ", " ) ), 500 ) end
	Widgets.AceAddText( f, L.UNI_SKIPPED, 500 )
	Widgets.AceAddText( f, L.UNI_BACKUP_HINT, 500 )
	local apply = Widgets.AceAddButton( f, L.UNI_APPLY, 1, function()
		local ok, result = Config.MuiUniverseApply( plan )
		if not ok then f:SetStatusText( L[ result ] ); return end
		f:ReleaseChildren()
		-- Rebuild the profile dropdowns once the result is dismissed so the
		-- new backup can be copied without first closing the settings window.
		refreshProfilesOnClose( gui, f )
		f:SetHeight( 152 )
		Widgets.AceAddText( f, string.format( L.UNI_DONE, result ), 500 )
		Widgets.AceAddText( f, L.UNI_RESTORE, 500 )
		f:DoLayout()
	end )
	update = function()
		local merged, changes = Config.MuiUniverseChanges( plan )
		local pWidth, pHeight = Group.GroupFrameCoreSize( "party", merged )
		local rWidth, rHeight = Group.GroupFrameCoreSize( "raid", merged )
		core:SetText( string.format( L.UNI_CORE, pWidth, pHeight, rWidth, rHeight ) )
		local pw, ph = Group.GroupFrameSize( "party", merged )
		local rw, rh = Group.GroupFrameSize( "raid", merged )
		size:SetText( string.format( L.UNI_SIZE, pw, ph, rw, rh ) )
		local stats = string.format( L.UNI_COUNTS, changes )
		if plan.adjusted > 0 then stats = stats .. string.format( L.UNI_ADJUSTED, plan.adjusted ) end
		local skipped = plan.skipped + #plan.manual
		if skipped > 0 then stats = stats .. string.format( L.UNI_OMITTED, skipped ) end
		counts:SetText( stats )
		local extra = merged.groupFrameDetails and not Config.profile.groupFrameDetails
		detail:SetText( extra and L.UNI_DETAILS or L.UNI_KEEP )
		if apply then apply:SetDisabled( changes == 0 ) end
		f:SetStatusText( changes == 0 and L.UNI_NO_CHANGES or "" )
	end
	update()
	f:DoLayout()
end

-- AceSerializer escapes literal whitespace. Ignore line breaks inserted by
-- the clipboard, but leave Universe strings (which contain spaces) intact.
local function compact( text )
	return (text:gsub( "^\239\187\191", "" ):gsub( "[%c ]", "" ))
end

-- Break only between tokens, never inside a multibyte character.
local function displayText( text )
	local lines, first = {}, 1
	while #text - first > 160 do
		local at = text:find( "^", first + 120, true )
		if not at or at >= #text - 2 then break end
		lines[ #lines + 1 ] = text:sub( first, at - 1 )
		first = at
	end
	lines[ #lines + 1 ] = text:sub( first )
	return table.concat( lines, "\n" )
end

-- Leave room for line breaks and the part header under the client edit limit.
local function pages( str )
	local parts, start = {}, 1
	while start <= #str do
		local last = math.min( #str, start + 5999 )
		while last < #str and str:byte( last + 1 ) >= 128 and str:byte( last + 1 ) < 192 do
			last = last - 1
		end
		parts[#parts+1] = str:sub( start, last )
		start = last + 1
	end
	return parts
end

local function fingerprint( str )
	local sum = 0
	for i = 1, #str do sum = (sum * 31 + str:byte(i)) % 2147483647 end
	return tostring( sum )
end

-- Shared copy-paste window for native profiles and Universe exports.
local function shareWindow( mode, plates )
	local AceGUI = LibStub and LibStub( "AceGUI-Allods", true )
	local be = AceGUI and AceGUI.AllodsBackend
	if not (AceGUI and be) then
		if Formatting.ChatSay then Formatting.ChatSay( "notice", L.MSG_PS_NO_HOST ) end
		return
	end
	if activeShare then
		activeShare:SetTopLevel()
		return
	end
	local f = AceGUI:Create( "Frame" )
	activeShare = f
	f:SetTitle( mode == "export" and (L.CFG_PROF_EXPORT or "Export profile")
		or (L.CFG_PROF_IMPORT or "Import profile") )
	if plates then f:SetTitle( mode == "export" and L.NP_EXPORT or L.NP_IMPORT ) end
	f:SetStatusText( "" )
	local sw, sh = Widgets.AceScreenSize()
	local width, height = math.min( 760, sw - 24 ), math.min( 560, sh - 24 )
	f:SetWidth( width ); f:SetHeight( height ); f:SetLayout( "List" )
	f.LayoutAutoHeight = false
	f:SetCallback( "OnClose", function() activeShare = nil; AceGUI:Release( f ) end )
	-- Materialize the frame BEFORE adding children: AddChild materializes a
	-- child immediately, and an unmaterialized parent yields a blank widget
	-- (this was the empty export window).
	be:Open( f )
	if f.SetTopLevel then f:SetTopLevel() end  -- float above the /mui dialog scroll
	f:SetPosition( math.floor( (sw - width) / 2 ), math.floor( (sh - height) / 2 ) )
	if not plates and mode == "import" then Widgets.AceAddText( f, L.UNI_HINT, 500 ) end

	local eb = AceGUI:Create( "MultiLineEditBox" )
	eb:SetLabel( "" ); eb:SetFullWidth( true )
	eb:SetHeight( math.max( 100, height - (mode == "export" and 135 or 190) ) )
	f:AddChild( eb )
	eb:DisableButton( true )
	eb:SetMaxLetters( 524288 )

	if mode == "export" then
		local str
		if plates then str = Config.NpExportString() else str = Config.MuiProfileExportString() end
		str = str or ""
		local parts, page, expected = pages( str ), 1, ""
		local tag = fingerprint( str )
		local function checkExport()
			local intact = expected and compact( eb:GetText() or "" ) == expected
			f:SetStatusText( intact and string.format( L.PROF_COPY, #expected ) or L.PROF_DAMAGED )
		end
		local function display( index )
			page = index
			expected = parts[page] or ""
			if #parts > 1 then
				expected = "MUI:" .. tag .. ":" .. page .. "/" .. #parts .. ":" .. expected
			end
			eb:SetText( displayText( expected ) )
			checkExport()
		end
		eb:SetCallback( "OnTextChanged", checkExport )
		if #parts > 1 then
			Widgets.AceAddButton( f, L.PROF_PREV, 1, function() display( math.max(1, page-1) ) end )
			Widgets.AceAddButton( f, L.PROF_NEXT, 1, function() display( math.min(#parts, page+1) ) end )
		end
		display( 1 )
	else
		local owner, active = Config.profile, Config.ProfileActive()
		local character = Config.muiData.keys.char
		local function unchanged()
			return Config.muiData and Config.muiData.keys.char == character
				and Config.profile == owner and active == Config.ProfileActive()
		end
		local pending, tag, partCount, received = "", nil, nil, 0
		eb:SetCallback( "OnTextChanged", function( _, _, text )
			f:SetStatusText( string.format( L.PROF_BYTES, #pending + #compact( text or "" ) ) )
		end )
		local function append( chunk )
			pending = pending .. chunk
			eb:SetText( "" )
			f:SetStatusText( string.format( L.PROF_MORE, #pending ) )
		end
		Widgets.AceAddButton( f, L.PROF_APPEND, 1, function()
			local chunk = compact( eb:GetText() or "" )
			if tag or chunk == "" or chunk:find("^MUI:") or #pending + #chunk > 524288
				or (pending == "" and chunk:sub(1,4) ~= "^1^T") then
				f:SetStatusText( L.PROF_INCOMPLETE )
				return
			end
			append( chunk )
		end )
		local apply = AceGUI:Create( "Button" )
		apply:SetText( L.UNI_NEXT ); apply:SetFullWidth( true )
		apply:SetCallback( "OnClick", function()
			if not unchanged() then f:SetStatusText( L.UNI_CHANGED ); return end
			local input = eb:GetText() or ""
			if pending == "" and not plates and input:find( "^%s*{" ) then
				local plan, err = Config.MuiUniversePreview( input )
				if not plan then f:SetStatusText( L[ err ] ); return end
				universeWindow( AceGUI, f, plan )
				return
			end
			input = compact( input )
			local key, index, total, body = input:match( "^MUI:(%d+):(%d+)/(%d+):(.+)$" )
			if key or tag then
				index, total = tonumber(index), tonumber(total)
				if not key or index ~= received+1 or total < index or total > 100 or #body > 6000
					or (tag and (tag ~= key or partCount ~= total)) or (not tag and pending ~= "") then
					f:SetStatusText( L.PROF_ORDER )
					return
				end
				if index < total then
					tag, received, partCount = key, received+1, total
					append( body )
					return
				end
				input = pending .. body
				if fingerprint( input ) ~= key then f:SetStatusText( L.PROF_ORDER ); return end
			else
				input = pending .. input
			end
			if input:sub( 1, 4 ) ~= "^1^T" or input:sub( -2 ) ~= "^^" then
				f:SetStatusText( L.PROF_INCOMPLETE )
				return
			end
			if plates then
				local success, count = Config.NpImportString( input )
				if not success then f:SetStatusText( L.NP_BAD_IMPORT ); return end
				f:SetStatusText( count == 0 and L.UNI_NO_CHANGES or string.format( L.NP_APPLIED, count ) )
				return
			end
			local data, err = readProfile( input )
			if data then confirmProfile( AceGUI, f, data, unchanged ); return end
			f:SetStatusText( err == "decode" and L.PROF_DECODE
				or err == "newer addon" and L.UNI_NEW_MUI or L.UNI_BAD_MUI )
		end )
		f:AddChild( apply )
	end

	f:DoLayout()
end

function Config.CloseProfileShare()
	if activeShare then activeShare:Fire( "OnClose" ) end
end

function Config.MuiProfileShareExport() shareWindow( "export" ) end
function Config.MuiProfileShareImport() shareWindow( "import" ) end

function Config.NpShareWindow( mode ) shareWindow( mode, true ) end

local function platesUpdated()
	Config.SaveSettings()
	E.Nameplates.ApplyNameplatesSettings()
	if E.TestMode.active then E.TestMode.MuiTestRefresh() end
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

function Config.NpExportString()
	local data = { format="MUI-NP-1", values={} }
	for k, row in pairs( Config.NpProfileFields() ) do
		local src = row.kind == "color" and Config.profile.colors or Config.profile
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
function Config.NpClearUndo() lastPatch = nil end

local function sameValue( a, b )
	if a == b then return true end
	-- The only structured fields in a nameplate export are RGBA values.
	return type( a ) == "table" and type( b ) == "table"
		and a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a
end

local function applyPatch( values )
	local fields = Config.NpProfileFields()
	local changes = {}
	for key, value in pairs( values ) do
		local row = fields[ key ]
		if not row or not validField( row, value ) then return false end
		local color = row.kind == "color"
		local target = color and Config.profile.colors or Config.profile
		if not sameValue( target[ row.key ], value ) then
			changes[ #changes+1 ] = { key=row.key, color=color, before=Formatting.DeepCopy( target[ row.key ] ), after=value }
		end
	end
	if #changes == 0 then return true, 0 end
	-- Keep the applied values independent of settings. The colour picker
	-- edits the live table in place.
	for _, entry in ipairs( changes ) do
		local target = entry.color and Config.profile.colors or Config.profile
		target[ entry.key ] = Formatting.DeepCopy( entry.after )
	end
	lastPatch = { owner=Config.profile, active=Config.ProfileActive(), changes=changes }
	platesUpdated()
	return true, #changes
end

local function undoPatch()
	local patch = lastPatch
	Config.NpClearUndo()
	if not patch or patch.owner ~= Config.profile or patch.active ~= Config.ProfileActive() then
		Formatting.ChatSay( "notice", L.NP_UNDO_EMPTY )
		return false, 0, 0
	end
	local restored = 0
	for _, entry in ipairs( patch.changes ) do
		local target = entry.color and Config.profile.colors or Config.profile
		if sameValue( target[ entry.key ], entry.after ) then
			target[ entry.key ] = entry.before
			restored = restored+1
		end
	end
	if restored > 0 then platesUpdated() end
	local skipped = #patch.changes-restored
	Formatting.ChatSay( "notice", string.format( L.NP_UNDONE, restored, skipped ) )
	return restored > 0, restored, skipped
end

local function applyAction( values )
	local success, count = applyPatch( values )
	if success then
		Formatting.ChatSay( "notice", count == 0 and L.UNI_NO_CHANGES or string.format( L.NP_APPLIED, count ) )
	end
	return success, count
end

function Config.NpCopyType( source )
	local prefixes = E.Nameplates.prefixes
	local patch, found = {}, false
	for _, prefix in ipairs( prefixes ) do
		if prefix == source then found = true end
	end
	if not found then return false end
	for _, prefix in ipairs( prefixes ) do
		for _, field in ipairs( { "Width", "BarHeight", "HealthText", "Auras", "CustomSize", "NameSize", "NameTint", "Uppercase",
			"NameBackdrop", "NameBackdropWidth", "CenterLongNames" } ) do
			patch[ prefix..field ] = Config.profile[ source..field ]
		end
	end
	return applyAction( patch )
end

function Config.NpAction( key )
	if key == "EXPORT" or key == "IMPORT" then Config.NpShareWindow( key:lower() ); return end
	if key == "UNDO" then return undoPatch() end
	if not presets[ key ] then return false end
	return applyAction( presets[ key ] )
end

function Config.NpImportString( text )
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
