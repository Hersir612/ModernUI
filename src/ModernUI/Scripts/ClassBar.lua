-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: ClassBar
--
-- Per-class resource readout (canons, instabilities, faith, …). Reads the
-- avatar's GameDesigner variables via avatar.GetVariableInfo(alias) and
-- renders one row of segmented "pips" per variable, like the reference
-- ClassAddonPro UI: each pip is filled at full alpha when the corresponding
-- stack is held, faded otherwise.
--
-- API surface mapped from the closed-source ClassAddonPro 1.0.3 strings dump
-- + the public modding docs — see reference_allods_class_resources.md.
--------------------------------------------------------------------------------

-- Resource aliases per class, rendered top-down. Each name is either a
-- real avatar variable (passed through avatar.GetVariableInfo) or one of
-- the synthetic readers below, which wrap class-specific avatar APIs in
-- the same {value, maxValue} shape.
-- ⚠ Verified live in-game: PALADIN, WARLOCK, BARD, ENGINEER, STALKER, PSIONIC,
--   PRIEST, MAGE.
-- ⚠ Untested in-game (config in place, expect to verify on a real character):
--   NECROMANCER, DRUID.
-- Warrior combat advantage is unavailable in the 18.0 API.
local CLASS_VARS = {
	PALADIN     = { "LightCanon", "PurityCanon" },
	MAGE        = { "MageFireInstability", "MageIceInstability", "MageEnergyInstability" },
	PRIEST      = { "PriestFanaticism" },                    -- synthetic zeal×3+faith
	NECROMANCER = { "BloodPool" },                           -- untested
	WARLOCK     = { "DemonRage" },
	BARD        = { "Drive" },
	ENGINEER    = { "EngineerOverheating" },
	STALKER     = { "MaterielEnergyType" },                  -- cartridge belt (segmented bar)
	PSIONIC     = { "StressManaType" },
	DRUID       = { "DruidMana" },
}

-- Filled-pip color per variable. Empty pips draw the same hue with low alpha.
local VAR_COLOR = {
	LightCanon            = { r = 1.00, g = 0.80, b = 0.20, a = 0.95 },  -- gold
	PurityCanon           = { r = 0.30, g = 0.85, b = 1.00, a = 0.95 },  -- cyan
	MageFireInstability   = { r = 1.00, g = 0.40, b = 0.20, a = 0.95 },
	MageIceInstability    = { r = 0.40, g = 0.70, b = 1.00, a = 0.95 },
	MageEnergyInstability = { r = 0.85, g = 0.30, b = 1.00, a = 0.95 },
	PriestFaith           = { r = 1.00, g = 1.00, b = 0.85, a = 0.95 },
	PriestZeal            = { r = 1.00, g = 0.65, b = 0.20, a = 0.95 },
	PriestFanaticism      = { r = 1.00, g = 0.85, b = 0.30, a = 0.95 },
	BloodPool             = { r = 0.85, g = 0.10, b = 0.10, a = 0.95 },
	DemonRage             = { r = 0.55, g = 0.10, b = 0.85, a = 0.95 },
	Drive                 = { r = 0.20, g = 0.95, b = 0.55, a = 0.95 },
	EngineerOverheating   = { r = 1.00, g = 0.55, b = 0.10, a = 0.95 },
	PsionicContacts       = { r = 0.65, g = 0.30, b = 0.95, a = 0.95 },
	StressManaType        = { r = 0.85, g = 0.55, b = 0.85, a = 0.95 },
	StalkerArrows         = { r = 0.20, g = 0.70, b = 0.40, a = 0.95 },
	MaterielEnergyType    = { r = 0.20, g = 0.95, b = 0.55, a = 0.95 },
}

-- Optional secondary fill colour used when a bar's current value is
-- negative — e.g. engineer heat goes "cold" below 0 and tints blue.
local VAR_COLOR_NEG = {
	EngineerOverheating = { r = 0.30, g = 0.65, b = 1.00, a = 0.95 },
}

-- Tooltip-value CSS class per variable. The tooltip format file wraps
-- the value slot in <rs class="color">, so widget:SetClassVal("color",
-- <name>) tints the numeric value while leaving the resource label
-- white. Only the 16 Color* selectors from AllDefinedStyles.WidgetCss
-- are valid here (ColorOrange/ColorGold/ColorPink/ColorCyan don't
-- exist — see widget gotchas reference). Each entry maps the closest
-- approved hue to the bar's RGB fill colour above.
local VAR_CSS_COLOR = {
	LightCanon            = "ColorWarmYellow",
	PurityCanon           = "ColorCian",
	MageFireInstability   = "ColorWarmRed",
	MageIceInstability    = "ColorCian",
	MageEnergyInstability = "ColorMagenta",
	PriestFaith           = "ColorLightBeige",
	PriestZeal            = "ColorWarmYellow",
	PriestFanaticism      = "ColorYellow",
	BloodPool             = "ColorRed",
	DemonRage             = "ColorMagenta",
	Drive                 = "ColorGreen",
	EngineerOverheating   = "ColorWarmRed",
	PsionicContacts       = "ColorMagenta",
	StressManaType        = "ColorMagenta",
	StalkerArrows         = "ColorGreen",
	MaterielEnergyType    = "ColorGreen",
}

-- Synthetic readers that wrap class-specific avatar APIs in a
-- {value, maxValue} shape compatible with the variable-info pipeline.
local lastDruidMana
local SYNTHETIC_READERS = {
	DruidMana = function()
		local id = avatar.GetId()
		if not id or not object.IsExist( id ) or object.GetManaType( id ) ~= MANA_TYPE_MANA then return end
		local m = object.GetManaInfo( id )
		if m and type( m.value ) == "number" and type( m.limit ) == "number" and m.limit > 0 then
			return { value = m.value, maxValue = m.limit, sysName = "DruidMana" }
		end
	end,
	PsionicContacts = function()
		local c = avatar.GetPsionicContacts()
		if type( c ) ~= "table" then return nil end
		local count = 0
		for _ in pairs( c ) do count = count + 1 end
		return { value = count, maxValue = 5, sysName = "PsionicContacts" }
	end,
	-- Priest fanaticism = 3-faith-particle bars × 5 fanaticism stacks.
	-- Combine into one 0..15 sub-cell counter; fan boundaries get
	-- visual group gaps in the pip row layout (VAR_PIP_GROUP_SIZE).
	PriestFanaticism = function()
		local f = avatar.GetVariableInfo("PriestFaith")
		local z = avatar.GetVariableInfo("PriestZeal")
		if type( z ) ~= "table" then return nil end
		local faith   = (type( f ) == "table" and f.value) or 0
		local zeal    = z.value or 0
		local zealMax = (z.maxValue and z.maxValue > 0) and z.maxValue or 5
		return {
			value    = zeal * 3 + faith,
			minValue = 0,
			maxValue = zealMax * 3,
			sysName  = "PriestFanaticism",
		}
	end,
	StalkerArrows = function()
		local arr = avatar.GetStalkerCartridge()
		if type( arr ) ~= "table" then return nil end
		local total, maxTotal = 0, 0
		-- pairs covers both 0- and 1-indexed engine arrays.
		for _, e in pairs( arr ) do
			if type( e ) == "table" then
				total    = total    + (e.arrowCount    or 0)
				maxTotal = maxTotal + (e.maxArrowCount or 0)
			end
		end
		-- Empty until the player charges arrows — return nil so the row
		-- doesn't render an empty placeholder strip.
		if maxTotal <= 0 then return nil end
		return { value = total, maxValue = maxTotal, sysName = "StalkerArrows" }
	end,
}

local testMax = { DruidMana = 100, StressManaType = 100, DemonRage = 100, EngineerOverheating = 100,
	MaterielEnergyType = 25, BloodPool = 10, PriestFanaticism = 15, Drive = 5 }
