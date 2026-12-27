-- SPDX-License-Identifier: GPL-3.0-or-later

E.VERSION = "dev"
E.revision = ""

E.TestMode.active = nil -- Active previews are local to this session.
E.Auras.MAX_BUFF_SLOTS = 30
E.Roster.PARTY_SLOTS = 6
E.Group.RAID_SLOTS = 24

-- roleUnit keys per slot, built once. The party/raid sweeps look up
-- roleUnit["raid" .. n] for up to 30 slots twice a second, and every one of those
-- lookups used to concatenate a fresh string first.
do
	local party, raid = {}, {}
	for n = 1, E.Roster.PARTY_SLOTS do party[ n ] = "party" .. n end
	for n = 1, E.Group.RAID_SLOTS  do raid[  n ] = "raid"  .. n end
	E.Group.PARTY_ROLE_KEYS = party
	E.Group.RAID_ROLE_KEYS = raid
end
E.Constants.MINI_BAR_WIDTH = 200
E.Group.RAID_SLOT_W = 130
E.Minimap.MINIMAP_POI_DOTS = 16
E.Minimap.MINIMAP_PARTY_DOTS = 5
E.Minimap.MINIMAP_SOS_DOTS = 6
E.Minimap.MINIMAP_QUEST_DOTS = 12
E.Auras.TOOLTIP_W = 350
E.Auras.TOOLTIP_H = 220
E.Config.AOPANEL_NAME = "ModernUI"
E.Minimap.AVATAR_ARROW = { r = 1.00, g = 0.20, b = 0.20, a = 1.00 }

E.Config.CURRENT_SETTINGS_VERSION = 78
E.Config.SETTINGS_SECTION = "ModernUI_Settings"
E.Config.schema = { fields = {}, sections = {}, rows = {}, defaults = {} }
E.Config.SETTINGS_MIGRATIONS = {}

E.Units.CLASS_CSS = {}
E.Group.refreshPartyN = {}
E.Group.refreshPartyHealthN = {}

E.UnitEvents.PE_EVENTS = {
	"EVENT_OBJECT_HEALTH_CHANGED",
	"EVENT_OBJECT_BUFF_ADDED",
	"EVENT_OBJECT_BUFF_REMOVED",
	"EVENT_OBJECT_BUFF_CHANGED",
}

E.Stock.ADDONS_TO_UNLOAD = {
	"Castbar", "TargetSelection", "Buffs", "Minimap", "MiniMap",
}

E.Stock.STOCK_GROUPS = {}
E.Stock.PLATES_CHILDREN = {}

-- Player frame
E.Constants.PVPFLAG_NAME_RESERVE = 18   -- px column left of the name reserved for the flag square
-- (Player MP bar removed — Allods has no generic mana pool.)
E.Player.wtPlayerBuffs = {}
E.AuraBars.wtPlayerAuraBarList = {}   -- per-bar records (bar/icon/fill/name/time/state)
E.AuraBars.wtTargetAuraBarList = {}

E.Group.wtPartyWatch = {}
E.Group.wtRaidWatch = {}
E.Group.wtPartyDispel = {}  -- dispellable-debuff slot wash (party)
E.Group.wtRaidDispel = {}  -- dispellable-debuff slot wash (raid)
E.DataBars.lastRepFactionId = nil

-- Width of the spell icon overlay on the cast bar (square, == bar height).
-- The fill (and the latency overlay) start at this offset when an icon is
-- actually shown, so the visible cast-progress area excludes the icon.
E.Cast.CASTBAR_ICON_W = 18

E.Auras.BUFF_MODE_SPLIT = "split"
E.Auras.BUFF_MODE_TARGET_SPLIT = "targetSplit"

E.Target.wtTargetThreatEdges = {}
-- Cast icon fallback: name (string) -> textureId. Populated from spellbook,
-- inventory items (usable), mounts, and context actions. Used when an action
-- progress event arrives without a spellId (item-use / mount toggle / context
-- action / mob auto-attack — engine sends only the action name in those cases).
E.Cast.castIconByName = {}
E.Target.wtTargetBuffs = {}

E.Target.wtToTBuffs = {}

