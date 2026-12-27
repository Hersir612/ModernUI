-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates
local TestMode = E.TestMode
local Widgets = E.Widgets

local samples = {}


local function sampleAuras( h, utype, now )
	local entries = {}
	local control = h.sampleMode == "control"
	if (not h.nameOnlyOn or Config.profile.npAuraNames) and Config.profile.npShowDebuffs and NP.NpT( utype, "Auras" ) then
		local count = math.min( NP.NP_DEBUFF_MAX, Config.profile.npMaxDebuffs )
		for k = 1, count * (Config.profile.npAuraBuffs and 2 or 1) do
			local tex = TestMode.MuiTestIcon( k )
			if tex then
				entries[#entries+1] = { tex=tex, stack=k, positive=k>count,
					control=control and k==1, ends=now + k*3000 }
			end
		end
	end
	NP.ops.setDebuffs( h, entries )
	if control and #entries == 0 then
		NP.view.label( h, "SampleCC", L.NP_OPT_CONTROL, 2, h.nameY, h.pad-8, 12, "right", "ColorWarmYellow" )
	end
	if #entries > 0 and (Config.profile.npAuraTimers or Config.profile.npAuraExpire > 0) then
		h.sampleAuraEnd = now+3000
	end
end

local function sampleLayout( h, utype, mode, target, boss, now )
	NP.ops.castShow( h, false )
	NP.view.clear( h )
	h.castEnd, h.sampleAuraEnd, h.debuffEntries = nil, nil, nil
	h.sampleMode = mode
	local s = Config.profile
	local nameOnly = NP.NpT( utype, "NameOnly" ) and not (target and s.npTargetFullPlate)
	h.sampleCast = mode == "casting" and not nameOnly and s.npShowCast and (target or not s.npCastTargetOnly)
	local scale = h.sampleCast and s.npCastScale or mode == "aggro" and s.npThreatScale or 1
	local w, bh = NP.NpGeomFor( utype, target, boss, scale )
	h.unitType = utype
	NP.ops.setLayout( h, NP.NpHpTextOn( utype ), false, nameOnly, w, bh )
	NP.ops.setNameOnly( h, nameOnly )
	NP.ops.setMark( h, mode == "hover" and "hover" or target and "target" or nil )
	local name = L[ "CFG_NP_T_" .. utype ] .. (s.npShowLevel and " 115" or "")
	local css = NP.NameTint(utype)
	if not css and s.npClassColors then
		if utype == "ENEMY_PLAYER" then css = E.Units.CLASS_CSS.MAGE end
		if utype == "FRIENDLY_PLAYER" then css = E.Units.CLASS_CSS.PRIEST end
	end
	css = css or (s.npLevelDiffColor and "ColorYellow" or "ColorWhite")
	if mode == "aggro" then
		if nameOnly or s.npThreatMode == "name" then css = "ColorRed"
		elseif s.npThreatMode == "border" then
			NP.view.outline( h, "Aggro", s.colors.npThreatBad, h.pad+1, h.barY, w-2, bh, 2 )
		end
	end
	NP.NpSetName( h, name, css )
	h.nameW:Show( s.npShowName or nameOnly )
	sampleAuras( h, utype, now )
	local class = utype == "ENEMY_PLAYER" and "MAGE" or utype == "FRIENDLY_PLAYER" and "PRIEST"
	if class and s.npClassBadge then
		NP.rules.showBadge( h, E.Group.MuiClassMark( class ), s.classColors[ class ] )
	elseif boss and s.npQualityBadge then
		NP.rules.showBadge( h, "B", s.colors.npQuestTint )
	end
	if s.npDistance then NP.view.label( h, "Range", "12 m", 2, h.nameY, 65, 12, "right" ) end
	NP.rules.showResource( h, target )
	if h.sampleCast then NP.ops.castShow( h, true ) end
	NP.ops.setShown( h, true )
	return NP.NpBoxHeight( bh, nameOnly, false, h )
end

