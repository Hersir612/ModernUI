-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local ClassBar = E.ClassBar
local TestMode = E.TestMode
local _activePipVar

local function tooltipTextFor( varName )
	local key = ClassBar.TOOLTIP_TEXT_KEY[ varName ]
	return key and L and L[ key ] or nil
end

-- A global reset (interface hidden or preview started) has no owner.
function ClassBar.HideClassBarTooltip( owner )
	if owner and ClassBar.tooltipOwner ~= owner then return end
	_activePipVar = nil
	ClassBar.tooltipOwner = nil
	if ClassBar.wtClassBarTooltip and ClassBar.wtClassBarTooltip.IsValid and ClassBar.wtClassBarTooltip:IsValid() then
		ClassBar.wtClassBarTooltip:Show(false)
	end
end

-- A new hover can reuse the widget before the previous caller receives leave.
local function placeTooltip( x, y, tw, th, owner )
	local p = ClassBar.wtClassBarTooltip:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	local nx, ny = Bars.ClampTooltipOnScreen( x, y, tw, th )
	p.posX, p.highPosX = nx, nx
	p.posY, p.highPosY = ny, ny
	p.sizeX, p.sizeY = tw, th
	ClassBar.wtClassBarTooltip:SetPlacementPlain(p)
	if owner ~= ClassBar then _activePipVar = nil end
	ClassBar.tooltipOwner = owner
	ClassBar.wtClassBarTooltip:Show(true)
	return true
end

-- Allods' WidgetTextView HTML-parses the format file but treats <r/>
-- substitution as raw text — so neither "\n" nor "<br/>" inside the
-- substituted value renders as a line break. The format file
-- (ClassBarTooltip.txt) instead carries explicit <br/> between N named
-- slots L1..L8; this helper splits the wrapped locale string on "\n" and
-- pushes each piece into the matching slot.
--
-- Every line also has a value slot Vn after the label, wrapped in its own
-- class: "color" for V1 (the oldest callers set it by that name), c2..c8 for
-- the rest. The widget is shared, so every show resets all of them.
local CLASSBAR_TOOLTIP_SLOTS = 8

local function valueClassSlot( i )
	return i == 1 and "color" or ("c" .. i)
end

-- Empty the value slots from..8 and neutralise their colours.
local function clearValueSlots( widget, from )
	for i = from, CLASSBAR_TOOLTIP_SLOTS do
		widget:SetVal("V" .. i, userMods.ToWString( "" ))
		widget:SetClassVal(valueClassSlot( i ), "ColorWhite")
	end
end

