-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local TestMode = E.TestMode

local Config = E.Config
ClassBar.CLASS_VARS = Config.classResources

-- Filled-pip color per variable. Empty pips draw the same hue with low alpha.
ClassBar.VAR_COLOR = {
	LightCanon            = { r = 1.00, g = 0.80, b = 0.20, a = 0.95 },  -- gold
	PurityCanon           = { r = 0.30, g = 0.85, b = 1.00, a = 0.95 },  -- cyan
	MageFireInstability   = { r = 1.00, g = 0.40, b = 0.20, a = 0.95 },
	MageIceInstability    = { r = 0.40, g = 0.70, b = 1.00, a = 0.95 },
	MageEnergyInstability = { r = 0.85, g = 0.30, b = 1.00, a = 0.95 },
	PriestFaith           = { r = 1.00, g = 1.00, b = 0.85, a = 0.95 },
	PriestZeal            = { r = 1.00, g = 0.65, b = 0.20, a = 0.95 },
	WarriorCombatAdvantage = { r = 1.00, g = 0.55, b = 0.15, a = 0.95 },
	WarriorDamagePool     = { r = 0.92, g = 0.20, b = 0.16, a = 0.95 },
	StalkerWounds         = { r = 0.92, g = 0.25, b = 0.13, a = 0.95 },
	Barriers              = { r = 1.00, g = 0.80, b = 0.20, a = 0.95 },
	EngineerCooling       = { r = 0.30, g = 0.65, b = 1.00, a = 0.95 },
	BloodPool             = { r = 0.85, g = 0.10, b = 0.10, a = 0.95 },
	DemonRage             = { r = 0.55, g = 0.10, b = 0.85, a = 0.95 },
	Drive                 = { r = 0.20, g = 0.95, b = 0.55, a = 0.95 },
	EngineerOverheating   = { r = 1.00, g = 0.55, b = 0.10, a = 0.95 },
	PsionicContacts       = { r = 0.65, g = 0.30, b = 0.95, a = 0.95 },
	StressManaType        = { r = 0.85, g = 0.55, b = 0.85, a = 0.95 },
	StalkerArrows         = { r = 0.20, g = 0.70, b = 0.40, a = 0.95 },
	MaterielEnergyType    = { r = 0.20, g = 0.95, b = 0.55, a = 0.95 },
}

function ClassBar.ResourceColor( class, name )
	local panel = Config.ClassPanel( class )
	local custom = panel and panel.colors and panel.colors[ name ]
	if custom then return custom end
	if name == "DruidMana" then return Config.profile.colors.mpMana end
	return ClassBar.VAR_COLOR[ name ]
end