local function sampleColor( utype, pct, mode )
	local c = Config.profile.colors
	if mode == "aggro" and Config.profile.npThreatMode == "fill" then return c.npThreatBad end
	local bucket = NP.NpHpBucket( pct )
	if bucket == "crit" then return c.npHealthCrit end
	if bucket == "low" then return c.npHealthLow end
	if Config.profile.npClassColors then
		if utype == "ENEMY_PLAYER" then return Config.profile.classColors.MAGE end
		if utype == "FRIENDLY_PLAYER" then return Config.profile.classColors.PRIEST end
	end
	if utype == "NEUTRAL_NPC" then return c.npNeutral end
	if utype == "FRIENDLY_NPC" or utype == "FRIENDLY_PLAYER" then return c.npFriendly end
	return c.npEnemy
end

local function samplePaint( h, utype, pct, now, phase )
	if h.sampleAuraEnd and now >= h.sampleAuraEnd then sampleAuras( h, utype, now ) end
	if h.nameOnlyOn then return end
	NP.ops.setFillColor( h, sampleColor( utype, pct, h.sampleMode ) )
	NP.ops.setHp( h, pct )
	NP.ops.setHpText( h, NP.NpHpString( NP.NpT( utype, "HealthText" ), pct, pct*100 ) )
	NP.view.health( h, pct, { additionalPercents=16, isInvulnerable=utype=="NEUTRAL_NPC" } )
	if h.sampleCast and (not h.castEnd or now >= h.castEnd) then
		local ms = phase and 3000 + phase*400 or 4000
		local left = phase and ms or 1600
		-- The editor is a still frame, not an interrupted spell. Preserve
		-- the selected cast colour without starting a resize animation.
		NP.ops.castSync( h, phase and 0 or 0.6, phase and ms or 0, false )
		local mob = utype ~= "FRIENDLY_PLAYER" and utype ~= "ENEMY_PLAYER"
		NP.view.cast( h, { name=userMods.ToWString( L.TEST_EFFECTS[1] ), duration=ms,
			isChannel=utype=="NEUTRAL_NPC" }, left, now, mob and Config.profile.npCastVictim and L.TEST_NAMES[1], TestMode.MuiTestIcon( 1 ) )
		h.castEnd = now + left
	end
end

-- The two selectors and the target flag belong to this window only. Read
-- each field key at event time so a switch cannot write to the previous type.
local function editorKey( field )
	if field == "npNameFont" then
		if not NP.NpT( NP.editor.utype, "CustomSize" ) then return field end
		field = "NameSize"
	end
	return NP.prefixByType[NP.editor.utype] .. field
end

-- Explain why the live profile can hide what the example is illustrating.
local function hiddenSetting( e )
	local s, nameOnly = Config.profile, e.plate.nameOnlyOn
	if e.mode == "casting" then
		if not s.npShowCast then return L.CFG_NP_CAST end
		if nameOnly then return L.CFG_NP_T_NAMEONLY end
		if not e.target and s.npCastTargetOnly then return L.NP_CASTTARGETONLY end
	elseif e.mode == "control" then
		if not s.npShowDebuffs then return L.CFG_NP_DEBUFFS end
		if not NP.NpT( e.utype, "Auras" ) then return L.NP_AURAS end
		if nameOnly and not s.npAuraNames then return L.NP_AURANAMES end
		if not s.npAuraControl then return L.NP_AURACONTROL end
	elseif e.mode == "aggro" then
		if nameOnly then return L.CFG_NP_T_NAMEONLY end
		if not s.npThreat then return L.CFG_NP_THREAT end
		if s.npThreatMode == "name" and not s.npShowName then return L.CFG_NP_NAME end
	elseif e.mode == "hover" then
		if not s.npHoverHighlight then return L.CFG_NP_HOVER end
		if nameOnly and not s.npNameTarget then return L.NP_NAMETARGET end
		if not s.npHoverWash and (nameOnly or not s.npHoverRim) then return L.NP_HOVERWASH end
	end
end

local function positionSamples()
	if not next( samples ) then return end
	local _, screenH = Widgets.AceScreenSize()
	local y, margin = NP.editor and NP.editor.frame:GetHeight()+57 or 90, 6
	for i=1, #NP.types do
		local h = samples[i]
		if h and h.sampleHeight then
			if y > 90 and y + h.sampleHeight > screenH-12 then
				y, margin = 90, margin + NP.NpBoxWidth( NP.NP_W_MAX )+12
			end
			h.w:SetPlacementPlain( { alignX=WIDGET_ALIGN_HIGH, highPosX=margin, posY=y } )
			y = y + h.sampleHeight + 12
		end
	end