local function readResource( name )
	if muiTest and muiTest.class then
		local limit = testMax[ name ] or 3
		local value = muiTestPercent( muiTest.class.now, #name )
		return { sysName = name, maxValue = limit, value = math.floor( limit * value / 100 + 0.5 ) }
	end
	local r = SYNTHETIC_READERS[ name ]
	if r then return r() end
	return avatar.GetVariableInfo(name)
end

-- Per-variable rendering style. Default = "pips" (one filled square per
-- stack). "bar" = single wide gradient with fill width = value / maxValue
-- and a centred numeric overlay — used for continuous resources like
-- psionic stress where individual stacks aren't meaningful.
local VAR_RENDER_KIND = {
	DruidMana           = "bar",
	StressManaType      = "bar",
	DemonRage           = "bar",
	MaterielEnergyType  = "bar",
	EngineerOverheating = "bar",
}
local function renderKind( varName )
	return VAR_RENDER_KIND[ varName ] or "pips"
end

-- Bar separator positions. Either a number N (split into N equal parts ⇒
-- N-1 dividers) or a list of fractions in (0, 1) for non-equal splits.
-- Stress: dividers at 50% and 80% reflect the stock-described thresholds
-- (slow-decay band 51..80 vs combat-locked 81..100).
local VAR_BAR_SEGMENTS = {
	StressManaType     = { 0.5, 0.8 },
	MaterielEnergyType = 25,  -- stalker cartridge belt: 25 equal segments
}

local PIP_W, PIP_H   = 80, 18
local SMOOTH_FILL_MS = 200  -- value-driven bar-row fill ease; matches Bars.lua smoothbars
local PIP_GAP        = 2
local ROW_GAP        = 2
local EMPTY_ALPHA    = 0.18
local MAX_PIPS       = 32  -- safety cap; stalker arrows go up to ~25

-- Classes whose bar renders at a fixed target inner width (px) instead of
-- pipCount × pip-width. Two reasons: (1) pip counts that would be unwieldy at
-- the default 80px pip — mage stacks three instability rows, necromancer's
-- blood pool grows to 15 droplets — get shrunk to fit; (2) bard / warrior are
-- pinned to the paladin canon bar's length (3 segments × 80 = 240px) so the
-- short single-stack bars don't look stunted next to it — the fit routine
-- shrinks warrior's 5 pips and stretches bard's drive pips to the same width.
local DYNAMIC_PIP_CLASSES = {
	MAGE        = math.floor( 2.5 * PIP_W ),  -- ~200px, three instability rows
	NECROMANCER = math.floor( 2.0 * PIP_W ),  -- ~160px, 10–15 BloodPool pips
	BARD        = 3 * PIP_W,  -- 240px, match the paladin canon bar length
	WARRIOR     = 3 * PIP_W,  -- 240px, match the paladin canon bar length
}
local PADDING        = 4   -- inner padding of the bar

-- Optional per-variable pip dimensions. Wide stacks (canons, faith) use
-- the defaults; the stalker arrow belt is narrow + short so its 25
-- segments stay visually compact (matches the stock cartridge widget).
local VAR_PIP_W = {
	StalkerArrows    = 8,
	PriestFanaticism = 18,
}
local VAR_PIP_H = {
	StalkerArrows    = 8,
	PriestFanaticism = 14,
}

-- Group N pips together with an extra gap between groups, so 15 priest
-- pips visually read as 5 bars × 3 segments without spawning N child
-- containers.
local VAR_PIP_GROUP_SIZE = {
	PriestFanaticism = 3,
}
local VAR_PIP_GROUP_GAP = {
	PriestFanaticism = 6,
}

-- Paladin barriers: one slot per active barrier (cap N_BARRIER_SLOTS).
-- Each slot is a darkened bar with an inner "fill" panel whose width
-- shrinks from 100% to 0% as the barrier's remainingTimeMs ticks down,
-- plus a centred numeric label showing the damage absorbable in that
-- specific barrier (formatted like 17K / 1.7M).
local N_BARRIER_SLOTS = 5
local SLOT_GAP        = 2
-- Slot rows are tall enough to fit two stacked text lines (damage on top,
-- remaining seconds below). Pip height is reused via this var inside the
-- slot.bar / slot.fill placement.
local BARRIER_SLOT_H  = 28
local BARRIER_TEXT_H  = 14
local BARRIERS_BG     = { r = 0.30, g = 0.20, b = 0.05, a = 0.55 }
local BARRIERS_FG     = { r = 1.00, g = 0.80, b = 0.20, a = 0.95 }

-- _barrierSlots[i] = { bar, fill, text, slotW }. Fill width is computed as
-- remainingTimeMs / avatar.GetBarriersDelay() (the engine-reported initial
-- duration), so no per-slot peak tracking is needed.
local _barrierSlots   = {}

-- Cached initial-duration denominator. Refreshed each refreshBarriers call;
-- a fallback is used if the engine returns nil/0 (rare).
local function barriersDelay()
	local d = avatar.GetBarriersDelay()
	if type( d ) == "number" and d > 0 then return d end
	return 1  -- avoid div-by-zero; fill will simply pin at 100%
end

-- User-set ClassBar dimensions, in pixels. classBarPipWidth /
-- classBarPipHeight set the STANDARD pip size (defaults match PIP_W /
-- PIP_H); per-variable overrides (VAR_PIP_W/H — stalker belt, priest
-- fanaticism) scale proportionally so compact rows stay compact relative
-- to the standard pip. classBarFontSize sets the pip-count + barrier text
-- size. The internal scale ratios reuse the proportional layout machinery:
-- width = userPipW / PIP_W, height = userPipH / PIP_H. Structural padding +
-- inter-pip gaps stay fixed. The widget auto-sizes to its rows, so resizing
-- the per-pip dims grows/shrinks the whole bar.
local function _settingNum( key, default, lo, hi )
	local v = settings and settings[ key ]
	if type( v ) ~= "number" then return default end
	if lo and v < lo then v = lo end
	if hi and v > hi then v = hi end
	return v
end
local function _wScale() return _settingNum( "classBarPipWidth",  PIP_W, 8, 400 ) / PIP_W end
local function _hScale() return _settingNum( "classBarPipHeight", PIP_H, 6, 200 ) / PIP_H end
local function _fontSize() return math.floor( _settingNum( "classBarFontSize", 11, 6, 32 ) + 0.5 ) end

-- Text format wstring for ClassBarLine clones (pip-count overlay + barrier
-- damage/time text), built from the current font-size setting. Mirrors the
-- baked ClassBarLine.txt body but with a user-driven fontsize. Applied via
-- widget:SetFormat right after a text clone is created.
local function applyClassBarFont( w )
	if not (w and w.SetFormat) then return end
	local fmt = '<body alignx="center" shadow="1" fontsize="'
		.. tostring( _fontSize() ) .. '"><r name="text"/></body>'
	w:SetFormat(userMods.ToWString( fmt ))
end

-- Effective pip width / height for a variable, with the user scale applied.
-- effPipW takes an optional pre-computed override (the dynamic-class shared
-- width, which is already scaled at its source) and passes it through as-is.
local function effPipW( varName, override )
	if override then return override end
	local base = (varName and VAR_PIP_W[ varName ]) or PIP_W
	return math.max( 4, math.floor( base * _wScale() + 0.5 ) )
end
local function effPipH( varName )
	local base = (varName and VAR_PIP_H[ varName ]) or PIP_H
	return math.max( 4, math.floor( base * _hScale() + 0.5 ) )
end
-- Last dims applied to the live rows; a mismatch in refreshClassBar forces a
-- rebuild so resized pips / re-sized text actually take effect.
local _lastWScale, _lastHScale, _lastFontSize = nil, nil, nil

-- Last outer size pushed to wtClassBar. SetPlacementPlain is already size-
-- guarded, but GetPlacementPlain allocates a fresh table every refresh; cache
-- the applied needW/needH so the steady state (no size change) skips that read
-- entirely. Safe as a file-local: wtClassBar is bound once (Init.lua) and its
-- size is written only in refreshClassBar, so the cache can't drift.
local _lastNeedW, _lastNeedH = nil, nil

-- _classCache is the class string ("PALADIN", …) cached at avatar-create time.
local _classCache = nil

-- _rows[varName] = { pips = { panel, ... }, maxValue = N }. Recreated when
-- maxValue changes so rebuild is amortised across dozens of value updates.
local _rows = {}

local function avatarClassName()
	if _classCache then return _classCache end
	local id = avatar.GetId()
	if not id or not object.IsExist( id ) then return nil end
	local info = unit.GetClass(id)
	if type( info ) == "table" and type( info.className ) == "string" then
		_classCache = info.className
		return _classCache
	end
	return nil
end

local function classBarVars()
	local cls = avatarClassName()
	if muiTest and muiTest.class and not (CLASS_VARS[ cls ] and CLASS_VARS[ cls ][ 1 ]) then
		return { "Drive" }
	end
	return cls and CLASS_VARS[ cls ] or {}
end

-- Use the same class mapping and synthetic counters as the class bar.
function npClassResource()
	for _, name in ipairs( classBarVars() ) do
		-- Plate repaints can run without a resource event.
		local info
		if name == "DruidMana" then info = lastDruidMana else info = readResource( name ) end
		if info and info.value and info.maxValue and info.maxValue > 0 then
			return info.value .. "/" .. info.maxValue
		end
	end
end

local function fadedColor( c )
	return { r = c.r, g = c.g, b = c.b, a = EMPTY_ALPHA }
end

-- Tear down a row's pips so we can rebuild after a maxValue change.
local function destroyRow( row )
	if not row then return end
	for _, t in ipairs( row.pipTexts or {} ) do
		if t and t.IsValid and t:IsValid() then t:DestroyWidget() end
	end
	for _, pip in ipairs( row.pips or {} ) do
		if pip and pip.IsValid and pip:IsValid() then
			pip:Show(false)
			pip:DestroyWidget()
		end
	end
	-- Continuous-bar widgets, if any.
	for _, d in ipairs( row.barDividers or {} ) do
		if d and d.IsValid and d:IsValid() then d:DestroyWidget() end
	end
	if row.barText and row.barText.IsValid and row.barText:IsValid() then row.barText:DestroyWidget() end
	if row.barFill and row.barFill.IsValid and row.barFill:IsValid() then row.barFill:DestroyWidget() end
	if row.barBg   and row.barBg.IsValid   and row.barBg:IsValid()   then row.barBg:DestroyWidget() end
end

-- Continuous-bar row: one wide BG panel + a fill panel whose width tracks
-- value/maxValue + a centred numeric overlay. Used for stress-style
-- resources where the value is a smooth scale, not discrete stacks.
local function makeBarRow( varName, startY, pipH )
	if not wtClassBar then return nil end
	local pipTpl = wtClassBar:GetChildChecked( "ClassBarPip",  false )
	local txtTpl = wtClassBar:GetChildChecked( "ClassBarLine", false )
	if not pipTpl or not txtTpl then return nil end
	local pipDesc = pipTpl:GetWidgetDesc()
	local txtDesc = txtTpl:GetWidgetDesc()
	if not pipDesc or not txtDesc then return nil end
	local color = VAR_COLOR[ varName ] or { r = 0.7, g = 0.7, b = 0.7, a = 0.95 }
	local row   = { kind = "bar", color = color, colorNeg = VAR_COLOR_NEG[ varName ],
	                startY = startY, pipH = pipH }
	row.barBg = wtClassBar:CreateChildByDesc( pipDesc )
	if row.barBg then
		row.barBg:SetName("ClassBarBarBg_" .. varName)
		row.barBg:SetBackgroundColor(fadedColor( color ))
		row.barBg:Show(true)
		row.barFill = row.barBg:CreateChildByDesc( pipDesc )
		if row.barFill then
			row.barFill:SetName("ClassBarBarFill_" .. varName)
			row.barFill:SetBackgroundColor(color)
		end
		-- Optional segment dividers. Spec is either a number N (N-1 equal
		-- splits) or a list of explicit fractions, e.g. {0.5, 0.8}.
		local segSpec   = VAR_BAR_SEGMENTS[ varName ]
		local fractions = {}
		if type( segSpec ) == "number" then
			for k = 1, segSpec - 1 do fractions[ k ] = k / segSpec end
		elseif type( segSpec ) == "table" then
			for k, f in ipairs( segSpec ) do fractions[ k ] = f end
		end
		row.barDividerFractions = fractions
		row.barDividers = {}
		for k, _f in ipairs( fractions ) do
			local d = row.barBg:CreateChildByDesc( pipDesc )
			if d and d.IsValid and d:IsValid() then
				d:SetName("ClassBarBarDivider_" .. varName .. "_" .. k)
				d:SetPriority(25)
				d:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.55 })
				row.barDividers[ k ] = d
			end
		end
		row.barText = row.barBg:CreateChildByDesc( txtDesc )
		if row.barText then
			row.barText:SetName("ClassBarBarText_" .. varName)
			row.barText:SetPriority(30)
			applyClassBarFont( row.barText )
		end
	end
	return row
