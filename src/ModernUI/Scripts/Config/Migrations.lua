-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Formatting = E.Formatting

local AURA_FIELDS = {
	"Max", "Height", "Width", "Spacing",
	"MinDuration", "MaxDuration",
	"Abbrev", "AbbrevLen", "ReverseFill",
	"SortMethod", "Whitelist", "Blacklist", "Priority",
}

-- Check each retired field against the setting it populates. A migration
-- can coerce a malformed source to a valid-looking default.
Config.legacyProfileAliases = {
	useStockTargetSel = { last = 7, target = "useStockTarget" },
	npShowNeutral = { last = 59, target = "npNeutralNpcEnabled" },
	npShowFriendly = { last = 59, target = "npFriendlyNpcEnabled" },
	npWidth = { last = 67, target = "npEnemyNpcWidth" },
	npBarHeight = { last = 67, target = "npEnemyNpcBarHeight" },
}
for _, suffix in ipairs( AURA_FIELDS ) do
	Config.legacyProfileAliases[ "auraBar" .. suffix ] = { last = 41, target = "auraBarPlayer" .. suffix }
end

Config.SETTINGS_MIGRATIONS = {
	[1] = function( s )
		if s.showParty == nil then s.showParty = true end
		s.colors = s.colors or {}
		if s.colors.farFill     == nil then s.colors.farFill     = { r = 0.40, g = 0.40, b = 0.50, a = 1.00 } end
		if s.colors.offlineFill == nil then s.colors.offlineFill = { r = 0.25, g = 0.25, b = 0.25, a = 1.00 } end
		s.version = 2
	end,
	[2] = function( s )
		if s.maxBuffs == nil then s.maxBuffs = 10 end
		s.version = 3
	end,
	[3] = function( s )
		if s.showThreat == nil then s.showThreat = true end
		s.colors = s.colors or {}
		if s.colors.threatHigh == nil then
			s.colors.threatHigh = { r = 0.90, g = 0.20, b = 0.20, a = 0.85 }
		end
		s.version = 4
	end,
	[4] = function( s )
		if s.useStockCastbar   == nil then s.useStockCastbar   = false end
		if s.useStockBuffs     == nil then s.useStockBuffs     = false end
		if s.useStockTargetSel == nil then s.useStockTargetSel = false end
		if s.useStockMinimap   == nil then s.useStockMinimap   = false end
		s.version = 5
	end,
	[5] = function( s )
		if s.useStockParty == nil then s.useStockParty = false end
		s.version = 6
	end,
	[6] = function( s )
		if s.useStockPlayer == nil then s.useStockPlayer = false end
		if s.useStockPet    == nil then s.useStockPet    = false end
		s.version = 7
	end,
	[7] = function( s )
		local old = s.useStockTargetSel
		if s.useStockTarget == nil then s.useStockTarget = old and true or false end
		if s.useStockToT    == nil then s.useStockToT    = old and true or false end
		s.useStockTargetSel = nil
		if s.useStockMount == nil then s.useStockMount = true end
		s.version = 8
	end,
	[8] = function( s )
		if s.loginMessage      == nil then s.loginMessage      = true end
		if s.decimalLength     == nil then s.decimalLength     = 0 end
		if s.numberPrefixStyle == nil then s.numberPrefixStyle = "METRIC" end
		if s.autoAcceptInvite  == nil then s.autoAcceptInvite  = false end
		s.version = 9
	end,
	[9] = function( s )
		if s.fontSize          == nil then s.fontSize          = 12 end
		if s.targetOnMouseDown == nil then s.targetOnMouseDown = true end
		if s.playerFrameW      == nil then s.playerFrameW      = s.barWidth or 300 end
		if s.targetFrameW      == nil then s.targetFrameW      = s.barWidth or 300 end
		if s.partyAlpha        == nil then s.partyAlpha        = 1.0 end
		if s.raidAlpha         == nil then s.raidAlpha         = 1.0 end
		if s.glowOnHover       == nil then s.glowOnHover       = true end
		if s.glowOnTarget      == nil then s.glowOnTarget      = true end
		if s.rangeFadeEnabled  == nil then s.rangeFadeEnabled  = true end
		if s.rangeFadeAlpha    == nil then s.rangeFadeAlpha    = 0.55 end
		s.version = 10
	end,
	[10] = function( s )
		if s.minimapSize          == nil then s.minimapSize          = 200 end
		if s.showMinimapFooter    == nil then s.showMinimapFooter    = true end
		if s.showMinimapPartyDots == nil then s.showMinimapPartyDots = true end
		if s.showMinimapPOI       == nil then s.showMinimapPOI       = true end
		if s.tooltipEnable        == nil then s.tooltipEnable        = true end
		if s.tooltipFadeOut       == nil then s.tooltipFadeOut       = true end
		s.version = 11
	end,
	[11] = function( s )
		if s.petFrameW == nil then s.petFrameW = 200 end
		if s.totFrameW == nil then s.totFrameW = 200 end
		if s.showPlayer == nil then s.showPlayer = true end
		s.version = 12
	end,
	[12] = function( s )
		-- One-shot: re-enable class colors for HP and Name (user-requested reset).
		s.classColorHP   = true
		s.classColorName = true
		s.version = 13
	end,
	[13] = function( s )
		if s.minimapTickMs == nil then s.minimapTickMs = 100 end
		s.version = 14
	end,
	[14] = function( s )
		-- One-shot: reset classColors to the Targeter palette imported in v15.
		-- Existing users get the new colours without losing other settings.
		s.classColors = Formatting.DeepCopy( Config.schema.defaults.classColors )
		s.version = 15
	end,
	[15] = function( s )
		if s.uiFontName  == nil then s.uiFontName  = "AllodsFantasy" end
		if s.uiFontScale == nil then s.uiFontScale = 1.0 end
		s.version = 16
	end,
	[16] = function( s )
		-- One-shot: revert classColors back to the original ModernUI palette
		-- (rolling back the Targeter palette imported in v15).
		s.classColors = Formatting.DeepCopy( Config.schema.defaults.classColors )
		s.version = 17
	end,
	[17] = function( s )
		if s.combatIndicator   == nil then s.combatIndicator   = true end
		if s.showLeaderMarker  == nil then s.showLeaderMarker  = true end
		if s.colors and s.colors.combatBg == nil then
			s.colors.combatBg = { r = 0.50, g = 0.10, b = 0.10, a = 0.55 }
		end
		s.version = 18
	end,
	[18] = function( s )
		if s.useStockRaid == nil then s.useStockRaid = false end
		s.version = 19
	end,
	[19] = function( s )
		if s.showAbsorb == nil then s.showAbsorb = true end
		s.colors = s.colors or {}
		if s.colors.absorb == nil then
			s.colors.absorb = { r = 1.00, g = 1.00, b = 0.00, a = 0.50 }
		end
		s.version = 20
	end,
	[20] = function( s )
		-- v20 shipped a desaturated yellow that blended into HP fill. Bump to
		-- the ElvUI default (pure yellow, 50% alpha) — but only for users who
		-- still have the v20 default; preserve any custom color.
		s.colors = s.colors or {}
		local c = s.colors.absorb
		if type( c ) == "table"
			and c.r == 0.95 and c.g == 0.95 and c.b == 0.55 and c.a == 0.55 then
			s.colors.absorb = { r = 1.00, g = 1.00, b = 0.00, a = 0.50 }
		end
		s.version = 21
	end,
	[21] = function( s )
		-- New ElvUI port: castbar Latency / SafeZone overlay on player frame.
		if s.castLatency == nil then s.castLatency = true end
		s.colors = s.colors or {}
		if s.colors.castLatency == nil then
			s.colors.castLatency = { r = 0.69, g = 0.31, b = 0.31, a = 0.75 }
		end
		s.version = 22
	end,
	[22] = function( s )
		-- New: enlarge target's debuffs that the player applied (own dispels
		-- on the target frame stand out from other players' debuffs).
		if s.ownDebuffsLarger == nil then s.ownDebuffsLarger = true end
		s.version = 23
	end,
	[23] = function( s )
		-- Lock all draggable frames by default; user opts in to drag via
		-- /mui lock. Existing users got accidentally-dragged frames before
		-- this change — keep their existing setting nil-coalesced to true
		-- so the new lock is on after upgrade.
		if s.framesLocked == nil then s.framesLocked = true end
		s.version = 24
	end,
	[24] = function( s )
		-- Fixators grid-overlay tunables.
		if s.fixGridSize  == nil then s.fixGridSize  = 64 end
		if s.fixLineWidth == nil then s.fixLineWidth = 1  end
		s.version = 25
	end,
	[25] = function( s )
		if s.classBarShowCount == nil then s.classBarShowCount = true end
		s.version = 26
	end,
	[26] = function( s )
		if s.classBarChrome == nil then s.classBarChrome = false end
		s.version = 27
	end,
	[27] = function( s )
		-- ElvUI-port settings: bar smoothing, font shadow toggle, hide tooltips in combat.
		if s.smoothbars          == nil then s.smoothbars          = true  end
		if s.uiFontShadow        == nil then s.uiFontShadow        = true  end
		if s.tooltipHideInCombat == nil then s.tooltipHideInCombat = false end
		s.version = 28
	end,
	[28] = function( s )
		-- Surface object.GetHealthInfo's isInvulnerable as a distinct HP fill colour.
		s.colors = s.colors or {}
		if s.colors.invulnerable == nil then
			s.colors.invulnerable = { r = 1.00, g = 0.92, b = 0.60, a = 1.00 }
		end
		s.version = 29
	end,
	[29] = function( s )
		if s.hpGradient == nil then s.hpGradient = false end
		s.version = 30
	end,
	[30] = function( s )
		if s.fixSticky   == nil then s.fixSticky   = true end
		if s.fixSnapDist == nil then s.fixSnapDist = 8    end
		s.version = 31
	end,
	[31] = function( s )
		if s.showPortraits == nil then s.showPortraits = false end
		s.version = 32
	end,
	[32] = function( s )
		if s.portraitSidePlayer == nil then s.portraitSidePlayer = "LEFT" end
		if s.portraitSideTarget == nil then s.portraitSideTarget = "LEFT" end
		s.version = 33
	end,
	[33] = function( s )
		if s.portraitSidePet == nil then s.portraitSidePet = "LEFT" end
		if s.portraitSideToT == nil then s.portraitSideToT = "LEFT" end
		s.version = 34
	end,
	[34] = function( s )
		if s.portraitSideParty == nil then s.portraitSideParty = "LEFT" end
		s.version = 35
	end,
	[35] = function( s )
		-- Carry the existing master toggle into the new per-group setting
		-- so users who already had portraits on don't lose their party
		-- portraits silently on update.
		if s.showPortraitsParty == nil then
			s.showPortraitsParty = s.showPortraits and true or false
		end
		s.version = 36
	end,
	[36] = function( s )
		if s.showLevel == nil then s.showLevel = true end
		s.version = 37
	end,
	[37] = function( s )
		if s.portraits3D == nil then s.portraits3D = false end
		s.version = 38
	end,
	[38] = function( s )
		if type( s.portraits3DTune ) ~= "table" then s.portraits3DTune = {} end
		s.version = 39
	end,
	[39] = function( s )
		-- Split the old global portraits3D toggle into per-role flags so
		-- users can enable the 3D effect for Player vs Target independently.
		-- Both inherit the old value so nothing changes for existing installs.
		local prev = s.portraits3D and true or false
		if s.portraits3DPlayer == nil then s.portraits3DPlayer = prev end
		if s.portraits3DTarget == nil then s.portraits3DTarget = prev end
		if s.portraits3DPlayerScale == nil then s.portraits3DPlayerScale = 4.0  end
		if s.portraits3DPlayerPosZ  == nil then s.portraits3DPlayerPosZ  = -6.0 end
		s.version = 40
	end,
	[40] = function( s )
		-- Existing users already have a configured setup — mark install as
		-- done so the wizard doesn't pop up for them on next launch. Brand-
		-- new installs hit the schema.defaults path (which has
		-- installCompleted = false) and see the wizard once.
		if s.installCompleted == nil then s.installCompleted = true end
		s.version = 41
	end,
	[41] = function( s )
		-- AuraBars tuneables fork into per-stack pairs. Carry every old
		-- auraBar<X> value into both auraBarPlayer<X> and auraBarTarget<X>
		-- so an existing install retains whatever the user had configured
		-- — they only need to retune one stack if they want them to differ.
		for _, suffix in ipairs( AURA_FIELDS ) do
			local old = s[ "auraBar" .. suffix ]
			if old ~= nil then
				if s[ "auraBarPlayer" .. suffix ] == nil then s[ "auraBarPlayer" .. suffix ] = old end
				if s[ "auraBarTarget" .. suffix ] == nil then s[ "auraBarTarget" .. suffix ] = old end
				s[ "auraBar" .. suffix ] = nil
			end
		end
		s.version = 42
	end,
	[42] = function( s )
		-- The three list-style aurabar fields (Whitelist / Blacklist /
		-- Priority) used to be comma-separated strings; they're now
		-- positional tables ({ "name1", "name2", … }) edited via the
		-- popup list editor. Migrate any existing string into a table by
		-- splitting on comma and trimming whitespace.
		local function _split( raw )
			local out = {}
			if type( raw ) ~= "string" or raw == "" then return out end
			for entry in string.gmatch( raw, "[^,]+" ) do
				local t = entry:gsub( "^%s+", "" ):gsub( "%s+$", "" )
				if t ~= "" then out[ #out + 1 ] = t end
			end
			return out
		end
		for _, side in ipairs( { "Player", "Target" } ) do
			for _, suffix in ipairs( { "Whitelist", "Blacklist", "Priority" } ) do
				local key = "auraBar" .. side .. suffix
				if type( s[ key ] ) == "string" then s[ key ] = _split( s[ key ] ) end
				if type( s[ key ] ) ~= "table"  then s[ key ] = {} end
			end
		end
		s.version = 43
	end,
	[43] = function( s )
		-- ClassBar pip dimensions (px) + text size (px). Defaults match the
		-- hard-coded PIP_W / PIP_H / ClassBarLine.txt baseline so the bar is
		-- unchanged at first migration.
		if type( s.classBarPipWidth )  ~= "number" then s.classBarPipWidth  = 80 end
		if type( s.classBarPipHeight ) ~= "number" then s.classBarPipHeight = 18 end
		if type( s.classBarFontSize )  ~= "number" then s.classBarFontSize  = 11 end
		s.version = 44
	end,
	[44] = function( s )
		-- War-flag status square per single-unit frame (default on).
		if s.showPlayerPvpFlag == nil then s.showPlayerPvpFlag = true end
		if s.showTargetPvpFlag == nil then s.showTargetPvpFlag = true end
		s.version = 45
	end,
	[45] = function( s )
		-- Icon buff/debuff slots per single-unit frame (default on).
		if s.showPlayerBuffs == nil then s.showPlayerBuffs = true end
		if s.showTargetBuffs == nil then s.showTargetBuffs = true end
		s.version = 46
	end,
	[46] = function( s )
		-- BardDrive-style buff tracker. Defaults populated by deepFillDefaults;
		-- this migration just bumps the version stamp so existing users keep
		-- the off-by-default state when they upgrade.
		if s.showBardBuffs == nil then s.showBardBuffs = false end
		s.version = 47
	end,
	[47] = function( s )
		-- Dim party/raid HP fill for unreachable members (Universe-style).
		if s.dimUnavailable      == nil then s.dimUnavailable      = true end
		if s.dimUnavailableAlpha == nil then s.dimUnavailableAlpha = 0.50 end
		s.version = 48
	end,
	[48] = function( s )
		-- Stock-minimap parity: SOS/spouse/quest markers + map opacity slider.
		if s.showMinimapSos    == nil then s.showMinimapSos    = true end
		if s.showMinimapSpouse == nil then s.showMinimapSpouse = true end
		if s.showMinimapQuests == nil then s.showMinimapQuests = true end
		if s.minimapMapAlpha   == nil then s.minimapMapAlpha   = 1.00 end
		s.version = 49
	end,
	[49] = function( s )
		-- Esc interrupts the player's cast (rank-3 lock in Esc.lua).
		if s.interruptCastOnEsc == nil then s.interruptCastOnEsc = true end
		s.version = 50
	end,
	[50] = function( s )
		-- DataBars: experience / reputation / spark progress bars (Tier 1).
		if s.showExpBar        == nil then s.showExpBar        = true end
		if s.expBarOrient      == nil then s.expBarOrient      = "horizontal" end
		if s.expBarLength      == nil then s.expBarLength      = 220 end
		if s.expBarThickness   == nil then s.expBarThickness   = 14 end
		if s.expBarTextFmt     == nil then s.expBarTextFmt     = "cur_next_pct" end
		if s.expBarRested      == nil then s.expBarRested      = true end
		if s.expBarHideAtMax   == nil then s.expBarHideAtMax   = true end
		if s.expBarTooltip     == nil then s.expBarTooltip     = true end
		if s.showRepBar        == nil then s.showRepBar        = true end
		if s.repBarOrient      == nil then s.repBarOrient      = "horizontal" end
		if s.repBarLength      == nil then s.repBarLength      = 220 end
		if s.repBarThickness   == nil then s.repBarThickness   = 14 end
		if s.repBarTextFmt     == nil then s.repBarTextFmt     = "cur_next_pct" end
		if s.repBarAutoTrack   == nil then s.repBarAutoTrack   = true end
		if s.repBarTooltip     == nil then s.repBarTooltip     = true end
		if s.showSparkBar      == nil then s.showSparkBar      = true end
		if s.sparkBarOrient    == nil then s.sparkBarOrient    = "horizontal" end
		if s.sparkBarLength    == nil then s.sparkBarLength    = 220 end
		if s.sparkBarThickness == nil then s.sparkBarThickness = 14 end
		if s.sparkBarTextFmt   == nil then s.sparkBarTextFmt   = "cur_next_pct" end
		if s.sparkBarHideAtMax == nil then s.sparkBarHideAtMax = true end
		if s.sparkBarTooltip   == nil then s.sparkBarTooltip   = true end
		s.colors = s.colors or {}
		if s.colors.expFill   == nil then s.colors.expFill   = { r = 0.00, g = 0.40, b = 1.00, a = 0.90 } end
		if s.colors.expRested == nil then s.colors.expRested = { r = 1.00, g = 0.00, b = 1.00, a = 0.45 } end
		if s.colors.repFill   == nil then s.colors.repFill   = { r = 0.55, g = 0.35, b = 0.85, a = 0.90 } end
		if s.colors.sparkFill == nil then s.colors.sparkFill = { r = 0.20, g = 0.80, b = 0.85, a = 0.90 } end
		if s.colors.dataBarBg == nil then s.colors.dataBarBg = { r = 0.10, g = 0.10, b = 0.10, a = 0.80 } end
		s.version = 51
	end,
	[51] = function( s )
		-- Toggle to hide the stock experience / spark gauges now that DataBars
		-- provides our own equivalents.
		if s.hideStockProgressBars == nil then s.hideStockProgressBars = false end
		s.version = 52
	end,
	[52] = function( s )
		-- Parity wave 1: target range fade + custom tag texts.
		if s.rangeFadeTarget   == nil then s.rangeFadeTarget   = true end
		if s.rangeFadeDistance == nil then s.rangeFadeDistance = 40 end
		if s.customTextPlayer  == nil then s.customTextPlayer  = "" end
		if s.customTextTarget  == nil then s.customTextTarget  = "" end
		if s.showDataTexts     == nil then s.showDataTexts     = true end
		if s.dataTextSlot1     == nil then s.dataTextSlot1     = "fps" end
		if s.dataTextSlot2     == nil then s.dataTextSlot2     = "time" end
		if s.dataTextSlot3     == nil then s.dataTextSlot3     = "coords" end
		if s.auraWatchEnabled  == nil then s.auraWatchEnabled  = true end
		if s.auraWatchList     == nil then s.auraWatchList     = {} end
		s.version = 53
	end,
	[53] = function( s )
		-- Nameplates v1 (HP bar + name over world units).
		if s.nameplatesEnabled  == nil then s.nameplatesEnabled  = true end
		if s.npShowNeutral      == nil then s.npShowNeutral      = true end
		if s.npShowFriendly     == nil then s.npShowFriendly     = false end
		if s.npShowName         == nil then s.npShowName         = true end
		if s.npClassColors      == nil then s.npClassColors      = true end
		if s.npTargetAlwaysShow == nil then s.npTargetAlwaysShow = true end
		if s.npTargetHighlight  == nil then s.npTargetHighlight  = true end
		if s.npWidth       == nil then s.npWidth       = 110 end
		if s.npBarHeight   == nil then s.npBarHeight   = 12 end
		if s.npMaxCount    == nil then s.npMaxCount    = 30 end
		if s.npMaxDistance == nil then s.npMaxDistance = 45 end
		s.colors = s.colors or {}
		for _, key in ipairs( { "npEnemy", "npNeutral", "npFriendly",
				"npBarBg", "npTargetBorder" } ) do
			if s.colors[ key ] == nil then
				s.colors[ key ] = Formatting.DeepCopy( Config.schema.defaults.colors[ key ] )
			end
		end
		s.version = 54
	end,
	[54] = function( s )
		-- npBarBg default re-tuned to match the unit-frame barBg (missing-HP
		-- area reads like the target frame). Replace only an untouched v54
		-- default; a user-picked colour survives.
		local c = s.colors and s.colors.npBarBg
		if type( c ) == "table" and c.r == 0 and c.g == 0 and c.b == 0 and c.a == 0.6 then
			s.colors.npBarBg = Formatting.DeepCopy( Config.schema.defaults.colors.npBarBg )
		end
		s.version = 55
	end,
	[55] = function( s )
		-- Nameplates phase 2: cast strip under the HP bar.
		if s.npShowCast == nil then s.npShowCast = true end
		s.version = 56
	end,
	[56] = function( s )
		-- Nameplates phase 3: debuff icon row.
		if s.npShowDebuffs     == nil then s.npShowDebuffs     = true end
		if s.npDebuffsOnlyMine == nil then s.npDebuffsOnlyMine = true end
		if s.npMaxDebuffs      == nil then s.npMaxDebuffs      = 4 end
		s.version = 57
	end,
	[57] = function( s )
		-- Nameplates: hide the stock overtip on units we plate.
		if s.npHideStockOvertips == nil then s.npHideStockOvertips = true end
		s.version = 58
	end,
	[58] = function( s )
		-- Stock HP bars ride the game options now; the stash makes the
		-- restore survive relogs.
		if s.npStockBarsPrev == nil then s.npStockBarsPrev = {} end
		s.version = 59
	end,
	[59] = function( s )
		-- Per-type nameplate profiles replace the two blanket toggles.
		-- Enemies were always plated, so both enemy types inherit true;
		-- neutral and friendly carry their old switch over, friendly
		-- splitting into NPC and player. Name-only used to be hardcoded as
		-- "friend and not enemy" — that becomes the friendly types default.
		local neutral, friendly = s.npShowNeutral, s.npShowFriendly
		if neutral  == nil then neutral  = true  end
		if friendly == nil then friendly = false end
		s.npEnemyNpcEnabled        = true
		s.npEnemyPlayerEnabled     = true
		s.npNeutralNpcEnabled      = neutral  and true or false
		s.npFriendlyNpcEnabled     = friendly and true or false
		s.npFriendlyPlayerEnabled  = friendly and true or false
		s.npEnemyNpcNameOnly       = false
		s.npNeutralNpcNameOnly     = false
		s.npEnemyPlayerNameOnly    = false
		s.npFriendlyNpcNameOnly    = true
		s.npFriendlyPlayerNameOnly = true
		-- Gone for good: the same commit drops them from schema.defaults, so
		-- the AceDB defaults metatable cannot hand them back.
		s.npShowNeutral, s.npShowFriendly = nil, nil
		s.version = 60
	end,
	[60] = function( s )
		-- Health text (per type), low-health thresholds and the ElvUI-style
		-- backdrop tint. Enemies get the percentage by default, everything
		-- else stays quiet.
		if s.npEnemyNpcHealthText     == nil then s.npEnemyNpcHealthText     = "percent" end
		if s.npEnemyPlayerHealthText  == nil then s.npEnemyPlayerHealthText  = "percent" end
		if s.npNeutralNpcHealthText   == nil then s.npNeutralNpcHealthText   = "none" end
		if s.npFriendlyNpcHealthText  == nil then s.npFriendlyNpcHealthText  = "none" end
		if s.npFriendlyPlayerHealthText == nil then s.npFriendlyPlayerHealthText = "none" end
		if s.npLowHealthPct      == nil then s.npLowHealthPct      = 40 end
		if s.npCriticalHealthPct == nil then s.npCriticalHealthPct = 20 end
		if s.npBackdropFromFill  == nil then s.npBackdropFromFill  = false end
		s.colors = s.colors or {}
		for _, key in ipairs( { "npHealthLow", "npHealthCrit" } ) do
			if type( s.colors[ key ] ) ~= "table" then
				s.colors[ key ] = Formatting.DeepCopy( Config.schema.defaults.colors[ key ] )
			end
		end
		s.version = 61
	end,
	[61] = function( s )
		-- Cursor rim, dim-the-rest, and a configurable rim thickness.
		if s.npHoverHighlight  == nil then s.npHoverHighlight  = true end
		if s.npDimOthers       == nil then s.npDimOthers       = false end
		if s.npDimAlpha        == nil then s.npDimAlpha        = 0.55 end
		if s.npTargetGlowSize  == nil then s.npTargetGlowSize  = 2 end
		s.colors = s.colors or {}
		if type( s.colors.npHoverBorder ) ~= "table" then
			s.colors.npHoverBorder = Formatting.DeepCopy( Config.schema.defaults.colors.npHoverBorder )
		end
		s.version = 62
	end,
	[62] = function( s )
		-- Level, elite marks, level-delta colouring and the tapped grey.
		if s.npShowLevel      == nil then s.npShowLevel      = true end
		if s.npQualityMark    == nil then s.npQualityMark    = true end
		if s.npLevelDiffColor == nil then s.npLevelDiffColor = true end
		if s.npTappedColor    == nil then s.npTappedColor    = true end
		s.colors = s.colors or {}
		if type( s.colors.npTapped ) ~= "table" then
			s.colors.npTapped = Formatting.DeepCopy( Config.schema.defaults.colors.npTapped )
		end
		s.version = 63
	end,
	[63] = function( s )
		-- Visibility rules. All three default to off: the milestone adds the
		-- switches, it does not change what an existing profile shows.
		if s.npCombatOnly       == nil then s.npCombatOnly       = false end
		if s.npHideFriendlyPets == nil then s.npHideFriendlyPets = false end
		if s.npHideEnemyPets    == nil then s.npHideEnemyPets    = false end
		s.version = 64
	end,
	[64] = function( s )
		-- The interaction marker. On by default: it puts back what unloading
		-- the stock overtip layer takes away (quest and portal icons).
		if s.npShowQuestMark == nil then s.npShowQuestMark = true end
		s.version = 65
	end,
	[65] = function( s )
		-- The numeric health-text formats are gone: the client publishes exact
		-- health only for the avatar, which is the one unit that never gets a
		-- plate. Anyone who had picked one keeps a working setting.
		for _, prefix in ipairs( { "npEnemyNpc", "npNeutralNpc", "npFriendlyNpc",
				"npEnemyPlayer", "npFriendlyPlayer" } ) do
			local key = prefix .. "HealthText"
			local v = s[ key ]
			if v == "current" or v == "current_max" or v == "deficit" then
				s[ key ] = "percent"
			end
		end
		s.version = 66
	end,
	[66] = function( s )
		-- The plate budget. 30 was never an engine limit — it came from
		-- Universe's AboveHead cache size — and in town it left most players
		-- without a name, because we take the stock label layer away. Raise the
		-- old default to the new one; a deliberately lowered value is left alone.
		if s.npMaxCount == nil or s.npMaxCount == 30 then s.npMaxCount = 100 end
		s.version = 67
	end,
	[67] = function( s )
		-- Plate geometry goes per type. It was global only because a plate's
		-- scene size is fixed at AddWidget3D and a change meant destroying the
		-- pool; SetWidget3DSize lifted that, so width and bar height join
		-- Enabled / NameOnly / HealthText in the per-type set.
		--
		-- Whatever the profile had applies to every type, so nobody's plates
		-- change size on upgrade. The old keys then have to go from the PROFILE
		-- and from schema.defaults both — AceDB's defaults metatable would
		-- hand a deleted key straight back otherwise.
		local w  = s.npWidth or 110
		local bh = s.npBarHeight or 12
		for _, p in ipairs( { "npEnemyNpc", "npNeutralNpc", "npFriendlyNpc",
				"npEnemyPlayer", "npFriendlyPlayer" } ) do
			if s[ p .. "Width" ] == nil then s[ p .. "Width" ] = w end
			if s[ p .. "BarHeight" ] == nil then s[ p .. "BarHeight" ] = bh end
		end
		s.npWidth, s.npBarHeight = nil, nil
		if s.npTargetScale == nil then s.npTargetScale = 1.15 end
		if s.npBossScale   == nil then s.npBossScale   = 1.25 end
		s.version = 68
	end,
	[68] = function( s )
		-- Dimming moved from fill colour onto SetFade, which on a
		-- scene-attached plate takes the whole thing down, name included. The
		-- fade-in rides the same call and is on by default: it is the one part
		-- of this that a player notices without looking for it.
		if s.npFadeIn == nil then s.npFadeIn = true end
		s.version = 69
	end,
	[69] = function( s )
		-- Cutaway health: the bar keeps a shrinking tail where the damage was,
		-- so a hit has a size and not just an after-state.
		if s.npCutaway   == nil then s.npCutaway   = true end
		if s.npCutawayMs == nil then s.npCutawayMs = 400 end
		s.colors = s.colors or {}
		if s.colors.npCutaway == nil then
			s.colors.npCutaway = Formatting.DeepCopy( Config.schema.defaults.colors.npCutaway )
		end
		s.version = 70
	end,
	[70] = function( s )
		-- Ersatz threat, OFF by default. The milestone adds a switch, it does
		-- not repaint an existing profile's plates without being asked — the
		-- same rule migration [63] followed for the visibility switches.
		if s.npThreat     == nil then s.npThreat     = false end
		if s.npThreatTank == nil then s.npThreatTank = false end
		s.colors = s.colors or {}
		for _, k in ipairs( { "npThreatBad", "npThreatGood" } ) do
			if s.colors[ k ] == nil then
				s.colors[ k ] = Formatting.DeepCopy( Config.schema.defaults.colors[ k ] )
			end
		end
		s.version = 71
	end,
	[71] = function( s )
		-- Found in game: targeting a merchant showed a bare white strip where a
		-- health bar belongs. The strip was a defect (the target rim on a plate
		-- with no bar), but the expectation behind the report stands on its
		-- own — the unit you are aiming at should be readable.
		if s.npTargetFullPlate == nil then s.npTargetFullPlate = true end
		s.version = 72
	end,
	[72] = function( s )
		-- Honest config: these were on screen and read by no code at all —
		-- glow on hover/target, party/raid opacity, a unit-frame font size
		-- that uiFontScale already covers, a mouse-down switch the XDBs pin
		-- to mouse-up, and a debuff tint BuffSlots deliberately never paints.
		-- Out of the PROFILE and out of schema.defaults both, as in [67].
		s.glowOnHover, s.glowOnTarget = nil, nil
		s.partyAlpha, s.raidAlpha = nil, nil
		s.fontSize, s.targetOnMouseDown = nil, nil
		if type( s.colors ) == "table" then s.colors.buffNegative = nil end
		-- The party/raid range fade becomes real now, and OFF: a stored `true`
		-- never did anything, so honouring it would repaint a profile nobody
		-- asked to repaint ([63], [70]). Dropping it lets the default speak.
		s.rangeFadeEnabled = nil
		s.version = 73
	end,
	[73] = function( s )
		-- Bags and bank. The switch lands OFF: an existing profile keeps the
		-- stock bag until its owner asks for ours ([63], [70]).
		local BAGS_KEYS = {
			"bagsEnabled", "bagsStockSkin", "bankEnabled", "bagsSlotSize", "bankSlotSize",
			"bagsSpacing", "bankSpacing", "bagsWidth", "bankWidth",
			"bagsSplit", "bagsSplitSpacing", "bankSplitSpacing", "bagsReverseSlots",
			"bagsQualityColors", "bagsQuestColors", "bagsNewItemGlow",
			"bagsItemLevel", "bagsItemLevelThreshold", "bagsTempTime",
			"bagsQualityPercent", "bagsMoneyText", "bagsMoneyIcons", "bagsStockBank", "bagsSortAscending", "bagsSlotSkin",
			"bagsCountFontSize", "bagsItemLevelFontSize", "bagsMoneyFormat",
			"bagsShowCurrencies", "bagsSortInverted", "bagsSortCompact",
			"bagsClearSearchOnClose",
		}
		for _, k in ipairs( BAGS_KEYS ) do
			if s[ k ] == nil then s[ k ] = Config.schema.defaults[ k ] end
		end
		if type( s.colors ) == "table" then
			for _, k in ipairs( { "bagFrameBg", "bagSlotBg", "bagSlotBorder",
					"bagQuestItem", "bagQuestStarter", "bagNewGlow" } ) do
				if s.colors[ k ] == nil then
					s.colors[ k ] = Formatting.DeepCopy( Config.schema.defaults.colors[ k ] )
				end
			end
		end
		s.version = 74
	end,
	[74] = function( s )
		-- AceDB removes default values from inactive profiles.
		if s.groupUseUniverseSize then
			local w = math.max( 100, math.min( 320, tonumber( s.groupUniverseWidth ) or 160 ) )
			local h = math.max( 38, math.min( 100, tonumber( s.groupUniverseHeight ) or 50 ) )
			s.groupPartyWidth, s.groupRaidWidth = w, w
			s.groupPartyHeight, s.groupRaidHeight = h, h
		end
		s.groupUseUniverseSize, s.groupUniverseWidth, s.groupUniverseHeight = nil, nil, nil
		s.version = 75
	end,
	[75] = function( s )
		-- AceDB strips the old false default from inactive profiles.
		if s.useStockMinimap == nil then s.useStockMinimap = false end
		-- The stock minimap in our shape. The switch lands OFF: a profile
		-- keeps the round stock map until its owner asks for ours ([63], [70]).
		for _, k in ipairs( { "minimapStockSkin", "minimapStockWidth", "minimapStockHeight" } ) do
			if s[ k ] == nil then s[ k ] = Config.schema.defaults[ k ] end
		end
		s.version = 76
	end,
	[76] = function( s )
		for key, value in pairs( Config.schema.defaults ) do
			if key:match( "^np" ) and s[ key ] == nil then s[ key ] = Formatting.DeepCopy( value ) end
		end
		s.colors = s.colors or {}
		for key, value in pairs( Config.schema.defaults.colors ) do
			if key:match( "^np" ) and s.colors[ key ] == nil then s.colors[ key ] = Formatting.DeepCopy( value ) end
		end
		s.version = 77
	end,
	[77] = function( s )
		-- Never change an existing click binding or opt a character into casting.
		s.groupSmartResCombat = false
		s.groupSmartResOutOfCombat = false
		s.version = 78
	end,
	[78] = function( s )
		-- AceDB may omit the old default. Explicit left is indistinguishable.
		if s.npNameAlign == nil or s.npNameAlign == "left" then s.npNameAlign = "center" end
		s.version = 79
	end,
	[79] = function( s )
		local tracker = {}
		for key in pairs( Config.schema.defaults.classPanels.BARD.tracker ) do
			tracker[ key ], s[ key ] = s[ key ], nil
		end
		s.classPanels = { BARD = { tracker = tracker } }
		Config.SplitClassLayout( s.moverLayout )
		s.version = 80
	end,
}

function Config.MigrateSettings( s )
	if type( s.version ) ~= "number" then s.version = 1 end
	local lastVersion = -1
	while s.version < Config.CURRENT_SETTINGS_VERSION do
		local m = Config.SETTINGS_MIGRATIONS[ s.version ]
		if not m then break end
		m( s )
		if s.version <= lastVersion then break end -- migration forgot to bump version
		lastVersion = s.version
	end
end
