-- SPDX-License-Identifier: GPL-3.0-or-later

local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: UI primitives
--
-- Reusable building blocks: checkbox, radio group, dropdown, input.
-- Each factory takes (parent, opts), clones a hidden template from
-- Widgets/UI/, applies placement, wires the reaction, returns a small
-- object exposing getValue/setValue/setEnabled.
--
-- Templates live as hidden children of MainForm (registered in
-- MainForm.xdb). At first use we cache each template's WidgetDesc and
-- spawn clones into the requested parent via CreateChildByDesc.
--
-- Each instance is recorded in `_byId[instanceId] = state` so reaction
-- handlers can dispatch by params.widget:GetInstanceId(). The state
-- table also carries kind, current value, options list, and the user's
-- onChange callback.
--------------------------------------------------------------------------------

-- Per-kind template-desc cache. Filled on first acquire.
local _descCache  = {}

-- Background colour scheme. EmptyScalingLayer without a SetBackgroundColor
-- call renders a slabby default fill which the user noticed as the dark
-- rectangles behind every checkbox / radio row. Explicit per-kind colours
-- give the right affordance: checkbox / radio rows blend with the parent
-- (the glyph + label IS the indicator), while dropdown / input draw a
-- visible field so it's clear they're clickable.
local _COLOR_TRANSPARENT = { r = 0,    g = 0,    b = 0,    a = 0.00 }
local _COLOR_FIELD       = { r = 0.04, g = 0.04, b = 0.04, a = 0.55 }
local _COLOR_FIELD_FOCUS = { r = 0.10, g = 0.18, b = 0.30, a = 0.75 }

local function _setBg( w, color )
	if w and color then w:SetBackgroundColor(color) end
end

-- All live instances by widget instance id, keyed by widget reference.
local _byWidget   = setmetatable( {}, { __mode = "k" } )

-- Currently-open dropdown (only one at a time). Kept here so a fresh
-- LMB on a trigger closes the previous popup before opening its own.
local _openDropdown = nil

-- Most UI templates are direct children of MainForm. UIInput is the one
-- exception: WidgetEditLine refuses to instantiate when listed as a
-- direct child of a WidgetForm (mainForm:GetChildChecked returned nil
-- consistently regardless of the XDB shape). We work around it by
-- wrapping UIInput inside UIInputHolder (a WidgetPanel) — the holder
-- IS a direct MainForm child, the EditLine is its only child, and we
-- reach into the holder for the template.
local _TEMPLATE_PARENT = {
	UIInput     = "UIInputHolder",
	UISlider    = "UISliderHolder",
	UIScrollBar = "UIScrollBarHolder",
}

local function _getTemplateDesc( kind )
	if _descCache[ kind ] then return _descCache[ kind ] end
	if not mainForm then return nil end
	local holderName = _TEMPLATE_PARENT[ kind ]
	local owner = holderName and mainForm:GetChildChecked( holderName, false ) or mainForm
	if not owner then return nil end
	local tpl = owner:GetChildChecked( kind, false )
	if not tpl then return nil end
	local desc = tpl:GetWidgetDesc()
	if not desc then return nil end
	tpl:Show(false)
	_descCache[ kind ] = desc
	return desc
end

local function _place( widget, x, y, w, h )
	local p = widget:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	if x then p.posX = x; p.highPosX = x end
	if y then p.posY = y; p.highPosY = y end
	if w then p.sizeX = w end
	if h then p.sizeY = h end
	widget:SetPlacementPlain(p)
end

local function _setText( widget, text )
	if not widget or not text then return end
	widget:SetVal("text", userMods.ToWString( tostring( text ) ))
end

local function _setMark( widget, mark )
	if not widget then return end
	widget:SetVal("mark", userMods.ToWString( mark ))
end