-- Party
E.Group.wtPartySlot = {}
E.Group.wtPartyName = {}
E.Group.wtPartyHPBar = {}
E.Group.wtPartyHPFill = {}
E.Group.wtPartyHPText = {}
E.Group.wtPartyHPAbsorb = {}
E.Group.wtPartyBuffs = {}  -- wtPartyBuffs[n] = bindBuffSlots-shaped slot list
E.Group.wtPartyCheck = {}  -- ready-check coloured swatch per party slot
E.Roster.partyMembers = {}

-- Raid
E.Group.wtRaidSlot = {}
E.Group.wtRaidName = {}
E.Group.wtRaidHPFill = {}
E.Group.wtRaidHPAbsorb = {}
E.Group.wtRaidBuffs = {}  -- wtRaidBuffs[n] = bindBuffSlots-shaped slot list
E.Group.wtRaidCheck = {}  -- ready-check coloured swatch per raid slot
E.Roster.raidMembers = {}

-- Cast state for target frame: target cast widgets are driven by the
-- targetCast struct (set in Init.lua's cast handlers). mobCasts is a
-- per-mob-id map populated by ALL mob-action events so a target
-- acquired mid-cast can be bootstrapped at swap time.
E.Cast.mobCasts = {}
E.Group.refreshRaidN = {}
E.Group.refreshRaidHealthN = {}

-- Minimap
E.Minimap.wtMinimapPartyDots = {}
E.Minimap.wtMinimapPOIDots = {}
E.Minimap.wtMinimapSosDots = {}  -- faction SOS firework calls
E.Minimap.wtMinimapQuestDots = {}  -- quest objectives + return points
E.Minimap.minimapState = {
	zonesMapId     = nil,
	geodata        = nil,
	textureSize    = 0,
	lastDir        = 0,
	radiusM        = 100,
	textureApplied = false,  -- set true after SetBackgroundTexture succeeds; retry until then
}

-- UnitMenu
E.UnitMenu.wtPartyMenuBtn = {}
E.UnitMenu.unitMenuActiveFrame = nil

-- Inspect
E.Inspect.inspectState = {
	active     = false,
	targetId   = nil,
	acq        = {},     -- acquisition state, see inspectAcquire (InspectModel.lua)
	mine       = nil,    -- snapshots, see inspectSnapshot
	theirs     = nil,
	dirty      = false,  -- the snapshots changed since the rows were drawn
}

-- Cast state
E.Cast.playerCast = { active = false }
E.Cast.targetCast = { active = false }

-- Frame loop
-- Latched "we already hid this bar" flags so OnFrame's idle path doesn't
-- re-issue Show(false) every tick when no cast is in progress.
E.Cast._playerCastHidden = true
E.Cast._targetCastHidden = true

-- Fonts module (Targeter-inspired runtime font config — Fonts.lua reads/writes these)
E.Fonts.FONT_TARGETS = {}
E.Fonts.FONT_NAMES = {
	"AllodsFantasy",
	"AllodsArial",
	"AllodsTimes",
	"AllodsBold",
}
E.Visibility.uiHidden = false

-- PE / role
E.UnitEvents.roleUnit = {}
E.UnitEvents.unitWatchers = {}
E.UnitEvents.roleRefresh = {}
-- role -> health-only repaint (EVENT_OBJECT_HEALTH_CHANGED, UnitEvents.lua); a role
-- without one takes roleRefresh.
E.UnitEvents.roleHealth = {}
-- PE can bind the avatar before AuraBars.lua loads on an in-game reload.
E.AuraBars.AuraBarsRoleChanged = nil
E.AuraBars.AuraBarsBuffChanged = nil

-- Threat indicator combat status cache
E.Units.combatStatus = {}

-- /mui perf probe (Perf.lua): the current one-second bucket (nil = probe off)
-- and role -> bucket field for the per-role refresh counters.
E.Diagnostics.muiPerfB = nil
E.Diagnostics.PERF_ROLE_FIELD = {}

-- Buff tooltip
E.Auras.tooltipActiveRec = nil

-- Live settings
E.Config.profile = nil
E.Config.muiData = nil

-- BardDrive-style buff tracker (bard class only). The frame is a draggable
-- container that hosts a grid of cloned BardBuffSlot widgets.  wtBardBuffSlot
-- is keyed by stable internal slot id (see BardBuffs.lua::SLOT_IDS), not by
-- index, because slots are heterogeneous (attack/defense/gain × own/alien/proxy).
E.ClassBar.wtBardBuffSlot = {}  -- slotId -> { slot, icon, fill, time, baseFillW, state = {...} }