end

function NP.RefreshEditor()
	if not NP.editor then return end
	local e, now = NP.editor, common.GetAbsTimeMs()
	e.refreshing = true
	for field, control in pairs( e.controls ) do
		local key = editorKey( field )
		if field == "npNameFont" and key ~= e.fontKey then
			e.fontKey = key
			control:SetLabel( key == field and L.NP_PREVIEW_FONT or L.NP_PREVIEW_TYPE_FONT )
		end
		local value = Config.profile[key]
		if control:GetValue() ~= value then control:SetValue( value ) end
	end
	e.refreshing = nil
	local h = e.plate
	if not h or not h.w then return end
	local height = sampleLayout( h, e.utype, e.mode, e.target, false, now )
	samplePaint( h, e.utype, 68, now )
	NP.view.forget( h )
	local hint = hiddenSetting( e )
	local status = hint and string.format( L.NP_PREVIEW_HIDDEN, hint ) or ""
	if not NP.NpT( e.utype, "Enabled" ) then
		status = L.NP_PREVIEW_DISABLED .. (hint and " · " .. hint or "")
	end
	e.frame:SetStatusText( status )
	-- This group participates in the same Flow as the controls. Its size
	-- reserves space for the actual number of rows and the frame footer.
	local _, screenH = Widgets.AceScreenSize()
	local controls = e.frame:GetHeight()-e.area:GetHeight()
	local areaHeight = math.min( height+24, math.max( 100, screenH-controls-60 ) )
	if e.area:GetHeight() ~= areaHeight then
		e.area:SetHeight( areaHeight )
		e.frame:DoLayout()
		positionSamples()
	end
	-- At extreme aura counts keep the health and cast bars in view.
	h.w:SetPlacementPlain( { alignX=WIDGET_ALIGN_LOW, posX=math.floor( (e.area:GetWidth()-NP.NpBoxWidth( h.fullW ))/2 ),
		posY=areaHeight-height-12, highPosX=0 } )
end

-- ACD keeps only the active page in children. Let its own getter read the
-- value, since the main dialog may be showing a different unit type. Never
-- reopen it while dragging a slider or retain controls across page changes.
local function reloadVisibleOption( w, kind, label )
	if w.type == kind and w._label == label and w._acdReload then
		w._acdReload()
		return true
	end
	if w.children then
		for _, child in ipairs( w.children ) do
			if reloadVisibleOption( child, kind, label ) then return true end
		end
	end
end