--------------------------------------------------------------------------------
-- Button — plain click trigger with a label.
--   parent : container widget
--   opts   : { x, y, w=120, h=26, label, onClick = function() end, enabled=true }
--   returns: { widget, setLabel, setEnabled }
--
-- Used for places that previously cloned CfgBtn and dispatched on
-- params.sender regex (header buttons, footer buttons, action rows).
-- With the primitive each caller hands in its own onClick closure, so
-- dispatch is just a _byWidget lookup.
--------------------------------------------------------------------------------
function Widgets.UiButton( parent, opts )
	if not parent or not opts then return nil end
	local desc = _getTemplateDesc( "UIButton" )
	if not desc then return nil end
	local w = parent:CreateChildByDesc( desc )
	if not (w and w.IsValid and w:IsValid()) then return nil end
	_place( w, opts.x or 0, opts.y or 0, opts.w or 120, opts.h or 26 )
	-- UIButton text lives in the "button_label" slot of MuiBtnFormat.txt
	-- (TextTag from XDB) — not the generic "text" slot _setText uses.
	local function setLabel( s )
		w:SetVal("button_label", userMods.ToWString( tostring( s or "" ) ))
	end
	setLabel( opts.label or "" )
	if opts.enabled == false then w:Enable(false) end

	local state = {
		kind     = "button",
		widget   = w,
		onClick  = opts.onClick,
	}
	_byWidget[ w ] = state
	w:Show(true)

	state.setLabel   = setLabel
	state.setEnabled = function( e ) w:Enable(e ~= false) end
	return state
end

function Widgets.OnReactionMuiUiButtonLmb( params )
	if not params or not params.active or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "button" then return end
	if state.onClick then state.onClick() end
end

-- Drop a widget's entry from the reaction-routing map. Callers that destroy
-- uiButton / uiCheckbox / uiRadio / uiInput / uiSlider clones at runtime
-- (transient popup rows, install-wizard pages, etc.) should invoke this
-- BEFORE DestroyWidget so a subsequent click on a re-used handle can't fire
-- a stale onClick closure. _byWidget is __mode="k" so dead entries do collect
-- on the next GC pass, but the engine keeps Lua-side references alive via
-- the parent's child list until DestroyWidget, so the weak-key alone is not
-- enough.
function Widgets.UiClearByWidget( widget )
	if widget then _byWidget[ widget ] = nil end
end

--------------------------------------------------------------------------------
-- Checkbox
--   parent : container widget
--   opts   : { x, y, w=200, h=20, label, value=false, onChange = function( newVal ) end }
--   returns: { widget, getValue, setValue, setLabel, setEnabled }
--------------------------------------------------------------------------------
function Widgets.UiCheckbox( parent, opts )
	if not parent or not opts then return nil end
	local desc = _getTemplateDesc( "UICheckbox" )
	if not desc then return nil end
	local w = parent:CreateChildByDesc( desc )
	if not (w and w.IsValid and w:IsValid()) then return nil end
	_place( w, opts.x or 0, opts.y or 0, opts.w or 200, opts.h or 20 )
	_setBg( w, _COLOR_TRANSPARENT )

	local mark  = w:GetChildChecked( "Mark",  false )
	local label = w:GetChildChecked( "Label", false )
	_setText( label, opts.label or "" )

	local state = {
		kind     = "checkbox",
		widget   = w,
		mark     = mark,
		label    = label,
		value    = opts.value and true or false,
		onChange = opts.onChange,
	}
	_byWidget[ w ] = state

	local function render() _setMark( mark, state.value and "X" or "" ) end
	render()

	w:Show(true)

	state.getValue = function( ) return state.value end
	state.setValue = function( v, silent )
		v = v and true or false
		if v == state.value then return end
		state.value = v
		render()
		if not silent and state.onChange then state.onChange(v) end
	end
	state.setLabel = function( s ) _setText( label, s or "" ) end
	state.setEnabled = function( e ) w:Enable(e ~= false) end
	return state
end

