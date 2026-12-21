-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Settings
--------------------------------------------------------------------------------

DEFAULT_SETTINGS = {
	version  = CURRENT_SETTINGS_VERSION,
	barWidth = 300,
	tickMs        = 500,
	minimapTickMs = 100,  -- minimap refresh interval in ms (default 10Hz)

	-- General > Fonts (Targeter-style runtime font config)
	uiFontName    = "AllodsFantasy",
	uiFontScale   = 1.0,
	uiFontShadow  = true,        -- emit shadow='1' in the runtime body template

	classColorHP    = true,
	classColorName  = true,
	showPet         = true,
	showToT         = true,
	showParty       = true,
	showPlayerCast  = true,
	showTargetCast  = true,
	showPlayerBuffs    = true,  -- icon buff/debuff slots on the player frame
	showTargetBuffs    = true,  -- icon buff/debuff slots on the target frame
	showPlayerAuraBars = true,
	showTargetAuraBars = true,
	showPlayerPvpFlag  = true,  -- war-flag status square on the player frame
	showTargetPvpFlag  = true,  -- war-flag status square on the target frame
	-- AuraBars: each stack has independent, live-updated geometry.
	-- Behavioural ones (filter, sort, abbrev, reverseFill, min/max
	-- duration, lists) take effect on the next refresh tick.
	auraBarPlayerMax          = 8,
	auraBarPlayerHeight       = 18,
	auraBarPlayerWidth        = 200,
	auraBarPlayerSpacing      = 2,
	auraBarPlayerMinDuration  = 0,
	auraBarPlayerMaxDuration  = 0,
	auraBarPlayerAbbrev       = false,
	auraBarPlayerAbbrevLen    = 18,
	auraBarPlayerReverseFill  = false,
	auraBarPlayerSortMethod   = "TIME_DESC",
	auraBarPlayerFilter       = "POSITIVE",
	auraBarPlayerWhitelist    = {},
	auraBarPlayerBlacklist    = {},
	auraBarPlayerPriority     = {},
	auraBarTargetMax          = 8,
	auraBarTargetHeight       = 18,
	auraBarTargetWidth        = 200,
	auraBarTargetSpacing      = 2,
	auraBarTargetMinDuration  = 0,
	auraBarTargetMaxDuration  = 0,
	auraBarTargetAbbrev       = false,
	auraBarTargetAbbrevLen    = 18,
	auraBarTargetReverseFill  = false,
	auraBarTargetSortMethod   = "TIME_DESC",
	auraBarTargetFilter       = "NEGATIVE",
	auraBarTargetWhitelist    = {},
	auraBarTargetBlacklist    = {},
	auraBarTargetPriority     = {},
	castLatency     = true,  -- ElvUI-style network-lag overlay on player castbar
	interruptCastOnEsc = true,     -- Esc interrupts the player's own cast (rank-3 Esc lock)
	-- parity wave 1
	rangeFadeTarget = true,        -- dim target HP fill when out of range
	rangeFadeDistance = 40,        -- meters (fade alpha reuses rangeFadeAlpha)
	customTextPlayer = "",         -- oUF tag string, empty = off
	customTextTarget = "",
	showDataTexts = true,          -- bottom data-text strip
	dataTextSlot1 = "fps",
	dataTextSlot2 = "time",
	dataTextSlot3 = "coords",
	auraWatchEnabled = true,       -- corner beacon on party/raid slots
	dispelHighlight  = true,       -- tint a party/raid slot when the member has a cleanable (magics) debuff
	auraWatchList = {},            -- aura-list entries (AuraListEditor format)

	-- Nameplates (HP bar + name over world units, AttachWidget3D). A width /
	-- bar height change is applied to the live plates in place
	-- (applyNameplatesSettings → SetWidget3DSize), the pool survives.
	nameplatesEnabled  = true,
	-- Per-type profiles (ElvUI per-type DB). Flat prefixed keys read through
	-- npT( type, key ) — see the reader in Nameplates.lua for why they are not
	-- nested. Defaults reproduce the pre-v60 blanket behaviour: enemies and
	-- neutral NPCs plated, friendlies name-only and off.
	-- Width and bar height joined the per-type set once SetWidget3DSize was
	-- proven: a plate can be re-sized in place, so the pool no longer has to be
	-- uniform. Friendly types start narrower — they are mostly name-only, and
	-- a town is where plate count hurts.
	npEnemyNpcEnabled        = true,
	npEnemyNpcHealthText     = "percent",
	npEnemyNpcNameOnly       = false,
	npEnemyNpcWidth          = 110,
	npEnemyNpcBarHeight      = 12,
	npNeutralNpcEnabled      = true,
	npNeutralNpcHealthText   = "none",
	npNeutralNpcNameOnly     = false,
	npNeutralNpcWidth        = 110,
	npNeutralNpcBarHeight    = 12,
	npFriendlyNpcEnabled     = false,
	npFriendlyNpcHealthText  = "none",
	npFriendlyNpcNameOnly    = true,
	npFriendlyNpcWidth       = 90,
	npFriendlyNpcBarHeight   = 12,
	npEnemyPlayerEnabled     = true,
	npEnemyPlayerHealthText  = "percent",
	npEnemyPlayerNameOnly    = false,
	npEnemyPlayerWidth       = 110,
	npEnemyPlayerBarHeight   = 12,
	-- On, name-only: with npHideStockOvertips the stock label layer is gone, so
	-- a fresh profile that left this off would show no player names at all in
	-- town. Existing profiles keep whatever they have — no migration touches
	-- this key, the checkbox is in Nameplates > Types.
	npFriendlyPlayerEnabled  = true,
	npFriendlyPlayerHealthText = "none",
	npFriendlyPlayerNameOnly = true,
	npFriendlyPlayerWidth    = 90,
	npFriendlyPlayerBarHeight = 12,
	npCastTargetOnly = false,
	npCastName = false,
	npCastTimer = false,
	npCastIcon = "off",
	npCastReplace = false,
	npCastVictim = false,
	npCastChannel = false,
	npCastSpark = false,
	npCastRecover = false,
	npCastHeight = 5,
	npCastWidth = 100,
	npCastGap = 3,
	npCastFont = 12,
	npCastScale = 1,
	npCastList = "",
	npAuraEvents = false,
	npAuraTimers = false,
	npAuraExpire = 0,
	npAuraBuffs = false,
	npAuraControl = false,
	npAuraSlows = false,
	npAuraMagic = false,
	npAuraImportant = false,
	npAuraNames = false,
	npAuraSource = "all",
	npAuraTime = 0,
	npAuraPerRow = 4,
	npAuraAlign = "left",
	npAuraReverse = false,
	npAuraList = "",
	npAuraStrict = false,
	npAuraBlock = "",
	npAuraDefense = "",
	npArrows = "off",
	npArrowSize = 12,
	npArrowGap = 3,
	npArrowClass = false,
	npAttackers = false,
	npTargetRim = true,
	npHoverRim = true,
	npTargetWash = false,
	npHoverWash = false,
	npHoverBright = false,
	npDimWithTarget = false,
	npNameTarget = false,
	npThreatMode = "fill",
	npThreatName = false,
	npThreatGroup = false,
	npThreatAuto = false,
	npThreatRoles = false,
	npThreatPet = false,
	npThreatScale = 1,
	npAbsorb = false,
	npInvulnerable = false,
	npThresholds = "",
	npHideFull = false,
	npHpInside = false,
	npHpFont = 12,
	npHpSmooth = false,
	npCriticalGlow = false,
	npMana = false,
	npClassResources = false,
	npSmoothTarget = false,
	npPersonal = false,
	npReduceOverlap = false,
	npNameOffset = 0,
	npHpOffset = 0,
	npAuraOffset = 0,
	npDistance = false,
	npGroupOnly = false,
	npInjured = false,
	npFarName = 0,
	npFadeDistance = false,
	npHideCritters = false,
	npHideSummons = false,
	npPrioritizeCast = false,
	npOffset = 1,
	npWorld = "normal",
	npParty = "normal",
	npRaid = "normal",
	npBattle = "normal",
	npInCombat = "normal",
	npNameFont = 16,
	npNameAlign = "left",
	npNameInside = false,
	npScaleText = false,
	npBorder = 0,
	npTexture = "flat",
	npNormalScale = 1,
	npSmallScale = 1,
	npClassBadge = false,
	npRoleBadge = false,
	npAllyColors = false,
	npGuildColor = false,
	npGuild = false,
	npTitle = false,
	npOwner = false,
	npWarFlag = false,
	npTeam = false,
	npQualityBadge = false,
	npObjective = false,
	npQuestCount = false,
	npQuestType = false,
	npQuestCurrent = false,
	npQuestPriority = false,
	npQuestColor = false,
	npHideTrader = false,
	npHideMail = false,
	npHidePortal = false,
	npHideServices = false,
	npSample = "normal",
	npEnemyNpcRange = 0,
	npEnemyNpcCap = 0,
	npEnemyNpcAuras = true,
	npNeutralNpcRange = 0,
	npNeutralNpcCap = 0,
	npNeutralNpcAuras = true,
	npFriendlyNpcRange = 0,
	npFriendlyNpcCap = 0,
	npFriendlyNpcAuras = true,
	npEnemyPlayerRange = 0,
	npEnemyPlayerCap = 0,
	npEnemyPlayerAuras = true,
	npFriendlyPlayerRange = 0,
	npFriendlyPlayerCap = 0,
	npFriendlyPlayerAuras = true,
	npShowName         = true,
	npShowQuestMark    = true,   -- quest / portal / action icon on our plate
	npShowLevel        = true,   -- level in the plate name line
	npQualityMark      = true,   -- "+" elite / "++" boss suffix (unit.GetQuality)
	npLevelDiffColor   = true,   -- name coloured by level delta (NPCs)
	npTappedColor      = true,   -- grey fill when another player tagged the mob
	npClassColors      = true,   -- player plates use class colours
	npTargetAlwaysShow = true,   -- target keeps a plate even over the cap
	npTargetHighlight  = true,   -- target plate gets the npTargetBorder bg
	npTargetFullPlate  = true,   -- the target ignores its type's name-only /
	                             -- disabled state and shows a real bar
	npTargetGlowSize   = 2,      -- rim thickness in px (also the bar inset)
	npHoverHighlight   = true,   -- rim in npHoverBorder under the cursor
	npDimOthers        = false,  -- everything but the target paints dimmed
	npDimAlpha         = 0.55,   -- ...at this alpha (ALPHA_PERCENT_KEYS)
	npFadeIn           = true,   -- a new plate fades in instead of popping
	npCutaway          = true,   -- damage leaves a shrinking tail on the bar
	npCutawayMs        = 400,    -- ...over this long
	npThreat           = false,  -- colour the mob by who it is hitting
	npThreatTank       = false,  -- ...inverted: a tank wants the ones it lost
	npShowCast    = true,        -- cast strip under the HP bar (mobCasts feed)
	npShowDebuffs = true,        -- debuff icon row above the name (1Hz poll)
	npDebuffsOnlyMine = true,    -- only debuffs cast by the avatar
	npMaxDebuffs  = 4,           -- shown icons (widget hard cap 4)
	npDebuffSize  = 16,          -- icon side in px; the row above the name grows with it
	npLowHealthPct      = 40,   -- bar turns npHealthLow at or below (0 = off)
	npCriticalHealthPct = 20,   -- ...and npHealthCrit below that (0 = off)
	npBackdropFromFill  = false,-- ElvUI look: backdrop = fill colour at 35%
	npTargetScale = 1.15,        -- the target's plate grows by this factor
	npBossScale   = 1.25,        -- ...and so does a boss / raid boss plate
	npMaxCount    = 100,         -- concurrent plates (pool ceiling NP_HARD_CAP)
	npMaxDistance = 45,          -- metres
	npCombatOnly       = false,  -- only units in combat (the target is exempt)
	npHideFriendlyPets = false,  -- hide friendly pets / turrets / totems
	npHideEnemyPets    = false,  -- ...and hostile ones (off: a PvP pet matters)
	npHideStockOvertips = true,  -- hide the stock over-head label layer (the
	                             -- ContextOvertip form) while our plates are on
	npStockBarsPrev = {},        -- legacy stash of the retired game-option
	                             -- mechanism; restored once, then stays empty

	-- Bags and bank (ElvUI Bags). Off by default: turning it on swaps the stock
	-- bag for ours. The rest follows ElvUI's P.bags where Allods has the thing.
	bagsEnabled          = false,  -- experimental: our own bag window, no settings row, /mui bags
	bagsSlotSkin         = true,   -- our background and rim under the slots of the stock bag
	bagsStockBank        = true,   -- ... and the stock bank window (the Deposit) with it
	bagsStockSkin        = false,  -- the stock bag window in our shape (only without bagsEnabled)
	bankEnabled          = true,   -- experimental: our bank window too (only with bagsEnabled)
	bagsSlotSize         = 34,  bankSlotSize     = 34,
	bagsSpacing          = 1,   bankSpacing      = 1,
	bagsWidth            = 600, bankWidth        = 800,
	bagsSplit            = true,   -- every pocket on its own rows, titled
	bagsSplitSpacing     = 5,   bankSplitSpacing = 5,
	bagsReverseSlots     = false,  -- fill from the last slot
	bagsQualityColors    = true,   -- slot rim in the item's quality colour
	bagsQuestColors      = true,   -- quest items get their own rim
	bagsNewItemGlow      = true,   -- mark looted items until hovered
	bagsQualityPercent   = true,   -- the quality of crafted gear in per cent, on the stock slot
	bagsMoneyIcons       = true,   -- ... with the coins as icons, not letters
	bagsMoneyText        = true,   -- our money line in the stock bag window, in place of the stock one
	bagsTempTime         = true,   -- the time a temporary item has left, on the stock slot
	bagsItemLevel        = true,   -- level on wearable items
	bagsItemLevelThreshold = 1,    -- ...from this level up
	bagsCountFontSize    = 10,
	bagsItemLevelFontSize = 10,
	bagsMoneyFormat      = "SMART", -- SMART | FULL | SHORT
	bagsShowCurrencies   = true,
	bagsSortAscending    = false,  -- the sort's order: the worst first
	bagsSortInverted     = false,  -- sort packs the items at the end
	bagsSortCompact      = true,   -- sort also merges stacks
	bagsClearSearchOnClose = false,

	-- DataBars (Tier 1: experience / reputation / spark). Geometry (orient/
	-- length/thickness) is read at bind time; rebindDataBars re-applies it live.
	showExpBar        = true,  expBarOrient     = "horizontal", expBarLength     = 220, expBarThickness   = 14,
	expBarTextFmt     = "cur_next_pct", expBarRested = true, expBarHideAtMax = true, expBarTooltip = true,
	showRepBar        = true,  repBarOrient     = "horizontal", repBarLength     = 220, repBarThickness   = 14,
	repBarTextFmt     = "cur_next_pct", repBarAutoTrack = true, repBarTooltip = true,
	showSparkBar      = true,  sparkBarOrient   = "horizontal", sparkBarLength   = 220, sparkBarThickness = 14,
	sparkBarTextFmt   = "cur_next_pct", sparkBarHideAtMax = true, sparkBarTooltip = true,
	hideStockProgressBars = false, -- hide the stock experience + spark gauges (ContextActionbar/Experience)
	showThreat        = true,
	showAbsorb        = true,  -- absorb (additionalValue) overlay on HP bars
	combatIndicator   = true,  -- red glow on PlayerGroup when in combat
	readyCheckFlash   = true,  -- flash the taskbar icon when a ready-check starts
	showLeaderMarker  = true,  -- "* " prefix on group/raid leader name
	showLevel         = true,  -- append " <level>" to unit names
	portraits3D       = false, -- legacy global toggle, replaced by per-role flags below (kept for migration)
	portraits3DPlayer = false, -- live 3D portrait for the Player frame
	portraits3DTarget = false, -- live 3D portrait for the Target frame
	portraits3DPlayerScale = 4.0,   -- player frame: override scale (bypasses race tune)
	portraits3DPlayerPosZ  = -6.0,  -- player frame: override camera Z (closer = more negative)
	portraits3DTune   = {},    -- raceKey -> { scale, posZ } overrides applied per unit race in 3D portraits
	installCompleted  = false, -- false = show install wizard once on first run
	textFormat      = "current_max",
	maxBuffs        = 10,
	ownDebuffsLarger = true,  -- enlarge debuffs cast by player on the target frame
	framesLocked    = true,   -- when true, all draggable UI frames are locked; toggle via /mui lock
	fixGridSize     = 64,     -- grid-line spacing in px (Fixators overlay)
	fixLineWidth    = 1,      -- grid-line stroke width in px
	-- "Stickiness" in fixators mode: when an edge of the dragged frame
	-- comes within fixSnapDist px of a grid line OR another frame's edge,
	-- the dragged frame snaps onto it. Disable to drag pixel-precise.
	fixSticky       = true,
	fixSnapDist     = 8,      -- snap radius in px

	classBarShowCount = true,  -- show stack number on the leftmost pip per row
	classBarChrome    = false, -- wrap the ClassBar in a MainFrame 9-slice chrome
	classBarPipWidth  = 80,    -- standard pip width in px (per-var overrides scale to match)
	classBarPipHeight = 18,    -- standard pip height in px (whole ClassBar grows taller)
	classBarFontSize  = 11,    -- pip-count + barrier text size in px

	-- Stock-addon overrides. true = use stock addon (and hide our equivalent).
	-- false (default) = unload stock addon and use our widget. The minimap and
	-- the mount frame default to stock.
	useStockCastbar   = false,
	useStockBuffs     = false,
	groupPartyWidth = 200,
	groupPartyHeight = 36,
	groupRaidWidth = 130,
	groupRaidHeight = 38,
	groupFrameHorizontal = false,
	groupFrameShowSelf = false,
	groupFrameDetails = false,
	groupFrameDistance = true,
	groupFrameArrow = true,
	groupFrameClass = true,
	groupFrameShard = false,
	groupFrameMana = false,
	groupFrameHP = false,
	groupFrameAbsorb = false,
	groupFrameWounds = false,
	groupFrameTarget = true,
	groupFrameRange = 0,
	groupCustomizeAuras = false,
	groupAuraList = {},
	groupAuraImportant = true,
	groupAuraDispel = true,
	groupAuraAllDebuffs = false,
	groupAuraSystem = false,
	groupAuraControl = false,
	groupAuraSlows = false,
	groupAuraSize = 16,
	groupAuraOpacity = 1,
	groupAuraTimers = false,
	useStockRaid      = false,  -- unload stock Raid addon (covers small + full raid panels)
	useStockMinimap   = true,
	useStockTarget    = false,
	useStockToT       = false,
	useStockParty     = false,
	useStockPlayer    = false,
	useStockPet       = false,
	useStockMount     = true,

	-- ElvUI port: General > General
	loginMessage      = true,
	decimalLength     = 0,        -- 0..3 decimals in HP/MP text
	numberPrefixStyle = "METRIC", -- METRIC=k/M/G, ENGLISH=K/M/B, NONE=raw
	aceTheme = "ElvUI",           -- look of the /mui dialog (LibAce AceGUI theme key)
	autoAcceptInvite  = false,

	-- ElvUI port: UnitFrames > General
	playerFrameW      = 300,       -- Player frame width
	targetFrameW      = 300,       -- Target frame width
	petFrameW         = 200,
	totFrameW         = 200,
	showPlayer        = true,

	-- ElvUI port: UnitFrames > Range
	rangeFadeEnabled  = false,     -- dim party/raid slots beyond rangeFadeDistance
	rangeFadeAlpha    = 0.55,      -- alpha when unit is out of range/far

	-- ElvUI port: Maps > Minimap
	minimapSize          = 200,    -- pixel size (square)
	showMinimapFooter    = true,   -- FPS / time row at the bottom
	showMinimapPartyDots = true,
	showMinimapPOI       = true,
	showMinimapSos       = true,   -- faction SOS firework calls
	showMinimapSpouse    = true,   -- spouse position (if family exists)
	showMinimapQuests    = true,   -- active quest objectives + return arrows
	-- Alpha of the underlying map texture itself. 1.0 = stock opaque,
	-- 0.5 = half-translucent (Universe MinimapOpacitySlider equivalent).
	-- Avatar arrow, dots and chrome stay at full opacity.
	minimapMapAlpha      = 1.00,
	-- The stock minimap in our shape (MinimapStock.lua, only with
	-- useStockMinimap): a rectangle of this size, the zone line over it, the
	-- buttons and the clock under it.
	minimapStockSkin     = false,
	minimapStockWidth    = 220,
	minimapStockHeight   = 160,

	-- ElvUI port: Tooltip > General
	tooltipEnable        = true,
	tooltipFadeOut       = true,
	tooltipHideInCombat  = false,  -- match ElvUI: combatOverride

	-- ElvUI port: UnitFrames bar animation
	smoothbars           = true,   -- lerp HP/MP/cast fill toward target each frame
	-- HP fill colour gradient: blend red→yellow→class-colour as HP drops.
	-- Off by default so the bar looks like the existing solid-colour version
	-- unless the user opts in.
	hpGradient           = false,

	-- 3D unit portraits in Player / Target / Pet / ToT frames. Off by default
	-- until verified in-game — when on, Name + HP shift right to make room.
	showPortraits        = false,
	-- ElvUI per-unit Portrait > position (LEFT / RIGHT). One setting per
	-- unit; ElvUI exposes them all independently on each unit-frame page.
	portraitSidePlayer   = "LEFT",
	portraitSideTarget   = "LEFT",
	portraitSidePet      = "LEFT",
	portraitSideToT      = "LEFT",
	portraitSideParty    = "LEFT",
	-- Group-unit portraits have their own enable so the user can run with
	-- single-frame portraits on but keep party rows compact (or vice versa).
	showPortraitsParty   = false,

	-- BardDrive-style buff tracker (bard class only). Three rows of slots
	-- (attack support / defense support / Solo+Requiem gain) with timer text
	-- and animated decay bars. Class gate enforced in BardBuffs.lua; off by
	-- default so non-bard characters see no widget.
	showBardBuffs         = false,
	showBardBuffsAttack   = true,
	showBardBuffsDefense  = true,
	showBardBuffsGain     = true,
	bardBuffsShowTimer    = true,
	bardBuffsIconSize     = 32,   -- px per icon (8..128 sensible range)
	bardBuffsAlpha        = 0.30, -- panel backdrop alpha

	-- Dim party/raid HP fill when the member is OFFLINE / FAR / no-id.
	-- Universe-style cue: full opacity stays for normal/AFK/dead-in-range,
	-- alpha drops to dimUnavailableAlpha for unreachable members so the row
	-- reads as "ghosted" at a glance. Per-state text labels (memberStateText)
	-- still render on top.
	dimUnavailable        = true,
	dimUnavailableAlpha   = 0.50,

	colors = {
		barBg        = { r = 0.10, g = 0.10, b = 0.10, a = 0.85 },
		groupBg      = { r = 0.00, g = 0.00, b = 0.00, a = 0.30 },
		hpGeneric    = { r = 0.20, g = 0.80, b = 0.25, a = 1.00 },
		mpMana       = { r = 0.20, g = 0.45, b = 0.85, a = 1.00 },
		mpEnergy     = { r = 1.00, g = 0.85, b = 0.00, a = 1.00 },
		cast         = { r = 0.95, g = 0.80, b = 0.20, a = 1.00 },
		castFreeze   = { r = 0.60, g = 0.60, b = 0.60, a = 1.00 },
		buffPositive = { r = 1.00, g = 1.00, b = 1.00, a = 1.00 },
		-- AuraBars sit on free-floating canvas (no group container behind
		-- them), so a single layer at barBg's 0.30 alpha reads heavier
		-- than PlayerHPBar over PlayerGroup. Halved alpha keeps the
		-- backdrop visible enough to anchor the eye but lets more of
		-- the world bleed through.
		auraBarBg    = { r = 0.00, g = 0.00, b = 0.00, a = 0.15 },
		-- DataBars fills + shared trough background.
		expFill      = { r = 0.00, g = 0.40, b = 1.00, a = 0.90 },
		expRested    = { r = 1.00, g = 0.00, b = 1.00, a = 0.45 },
		repFill      = { r = 0.55, g = 0.35, b = 0.85, a = 0.90 },
		sparkFill    = { r = 0.20, g = 0.80, b = 0.85, a = 0.90 },
		dataBarBg    = { r = 0.10, g = 0.10, b = 0.10, a = 0.80 },
		deadFill     = { r = 0.35, g = 0.35, b = 0.35, a = 1.00 },
		farFill      = { r = 0.40, g = 0.40, b = 0.50, a = 1.00 },
		offlineFill  = { r = 0.25, g = 0.25, b = 0.25, a = 1.00 },
		threatHigh   = { r = 0.90, g = 0.20, b = 0.20, a = 0.85 },
		-- ElvUI default healPrediction.absorbs: pure yellow at 50% alpha
		absorb       = { r = 1.00, g = 1.00, b = 0.00, a = 0.50 },
		-- Pale gold for "isInvulnerable" units (immune phase / divine-shield).
		invulnerable = { r = 1.00, g = 0.92, b = 0.60, a = 1.00 },
		-- ElvUI default CastBar.LatencyTexture: desaturated red @ 75% alpha
		castLatency  = { r = 0.69, g = 0.31, b = 0.31, a = 0.75 },

		-- Nameplates: fill by relation (PALETTE_UNIT_NAME defaults), bar
		-- background (same default as the unit-frame barBg, so the missing-HP
		-- area reads like the target frame's), target-glow rim.
		npOutline = { r = 0.125, g = 0.149, b = 0.192, a = 1 },
		npChannel = { r = 0.278, g = 0.867, b = 0.914, a = 1 },
		npDanger = { r = 1.000, g = 0.349, b = 0.161, a = 1 },
		npQuestTint = { r = 0.918, g = 0.737, b = 0.275, a = 1 },
		npAllyTint = { r = 0.290, g = 0.788, b = 0.902, a = 1 },
		npGuildTint = { r = 0.549, g = 0.855, b = 0.412, a = 1 },
		npEnemy        = { r = 1.00, g = 0.00, b = 0.00, a = 1.00 },
		npNeutral      = { r = 1.00, g = 1.00, b = 0.00, a = 1.00 },
		npFriendly     = { r = 0.00, g = 1.00, b = 0.00, a = 1.00 },
		npBarBg        = { r = 0.10, g = 0.10, b = 0.10, a = 0.85 },
		npTargetBorder = { r = 1.00, g = 1.00, b = 1.00, a = 0.90 },
		npHealthLow    = { r = 1.00, g = 0.82, b = 0.00, a = 1.00 },
		npHealthCrit   = { r = 0.90, g = 0.10, b = 0.10, a = 1.00 },
		npHoverBorder  = { r = 0.80, g = 0.80, b = 0.30, a = 0.90 },
		npTapped       = { r = 0.55, g = 0.55, b = 0.55, a = 1.00 },
		npCutaway      = { r = 1.00, g = 1.00, b = 1.00, a = 0.55 },
		npThreatBad    = { r = 1.00, g = 0.30, b = 0.10, a = 1.00 },
		npThreatGood   = { r = 0.30, g = 0.90, b = 0.30, a = 1.00 },
		-- Bags: ElvUI's backdrop/border and P.bags.colors.items.
		bagFrameBg      = { r = 0.06, g = 0.06, b = 0.06, a = 0.90 },
		bagSlotBg       = { r = 0.10, g = 0.10, b = 0.10, a = 0.85 },
		bagSlotBorder   = { r = 0.00, g = 0.00, b = 0.00, a = 1.00 },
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

SETTINGS_MIGRATIONS = {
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
		s.classColors = deepCopy( DEFAULT_SETTINGS.classColors )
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
		s.classColors = deepCopy( DEFAULT_SETTINGS.classColors )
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
		-- new installs hit the DEFAULT_SETTINGS path (which has
		-- installCompleted = false) and see the wizard once.
		if s.installCompleted == nil then s.installCompleted = true end
		s.version = 41
	end,
	[41] = function( s )
		-- AuraBars tuneables fork into per-stack pairs. Carry every old
		-- auraBar<X> value into both auraBarPlayer<X> and auraBarTarget<X>
		-- so an existing install retains whatever the user had configured
		-- — they only need to retune one stack if they want them to differ.
		local pairs_ = {
			"Max", "Height", "Width", "Spacing",
			"MinDuration", "MaxDuration",
			"Abbrev", "AbbrevLen", "ReverseFill",
			"SortMethod", "Whitelist", "Blacklist", "Priority",
		}
		for _, suffix in ipairs( pairs_ ) do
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
				s.colors[ key ] = deepCopy( DEFAULT_SETTINGS.colors[ key ] )
			end
		end
		s.version = 54
	end,
	[54] = function( s )
		-- npBarBg default re-tuned to match the unit-frame barBg (missing-HP
		-- area reads like the target frame). Replace only an untouched v54
		-- default; a user-picked colour survives.
		local c = s.colors and s.colors.npBarBg
		if c and c.r == 0 and c.g == 0 and c.b == 0 and c.a == 0.6 then
			s.colors.npBarBg = deepCopy( DEFAULT_SETTINGS.colors.npBarBg )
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
		-- Gone for good: the same commit drops them from DEFAULT_SETTINGS, so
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
				s.colors[ key ] = deepCopy( DEFAULT_SETTINGS.colors[ key ] )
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
			s.colors.npHoverBorder = deepCopy( DEFAULT_SETTINGS.colors.npHoverBorder )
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
			s.colors.npTapped = deepCopy( DEFAULT_SETTINGS.colors.npTapped )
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
		-- and from DEFAULT_SETTINGS both — AceDB's defaults metatable would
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
			s.colors.npCutaway = deepCopy( DEFAULT_SETTINGS.colors.npCutaway )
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
				s.colors[ k ] = deepCopy( DEFAULT_SETTINGS.colors[ k ] )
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
		-- Out of the PROFILE and out of DEFAULT_SETTINGS both, as in [67].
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
			if s[ k ] == nil then s[ k ] = DEFAULT_SETTINGS[ k ] end
		end
		if type( s.colors ) == "table" then
			for _, k in ipairs( { "bagFrameBg", "bagSlotBg", "bagSlotBorder",
					"bagQuestItem", "bagQuestStarter", "bagNewGlow" } ) do
				if s.colors[ k ] == nil then
					s.colors[ k ] = deepCopy( DEFAULT_SETTINGS.colors[ k ] )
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
			if s[ k ] == nil then s[ k ] = DEFAULT_SETTINGS[ k ] end
		end
		s.version = 76
	end,
	[76] = function( s )
		for key, value in pairs( DEFAULT_SETTINGS ) do
			if key:match( "^np" ) and s[ key ] == nil then s[ key ] = deepCopy( value ) end
		end
		s.colors = s.colors or {}
		for key, value in pairs( DEFAULT_SETTINGS.colors ) do
			if key:match( "^np" ) and s.colors[ key ] == nil then s.colors[ key ] = deepCopy( value ) end
		end
		s.version = 77
	end,
}

function migrateSettings( s )
	if type( s.version ) ~= "number" then s.version = 1 end
	local lastVersion = -1
	while s.version < CURRENT_SETTINGS_VERSION do
		local m = SETTINGS_MIGRATIONS[ s.version ]
		if not m then break end
		m( s )
		if s.version <= lastVersion then break end -- migration forgot to bump version
		lastVersion = s.version
	end
end

--------------------------------------------------------------------------------
-- Phase C (docs/history/libace-migration.md §5): storage rides AceDB-3.0.
--
-- The section name stays "ModernUI_Settings" (invariant §1.2), but its layout
-- becomes AceDB's { profileKeys, profiles = { <name> = <settings> } }.
-- migrateLegacySettings() is a PRE-PASS, not a reimplementation: it converts
-- the legacy flat section (+ the old "ModernUI_Profiles" slots) into that
-- layout and runs the existing v1..vN migration chain on every profile — the
-- same chain keeps serving future version bumps, post-AceDB upgrades need
-- nothing new. AceDB's smart defaults replace deepFillDefaults.
--
-- `settings` stays THE global every module reads: bound to muiData.profile
-- and re-bound in the profile callbacks (AceDB swaps the profile table on
-- SetProfile / CopyProfile / ResetProfile).
--
-- `version` is deliberately EXCLUDED from the AceDB defaults: a value equal
-- to a default can be stripped from the store (removeDefaults/Compact), and
-- a vanished version stamp would re-run the migration chain with its one-shot
-- resets (v12/v14/v16 force colors) on a configured install.
--------------------------------------------------------------------------------

local ACE_DEFAULTS -- built lazily from DEFAULT_SETTINGS (minus `version`)
local function aceDefaults()
	if not ACE_DEFAULTS then
		local p = deepCopy( DEFAULT_SETTINGS )
		p.version = nil
		ACE_DEFAULTS = { profile = p }
	end
	return ACE_DEFAULTS
end

-- Convert pre-AceDB storage into the AceDB section layout. Idempotent: an
-- already-converted section only gets pending per-profile migrations.
-- Returns the legacy active-profile name on first conversion (nil otherwise).
function migrateLegacySettings()
	local raw = userMods.GetGlobalConfigSection(SETTINGS_SECTION)

	if type( raw ) == "table" and type( raw.profiles ) == "table" then
		-- already AceDB-shaped: run pending version migrations per profile
		local changed = false
		for _, prof in pairs( raw.profiles ) do
			if type( prof ) == "table" and type( prof.version ) == "number"
			and prof.version < CURRENT_SETTINGS_VERSION then
				migrateSettings( prof )
				prof.version = CURRENT_SETTINGS_VERSION
				changed = true
			end
		end
		if changed then
			userMods.SetGlobalConfigSection(SETTINGS_SECTION, raw)
		end
		return nil
	end

	if type( raw ) ~= "table" or raw.version == nil then
		return nil -- fresh install: AceDB creates the defaults itself
	end

	-- Legacy flat section: fold it + the old profile slots into AceDB layout.
	local legacy = userMods.GetGlobalConfigSection(PROFILES_SECTION)
	local active = type( legacy ) == "table" and legacy.active or "Default"
	if type( active ) ~= "string" or active == "" then active = "Default" end

	local profiles = {}
	if type( legacy ) == "table" and type( legacy.slots ) == "table" then
		for name, slot in pairs( legacy.slots ) do
			if type( slot ) == "table" then
				migrateSettings( slot )
				-- only stamp UP: data written by a NEWER addon keeps its marker,
				-- else a later upgrade re-runs migrations on new-shaped data
				if ( slot.version or 0 ) < CURRENT_SETTINGS_VERSION then
					slot.version = CURRENT_SETTINGS_VERSION
				end
				profiles[ name ] = slot
			end
		end
	end
	-- the live flat section is the freshest copy of the ACTIVE profile
	migrateSettings( raw )
	if ( raw.version or 0 ) < CURRENT_SETTINGS_VERSION then
		raw.version = CURRENT_SETTINGS_VERSION
	end
	profiles[ active ] = raw

	userMods.SetGlobalConfigSection(SETTINGS_SECTION, {
		profiles = profiles,
		profileKeys = {}, -- this character adopts `active` right after AceDB:New
	})
	return active
end

-- profile-lifecycle listener: rebind `settings`, re-apply the whole UI
local profileListener = {}
local function onProfileEvent()
	npClearUndo()
	if muiData then settings = muiData.profile end
	if settings and type( settings.version ) ~= "number" then
		settings.version = CURRENT_SETTINGS_VERSION
	end
	if applyStockAddons then applyStockAddons() end
	if applyAllRefresh then applyAllRefresh() end
end

function replaceActiveProfile( data )
	-- Keep the active profile table and restore fields omitted by older exports.
	for key in pairs( settings ) do settings[ key ] = nil end
	for key, value in pairs( data ) do settings[ key ] = deepCopy( value ) end
	if muiData then muiData:RegisterDefaults( aceDefaults() ) end
	saveSettings( true )
	onProfileEvent()
end

function loadSettings()
	local legacyActive = migrateLegacySettings()

	muiData = LibStub( "AceDB-3.0" ):New( SETTINGS_SECTION, aceDefaults(), true )

	if legacyActive and muiData:GetCurrentProfile() ~= legacyActive then
		muiData:SetProfile( legacyActive ) -- callbacks not registered yet: no premature ApplyAll
	end

	muiData.RegisterCallback( profileListener, "OnProfileChanged", onProfileEvent )
	muiData.RegisterCallback( profileListener, "OnProfileCopied",  onProfileEvent )
	muiData.RegisterCallback( profileListener, "OnProfileReset",   onProfileEvent )

	local s = muiData.profile
	-- stamp the version for the migration chain (kept out of the defaults —
	-- see the header note); fresh profiles get it here, migrated ones have it.
	if type( s.version ) ~= "number" then
		s.version = CURRENT_SETTINGS_VERSION
	end
	return s
end

function saveSettings( immediate )
	if not muiData then return end
	if immediate then muiData:Save() else muiData:MarkDirty() end
end