local function setMultilineSlots( widget, text )
	if not widget or not text then return end
	local lines = {}
	for line in string.gmatch( text .. "\n", "([^\n]*)\n" ) do
		lines[ #lines + 1 ] = line
		if #lines >= CLASSBAR_TOOLTIP_SLOTS then break end
	end
	for i = 1, CLASSBAR_TOOLTIP_SLOTS do
		widget:SetVal("L" .. i, userMods.ToWString( lines[ i ] or "" ))
	end
	-- A plain description has no values; clear the slots so a previous
	-- tooltip's number or colour doesn't bleed into this view.
	clearValueSlots( widget, 1 )
end

-- `values` is optional: { [line] = { text, class } } puts a coloured value
-- after the text of that line (class — a Color* selector or a quality style).
function ClassBar.ShowClassBarTooltip( text, x, y, values, owner )
	if not ClassBar.wtClassBarTooltip or not ClassBar.wtClassBarTooltipText then return end
	if Bars.ShouldShowTooltip and not Bars.ShouldShowTooltip() then return end
	setMultilineSlots( ClassBar.wtClassBarTooltipText, text )
	if values then
		-- the size estimate below has to see the values too
		local lines, n = {}, 0
		for line in string.gmatch( text .. "\n", "([^\n]*)\n" ) do
			n = n + 1
			local v = values[ n ]
			if v and n <= CLASSBAR_TOOLTIP_SLOTS then
				ClassBar.wtClassBarTooltipText:SetVal("V" .. n, userMods.ToWString( v[ 1 ] ))
				ClassBar.wtClassBarTooltipText:SetClassVal(valueClassSlot( n ), v[ 2 ] or "ColorWhite")
				line = line .. v[ 1 ]
			end
			lines[ n ] = line
		end
		text = table.concat( lines, "\n" )
	end

	-- Size to content via the shared estimator (see Bars.lua). 22h + 16v
	-- padding matches the BackLayer chrome border. Min-width 200 keeps
	-- short Cyrillic lines like "Здоровье: 100%" from wrapping (the
	-- TextView has wrapText=true and the height heuristic doesn't account
	-- for wrap-induced extra visual rows). Vertical +32 covers the
	-- BothAlign top/bottom (16+16) — multi-line is top-aligned, so the
	-- last line never sits at the panel edge and needs no descender pad.
	local textW, lineCount, lineH = Bars.EstimateTextBlock( text, 13 )
	local tw = math.max( 200, math.min( 520, textW + 44 ) )
	local th = math.max(  50, math.min( 320, lineCount * lineH + 32 ) )

	placeTooltip( x, y, tw, th, owner )
end

-- Generic tooltip with a coloured value on the title line + a plain
-- multi-line description below. Reuses the ClassBarTooltip widget the same
-- way showSimpleTooltipForVar does: L1 = white label, V1 = value wrapped in
-- <rs class="color"> (tinted via SetClassVal), L2..L8 = description lines.
-- `cssColor` is a named class from AllDefinedStyles (ColorRed / ColorGreen
-- / ColorWarmYellow / …). Used by PvpFlag for the war-flag hover.
function ClassBar.ShowStatusTooltip( label, value, cssColor, descText, x, y, owner )
	if not ClassBar.wtClassBarTooltip or not ClassBar.wtClassBarTooltipText then return end
	if Bars.ShouldShowTooltip and not Bars.ShouldShowTooltip() then return end
	ClassBar.wtClassBarTooltipText:SetVal("L1", userMods.ToWString( label or "" ))
	ClassBar.wtClassBarTooltipText:SetVal("V1", userMods.ToWString( value or "" ))
	-- Title line is L1+V1; description fills L2.. (one slot per \n chunk).
	local lines = {}
	for line in string.gmatch( (descText or "") .. "\n", "([^\n]*)\n" ) do
		lines[ #lines + 1 ] = line
	end
	for i = 2, CLASSBAR_TOOLTIP_SLOTS do
		ClassBar.wtClassBarTooltipText:SetVal("L" .. i, userMods.ToWString( lines[ i - 1 ] or "" ))
	end
	clearValueSlots( ClassBar.wtClassBarTooltipText, 2 )
	ClassBar.wtClassBarTooltipText:SetClassVal("color", cssColor or "ColorWhite")
	local probe = (label or "") .. (value or "") .. "\n" .. (descText or "")
	local textW, lineCount, lineH = Bars.EstimateTextBlock( probe, 13 )
	local tw = math.max( 200, math.min( 520, textW + 44 ) )
	local th = math.max(  50, math.min( 320, lineCount * lineH + 32 ) )
	return placeTooltip( x, y, tw, th, owner )
end

-- Compact one-liner tooltip used for resources without a preset
-- TOOLTIP_TEXT_KEY description (mage instabilities, paladin canons, …).
-- info.name is a WString (per FunctionAvatarGetVariableInfo) — Allods'
-- WString doesn't reliably support __concat with userMods.ToWString
-- results, so we round-trip through FromWString and rebuild one ToWString
-- for the whole line. Slot L1 carries the line; L2..L8 are cleared so a
-- previous multi-line tooltip doesn't bleed into the single-line view.
local function showSimpleTooltipForVar( varName, info, x, y )
	if not ClassBar.wtClassBarTooltip or not ClassBar.wtClassBarTooltipText then return end
	if Bars.ShouldShowTooltip and not Bars.ShouldShowTooltip() then return end
	local nameStr = info.name and userMods.FromWString( info.name ) or L[ "RESOURCE_" .. varName ]
	if nameStr == "" then return end
	local val  = info.value or 0
	local maxV = info.maxValue
	local label = nameStr .. ": "
	local value
	if maxV and maxV > 0 and ClassBar.RenderKind( varName, maxV ) == "bar" then
		value = string.format( "%d / %d", val, maxV )
	else
		value = tostring( val )
	end
	-- L1 carries the white label; V1 is wrapped in <rs class="color"> so
	-- SetClassVal tints just the numeric tail in the bar's hue.
	ClassBar.wtClassBarTooltipText:SetVal("L1", userMods.ToWString( label ))
	ClassBar.wtClassBarTooltipText:SetVal("V1", userMods.ToWString( value ))
	for i = 2, CLASSBAR_TOOLTIP_SLOTS do
		ClassBar.wtClassBarTooltipText:SetVal("L" .. i, userMods.ToWString( "" ))
	end
	clearValueSlots( ClassBar.wtClassBarTooltipText, 2 )
	local cssColor = ClassBar.VAR_CSS_COLOR[ varName ] or "ColorWhite"
	ClassBar.wtClassBarTooltipText:SetClassVal("color", cssColor)
	-- Fixed compact size for the single-line case (room for ≈18 Cyrillic
	-- chars plus the value tail at 13px font). 56h leaves a descender pad
	-- below the line so glyphs like "у/р/щ" aren't clipped.
	placeTooltip( x, y, 220, 56, ClassBar )
end

-- Per-class chrome fallback: first variable with a richer multiline
-- TOOLTIP_TEXT_KEY entry. Used when the cursor is over bar padding/gaps
-- between pip rows — no specific row identified.
local function showChromeFallback( x, y )
	local vars = ClassBar.ClassBarVars()
	for _, varName in ipairs( vars ) do
		local txt = tooltipTextFor( varName )
		if txt then
			ClassBar.ShowClassBarTooltip( txt, x or 0, y or 0, nil, ClassBar )
			return
		end
	end
	ClassBar.HideClassBarTooltip( ClassBar )
end

-- Pip-level hover handler. Pips inherit forceReactionOnPointing from
-- ClassBarPip.xdb so each rendered pip / bar-fill / bar-bg fires this on
-- enter and leave (params.active true/false). sender names follow the
-- patterns set in makeRow / makeBarRow:
--   ClassBarPip_<varName>_<idx>      — discrete pip
--   ClassBarBarBg_<varName>          — continuous-bar background
--   ClassBarBarFill_<varName>        — continuous-bar fill (child of BG)
-- The parsed varName drives a richer TOOLTIP_TEXT_KEY tooltip when one is
-- configured (stress, demon rage, …), otherwise a compact "<name>: <val>"
-- line built from info.name.

-- Destroying the hovered row may not generate a leave reaction.
function ClassBar.ClearClassBarHover( varName )
	if _activePipVar ~= varName then return end
	_activePipVar = nil
	ClassBar.HideClassBarTooltip( ClassBar )
end

local function parsePipSender( sender )
	if type( sender ) ~= "string" then return nil end
	return string.match( sender, "^ClassBarPip_(.-)_%d+$" )
	    or string.match( sender, "^ClassBarBarFill_(.+)$" )
	    or string.match( sender, "^ClassBarBarBg_(.+)$" )
end

function ClassBar.OnReactionMuiClassBarPipHover( params )
	if TestMode.active and TestMode.active.class then return end
	if not params then return end
	if not params.active then
		if not _activePipVar then return end
		local left = parsePipSender( params.sender )
		if left and left ~= _activePipVar then return end
		-- Cursor left this pip. If it's still inside the bar (bar's own
		-- leave hasn't fired), fall back to the chrome tooltip; the bar
		-- leave handler will hide regardless when the cursor exits the
		-- whole widget.
		_activePipVar = nil
		showChromeFallback( params.x or 0, params.y or 0 )
		return
	end
	local varName = parsePipSender( params.sender )
	if not varName then return end
	_activePipVar = varName
	local key = ClassBar.TOOLTIP_TEXT_KEY[ varName ]
	if key and L and L[ key ] then
		ClassBar.ShowClassBarTooltip( L[ key ], params.x or 0, params.y or 0, nil, ClassBar )
		return
	end
	local info = ClassBar.resources[ varName ]
	if info and info.value then
		showSimpleTooltipForVar( varName, info, params.x or 0, params.y or 0 )
	else
		showChromeFallback( params.x or 0, params.y or 0 )
	end
end

-- Bar-level hover handler. Fires only when the cursor enters/leaves the
-- whole class-bar widget — used to show chrome fallback when the cursor
-- isn't over any pip, and to hide when the cursor exits the bar entirely.
function ClassBar.OnReactionMuiClassBarHover( params )
	if TestMode.active and TestMode.active.class then return end
	if not params then return end
	if not params.active then
		_activePipVar = nil
		ClassBar.HideClassBarTooltip( ClassBar )
		return
	end
	if _activePipVar then return end
	showChromeFallback( params.x or 0, params.y or 0 )
end

function ClassBar.BindClassBarTooltip()
	_activePipVar = nil
	ClassBar.tooltipOwner = nil
	ClassBar.wtClassBarTooltip = mainForm and mainForm:GetChildChecked( "ClassBarTooltip", false )
	if not ClassBar.wtClassBarTooltip then return end
	ClassBar.wtClassBarTooltipText = ClassBar.wtClassBarTooltip:GetChildChecked( "ClassBarTooltipText", false )
	ClassBar.wtClassBarTooltip:SetBackgroundColor({ r = 0.05, g = 0.05, b = 0.05, a = 0.92 })
	ClassBar.wtClassBarTooltip:Show(false)
end
