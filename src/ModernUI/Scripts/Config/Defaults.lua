-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

-- Settings without editor rows, including legacy fields needed by migrations.
-- Options/Schema fills in the remaining defaults from the editor declarations.

Config.schema.defaults = {
	version  = Config.CURRENT_SETTINGS_VERSION,
	barWidth = 300,
	classPanels = { BARD = { tracker = {} } },

	auraBarPlayerAbbrevLen    = 18,
	auraBarPlayerPriority     = {},
	auraBarTargetAbbrevLen    = 18,
	auraBarTargetPriority     = {},
	castLatency     = true,  -- ElvUI-style network-lag overlay on player castbar

	npStockBarsPrev = {},        -- legacy stash of the retired game-option
	                             -- mechanism; restored once, then stays empty

	bagsEnabled          = false,  -- experimental: our own bag window, no settings row, /mui bags
	bankEnabled          = true,   -- experimental: our bank window too (only with bagsEnabled)
	bagsSplit            = true,   -- every pocket on its own rows, titled
	bagsSplitSpacing     = 5,   bankSplitSpacing = 5,
	bagsReverseSlots     = false,  -- fill from the last slot
	bagsQuestColors      = true,   -- quest items get their own rim
	bagsNewItemGlow      = true,   -- mark looted items until hovered
	bagsItemLevel        = true,   -- level on wearable items
	bagsItemLevelThreshold = 1,    -- ...from this level up
	bagsCountFontSize    = 10,
	bagsItemLevelFontSize = 10,
	bagsShowCurrencies   = true,
	bagsClearSearchOnClose = false,

	portraits3D       = false, -- legacy global toggle, replaced by per-role flags below (kept for migration)
	portraits3DTune   = {},    -- raceKey -> { scale, posZ } overrides applied per unit race in 3D portraits
	installCompleted  = false, -- false = show install wizard once on first run
	ownDebuffsLarger = true,  -- enlarge debuffs cast by player on the target frame
	framesLocked    = true,   -- when true, all draggable UI frames are locked; toggle via /mui lock
	fixGridSize     = 64,     -- grid-line spacing in px (Fixators overlay)
	fixLineWidth    = 1,      -- grid-line stroke width in px
	fixSticky       = true,
	fixSnapDist     = 8,      -- snap radius in px

	colors = {
		auraBarBg    = { r = 0.00, g = 0.00, b = 0.00, a = 0.15 },
		expFill      = { r = 0.00, g = 0.40, b = 1.00, a = 0.90 },
		expRested    = { r = 1.00, g = 0.00, b = 1.00, a = 0.45 },
		repFill      = { r = 0.55, g = 0.35, b = 0.85, a = 0.90 },
		sparkFill    = { r = 0.20, g = 0.80, b = 0.85, a = 0.90 },
		dataBarBg    = { r = 0.10, g = 0.10, b = 0.10, a = 0.80 },
		castLatency  = { r = 0.69, g = 0.31, b = 0.31, a = 0.75 },

		bagQuestItem    = { r = 0.90, g = 0.30, b = 0.30, a = 1.00 },
		bagQuestStarter = { r = 1.00, g = 0.96, b = 0.41, a = 1.00 },
		bagNewGlow      = { r = 1.00, g = 0.82, b = 0.00, a = 0.80 },
	},

	classColors = {
		BARD        = { r =  51/255, g = 230/255, b = 230/255, a = 1 },
		DRUID       = { r = 255/255, g = 118/255, b =  60/255, a = 1 },
		ENGINEER    = { r = 127/255, g = 128/255, b = 178/255, a = 1 },
		MAGE        = { r = 126/255, g = 159/255, b = 255/255, a = 1 },
		NECROMANCER = { r = 208/255, g =  69/255, b =  75/255, a = 1 },
		PALADIN     = { r = 207/255, g = 220/255, b = 155/255, a = 1 },
		PRIEST      = { r = 255/255, g = 207/255, b = 123/255, a = 1 },
		PSIONIC     = { r = 221/255, g = 123/255, b = 245/255, a = 1 },
		STALKER     = { r = 150/255, g = 204/255, b =  86/255, a = 1 },
		WARRIOR     = { r = 143/255, g = 119/255, b =  75/255, a = 1 },
		WARLOCK     = { r = 125/255, g = 101/255, b = 219/255, a = 1 },
	},
}

-- The flat keys are part of the v77 profile and MUI-NP-1 contracts.
NP.types, NP.prefixes, NP.prefixByType = {}, {}, {}
local function plateType( kind, prefix, enabled, nameOnly, health )
	local np = E.Nameplates
	np.types[ #np.types + 1 ] = kind
	np.prefixes[ #np.prefixes + 1 ] = prefix
	np.prefixByType[ kind ] = prefix
	for field, value in pairs( {
		NameSize = 16, CustomSize = false, NameTint = "auto", Uppercase = false, NameBackdrop = false,
		NameBackdropWidth = "text", CenterLongNames = kind == "ENEMY_NPC",
		Enabled = enabled, HealthText = health, NameOnly = nameOnly,
		Width = nameOnly and 90 or 110, BarHeight = 12, Range = 0, Cap = 0, Auras = true,
	} ) do Config.schema.defaults[ prefix .. field ] = value end
end

plateType( "ENEMY_NPC", "npEnemyNpc", true, false, "percent" )
plateType( "NEUTRAL_NPC", "npNeutralNpc", true, false, "none" )
plateType( "FRIENDLY_NPC", "npFriendlyNpc", false, true, "none" )
plateType( "ENEMY_PLAYER", "npEnemyPlayer", true, false, "percent" )
plateType( "FRIENDLY_PLAYER", "npFriendlyPlayer", true, true, "none" )
