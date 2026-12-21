-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Globals
--------------------------------------------------------------------------------

-- Build-time replaced by CI (GitHub Actions): "vX.Y.Z (sha)".
-- Stays "dev" for local / dev-install builds.
Global( "ADDON_VERSION", "dev" )

Global( "muiTest", nil ) -- Active previews are local to this session.
Global( "MAX_BUFF_SLOTS", 30 )
Global( "PARTY_SLOTS",     6 )
Global( "RAID_SLOTS",     24 )

-- roleUnit keys per slot, built once. The party/raid sweeps look up
-- roleUnit["raid" .. n] for up to 30 slots twice a second, and every one of those
-- lookups used to concatenate a fresh string first.
do
	local party, raid = {}, {}
	for n = 1, PARTY_SLOTS do party[ n ] = "party" .. n end
	for n = 1, RAID_SLOTS  do raid[  n ] = "raid"  .. n end
	Global( "PARTY_ROLE_KEYS", party )
	Global( "RAID_ROLE_KEYS",  raid  )
end
Global( "MINI_BAR_WIDTH",  200 )
Global( "RAID_SLOT_W",   130 )
Global( "MINIMAP_POI_DOTS",   16 )
Global( "MINIMAP_PARTY_DOTS",  5 )
Global( "MINIMAP_SOS_DOTS",    6 )
Global( "MINIMAP_QUEST_DOTS", 12 )
Global( "TOOLTIP_W",       350 )
Global( "TOOLTIP_H",       220 )
Global( "AOPANEL_NAME",    "ModernUI" )
Global( "AVATAR_ARROW",    { r = 1.00, g = 0.20, b = 0.20, a = 1.00 } )

Global( "CURRENT_SETTINGS_VERSION", 77 )
Global( "SETTINGS_SECTION",         "ModernUI_Settings" )
Global( "DEFAULT_SETTINGS",         {} )
Global( "SETTINGS_MIGRATIONS",      {} )

Global( "CLASS_CSS",                {} )
Global( "refreshPartyN",            {} )
Global( "refreshPartyHealthN",      {} )

Global( "PE_EVENTS", {
	"EVENT_OBJECT_HEALTH_CHANGED",
	"EVENT_OBJECT_BUFF_ADDED",
	"EVENT_OBJECT_BUFF_REMOVED",
	"EVENT_OBJECT_BUFF_CHANGED",
} )

Global( "ADDONS_TO_UNLOAD", {
	"Castbar", "TargetSelection", "Buffs", "Minimap", "MiniMap",
} )

-- Stock-addon group mapping. Filled in Init.lua. Declared here as Global so
-- Init.lua can do `STOCK_GROUPS = { ... }` without an implicit-global error.
Global( "STOCK_GROUPS",     {} )
Global( "PLATES_CHILDREN", {} )

-- Player frame
Global( "wtPlayerGroup",    nil )
Global( "wtPlayerName",     nil )
Global( "wtPlayerCombat", nil )
Global( "PVPFLAG_NAME_RESERVE", 18 )   -- px column left of the name reserved for the flag square
Global( "wtPlayerPvpFlag",      nil )  -- war-flag status square (outer/border)
Global( "wtPlayerPvpFlagInner", nil )  -- inner colour
Global( "wtPlayerPvpFlagFill",  nil )  -- green cast-bar-style fill (temporary flag)
Global( "wtTargetPvpFlag",      nil )
Global( "wtTargetPvpFlagInner", nil )
Global( "wtTargetPvpFlagFill",  nil )
Global( "wtPlayerHPBar",    nil )
Global( "wtPlayerHPFill",   nil )
Global( "wtPlayerHPText",   nil )
Global( "wtPlayerHPAbsorb", nil )
-- (Player MP bar removed — Allods has no generic mana pool.)
Global( "wtPlayerCastBar",  nil )
Global( "wtPlayerCastFill", nil )
Global( "wtPlayerCastText", nil )
Global( "wtPlayerCastIcon", nil )
Global( "wtPlayerBuffs",    {} )
Global( "wtPlayerBuffsFrame", nil )  -- separate draggable container for player buffs/debuffs
Global( "wtPlayerAuraBars",    nil )  -- holder for player aura-bars stack
Global( "wtTargetAuraBars",    nil )  -- holder for target aura-bars stack
Global( "wtPlayerAuraBarList", {} )   -- per-bar records (bar/icon/fill/name/time/state)
Global( "wtTargetAuraBarList", {} )

-- DataBars (Tier 1: experience / reputation / spark progress bars).
-- Each is an independent draggable holder; fill/text are looked up into a
-- file-local record in DataBars.lua, so only the holders need globals.
Global( "wtExpBar",        nil )
Global( "wtRepBar",        nil )
Global( "wtSparkBar",      nil )
Global( "wtDataTexts",     nil )
Global( "wtDataTextsText", nil )
Global( "wtPartyWatch",    {} )
Global( "wtRaidWatch",     {} )
Global( "wtPartyDispel",   {} )  -- dispellable-debuff slot wash (party)
Global( "wtRaidDispel",    {} )  -- dispellable-debuff slot wash (raid)
Global( "lastRepFactionId", nil )

