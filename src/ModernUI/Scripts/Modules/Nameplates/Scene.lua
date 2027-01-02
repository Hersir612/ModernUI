-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates
local Units = E.Units

--------------------------------------------------------------------------------
-- ModernUI :: Nameplates
--
-- HP bar + name over world units. Each assignment has its own Widget3D:
--   1. register the hidden plate in the scene —
--      ctl3d:AddWidget3D( w, size, zeroPos, false, true, cutDistance,
--                         WIDGET_3D_BIND_POINT_HIGH, minK, maxK )
--      where ctl3d is the stock Main addon's MainScreenControl3D;
--   2. object.AttachWidget3D( unitId, ctl3d, w, offsetM ) binds it to a unit.
--   3. on release, hide it, detach where possible and remove it from the scene.
--
-- Architecture:
--   - npOps      — narrow widget/scene backend. The real one (built by
--                  bindNameplates) does all engine calls; tests install a
--                  counting fake, so the state machine runs headless.
--   - npRoster   — makeRoster( factory, cleanup ): objectId → plate record
--                  { id, h, lastPct }. factory pool-acquires + attaches,
--                  cleanup returns hidden 2D widgets to npFree. Keeping those
--                  widgets in a Lua table leaves them with their XDB owner.
--   - selection  — npCollectCandidates() filters avatar.GetUnitList() through
--                  npWanted(), boosts the target, npSelect() takes the top
--                  npCap() by (priority, distance).
--   - events     — spawn/despawn, batched HP, relation, name, dead, target,
--                  zone reset, CANNOT_ATTACH (global stream — reacts only to
--                  OUR tracked ids, everything else is other addons' noise).
--   - 1 Hz tick  — npEnforceTick() from OnSecondTimer: full reconcile
--                  (SetList) + distance cull. Active timers use Scheduler.
--   - profiles   — npUnitType() maps a unit onto one of five profiles and
--                  npT( type, key ) reads its settings. Enabled / NameOnly /
--                  HealthText, size, range, cap and aura visibility are per
--                  type. Keys are FLAT and prefixed —
--                  see DEVELOPER_GUIDE 8 for why nesting was rejected.
--   - marks      — one rim, two sources: the target wins over the cursor
--                  (EVENT_INGAME_UNDER_CURSOR_CHANGED). Non-targets dim with
--                  one SetFade on the plate (npFadeFor, since v3.10).
--                  WidgetSetFade.md says SetFade does not cascade to children,
--                  but on a SCENE-ATTACHED plate it dims the whole thing,
--                  name included (measured in game 2026-08-23): the plate is
--                  composited into a single projected surface.
--   - visibility — combat-only and pet/turret hiding sit at the END of
--                  npWanted, behind their own switches: they are the only
--                  checks that cost extra engine calls per candidate.
--
-- /mui np3d prints a status dump; the sub-probes measure engine facts before
-- a milestone leans on them. Answered and retired: fade / fadekids (SetFade
-- dims a scene-attached plate WHOLE), size (SetWidget3DSize works after
-- registration). Open: scale (zoom or stretch?), interact (what lives in
-- GetInteractorInfo.extended), threat (GetPrimaryTarget coverage per plate).
-- Log/chat strings are ASCII-only (CI re-encodes only Locales/rus.lua).
--------------------------------------------------------------------------------

-- Absolute plate-widget ceiling. The old value (50) was Universe's own
-- CACHE_PANELS_SIZE in AboveHead.lua, not an engine limit: Control3DAddWidget3D
-- .md names no cap at all. A city hides the stock label layer and hands every
-- name to us, so 30 plates left most players nameless — the pool grows lazily,
-- and optional extras are allocated only when visible.
NP.NP_HARD_CAP   = 100
NP.NP_OFFSET_M   = 1.0  -- attach height over Slot_TopFX (probe-tuned)
local NP_3D_CUT_M   = 100   -- engine-side draw cutoff, metres
NP.NP_3D_PX_PER_M = 92  -- 2D px → world metres (110 px ≈ 1.2 m, Universe)
local NP_NAME_H     = 20   -- template: name line height + gap above the bar
local NP_CAST_H     = 5    -- cast strip height (+3px gap above it)
NP.NP_DEBUFF_ICON = 16  -- default debuff icon side; settings.npDebuffSize overrides
NP.NP_DEBUFF_MAX = 12   -- per row type, allocated on demand
local NP_HPTEXT_W   = 44   -- minimum HP-text width at the default font
local NP_HPTEXT_H   = 18   -- ...and its height (XDB)
-- Room for a long name. A scene-attached plate is one projected surface and
-- nothing is drawn outside it, so the name used to end (with an ellipsis) at
-- the edge of the bar. The surface is now this much wider on each side — both,
-- because the plate hangs over the head by its middle — and the bar, the
-- debuffs and the cast strip keep their place in the middle of it. Centered
-- names use both free margins. Side-aligned names start at the bar edge.
local NP_NAME_PAD   = 120
local NP_MARK_W     = 22   -- interaction-marker box (XDB width)
NP.NP_MARK_BIG_W = 32   -- ...and on a marker-ONLY plate, where it is alone
NP.NP_CAST_OVERRUN_MS = 500    -- hide a cast this long past its end (lost FINISH)
NP.NP_CAST_FROZEN_TTL = 30000  -- frozen casts have no end; give them a hard TTL
-- Fallbacks for a layout asked to lay out before anything has told it how big
-- the plate should be (makePlate, and any caller that omits the geometry).
NP.NP_BASE_W    = 110
NP.NP_BASE_BARH = 12
-- Clamps, not trust. These values are user-editable AND travel between players
-- in shared profiles, exactly like npMaxCount, and a plate 900 px wide would
-- own the screen. Same treatment npCap() gives the plate budget.
NP.NP_W_MIN, NP.NP_W_MAX       = 60, 300
NP.NP_BARH_MIN, NP.NP_BARH_MAX = 6, 48
NP.NP_SELECTION_GRACE_MS = 300  -- ignore a brief selection miss during a visible cast
NP.NP_CAST_RETURN_MS = 1500     -- allow one reconcile tick to rediscover the caster
local NP_FADE_IN_MS = 200  -- new plate fades in over this (npFadeIn)

local wtNpHost      -- NameplatesHost — plate parent + template holder
---@type Control3DSafe?
local npCtl3D       -- host scene control (foreign: stock "Main" addon)

-- Widget backend; bindNameplates installs the real one, the harness a fake.
NP.ops = false

NP.npFree = {}      -- hidden plate handles outside the 3D scene
NP.npAllocated = 0  -- active and pooled 2D widgets (≤ NP_HARD_CAP)
local npSerial = 0     -- unique widget names when a failed widget is replaced
-- Remember only the deadline for a returning caster. An id can be
-- recycled, so never carry its spell or widget across a despawn.
NP.returningCasters = {}
NP.seenUnits = {}  -- includes units outside the plate range, filters and cap
NP.npBlacklist = {}  -- [id] = true after CANNOT_ATTACH, until despawn/zone
NP.npUiHidden = false
NP.npCurrentTarget = nil
NP.npHoverId = nil   -- EVENT_INGAME_UNDER_CURSOR_CHANGED, target wins over it

-- Silent-failure counters, dumped by /mui np3d. Ticks are mute by design
-- (no logging from timer context), so this is the only visibility.
-- castEarly/castOnTime and castDelta are a MEASUREMENT, not a feature: the
-- hold-after-fail cast bar (backlog B6) needs to tell "finished" from
-- "interrupted", and EVENT_MOB_ACTION_PROGRESS_FINISH carries only an id. The
-- only proxy available is how early FINISH lands against the announced end, so
-- the milestone ships the counters and lets the numbers decide the feature.
NP.npStat = { ticks = 0, recons = 0, cands = 0, attaches = 0,
	factoryNil = 0, cannotAll = 0, cannotOurs = 0, reused = 0,
	sceneAddFailed = 0, sceneRemoveFailed = 0,
	resizes = 0, fades = 0, cutaways = 0,
	castGrace = 0, castRechecks = 0, castResumed = 0,
	castEarly = 0, castOnTime = 0, castDelta = {} }

--------------------------------------------------------------- scene resolve

-- The main 3D control lives in the stock "Main" addon (see Control3D.AddWidget3D
-- in the Allods Lua API reference); foreign tree — Unchecked lookups only (a Checked
-- miss logs an engine error + stack per call).
function NP.NpResolveControl3D()
	if npCtl3D and npCtl3D.IsValid and npCtl3D:IsValid() then return npCtl3D end
	npCtl3D = nil
	local main = common.GetAddonMainForm( "Main" )
	if main then
		local ctl = main:GetChildUnchecked( "MainScreenControl3D", false )
		---@cast ctl Control3DSafe?
		npCtl3D = ctl
	end
	return npCtl3D
end

--------------------------------------------------------------- real backend

-- The bar background never doubles as the target highlight: the missing-HP
-- area must stay dark like the target unit frame's bar. The highlight is the
-- NpTargetGlow rim behind the (2px-inset) bar instead.
local _npBgBuf = { r = 0, g = 0, b = 0, a = 1 }
local function npBarBgColor( fill )
	local c = Config.profile and Config.profile.colors or nil
	local base = (c and c.npBarBg) or { r = 0.10, g = 0.10, b = 0.10, a = 0.85 }
	if not (Config.profile and Config.profile.npBackdropFromFill and fill) then return base end
	-- ElvUI tints the plate backdrop with the fill colour at 35%: the RGB
	-- scales, the alpha stays the configured one. Own buffer on purpose —
	-- Bars.lua _dimBuf is shared, and a second caller inside one paint would
	-- overwrite the first one result.
	_npBgBuf.r, _npBgBuf.g, _npBgBuf.b = fill.r * 0.35, fill.g * 0.35, fill.b * 0.35
	_npBgBuf.a = base.a or 1
	return _npBgBuf
end

-- Elite marks. unit.GetQuality answers UNIT_QUALITY_COMMON for players by
-- documentation (UnitGetQuality.md) — unlike unit.HasBossPlate, which throws a
-- C-side "not a Mob?" and takes the whole reconcile chunk with it. The player
-- gate stays anyway as defence in depth. The mark table is built on FIRST USE,
-- not at chunk load: an undeclared global read aborts the chunk in this Lua, so
-- the engine enums are only touched once GetQuality itself is known to exist.
local npQualityMarks = nil
function NP.NpQualityApi()
	return type( unit.GetQuality ) == "function"
end

local function npQualityMark( id )
	if not Config.profile.npQualityMark or not NP.NpQualityApi() then return "" end
	if object.IsPlayer( id ) then return "" end
	if not npQualityMarks then
		npQualityMarks = {
			[ UNIT_QUALITY_ELITE ]        = "+",
			[ UNIT_QUALITY_FLAVOR_ELITE ] = "+",
			[ UNIT_QUALITY_MINI_BOSS ]    = "+",
			[ UNIT_QUALITY_BOSS ]         = "++",
			[ UNIT_QUALITY_RAID_BOSS ]    = "++",
			[ UNIT_QUALITY_RAID_ELITE ]   = "++",
		}
	end
	return npQualityMarks[ unit.GetQuality( id ) ] or ""
end

-- Unit type already carries the relation, including the neutral NPC case.
local reaction = { ENEMY_NPC="ColorRed", FRIENDLY_NPC="ColorGreen", NEUTRAL_NPC="ColorYellow" }

local function levelColor( lvl, mine )
	if not Config.profile.npLevelDiffColor or not lvl or not mine or mine <= 0 then return "ColorWhite" end
	local d = lvl - mine
	if d >= 5  then return "ColorRed"        end
	if d >= 3  then return "ColorWarmRed"    end
	if d >= 1  then return "ColorWarmYellow" end
	if d >= 0  then return "ColorYellow"     end
	if d >= -4 then return "ColorGreen"      end
	return "ColorGray60"
end

local tints = { ColorWhite=true, ColorRed=true, ColorYellow=true, ColorGreen=true, ColorWarmYellow=true }
function NP.NameTint( kind )
	local tint = NP.NpT( kind, "NameTint" )
	return tints[tint] and tint or nil
end

function NP.NameColor( kind, class, threat )
	if Config.profile.npThreatMode == "name" and threat then
		return (threat == "bad" or threat == "healer") and "ColorRed" or "ColorGreen"
	end
	return NP.NameTint( kind ) or reaction[kind]
		or (Config.profile.npClassColors and class and Units.CLASS_CSS[class]) or "ColorWhite"
end

local function setLevelColor( h, css )
	if h.levelCss == css then return end
	h.nameW:SetClassVal( "levelColor", css )
	h.levelCss = css
end

-- Cache each tag on its owning handle. Only a change to the visible string
-- needs another previous-frame measurement. SetFormat invalidates all tags.
function NP.NpSetName( h, name, css, level, mine, mark )
	local w, first = h.nameW, h.nameValue == nil
	mark = mark or ""
	if h.nameValue ~= name or h.nameUpper ~= h.uppercase then
		h.nameValue, h.nameUpper = name, h.uppercase
		local text = userMods.ToWString( name )
		w:SetVal( "text", h.uppercase and text:ToUpper() or text )
	end
	if first or h.nameLevel ~= level then
		h.nameLevel = level
		h.levelText = level and " " .. tostring( level ) or ""
		w:SetVal( "level", userMods.ToWString( h.levelText ) )
	end
	if first or h.nameMark ~= mark then
		h.nameMark = mark
		w:SetVal( "mark", userMods.ToWString( mark ) )
	end
	if h.nameCss ~= css then
		h.nameCss = css
		w:SetClassVal( "color", css )
	end
	setLevelColor( h, reaction[h.unitType] and levelColor( level, mine ) or css )
	local line = name .. h.levelText .. mark
	if h.nameText ~= line then
		h.nameText = line
		if h.backdrop or h.centerLong then NP.view.nameBackdrop( h ) end
	end
end

-- Which rim a plate wears. The target beats the cursor: hovering the unit you
-- already target must not repaint the rim in the hover colour.
function NP.NpMarkFor( id )
	if id ~= nil and id == NP.npCurrentTarget then return "target" end
	if id ~= nil and id == NP.npHoverId then return "hover" end
	return nil
end

-- Health buckets. A threshold of 0 disables it, and the critical one wins.
function NP.NpHpBucket( pct )
	local crit = Config.profile.npCriticalHealthPct or 0
	local low  = Config.profile.npLowHealthPct or 0
	if crit > 0 and pct <= crit then return "crit" end
	if low  > 0 and pct <= low  then return "low"  end
	return "full"
end

function NP.NpThreatPaint( state )
	if Config.profile.npThreat then return state end
end

local function npFillColor( id, bucket, threat )
	local c = Config.profile.colors
	-- A mob another player tagged is loot-locked to them. Grey beats relation
	-- AND health: the plate is saying "not yours", which outranks "hurt".
	-- Tag APIs read as mob-only by their wording, hence the player gate.
	if Config.profile.npTappedColor and not object.IsPlayer( id )
			and type( unit.IsTagged ) == "function" and unit.IsTagged( id )
			and not unit.IsTaggedByMainPlayer( id ) then
		return c.npTapped
	end
	-- Threat outranks health, and loses to tapped. The order is the order of
	-- what the colour is telling you to DO: a mob locked to someone else is not
	-- yours whoever it is hitting; a mob hitting the wrong player is an
	-- instruction; a health bucket is only information.
	if threat and Config.profile.npThreatMode == "fill" then return NP.rules.threatColor( threat ) end
	if bucket == "crit" then return c.npHealthCrit end
	if bucket == "low"  then return c.npHealthLow  end
	local tint = NP.rules.tint( id )
	if tint then return tint end
	if Config.profile.npClassColors and object.IsPlayer( id ) then
		local cls = Units.UnitClass( id )
		local cc = cls and Config.profile.classColors[ cls.className ]
		if cc then return cc end
	end
	if object.IsEnemy( id ) then return c.npEnemy end
	if object.IsFriend( id ) then return c.npFriendly end
	return c.npNeutral
end

-- The mark layer modulates its texture by the background colour: opaque white
-- to show stock art as drawn, fully transparent in glyph mode, because a
-- texture-less EmptyScalingLayer renders WHITE and would put a bright square
-- over the unit's head. The glyph itself is coloured by CSS class on the text
-- child, so no RGB table is needed here any more.
local NP_COLOR_CLEAR = { r = 0, g = 0, b = 0, a = 0 }
local NP_COLOR_SOLID = { r = 1, g = 1, b = 1, a = 1 }

-- The fill colour no longer knows about the target. Dimming used to live here,
-- through dimColorAlpha, because WidgetSetFade.md says SetFade does not cascade
-- to children and Target.lua had chosen colour for that reason. On a
-- SCENE-ATTACHED plate that turned out to be false — measured in game
-- 2026-08-23, one SetFade on the plate dims the whole thing, because the plate
-- is composited into a single projected surface. So the dim moved out to
-- npFadeFor: one call instead of six, and it finally reaches the NAME, which
-- colour alpha never could.
local function npFinalFill( id, bucket, threat )
	return npFillColor( id, bucket, threat )
end

-- Every fill a live plate paints goes through here, so the health bucket and
-- the threat state can never knock each other off the bar.
function NP.NpRecFill( rec )
	return npFinalFill( rec.id, rec.hpBucket, NP.NpThreatPaint( rec.threat ) )
end

-- Width of the plate's surface for a bar this wide: the bar plus the room for
-- a long name on each side. Global for the harness.
function NP.NpBoxWidth( w )
	return w + 2 * NP_NAME_PAD
end

NP.layoutGeneration = 0
function NP.TopSpace()
	return (Config.profile.npArrows == "top" or Config.profile.npArrows == "both") and
		(Config.profile.npArrowSize + Config.profile.npArrowGap + 5) or 0
end

local function nameFont( h )
	local kind = h and h.unitType
	if NP.NpT( kind, "CustomSize" ) then
		return math.min( 24, math.max( 10, NP.NpT( kind, "NameSize" ) or 16 ) )
	end
	return Config.profile.npNameFont
end

function NP.NameHeight( h )
	return math.max( NP_NAME_H, nameFont( h ) + 4, Config.profile.npScaleText and 30 or 0 )
end

-- The name-only mode has no guaranteed aura band for interaction
-- icons. Keep the mark below the target arrow and above all text.
function NP.MarkerHeight( h, nameOnly, markOnly )
	if nameOnly and not markOnly and h and h.hasMark then
		return NP_MARK_W + 2
	end
	return 0
end

function NP.CastHeight()
	local s = Config.profile
	return math.max( s.npCastHeight or NP_CAST_H,
		(s.npCastTimer or s.npCastVictim or s.npCastName) and s.npCastFont+4 or 0,
		s.npCastIcon ~= "off" and 14 or 0 )
end

-- The aura band sits above the detail row. Leave the marker its full
-- height on small aura grids and keep both lines clear of negative offsets.
function NP.AboveName( h, nameOnly )
	local s = Config.profile
	local band = (not nameOnly or s.npAuraNames) and NP.NpAuraHeight() or 0
	if not nameOnly and h and h.hasMark then
		band = math.max( band, NP_MARK_W + 2 - NP.TopSpace() )
	end
	if h and h.detailText then band = band + NP.rules.detailHeight end
	return band + math.max( 0, -s.npNameOffset )
end

-- Only occupied columns count. A non-target can use the resource
-- margin even when the class resource option is enabled.
function NP.nameRoom( h, layout )
	local extras = h.extras
	local left, right = h.pad, h.pad
	if h.labelInside or h.nameArrows then
		left, right = 0, 0
	elseif extras then
		if extras.BadgeText and extras.BadgeText.on or extras.SampleCC and extras.SampleCC.on then
			left = 0
		elseif extras.Range and extras.Range.on then
			left = h.pad - extras.Range.x - extras.Range.width - 2
		end
		if extras.ClassResource and extras.ClassResource.on then
			right = h.pad - extras.ClassResource.width - 2
		end
	end
	if h.centerLong or h.labelAlign == "center" then
		left = math.min( left, right )
		right = left
	elseif h.labelAlign == "right" then right = 0
	else left = 0 end
	local x, width = h.pad-left, h.labelBase+left+right
	if h.labelX == x and h.labelWidth == width then return end
	h.labelX, h.labelWidth = x, width
	if not layout then NP.view.nameBackdrop( h ) end
end

local function npMakeRealOps()
	local ops = {}

	-- A plate part's shown state, kept on the handle (h[key]). Every Show of
	-- such a part goes through here, so the memory is exact; it saves the
	-- widget call on each HP paint of a steady plate (the HP text and the
	-- cutaway were re-shown on every health change).
	local function npShowPart( h, w, key, on )
		if h[ key ] ~= on then
			h[ key ] = on
			w:Show( on )
		end
	end

	-- Limit animation to the old and new targets. Pooled widgets must
	-- never receive a late resize from their previous attachment.
	local resizing = {}
	local function resize( h, width )
		local ctl = h.scene
		if not (ctl and ctl:IsValid() and ctl.SetWidget3DSize) then return end
		ctl:SetWidget3DSize( h.w, { sizeX = width / NP.NP_3D_PX_PER_M, sizeY = 0 } )
		h.sceneW = width
		NP.npStat.resizes = NP.npStat.resizes + 1
	end

	local function npSyncScene( h )
		resizing[ h ] = nil
		if h.sceneW == h.wantSceneW then return end
		if Config.profile.npSmoothTarget and h.sceneW and h.animate then
			resizing[ h ] = { start=common.GetAbsTimeMs(), width=h.sceneW }
		else
			resize( h, h.wantSceneW )
		end
	end

	function ops.animate( now )
		for h, transition in pairs( resizing ) do
			local t = math.min( 1, math.max( 0, (now-transition.start)/140 ) )
			local width = math.floor( transition.width + (h.wantSceneW-transition.width)*t + 0.5 )
			if width ~= h.sceneW then resize( h, width ) end
			if t >= 1 then resizing[ h ] = nil end
		end
	end

	function ops.ready()
		return (wtNpHost and NP.npPlateDesc and NP.NpResolveControl3D()) and true or false
	end

	function ops.makePlate( sample, parentOverride )
		if not sample and NP.npAllocated >= NP.NP_HARD_CAP then return nil end
		local parent = parentOverride or (sample and mainForm or wtNpHost)
		local w = parent:CreateChildByDesc( NP.npPlateDesc )
		if not (w and w.IsValid and w:IsValid()) then return nil end
		if sample then
			w:SetName( "SamplePlate" .. sample )
			w:SetPriority( 300 )
		else
			NP.npAllocated = NP.npAllocated + 1
			npSerial = npSerial + 1
			w:SetName( "Nameplate" .. npSerial )
		end
		w:Show( false )
		local bar = w:GetChildChecked( "NpBar", false )
		local cast = w:GetChildChecked( "NpCastBar", false )
		local h = {
			w     = w,
			nameW = w:GetChildChecked( "NpName", false ),
			glow  = w:GetChildChecked( "NpTargetGlow", false ),
			bar   = bar,
			fill  = bar and bar:GetChildChecked( "Fill", false ) or nil,
			cut   = bar and bar:GetChildChecked( "NpCutaway", false ) or nil,
			cast  = cast,
			hpText = w:GetChildChecked( "NpHealthText", false ),
			mark   = w:GetChildChecked( "NpMark", false ),
			castFill = cast and cast:GetChildChecked( "Fill", false ) or nil,
			debuffs = {},
		}
		-- The mark is ONE swappable layer: the stock texture goes straight on
		-- it, and the text child is the fallback. Four drawn icon panels used to
		-- hang here as a middle rung; the stock art made them dead weight —
		-- four widgets on every plate, a hundred plates in a city.
		if h.mark then
			h.markText = h.mark:GetChildChecked( "NpMarkText", false )
		end
		-- Debuff icon slots: one hidden template in the XDB, clones in Lua.
		-- Each slot carries the shared BuffStackText child (stack counter).
		local dTpl = w:GetChildChecked( "NpDebuffSlot", false )
		local dDesc = dTpl and dTpl:GetWidgetDesc()
		if dDesc then
			h.debuffDesc = dDesc
			for i = 1, 4 do
				local slot = w:CreateChildByDesc( dDesc )
				if slot and slot.IsValid and slot:IsValid() then
					slot:SetName( "NpDebuff" .. i )
					h.debuffs[ i ] = {
						w = slot,
						stack = slot:GetChildChecked( "BuffStackText", false ),
					}
				end
			end
		end
		return h
	end

	local function setNameFont( h, size, align )
		if not h.nameW then return end
		if h.fontKey ~= size or h.fontAlign ~= align then
			h.fontKey, h.fontAlign = size, align
			NP.view.font( h.nameW, size, align, true )
			h.nameW:SetPriority( 6 )
			h.nameValue, h.nameCss, h.levelCss = nil, nil, nil
		end
	end

	local function placeHealth( h, s, hpTextOn, inside, nameSize, hpSize )
		-- Budget for "100%" at the scaled font once per layout. Reserve
		-- the whole column even while full health is hidden, so damage
		-- never causes a name to move or triggers a measurement.
		local arrows = (s.npArrows == "both" or s.npArrows == "sides") and s.npArrowSize+s.npArrowGap or 0
		local gap = 3
		local inset = 4
		local width = math.max( NP_HPTEXT_W, math.ceil( hpSize*3.5 )+2 )
		local nameRoom = inside and s.npShowName and nameSize+6 or 0
		local hpInside = s.npHpInside and h.fullW >= inset+width+gap+nameRoom
		if not hpInside then
			-- Very large fonts and side arrows share the outer margin.
			width = math.min( width, h.pad-gap-arrows )
			hpSize = math.min( hpSize, math.floor( (width-2)/3.5 ) )
		end
		h.hpInside, h.hpWidth = hpInside, width
		h.labelBase = h.fullW - ((inside and hpInside and hpTextOn) and (inset+width+gap) or 0)
		if not h.hpText then return end
		if h.hpFont ~= hpSize or h.hpAlignedInside ~= hpInside then
			if h.hpFont or hpSize ~= 12 or hpInside then
				NP.view.font( h.hpText, hpSize, hpInside and "right" or "left" )
				h.hpText:SetPriority( 6 )
			end
			h.hpFont, h.hpAlignedInside = hpSize, hpInside
		end
		local tp = h.hpText:GetPlacementPlain()
		if type( tp ) == "table" then
			tp.posX, tp.sizeX = 0, width
			tp.highPosX = hpInside and h.pad+inset or h.pad-gap-width-arrows
			tp.sizeY = math.max( NP_HPTEXT_H, hpSize+3 )
			tp.posY = h.barY + math.floor( (h.bh - tp.sizeY) / 2 ) + s.npHpOffset
			h.hpText:SetPlacementPlain( tp )
		end
	end

	local function placeLabels( h, s, hpTextOn, inside, nameSize, hpSize )
		h.labelHeight = nameSize + 2
		h.labelY = (inside and h.barY + math.floor( (h.bh-h.labelHeight)/2 ) or h.nameY) + s.npNameOffset
		h.labelInside, h.labelAlign = inside, s.npNameAlign
		h.nameAlign = s.npNameAlign
		placeHealth( h, s, hpTextOn, inside, nameSize, hpSize )
	end

	-- A lone mark or a mark above a name is centered. On a full plate
	-- it shares the right edge of the aura band.
	local function placeMarker( h, w, pad, markOnly, markH )
		if h.mark then
			local mp = h.mark:GetPlacementPlain()
			if type( mp ) == "table" then
				local mw = markOnly and NP.NP_MARK_BIG_W or NP_MARK_W
				mp.sizeX, mp.sizeY = mw, mw
				mp.posY = markH > 0 and NP.TopSpace() or 0
				if markOnly or markH > 0 then
					mp.alignX = WIDGET_ALIGN_LOW
					mp.posX = pad + math.floor( (w - mw) / 2 )
					mp.highPosX = mp.posX
				else
					mp.alignX = WIDGET_ALIGN_HIGH
					mp.posX, mp.highPosX = 0, pad
				end
				h.mark:SetPlacementPlain( mp )
			end
		end
	end

	function ops.setLayout( h, hpTextOn, markOnly, nameOnly, w, barH )
		-- Recorded before the skip-guard so ops.setMark can trust it even on a
		-- pass that changes nothing else.
		h.nameOnlyOn = (nameOnly or markOnly) and true or false
		local rim = Config.profile.npTargetGlowSize or 2
		-- A dozen placement round-trips per plate and up to a hundred plates:
		-- skip the whole pass when nothing that shapes it has moved. This runs
		-- on every pool acquire, so the common case is exactly a repeat.
		local icon = NP.NpDebuffIcon()
		local rowH = icon + 2
		local markH = NP.MarkerHeight( h, nameOnly, markOnly )
		local above = NP.AboveName( h, nameOnly )
		local key = NP.layoutGeneration .. "/" .. (h.unitType or "") .. "/" .. markH .. "/" .. above .. "/" .. w .. "/" .. barH .. "/" .. rim .. "/" .. icon
			.. "/" .. tostring( hpTextOn and true or false )
			.. "/" .. tostring( markOnly and true or false )
			.. "/" .. tostring( nameOnly and true or false )
		if h.layoutKey == key then
			if h.styleCleared then NP.nameRoom( h, true ); NP.view.healthStyle( h ) end
			return
		end
		h.layoutKey = key
		-- A trimmed box moves the name to the top of what is left; the full one
		-- keeps its band under the debuff row.
		local pad = NP_NAME_PAD
		local s = Config.profile
		local top = NP.TopSpace() + markH
		local nameY = top + above
		local scale = s.npScaleText and math.min( 1.5, math.max( 0.8, w / NP.NP_BASE_W ) ) or 1
		local nameSize = math.min( 26, math.floor( nameFont(h) * scale + 0.5 ) )
		local hpSize = math.floor( s.npHpFont * scale + 0.5 )
		local inside = s.npNameInside and not nameOnly
		-- A tall percentage can extend above a thin bar. Keep its top below
		-- the name, even if a long line reaches into the right margin.
		local nameH = NP.NameHeight( h )
		h.hpClearance = 0
		if hpTextOn and not inside and not nameOnly and s.npShowName then
			local hpTop = math.floor( (barH - math.max( NP_HPTEXT_H, hpSize+3 ))/2 ) + s.npHpOffset
			h.hpClearance = math.max( 0, nameSize+2+s.npNameOffset-nameH-hpTop )
		end
		local barY = nameY + nameH + h.hpClearance
		h.markOnly, h.pad, h.barY, h.bh, h.nameY, h.nameH, h.top = markOnly, pad, barY, barH, nameY, nameH, top
		h.castHeight = NP.CastHeight()
		h.castY = barY + barH + s.npCastGap
		h.castFillW = math.floor( (w-4) * s.npCastWidth/100 )
		h.castX = pad + math.floor( (w-h.castFillW)/2 )
		h.fullW = w
		h.backdrop = NP.NpT(h.unitType, "NameBackdrop")
		h.uppercase = NP.NpT(h.unitType, "Uppercase")
		h.centerLong = not inside and NP.NpT( h.unitType, "CenterLongNames" )
		h.barMinimum = not nameOnly and NP.NpT( h.unitType, "NameBackdropWidth" ) == "bar"
		-- A centered TextView can measure across both margins without first
		-- flashing the name at the far left or right of the surface.
		setNameFont( h, nameSize, h.centerLong and "center" or s.npNameAlign )
		local p = h.w:GetPlacementPlain()
		if type( p ) == "table" then
			p.sizeX = NP.NpBoxWidth( w )
			p.sizeY = NP.NpBoxHeight( barH, nameOnly, markOnly, h )
			h.w:SetPlacementPlain( p )
		end
		for i, slot in ipairs( h.debuffs ) do
			local sp = slot.w:GetPlacementPlain()
			if type( sp ) == "table" then
				sp.posX, sp.posY = pad + (i - 1) * rowH, 0
				sp.sizeX, sp.sizeY = icon, icon
				slot.w:SetPlacementPlain( sp )
			end
		end
		if h.bar then
			h.bar:SetPlacementPlain( { posX=pad+rim, highPosX=pad+rim, posY=barY, sizeY=barH } )
		end
		if h.glow then
			local gp = h.glow:GetPlacementPlain()
			if type( gp ) == "table" then
				gp.posY, gp.sizeY = barY - rim, barH + rim * 2
				gp.posX, gp.highPosX = pad, pad
				h.glow:SetPlacementPlain( gp )
			end
		end
		if h.cast then
			local cp = h.cast:GetPlacementPlain()
			if type( cp ) == "table" then
				cp.posY, cp.sizeY = h.castY, h.castHeight
				cp.posX, cp.highPosX = h.castX, 2*pad+w-h.castX-h.castFillW
				h.cast:SetPlacementPlain( cp )
			end
		end
		placeLabels( h, s, hpTextOn, inside, nameSize, hpSize )
		if h.hpText and not hpTextOn then npShowPart( h, h.hpText, "hpTextShown", false ) end
		placeMarker( h, w, pad, markOnly, markH )
		-- Fill references the painters use, so setHp and castSync never read
		-- geometry of their own. The bar is inset by the rim per side (that is
		-- where NpTargetGlow shows through), the cast strip by 2.
		h.barFillW   = w - 2 * rim
		-- Only changes to the rendered line invalidate the measurement.
		if h.backdrop or h.centerLong then
			h.nameGeometry = table.concat( { nameSize, tostring( h.uppercase ), scale,
				w, barH, h.labelBase, h.labelY }, "/" )
		end
		NP.nameRoom( h, true )
		NP.view.healthStyle( h )
		h.wantSceneW = NP.NpBoxWidth( w )
		if h.scene then npSyncScene( h ) end
		if h.debuffEntries then ops.setDebuffs( h, h.debuffEntries ) end
	end

	-- Separate from paintStatic: a bucket change repaints the fill (and the
	-- backdrop that tracks it) without touching name, glow or debuffs.
	function ops.setFillColor( h, color )
		if h.fill then h.fill:SetBackgroundColor( color ) end
		if h.bar  then h.bar:SetBackgroundColor( npBarBgColor( color ) ) end
	end

	-- Interaction marker: the engine own texture when it offers one, else a
	-- glyph for "this one has a quest". Named setInteractMark, not setMark —
	-- that one is the target/cursor rim.
	function ops.setInteractMark( h, tex, glyph, css )
		if not h.mark then return end
		if tex then
			-- The layer modulates the texture by the background colour, so it
			-- has to be opaque white here and fully transparent in glyph mode —
			-- a texture-less EmptyScalingLayer renders WHITE by default and
			-- would put a bright square over the unit head.
			h.mark:SetBackgroundColor( NP_COLOR_SOLID )
			h.mark:SetBackgroundTexture( tex )
			if h.markText then h.markText:Show( false ) end
			h.mark:Show( true )
		elseif glyph then
			h.mark:SetBackgroundColor( NP_COLOR_CLEAR )
			if h.markText then
				h.markText:SetVal( "text", userMods.ToWString( glyph ) )
				h.markText:SetClassVal( "color", css or "ColorYellow" )
				h.markText:Show( true )
			end
			h.mark:Show( true )
		else
			h.mark:Show( false )
		end
	end

	-- Area damage repeats the same percentages across plates. Share the
	-- converted labels, but never retain arbitrary current-health values.
	local percentText = {}
	function ops.setHpText( h, str )
		if not h.hpText then return end
		if str and str ~= "" then
			local text = percentText[ str ]
			if not text then
				text = userMods.ToWString( str )
				if str == "100%" or str:match( "^%d%d?%%$" ) then percentText[ str ] = text end
			end
			h.hpText:SetVal( "text", text )
			npShowPart( h, h.hpText, "hpTextShown", true )
		else
			npShowPart( h, h.hpText, "hpTextShown", false )
		end
	end

	function ops.recolorLevel( h, mine )
		if h.nameLevel and reaction[h.unitType] and not h.markOnly then
			setLevelColor( h, levelColor( h.nameLevel, mine ) )
		end
	end

	function ops.paintName( h, id, threat )
		if not h.nameW then return end
		local s, npc = Config.profile, reaction[h.unitType]
		local name = object.GetName( id )
		local raw = s.npShowLevel and unit.GetLevel( id )
		local level = raw and raw > 0 and raw or nil
		local mine = npc and level and s.npLevelDiffColor and avatar.IsExist() and unit.GetLevel( avatar.GetId() )
		local class = not npc and s.npClassColors and Units.UnitClass( id )
		local css = NP.NameColor( h.unitType, class and class.className, threat )
		NP.NpSetName( h, name and userMods.FromWString( name ) or "", css, level, mine, npQualityMark( id ) )
	end

	function ops.paintStatic( h, id, mode, threat )
		if h.nameW then
			ops.paintName( h, id, threat )
			h.nameW:Show( not h.markOnly and not h.replaced and (Config.profile.npShowName or h.nameOnlyOn) )
		end
		local fill = npFinalFill( id, nil, threat )
		if h.bar  then h.bar:SetBackgroundColor( npBarBgColor( fill ) ) end
		if h.fill then h.fill:SetBackgroundColor( fill ) end
		ops.setMark( h, mode )
	end

	function ops.setMark( h, mode )
		NP.view.mark( h, mode )
		if not h.glow then return end
		-- The rim frames the HP bar. A name-only or marker-only plate has no
		-- bar, so there is nothing to frame and the rim would just be a
		-- full-width white strip hanging under the icon — which is exactly
		-- what a targeted merchant looked like in game. The invariant lives
		-- here rather than at the four call sites, because it is a property of
		-- the widget, not of whoever happens to be asking.
		if h.nameOnlyOn then h.glow:Show( false ); return end
		local on = false
		if mode == "target" then on = Config.profile.npTargetHighlight and Config.profile.npTargetRim
		elseif mode == "hover" then on = Config.profile.npHoverHighlight and Config.profile.npHoverRim
		end
		if on then
			h.glow:SetBackgroundColor( mode == "target"
				and Config.profile.colors.npTargetBorder or Config.profile.colors.npHoverBorder )
		end
		h.glow:Show( on )
	end

	-- Name-only mode (friendly units): the whole bar block hides, the name
	-- stays. Cast/debuff paints are gated module-side by rec.nameOnly.
	-- Marker-only plate: the unit profile is off, we are here purely because the
	-- stock layer we hid was carrying its quest or portal mark.
	function ops.setMarkOnly( h, on )
		if h.nameW then h.nameW:Show( not on and (Config.profile.npShowName or h.nameOnlyOn) ) end
		if h.hpText and on then npShowPart( h, h.hpText, "hpTextShown", false ) end
	end

	function ops.setNameOnly( h, on )
		local off = not on
		if h.bar then h.bar:Show( off ) end
		if h.hpText and on then npShowPart( h, h.hpText, "hpTextShown", false ) end
		if h.cast and on then h.cast:Show( false ) end
		if on and h.glow then h.glow:Show( false ) end
	end

	function ops.setHp( h, pct )
		E.Bars.SetFillPercent( h.fill, pct, h.barFillW or (NP.NP_BASE_W - 4), Config.profile.npHpSmooth )
	end

	-- The damage tail. Percentages in, pixels here: the module has no business
	-- knowing the bar width, and this way a target's enlarged plate gets a
	-- proportionally longer tail for free. Engine-side shrink, so no frame
	-- handler — the same relaunch-only pattern castSync uses.
	function ops.setCutaway( h, fromPct, toPct, ms )
		if not h.cut then return end
		local fullW = h.barFillW or (NP.NP_BASE_W - 4)
		local fromX = math.floor( fullW * fromPct / 100 + 0.5 )
		local toX   = math.floor( fullW * toPct   / 100 + 0.5 )
		local w = fromX - toX
		if w < 1 then return end
		h.cut:FinishResizeEffect()
		h.cut:SetPlacementPlain( { posX = toX, sizeX = w } )
		-- the colour is a setting: set it when it differs (by value — the
		-- colour editor changes the table in place), not on every hit
		local c = Config.profile.colors.npCutaway
		if h.cutR ~= c.r or h.cutG ~= c.g or h.cutB ~= c.b or h.cutA ~= c.a then
			h.cutR, h.cutG, h.cutB, h.cutA = c.r, c.g, c.b, c.a
			h.cut:SetBackgroundColor( c )
		end
		npShowPart( h, h.cut, "cutShown", true )
		h.cut:PlayResizeEffect( { sizeX = w }, { sizeX = 0 },
			ms or 400, EA_MONOTONOUS_INCREASE )
		NP.npStat.cutaways = NP.npStat.cutaways + 1
	end

	-- Debuff icon row: entries[i] = { tex, stack } fills slot i, the rest
	-- hide. SimpleTexture layers (no 9-slice) show buff icons unchopped; the
	-- stack counter mirrors the target frame (shown only above 1).
	function ops.setDebuffs( h, entries )
		local step, icon = NP.NpDebuffRowH(), NP.NpDebuffIcon()
		-- A left row that fits today can hit the surface edge when the
		-- plate loses a scale bonus. Keep it for setLayout in that case.
		h.debuffEntries = #entries*step > h.pad+NP.NP_W_MIN and entries or nil
		NP.NpPlaceAuras( h, entries )
		for i = #h.debuffs+1, #entries do
			local w = h.debuffDesc and h.w:CreateChildByDesc( h.debuffDesc )
			if not w or not w:IsValid() then break end
			w:SetName( "NpDebuff"..i )
			-- This clone missed setLayout and needs its first placement.
			h.debuffs[ i ] = { w=w, stack=w:GetChildChecked( "BuffStackText", false ), custom=true }
		end
		NP.view.auraDetails( h, entries )
		for i, slot in ipairs( h.debuffs ) do
			local e = entries[ i ]
			if e then
				local custom = e.x ~= h.pad+(i-1)*step or e.y ~= 0 or e.size ~= icon
				if custom or slot.custom then
					slot.w:SetPlacementPlain( { posX=e.x, posY=e.y, sizeX=e.size, sizeY=e.size } )
					slot.custom = custom
				end
				if custom or Config.profile.npAuraAlign ~= "left" then h.debuffEntries = entries end
				slot.w:SetBackgroundTexture( e.tex )
				-- Stack counter: harness-covered, UNVERIFIED in-game (the
				-- verifying character has no stacking debuffs) — check on the
				-- first stacking-DoT class that comes by.
				if slot.stack then
					local n = e.stack or 0
					if n > 1 then
						slot.stack:SetVal( "text", userMods.ToWString( tostring( n ) ) )
					end
					slot.stack:Show( n > 1 )
				end
				slot.w:Show( true )
			else
				slot.w:Show( false )
			end
		end
	end

	function ops.castShow( h, on )
		if not h.cast then return end
		if not on then NP.view.castOff( h ) end
		if not on and h.castFill then h.castFill:FinishResizeEffect() end
		h.cast:Show( on and true or false )
	end

	-- Relaunch-only engine-side fill: called on cast (re)syncs (START /
	-- UPDATE / FREEZE events + the attach bootstrap), never per frame.
	function ops.castSync( h, frac, remainMs, frozen )
		if not h.castFill then return end
		local fullW = h.castFillW or (NP.NP_BASE_W - 4)
		local startW = math.floor( fullW * frac + 0.5 )
		h.cast:SetBackgroundColor( npBarBgColor() )
		h.castFill:SetBackgroundColor( frozen and Config.profile.colors.castFreeze
			or Config.profile.colors.cast )
		h.castFill:FinishResizeEffect()
		local p = h.castFill:GetPlacementPlain()
		if type( p ) == "table" then
			p.sizeX = startW
			h.castFill:SetPlacementPlain( p )
		end
		if not frozen and remainMs and remainMs > 0 then
			h.castFill:PlayResizeEffect( { sizeX = startW }, { sizeX = fullW },
				remainMs, EA_MONOTONOUS_INCREASE )
		end
	end

	function ops.attach( h, id )
		local ctl = NP.NpResolveControl3D()
		if not (ctl and object.IsExist( id )) then return false end
		ctl:AddWidget3D( h.w, { sizeX = h.wantSceneW / NP.NP_3D_PX_PER_M, sizeY = 0 },
			{ posX = 0, posY = 0, posZ = 0 }, false, true,
			NP_3D_CUT_M, WIDGET_3D_BIND_POINT_HIGH, 0.8, 1.0 )
		if not ctl:IsAddedAsWidget3D( h.w ) then
			NP.npStat.sceneAddFailed = NP.npStat.sceneAddFailed + 1
			return false
		end
		h.scene, h.sceneW = ctl, h.wantSceneW
		NP.npStat.attaches = NP.npStat.attaches + 1
		object.AttachWidget3D( id, ctl, h.w, Config.profile.npOffset or NP.NP_OFFSET_M )
		h.w:Show( not NP.npUiHidden )
		return true
	end

	function ops.detach( h, id )
		NP.view.releaseName( h )
		resizing[ h ], h.debuffEntries = nil, nil
		NP.view.forget( h )
		if not h.w:IsValid() then return false end
		NP.view.clear( h )
		h.w:Show( false )
		local ctl = h.scene
		if ctl and ctl:IsValid() and ctl:IsAddedAsWidget3D( h.w ) then
			if object.IsExist( id ) then object.DetachWidget3D( id, h.w ) end
			-- A despawn can remove the object before Lua can detach. Removing
			-- its Widget3D still clears the projection before the 2D widget is reused.
			ctl:RemoveWidget3D( h.w )
			if ctl:IsAddedAsWidget3D( h.w ) then
				NP.npStat.sceneRemoveFailed = NP.npStat.sceneRemoveFailed + 1
				return false
			end
		end
		h.scene, h.sceneW = nil, nil
		-- A plate goes back to npFree with whatever was still on it, and the
		-- record that inherits it is new — so anything the next unit's paints
		-- might NOT overwrite has to be neutralised here, at the one door
		-- every plate leaves through.
		--   - a live cutaway effect would finish on the next unit as a tail
		--     nobody's health explains;
		--   - the debuff row is not repainted at all for a name-only unit, so
		--     our DoT would ride the widget onto a friendly NPC (seen in game);
		--   - the rim belongs to a target/cursor that this widget no longer has.
		if h.cut then
			h.cut:FinishResizeEffect()
			npShowPart( h, h.cut, "cutShown", false )
		end
		ops.setDebuffs( h, {} )
		ops.setHpText( h, nil )
		ops.setInteractMark( h, nil, nil, nil )
		if h.glow then h.glow:Show( false ) end
		return true
	end

	function ops.setShown( h, shown )
		h.w:Show( shown and true or false )
	end

	-- ONE call dims the whole plate. WidgetSetFade.md says fade does not
	-- cascade to children, and for a 2D tree that stands; a scene-attached
	-- Widget3D composites into a single projected surface, and the game says
	-- otherwise (measured 2026-08-23). That is the difference between six
	-- colour writes that still leave the name bright and one write that does
	-- not. Skipped when unchanged: this runs per plate on every target change.
	function ops.setFade( h, f )
		if h.fadeApplied == f then return end
		if not h.w.SetFade then return end
		if h.w.FinishFadeEffect then h.w:FinishFadeEffect() end
		h.w:SetFade( f )
		h.fadeApplied = f
		NP.npStat.fades = NP.npStat.fades + 1
	end

	-- A plate that appears at full brightness reads as a flicker in a crowd.
	-- Engine-side effect, so no frame handler and no per-plate bookkeeping.
	function ops.fadeIn( h, target )
		if not (h.w.PlayFadeEffect and h.w.SetFade) then return end
		if h.w.FinishFadeEffect then h.w:FinishFadeEffect() end
		h.w:SetFade( 0 )
		h.w:PlayFadeEffect( 0, target, NP_FADE_IN_MS, EA_MONOTONOUS_INCREASE )
		h.fadeApplied = target
	end

	function ops.destroy( h )
		NP.view.releaseName( h )
		if h.w:IsValid() then h.w:DestroyWidget() end
		NP.npAllocated = NP.npAllocated - 1
	end

	return ops
end

function NP.BindNameplates()
	if avatar.IsExist() then NP.npCurrentTarget = avatar.GetTarget() end
	wtNpHost = mainForm:GetChildChecked( "NameplatesHost", false )
	if not wtNpHost then return end
	local tpl = wtNpHost:GetChildChecked( "Nameplate", false )
	if tpl then NP.npPlateDesc = tpl:GetWidgetDesc() end
	if not NP.ops then NP.ops = npMakeRealOps() end
end

--------------------------------------------------------------- roster + pool

-- avatar.IsExist() gates the throwing avatar.* calls (GetUnitList/GetTarget/
-- GetId all abort before the main player is ready) — the standard guard.