--------------------------------------------------------------------------------
-- Radio group
--   parent : container widget
--   opts   : {
--     x, y, w=200, rowH=22, gap=2,
--     options = { { value, label }, ... },
--     selected,
--     onChange = function( newValue ) end,
--   }
--   returns: { container, getValue, setValue, setEnabled }
--------------------------------------------------------------------------------
function Widgets.UiRadioGroup( parent, opts )
	if not parent or not opts or type( opts.options ) ~= "table" then return nil end
	local desc = _getTemplateDesc( "UIRadio" )
	if not desc then return nil end

	local rowH = opts.rowH or 22
	local gap  = opts.gap or 2
	local rows = {}
	local state = {
		kind     = "radio",
		options  = opts.options,
		value    = opts.selected,
		onChange = opts.onChange,
		rows     = rows,
	}

	local function render()
		for _, rec in ipairs( rows ) do
			_setMark( rec.mark, state.value == rec.value and "o" or "" )
		end
	end

	for i, opt in ipairs( opts.options ) do
		local w = parent:CreateChildByDesc( desc )
		if w and w.IsValid and w:IsValid() then
			local y = (opts.y or 0) + (i - 1) * (rowH + gap)
			_place( w, opts.x or 0, y, opts.w or 200, rowH )
			_setBg( w, _COLOR_TRANSPARENT )
			local mark  = w:GetChildChecked( "Mark",  false )
			local label = w:GetChildChecked( "Label", false )
			_setText( label, opt.label or tostring( opt.value ) )
			rows[ i ] = { widget = w, mark = mark, value = opt.value }
			_byWidget[ w ] = state
			w:Show(true)
		end
	end
	render()

	state.getValue = function() return state.value end
	state.setValue = function( v, silent )
		if v == state.value then return end
		state.value = v
		render()
		if not silent and state.onChange then state.onChange(v) end
	end
	state.setEnabled = function( e )
		for _, rec in ipairs( rows ) do rec.widget:Enable(e ~= false) end
	end
	return state
end

--------------------------------------------------------------------------------
-- Dropdown
--   parent : container widget
--   opts   : {
--     x, y, w=200, h=22,
--     options = { { value, label }, ... },
--     selected,
--     onChange = function( newValue ) end,
--   }
--   returns: { widget, getValue, setValue, setOptions, setEnabled }
--
-- Popup is anchored under the trigger and lives at high priority on
-- mainForm. Only one popup is open at a time (closing the other on
-- LMB on a new trigger).
--------------------------------------------------------------------------------
local function _closeDropdownPopup( state )
	if not state or not state.popup then return end
	state.popup:Show(false)
	if _openDropdown == state then _openDropdown = nil end
end