-- Target frame
Global( "wtTargetGroup",    nil )
Global( "wtTargetName",     nil )
Global( "wtTargetInfoLine", nil )
Global( "wtTargetHPBar",    nil )
Global( "wtTargetHPFill",   nil )
Global( "wtTargetHPText",   nil )
Global( "wtTargetHPAbsorb", nil )
Global( "wtTargetMPBar",    nil )
Global( "wtTargetMPFill",   nil )
Global( "wtTargetMPText",   nil )
Global( "wtPlayerCastLatency", nil )

-- Width of the spell icon overlay on the cast bar (square, == bar height).
-- The fill (and the latency overlay) start at this offset when an icon is
-- actually shown, so the visible cast-progress area excludes the icon.
Global( "CASTBAR_ICON_W", 18 )

-- BuffSlots refresh modes (see BuffSlots.lua::refreshBuffSlots). Constants
-- so a typo in a caller becomes a luacheck "undefined global" warning rather
-- than silently falling through to the default (mixed-row, no-sort) path.
Global( "BUFF_MODE_SPLIT",        "split"       )
Global( "BUFF_MODE_TARGET_SPLIT", "targetSplit" )

Global( "wtTargetCastBar",  nil )
Global( "wtTargetCastFill", nil )
Global( "wtTargetCastText", nil )
Global( "wtTargetCastIcon", nil )
Global( "wtTargetThreatEdges", {} )  -- 4 thin edge widgets shown on aggro
Global( "wtTargetBuffsFrame",  nil ) -- separate draggable container for target buffs/debuffs

-- Cast icon fallback: name (string) -> textureId. Populated from spellbook,
-- inventory items (usable), mounts, and context actions. Used when an action
-- progress event arrives without a spellId (item-use / mount toggle / context
-- action / mob auto-attack — engine sends only the action name in those cases).
Global( "castIconByName", {} )
Global( "wtTargetBuffs",    {} )

-- Pet/ToT
Global( "wtPetGroup",   nil )
Global( "wtPetName",    nil )
Global( "wtPetHPBar",    nil )
Global( "wtPetHPFill",   nil )
Global( "wtPetHPText",   nil )
Global( "wtPetHPAbsorb", nil )

Global( "wtToTGroup",    nil )
Global( "wtToTBuffs",    {} )
Global( "wtToTName",     nil )
Global( "wtToTHPBar",    nil )
Global( "wtToTHPFill",   nil )
Global( "wtToTHPText",   nil )
Global( "wtToTHPAbsorb", nil )

-- Party
Global( "wtPartyGroup", nil )
Global( "wtPartySlot",  {} )
Global( "wtPartyName",  {} )
Global( "wtPartyHPBar",   {} )
Global( "wtPartyHPFill",  {} )
Global( "wtPartyHPText",  {} )
Global( "wtPartyHPAbsorb",{} )
Global( "wtPartyBuffs",   {} )  -- wtPartyBuffs[n] = bindBuffSlots-shaped slot list
Global( "wtPartyCheck",   {} )  -- ready-check coloured swatch per party slot
Global( "partyMembers", {} )

-- Raid
Global( "wtRaidGroup", nil )
Global( "wtRaidSlot",   {} )
Global( "wtRaidName",   {} )
Global( "wtRaidHPFill",   {} )
Global( "wtRaidHPAbsorb", {} )
Global( "wtRaidBuffs",    {} )  -- wtRaidBuffs[n] = bindBuffSlots-shaped slot list
Global( "wtRaidCheck",    {} )  -- ready-check coloured swatch per raid slot
Global( "raidMembers",  {} )

