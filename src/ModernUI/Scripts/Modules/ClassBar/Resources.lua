-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local TestMode = E.TestMode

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
ClassBar.CLASS_VARS = {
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
ClassBar.VAR_COLOR = {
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
ClassBar.VAR_COLOR_NEG = {
	EngineerOverheating = { r = 0.30, g = 0.65, b = 1.00, a = 0.95 },
}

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
		local f = readVariable( "PriestFaith" )
		local z = readVariable( "PriestZeal" )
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
function ClassBar.ReadResource( name )
	if TestMode.active and TestMode.active.class then
		local limit = testMax[ name ] or 3
		local value = TestMode.MuiTestPercent( TestMode.active.class.now, #name )
		return { sysName = name, maxValue = limit, value = math.floor( limit * value / 100 + 0.5 ) }
	end
	local r = SYNTHETIC_READERS[ name ]
	if r then return r() end
	return readVariable( name )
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
function ClassBar.RenderKind( varName )
	return VAR_RENDER_KIND[ varName ] or "pips"
end

-- Bar separator positions. Either a number N (split into N equal parts ⇒
-- N-1 dividers) or a list of fractions in (0, 1) for non-equal splits.
-- Stress: dividers at 50% and 80% reflect the stock-described thresholds
-- (slow-decay band 51..80 vs combat-locked 81..100).
ClassBar.VAR_BAR_SEGMENTS = {
	StressManaType     = { 0.5, 0.8 },
	MaterielEnergyType = 25,  -- stalker cartridge belt: 25 equal segments
}

ClassBar.PIP_W, ClassBar.PIP_H   = 80, 18
ClassBar.SMOOTH_FILL_MS = 200  -- value-driven bar-row fill ease; matches Bars.lua smoothbars
ClassBar.PIP_GAP        = 2
ClassBar.ROW_GAP        = 2
ClassBar.EMPTY_ALPHA    = 0.18
ClassBar.MAX_PIPS       = 32  -- safety cap; stalker arrows go up to ~25

-- Classes whose bar renders at a fixed target inner width (px) instead of
-- pipCount × pip-width. Two reasons: (1) pip counts that would be unwieldy at
-- the default 80px pip — mage stacks three instability rows, necromancer's
-- blood pool grows to 15 droplets — get shrunk to fit; (2) bard / warrior are
-- pinned to the paladin canon bar's length (3 segments × 80 = 240px) so the
-- short single-stack bars don't look stunted next to it — the fit routine
-- shrinks warrior's 5 pips and stretches bard's drive pips to the same width.
ClassBar.DYNAMIC_PIP_CLASSES = {
	MAGE        = math.floor( 2.5 * ClassBar.PIP_W ),  -- ~200px, three instability rows
	NECROMANCER = math.floor( 2.0 * ClassBar.PIP_W ),  -- ~160px, 10–15 BloodPool pips
	BARD        = 3 * ClassBar.PIP_W,  -- 240px, match the paladin canon bar length
	WARRIOR     = 3 * ClassBar.PIP_W,  -- 240px, match the paladin canon bar length
}
ClassBar.PADDING        = 4   -- inner padding of the bar

-- Optional per-variable pip dimensions. Wide stacks (canons, faith) use
-- the defaults; the stalker arrow belt is narrow + short so its 25
-- segments stay visually compact (matches the stock cartridge widget).
ClassBar.VAR_PIP_W = {
	StalkerArrows    = 8,
	PriestFanaticism = 18,
}
ClassBar.VAR_PIP_H = {
	StalkerArrows    = 8,
	PriestFanaticism = 14,
}

-- Group N pips together with an extra gap between groups, so 15 priest
-- pips visually read as 5 bars × 3 segments without spawning N child
-- containers.
ClassBar.VAR_PIP_GROUP_SIZE = {
	PriestFanaticism = 3,
}
ClassBar.VAR_PIP_GROUP_GAP = {
	PriestFanaticism = 6,
}

-- Paladin barriers: one slot per active barrier (cap N_BARRIER_SLOTS).
-- Each slot is a darkened bar with an inner "fill" panel whose width
-- shrinks from 100% to 0% as the barrier's remainingTimeMs ticks down,
-- plus a centred numeric label showing the damage absorbable in that
-- specific barrier (formatted like 17K / 1.7M).
ClassBar.N_BARRIER_SLOTS = 5
ClassBar.SLOT_GAP        = 2
-- Slot rows are tall enough to fit two stacked text lines (damage on top,
-- remaining seconds below). Pip height is reused via this var inside the
-- slot.bar / slot.fill placement.
ClassBar.BARRIER_SLOT_H  = 28
ClassBar.BARRIER_TEXT_H  = 14
ClassBar.BARRIERS_BG     = { r = 0.30, g = 0.20, b = 0.05, a = 0.55 }
ClassBar.BARRIERS_FG     = { r = 1.00, g = 0.80, b = 0.20, a = 0.95 }

-- _barrierSlots[i] = { bar, fill, text, slotW }. Fill width is computed as
-- remainingTimeMs / avatar.GetBarriersDelay() (the engine-reported initial
-- duration), so no per-slot peak tracking is needed.
ClassBar._barrierSlots   = {}

-- Cached initial-duration denominator. Refreshed each refreshBarriers call;
-- a fallback is used if the engine returns nil/0 (rare).
function ClassBar.BarriersDelay()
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