local function _openDropdownPopup( state )
	if not state or not state.popup or not state.widget then return end
	if _openDropdown and _openDropdown ~= state then
		_closeDropdownPopup( _openDropdown )
	end
	local triggerP = state.widget:GetPlacementPlain()
	if type( triggerP ) ~= "table" then return end

	-- Position popup directly below trigger (ABS coords because the popup
	-- is parented to mainForm with WIDGET_ALIGN_LOW_ABS; convert virtual→
	-- real via GetRealRect on the trigger).
	local rect = state.widget:GetRealRect()
	local px = (type( rect ) == "table" and rect.x1) or 0
	local py = (type( rect ) == "table" and rect.y2) or 0
	local pw = state.width or 200
	local rowH = state.rowH or 22
	local ph = math.max( 1, #state.options ) * rowH + 8

	local pp = state.popup:GetPlacementPlain()
	if type( pp ) == "table" then
		pp.posX, pp.highPosX = px, px
		pp.posY, pp.highPosY = py, py
		pp.sizeX, pp.sizeY   = pw, ph
		state.popup:SetPlacementPlain(pp)
	end
	state.popup:Show(true)
	_openDropdown = state
end

function Widgets.UiDropdown( parent, opts )
	if not parent or not opts or type( opts.options ) ~= "table" then return nil end
	local triggerDesc = _getTemplateDesc( "UIDropdownTrigger" )
	local popupDesc   = _getTemplateDesc( "UIDropdownPopup" )
	local optDesc     = _getTemplateDesc( "UIDropdownOption" )
	if not (triggerDesc and popupDesc and optDesc) then return nil end

	local w = parent:CreateChildByDesc( triggerDesc )
	if not (w and w.IsValid and w:IsValid()) then return nil end
	local width = opts.w or 200
	local rowH  = opts.h or 22
	_place( w, opts.x or 0, opts.y or 0, width, rowH )
	_setBg( w, _COLOR_FIELD )
	local valueLabel = w:GetChildChecked( "Value", false )
	local arrowLabel = w:GetChildChecked( "Arrow", false )
	_setText( arrowLabel, "v" )

	local popup = mainForm:CreateChildByDesc( popupDesc )
	if popup and popup.IsValid and popup:IsValid() then
		popup:Show(false)
	end

	local state = {
		kind        = "dropdown",
		widget      = w,
		valueLabel  = valueLabel,
		popup       = popup,
		options     = opts.options,
		value       = opts.selected,
		onChange    = opts.onChange,
		width       = width,
		rowH        = rowH,
		optionRows  = {},
	}
	_byWidget[ w ] = state

	-- Build option rows inside the popup. Cloned via CreateChildByDesc into
	-- the popup; reacting widgets keep a back-pointer to `state` via _byWidget.
	if popup then
		for i, opt in ipairs( opts.options ) do
			local row = popup:CreateChildByDesc( optDesc )
			if row and row.IsValid and row:IsValid() then
				local rowLabel = row:GetChildChecked( "Value", false )
				_setText( rowLabel, opt.label or tostring( opt.value ) )
				_place( row, 4, 4 + (i - 1) * rowH, width - 8, rowH )
				_setBg( row, _COLOR_TRANSPARENT )
				_byWidget[ row ] = state
				state.optionRows[ i ] = { widget = row, value = opt.value }
				row:Show(true)
			end
		end
	end

	local function render()
		local txt = ""
		for _, o in ipairs( state.options ) do
			if o.value == state.value then txt = o.label or tostring( o.value ); break end
		end
		_setText( valueLabel, txt )
	end
	render()
	w:Show(true)

	state.getValue = function() return state.value end
	state.setValue = function( v, silent )
		if v == state.value then return end
		state.value = v
		render()
		if not silent and state.onChange then state.onChange(v) end
	end
	state.setEnabled = function( e ) w:Enable(e ~= false) end
	state.close      = function() _closeDropdownPopup( state ) end
	return state
end

--------------------------------------------------------------------------------
-- Input (single-line text)
--   parent : container widget
--   opts   : {
--     x, y, w=200, h=22,
--     value, maxLen, password,
--     onChange = function( newText ) end,
--     onEnter  = function( finalText ) end,
--     onEsc    = function() end,
--   }
--   returns: { widget, getText, setText, setEnabled, focus }
--
-- WidgetEditLine renders its own cursor only if Cursor1Layer/Cursor2Layer
-- are set in the XDB. We leave them empty (cursor invisible). Acceptable
-- degradation for a v1.
--------------------------------------------------------------------------------
function Widgets.UiInput( parent, opts )
	if not parent or not opts then return nil end
	local desc = _getTemplateDesc( "UIInput" )
	if not desc then return nil end
	local w = parent:CreateChildByDesc( desc )
	if not (w and w.IsValid and w:IsValid()) then return nil end
	_place( w, opts.x or 0, opts.y or 0, opts.w or 200, opts.h or 22 )

	if opts.maxLen and opts.maxLen > 0 then w:SetMaxSize(opts.maxLen) end
	if opts.value then w:SetText(userMods.ToWString( tostring( opts.value ) )) end

	local state = {
		kind     = "input",
		widget   = w,
		onChange = opts.onChange,
		onEnter  = opts.onEnter,
		onEsc    = opts.onEsc,
	}
	_byWidget[ w ] = state
	w:Show(true)

	state.getText = function()
		local s = w:GetString()
		return type( s ) == "string" and s or ""
	end
	state.setText = function( text )
		w:SetText(userMods.ToWString( tostring( text or "" ) ))
	end
	state.setEnabled = function( e ) w:Enable(e ~= false) end
	state.focus      = function() w:SetFocus(true) end
	return state
end

--------------------------------------------------------------------------------
-- Slider
--   parent : container widget
--   opts   : {
--     x, y, w=200, h=16,
--     min=0, max=100, value=min,
--     onChange = function( newValue ) end,
--   }
--   returns: { widget, getValue, setValue, setRange, setEnabled }
--
-- Uses WidgetDiscreteSlider — DiscreteSlider has a public Lua API
-- (GetPos / SetPos / SetStepsCount) while GlideSlider does not. The
-- track is rendered by the slider's own BackLayer, the thumb by the
-- referenced sliderButton (UISliderThumb.xdb). Internally we map
-- 0..stepsCount to min..max so callers think in their value range.
--------------------------------------------------------------------------------
function Widgets.UiSlider( parent, opts )
	if not parent or not opts then return nil end
	local desc = _getTemplateDesc( "UISlider" )
	if not desc then return nil end
	local w = parent:CreateChildByDesc( desc )
	if not (w and w.IsValid and w:IsValid()) then return nil end
	_place( w, opts.x or 0, opts.y or 0, opts.w or 200, opts.h or 16 )

	local min = opts.min or 0
	local max = opts.max or 100
	if max <= min then max = min + 1 end
	-- WidgetDiscreteSlider works in integer step counts (0..stepsCount), so a
	-- fractional value range (e.g. 0.7..1.5) must be quantised into N discrete
	-- steps of `step` each — otherwise SetStepsCount(max-min) yields a sub-1
	-- count and the thumb can't move. step defaults to 1 (integer ranges
	-- behave exactly as before: stepsCount == max-min, pos == value-min).
	local step = opts.step or 1
	if step <= 0 then step = 1 end
	local stepsCount = math.floor( (max - min) / step + 0.5 )
	if stepsCount < 1 then stepsCount = 1 end
	local function valueToPos( v ) return math.floor( (v - min) / step + 0.5 ) end
	local function posToValue( p ) return min + p * step end
	w:SetStepsCount(stepsCount)
	local init = opts.value or min
	if init < min then init = min elseif init > max then init = max end
	w:SetPos(valueToPos( init ))

	local state = {
		kind       = "slider",
		widget     = w,
		min        = min,
		max        = max,
		posToValue = posToValue,
		onChange   = opts.onChange,
	}
	_byWidget[ w ] = state
	w:Show(true)

	state.getValue = function()
		local p = w:GetPos()
		return posToValue( type( p ) == "number" and p or 0 )
	end
	state.setValue = function( v, silent )
		v = math.max( state.min, math.min( state.max, v or state.min ) )
		w:SetPos(valueToPos( v ))
		if not silent and state.onChange then state.onChange(v) end
	end
	state.setEnabled = function( e ) w:Enable(e ~= false) end
	return state