-- Cast state for target frame: target cast widgets are driven by the
-- targetCast struct (set in Init.lua's cast handlers). mobCasts is a
-- per-mob-id map populated by ALL mob-action events so a target
-- acquired mid-cast can be bootstrapped at swap time.
Global( "mobCasts",     {} )
Global( "refreshRaidN", {} )
Global( "refreshRaidHealthN", {} )

-- Minimap
Global( "wtMinimap",        nil )
Global( "wtMinimapClip",    nil )
Global( "wtMinimapMapLayer",nil )
Global( "wtMinimapHeader",      nil )
Global( "wtMinimapFooter",      nil )  -- left-anchored: FPS only
Global( "wtMinimapFooterTime",  nil )  -- right-anchored: HH:MM:SS
Global( "wtMinimapArrow",   nil )
Global( "wtMinimapPartyDots", {} )
Global( "wtMinimapPOIDots",   {} )
Global( "wtMinimapSosDots",   {} )  -- faction SOS firework calls
Global( "wtMinimapSpouseDot",  nil ) -- single dot for the player's spouse
Global( "wtMinimapQuestDots", {} )  -- quest objectives + return points
Global( "wtMinimapZoomIn",  nil )
Global( "wtMinimapZoomOut", nil )
Global( "minimapState", {
	zonesMapId     = nil,
	geodata        = nil,
	textureSize    = 0,
	lastDir        = 0,
	radiusM        = 100,
	textureApplied = false,  -- set true after SetBackgroundTexture succeeds; retry until then
} )

-- UnitMenu
Global( "wtPartyMenu",         nil )
Global( "wtPartyMenuTitle",    nil )
Global( "wtPartyMenuBtn",      {} )
Global( "unitMenuActiveFrame", nil )

-- Inspect
Global( "wtInspectForm",      nil )  -- hidden holder of the inspect row templates
Global( "inspectState", {
	active     = false,
	targetId   = nil,
	acq        = {},     -- acquisition state, see inspectAcquire (InspectModel.lua)
	mine       = nil,    -- snapshots, see inspectSnapshot
	theirs     = nil,
	dirty      = false,  -- the snapshots changed since the rows were drawn
} )

-- Cast state
Global( "playerCast", { active = false } )
Global( "targetCast", { active = false } )

-- Frame loop
-- Latched "we already hid this bar" flags so OnFrame's idle path doesn't
-- re-issue Show(false) every tick when no cast is in progress.
Global( "_playerCastHidden", true )
Global( "_targetCastHidden", true )

-- Fonts module (Targeter-inspired runtime font config — Fonts.lua reads/writes these)
Global( "FONT_TARGETS", {} )
Global( "FONT_NAMES", {
	"AllodsFantasy",
	"AllodsArial",
	"AllodsTimes",
	"AllodsBold",
} )
Global( "uiHidden",   false )

-- PE / role
Global( "roleUnit",     {} )
Global( "unitWatchers", {} )
Global( "roleRefresh",  {} )
-- role -> health-only repaint (EVENT_OBJECT_HEALTH_CHANGED, PE.lua); a role
-- without one takes roleRefresh.
Global( "roleHealth",   {} )
-- PE can bind the avatar before AuraBars.lua loads on an in-game reload.
Global( "auraBarsRoleChanged", nil )
Global( "auraBarsBuffChanged", nil )

-- Threat indicator combat status cache
Global( "combatStatus", {} )

-- /mui perf probe (Perf.lua): the current one-second bucket (nil = probe off)
-- and role -> bucket field for the per-role refresh counters.
Global( "muiPerfB",        nil )
Global( "PERF_ROLE_FIELD", {} )

-- Buff tooltip
Global( "wtBuffTooltip",     nil )
Global( "wtBuffTooltipName", nil )
Global( "wtBuffTooltipDesc", nil )
Global( "wtBuffTooltipSpellId", nil )
Global( "wtBuffTooltipCaster", nil )
Global( "tooltipActiveRec",  nil )

-- ClassBar (per-class resource readouts: canons, instabilities, etc.).
-- Per-row pip widgets are kept in a file-local table inside ClassBar.lua;
-- only the container + optional chrome layer are needed at the global scope.
Global( "wtClassBar",         nil )
Global( "wtClassBarChrome",   nil )
Global( "wtClassBarTooltip",     nil )
Global( "wtClassBarTooltipText", nil )

-- Resolve / rage bar (cross-class — child of PlayerGroup, lives below
-- the HP/MP bars). Source: unit.GetRage(avatar.GetId()).
Global( "wtPlayerResolveBar",  nil )
Global( "wtPlayerResolveFill", nil )
Global( "wtPlayerResolveText", nil )
Global( "wtConfigBtnReset",   nil )
Global( "wtConfigBtnToggle",  nil )
Global( "wtConfigBtnClose",   nil )
Global( "wtConfigBtnClassHP", nil )
Global( "wtConfigBtnClassName", nil )
Global( "wtConfigBtnShowPet", nil )
Global( "wtConfigBtnShowToT", nil )
Global( "wtConfigBtnShowParty", nil )
Global( "wtConfigBtnPCast",   nil )
Global( "wtConfigBtnTCast",   nil )
Global( "wtConfigBtnThreat",  nil )
Global( "wtConfigBtnTextFmt", nil )
Global( "wtConfigBtnBuffs",   nil )

-- Live settings
Global( "settings", nil )
-- AceDB store behind `settings` (Phase C): muiData.profile IS `settings`;
-- bound in loadSettings(), re-bound by the profile callbacks (Settings.lua).
Global( "muiData", nil )

-- BardDrive-style buff tracker (bard class only). The frame is a draggable
-- container that hosts a grid of cloned BardBuffSlot widgets.  wtBardBuffSlot
-- is keyed by stable internal slot id (see BardBuffs.lua::SLOT_IDS), not by
-- index, because slots are heterogeneous (attack/defense/gain × own/alien/proxy).
Global( "wtBardBuffsFrame", nil )
Global( "wtBardBuffSlot",   {} )  -- slotId -> { slot, icon, fill, time, baseFillW, state = {...} }