-- Tooltip-value CSS class per variable. The tooltip format file wraps
-- the value slot in <rs class="color">, so widget:SetClassVal("color",
-- <name>) tints the numeric value while leaving the resource label
-- white. Only the 16 Color* selectors from AllDefinedStyles.WidgetCss
-- are valid here (ColorOrange/ColorGold/ColorPink/ColorCyan don't
-- exist — see widget gotchas reference). Each entry maps the closest
-- approved hue to the bar's RGB fill colour above.
ClassBar.VAR_CSS_COLOR = {
	LightCanon            = "ColorWarmYellow",
	PurityCanon           = "ColorCian",
	MageFireInstability   = "ColorWarmRed",
	MageIceInstability    = "ColorCian",
	MageEnergyInstability = "ColorMagenta",
	PriestFaith           = "ColorLightBeige",
	PriestZeal            = "ColorWarmYellow",
	WarriorCombatAdvantage = "ColorWarmYellow",
	WarriorDamagePool     = "ColorRed",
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
ClassBar.resources, ClassBar.variableIds = {}, {}

-- REMOVED supplies only an id. Remember the sources of synthetic resources too.
local function readVariable( name )
	local info = avatar.GetVariableInfo( name )
	ClassBar.variableIds[ name ] = info and info.id
	return info
end

local SYNTHETIC_READERS = {
	DruidMana = function()
		local id = avatar.GetId()
		if not id or not object.IsExist( id ) or object.GetManaType( id ) ~= MANA_TYPE_MANA then return end
		local m = object.GetManaInfo( id )
		if m and type( m.value ) == "number" and type( m.limit ) == "number" and m.limit > 0 then
			return { value = m.value, maxValue = m.limit, sysName = "DruidMana" }
		end
	end,
	WarriorDamagePool = function()
		local pool = avatar.GetWarriorDamagePoolInfo()
		if pool then return { value = tonumber( pool.value ), maxValue = tonumber( pool.limit ) } end
	end,
	BloodPool = function()
		local blood = readVariable( "BloodPool" )
		if blood and (blood.maxValue or 0) > 0 then return blood end
		return avatar.GetNecromancerBloodPool()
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

local testMax = {
	DruidMana = 100, StressManaType = 100, DemonRage = 100, EngineerOverheating = 100,
	MaterielEnergyType = 25, BloodPool = 10, PriestZeal = 5, Drive = 5, StalkerArrows = 8,
	WarriorCombatAdvantage = 100, WarriorDamagePool = 5000,
}
ClassBar.timed = { PALADIN = "Barriers", PSIONIC = "PsionicContacts" }

local function demo( name, now )
	local limit = testMax[ name ] or 3
	local pct = TestMode.MuiTestPercent( now, #name )
	local min = name == "EngineerOverheating" and -limit or 0
	return { sysName = name, minValue = min, maxValue = limit,
		value = min + math.floor( (limit - min) * pct / 100 + 0.5 ) }
end

function ClassBar.ReadResources( class, preview, keepWounds )
	local infos = {}
	for _, name in ipairs( ClassBar.CLASS_VARS[ class ] or {} ) do
		if name == "StalkerWounds" then
			if keepWounds then infos[ name ] = ClassBar.resources[ name ]
			else infos[ name ] = ClassBar.ReadWounds( preview ) end
		elseif name == ClassBar.timed[ class ] then
			infos[ name ] = ClassBar.ReadTimers( name, preview )
		else
			local reader = SYNTHETIC_READERS[ name ] or readVariable
			local info
			if preview then info = demo( name, preview.now ) else info = reader( name ) end
			if type( info ) == "table" and type( info.value ) == "number"
				and type( info.maxValue ) == "number" and info.maxValue > 0 then
				infos[ name ] = info
			end
		end
	end
	return infos
end

-- Per-variable rendering style. Default = "pips" (one filled square per
-- stack). "bar" = single wide gradient with fill width = value / maxValue
-- and a centred numeric overlay — used for continuous resources like
-- psionic stress where individual stacks aren't meaningful.
local VAR_RENDER_KIND = {
	StalkerWounds = "timeline",
	WarriorCombatAdvantage = "bar",
	WarriorDamagePool = "bar",
	StalkerArrows = "bar",
	DruidMana           = "bar",
	StressManaType      = "bar",
	DemonRage           = "bar",
	MaterielEnergyType  = "bar",
	EngineerOverheating = "bar",
}
function ClassBar.RenderKind( varName, limit )
	if limit and limit > ClassBar.MAX_PIPS then return "bar" end
	return VAR_RENDER_KIND[ varName ] or "pips"
end

-- Bar separator positions. Either a number N (split into N equal parts ⇒
-- N-1 dividers) or a list of fractions in (0, 1) for non-equal splits.
-- Stress: dividers at 50% and 80% reflect the stock-described thresholds
-- (slow-decay band 51..80 vs combat-locked 81..100).
ClassBar.VAR_BAR_SEGMENTS = {
	StressManaType     = { 0.5, 0.8 },
}

ClassBar.PIP_W, ClassBar.PIP_H   = 80, 18
ClassBar.SMOOTH_FILL_MS = 200  -- value-driven bar-row fill ease; matches Bars.lua smoothbars
ClassBar.PIP_GAP        = 2
ClassBar.ROW_GAP        = 2
ClassBar.EMPTY_ALPHA    = 0.18
ClassBar.MAX_PIPS       = 32  -- larger pools use a continuous bar

-- Keep long rows within a multiple of the configured segment width.
ClassBar.DYNAMIC_PIP_CLASSES = {
	MAGE        = math.floor( 2.5 * ClassBar.PIP_W ),
	NECROMANCER = 2 * ClassBar.PIP_W,
	BARD        = 3 * ClassBar.PIP_W,
	PRIEST      = 3 * ClassBar.PIP_W,
}
ClassBar.PADDING = 4
ClassBar.SLOT_GAP = 2
ClassBar.BARRIER_TEXT_H = 14
ClassBar._barrierSlots = {}