local function editorField( gui, e, field, row )
	local kind = row.options and "Dropdown" or row.kind == "toggle" and "CheckBox" or "Slider"
	local w = gui:Create( kind )
	w:SetRelativeWidth( 0.5 )
	w:SetLabel( field == "npNameFont" and L.NP_PREVIEW_FONT or field == "mode" and L.NP_PREVIEW_MODE or L[row.label] )
	if row.options then
		local choices, order = {}, {}
		for _, opt in ipairs( row.options ) do
			choices[opt.value] = L[opt.label]
			order[#order+1] = opt.value
		end
		w:SetList( choices, order )
	elseif kind == "Slider" then
		w:SetSliderValues( row.min, row.max, row.step )
	end
	local temporary = field == "utype" or field == "mode" or field == "target"
	if temporary then w:SetValue( e[field] )
	else
		w:SetValue( Config.profile[editorKey( field )] )
		e.controls[field] = w
	end
	w:SetCallback( "OnValueChanged", function( _, _, value )
		if NP.editor ~= e or e.refreshing or value == nil then return end
		if temporary then
			e[field] = value
			NP.RefreshEditor()
			return
		end
		local key = editorKey( field )
		if value == Config.profile[key] then return end
		Config.profile[key] = value
		Config.SaveSettings()
		NP.ApplyNameplatesSettings()
		local dialog = E.Libs.ACD
		local menu = dialog and dialog.OpenFrames.ModernUI
		if menu and dialog:NavStatus( "ModernUI", "" ).selected == "nameplates" then
			reloadVisibleOption( menu, kind, L[row.label] )
		end
		if TestMode.active then TestMode.MuiTestRefresh() end
	end )
	e.frame:AddChild( w )
end

function NP.NpPreviewEditor()
	local gui, backend = Widgets.AceToolkit()
	if not gui or not backend or not NP.npPlateDesc or not NP.ops then return end
	if NP.editor then NP.editor.frame:SetTopLevel(); NP.RefreshEditor(); return NP.editor.frame end
	local f = gui:Create( "Frame" )
	local screenW = Widgets.AceScreenSize()
	f:SetTitle( L.NP_PREVIEW .. " · " .. L.CFG_CAT_NAMEPLATES )
	f:SetLayout( "Flow" )
	f:SetWidth( math.min( NP.NpBoxWidth( NP.NP_W_MAX )+24, screenW-20 ) )
	backend:Open( f )
	f:SetTopLevel()
	f:EnableResize( false )
	f:SetPosition( math.max( 0, screenW-f:GetWidth()-10 ), 45 )
	local e = { frame=f, controls={}, utype=NP.types[1], mode=Config.profile.npSample, target=false }
	NP.editor = e
	f:SetCallback( "OnClose", function()
		NP.editor = nil
		if e.plate then
			NP.view.releaseName( e.plate )
			NP.view.forget( e.plate )
			if e.plate.w:IsValid() then e.plate.w:DestroyWidget() end
		end
		gui:Release( f )
		positionSamples()
	end )
	local fields, types = Config.NpProfileFields(), {}
	for _, utype in ipairs( NP.types ) do types[#types+1] = { value=utype, label="CFG_NP_T_"..utype } end
	editorField( gui, e, "utype", { label="CFG_TAB_NP_TYPES", options=types } )
	editorField( gui, e, "mode", fields.npSample )
	for _, field in ipairs( { "Width", "BarHeight", "npNameFont", "HealthText", "Enabled", "NameOnly", "Auras" } ) do
		editorField( gui, e, field, fields[editorKey( field )] )
	end
	editorField( gui, e, "target", { label="CFG_TAB_NP_TARGET", kind="toggle" } )
	local area = gui:Create( "SimpleGroup" )
	area:SetFullWidth( true )
	area.LayoutAutoHeight = false
	f:AddChild( area )
	e.area = area
	e.plate = area.frame.real and NP.ops.makePlate( "Editor", area.frame.real )
	if not e.plate then f:Fire( "OnClose" ); return end
	area.frame.real:SetClipContent( true )
	NP.RefreshEditor()
	return f
end

function NP.TestNameplates( now, full )
	if not NP.npPlateDesc then return end
	local moved = false
	for i, utype in ipairs( NP.types ) do
		local h = samples[ i ] or NP.ops.makePlate( i )
		if h then
			if full or not h.sampleHeight then
				h.sampleHeight = sampleLayout( h, utype, Config.profile.npSample, i==1, i==1, now )
				moved = true
			end
			samples[ i ] = h
			samplePaint( h, utype, TestMode.MuiTestPercent( now, i ) - 12, now, i )
		end
	end
	if moved then positionSamples() end
end

function NP.TestNameplatesHide()
	for _, h in pairs( samples ) do
		NP.ops.castShow( h, false )
		NP.view.clear( h )
		NP.view.releaseName( h )
		h.sampleHeight = nil
		h.castEnd, h.sampleAuraEnd, h.debuffEntries = nil, nil, nil
		NP.ops.setShown( h, false )
	end
end

-- Interaction marker. unit.GetOvertipTexture hands back the very texture the
-- stock overtip draws for this unit (portals, special actions and whatever else
-- the creature script set), so nothing is copied out of the client. When there
-- is no texture but the object has quests (object.HasQuest, false for players
-- by contract), a glyph stands in — the engine exposes no way to tell a
-- "take it" mark from a "hand it in" one without becoming the interactor.
--
-- Event-driven plus a paint at attach: EVENT_QUEST_MARK_UPDATED covers the
-- state that actually changes, so this never joins the 1 Hz poll.