end

--------------------------------------------------------------------------------
-- Reaction handlers — registered from Init.lua. Each one looks up the
-- originating widget in _byWidget and invokes the kind-specific logic.
--------------------------------------------------------------------------------

function Widgets.OnReactionMuiUiSliderChanged( params )
	if not params or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "slider" or not state.onChange then return end
	local p = params.widget:GetPos()
	local pos = type( p ) == "number" and p or 0
	local v = state.posToValue and state.posToValue( pos ) or (state.min + pos)
	state.onChange(v)
end

--------------------------------------------------------------------------------
-- ScrollBar — WidgetDiscreteScrollBar wrapping a slider + dec/inc buttons.
-- Same value-range API as the slider primitive: caller thinks in min..max,
-- internally we drive the inner WidgetDiscreteSlider's 0..stepsCount.
--   parent : container widget
--   opts   : { x, y, w=200, h=18, min=0, max=100, value=min, onChange }
--   returns: { widget, slider, getValue, setValue, setEnabled }
--
-- The inner slider's reactionChanged ("mui_ui_scrollbar_changed") fires
-- both on thumb drag AND on dec/inc button click (engine bumps the slider
-- by one step automatically — no need for explicit dec/inc reaction
-- handlers). We register the inner-slider widget in _byWidget so the
-- reaction handler can recover the same state object.
--------------------------------------------------------------------------------
function Widgets.UiScrollBar( parent, opts )
	if not parent or not opts then return nil end
	local desc = _getTemplateDesc( "UIScrollBar" )
	if not desc then return nil end
	local w = parent:CreateChildByDesc( desc )
	if not (w and w.IsValid and w:IsValid()) then return nil end
	_place( w, opts.x or 0, opts.y or 0, opts.w or 200, opts.h or 18 )

	-- Engine names the internal scrollbar slots __Slider / __IncButton /
	-- __DecButton (verified via GetNamedChildren). The XDB <Name> from the
	-- slider's own template (UIScrollSlider) is overridden by this slot
	-- name, so look up by the slot name instead.
	local slider = w:GetChildChecked( "__Slider", false )

	local min = opts.min or 0
	local max = opts.max or 100
	if max <= min then max = min + 1 end
	-- Same fractional-range quantisation as uiSlider: the inner
	-- WidgetDiscreteSlider counts integer steps, so a fractional range needs
	-- step-sized discrete steps. step defaults to 1 -> integer ranges behave
	-- exactly as before (steps == max-min, pos == value-min).
	local step = opts.step or 1
	if step <= 0 then step = 1 end
	local steps = math.floor( (max - min) / step + 0.5 )
	if steps < 1 then steps = 1 end
	local function valueToPos( v ) return math.floor( (v - min) / step + 0.5 ) end
	local function posToValue( p ) return min + p * step end
	if slider then slider:SetStepsCount(steps) end
	local init = opts.value or min
	if init < min then init = min elseif init > max then init = max end
	if slider then slider:SetPos(valueToPos( init )) end

	local state = {
		kind       = "scrollbar",
		widget     = w,
		slider     = slider,
		min        = min,
		max        = max,
		posToValue = posToValue,
		onChange   = opts.onChange,
	}
	_byWidget[ w ] = state
	if slider then _byWidget[ slider ] = state end
	w:Show(true)

	state.getValue = function()
		if not slider then return state.min end
		local p = slider:GetPos()
		return posToValue( type( p ) == "number" and p or 0 )
	end
	state.setValue = function( v, silent )
		v = math.max( state.min, math.min( state.max, v or state.min ) )
		if slider then slider:SetPos(valueToPos( v )) end
		if not silent and state.onChange then state.onChange(v) end
	end
	state.setEnabled = function( e ) w:Enable(e ~= false) end
	return state