end

local function paintBarRow( row, info, fullW )
	if not row or not row.barBg then return end
	local val = (type( info ) == "table" and info.value)    or 0
	local max = (type( info ) == "table" and info.maxValue) or 1
	local min = (type( info ) == "table" and info.minValue) or 0
	-- Dirty-check (mirrors _absorbCache): a steady bar costs one comparison
	-- per tick instead of re-placing the bg, every divider and the text. The
	-- bg/divider/text placement depends only on fullW (re-layout); the fill
	-- width/colour and numeric text depend on val/max/min. Caches live on the
	-- row, so a rebuild (fresh row table) auto-invalidates. Matters for the
	-- stalker cartridge belt: 24 dividers repainted on every shot.
	local layoutChanged = (row.lastFullW ~= fullW)
	local valueChanged  = (row.lastVal ~= val or row.lastMax ~= max or row.lastMin ~= min)
	if not layoutChanged and not valueChanged then return end
	-- Range-aware fill: (val - min) / (max - min). Handles bipolar
	-- variables like engineer heat where minValue can be negative
	-- (val=min → empty, val=0 → ~50%, val=max → full).
	local span = max - min
	if span <= 0 then span = 1 end
	local frac = math.max( 0, math.min( 1, (val - min) / span ) )
	local rowY = row.startY or PADDING
	local pipH = row.pipH   or PIP_H
	if layoutChanged then
		local p = row.barBg:GetPlacementPlain()
		if type( p ) == "table" then
			p.posX, p.highPosX = PADDING, PADDING
			p.posY, p.highPosY = rowY,    rowY
			p.sizeX, p.sizeY   = fullW,   pipH
			row.barBg:SetPlacementPlain(p)
		end
	end
	if row.barFill then
		local targetW = math.floor( fullW * frac )
		-- A value change on an already-visible fill with unchanged layout hands
		-- the width transition to the engine (mirrors Bars.lua setFillPercent;
		-- start=nil continues from the current animated width). First paint,
		-- re-layout, smoothbars off or a hide/show edge snap instead — after
		-- FinishResizeEffect, or a still-running effect would keep overwriting
		-- the snapped size.
		if settings and settings.smoothbars and not layoutChanged
				and row.fillShown and targetW > 0 then
			row.barFill:PlayResizeEffect(nil, { sizeX = targetW }, SMOOTH_FILL_MS, EA_MONOTONOUS_INCREASE)
		else
			row.barFill:FinishResizeEffect()
			local fp = row.barFill:GetPlacementPlain()
			if type( fp ) == "table" then
				fp.posX, fp.highPosX = 0, 0
				fp.posY, fp.highPosY = 0, 0
				fp.sizeX, fp.sizeY   = targetW, pipH
				row.barFill:SetPlacementPlain(fp)
			end
		end
		-- Swap to the cold colour when val is negative (engineer heat).
		local fillColor = (val < 0 and row.colorNeg) or row.color
		row.barFill:SetBackgroundColor(fillColor)
		row.barFill:Show(frac > 0)
		row.fillShown = frac > 0
	end
	if layoutChanged and row.barDividers then
		local fractions = row.barDividerFractions or {}
		for k, d in ipairs( row.barDividers ) do
			if d and d.IsValid and d:IsValid() then
				local frac_k = fractions[ k ] or (k / (#row.barDividers + 1))
				local x = math.floor( fullW * frac_k ) - 1
				local dp = d:GetPlacementPlain()
				if type( dp ) == "table" then
					dp.posX, dp.highPosX = x, x
					dp.posY, dp.highPosY = 0, 0
					dp.sizeX, dp.sizeY   = 2, pipH
					d:SetPlacementPlain(dp)
				end
				d:Show(true)
			end
		end
	end
	if row.barText then
		if layoutChanged then
			local tp = row.barText:GetPlacementPlain()
			if type( tp ) == "table" then
				tp.posX, tp.highPosX = 0, 0
				tp.posY, tp.highPosY = 0, 0
				tp.sizeX, tp.sizeY   = fullW, pipH
				row.barText:SetPlacementPlain(tp)
			end
		end
		row.barText:SetVal("text", userMods.ToWString( string.format( "%d / %d", val, max ) ))
		row.barText:Show(true)
	end
	row.lastVal, row.lastMax, row.lastMin, row.lastFullW = val, max, min, fullW
end

local function makeRow( varName, startY, maxPips, pipWOverride )
	if not wtClassBar then return nil end
	local pipH = effPipH( varName )
	if renderKind( varName ) == "bar" then
		return makeBarRow( varName, startY, pipH )
	end
	local pipTpl = wtClassBar:GetChildChecked( "ClassBarPip", false )
	if not pipTpl then return nil end
	local pipDesc = pipTpl:GetWidgetDesc()
	if not pipDesc then return nil end
	-- Optional stack-number text overlay per pip (toggled by
	-- settings.classBarShowCount). Use the same WidgetTextView template the
	-- barrier slots use; clone one per pip.
	local txtTpl  = wtClassBar:GetChildChecked( "ClassBarLine", false )
	local txtDesc = txtTpl and txtTpl:GetWidgetDesc() or nil
	local color   = VAR_COLOR[ varName ] or { r = 0.7, g = 0.7, b = 0.7, a = 0.95 }
	local pipW    = effPipW( varName, pipWOverride )
	local groupSz = VAR_PIP_GROUP_SIZE[ varName ] or 0
	local groupG  = VAR_PIP_GROUP_GAP[ varName ]  or 0
	local row     = { pips = {}, pipTexts = {}, maxValue = maxPips, color = color,
	                  pipW = pipW, pipH = pipH, startY = startY,
	                  groupSize = groupSz, groupGap = groupG }
	-- Narrow pips (≲30px) can't host a 2-digit numeric overlay legibly;
	-- skip the count badge there. The user reads the value from the bar.
	local wantCountOverlay = pipW >= 30
	for j = 1, math.min( maxPips, MAX_PIPS ) do
		local pip = wtClassBar:CreateChildByDesc( pipDesc )
		if pip and pip.IsValid and pip:IsValid() then
			pip:SetName("ClassBarPip_" .. varName .. "_" .. j)
			-- Extra gap at each completed group boundary.
			local extraGap = 0
			if groupSz > 0 then
				extraGap = math.floor( (j - 1) / groupSz ) * groupG
			end
			local px = PADDING + (j - 1) * (pipW + PIP_GAP) + extraGap
			local p = pip:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = px, px
				p.posY, p.highPosY = startY, startY
				p.sizeX, p.sizeY   = pipW, pipH
				pip:SetPlacementPlain(p)
			end
			pip:SetBackgroundColor(fadedColor( color ))
			pip:Show(true)
			row.pips[ j ] = pip

			-- Only the leftmost pip gets a count-text overlay (when wide
			-- enough). The row already conveys the stack count via filled
			-- pips, so show one running total here.
			if j == 1 and wantCountOverlay and txtDesc then
				local txt = pip:CreateChildByDesc( txtDesc )
				if txt and txt.IsValid and txt:IsValid() then
					txt:SetName("ClassBarPipText_" .. varName)
					txt:SetPriority(30)
					applyClassBarFont( txt )
					local tp = txt:GetPlacementPlain()
					if type( tp ) == "table" then
						tp.posX, tp.highPosX = 0, 0
						tp.posY, tp.highPosY = 0, 0
						tp.sizeX, tp.sizeY   = pipW, pipH
						txt:SetPlacementPlain(tp)
					end
					row.pipTexts[ 1 ] = txt
				end
			end
		end
	end
	return row
end

local function paintRow( row, value )
	if not row or not row.pips then return end
	-- Dirty-check (mirrors _absorbCache): one comparison per tick instead of a
	-- SetBackgroundColor on every pip + a text SetVal/Show, on classes where a
	-- single event repaints a whole row (priest: up to 15 faith pips on each
	-- Faith/Zeal tick). Keyed on (value, showCount): value drives the pip fill
	-- and the count text, classBarShowCount drives the overlay visibility.
	-- row.color is a VAR_COLOR constant fixed at makeRow with no runtime mutation
	-- site, so a colour change can only arrive via a rebuild -- which hands back
	-- a fresh row table (lastPaintedValue = nil), re-running the full paint.
	local v         = value or 0
	local showCount = settings and settings.classBarShowCount ~= false
	if row.lastPaintedValue == v and row.lastShowCount == showCount then return end
	for j, pip in ipairs( row.pips ) do
		if pip and pip.IsValid and pip:IsValid() then
			local color = (j <= v) and row.color or fadedColor( row.color )
			pip:SetBackgroundColor(color)
		end
	end
	-- Single count overlay on the leftmost pip.
	local txt = row.pipTexts and row.pipTexts[ 1 ]
	if txt and txt.IsValid and txt:IsValid() then
		if showCount then
			txt:SetVal("text", userMods.ToWString( tostring( v ) ))
			txt:Show(true)
		else
			txt:Show(false)
		end
	end
	row.lastPaintedValue, row.lastShowCount = v, showCount
end

local function rebuildAllRows( vars, infos )
	-- Destroy any old rows the previous spec/character had.
	for varName, row in pairs( _rows ) do
		destroyRow( row )
		_rows[ varName ] = nil
	end
	-- For classes opted into dynamic pip width (mage, necromancer), compute
	-- one shared pip width across all pip-kind rows: take the widest pip
	-- count, fit it into the per-class target inner width from
	-- DYNAMIC_PIP_CLASSES. Rows with smaller counts stay proportionally
	-- shorter but share the same pip size, keeping the bar compact.
	local pipWOverride = nil
	local targetInnerW = DYNAMIC_PIP_CLASSES[ avatarClassName() ]
	if targetInnerW then targetInnerW = math.floor( targetInnerW * _wScale() + 0.5 ) end
	if targetInnerW then
		local maxN = 0
		for _, varName in ipairs( vars ) do
			local info = infos[ varName ]
			if type( info ) == "table" and renderKind( varName ) ~= "bar" then
				local mv = (info.maxValue and info.maxValue > 0) and info.maxValue
				if mv and mv > maxN then maxN = mv end
			end
		end
		if maxN > 0 then
			local avail = targetInnerW - math.max( 0, maxN - 1 ) * PIP_GAP
			pipWOverride = math.max( 8, math.floor( avail / maxN ) )
		end
	end
	-- Filter out resources whose reader currently has no data — e.g.
	-- stalker arrows are absent until the player charges some — and
	-- accumulate Y so rows with different heights stack correctly.
	local nextY = PADDING
	for _, varName in ipairs( vars ) do
		local info = infos[ varName ]
		if type( info ) == "table" then
			local maxV = (info.maxValue and info.maxValue > 0) and info.maxValue
			if renderKind( varName ) == "bar" or maxV then
				local pipH = effPipH( varName )
				_rows[ varName ] = makeRow( varName, nextY, maxV or 5, pipWOverride )
				nextY = nextY + pipH + ROW_GAP
			end
		end
	end
end

local function fmtDamage( n )
	if n >= 1000000 then return string.format( "%.1fM", n / 1000000 ) end
	if n >= 1000    then return string.format( "%.1fK", n / 1000   ) end
	return tostring( n or 0 )
end

-- avatar.GetBarriersInfo returns a 0..BarriersCount-1 table where
-- BarriersCount IS the maximum number of barriers the avatar can hold
-- right now (engine reports inactive slots as entries with damage=0).
-- Normalise to a 1-indexed Lua list and return it alongside the slot
-- count so callers can use #list as the layout cap.
local function readBarriersList()
	local arr = avatar.GetBarriersInfo()
	if type( arr ) ~= "table" then return {} end
	local list = {}
	-- Engine indexes from 0; walk that range explicitly because ipairs
	-- starts at 1 and would skip arr[0].
	local i = 0
	while type( arr[ i ] ) == "table" do
		list[ i + 1 ] = arr[ i ]
		i = i + 1
	end
	-- Some engine builds use 1-indexed instead — fall back to ipairs if
	-- nothing was found at index 0.
	if #list == 0 then
		for _, e in ipairs( arr ) do
			if type( e ) == "table" then list[ #list + 1 ] = e end
		end
	end
	return list
end

local function destroyBarrierSlots()
	for _, s in ipairs( _barrierSlots ) do
		if s.timeText and s.timeText.IsValid and s.timeText:IsValid() then s.timeText:DestroyWidget() end
		if s.text     and s.text.IsValid     and s.text:IsValid()     then s.text:DestroyWidget() end
		if s.fill     and s.fill.IsValid     and s.fill:IsValid()     then s.fill:DestroyWidget() end
		if s.bar      and s.bar.IsValid      and s.bar:IsValid()      then s.bar:DestroyWidget() end
	end
	_barrierSlots = {}
end

local function ensureBarrierSlots()
	if #_barrierSlots >= N_BARRIER_SLOTS then return end
	if not wtClassBar then return end
	local pipTpl = wtClassBar:GetChildChecked( "ClassBarPip",  false )
	local txtTpl = wtClassBar:GetChildChecked( "ClassBarLine", false )
	if not pipTpl or not txtTpl then return end
	local pipDesc = pipTpl:GetWidgetDesc()
	local txtDesc = txtTpl:GetWidgetDesc()
	if not pipDesc or not txtDesc then return end
	while #_barrierSlots < N_BARRIER_SLOTS do
		local i   = #_barrierSlots + 1
		local bar = wtClassBar:CreateChildByDesc( pipDesc )
		if not (bar and bar.IsValid and bar:IsValid()) then break end
		bar:SetName("ClassBarBarrierSlot_" .. i)
		bar:SetBackgroundColor(BARRIERS_BG)
		bar:Show(false)
		local fill = bar:CreateChildByDesc( pipDesc )
		if fill and fill.IsValid and fill:IsValid() then
			fill:SetName("ClassBarBarrierFill_" .. i)
			fill:SetBackgroundColor(BARRIERS_FG)
		end
		local text = bar:CreateChildByDesc( txtDesc )
		if text and text.IsValid and text:IsValid() then
			text:SetName("ClassBarBarrierText_" .. i)
			text:SetPriority(30)  -- above the fill panel
			applyClassBarFont( text )
		end
		local timeText = bar:CreateChildByDesc( txtDesc )
		if timeText and timeText.IsValid and timeText:IsValid() then
			timeText:SetName("ClassBarBarrierTime_" .. i)
			timeText:SetPriority(30)
			applyClassBarFont( timeText )
		end
		_barrierSlots[ i ] = {
			bar = bar, fill = fill, text = text, timeText = timeText, slotW = 0,
		}
	end
end

-- Lay out the per-barrier row at posY=startY with the given width.
-- Returns vertical pixels consumed (0 if hidden).
--
-- Behaviour:
--   * Slot count = #avatar.GetBarriersInfo(), which the engine reports as
--     "max barriers the avatar can hold right now" (inactive slots come
--     back with damage=0 / remainingTimeMs=0).
--   * Active barriers are sorted ASC by remainingTimeMs and packed into
--     the leftmost slots — leftmost expires soonest. Reserved-but-empty
--     trailing slots show only the dim background so the row width is
--     stable regardless of how many barriers are currently up.
--   * Each slot's width = (full width - gaps) / slotCount, so the row
--     stretches to fill the bar.
--   * Fill fraction = remainingTimeMs / avatar.GetBarriersDelay() — the
--     engine reports the initial duration directly, so no per-slot peak
--     tracking is needed and "damage absorbed" updates that leave
--     remainingTimeMs unchanged just keep the bar shrinking smoothly.
local function refreshBarriers( barW, startY, rawList )
	if avatarClassName() ~= "PALADIN" then
		destroyBarrierSlots()
		return 0
	end
	-- rawList is the snapshot refreshClassBar already read for its hasBarriers
	-- probe; reuse it so avatar.GetBarriersInfo() (a C hop + list alloc) runs
	-- once per refresh, not twice. Direct callers pass nothing -> read our own.
	local raw = rawList or readBarriersList()
	local slotCount = math.min( #raw, N_BARRIER_SLOTS )
	if slotCount == 0 then
		for _, s in ipairs( _barrierSlots ) do
			if s.bar then s.bar:Show(false) end
		end
		return 0
	end

	-- Active list: only entries with damage > 0, sorted soonest-to-expire.
	local active = {}
	for _, e in ipairs( raw ) do
		if (e.damage or 0) > 0 then active[ #active + 1 ] = e end
	end
	if #active == 0 then
		for _, s in ipairs( _barrierSlots ) do
			if s.bar then s.bar:Show(false) end
		end
		return 0
	end
	table.sort( active, function( a, b )
		return (a.remainingTimeMs or 0) < (b.remainingTimeMs or 0)
	end )

	ensureBarrierSlots()
	local fullW = barW - PADDING * 2
	local slotW = math.floor( (fullW - (slotCount - 1) * SLOT_GAP) / slotCount )
	if slotW < 1 then slotW = 1 end
	local delay = barriersDelay()
	local now   = common.GetAbsTimeMs()  -- stamp slot.expiresAt for the native drain countdown
	-- Scale the barrier slot + text heights with the ClassBar height scale
	-- so the paladin barrier row grows in step with the pip rows above it.
	local slotH = math.max( 8, math.floor( BARRIER_SLOT_H * _hScale() + 0.5 ) )
	local textH = math.max( 6, math.floor( BARRIER_TEXT_H * _hScale() + 0.5 ) )

	for i = 1, N_BARRIER_SLOTS do
		local slot    = _barrierSlots[ i ]
		if not slot then break end
		local barrier = (i <= slotCount) and active[ i ] or nil
		if barrier and (barrier.damage or 0) > 0 then
			local cur = barrier.remainingTimeMs or 0
			slot.slotW = slotW
			local p = slot.bar:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = PADDING + (i - 1) * (slotW + SLOT_GAP), PADDING + (i - 1) * (slotW + SLOT_GAP)
				p.posY, p.highPosY = startY, startY
				p.sizeX, p.sizeY   = slotW,  slotH
				slot.bar:SetPlacementPlain(p)
			end
			slot.bar:Show(true)
			local frac   = math.max( 0, math.min( 1, cur / delay ) )
			local startW = math.floor( slotW * frac )
			if slot.fill then
				-- Native drain (pilot): seed the fill, then hand the shrink
				-- (current → 0 over the remaining time) to the engine instead of
				-- resizing it every 10Hz tick. refreshBarriers runs only on
				-- barriers events, so relaunching here re-syncs after an
				-- absorb/re-sort; a fresh ET_RESIZE auto-interrupts the prior one.
				local fp = slot.fill:GetPlacementPlain()
				if type( fp ) == "table" then
					fp.posX, fp.highPosX = 0, 0
					fp.posY, fp.highPosY = 0, 0
					fp.sizeX, fp.sizeY   = startW, slotH
					slot.fill:SetPlacementPlain(fp)
				end
				if cur > 0 and startW > 0 then
					slot.fill:PlayResizeEffect({ sizeX = startW }, { sizeX = 0 }, cur, EA_MONOTONOUS_INCREASE)
				else
					slot.fill:FinishResizeEffect()  -- stop; seeded startW holds
				end
				slot.fill:Show(frac > 0)
			end
			slot.expiresAt = (cur > 0) and (now + cur) or 0
			if slot.text then
				local tp = slot.text:GetPlacementPlain()
				if type( tp ) == "table" then
					tp.posX, tp.highPosX = 0, 0
					tp.posY, tp.highPosY = 0, 0
					tp.sizeX, tp.sizeY   = slotW, textH
					slot.text:SetPlacementPlain(tp)
				end
				slot.text:SetVal("text", userMods.ToWString( fmtDamage( barrier.damage ) ))
				slot.text:Show(true)
			end
			if slot.timeText then
				local tp = slot.timeText:GetPlacementPlain()
				if type( tp ) == "table" then
					tp.posX, tp.highPosX = 0, 0
					tp.posY, tp.highPosY = textH, textH
					tp.sizeX, tp.sizeY   = slotW, textH
					slot.timeText:SetPlacementPlain(tp)
				end
				local tts = string.format( "%.1f", math.max( 0, cur / 1000 ) )
				slot.lastTimeKey = math.floor( cur / 100 ) -- sync classBarOnFrameTick's countdown cache
				slot.timeText:SetVal("text", userMods.ToWString( tts ))
				slot.timeText:Show(true)
			end
		elseif i <= slotCount then
			-- Reserved layout slot but no active barrier — keep the dim
			-- background visible so the row width is stable.
			slot.slotW = slotW
			local p = slot.bar:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX, p.highPosX = PADDING + (i - 1) * (slotW + SLOT_GAP), PADDING + (i - 1) * (slotW + SLOT_GAP)
				p.posY, p.highPosY = startY, startY
				p.sizeX, p.sizeY   = slotW,  slotH
				slot.bar:SetPlacementPlain(p)
			end
			slot.bar:Show(true)
			if slot.fill then slot.fill:FinishResizeEffect(); slot.fill:Show(false) end
			if slot.text     then slot.text:Show(false) end
			if slot.timeText then slot.timeText:Show(false) end
			slot.expiresAt, slot.lastTimeKey = 0, nil -- slot hidden; reset countdown cache
		else
			if slot.bar  then slot.bar:Show(false) end
			if slot.fill then slot.fill:FinishResizeEffect() end
			slot.expiresAt, slot.lastTimeKey = 0, nil
		end
	end
	return slotH + ROW_GAP
end

-- Static tooltip text per resource — shown on hover when the active class
-- has that resource's bar active. Falls back silently when the locale
-- string is missing (older clients).
local TOOLTIP_TEXT_KEY = {
	DruidMana           = "MSG_CLASSBAR_MANA_TOOLTIP",
	StressManaType      = "MSG_CLASSBAR_STRESS_TOOLTIP",
	DemonRage           = "MSG_CLASSBAR_DEMON_RAGE_TOOLTIP",
	MaterielEnergyType  = "MSG_CLASSBAR_STALKER_TOOLTIP",
	EngineerOverheating = "MSG_CLASSBAR_HEAT_TOOLTIP",
	PriestFanaticism    = "MSG_CLASSBAR_FANATICISM_TOOLTIP",
	BloodPool           = "MSG_CLASSBAR_BLOOD_TOOLTIP",
}

local function tooltipTextFor( varName )
	local key = TOOLTIP_TEXT_KEY[ varName ]
	return key and L and L[ key ] or nil
end

function hideClassBarTooltip()
	if wtClassBarTooltip and wtClassBarTooltip.IsValid and wtClassBarTooltip:IsValid() then
		wtClassBarTooltip:Show(false)
	end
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
function showClassBarTooltip( text, x, y, values )
	if not wtClassBarTooltip or not wtClassBarTooltipText then return end
	if shouldShowTooltip and not shouldShowTooltip() then return end
	setMultilineSlots( wtClassBarTooltipText, text )
	if values then
		-- the size estimate below has to see the values too
		local lines, n = {}, 0
		for line in string.gmatch( text .. "\n", "([^\n]*)\n" ) do
			n = n + 1
			local v = values[ n ]
			if v and n <= CLASSBAR_TOOLTIP_SLOTS then
				wtClassBarTooltipText:SetVal("V" .. n, userMods.ToWString( v[ 1 ] ))
				wtClassBarTooltipText:SetClassVal(valueClassSlot( n ), v[ 2 ] or "ColorWhite")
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
	local textW, lineCount, lineH = estimateTextBlock( text, 13 )
	local tw = math.max( 200, math.min( 520, textW + 44 ) )
	local th = math.max(  50, math.min( 320, lineCount * lineH + 32 ) )

	local p = wtClassBarTooltip:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	local nx, ny = clampTooltipOnScreen( x, y, tw, th )
	p.posX, p.highPosX = nx, nx
	p.posY, p.highPosY = ny, ny
	p.sizeX = tw
	p.sizeY = th
	wtClassBarTooltip:SetPlacementPlain(p)
	wtClassBarTooltip:Show(true)
end

-- Generic tooltip with a coloured value on the title line + a plain
-- multi-line description below. Reuses the ClassBarTooltip widget the same
-- way showSimpleTooltipForVar does: L1 = white label, V1 = value wrapped in
-- <rs class="color"> (tinted via SetClassVal), L2..L8 = description lines.
-- `cssColor` is a named class from AllDefinedStyles (ColorRed / ColorGreen
-- / ColorWarmYellow / …). Used by PvpFlag for the war-flag hover.
function showStatusTooltip( label, value, cssColor, descText, x, y )
	if not wtClassBarTooltip or not wtClassBarTooltipText then return end
	if shouldShowTooltip and not shouldShowTooltip() then return end
	wtClassBarTooltipText:SetVal("L1", userMods.ToWString( label or "" ))
	wtClassBarTooltipText:SetVal("V1", userMods.ToWString( value or "" ))
	-- Title line is L1+V1; description fills L2.. (one slot per \n chunk).
	local lines = {}
	for line in string.gmatch( (descText or "") .. "\n", "([^\n]*)\n" ) do
		lines[ #lines + 1 ] = line
	end
	for i = 2, CLASSBAR_TOOLTIP_SLOTS do
		wtClassBarTooltipText:SetVal("L" .. i, userMods.ToWString( lines[ i - 1 ] or "" ))
	end
	clearValueSlots( wtClassBarTooltipText, 2 )
	wtClassBarTooltipText:SetClassVal("color", cssColor or "ColorWhite")
	local probe = (label or "") .. (value or "") .. "\n" .. (descText or "")
	local textW, lineCount, lineH = estimateTextBlock( probe, 13 )
	local tw = math.max( 200, math.min( 520, textW + 44 ) )
	local th = math.max(  50, math.min( 320, lineCount * lineH + 32 ) )
	local p = wtClassBarTooltip:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	local nx, ny = clampTooltipOnScreen( x, y, tw, th )
	p.posX, p.highPosX = nx, nx
	p.posY, p.highPosY = ny, ny
	p.sizeX, p.sizeY   = tw, th
	wtClassBarTooltip:SetPlacementPlain(p)
	wtClassBarTooltip:Show(true)
end

-- Compact one-liner tooltip used for resources without a preset
-- TOOLTIP_TEXT_KEY description (mage instabilities, paladin canons, …).
-- info.name is a WString (per FunctionAvatarGetVariableInfo) — Allods'
-- WString doesn't reliably support __concat with userMods.ToWString
-- results, so we round-trip through FromWString and rebuild one ToWString
-- for the whole line. Slot L1 carries the line; L2..L8 are cleared so a
-- previous multi-line tooltip doesn't bleed into the single-line view.
local function showSimpleTooltipForVar( varName, info, x, y )
	if not wtClassBarTooltip or not wtClassBarTooltipText then return end
	if shouldShowTooltip and not shouldShowTooltip() then return end
	if type( info ) ~= "table" or not info.name then return end
	local nameStr = (userMods.FromWString and userMods.FromWString( info.name )) or ""
	if nameStr == "" then return end
	local val  = info.value or 0
	local maxV = info.maxValue
	local label = nameStr .. ": "
	local value
	if maxV and maxV > 0 and renderKind( varName ) == "bar" then
		value = string.format( "%d / %d", val, maxV )
	else
		value = tostring( val )
	end
	-- L1 carries the white label; V1 is wrapped in <rs class="color"> so
	-- SetClassVal tints just the numeric tail in the bar's hue.
	wtClassBarTooltipText:SetVal("L1", userMods.ToWString( label ))
	wtClassBarTooltipText:SetVal("V1", userMods.ToWString( value ))
	for i = 2, CLASSBAR_TOOLTIP_SLOTS do
		wtClassBarTooltipText:SetVal("L" .. i, userMods.ToWString( "" ))
	end
	clearValueSlots( wtClassBarTooltipText, 2 )
	local cssColor = VAR_CSS_COLOR[ varName ] or "ColorWhite"
	wtClassBarTooltipText:SetClassVal("color", cssColor)
	-- Fixed compact size for the single-line case (room for ≈18 Cyrillic
	-- chars plus the value tail at 13px font). 56h leaves a descender pad
	-- below the line so glyphs like "у/р/щ" aren't clipped.
	local tw, th = 220, 56
	local p = wtClassBarTooltip:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	local nx, ny = clampTooltipOnScreen( x, y, tw, th )
	p.posX, p.highPosX = nx, nx
	p.posY, p.highPosY = ny, ny
	p.sizeX, p.sizeY   = tw, th
	wtClassBarTooltip:SetPlacementPlain(p)
	wtClassBarTooltip:Show(true)
end

-- Per-class chrome fallback: first variable with a richer multiline
-- TOOLTIP_TEXT_KEY entry. Used when the cursor is over bar padding/gaps
-- between pip rows — no specific row identified.
local function showChromeFallback( x, y )
	local vars = classBarVars()
	for _, varName in ipairs( vars ) do
		local txt = tooltipTextFor( varName )
		if txt then
			showClassBarTooltip( txt, x or 0, y or 0 )
			return
		end
	end
	hideClassBarTooltip()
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
local _activePipVar = nil

local function parsePipSender( sender )
	if type( sender ) ~= "string" then return nil end
	return string.match( sender, "^ClassBarPip_(.-)_%d+$" )
	    or string.match( sender, "^ClassBarBarFill_(.+)$" )
	    or string.match( sender, "^ClassBarBarBg_(.+)$" )
end

function OnReactionMuiClassBarPipHover( params )
	if muiTest and muiTest.class then return end
	if not params then return end
	if not params.active then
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
	local key = TOOLTIP_TEXT_KEY[ varName ]
	if key and L and L[ key ] then
		showClassBarTooltip( L[ key ], params.x or 0, params.y or 0 )
		return
	end
	local info = readResource( varName )
	if type( info ) == "table" and info.name then
		showSimpleTooltipForVar( varName, info, params.x or 0, params.y or 0 )
	else
		showChromeFallback( params.x or 0, params.y or 0 )
	end
end

-- Bar-level hover handler. Fires only when the cursor enters/leaves the
-- whole class-bar widget — used to show chrome fallback when the cursor
-- isn't over any pip, and to hide when the cursor exits the bar entirely.
function OnReactionMuiClassBarHover( params )
	if muiTest and muiTest.class then return end
	if not params then return end
	if not params.active then
		_activePipVar = nil
		hideClassBarTooltip()
		return
	end
	if _activePipVar then return end
	showChromeFallback( params.x or 0, params.y or 0 )
end

function bindClassBarTooltip()
	wtClassBarTooltip = mainForm and mainForm:GetChildChecked( "ClassBarTooltip", false )
	if not wtClassBarTooltip then return end
	wtClassBarTooltipText = wtClassBarTooltip:GetChildChecked( "ClassBarTooltipText", false )
	wtClassBarTooltip:SetBackgroundColor({ r = 0.05, g = 0.05, b = 0.05, a = 0.92 })
	wtClassBarTooltip:Show(false)
end

-- Background colour to match unit frames (settings.colors.groupBg, same as
-- PlayerGroup / TargetGroup chrome). Falls back to a near-identical
-- semi-transparent black if settings haven't loaded yet.
local function classBarBg()
	if settings and settings.colors and settings.colors.groupBg then
		return settings.colors.groupBg
	end
	return { r = 0, g = 0, b = 0, a = 0.30 }
end

function bindClassBar()
	if not wtClassBar then return end
	-- Hide the XDB-declared template children — Lua-built clones will replace
	-- them at refresh time.
	local pipTpl = wtClassBar:GetChildChecked( "ClassBarPip", false )
	if pipTpl then pipTpl:Show(false) end
	local lineTpl = wtClassBar:GetChildChecked( "ClassBarLine", false )
	if lineTpl then lineTpl:Show(false) end
	-- Optional MainFrame 9-slice chrome behind the bar contents (default off).
	wtClassBarChrome = wtClassBar:GetChildChecked( "ClassBarChrome", false )
	wtClassBar:SetBackgroundColor(classBarBg())
	wtClassBar:Show(false)
end

function refreshClassBar() -- luacheck: ignore 561 (docs/lua-exceptions.md#9)
	if muiTest and muiTest.class then muiTest.class.now = common.GetAbsTimeMs() end
	if not wtClassBar then return end
	-- Respect the all-UI hide (cinematics / EVENT_INTERFACE_TOGGLE). Class
	-- resource events keep firing during a cutscene; without this guard they'd
	-- re-show the bar that OnInterfaceToggle just hid.
	if uiHidden then wtClassBar:Show(false); return end
	local vars  = classBarVars()
	local cls   = avatarClassName()
	-- hasBarriers needs at least one ACTIVE entry (damage > 0). The raw
	-- list always reports max-slot count even when nothing's up.
	local hasBarriers  = false
	local barriersList = nil
	if cls == "PALADIN" then
		barriersList = readBarriersList()
		for _, e in ipairs( barriersList ) do
			if (e.damage or 0) > 0 then hasBarriers = true; break end
		end
	end
	-- Decide whether to rebuild rows. We rebuild on count change (spec swap
	-- or a previously-empty resource gaining data) or maxValue change
	-- (talent boost) for pip rows. Bar rows are singletons whose layout
	-- doesn't depend on maxValue.
	local needsRebuild = false
	-- A pip-size or font-size change (settings stepper) resizes every pip /
	-- text widget, so the existing widgets must be recreated — refresh alone
	-- keeps their old dimensions. Track the last-applied dims and force a
	-- rebuild on change; also drop the barrier slots so their text re-formats.
	local wS, hS, fS = _wScale(), _hScale(), _fontSize()
	if _lastWScale ~= wS or _lastHScale ~= hS or _lastFontSize ~= fS then
		needsRebuild = true
		destroyBarrierSlots()
		_lastWScale, _lastHScale, _lastFontSize = wS, hS, fS
	end
	local existing = 0
	for _ in pairs( _rows ) do existing = existing + 1 end
	-- Read each active var's resource info exactly once per refresh. Was 2-3x:
	-- the active-count scan, the maxValue-change check and the paint pass each
	-- called readResource. The synthetic readers are the costly ones
	-- (PriestFanaticism = 2x GetVariableInfo, StalkerArrows = GetStalkerCartridge),
	-- so caching their result -- not the raw C call -- is what pays off.
	local infos = {}
	for _, varName in ipairs( vars ) do
		infos[ varName ] = readResource( varName )
	end
	lastDruidMana = infos.DruidMana
	-- Active count = vars that currently produce data. Filtered-out vars
	-- (e.g. stalker cartridges before any charge) shouldn't be counted.
	local activeCount = 0
	for _, varName in ipairs( vars ) do
		local info = infos[ varName ]
		if type( info ) == "table" then
			if renderKind( varName ) == "bar" or (info.maxValue and info.maxValue > 0) then
				activeCount = activeCount + 1
			end
		end
	end
	if activeCount == 0 and not hasBarriers then
		destroyBarrierSlots()
		for varName, row in pairs( _rows ) do
			destroyRow( row )
			_rows[ varName ] = nil
		end
		wtClassBar:Show(false)
		return
	end
	if existing ~= activeCount then
		needsRebuild = true
	else
		for _, varName in ipairs( vars ) do
			local row = _rows[ varName ]
			if row and renderKind( varName ) == "pips" then
				local info = infos[ varName ]
				local maxV = (type( info ) == "table" and info.maxValue) or 0
				if row.maxValue ~= maxV then needsRebuild = true; break end
			end
		end
	end
	if needsRebuild then rebuildAllRows( vars, infos ) end

	-- Resize the bar to fit the widest row (+ padding + barriers row).
	-- Each pip row computes its own width from row.pipW × pip count, since
	-- some classes (stalker) override pipW for narrow strip-style segments.
	local maxRowW = 0
	for _, row in pairs( _rows ) do
		if row and row.pips and #row.pips > 0 then
			local pipW = row.pipW or effPipW( nil )
			local rowW = #row.pips * pipW + math.max( 0, #row.pips - 1 ) * PIP_GAP
			-- Account for group gaps if the row has them.
			if (row.groupSize or 0) > 0 and (row.groupGap or 0) > 0 then
				local groupBoundaries = math.max( 0, math.floor( (#row.pips - 1) / row.groupSize ) )
				rowW = rowW + groupBoundaries * row.groupGap
			end
			if rowW > maxRowW then maxRowW = rowW end
		end
	end
	-- Bar-kind rows + barriers each occupy a full row width; reserve at
	-- least 3 default-width cells of pip-space if no pip row exists.
	local hasBarRow = false
	for _, row in pairs( _rows ) do
		if row and row.kind == "bar" then hasBarRow = true; break end
	end
	if (hasBarriers or hasBarRow) and maxRowW == 0 then
		maxRowW = 3 * effPipW( nil ) + 2 * PIP_GAP
	end
	local needW    = PADDING * 2 + maxRowW
	-- Sum each rendered row's actual pipH so heterogeneous-height rows
	-- (e.g. stalker's 10px arrow strip alongside a 18px materiel row)
	-- get correct vertical reservation.
	local rowCount, pipsH = 0, 0
	for _, row in pairs( _rows ) do
		if row then
			rowCount = rowCount + 1
			pipsH    = pipsH + (row.pipH or effPipH( nil ))
		end
	end
	if rowCount > 0 then pipsH = pipsH + (rowCount - 1) * ROW_GAP end
	local needH    = PADDING * 2 + pipsH
	local fullW    = needW - PADDING * 2

	-- Paint each row from its current value.
	for _, varName in ipairs( vars ) do
		local row  = _rows[ varName ]
		local info = infos[ varName ]
		if row and row.kind == "bar" then
			if varName == "DruidMana" then
				-- The colour picker edits its table in place.
				local c = settings.colors.mpMana
				local old = row.color
				if old.r ~= c.r or old.g ~= c.g or old.b ~= c.b or old.a ~= c.a then
					row.color = { r = c.r, g = c.g, b = c.b, a = c.a }
					row.barBg:SetBackgroundColor(fadedColor( c ))
					if row.barFill then row.barFill:SetBackgroundColor(c) end
				end
			end
			paintBarRow( row, info, fullW )
		else
			local val = (type( info ) == "table" and info.value) or 0
			paintRow( row, val )
		end
	end

	-- Barriers row goes below the last pip row; grow bar height to fit it.
	local barriersStartY = PADDING + pipsH + (rowCount > 0 and ROW_GAP or 0)
	local barriersH      = refreshBarriers( needW, barriersStartY, barriersList )
	needH = needH + barriersH

	if _lastNeedW ~= needW or _lastNeedH ~= needH then
		local p = wtClassBar:GetPlacementPlain()
		if type( p ) == "table" and (p.sizeX ~= needW or p.sizeY ~= needH) then
			p.sizeX, p.sizeY = needW, needH
			wtClassBar:SetPlacementPlain(p)
		end
		_lastNeedW, _lastNeedH = needW, needH
	end

	-- Toggle chrome layer + adjust the bar's flat backdrop so they don't
	-- both render at full alpha.
	if wtClassBarChrome and wtClassBarChrome.IsValid and wtClassBarChrome:IsValid() then
		local chromeOn = settings and settings.classBarChrome
		wtClassBarChrome:Show(chromeOn and true or false)
		local bg = chromeOn and { r = 0, g = 0, b = 0, a = 0 } or classBarBg()
		wtClassBar:SetBackgroundColor(bg)
	end

	wtClassBar:Show(true)
	if assertReactorLocked then assertReactorLocked( wtClassBar ) end
end

-- The avatar variables any class bar reads: every CLASS_VARS name, plus the
-- two the priest's synthetic fanaticism is built from. Built once.
local _barVars = { PriestFaith = true, PriestZeal = true }
for _, names in pairs( CLASS_VARS ) do
	for _, name in ipairs( names ) do _barVars[ name ] = true end
end

-- EVENT_VARIABLE_VALUE_CHANGED params: { id, sysName, delta }. It fires for
-- every game-design variable of the avatar, not only the class resources; a
-- change of one no bar reads repaints nothing (a full refreshClassBar re-read
-- and re-laid out the whole bar for it). Without a sysName, refresh anyway.
function OnVariableValueChanged( params )
	if _classCache == "DRUID" then return end
	if settings and settings.npClassResources then npUpdateResource() end
	local name = params and params.sysName
	if name ~= nil and not _barVars[ name ] then return end
	refreshClassBar()
end

-- EVENT_AVATAR_BARRIERS_CHANGED has no params; just re-read GetBarriersInfo
-- and let refreshClassBar re-layout. Cheap enough to do every barriers tick.
function OnAvatarBarriersChanged( _params )
	refreshClassBar()
end

-- EVENT_TALENTS_CHANGED: spec changed — variable set + maxValues may shift.
-- Force a full rebuild on next refresh.
function OnTalentsChanged( _params )
	for varName, row in pairs( _rows ) do
		destroyRow( row )
		_rows[ varName ] = nil
	end
	refreshClassBar()
end

-- Lightweight tick called from Init.lua's OnFrame: only updates each visible
-- slot's fill width based on remainingTimeMs / avatar.GetBarriersDelay().
-- Skips full bar layout. Throttled to ~10Hz, which is smooth enough for the
-- shrinking-bar visual without being expensive.
local _classBarTickMs = 0
local CLASSBAR_TICK_MS = 100
function classBarOnFrameTick( timeMs )
	if not _barrierSlots[ 1 ] then return end
	if avatarClassName() ~= "PALADIN" then return end
	if (timeMs - _classBarTickMs) < CLASSBAR_TICK_MS then return end
	_classBarTickMs = timeMs
	-- The fill width now drains in the engine (PlayResizeEffect set up in
	-- refreshBarriers); this tick only advances each active slot's "%.1f"
	-- countdown from the stored expiresAt — no engine reads, no fill writes,
	-- no per-tick sort (barrier order is stable between barriers events).
	local now = common.GetAbsTimeMs()
	for i = 1, #_barrierSlots do
		local slot = _barrierSlots[ i ]
		if slot and (slot.expiresAt or 0) > 0
		and slot.timeText and slot.timeText.IsValid and slot.timeText:IsValid() then
			local rem = slot.expiresAt - now
			if rem < 0 then rem = 0 end
			local key = math.floor( rem / 100 )
			if slot.lastTimeKey ~= key then
				slot.lastTimeKey = key
				slot.timeText:SetVal("text", userMods.ToWString( string.format( "%.1f", rem / 1000 ) ))
			end
		end
	end
end

-- Called from OnAvatarCreated in Init.lua so the cache and the bar pick up
-- the freshly-loaded character.
function refreshClassBarOnAvatarCreated()
	_classCache, lastDruidMana = nil, nil
	if syncPlayerManaEvent then syncPlayerManaEvent( roleFrame( "player" ), avatarClassName() ) end
	for varName, row in pairs( _rows ) do
		destroyRow( row )
		_rows[ varName ] = nil
	end
	destroyBarrierSlots()
	refreshClassBar()
end