end

function Widgets.OnReactionMuiUiScrollBarChanged( params )
	if not params or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "scrollbar" or not state.onChange then return end
	local s = state.slider or params.widget
	local p = s:GetPos()
	local pos = type( p ) == "number" and p or 0
	state.onChange(state.posToValue and state.posToValue( pos ) or (state.min + pos))
end

function Widgets.OnReactionMuiUiCheckboxLmb( params )
	if not params or not params.active or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "checkbox" then return end
	state.setValue( not state.value )
end

function Widgets.OnReactionMuiUiRadioLmb( params )
	if not params or not params.active or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "radio" then return end
	-- Find which row was clicked.
	for _, rec in ipairs( state.rows ) do
		if rec.widget == params.widget then
			state.setValue( rec.value )
			return
		end
	end
end

function Widgets.OnReactionMuiUiDropdownLmb( params )
	if not params or not params.active or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "dropdown" then return end
	if _openDropdown == state then
		_closeDropdownPopup( state )
	else
		_openDropdownPopup( state )
	end
end

function Widgets.OnReactionMuiUiDropdownPickLmb( params )
	if not params or not params.active or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "dropdown" then return end
	for _, row in ipairs( state.optionRows ) do
		if row.widget == params.widget then
			state.setValue( row.value )
			_closeDropdownPopup( state )
			return
		end
	end
end

function Widgets.OnReactionMuiUiInputChanged( params )
	if not params or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "input" or not state.onChange then return end
	local s = params.widget:GetString()
	state.onChange(type( s ) == "string" and s or "")
end

function Widgets.OnReactionMuiUiInputEnter( params )
	if not params or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "input" or not state.onEnter then return end
	local s = params.widget:GetString()
	state.onEnter(type( s ) == "string" and s or "")
end

function Widgets.OnReactionMuiUiInputEsc( params )
	if not params or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "input" then return end
	if state.onEsc then state.onEsc() end
end

-- Focus-changed reaction repaints the input's background so the user has
-- a clear visual cue that this field is now accepting keystrokes — Allods
-- doesn't draw its own cursor unless Cursor1Layer/Cursor2Layer textures
-- are set on the XDB, and providing those is a separate texture-asset
-- task. The colour swap is a workable substitute.
function Widgets.OnReactionMuiUiInputFocus( params )
	if not params or not params.widget then return end
	local state = _byWidget[ params.widget ]
	if not state or state.kind ~= "input" then return end
	local focused = params.active and true or false
	_setBg( params.widget, focused and _COLOR_FIELD_FOCUS or _COLOR_FIELD )
end

-- A primitive's template desc, for a caller that clones one itself.
function Widgets.UiTemplateDesc( name )
	return _getTemplateDesc( name )
end
