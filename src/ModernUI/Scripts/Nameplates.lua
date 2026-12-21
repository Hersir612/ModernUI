-- SPDX-License-Identifier: GPL-3.0-or-later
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
local NP_HARD_CAP   = 100
local NP_OFFSET_M   = 1.0  -- attach height over Slot_TopFX (probe-tuned)
local NP_3D_CUT_M   = 100   -- engine-side draw cutoff, metres
local NP_3D_PX_PER_M = 92  -- 2D px → world metres (110 px ≈ 1.2 m, Universe)
local NP_NAME_H     = 20   -- template: name line height + gap above the bar
local NP_CAST_H     = 5    -- cast strip height (+3px gap above it)
local NP_DEBUFF_ICON = 16  -- default debuff icon side; settings.npDebuffSize overrides
local NP_DEBUFF_MAX = 12   -- per row type, allocated on demand
local NP_HPTEXT_W   = 44   -- HP-text box to the right of the bar (XDB width)
local NP_HPTEXT_H   = 18   -- ...and its height (XDB)
-- Room for a long name. A scene-attached plate is one projected surface and
-- nothing is drawn outside it, so the name used to end (with an ellipsis) at
-- the edge of the bar. The surface is now this much wider on each side — both,
-- because the plate hangs over the head by its middle — and the bar, the
-- debuffs and the cast strip keep their place in the middle of it. The name
-- starts where the bar starts and runs to the right edge of the surface.
local NP_NAME_PAD   = 120
local NP_MARK_W     = 22   -- interaction-marker box (XDB width)
local NP_MARK_BIG_W = 32   -- ...and on a marker-ONLY plate, where it is alone
local NP_CAST_OVERRUN_MS = 500    -- hide a cast this long past its end (lost FINISH)
local NP_CAST_FROZEN_TTL = 30000  -- frozen casts have no end; give them a hard TTL
-- Fallbacks for a layout asked to lay out before anything has told it how big
-- the plate should be (makePlate, and any caller that omits the geometry).
local NP_BASE_W    = 110
local NP_BASE_BARH = 12
-- Clamps, not trust. These values are user-editable AND travel between players
-- in shared profiles, exactly like npMaxCount, and a plate 900 px wide would
-- own the screen. Same treatment npCap() gives the plate budget.
local NP_W_MIN, NP_W_MAX       = 60, 300
local NP_BARH_MIN, NP_BARH_MAX = 6, 48
local NP_SELECTION_GRACE_MS = 300  -- ignore a brief selection miss during a visible cast
local NP_CAST_RETURN_MS = 1500     -- allow one reconcile tick to rediscover the caster
local NP_FADE_IN_MS = 200  -- new plate fades in over this (npFadeIn)

local wtNpHost      -- NameplatesHost — plate parent + template holder
local npPlateDesc   -- widget desc of the Nameplate template (clone source)
---@type Control3DSafe?
local npCtl3D       -- host scene control (foreign: stock "Main" addon)

-- Widget backend; bindNameplates installs the real one, the harness a fake.
-- Declared as false, not nil: Global() semantics for a nil value are unproven
-- on the live client, and an unregistered name would turn every npOps read
-- into a chunk-aborting undeclared-global error.
Global( "npOps", false )

local npFree = {}      -- hidden plate handles outside the 3D scene
local npAllocated = 0  -- active and pooled 2D widgets (≤ NP_HARD_CAP)
local npSerial = 0     -- unique widget names when a failed widget is replaced
-- Remember only the deadline for a returning caster. An id can be
-- recycled, so never carry its spell or widget across a despawn.
local returningCasters = {}
local npBlacklist = {}  -- [id] = true after CANNOT_ATTACH, until despawn/zone
local npUiHidden = false
local npCurrentTarget = nil
local npHoverId = nil   -- EVENT_INGAME_UNDER_CURSOR_CHANGED, target wins over it

-- Silent-failure counters, dumped by /mui np3d. Ticks are mute by design
-- (no logging from timer context), so this is the only visibility.
-- castEarly/castOnTime and castDelta are a MEASUREMENT, not a feature: the
-- hold-after-fail cast bar (backlog B6) needs to tell "finished" from
-- "interrupted", and EVENT_MOB_ACTION_PROGRESS_FINISH carries only an id. The
-- only proxy available is how early FINISH lands against the announced end, so
-- the milestone ships the counters and lets the numbers decide the feature.
local npStat = { ticks = 0, recons = 0, cands = 0, attaches = 0,
	factoryNil = 0, cannotAll = 0, cannotOurs = 0, reused = 0,
	sceneAddFailed = 0, sceneRemoveFailed = 0,
	resizes = 0, fades = 0, cutaways = 0,
	castGrace = 0, castRechecks = 0, castResumed = 0,
	castEarly = 0, castOnTime = 0, castDelta = {} }

--------------------------------------------------------------- scene resolve

-- The main 3D control lives in the stock "Main" addon (see Control3D.AddWidget3D
-- in the Allods Lua API reference); foreign tree — Unchecked lookups only (a Checked
-- miss logs an engine error + stack per call).
function npResolveControl3D()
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
	local c = settings and settings.colors or nil
	local base = (c and c.npBarBg) or { r = 0.10, g = 0.10, b = 0.10, a = 0.85 }
	if not (settings and settings.npBackdropFromFill and fill) then return base end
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
local function npQualityApi()
	return type( unit.GetQuality ) == "function"
end

local function npQualityMark( id )
	if not settings.npQualityMark or not npQualityApi() then return "" end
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

-- Plate name line. Deliberately NOT Bars.nameTextStr: that one reads
-- settings.showLevel, which belongs to the unit frames, and prepends the group
-- leader marker, which means nothing over a mob head.
local function npNameStr( id )
	local nw = object.GetName( id )
	local s = nw and userMods.FromWString( nw ) or ""
	if settings.npShowLevel then
		local lvl = unit.GetLevel( id )
		if lvl and lvl > 0 then s = s .. " " .. tostring( lvl ) end
	end
	return s .. npQualityMark( id )
end

-- Name colour: a player class colour wins (that is what plates are for),
-- otherwise the level delta, in the CSS classes that actually exist —
-- AllDefinedStyles has no ColorOrange, and a missing class is a silent no-op.
local function npNameCss( id )
	if settings.npClassColors and object.IsPlayer( id ) then
		local c = unitClass( id )
		local css = c and c.className and CLASS_CSS[ c.className ]
		if css then return css end
	end
	if not settings.npLevelDiffColor then return "ColorWhite" end
	local lvl  = unit.GetLevel( id ) or 0
	local mine = avatar.IsExist() and (unit.GetLevel( avatar.GetId() ) or 0) or 0
	if lvl <= 0 or mine <= 0 then return "ColorWhite" end
	local d = lvl - mine
	if d >= 5  then return "ColorRed"        end
	if d >= 3  then return "ColorWarmRed"    end
	if d >= 1  then return "ColorWarmYellow" end
	if d >= 0  then return "ColorYellow"     end
	if d >= -4 then return "ColorGreen"      end
	return "ColorGray60"
end

local _npNameCache = setmetatable( {}, { __mode = "k" } )
local _npCssCache  = setmetatable( {}, { __mode = "k" } )
local function npSetName( w, str, css )
	if _npNameCache[ w ] ~= str then
		_npNameCache[ w ] = str
		w:SetVal( "text", userMods.ToWString( str ) )
	end
	if _npCssCache[ w ] ~= css then
		_npCssCache[ w ] = css
		w:SetClassVal( "color", css )
	end
end

-- Which rim a plate wears. The target beats the cursor: hovering the unit you
-- already target must not repaint the rim in the hover colour.
local function npMarkFor( id )
	if id ~= nil and id == npCurrentTarget then return "target" end
	if id ~= nil and id == npHoverId then return "hover" end
	return nil
end

-- Health buckets. A threshold of 0 disables it, and the critical one wins.
local function npHpBucket( pct )
	local crit = settings.npCriticalHealthPct or 0
	local low  = settings.npLowHealthPct or 0
	if crit > 0 and pct <= crit then return "crit" end
	if low  > 0 and pct <= low  then return "low"  end
	return "full"
end

local function npThreatPaint( state )
	if settings.npThreat then return state end
end

local function npFillColor( id, bucket, threat )
	local c = settings.colors
	-- A mob another player tagged is loot-locked to them. Grey beats relation
	-- AND health: the plate is saying "not yours", which outranks "hurt".
	-- Tag APIs read as mob-only by their wording, hence the player gate.
	if settings.npTappedColor and not object.IsPlayer( id )
			and type( unit.IsTagged ) == "function" and unit.IsTagged( id )
			and not unit.IsTaggedByMainPlayer( id ) then
		return c.npTapped
	end
	-- Threat outranks health, and loses to tapped. The order is the order of
	-- what the colour is telling you to DO: a mob locked to someone else is not
	-- yours whoever it is hitting; a mob hitting the wrong player is an
	-- instruction; a health bucket is only information.
	if threat and settings.npThreatMode == "fill" then return NPRules.threatColor( threat ) end
	if bucket == "crit" then return c.npHealthCrit end
	if bucket == "low"  then return c.npHealthLow  end
	local tint = NPRules.tint( id )
	if tint then return tint end
	if settings.npClassColors and object.IsPlayer( id ) then
		local cls = unitClass( id )
		local cc = cls and settings.classColors[ cls.className ]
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
-- to children and Frames.lua had chosen colour for that reason. On a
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
local function npRecFill( rec )
	return npFinalFill( rec.id, rec.hpBucket, npThreatPaint( rec.threat ) )
end

-- Width of the plate's surface for a bar this wide: the bar plus the room for
-- a long name on each side. Global for the harness.
function npBoxWidth( w )
	return w + 2 * NP_NAME_PAD
end

local layoutGeneration = 0
local function topSpace()
	return (settings.npArrows == "top" or settings.npArrows == "both") and
		(settings.npArrowSize + settings.npArrowGap + 5) or 0
end

local function nameHeight()
	return math.max( NP_NAME_H, settings.npNameFont + 4, settings.npScaleText and 30 or 0 )
end

-- The name-only mode has no guaranteed aura band for interaction
-- icons. Keep the mark below the target arrow and above all text.
local function markerHeight( h, nameOnly, markOnly )
	if nameOnly and not markOnly and h and h.hasMark then
		return NP_MARK_W + 2 + math.max( 0, -settings.npNameOffset )
	end
	return 0
end

local function castHeight()
	local s = settings
	return math.max( s.npCastHeight or NP_CAST_H,
		(s.npCastTimer or s.npCastVictim or s.npCastName) and s.npCastFont+4 or 0,
		s.npCastIcon ~= "off" and 14 or 0 )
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
		ctl:SetWidget3DSize( h.w, { sizeX = width / NP_3D_PX_PER_M, sizeY = 0 } )
		h.sceneW = width
		npStat.resizes = npStat.resizes + 1
	end

	local function npSyncScene( h )
		resizing[ h ] = nil
		if h.sceneW == h.wantSceneW then return end
		if settings.npSmoothTarget and h.sceneW and h.animate then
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
		return (wtNpHost and npPlateDesc and npResolveControl3D()) and true or false
	end

	function ops.makePlate( sample, parentOverride )
		if not sample and npAllocated >= NP_HARD_CAP then return nil end
		local parent = parentOverride or (sample and mainForm or wtNpHost)
		local w = parent:CreateChildByDesc( npPlateDesc )
		if not (w and w.IsValid and w:IsValid()) then return nil end
		if sample then
			w:SetName( "SamplePlate" .. sample )
			w:SetPriority( 300 )
		else
			npAllocated = npAllocated + 1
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

	local function placeLabels( h, s, pad, hpTextOn, inside, nameSize, hpSize, nameY, barY, barH )
		if h.nameW then
			local np = h.nameW:GetPlacementPlain()
			if type( np ) == "table" then
				np.posX, np.highPosX = pad, 0
				if inside or s.npNameAlign ~= "left" or s.npClassResources then
					np.highPosX = pad + ((inside and s.npHpInside and hpTextOn) and NP_HPTEXT_W or 0)
				end
				np.sizeY = nameSize + 2
				np.posY = (inside and barY + math.floor( (barH-np.sizeY)/2 ) or nameY) + s.npNameOffset
				h.nameW:SetPlacementPlain( np )
			end
		end
		if h.hpText then
			local tp = h.hpText:GetPlacementPlain()
			if type( tp ) == "table" then
				tp.posX, tp.highPosX = 0, pad - 3 - NP_HPTEXT_W
				local arrows = (s.npArrows == "both" or s.npArrows == "sides") and s.npArrowSize+s.npArrowGap or 0
				tp.highPosX = s.npHpInside and pad+4 or tp.highPosX-arrows
				tp.sizeY = math.max( NP_HPTEXT_H, hpSize+3 )
				tp.posY = barY + math.floor( (barH - tp.sizeY) / 2 ) + s.npHpOffset
				h.hpText:SetPlacementPlain( tp )
			end
		end
	end

	-- A lone mark or a mark above a name is centered. On a full plate
	-- it shares the right edge of the aura band.
	local function placeMarker( h, w, pad, markOnly, markH )
		if h.mark then
			local mp = h.mark:GetPlacementPlain()
			if type( mp ) == "table" then
				local mw = markOnly and NP_MARK_BIG_W or NP_MARK_W
				mp.sizeX, mp.sizeY = mw, mw
				mp.posY = markH > 0 and topSpace() or 0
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
		local rim = settings.npTargetGlowSize or 2
		-- A dozen placement round-trips per plate and up to a hundred plates:
		-- skip the whole pass when nothing that shapes it has moved. This runs
		-- on every pool acquire, so the common case is exactly a repeat.
		local icon = npDebuffIcon()
		local rowH = icon + 2
		local markH = markerHeight( h, nameOnly, markOnly )
		local detailH = h.detailText and NPRules.detailHeight or 0
		local key = layoutGeneration .. "/" .. markH .. "/" .. detailH .. "/" .. w .. "/" .. barH .. "/" .. rim .. "/" .. icon
			.. "/" .. tostring( hpTextOn and true or false )
			.. "/" .. tostring( markOnly and true or false )
			.. "/" .. tostring( nameOnly and true or false )
		if h.layoutKey == key then
			if h.styleCleared then NPView.healthStyle( h ) end
			return
		end
		h.layoutKey = key
		-- A trimmed box moves the name to the top of what is left; the full one
		-- keeps its band under the debuff row.
		local pad = NP_NAME_PAD
		local s = settings
		local top = topSpace() + markH
		local nameY = top + detailH + ((not nameOnly or s.npAuraNames) and npAuraHeight() or 0)
		local barY = nameY + nameHeight()
		local scale = s.npScaleText and math.min( 1.5, math.max( 0.8, w / NP_BASE_W ) ) or 1
		local nameSize = math.min( 26, math.floor( s.npNameFont * scale + 0.5 ) )
		local hpSize = math.floor( s.npHpFont * scale + 0.5 )
		local inside = s.npNameInside and not nameOnly
		h.markOnly, h.pad, h.barY, h.bh, h.nameY, h.nameH, h.top = markOnly, pad, barY, barH, nameY, nameHeight(), top
		h.castHeight = castHeight()
		h.castY = barY + barH + s.npCastGap
		h.castFillW = math.floor( (w-4) * s.npCastWidth/100 )
		h.castX = pad + math.floor( (w-h.castFillW)/2 )
		if h.nameW and (h.fontKey or nameSize ~= 16 or s.npNameAlign ~= "left" or inside) then
			h.fontKey = true
			NPView.font( h.nameW, nameSize, s.npNameAlign )
			h.nameW:SetPriority( 6 )
			_npNameCache[ h.nameW ], _npCssCache[ h.nameW ] = nil, nil
		end
		if h.hpText and (h.hpFont or hpSize ~= 12 or s.npHpInside) then
			h.hpFont = true
			NPView.font( h.hpText, hpSize, s.npHpInside and "right" or "left" )
			h.hpText:SetPriority( 6 )
		end
		local p = h.w:GetPlacementPlain()
		if type( p ) == "table" then
			p.sizeX = npBoxWidth( w )
			p.sizeY = npBoxHeight( barH, nameOnly, markOnly, h )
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
			local bp = h.bar:GetPlacementPlain()
			if type( bp ) == "table" then
				bp.posY, bp.sizeY = barY, barH
				h.bar:SetPlacementPlain( bp )
			end
		end
		if h.bar then
			local bp2 = h.bar:GetPlacementPlain()
			if type( bp2 ) == "table" then
				bp2.posX, bp2.highPosX = pad + rim, pad + rim
				h.bar:SetPlacementPlain( bp2 )
			end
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
		-- The name has its line to itself, from the left edge of the bar to the
		-- right edge of the surface; the HP text stands to the right of the
		-- bar, at the bar's height, in the room the surface has there.
		placeLabels( h, s, pad, hpTextOn, inside, nameSize, hpSize, nameY, barY, barH )
		if h.hpText and not hpTextOn then npShowPart( h, h.hpText, "hpTextShown", false ) end
		placeMarker( h, w, pad, markOnly, markH )
		-- Fill references the painters use, so setHp and castSync never read
		-- geometry of their own. The bar is inset by the rim per side (that is
		-- where NpTargetGlow shows through), the cast strip by 2.
		h.fullW      = w
		h.barFillW   = w - 2 * rim
		NPView.healthStyle( h )
		h.wantSceneW = npBoxWidth( w )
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

	function ops.setHpText( h, str )
		if not h.hpText then return end
		if str and str ~= "" then
			h.hpText:SetVal( "text", userMods.ToWString( str ) )
			npShowPart( h, h.hpText, "hpTextShown", true )
		else
			npShowPart( h, h.hpText, "hpTextShown", false )
		end
	end

	function ops.paintStatic( h, id, mode, threat )
		if h.nameW then
			local css = npNameCss( id )
			if settings.npThreatMode == "name" and threat then
				css = (threat == "bad" or threat == "healer") and "ColorRed" or "ColorGreen"
			end
			npSetName( h.nameW, npNameStr( id ), css )
			h.nameW:Show( not h.markOnly and not h.replaced and (settings.npShowName or h.nameOnlyOn) )
		end
		local fill = npFinalFill( id, nil, threat )
		if h.bar  then h.bar:SetBackgroundColor( npBarBgColor( fill ) ) end
		if h.fill then h.fill:SetBackgroundColor( fill ) end
		ops.setMark( h, mode )
	end

	function ops.setMark( h, mode )
		NPView.mark( h, mode )
		if not h.glow then return end
		-- The rim frames the HP bar. A name-only or marker-only plate has no
		-- bar, so there is nothing to frame and the rim would just be a
		-- full-width white strip hanging under the icon — which is exactly
		-- what a targeted merchant looked like in game. The invariant lives
		-- here rather than at the four call sites, because it is a property of
		-- the widget, not of whoever happens to be asking.
		if h.nameOnlyOn then h.glow:Show( false ); return end
		local on = false
		if mode == "target" then on = settings.npTargetHighlight and settings.npTargetRim
		elseif mode == "hover" then on = settings.npHoverHighlight and settings.npHoverRim
		end
		if on then
			h.glow:SetBackgroundColor( mode == "target"
				and settings.colors.npTargetBorder or settings.colors.npHoverBorder )
		end
		h.glow:Show( on )
	end

	-- Name-only mode (friendly units): the whole bar block hides, the name
	-- stays. Cast/debuff paints are gated module-side by rec.nameOnly.
	-- Marker-only plate: the unit profile is off, we are here purely because the
	-- stock layer we hid was carrying its quest or portal mark.
	function ops.setMarkOnly( h, on )
		if h.nameW then h.nameW:Show( not on and (settings.npShowName or h.nameOnlyOn) ) end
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
		setFillPercent( h.fill, pct, h.barFillW or (NP_BASE_W - 4), settings.npHpSmooth )
	end

	-- The damage tail. Percentages in, pixels here: the module has no business
	-- knowing the bar width, and this way a target's enlarged plate gets a
	-- proportionally longer tail for free. Engine-side shrink, so no frame
	-- handler — the same relaunch-only pattern castSync uses.
	function ops.setCutaway( h, fromPct, toPct, ms )
		if not h.cut then return end
		local fullW = h.barFillW or (NP_BASE_W - 4)
		local fromX = math.floor( fullW * fromPct / 100 + 0.5 )
		local toX   = math.floor( fullW * toPct   / 100 + 0.5 )
		local w = fromX - toX
		if w < 1 then return end
		h.cut:FinishResizeEffect()
		local p = h.cut:GetPlacementPlain()
		if type( p ) == "table" then
			p.posX, p.sizeX = toX, w
			h.cut:SetPlacementPlain( p )
		end
		-- the colour is a setting: set it when it differs (by value — the
		-- colour editor changes the table in place), not on every hit
		local c = settings.colors.npCutaway
		if h.cutR ~= c.r or h.cutG ~= c.g or h.cutB ~= c.b or h.cutA ~= c.a then
			h.cutR, h.cutG, h.cutB, h.cutA = c.r, c.g, c.b, c.a
			h.cut:SetBackgroundColor( c )
		end
		npShowPart( h, h.cut, "cutShown", true )
		h.cut:PlayResizeEffect( { sizeX = w }, { sizeX = 0 },
			ms or 400, EA_MONOTONOUS_INCREASE )
		npStat.cutaways = npStat.cutaways + 1
	end

	-- Debuff icon row: entries[i] = { tex, stack } fills slot i, the rest
	-- hide. SimpleTexture layers (no 9-slice) show buff icons unchopped; the
	-- stack counter mirrors the target frame (shown only above 1).
	function ops.setDebuffs( h, entries )
		local step, icon = npDebuffRowH(), npDebuffIcon()
		-- A left row that fits today can hit the surface edge when the
		-- plate loses a scale bonus. Keep it for setLayout in that case.
		h.debuffEntries = #entries*step > h.pad+NP_W_MIN and entries or nil
		npPlaceAuras( h, entries )
		for i = #h.debuffs+1, #entries do
			local w = h.debuffDesc and h.w:CreateChildByDesc( h.debuffDesc )
			if not w or not w:IsValid() then break end
			w:SetName( "NpDebuff"..i )
			-- This clone missed setLayout and needs its first placement.
			h.debuffs[ i ] = { w=w, stack=w:GetChildChecked( "BuffStackText", false ), custom=true }
		end
		NPView.auraDetails( h, entries )
		for i, slot in ipairs( h.debuffs ) do
			local e = entries[ i ]
			if e then
				local custom = e.x ~= h.pad+(i-1)*step or e.y ~= 0 or e.size ~= icon
				if custom or slot.custom then
					slot.w:SetPlacementPlain( { posX=e.x, posY=e.y, sizeX=e.size, sizeY=e.size } )
					slot.custom = custom
				end
				if custom or settings.npAuraAlign ~= "left" then h.debuffEntries = entries end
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
		if not on then NPView.castOff( h ) end
		if not on and h.castFill then h.castFill:FinishResizeEffect() end
		h.cast:Show( on and true or false )
	end

	-- Relaunch-only engine-side fill: called on cast (re)syncs (START /
	-- UPDATE / FREEZE events + the attach bootstrap), never per frame.
	function ops.castSync( h, frac, remainMs, frozen )
		if not h.castFill then return end
		local fullW = h.castFillW or (NP_BASE_W - 4)
		local startW = math.floor( fullW * frac + 0.5 )
		h.cast:SetBackgroundColor( npBarBgColor() )
		h.castFill:SetBackgroundColor( frozen and settings.colors.castFreeze
			or settings.colors.cast )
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
		local ctl = npResolveControl3D()
		if not (ctl and object.IsExist( id )) then return false end
		ctl:AddWidget3D( h.w, { sizeX = h.wantSceneW / NP_3D_PX_PER_M, sizeY = 0 },
			{ posX = 0, posY = 0, posZ = 0 }, false, true,
			NP_3D_CUT_M, WIDGET_3D_BIND_POINT_HIGH, 0.8, 1.0 )
		if not ctl:IsAddedAsWidget3D( h.w ) then
			npStat.sceneAddFailed = npStat.sceneAddFailed + 1
			return false
		end
		h.scene, h.sceneW = ctl, h.wantSceneW
		npStat.attaches = npStat.attaches + 1
		object.AttachWidget3D( id, ctl, h.w, settings.npOffset or NP_OFFSET_M )
		h.w:Show( not npUiHidden )
		return true
	end

	function ops.detach( h, id )
		resizing[ h ], h.debuffEntries = nil, nil
		NPView.forget( h )
		if not h.w:IsValid() then return false end
		NPView.clear( h )
		h.w:Show( false )
		local ctl = h.scene
		if ctl and ctl:IsValid() and ctl:IsAddedAsWidget3D( h.w ) then
			if object.IsExist( id ) then object.DetachWidget3D( id, h.w ) end
			-- A despawn can remove the object before Lua can detach. Removing
			-- its Widget3D still clears the projection before the 2D widget is reused.
			ctl:RemoveWidget3D( h.w )
			if ctl:IsAddedAsWidget3D( h.w ) then
				npStat.sceneRemoveFailed = npStat.sceneRemoveFailed + 1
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
		npStat.fades = npStat.fades + 1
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
		if h.w:IsValid() then h.w:DestroyWidget() end
		npAllocated = npAllocated - 1
	end

	return ops
end

function bindNameplates()
	if avatar.IsExist() then npCurrentTarget = avatar.GetTarget() end
	wtNpHost = mainForm:GetChildChecked( "NameplatesHost", false )
	if not wtNpHost then return end
	local tpl = wtNpHost:GetChildChecked( "Nameplate", false )
	if tpl then npPlateDesc = tpl:GetWidgetDesc() end
	if not npOps then npOps = npMakeRealOps() end
end

--------------------------------------------------------------- roster + pool

-- avatar.IsExist() gates the throwing avatar.* calls (GetUnitList/GetTarget/
-- GetId all abort before the main player is ready) — the standard guard.
local function npActive()
	return settings and settings.nameplatesEnabled
		and npOps and npOps.ready() and avatar.IsExist() and true or false
end

-- Friendly units carry a name-only plate (no HP/cast/debuffs) — the classic
-- nameplate convention; hostile and neutral keep the full plate.
-- The unit you are aiming at is the one you actually need to read. Its type may
-- be set to name-only, or switched off entirely (a merchant, a mail box), and
-- until now that meant targeting it got you a name and nothing else — or just
-- an icon — where every other nameplate addon shows a health bar. This lifts
-- both, for the current target only, so the plate you are looking at is a real
-- plate. One extra plate at most: you can only target one thing.
local function npTargetOverride( id )
	return settings.npTargetFullPlate and id ~= nil and id == npCurrentTarget
end

-- markOnly means "the profile is off, we are here only for the icon".
local function npIsMarkOnly( id, utype )
	if npTargetOverride( id ) or (settings.npPersonal and id == (roleUnit.player or NPRules.player)) then return false end
	return not (npT( utype, "Enabled" ) and true or false)
end

local distances = {}
local function npIsNameOnly( id, utype )
	if npTargetOverride( id ) or (settings.npPersonal and id == (roleUnit.player or NPRules.player)) then return false end
	return NPRules.nameOnly( id, utype or npUnitType( id ), distances[ id ] )
end

-- Unit classification for the per-type profiles. Allods has no numeric
-- reaction like WoW: three relation states (enemy / friend / neither) cross
-- the player flag. A neutral PLAYER (other faction, no war flag up) reads as
-- friendly here on purpose. The personal plate shares friendly player geometry.
local NP_TYPES = { "ENEMY_NPC", "NEUTRAL_NPC", "FRIENDLY_NPC",
	"ENEMY_PLAYER", "FRIENDLY_PLAYER" }

-- Global, not local: the harness drives the truth table directly (same reason
-- npSelect is global). Implicit-global FUNCTIONS are legal, variables are not.
function npUnitType( id )
	if object.IsPlayer( id ) then
		return object.IsEnemy( id ) and "ENEMY_PLAYER" or "FRIENDLY_PLAYER"
	end
	if object.IsEnemy( id )  then return "ENEMY_NPC"    end
	if object.IsFriend( id ) then return "FRIENDLY_NPC" end
	return "NEUTRAL_NPC"
end

-- Per-type settings live as FLAT prefixed keys, not a nested table:
-- ConfigForm reads and writes settings[e.key] directly (optNode), and
-- the per-unit aura options already use exactly this idiom. Keep the per-type
-- option set small: what is not genuinely per-type stays global.
local NP_TYPE_PREFIX = {
	ENEMY_NPC       = "npEnemyNpc",     NEUTRAL_NPC  = "npNeutralNpc",
	FRIENDLY_NPC    = "npFriendlyNpc",  ENEMY_PLAYER = "npEnemyPlayer",
	FRIENDLY_PLAYER = "npFriendlyPlayer",
}

function npT( utype, key )
	local prefix = NP_TYPE_PREFIX[ utype ]
	if prefix then return settings[ prefix .. key ] end
end

-- How tall the plate's box actually has to be. A name-only plate used to carry
-- the full box — debuff row, bar band, cast strip — with nothing in any of it,
-- so its name floated 38 px above the head; a marker-only plate floated further
-- still. WIDGET_3D_BIND_POINT_HIGH pins the BOTTOM edge, so trimming the box
-- drops the content back down onto the unit it belongs to.
-- Global: the harness checks it directly, no widgets involved.
-- The debuff icon row above the name: the icon side plus a 2 px gap. The side
-- is the user's (npDebuffSize), so everything stacked under the row asks here.
-- Global for the same reason as npBoxHeight.
function npDebuffIcon()
	return settings and settings.npDebuffSize or NP_DEBUFF_ICON
end
function npDebuffRowH() return npDebuffIcon() + 2 end

function npBoxHeight( barH, nameOnly, markOnly, h )
	if markOnly then return NP_MARK_BIG_W end
	local base = topSpace() + nameHeight() + (h and h.detailText and NPRules.detailHeight or 0)
		+ markerHeight( h, nameOnly, markOnly )
	if nameOnly then return base + (settings.npAuraNames and npAuraHeight() or 0) end
	return base + npAuraHeight() + (barH or NP_BASE_BARH) + settings.npCastGap + castHeight()
end

-- Is this unit worth a bigger plate? Boss and raid boss only: elite is common
-- enough that scaling it would just make a pull look noisy. Guarded exactly
-- like npPriority — GetQuality answers COMMON for players, but the player gate
-- stays as defence in depth (HasBossPlate once killed a chunk from here).
local function npIsBig( id )
	if object.IsPlayer( id ) or not npQualityApi() then return false end
	local q = unit.GetQuality( id )
	return q == UNIT_QUALITY_BOSS or q == UNIT_QUALITY_RAID_BOSS
end

-- The one place plate geometry is decided. Global so the harness can drive the
-- truth table with no widgets in sight, the same reason npSelect and npUnitType
-- are global. The two scales MULTIPLY: a boss you are targeting is both, and
-- that is exactly the plate that should be largest on screen.
function npGeomFor( utype, isTarget, big, scale )
	local w  = npT( utype, "Width" )     or NP_BASE_W
	local bh = npT( utype, "BarHeight" ) or NP_BASE_BARH
	local k = scale or 1
	if isTarget then k = k * (settings.npTargetScale or 1) end
	if big      then k = k * (settings.npBossScale   or 1) end
	w  = math.floor( w  * k + 0.5 )
	bh = math.floor( bh * k + 0.5 )
	if w  < NP_W_MIN    then w  = NP_W_MIN
	elseif w  > NP_W_MAX    then w  = NP_W_MAX end
	if bh < NP_BARH_MIN then bh = NP_BARH_MIN
	elseif bh > NP_BARH_MAX then bh = NP_BARH_MAX end
	return w, bh
end

-- Geometry for a plate that already has a record: one call site instead of the
-- same three arguments spelled out at each of them.
local function npGeomOf( rec )
	local scale = rec.baseScale or 1
	if rec.castOn then scale = scale * settings.npCastScale end
	if rec.threat == "bad" then scale = scale * settings.npThreatScale end
	return npGeomFor( rec.utype, rec.id == npCurrentTarget, rec.big, scale )
end

-- How bright this plate should be. The target is always full: dimming it would
-- undo the one thing the dim exists for. Unlike the old colour dim this covers
-- the NAME too, so name-only and marker-only plates finally dim as well —
-- which is the point, they were the loudest thing left in a crowd.
local function npFadeFor( rec )
	if rec.id == npCurrentTarget or (settings.npHoverBright and rec.id == npHoverId) then return 1 end
	local alpha = settings.npDimOthers and (not settings.npDimWithTarget or npCurrentTarget) and settings.npDimAlpha or 1
	if settings.npFadeDistance and rec.dist then
		local range = npT( rec.utype, "Range" ) or 0
		local limit = range > 0 and range or settings.npMaxDistance
		alpha = alpha * math.max( 0.25, math.min( 1, 2 - 1.75*rec.dist/limit ) )
	end
	return rec.overlap and alpha*0.25 or alpha
end

local function npApplyFade( rec )
	npOps.setFade( rec.h, npFadeFor( rec ) )
end

-- The live plate budget. Global so the harness can exercise the clamp: the
-- setting is user-editable and travels in shared profiles, and the pool can
-- never hand out more than NP_HARD_CAP widgets — reading it raw would let a
-- foreign profile ask for plates the factory answers nil for, which shows up
-- only as a rising npStat.factoryNil.
function npCap()
	local n = settings.npMaxCount or NP_HARD_CAP
	if n > NP_HARD_CAP then return NP_HARD_CAP end
	return n
end

-- Stock overtip suppression. The stock per-mob plates are UNNAMED children
-- of the Plates form (census verdict: exactly the five known frames even
-- with mobs on screen) — a tree-level hide is impossible. The per-unit
-- overtip view is the documented mechanism (ENUM_MobWorld_OvertipCustomView,
-- NEVER beats every show-condition); the SETTER is undocumented, so it is
-- feature-detected (table indexing is safe) and everything degrades to a
-- no-op on clients without it. The previous view is stashed per record and
-- restored on release, so quest/important marks survive our churn.
local function npOvertipSetter()
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	return type( unit.SetOvertipCustomView ) == "function" -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
end

local function npOvertipSuppress( rec )
	if not settings.npHideStockOvertips or not npOvertipSetter() then return end
	if not object.IsExist( rec.id ) then return end
	rec.overtipPrev = unit.GetOvertipCustomView( rec.id )
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	unit.SetOvertipCustomView( rec.id, ENUM_MobWorld_OvertipCustomView_NEVER ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
end

local function npOvertipRestore( rec )
	if rec.overtipPrev == nil then return end
	if npOvertipSetter() and object.IsExist( rec.id ) then
		-- см. docs/lua-exceptions.md#3
		---@diagnostic disable-next-line: undefined-field
		unit.SetOvertipCustomView( rec.id, rec.overtipPrev ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
	end
	rec.overtipPrev = nil
end

-- The stock over-head labels (HP bar + name + title for every mob/player)
-- belong to the stock ContextOvertip addon, but they are Widget3D content:
-- unnamed (census: zero named children), and hiding the FORM changes
-- nothing — scene-attached widgets ignore 2D parent visibility, exactly
-- like our own plates render out of a zero-size host (that is why Alt+Z
-- hides them one by one). The only reliable lever is unloading the addon
-- itself: teardown destroys its scene widgets — the same historical
-- accident that once wiped every over-head label, now deliberate and
-- reversible behind the toggle. Trade-off documented there: while
-- unloaded, unplated units lose their labels too.
local function npOvertipLayerSet( shown )
	if not common.StateLoadManagedAddon then return end  -- headless harness
	if shown then
		common.StateLoadManagedAddon( "ContextOvertip" )
	else
		common.StateUnloadManagedAddon( "ContextOvertip" )
	end
end

-- One-shot cleanup for the retired game-options mechanism: earlier builds
-- of this branch flipped show_all/hostile_healthbars and stashed the user's
-- values in settings.npStockBarsPrev. Every 17.x build since put them back
-- and emptied the stash; on client 18.0 (options addressed by string id, an
-- unknown id not documented) a stash still left is only dropped.
local npStockSynced = false
local function npStockLegacyRestore()
	local prev = settings and settings.npStockBarsPrev
	if type( prev ) ~= "table" or next( prev ) == nil then return end
	for sys in pairs( prev ) do prev[ sys ] = nil end
	if saveSettings then saveSettings() end
end

local npPaintHp, npPaintMark

-- Resolve content before computing the box, including on a pooled widget.
local function layoutPlate( rec, refreshMark )
	if refreshMark then
		rec.markSig = nil
		npPaintMark( rec )
	end
	NPRules.updateDetail( rec )
	npOps.setLayout( rec.h, npHpTextOn( rec.utype ), rec.markOnly, rec.nameOnly, npGeomOf( rec ) )
end

local function rescale( rec )
	if not object.IsExist( rec.id ) then return end
	npOps.setLayout( rec.h, npHpTextOn( rec.utype ), rec.markOnly, rec.nameOnly, npGeomOf( rec ) )
	rec.lastPct, rec.hpKey, rec.hpBucket, rec.hpStr = -1, nil, nil, nil
	npPaintHp( rec, true )
	rec.debuffSig = nil
	npPaintDebuffs( rec )
	if rec.h.w then
		npOps.paintStatic( rec.h, rec.id, npMarkFor( rec.id ), npThreatPaint( rec.threat ) )
		npOps.setFillColor( rec.h, npRecFill( rec ) )
		NPRules.details( rec )
	end
end

local function npCastStop( rec, leaving )
	if not rec.castOn then return end
	rec.castOn, rec.castEndMs, rec.castFrozen = nil, nil, nil
	rec.castEntry = nil
	npOps.castShow( rec.h, false )
	if not leaving and settings.npCastScale ~= 1 then rescale( rec ) end
end

-- A FINISH this far ahead of the announced end reads as "interrupted" rather
-- than "completed". Nothing acts on the verdict yet — npCastNoteFinish only
-- counts, so a later milestone can size B6 on evidence instead of feel.
local NP_CAST_EARLY_MS = 250

local function npCastNoteFinish( rec )
	-- Frozen casts have a TTL, not an end: their delta means nothing.
	if not rec.castOn or rec.castFrozen or not rec.castEndMs then return end
	local d = rec.castEndMs - common.GetAbsTimeMs()
	if d > NP_CAST_EARLY_MS then
		npStat.castEarly = npStat.castEarly + 1
	else
		npStat.castOnTime = npStat.castOnTime + 1
	end
	local b = (d <= 0 and "late") or (d <= 250 and "250")
		or (d <= 500 and "500") or (d <= 1000 and "1k") or "1k+"
	npStat.castDelta[ b ] = (npStat.castDelta[ b ] or 0) + 1
end

local function npCastSync( rec, e, now )
	if not settings.npShowCast or rec.nameOnly or (settings.npCastTargetOnly and rec.id ~= npCurrentTarget) then
		npCastStop( rec )
		return
	end
	now = now or common.GetAbsTimeMs()
	local progress = mobCastProgress( e, now )
	if not progress then npCastStop( rec ); return end
	local was = rec.castOn
	local remain = math.max( 0, e.duration-progress )
	rec.castOn, rec.castFrozen, rec.castEntry = true, e.frozen or false, e
	rec.castEndMs = e.frozen and (e.recordedMs or now)+NP_CAST_FROZEN_TTL or now+remain
	if not was and settings.npCastScale ~= 1 then rescale( rec ) end
	npOps.castShow( rec.h, true )
	npOps.castSync( rec.h, math.min( 1, progress/e.duration ), remain, rec.castFrozen )
	if rec.h.w then
		local victim
		if settings.npCastVictim and object.IsExist( rec.id ) and not object.IsPlayer( rec.id ) then
			victim = npUnitLabel( unit.GetPrimaryTarget( rec.id ) )
		end
		NPView.cast( rec.h, e, remain, now, victim )
	end
end

local function npCastBoot( rec, recover, returning )
	if not settings.npShowCast or rec.nameOnly or (settings.npCastTargetOnly and rec.id ~= npCurrentTarget) then
		npCastStop( rec )
		return
	end
	local e = mobCasts and mobCasts[ rec.id ]
	local check = returning or (recover and settings.npCastRecover)
	if not e and not rec.castOn and not check then return end
	local now = common.GetAbsTimeMs()
	if not mobCastProgress( e, now ) and check
			and unit.GetMobActionProgress and object.IsExist( rec.id ) and object.IsUnit( rec.id )
			and not object.IsPlayer( rec.id ) then
		if returning then npStat.castRechecks = npStat.castRechecks + 1 end
		local info = unit.GetMobActionProgress( rec.id )
		if info then
			recordMobCast( { id=rec.id, duration=info.duration, progress=info.progress,
				name=info.name, spellId=info.spellId, isChannel=info.isChannel } )
			e = mobCasts[ rec.id ]
		end
	end
	npCastSync( rec, e, now )
end

local function npFactory( id )
	local h = table.remove( npFree )
	if h then
		npStat.reused = npStat.reused + 1
	else
		h = npOps.makePlate()
	end
	if not h then npStat.factoryNil = npStat.factoryNil + 1; return nil end
	local utype = npUnitType( id )
	local markOnly = npIsMarkOnly( id, utype )
	local big = npIsBig( id )
	local scale = NPRules.scale( id, utype )
	local nameOnly = markOnly or npIsNameOnly( id, utype )
	local rec = { id = id, h = h, lastPct = -1, utype = utype, big = big,
		markOnly = markOnly, nameOnly = nameOnly, baseScale = scale, dist = distances[ id ] }
	layoutPlate( rec, true )
	npOps.paintStatic( h, id, npMarkFor( id ) )
	npOps.castShow( h, false )
	npOps.setNameOnly( h, rec.nameOnly )
	npOps.setMarkOnly( h, markOnly )
	if not npOps.attach( h, id ) then
		npStat.factoryNil = npStat.factoryNil + 1
		npOps.destroy( h )
		return nil
	end
	local deadline = returningCasters[ id ]
	returningCasters[ id ] = nil
	local returning = deadline and common.GetAbsTimeMs() <= deadline
	if h.detailText then NPRules.details( rec ) end
	if not rec.nameOnly then npCastBoot( rec, true, returning ) end
	if returning and rec.castOn then npStat.castResumed = npStat.castResumed + 1 end
	-- Rebinding a casting mob must not restart a 200 ms fade from zero.
	if settings.npFadeIn and not rec.castOn then
		npOps.fadeIn( h, npFadeFor( rec ) )
	else
		h.fadeApplied = nil
		npOps.setFade( h, npFadeFor( rec ) )
	end
	npOvertipSuppress( rec )
	return rec
end

local function npCleanup( rec )
	npAuraRelease( rec )
	npCastStop( rec, true )
	npOvertipRestore( rec )
	if npOps.detach( rec.h, rec.id ) then
		npFree[ #npFree + 1 ] = rec.h
	else
		npOps.destroy( rec.h )
	end
end

local npRoster = makeRoster( npFactory, npCleanup )

function npResourceTarget() return npCurrentTarget end

function npUpdateResource()
	local rec = npRoster:Get( npCurrentTarget )
	if rec and rec.h.w and not rec.markOnly and avatar.IsExist() then NPRules.resource( rec ) end
end

--------------------------------------------------------------- selection

-- Stock art where the client will hand it over. The interface map marks
-- permanent objects with typed markers, and cartographer gives both an icon
-- texture and a system name per type (SysPostman confirmed in game). The
-- mapping is by system-name substring: anything unrecognised falls back to a
-- glyph, and the table is built once per zone and dropped on a zone change,
-- because marker types belong to the zone map.
local NP_MARK_SYS = {
	{ pat = "postman",   key = "mail"     },
	{ pat = "post",      key = "mail"     },
	{ pat = "mail",      key = "mail"     },
	{ pat = "teleport",  key = "teleport" },
	{ pat = "portal",    key = "teleport" },
	{ pat = "transport", key = "teleport" },
	{ pat = "trainer",   key = "trainer"  },
	{ pat = "vendor",    key = "vendor"   },
	{ pat = "trade",     key = "vendor"   },
	{ pat = "auction",   key = "auction"  },
	{ pat = "bank",      key = "storage"  },
	{ pat = "deposit",   key = "storage"  },
}

local npZoneMarkTex = nil
local function npZoneMarkTextures()
	if npZoneMarkTex then return npZoneMarkTex end
	npZoneMarkTex = {}
	if type( cartographer ) ~= "table" then return npZoneMarkTex end
	local zone = cartographer.GetCurrentZoneInfo()
	if not (zone and zone.zonesMapId) then return npZoneMarkTex end
	local list = cartographer.GetMapMarkers( zone.zonesMapId )
	if type( list ) ~= "table" then return npZoneMarkTex end
	for _, mid in pairs( list ) do
		local info = cartographer.GetMarkerInfo( mid )
		local sys = info and info.sysName
		if info and info.image and type( sys ) == "string" and sys ~= "" then
			local low = sys:lower()
			for _, m in ipairs( NP_MARK_SYS ) do
				if low:find( m.pat, 1, true ) and not npZoneMarkTex[ m.key ] then
					npZoneMarkTex[ m.key ] = info.image
				end
			end
		end
	end
	return npZoneMarkTex
end

-- Services a unit offers, in the order they deserve the single slot we have.
-- Vendors come last: they are everywhere and their mark is the least useful.
-- `stock` is the client's OWN name for the mark it draws over that head (the
-- OvertipMarks set); `key` is the interface-map marker that stood in for it
-- before the stock art was reachable; `glyph` is the last-resort letter.
-- info.extended[ INTERACTION_... ] would add the zone teleporter, the badge
-- seller and the soul master, but reading an undeclared global aborts the
-- chunk and those enums are unproven in an addon state — a probe first.
local NP_MARK_SERVICE = {
	{ flag = "isTeleportMaster",      stock = "MarkTeleporter",        key = "teleport", glyph = "*" },
	{ flag = "isMailBox",             stock = "MarkMail",              key = "mail",     glyph = "@" },
	{ flag = "isAuction",             stock = "MarkAuction",           key = "auction",  glyph = "A" },
	{ flag = "isDepositeBoxAccessor", stock = "MarkSafe",              key = "storage",  glyph = "B" },
	{ flag = "isTrainer",             stock = "MarkTrainer",           key = "trainer",  glyph = "T" },
	{ flag = "isRemortMaster",        stock = "MarkRemort",            key = nil,        glyph = "R" },
	{ flag = "isCurrencyExchanger",   stock = "MarkCurrencyExchanger", key = nil,        glyph = "C" },
	{ flag = "isChangeRoomMaster",    stock = "MarkChangeRoom",        key = nil,        glyph = "W" },
	{ flag = "isRewardsExchange",     stock = "MarkRewardsExchange",   key = nil,        glyph = "X" },
	{ flag = "canTakeRestedExp",      stock = "MarkMug",               key = nil,        glyph = "Z" },
	{ flag = "isVendor",              stock = "MarkTrader",            key = "vendor",   glyph = "$" },
}

--------------------------------------------------------- stock mark textures

-- Stock art, borrowed from the client instead of copied into the addon: we
-- compute the NAME the client uses and ask the client for the texture, so a
-- patch that redraws an icon redraws ours with it.
--
-- Group candidates per kind. "QuestIcons" is the client's own listName (see
-- avatar.GetInteractorQuestIconLayers in Interface/Common/Script/
-- ScriptQuestBookExtension.lua); the size-suffixed spellings are guesses at
-- how the resource lists are registered, and the service names come from the
-- texture folders the stock overtip draws from.
-- "marks" is OUR group (AddonDesc texturesGroups): the same art, carried by the
-- addon because the client declines to share its own — measured in game
-- 2026-08-23, none of the client names below resolved, the per-texture getters
-- do not exist in an addon state, and neither does GetInteractorQuestIconLayers.
-- The client names stay FIRST and cost six optional lookups once per session:
-- the day a patch does publish them, the marks come from the client again with
-- no code change, which is what we wanted in the first place.
local NP_TEX_GROUPS = {
	quest   = { "QuestIcons", "QuestIconsLarge", "QuestIconsMedium",
		"QuestIconsSmall", "marks" },
	service = { "OvertipMarks", "DetectorIcons", "marks" },
}
-- One name per kind that MUST exist if the group is the right one.
local NP_TEX_PROBE = { quest = "QuestHighSoloCommon", service = "MarkTrader" }

local npTexKind  = {}   -- kind -> { group, obj|direct, how } | false (swept, no luck)
local npTexCache = {}   -- kind .. "/" .. name -> TextureId | false

local function npGroupTexture( obj, name )
	if not (obj and obj.GetTexture) then return nil end
	if obj.HasTexture and not obj:HasTexture( name ) then return nil end
	return obj:GetTexture( name )
end

-- Which group name this client registers its lists under is unproven, so each
-- candidate is tried once per kind and the winner is remembered.
--
-- Only the two DOCUMENTED getters run here, and only with optional=true: their
-- contract says a miss is not an engine error. AddonBase also publishes
-- per-texture variants (common.GetStateRelatedGroupTexture and friends, bare
-- globals GetStateTextureFrom / GetTextureFrom) with no optional flag and no
-- documentation — an undocumented call that turns out to raise C-side would
-- abort this chunk and take the whole nameplate module with it, and pcall is
-- no protection against that in this engine. /mui np3d tex exercises them in
-- slash context instead; if they answer, they get wired in next round.
--
-- Everything goes through common.* FIELDS on purpose: reading an undeclared
-- bare global aborts the chunk, indexing the declared `common` table never does.
local function npTexEntry( kind )
	local cached = npTexKind[ kind ]
	if cached ~= nil then return cached or nil end
	local probe = NP_TEX_PROBE[ kind ]
	for _, g in ipairs( NP_TEX_GROUPS[ kind ] or {} ) do
		for _, getter in ipairs( { "GetStateRelatedTextureGroup",
				"GetAddonRelatedTextureGroup" } ) do
			local f = common[ getter ]
			local obj = type( f ) == "function" and f( g, true ) or nil
			if npGroupTexture( obj, probe ) then
				local e = { group = g, obj = obj, how = getter }
				npTexKind[ kind ] = e
				return e
			end
		end
	end
	npTexKind[ kind ] = false
	return nil
end

-- Named stock texture or nil. Both answers are cached: the sweep runs once per
-- name, never per unit and never per tick. /mui np3d tex reports what resolved.
function npStockTexture( kind, name )
	if type( name ) ~= "string" or name == "" then return nil end
	local key = kind .. "/" .. name
	local hit = npTexCache[ key ]
	if hit ~= nil then return hit or nil end
	local e = npTexEntry( kind )
	local tex = e and npGroupTexture( e.obj, name ) or nil
	npTexCache[ key ] = tex or false
	return tex
end

function npTexHow( kind )
	local e = npTexKind[ kind ]
	if e == nil then return "unswept" end
	if e == false then return "none" end
	return e.how .. " " .. e.group
end

------------------------------------------------------------ quest mark names

-- The client's names for the quest-giver scrolls, in the order it prefers them
-- when one giver offers several quests at once (sysQuestgiverIconPriority).
local NP_QUEST_ICON_PRIORITY = {
	"QuestHighCurrent", "QuestLowCurrent",
	"QuestHighRaidSecret", "QuestHighPartySecret", "QuestHighSoloSecret",
	"QuestHighRaidCommon", "QuestHighPartyCommon", "QuestHighSoloCommon",
	"QuestLowRaidCommon", "QuestLowPartyCommon", "QuestLowSoloCommon",
	"QuestLowRaidRepeatable", "QuestLowPartyRepeatable", "QuestLowSoloRepeatable",
	"QuestHighUnavailable", "QuestLowUnavailable",
	"QuestHighProgress", "QuestLowProgress",
}
local npQuestRankTbl = nil
local function npQuestRank( name )
	if not npQuestRankTbl then
		npQuestRankTbl = {}
		for i, n in ipairs( NP_QUEST_ICON_PRIORITY ) do npQuestRankTbl[ n ] = i end
	end
	return npQuestRankTbl[ name ]
end

-- QuestId is engine userdata in game and a plain value in the harness; the
-- corpus compares them with IsEqual, so use it when the value carries one.
local function npIsCurrentQuest( qid )
	if type( avatar.GetCurrentQuest ) ~= "function" then return false end
	local cur = avatar.GetCurrentQuest()
	if cur == nil or qid == nil then return false end
	-- см. docs/lua-exceptions.md#8
	---@diagnostic disable-next-line: undefined-field
	if type( cur ) == "userdata" and cur.IsEqual then
		-- см. docs/lua-exceptions.md#8
		---@diagnostic disable-next-line: undefined-field
		return cur:IsEqual( qid ) and true or false
	end
	return cur == qid
end

-- Port of the client's avatar.GetQuestIconName (ScriptQuestBookExtension.lua):
-- priority High/Low, participants Solo/Party/Raid, flavour Common/Secret/
-- Repeatable, plus the three states the giver can be in. Kept as a pure
-- function of GetQuestInfo so the harness can walk every branch.
-- state: nil | "done" | "progress" | "unavailable".
function npQuestIconName( qid, state, ignoreCurrent )
	local info = qid ~= nil and type( avatar.GetQuestInfo ) == "function"
		and avatar.GetQuestInfo( qid ) or nil
	if type( info ) ~= "table" then return nil end
	local current = (not ignoreCurrent) and npIsCurrentQuest( qid ) or false
	if state == "done" then
		return "QuestDone" .. (current and "Current" or "")
	end
	local who = "Solo"
	local t = info.type
	if type( t ) == "number" then
		if t == QUEST_TYPE_PARTY then who = "Party"
		elseif t == QUEST_TYPE_RAID or t == QUEST_TYPE_MINI_RAID then who = "Raid"
		end
	end
	-- Order is the client's, and it matters: measured in game, a hub NPC hands
	-- back isLowPriority AND isRepeatable on the same quest, so whichever test
	-- runs first decides. Secret outranks everything, second-rate is implied by
	-- the flavour rather than tested on its own.
	local flavour, prio
	if info.isSecret or info.isInSecretSequence then flavour, prio = "Secret", "High"
	elseif info.isNextQuestFinder then flavour, prio = "Common", "High"
	elseif info.isRepeatable then flavour, prio = "Repeatable", "Low"
	else flavour = "Common"
	end
	if not prio then prio = info.isLowPriority and "Low" or "High" end
	if state == "unavailable" then flavour, who = "Unavailable", ""
	elseif state == "progress" then flavour, who = "Progress", ""
	elseif current then return "Quest" .. prio .. "Current"
	end
	return "Quest" .. prio .. who .. flavour
end

-- One bucket of object.GetInteractorQuests (arrays indexed from ZERO) reduced
-- to the single icon the client would show for it.
function npPickQuestIcon( bucket, state )
	if type( bucket ) ~= "table" then return nil end
	local best, bestRank = nil, nil
	for i = 0, 19 do
		local qid = bucket[ i ]
		if qid == nil then break end
		local name = npQuestIconName( qid, state )
		if name then
			local rank = npQuestRank( name ) or #NP_QUEST_ICON_PRIORITY + 1
			if bestRank == nil or rank < bestRank then best, bestRank = name, rank end
		end
	end
	return best
end

-- The buckets, mapped the way avatar.GetInteractorQuestIconLayers maps them:
--   readyToAccept — the giver takes a finished quest back -> the tick
--   readyToGive   — a quest to pick up -> the scroll for its flavour
--   soonToGive    — not offered yet -> the rolled-up scroll
--   soonToAccept  — in progress; the client's Progress texture is fully
--                   transparent, so the stock UI shows nothing and neither do we
local NP_QUEST_BUCKETS = {
	{ bucket = "readyToAccept", state = "done" },
	{ bucket = "readyToGive",   state = nil },
	{ bucket = "soonToGive",    state = "unavailable" },
}

-- The stock icon name for a giver. The client's own resolver goes first when
-- the addon state has it: it also knows the cases we cannot see (secret
-- finishers, "your quest log is full"). Callers must have checked that this
-- object IS a giver — with no quests the client function answers its catch-all
-- QuestLowUnavailable, which would put a scroll over every NPC in town.
function npQuestIconFor( id )
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	local f = avatar.GetInteractorQuestIconLayers -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
	if type( f ) == "function" then
		local layers = f( id )
		if type( layers ) == "table" and layers.iconName then
			-- iconFrontName is the tick the stock UI stacks ON TOP of the scroll.
			-- We own one layer, so the tick wins: "hand it in" is the actionable half.
			return layers.iconFrontName or layers.iconName
		end
	end
	local q = type( object.GetInteractorQuests ) == "function"
		and object.GetInteractorQuests( id ) or nil
	if type( q ) ~= "table" then return nil end
	for _, b in ipairs( NP_QUEST_BUCKETS ) do
		local name = npPickQuestIcon( q[ b.bucket ], b.state )
		if name then return name end
	end
	return nil
end

-- Glyph fallback flavour: when the client will not hand the art over, the
-- computed NAME still carries everything the colour used to say.
local function npQuestGlyph( name )
	local glyph = string.find( name, "Done", 1, true ) and "?" or "!"
	local css = "ColorYellow"
	if string.find( name, "Secret", 1, true ) then css = "ColorMagenta"
	elseif string.find( name, "Party", 1, true )
		or string.find( name, "Raid", 1, true ) then css = "ColorCian"
	elseif string.find( name, "Repeat", 1, true ) then css = "ColorGreen"
	elseif string.find( name, "Unavailable", 1, true )
		or string.find( name, "Low", 1, true ) then css = "ColorGray60"
	end
	return glyph, css
end

-- What marker a unit carries, in priority order:
--   1. unit.GetOvertipTexture — the creature own special icon. Measured nil for
--      quest givers and the teleport master on the live client (2026-08-23),
--      but when a creature script does set one it is the exact stock art.
--   2. the stock quest scroll, named by the client's own rules and fetched from
--      the client's own texture list (npQuestIconFor + npStockTexture). Only
--      for objects the interactor info calls a giver: with no quests the
--      client's resolver answers a catch-all "unavailable" scroll.
--   3. the stock service mark for the first service flag that fires.
--   4. the interface-map marker of that service type (the route that gave us
--      the postman before the texture lists were tried).
--   5. a glyph — the flavour survives in its colour.
local function npMarkOf( id )
	if object.IsPlayer( id ) then return nil, nil, nil end
	local tex = type( unit.GetOvertipTexture ) == "function"
		and unit.GetOvertipTexture( id ) or nil
	if tex then return tex, nil, nil, "creature" end
	local info = type( object.GetInteractorInfo ) == "function"
		and object.GetInteractorInfo( id ) or nil
	if type( info ) ~= "table" then return nil, nil, nil, nil end
	if info.isQuestGiver or info.isSecretFinisher then
		local name = npQuestIconFor( id )
		if name then
			local qtex = npStockTexture( "quest", name )
			if qtex then return qtex, nil, nil, "quest" end
			local glyph, css = npQuestGlyph( name )
			return nil, glyph, css, "quest"
		end
	end
	for _, s in ipairs( NP_MARK_SERVICE ) do
		if info[ s.flag ] and NPRules.service( s.key ) then
			local kind = s.key or s.flag
			local stock = npStockTexture( "service", s.stock )
			if stock then return stock, nil, nil, kind end
			local svcTex = s.key and npZoneMarkTextures()[ s.key ] or nil
			if svcTex then return svcTex, nil, nil, kind end
			return nil, s.glyph, "ColorBlue", kind
		end
	end
	return nil, nil, nil, nil
end

-- Hiding the stock overtip layer takes its quest and portal marks with it, and
-- those belong to units we mostly do NOT plate (friendly NPCs). Such a unit
-- gets a marker-ONLY plate so the information comes back. Cached per id: two
-- engine calls once per unit, not per tick — invalidated by the quest-mark
-- event, by despawn and by a zone change.
local npMarkCache = {}
local function npMarkOnlyWanted( id, utype )
	if not (settings.npShowQuestMark and settings.npHideStockOvertips) then
		return false
	end
	if utype == "ENEMY_NPC" or utype == "ENEMY_PLAYER" then return false end
	-- the type already says it (npUnitType asks IsPlayer first)
	if utype == "FRIENDLY_PLAYER" then return false end
	local c = npMarkCache[ id ]
	if c == nil then
		local tex, glyph, _, kind = npMarkOf( id )
		-- A vendor is not worth a plate of its own: cities are full of them and
		-- the mark says the least. It still shows on a unit we plate anyway.
		c = (tex ~= nil or glyph ~= nil) and kind ~= "vendor"
		npMarkCache[ id ] = c
	end
	return c
end

-- IsPet also covers assistants and mercenaries. FollowerMaster catches other
-- summons that have a master, such as turrets.
local function npIsMinion( id )
	if object.IsPet( id ) then return true end
	if object.IsUnit( id ) and type( unit.GetFollowerMaster ) == "function"
		and unit.GetFollowerMaster( id ) then return true end
	return false
end

-- A single failed selection check while crossing a casting unit should
-- not tear down its entire projection. Never admit new or changed units
-- this way. Death, range, context and explicit despawn still win.
local function selectable( id )
	local rec = npRoster:Get( id )
	if unit.CanSelectTarget( id ) then
		if rec then rec.selectionLost = nil end
		return true
	end
	if not rec or not rec.castOn or rec.utype ~= npUnitType( id ) then return false end
	local now = common.GetAbsTimeMs()
	if not mobCastProgress( rec.castEntry, now ) then return false end
	if not rec.selectionLost then
		rec.selectionLost = now
		npStat.castGrace = npStat.castGrace + 1
	end
	return now - rec.selectionLost < NP_SELECTION_GRACE_MS
end

-- Guard CanSelectTarget with IsExist and reuse the type and distance in selection.
local function npWanted( id )
	if npBlacklist[ id ] then return false end
	if not object.IsExist( id ) then return false end
	-- the avatar's id: the player role mirrors it (one engine call per unit
	-- in the zone list otherwise); callers hold npActive()
	if id == (roleUnit.player or avatar.GetId()) then
		return settings.npPersonal and not object.IsDead( id ), "FRIENDLY_PLAYER", 0
	end
	if object.IsDead( id ) then return false end
	if not selectable( id ) then return false end
	-- isInternal=true: without it GetDistance applies the detectability
	-- filter and returns nil for ordinary world mobs (in-game verified —
	-- every unit fell into the "far" bucket). nil now fails OPEN: the unit
	-- is in the zone list, the cap + the 100m scene cutoff still bound it.
	local dist = object.GetDistance( id, false, true )
	local utype = npUnitType( id )
	local range = npT( utype, "Range" ) or 0
	if dist and dist > (range > 0 and range or settings.npMaxDistance) then return false end
	if not NPRules.allowed( id, utype, dist, id == npCurrentTarget ) then return false end
	distances[ id ] = dist
	if not npT( utype, "Enabled" ) then
		-- ...unless it is what you are aiming at: a merchant whose profile is
		-- off still deserves a plate while it is the target. IsUnit gates it,
		-- because a target need not be a unit at all — devices and world
		-- objects are selectable too, and every unit.* getter on the paint
		-- path throws C-side on one. The doc's own example for IsUnit is
		-- exactly this: check before calling unit.* on avatar.GetTarget().
		local ok
		if npTargetOverride( id ) then
			ok = type( object.IsUnit ) ~= "function" or object.IsUnit( id )
		else
			ok = npMarkOnlyWanted( id, utype )
		end
		return ok, utype, dist
	end
	-- Visibility rules last, and behind their own switches: they are the only
	-- checks here that cost extra C calls, so distance and profile filter the
	-- crowd down before anyone pays for them. The current target is exempt
	-- from the combat rule — losing the plate you are aiming at is never what
	-- the option meant.
	if settings.npCombatOnly and id ~= npCurrentTarget
			and not object.IsInCombat( id ) then
		return false
	end
	if (settings.npHideFriendlyPets or settings.npHideEnemyPets)
			and npIsMinion( id ) then
		local friendly = (utype == "FRIENDLY_NPC" or utype == "FRIENDLY_PLAYER")
		if friendly and settings.npHideFriendlyPets then return false end
		if not friendly and settings.npHideEnemyPets then return false end
	end
	return true, utype, dist
end

-- utype: npUnitType( id ), which npWanted already worked out. It carries both
-- facts this needs — enemy or not, player or not — so they cost no engine call.
local function npPriority( id, utype )
	utype = utype or npUnitType( id )
	local isPlayer = (utype == "ENEMY_PLAYER" or utype == "FRIENDLY_PLAYER")
	if settings.npPersonal and id == (roleUnit.player or NPRules.player) then return 90 end
	local p = (utype == "ENEMY_NPC" or utype == "ENEMY_PLAYER") and 2 or 1
	-- A marker-only plate is a courtesy, not a target: it must never evict a
	-- real one when the cap bites. It stops being a courtesy the moment you
	-- aim at it, which is why this asks npIsMarkOnly and not the raw profile —
	-- the early return would otherwise swallow the +100 the target is owed.
	if npIsMarkOnly( id, utype ) then return 0 end
	-- Elitness rides unit.GetQuality: one call, a full scale, and documented
	-- to answer COMMON for players — where HasBossPlate threw a C-side
	-- "not a Mob?" that killed the reconcile chunk (pcall would not have
	-- silenced the C log either). The player gate stays as defence in depth.
	if not isPlayer and npQualityApi() then
		local q = unit.GetQuality( id )
		if q == UNIT_QUALITY_BOSS or q == UNIT_QUALITY_RAID_BOSS then p = 4
		elseif q == UNIT_QUALITY_ELITE or q == UNIT_QUALITY_FLAVOR_ELITE
			or q == UNIT_QUALITY_MINI_BOSS or q == UNIT_QUALITY_RAID_ELITE then p = 3
		elseif q == UNIT_QUALITY_CRITTER then p = 0
		end
	end
	if settings.npPrioritizeCast and mobCasts and mobCastProgress( mobCasts[id], common.GetAbsTimeMs() ) then p = p + 5 end
	if not isPlayer and settings.npObjective then
		local objective = NPRules.quest( id, npIsCurrentQuest )
		if objective and settings.npQuestPriority then p = p + 3 end
	end
	if settings.npTargetAlwaysShow and id == npCurrentTarget then p = p + 100 end
	return p
end

-- Pure: top-`cap` candidate ids by (priority desc, distance asc). Global so
-- the harness can exercise the eviction order directly. Under the cap nobody is
-- evicted, and the roster takes the ids as a set: no sort.
local function npCandBefore( a, b )
	if a.prio ~= b.prio then return a.prio > b.prio end
	if a.dist == b.dist then return (a.order or 0) < (b.order or 0) end
	return (a.dist or 999) < (b.dist or 999)
end
local function cappedTypes()
	for _, kind in ipairs( NP_TYPES ) do
		if (npT( kind, "Cap" ) or 0) > 0 then return true end
	end
end

function npSelect( cands, cap )
	local capped = settings and cappedTypes()
	if capped or (settings and settings.npReduceOverlap) or (cap and #cands > cap) then table.sort( cands, npCandBefore ) end
	local ids, counts = {}, {}
	for _, candidate in ipairs( cands ) do
		if cap and #ids >= cap then break end
		local kind = candidate.utype
		local max = capped and kind and npT( kind, "Cap" ) or 0
		if max == 0 or (counts[ kind ] or 0) < max then
			ids[ #ids+1 ] = candidate.id
			if max > 0 then counts[ kind ] = (counts[ kind ] or 0)+1 end
		end
	end
	return ids
end

local function npCollectCandidates()
	local list = avatar.GetUnitList()
	local cands = {}
	if type( list ) ~= "table" then return cands end
	local personal = settings.npPersonal and NPRules.player
	for i = 1, #list + (personal and 1 or 0) do
		local id = list[ i ] or personal
		if id == personal then personal = nil end
		if not id then break end
		local wanted, utype, dist = npWanted( id )
		if wanted then
			-- A missed despawn can leave the same id in both snapshots.
			-- Rebuild the static name, style and attachment on a type change.
			local rec = npRoster:Get( id )
			if rec and rec.utype ~= utype then
				if mobCasts then mobCasts[ id ] = nil end
				npRoster:Remove( id )
				npMarkCache[ id ] = nil
			end
			cands[ #cands + 1 ] = { id = id, utype = utype, prio = npPriority( id, utype ), dist = dist, order = i }
		end
	end
	return cands
end

--------------------------------------------------------------- paint

local function npHpString( fmt, pct, value )
	if settings.npHideFull and pct >= 100 then return "" end
	if fmt == "current" and value then return formatNumber( value, settings.numberPrefixStyle, settings.decimalLength ) end
	if fmt == "percent" or fmt == "current" then return tostring( pct ) .. "%" end
	return ""
end

function npHpTextOn( utype )
	local fmt = npT( utype, "HealthText" )
	return (fmt ~= nil and fmt ~= "none") and true or false
end

-- Ordinary screen widgets. Do not consume a scene slot, attach to a real
-- unit, or take ownership of any stock overtip while editing a profile.
local samples = {}
local editor

local function sampleAuras( h, utype, now )
	local entries = {}
	local control = h.sampleMode == "control"
	if (not h.nameOnlyOn or settings.npAuraNames) and settings.npShowDebuffs and npT( utype, "Auras" ) then
		local count = math.min( NP_DEBUFF_MAX, settings.npMaxDebuffs )
		for k = 1, count * (settings.npAuraBuffs and 2 or 1) do
			local tex = muiTestIcon( k )
			if tex then
				entries[#entries+1] = { tex=tex, stack=k, positive=k>count,
					control=control and k==1, ends=now + k*3000 }
			end
		end
	end
	npOps.setDebuffs( h, entries )
	if control and #entries == 0 then
		NPView.label( h, "SampleCC", L.NP_OPT_CONTROL, 2, h.nameY, h.pad-8, 12, "right", "ColorWarmYellow" )
	end
	if #entries > 0 and (settings.npAuraTimers or settings.npAuraExpire > 0) then
		h.sampleAuraEnd = now+3000
	end
end

local function sampleLayout( h, utype, mode, target, boss, now )
	npOps.castShow( h, false )
	NPView.clear( h )
	h.castEnd, h.sampleAuraEnd, h.debuffEntries = nil, nil, nil
	h.sampleMode = mode
	local s = settings
	local nameOnly = npT( utype, "NameOnly" ) and not (target and s.npTargetFullPlate)
	h.sampleCast = mode == "casting" and not nameOnly and s.npShowCast and (target or not s.npCastTargetOnly)
	local scale = h.sampleCast and s.npCastScale or mode == "aggro" and s.npThreatScale or 1
	local w, bh = npGeomFor( utype, target, boss, scale )
	npOps.setLayout( h, npHpTextOn( utype ), false, nameOnly, w, bh )
	npOps.setNameOnly( h, nameOnly )
	npOps.setMark( h, mode == "hover" and "hover" or target and "target" or nil )
	local name = L[ "CFG_NP_T_" .. utype ] .. (s.npShowLevel and " 115" or "")
	local css = target and "ColorWarmYellow" or "ColorWhite"
	if mode == "aggro" then
		if nameOnly or s.npThreatMode == "name" then css = "ColorRed"
		elseif s.npThreatMode == "border" then
			NPView.outline( h, "Aggro", s.colors.npThreatBad, h.pad+1, h.barY, w-2, bh, 2 )
		end
	end
	npSetName( h.nameW, name, css )
	h.nameW:Show( s.npShowName or nameOnly )
	sampleAuras( h, utype, now )
	if h.sampleCast then npOps.castShow( h, true ) end
	npOps.setShown( h, true )
	return npBoxHeight( bh, nameOnly, false )
end

local function sampleColor( utype, pct, mode )
	local c = settings.colors
	if mode == "aggro" and settings.npThreatMode == "fill" then return c.npThreatBad end
	local bucket = npHpBucket( pct )
	if bucket == "crit" then return c.npHealthCrit end
	if bucket == "low" then return c.npHealthLow end
	if settings.npClassColors then
		if utype == "ENEMY_PLAYER" then return settings.classColors.MAGE end
		if utype == "FRIENDLY_PLAYER" then return settings.classColors.PRIEST end
	end
	if utype == "NEUTRAL_NPC" then return c.npNeutral end
	if utype == "FRIENDLY_NPC" or utype == "FRIENDLY_PLAYER" then return c.npFriendly end
	return c.npEnemy
end

local function samplePaint( h, utype, pct, now, phase )
	if h.sampleAuraEnd and now >= h.sampleAuraEnd then sampleAuras( h, utype, now ) end
	if h.nameOnlyOn then return end
	npOps.setFillColor( h, sampleColor( utype, pct, h.sampleMode ) )
	npOps.setHp( h, pct )
	npOps.setHpText( h, npHpString( npT( utype, "HealthText" ), pct, pct*100 ) )
	NPView.health( h, pct, { additionalPercents=16, isInvulnerable=utype=="NEUTRAL_NPC" } )
	if h.sampleCast and (not h.castEnd or now >= h.castEnd) then
		local ms = phase and 3000 + phase*400 or 4000
		local left = phase and ms or 1600
		-- The editor is a still frame, not an interrupted spell. Preserve
		-- the selected cast colour without starting a resize animation.
		npOps.castSync( h, phase and 0 or 0.6, phase and ms or 0, false )
		local mob = utype ~= "FRIENDLY_PLAYER" and utype ~= "ENEMY_PLAYER"
		NPView.cast( h, { name=userMods.ToWString( L.TEST_EFFECTS[1] ), duration=ms,
			isChannel=utype=="NEUTRAL_NPC" }, left, now, mob and settings.npCastVictim and L.TEST_NAMES[1], muiTestIcon( 1 ) )
		h.castEnd = now + left
	end
end

-- The two selectors and the target flag belong to this window only. Read
-- each field key at event time so a switch cannot write to the previous type.
local function editorKey( field )
	if field == "npNameFont" then return field end
	return NP_TYPE_PREFIX[editor.utype] .. field
end

-- Explain why the live profile can hide what the example is illustrating.
local function hiddenSetting( e )
	local s, nameOnly = settings, e.plate.nameOnlyOn
	if e.mode == "casting" then
		if not s.npShowCast then return L.CFG_NP_CAST end
		if nameOnly then return L.CFG_NP_T_NAMEONLY end
		if not e.target and s.npCastTargetOnly then return L.NP_CASTTARGETONLY end
	elseif e.mode == "control" then
		if not s.npShowDebuffs then return L.CFG_NP_DEBUFFS end
		if not npT( e.utype, "Auras" ) then return L.NP_AURAS end
		if nameOnly and not s.npAuraNames then return L.NP_AURANAMES end
		if not s.npAuraControl then return L.NP_AURACONTROL end
	elseif e.mode == "aggro" then
		if nameOnly then return L.CFG_NP_T_NAMEONLY end
		if not s.npThreat then return L.CFG_NP_THREAT end
		if s.npThreatMode == "name" and not s.npShowName then return L.CFG_NP_NAME end
	elseif e.mode == "hover" then
		if not s.npHoverHighlight then return L.CFG_NP_HOVER end
		if nameOnly and not s.npNameTarget then return L.NP_NAMETARGET end
		if not s.npHoverWash and (nameOnly or not s.npHoverRim) then return L.NP_HOVERWASH end
	end
end

local function positionSamples()
	if not next( samples ) then return end
	local _, screenH = aceScreenSize()
	local y, margin = editor and editor.frame:GetHeight()+57 or 90, 6
	for i=1, #NP_TYPES do
		local h = samples[i]
		if h and h.sampleHeight then
			if y > 90 and y + h.sampleHeight > screenH-12 then
				y, margin = 90, margin + npBoxWidth( NP_W_MAX )+12
			end
			h.w:SetPlacementPlain( { alignX=WIDGET_ALIGN_HIGH, highPosX=margin, posY=y } )
			y = y + h.sampleHeight + 12
		end
	end
end

local function refreshEditor()
	if not editor then return end
	local e, now = editor, common.GetAbsTimeMs()
	for field, control in pairs( e.controls ) do
		local value = settings[editorKey( field )]
		if control:GetValue() ~= value then control:SetValue( value ) end
	end
	local h = e.plate
	local height = sampleLayout( h, e.utype, e.mode, e.target, false, now )
	samplePaint( h, e.utype, 68, now )
	NPView.forget( h )
	local hint = hiddenSetting( e )
	local status = hint and string.format( L.NP_PREVIEW_HIDDEN, hint ) or ""
	if not npT( e.utype, "Enabled" ) then
		status = L.NP_PREVIEW_DISABLED .. (hint and " · " .. hint or "")
	end
	e.frame:SetStatusText( status )
	-- This group participates in the same Flow as the controls. Its size
	-- reserves space for the actual number of rows and the frame footer.
	local _, screenH = aceScreenSize()
	local controls = e.frame:GetHeight()-e.area:GetHeight()
	local areaHeight = math.min( height+24, math.max( 100, screenH-controls-60 ) )
	if e.area:GetHeight() ~= areaHeight then
		e.area:SetHeight( areaHeight )
		e.frame:DoLayout()
		positionSamples()
	end
	-- At extreme aura counts keep the health and cast bars in view.
	h.w:SetPlacementPlain( { alignX=WIDGET_ALIGN_LOW, posX=math.floor( (e.area:GetWidth()-npBoxWidth( h.fullW ))/2 ),
		posY=areaHeight-height-12, highPosX=0 } )
end

-- ACD keeps only the active page in children. Let its own getter read the
-- value, since the main dialog may be showing a different unit type. Never
-- reopen it while dragging a slider or retain controls across page changes.
local function reloadVisibleOption( w, kind, label )
	if w.type == kind and w._label == label and w._acdReload then
		w._acdReload()
		return true
	end
	if w.children then
		for _, child in ipairs( w.children ) do
			if reloadVisibleOption( child, kind, label ) then return true end
		end
	end
end

local function editorField( gui, e, field, row )
	local kind = row.options and "Dropdown" or row.kind == "toggle" and "CheckBox" or "Slider"
	local w = gui:Create( kind )
	w:SetRelativeWidth( 0.5 )
	w:SetLabel( field == "npNameFont" and L.NP_PREVIEW_FONT or field == "mode" and L.NP_PREVIEW_MODE or L[row.label] )
	if row.options then
		local choices, order = {}, {}
		for _, opt in ipairs( row.options ) do
			choices[opt.value] = L[opt.label]
			order[#order+1] = opt.value
		end
		w:SetList( choices, order )
	elseif kind == "Slider" then
		w:SetSliderValues( row.min, row.max, row.step )
	end
	local temporary = field == "utype" or field == "mode" or field == "target"
	if temporary then w:SetValue( e[field] )
	else
		w:SetValue( settings[editorKey( field )] )
		e.controls[field] = w
	end
	w:SetCallback( "OnValueChanged", function( _, _, value )
		if editor ~= e or value == nil then return end
		if temporary then
			e[field] = value
			refreshEditor()
			return
		end
		local key = editorKey( field )
		if value == settings[key] then return end
		settings[key] = value
		saveSettings()
		applyNameplatesSettings()
		local dialog = E.Libs.ACD
		local menu = dialog and dialog.OpenFrames.ModernUI
		if menu and dialog:NavStatus( "ModernUI", "" ).selected == "nameplates" then
			reloadVisibleOption( menu, kind, L[row.label] )
		end
		if muiTest then muiTestRefresh() end
	end )
	e.frame:AddChild( w )
end

function npPreviewEditor()
	local gui, backend = aceToolkit()
	if not gui or not backend or not npPlateDesc or not npOps then return end
	if editor then editor.frame:SetTopLevel(); refreshEditor(); return editor.frame end
	local f = gui:Create( "Frame" )
	local screenW = aceScreenSize()
	f:SetTitle( L.NP_PREVIEW .. " · " .. L.CFG_CAT_NAMEPLATES )
	f:SetLayout( "Flow" )
	f:SetWidth( math.min( npBoxWidth( NP_W_MAX )+24, screenW-20 ) )
	backend:Open( f )
	f:SetTopLevel()
	f:EnableResize( false )
	f:SetPosition( math.max( 0, screenW-f:GetWidth()-10 ), 45 )
	local e = { frame=f, controls={}, utype=NP_TYPES[1], mode=settings.npSample, target=false }
	editor = e
	f:SetCallback( "OnClose", function()
		editor = nil
		if e.plate then
			NPView.forget( e.plate )
			if e.plate.w:IsValid() then e.plate.w:DestroyWidget() end
		end
		gui:Release( f )
		positionSamples()
	end )
	local fields, types = npProfileFields(), {}
	for _, utype in ipairs( NP_TYPES ) do types[#types+1] = { value=utype, label="CFG_NP_T_"..utype } end
	editorField( gui, e, "utype", { label="CFG_TAB_NP_TYPES", options=types } )
	editorField( gui, e, "mode", fields.npSample )
	for _, field in ipairs( { "Width", "BarHeight", "npNameFont", "HealthText", "Enabled", "NameOnly", "Auras" } ) do
		editorField( gui, e, field, fields[editorKey( field )] )
	end
	editorField( gui, e, "target", { label="CFG_TAB_NP_TARGET", kind="toggle" } )
	local area = gui:Create( "SimpleGroup" )
	area:SetFullWidth( true )
	area.LayoutAutoHeight = false
	f:AddChild( area )
	e.area = area
	e.plate = area.frame.real and npOps.makePlate( "Editor", area.frame.real )
	if not e.plate then f:Fire( "OnClose" ); return end
	area.frame.real:SetClipContent( true )
	refreshEditor()
	return f
end

function testNameplates( now, full )
	if not npPlateDesc then return end
	local moved = false
	for i, utype in ipairs( NP_TYPES ) do
		local h = samples[ i ] or npOps.makePlate( i )
		if h then
			if full or not h.sampleHeight then
				h.sampleHeight = sampleLayout( h, utype, settings.npSample, i==1, i==1, now )
				moved = true
			end
			samples[ i ] = h
			samplePaint( h, utype, muiTestPercent( now, i ) - 12, now, i )
		end
	end
	if moved then positionSamples() end
end

function testNameplatesHide()
	for _, h in pairs( samples ) do
		npOps.castShow( h, false )
		NPView.clear( h )
		h.sampleHeight = nil
		h.castEnd, h.sampleAuraEnd, h.debuffEntries = nil, nil, nil
		npOps.setShown( h, false )
	end
end

-- Interaction marker. unit.GetOvertipTexture hands back the very texture the
-- stock overtip draws for this unit (portals, special actions and whatever else
-- the creature script set), so nothing is copied out of the client. When there
-- is no texture but the object has quests (object.HasQuest, false for players
-- by contract), a glyph stands in — the engine exposes no way to tell a
-- "take it" mark from a "hand it in" one without becoming the interactor.
--
-- Event-driven plus a paint at attach: EVENT_QUEST_MARK_UPDATED covers the
-- state that actually changes, so this never joins the 1 Hz poll.
npPaintMark = function( rec )
	-- "off" is a sentinel, not nil: callers clear markSig to force a repaint,
	-- and a nil-means-off cache would swallow exactly that clear (the same
	-- trap the health text fell into on the name-only flip).
	if not settings.npShowQuestMark then
		if rec.markSig ~= "off" then
			rec.markSig = "off"
			rec.h.hasMark = false
			npOps.setInteractMark( rec.h, nil, nil, nil )
		end
		return
	end
	if not object.IsExist( rec.id ) then return end
	local tex, glyph, css = npMarkOf( rec.id )
	local sig = tostring( tex ) .. "/" .. tostring( glyph ) .. "/" .. tostring( css )
	if sig == rec.markSig then return end
	rec.markSig = sig
	rec.h.hasMark = (tex or glyph) and true or false
	npOps.setInteractMark( rec.h, tex, glyph, css )
end

npPaintHp = function( rec, checked )
	if rec.nameOnly then return end
	if not checked and not object.IsExist( rec.id ) then return end
	local hi = object.GetHealthInfo( rec.id )
	if not hi then return end
	local pct = hi.valuePercents
	if pct == nil and hi.limit and hi.limit > 0 then
		pct = math.floor( (hi.value or 0) * 100 / hi.limit )
	end
	pct = pct or 0
	-- The bar only cares about the percentage, the text can carry the raw
	-- value: with the `current` format the number moves while the percentage
	-- stands still, so the skip key holds both.
	local key = pct .. ":" .. tostring( hi.value )
	if settings.npAbsorb or settings.npInvulnerable or settings.npCriticalGlow then
		key = key .. ":" .. tostring(hi.additionalPercents or hi.additionalValue) .. ":" .. tostring(hi.isInvulnerable)
		if key ~= rec.hpKey and rec.h.barY then NPView.health( rec.h, pct, hi ) end
	end
	if key == rec.hpKey then return end
	rec.hpKey = key
	if pct ~= rec.lastPct then
		-- Cutaway: the strip the hit just took, parked where the fill now ends
		-- and shrunk to nothing by the engine. Read BEFORE lastPct moves, and
		-- only downwards — a heal must not leave a tail. lastPct starts at -1,
		-- so the first paint of a plate never fires one.
		if settings.npCutaway and rec.lastPct >= 0 and pct < rec.lastPct then
			npOps.setCutaway( rec.h, rec.lastPct, pct, settings.npCutawayMs )
		end
		rec.lastPct = pct
		npOps.setHp( rec.h, pct )
		-- Repaint on bucket CHANGE only: a mob bleeding from 39% to 38% must
		-- not cost a colour call per tick.
		local bucket = npHpBucket( pct )
		if bucket ~= rec.hpBucket then
			rec.hpBucket = bucket
			npOps.setFillColor( rec.h, npRecFill( rec ) )
		end
	end
	local fmt = npT( rec.utype, "HealthText" )
	if fmt and fmt ~= "none" then
		local str = npHpString( fmt, pct, hi.value )
		if str ~= rec.hpStr then
			rec.hpStr = str
			npOps.setHpText( rec.h, str )
		end
	elseif rec.hpStr ~= nil then
		rec.hpStr = nil
		npOps.setHpText( rec.h, nil )
	end
end

--------------------------------------------------------------- reconcile

local npApplyModes
-- Projected coordinates are a snapshot. Dim lower-priority neighbours
-- without moving attachments, hiding targets or allocating extra widgets.
local function dimOverlap( ids )
	local boxes = {}
	local width, height = aceScreenSize()
	for _, id in ipairs( ids ) do
		local rec = npRoster:Get( id )
		if rec then
			rec.overlap = nil
			local p = object.GetInstantProjectedInfo( id, ATTACHED_OBJECT_POS_UP )
			if p and p.canProject ~= false and p.posX and p.posY and math.abs(p.posX)<1 and math.abs(p.posY)<1 then
				local x, y = p.posX*width/2, p.posY*height/2
				local half = (rec.h.fullW or NP_BASE_W)/2
				for _, b in ipairs( boxes ) do
					if math.abs(x-b.x) < half+b.half and math.abs(y-b.y) < 30 then
						rec.overlap = true
						break
					end
				end
				if not rec.overlap then boxes[#boxes+1] = { x=x, y=y, half=half } end
			end
		end
	end
end

function npReconcile( applying )
	if not npActive() then
		if not npRoster:IsEmpty() then npRoster:RemoveAll() end
		return
	end
	npStat.recons = npStat.recons + 1
	NPRules.refresh()
	distances = {}
	local cands = npCollectCandidates()
	npStat.cands = #cands
	local b = muiPerfB
	if b then
		b.np = b.np + 1
		if #cands > b.npMax then b.npMax = #cands end
	end
	local selected = npSelect( cands, npCap() )
	npRoster:SetList( selected )
	if settings.npReduceOverlap and object.GetInstantProjectedInfo then dimOverlap( selected ) end
	local now = common.GetAbsTimeMs()
	for id, deadline in pairs( returningCasters ) do
		if now > deadline then returningCasters[ id ] = nil end
	end
	-- Threat costs one engine call per plate per second, so the gates are
	-- ordered cheapest first and the avatar id is read once, not per unit.
	-- NPC types only: threat is meaningless between players, and unit.* getters
	-- have thrown C-side on players before (HasBossPlate).
	local threatOn = settings.npThreat and (not settings.npThreatGroup or NPRules.raid or NPRules.party)
		and type( unit.GetPrimaryTarget ) == "function"
	local myId = (threatOn or settings.npAttackers) and avatar.IsExist() and avatar.GetId() or nil
	threatOn = threatOn and myId ~= nil
	for _, rec in npRoster:Pairs() do
		rec.dist = distances[ rec.id ]
		if not applying and (settings.npFarName > 0 or settings.npInjured or settings.npParty ~= "normal"
				or settings.npRaid ~= "normal" or settings.npWorld ~= "normal" or settings.npBattle ~= "normal"
				or settings.npInCombat ~= "normal") and not rec.markOnly and rec.nameOnly ~= npIsNameOnly( rec.id, rec.utype ) then
			npApplyModes( rec )
		end
		if not settings.npReduceOverlap then rec.overlap = nil end
		if settings.npFadeDistance or settings.npReduceOverlap then npApplyFade( rec ) end
		-- npWanted checked every selected id in this pass.
		npPaintHp( rec, true )
		if not applying then npPaintDebuffs( rec, now ) end
		local st, victim
		local attacking
		if not rec.nameOnly and (rec.utype == "ENEMY_NPC" or rec.utype == "NEUTRAL_NPC") then
			if threatOn then
				st, victim, attacking = NPRules.threat( rec.id, myId )
			elseif settings.npAttackers and myId then
				attacking = unit.GetPrimaryTarget( rec.id ) == myId
			end
		end
		rec.victim, rec.attacking = victim, attacking
		local tint = NPRules.tint( rec.id )
		if st ~= rec.threat or tint ~= rec.tint then
			local old = rec.threat
			rec.threat, rec.tint = st, tint
			if settings.npThreatScale ~= 1 and (old == "bad" or st == "bad") then
				rescale( rec )
				npCastBoot( rec )
			end
			if settings.npThreatMode == "name" then
				npOps.paintStatic( rec.h, rec.id, npMarkFor( rec.id ), st )
			end
			npOps.setFillColor( rec.h, npRecFill( rec ) )
		end
		if not applying then
			if NPRules.updateDetail( rec ) then
				rescale( rec )
				npCastBoot( rec )
			else
				NPRules.details( rec )
			end
		end
		-- Lost-FINISH failsafe (pet despawn / LoS drop the event, see the
		-- mobCasts GC note in Cast.lua): hide overrun casts at 1 Hz.
		if rec.castOn and now > rec.castEndMs + NP_CAST_OVERRUN_MS then
			npCastStop( rec )
		end
	end
end

function npEnforceTick()
	npStat.ticks = npStat.ticks + 1
	if not npStockSynced and avatar.IsExist() then
		npStockSynced = true
		npStockLegacyRestore()
	end
	-- The engine re-shows ContextOvertip on its own events — re-assert.
	if npActive() and settings.npHideStockOvertips then
		npOvertipLayerSet( false )
	end
	npReconcile()
end

function npResetAll()
	returningCasters = {}
	NPRules.reset()
	distances = {}
	npRoster:RemoveAll()
	npBlacklist = {}
	npMarkCache = {}
	npZoneMarkTex = nil   -- marker types belong to the zone map we just left
	-- Texture lists belong to the UI state, not to the zone, but a zone change
	-- is the one cheap moment to give a failed sweep a second chance: six
	-- optional group lookups, once, against a client that may have finished
	-- registering its lists since we last asked.
	npTexKind  = {}
	npTexCache = {}
end

-- Full widget teardown for addon unload.
function npDestroyPlates()
	npResetAll()
	if npOps then
		for _, h in ipairs( npFree ) do npOps.destroy( h ) end
	end
	npFree = {}
end

-- Full teardown (addon unload): plates go AND the stock overtip layer
-- comes back.
function npShutdown()
	if editor then editor.frame:Fire( "OnClose" ) end
	npDestroyPlates()
	npOvertipLayerSet( true )
end

local lastOffset = NP_OFFSET_M
function applyNameplatesSettings()
	if not npOps then return end
	layoutGeneration = layoutGeneration+1
	npClearLists()
	refreshEditor()
	NPRules.reset()
	npMarkCache = {}
	if lastOffset ~= settings.npOffset then
		lastOffset = settings.npOffset
		npRoster:RemoveAll()
	end
	npOvertipLayerSet( not (settings.nameplatesEnabled
		and settings.npHideStockOvertips) )
	-- Geometry used to force npDestroyPlates() here: the scene width was fixed
	-- at AddWidget3D and the only way to change it was to throw the pool away
	-- and register new plates. npSyncScene moves it in place now, so the width
	-- slider is a live control and the pool outlives it.
	-- npReconcile runs FIRST on purpose: SetList drops every id the engine no
	-- longer has, so the loop below is walking live units only. The event
	-- handlers have no such luxury and check for themselves.
	npReconcile( true )
	for _, rec in npRoster:Pairs() do
		if rec.h.w then NPView.clear( rec.h ); rec.h.debuffEntries = nil; rec.hpStr = nil end
		local wasNameOnly = rec.nameOnly
		rec.utype    = npUnitType( rec.id )
		rec.big      = npIsBig( rec.id )
		rec.baseScale = NPRules.scale( rec.id, rec.utype )
		rec.markOnly = npIsMarkOnly( rec.id, rec.utype )
		rec.nameOnly = rec.markOnly or npIsNameOnly( rec.id, rec.utype )
		npOps.setMarkOnly( rec.h, rec.markOnly )
		-- setNameOnly hides the HP text on the way IN; on the way OUT nothing
		-- re-shows it unless the string is recomputed, and the cached one is
		-- still equal. Drop the cache exactly on the transition.
		if rec.nameOnly ~= wasNameOnly then rec.hpStr = nil end
		-- The HP-text format is per type, and it owns the name column width;
		-- so is the geometry now, and the target/boss scales ride on top.
		layoutPlate( rec, true )
		npOps.paintStatic( rec.h, rec.id, npMarkFor( rec.id ),
			npThreatPaint( rec.threat ) )
		npOps.setNameOnly( rec.h, rec.nameOnly )
		npApplyFade( rec )
		-- npHideStockOvertips flipped live: suppress or restore in place.
		if settings.npHideStockOvertips then
			if rec.overtipPrev == nil then npOvertipSuppress( rec ) end
		else
			npOvertipRestore( rec )
		end
		-- Invalidate the cached percent when geometry or health options change.
		rec.lastPct, rec.hpKey, rec.hpBucket = -1, nil, nil
		npPaintHp( rec )
		rec.debuffSig = nil  -- max/onlyMine may have changed: force repaint
		npPaintDebuffs( rec )
		npCastBoot( rec, true )
		NPRules.details( rec )
	end
end

--------------------------------------------------------------- event handlers

function OnNpUnitsChanged( params )
	if not params then return end
	if type( params.despawned ) == "table" then
		for _, id in ipairs( params.despawned ) do
			local rec = npRoster:Get( id )
			if rec and rec.castOn then returningCasters[ id ] = common.GetAbsTimeMs() + NP_CAST_RETURN_MS end
			npRoster:Remove( id )
			OnNpObjective( { unitId=id } )
			if mobCasts then mobCasts[ id ] = nil end
			npBlacklist[ id ], npMarkCache[ id ] = nil, nil
		end
	end
	if not npActive() then return end
	if type( params.spawned ) == "table" then
		local capped = cappedTypes()
		for _, id in ipairs( params.spawned ) do
			OnNpObjective( { unitId=id } )
			-- A new spawn is a new attachment even if a despawn was lost.
			local previous = npRoster:Get( id )
			if previous then
				if mobCasts and mobCasts[ id ] and object.IsExist( id ) and previous.utype ~= npUnitType( id ) then
					mobCasts[ id ] = nil
				end
				npRoster:Remove( id )
				npMarkCache[ id ] = nil
			end
			-- cheapest first: at the cap every spawn used to pay npWanted's
			-- engine calls before being turned away
			if not capped and npRoster:Count() < npCap()
					and npWanted( id ) then
				local rec = npRoster:Add( id )
				if rec then npPaintHp( rec ) end
			end
		end
		if capped then npReconcile() end
	end
end

-- params IS the id array (indexed from 1) — the event has no named field.
function OnNpObjectsHealth( params )
	if type( params ) ~= "table" or not npActive() then return end
	for i = 1, #params do
		local rec = npRoster:Get( params[ i ] )
		if rec and settings.npInjured and rec.utype == "FRIENDLY_PLAYER" and not rec.markOnly
				and object.IsExist( rec.id ) and rec.nameOnly ~= npIsNameOnly( rec.id, rec.utype ) then
			npApplyModes( rec )
		elseif rec then
			npPaintHp( rec )
		end
	end
end

function OnNpRelationChanged( params )
	local id = params and params.unitId
	if not id or not npActive() then return end
	if cappedTypes() then npReconcile(); return end
	local rec = npRoster:Get( id )
	if rec then
		if npWanted( id ) then
			if rec.h.w then NPView.clear( rec.h ) end
			rec.threat, rec.tint, rec.victim, rec.attacking = nil, nil, nil, nil
			local wasNameOnly = rec.nameOnly
			rec.utype    = npUnitType( id )
			rec.baseScale = NPRules.scale( id, rec.utype )
			-- A relation flip can move a unit between the player and NPC
			-- families, and "boss" only means anything on the NPC side.
			rec.big      = npIsBig( id )
			rec.markOnly = npIsMarkOnly( id, rec.utype )
			rec.nameOnly = rec.markOnly or npIsNameOnly( id, rec.utype )
			npOps.setMarkOnly( rec.h, rec.markOnly )
			if rec.nameOnly ~= wasNameOnly then rec.hpStr = nil end
			layoutPlate( rec, true )
			npOps.paintStatic( rec.h, id, npMarkFor( id ),
				npThreatPaint( rec.threat ) )
			npOps.setNameOnly( rec.h, rec.nameOnly )
			rec.lastPct, rec.debuffSig = -1, nil
			rec.hpKey, rec.hpBucket = nil, nil
			npPaintHp( rec )
			npPaintDebuffs( rec )
			npCastBoot( rec )
			NPRules.details( rec )
		else
			npRoster:Remove( id )
		end
	elseif npRoster:Count() < npCap() and npWanted( id ) then
		local newRec = npRoster:Add( id )
		if newRec then npPaintHp( newRec ) end
	end
end

function OnNpNameChanged( params )
	local rec = params and npRoster:Get( params.id )
	-- IsExist before any paint: every getter behind paintStatic throws C-side
	-- on an id the engine no longer has, and that cuts the handler.
	if rec and npOps and object.IsExist( rec.id ) then
		npOps.paintStatic( rec.h, rec.id, npMarkFor( rec.id ),
			npThreatPaint( rec.threat ) )
	end
end

-- Mob cast progress (EVENT_MOB_ACTION_PROGRESS_*): START syncs the bar (mobs get
-- no UPDATE event, see Init.lua), FREEZE snaps the fill in the freeze colour,
-- FINISH hides. Only tracked ids react — Cast.lua keeps the global mobCasts
-- snapshot anyway.
function OnNpMobCast( params )
	local rec = params and params.id and npRoster:Get( params.id )
	if rec then npCastSync( rec, (mobCasts and mobCasts[ rec.id ]) or params ) end
end

function OnNpMobCastFreeze( params )
	local rec = params and params.id and npRoster:Get( params.id )
	if not rec then return end
	local prev = rec.castEntry or (mobCasts and mobCasts[ rec.id ])
	if not prev then return end
	npCastSync( rec, { duration=prev.duration, progress=params.progress, name=prev.name, spellId=prev.spellId,
		isChannel=prev.isChannel, frozen=true, recordedMs=common.GetAbsTimeMs() } )
end

function OnNpMobCastFinish( params )
	local rec = params and params.id and npRoster:Get( params.id )
	if not rec then return end
	npCastNoteFinish( rec )
	npCastStop( rec )
end

function OnNpUnitDead( params )
	local id = params and params.unitId
	if id then
		returningCasters[ id ] = nil
		if mobCasts then mobCasts[ id ] = nil end
		npRoster:Remove( id )
	end
end

-- EVENT_CANNOT_ATTACH_WIDGET_3D is a global stream (every addon's failures
-- land here) — react only to ids we actually track.
function OnNpCannotAttach( params )
	npStat.cannotAll = npStat.cannotAll + 1
	local id = params and params.objectId
	if not id or not npRoster:Get( id ) then return end
	npStat.cannotOurs = npStat.cannotOurs + 1
	npRoster:Remove( id )
	npBlacklist[ id ] = true
end

-- Repaint one plate fill after the target (or the cursor) moved: with dim on,
-- brightness itself is a function of "am I the target".

-- Re-decides what KIND of plate a record should be and repaints it if that
-- changed. Taking or losing the target can flip a plate between "just an icon",
-- "just a name" and a full bar (npTargetOverride), and every cache that a mode
-- gates has to be dropped in the same breath or the new mode paints nothing:
-- hpStr / lastPct / hpKey / hpBucket for the bar, debuffSig for the row,
-- markSig for the icon.
npApplyModes = function( rec )
	-- The unit may already be gone: npOnTargetChanged runs on the OLD target
	-- before the reconcile that would drop it, and you stop targeting things
	-- mostly by killing them. Every getter behind paintStatic (IsPlayer,
	-- IsTagged, IsEnemy, IsFriend, GetName, GetLevel) throws C-side on an id
	-- the engine cannot find, and a C error cuts the rest of the handler.
	if not object.IsExist( rec.id ) then return false end
	rec.h.animate = true
	local wasName, wasMark = rec.nameOnly, rec.markOnly
	rec.markOnly = npIsMarkOnly( rec.id, rec.utype )
	rec.nameOnly = rec.markOnly or npIsNameOnly( rec.id, rec.utype )
	local changed = (rec.nameOnly ~= wasName) or (rec.markOnly ~= wasMark)
	if changed then
		if rec.h.w then NPView.clear( rec.h ) end
		rec.hpStr, rec.lastPct, rec.hpKey, rec.hpBucket = nil, -1, nil, nil
		rec.debuffSig = nil
		npOps.setMarkOnly( rec.h, rec.markOnly )
	end
	layoutPlate( rec, changed )
	rec.h.animate = nil
	if changed or rec.h.fontKey then
		npOps.paintStatic( rec.h, rec.id, npMarkFor( rec.id ),
			npThreatPaint( rec.threat ) )
		npOps.setNameOnly( rec.h, rec.nameOnly )
	end
	if changed then npPaintDebuffs( rec ) end
	-- The bar fills are set in ABSOLUTE PIXELS off the bar's width, so a plate
	-- that just changed size is carrying a fill measured against the old one:
	-- a full-health target came up visibly short, and switching away "fixed"
	-- it only because the plate shrank back to the width the fill still had.
	-- Repaint unconditionally — the mode may be unchanged while the geometry
	-- is not (target scale, boss scale), and this runs on at most two plates.
	rec.lastPct, rec.hpKey, rec.hpBucket, rec.hpStr = -1, nil, nil, nil
	npPaintHp( rec )
	-- Same arithmetic, same problem: a running cast was launched toward the
	-- old full width. Re-sync from Cast.lua's snapshot, which is what a fresh
	-- plate does anyway.
	npCastBoot( rec, rec.id == npCurrentTarget )
	npApplyFade( rec )
	NPRules.details( rec )
	return changed
end

function npOnTargetChanged()
	local old = npCurrentTarget
	npCurrentTarget = avatar.GetTarget()
	if not npActive() then return end
	-- Exactly two plates change here: the one losing the target and the one
	-- gaining it. Everything else keeps its layoutKey and skips.
	local oldRec = npRoster:Get( old )
	local needFull = false
	-- The old target may have held its plate only by being the target (a
	-- switched-off type, the combat-only exemption): it loses it at once, and
	-- the full pass below refills the slot it frees.
	if oldRec and old ~= npCurrentTarget and not npWanted( old ) then
		npRoster:Remove( old )
		oldRec = nil
		needFull = true
	end
	if oldRec then
		npApplyModes( oldRec )
		-- Guarded like the cursor handler: losing the target can only ever
		-- hand this plate the cursor rim, and a bar-less plate has no bar to
		-- put a rim around.
		if not oldRec.nameOnly or settings.npNameTarget then
			npOps.setMark( oldRec.h, npMarkFor( old ) )
		end
	end
	-- A target that already has a plate needs nothing beyond the two mode
	-- switches around this; the full reconcile (the whole zone list, a
	-- distance per unit) is for a target without one — honouring
	-- npTargetAlwaysShow, which may evict for it — and for a slot the old
	-- target just freed. Tab-targeting through a plated pack used to pay the
	-- whole reconcile on every press.
	if needFull or (npCurrentTarget ~= nil and not npRoster:Get( npCurrentTarget )) then
		npReconcile()
	end
	local rec = npRoster:Get( npCurrentTarget )
	if rec then
		npApplyModes( rec )
		if not rec.nameOnly or settings.npNameTarget then npOps.setMark( rec.h, "target" ) end
	end
	if settings.npDimWithTarget and settings.npDimOthers and (old == nil) ~= (npCurrentTarget == nil) then
		for _, other in npRoster:Pairs() do npApplyFade( other ) end
	end
end

-- Combat state is the one visibility rule that flips constantly, so it gets a
-- point update instead of waiting for the 1 Hz reconcile.
function OnNpCombatStatus( params )
	if not settings.npCombatOnly then return end
	local id = params and params.objectId
	if not id or not npActive() then return end
	if cappedTypes() then npReconcile(); return end
	local rec = npRoster:Get( id )
	if rec then
		if not npWanted( id ) then npRoster:Remove( id ) end
	elseif npRoster:Count() < npCap() and npWanted( id ) then
		local newRec = npRoster:Add( id )
		if newRec then npPaintHp( newRec ) end
	end
end

-- The stock overtip layer is what usually carries quest and portal marks, and
-- hiding it takes them away with it — this puts them back on our own plate.
function OnNpQuestMark( params )
	local id = params and params.objectId
	if not id then return end
	npMarkCache[ id ] = nil          -- the "does it carry a mark" answer changed
	local rec = npRoster:Get( id )
	if rec and npOps then
		local hadMark = rec.h.hasMark
		npPaintMark( rec )
		if rec.nameOnly and not rec.markOnly and hadMark ~= rec.h.hasMark then rescale( rec ) end
	end
end

-- Tag state flips mid-fight (another player pulls first), so the fill has to
-- follow. Only plated ids react; the event is per unit anyway.
function OnNpTagChanged( params )
	local id = params and params.unitId
	local rec = id and npRoster:Get( id )
	if rec and npOps then
		npOps.setFillColor( rec.h, npRecFill( rec ) )
	end
end

-- Level shows in the name and colours it by delta — both live in paintStatic.
function OnNpLevelChanged( params )
	local id = params and params.unitId
	local rec = id and npRoster:Get( id )
	if rec and npOps and object.IsExist( id ) then
		npOps.paintStatic( rec.h, id, npMarkFor( id ),
			npThreatPaint( rec.threat ) )
	end
end

-- EVENT_INGAME_UNDER_CURSOR_CHANGED carries the whole cursor story: a state
-- string plus the unit id when the cursor is over one. Anything that is not
-- "main_view_3d_unit" (interface, empty world) clears the hover, so a rim can
-- never be left burning on a unit the cursor has left.
function OnNpUnderCursor( params )
	local id = nil
	if params and params.state == "main_view_3d_unit" then id = params.unitId end
	if id == npHoverId then return end
	local old = npHoverId
	npHoverId = id
	if not npActive() then return end
	-- Both sides need the same guard. The plate the cursor LEFT is repainted
	-- with whatever mode it still qualifies for, and if it is the current
	-- target that mode is "target" — which on a bar-less plate used to light a
	-- white strip the moment the cursor moved away.
	local oldRec = old and npRoster:Get( old )
	if oldRec and (not oldRec.nameOnly or settings.npNameTarget) then
		npOps.setMark( oldRec.h, npMarkFor( old ) )
	end
	local rec = id and npRoster:Get( id )
	if rec and (not rec.nameOnly or settings.npNameTarget) then npOps.setMark( rec.h, npMarkFor( id ) ) end
	if settings.npHoverBright then
		if oldRec then npApplyFade( oldRec ) end
		if rec then npApplyFade( rec ) end
	end
end

function OnNpZoneChanged( _params )
	if mobCasts then for id in pairs( mobCasts ) do mobCasts[ id ] = nil end end
	-- Despawn events are lost across a zone transition; drop everything and
	-- let the next 1 Hz reconcile rebuild from the fresh unit list.
	npResetAll()
end

function OnNpInterfaceToggle( params )
	if not params then return end
	if params.toggleTarget ~= ENUM_InterfaceToggle_Target_All then return end
	npUiHidden = params.hide and true or false
	if not npOps then return end
	for _, rec in npRoster:Pairs() do
		npOps.setShown( rec.h, not npUiHidden )
	end
end

--------------------------------------------------------------- diagnostics

function diagNp3d( sub, val ) -- luacheck: ignore 561 (docs/lua-exceptions.md#9)
	local function say( msg )
		chatSay( "notice", "[np] " .. msg )
		common.LogInfo( "ModernUI", "[np] " .. msg )
	end
	-- /mui np3d overtip — probe the undocumented overtip setter on the
	-- current target: toggles NEVER<->previous, eyeball what disappears.
	if sub == "overtip" then
		local tid = avatar.IsExist() and avatar.GetTarget() or nil
		if not (tid and object.IsExist( tid )) then
			say( "overtip: select a target first" )
			return
		end
		if not npOvertipSetter() then
			say( "overtip: unit.SetOvertipCustomView ABSENT on this client" )
			return
		end
		local before = unit.GetOvertipCustomView( tid )
		local wanted = before == ENUM_MobWorld_OvertipCustomView_NEVER
			and ENUM_MobWorld_OvertipCustomView_DEFAULT
			or ENUM_MobWorld_OvertipCustomView_NEVER
		-- см. docs/lua-exceptions.md#3
		---@diagnostic disable-next-line: undefined-field
		unit.SetOvertipCustomView( tid, wanted ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
		say( "overtip: setter OK, view " .. tostring( before ) .. " -> "
			.. tostring( unit.GetOvertipCustomView( tid ) )
			.. " - did the stock plate over the target change?" )
		return
	end
	-- /mui np3d size <px> — probe Control3DSafe:SetWidget3DSize on the plate
	-- over the current target. The scene size (metres, fixed at AddWidget3D)
	-- and the 2D placement (px) are DIFFERENT things: move only the 2D one and
	-- the plate keeps its world width while the content shrinks, so the probe
	-- moves both. Verdict is in and the code now rests on it: per-type geometry
	-- rides SetWidget3DSize instead of a destroy/rebuild. Kept as a probe
	-- because it is the one place that moves a single plate by hand.
	if sub == "size" then
		local rec = npCurrentTarget and npRoster:Get( npCurrentTarget )
		if not rec then
			say( "size: no plate over the current target" )
			return
		end
		local ctl = rec.h.scene
		if not (ctl and ctl:IsValid() and ctl.SetWidget3DSize) then
			say( "size: SetWidget3DSize ABSENT on this client" )
			return
		end
		local px = tonumber( val )
		if not px or px < 40 or px > 400 then
			say( "size: usage /mui np3d size <40..400>" )
			return
		end
		local p = rec.h.w:GetPlacementPlain()
		local was = (type( p ) == "table") and p.sizeX or -1
		if type( p ) == "table" then
			p.sizeX = px
			rec.h.w:SetPlacementPlain( p )
		end
		ctl:SetWidget3DSize( rec.h.w, { sizeX = px / NP_3D_PX_PER_M, sizeY = 0 } )
		say( "size: 2d " .. tostring( was ) .. " -> " .. tostring( px )
			.. " scene " .. tostring( px / NP_3D_PX_PER_M ) .. "m"
			.. " - is the plate WIDER and still proportional?" )
		return
	end
	-- /mui np3d scale <k> — the size probe's follow-up: move the SCENE size
	-- only and leave the 2D placement alone. Verdict wanted: does the engine
	-- ZOOM the projected plate (text included) or merely STRETCH it along X?
	-- An honest zoom is the only way plate text can ever grow with the plate:
	-- those texts are clones and never enter FONT_TARGETS.
	if sub == "scale" then
		local rec = npCurrentTarget and npRoster:Get( npCurrentTarget )
		if not rec then
			say( "scale: no plate over the current target" )
			return
		end
		local ctl = rec.h.scene
		if not (ctl and ctl:IsValid() and ctl.SetWidget3DSize) then
			say( "scale: SetWidget3DSize ABSENT on this client" )
			return
		end
		local k = tonumber( val )
		if not k or k < 0.5 or k > 3 then
			say( "scale: usage /mui np3d scale <0.5..3>" )
			return
		end
		local p = rec.h.w:GetPlacementPlain()
		local w2d = (type( p ) == "table") and p.sizeX or rec.h.wantSceneW
		ctl:SetWidget3DSize( rec.h.w,
			{ sizeX = w2d * k / NP_3D_PX_PER_M, sizeY = 0 } )
		say( "scale: 2d untouched at " .. tostring( w2d ) .. "px, scene "
			.. tostring( w2d * k / NP_3D_PX_PER_M ) .. "m"
			.. " - ZOOMED (text bigger too) or only STRETCHED sideways?" )
		return
	end
	-- /mui np3d interact — what object.GetInteractorInfo carries beyond the
	-- flags we already read. info.extended is documented as a bool table keyed
	-- by the INTERACTION_* enum VALUES, and those names are undeclared globals
	-- in an addon state: reading one would cut the chunk. So walk it with
	-- pairs and print RAW keys — the numbers name themselves once the probe
	-- runs over a zone teleporter, a badge vendor and a soul master.
	if sub == "interact" then
		local tid = avatar.IsExist() and avatar.GetTarget() or nil
		if not (tid and object.IsExist( tid )) then
			say( "interact: select a target first" )
			return
		end
		local info = type( object.GetInteractorInfo ) == "function"
			and object.GetInteractorInfo( tid ) or nil
		if type( info ) ~= "table" then
			say( "interact: no interactor info for this target" )
			return
		end
		say( "interact: hasInteraction=" .. tostring( info.hasInteraction )
			.. " questGiver=" .. tostring( info.isQuestGiver )
			.. " vendor=" .. tostring( info.isVendor )
			.. " teleport=" .. tostring( info.isTeleportMaster )
			.. " trainer=" .. tostring( info.isTrainer ) )
		local ext = info.extended
		if type( ext ) ~= "table" then
			say( "interact: extended ABSENT (" .. type( ext ) .. ")" )
			return
		end
		local n = 0
		for k, v in pairs( ext ) do
			n = n + 1
			say( "interact: ext[" .. tostring( k ) .. "] = " .. tostring( v ) )
		end
		say( "interact: " .. n .. " extended entries" )
		return
	end
	-- /mui np3d threat — cost and coverage of the ersatz threat source BEFORE
	-- anything paints on it. GetPrimaryTarget answering for arbitrary units is
	-- a verdict from the v2 round; how many of OUR plates it answers for is
	-- the open number, and it decides whether the feature is worth its tick.
	if sub == "threat" then
		if type( unit.GetPrimaryTarget ) ~= "function" then
			say( "threat: unit.GetPrimaryTarget ABSENT on this client" )
			return
		end
		local myId = avatar.IsExist() and avatar.GetId() or nil
		local n = { plates = 0, asked = 0, none = 0, me = 0, other = 0 }
		for id in npRoster:Pairs() do
			n.plates = n.plates + 1
			-- Players stay out: threat is meaningless for them, and unit.*
			-- getters have bitten us on players before (HasBossPlate).
			if not object.IsPlayer( id ) then
				n.asked = n.asked + 1
				local t = unit.GetPrimaryTarget( id )
				if not t then n.none = n.none + 1
				elseif t == myId then n.me = n.me + 1
				else n.other = n.other + 1 end
			end
		end
		say( "threat: plates=" .. n.plates .. " asked=" .. n.asked
			.. " nil=" .. n.none .. " me=" .. n.me .. " other=" .. n.other )
		return
	end
	-- /mui np3d tex [group] — named texture groups. common.Get*RelatedTextureGroup
	-- resolves a group by system name and RelatedTexturesLua:GetList() enumerates
	-- every texture in it: the only mechanism left that could hand us the stock
	-- quest and service icons BY NAME. optional=true keeps a miss from counting
	-- as an addon error, so sweeping candidate names is free.
	if sub == "tex" then
		-- The candidate names are no longer guesses: "QuestIcons" is the
		-- listName the client itself passes around (avatar.
		-- GetInteractorQuestIconLayers), and the service names are the folders
		-- the stock overtip draws its marks from.
		local names = (val ~= nil and val ~= "") and { val } or {
			"QuestIcons", "QuestIconsLarge", "QuestIconsMedium", "QuestIconsSmall",
			"OvertipMarks", "DetectorIcons", "Common",
		}
		local found = 0
		for _, g in ipairs( names ) do
			local st = common.GetStateRelatedTextureGroup
				and common.GetStateRelatedTextureGroup( g, true ) or nil
			local ad = common.GetAddonRelatedTextureGroup
				and common.GetAddonRelatedTextureGroup( g, true ) or nil
			local grp = st or ad
			if grp and grp.GetList then
				found = found + 1
				local list = grp:GetList()
				local n = (type( list ) == "table") and #list or 0
				say( "tex group " .. g .. " (" .. (st and "state" or "addon")
					.. ") entries=" .. n )
				for i = 1, math.min( n, 15 ) do
					say( "  tex " .. i .. " " .. tostring( list[ i ] ) )
				end
			end
		end
		say( "tex: " .. found .. " group(s) resolved of " .. #names )
		-- What the mark pipeline itself gets: the resolver runs its own sweep
		-- (group objects first, then the per-texture getters) and remembers the
		-- door that opened. These three names must all resolve for the stock
		-- marks to appear over heads.
		for _, t in ipairs( { { "quest", "QuestHighSoloCommon" },
				{ "quest", "QuestDone" }, { "service", "MarkTrader" } } ) do
			local got = npStockTexture( t[ 1 ], t[ 2 ] )
			say( "tex resolve " .. t[ 1 ] .. "/" .. t[ 2 ] .. " = "
				.. tostring( got ~= nil ) .. " via " .. npTexHow( t[ 1 ] ) )
		end
		-- Which accessors this client publishes at all.
		local api = ""
		for _, fn in ipairs( { "GetStateRelatedTextureGroup",
				"GetAddonRelatedTextureGroup", "GetStateRelatedGroupTexture",
				"GetAddonRelatedGroupTexture", "GetStateRelatedTexture",
				"GetAddonRelatedTexture" } ) do
			api = api .. " " .. fn .. "=" .. tostring( type( common[ fn ] ) == "function" )
		end
		say( "tex api" .. api )
		-- The undocumented per-texture getters, which the mark pipeline itself
		-- will not touch until they are proven: no optional flag, no doc page,
		-- and a C-side raise would abort the chunk. Here that costs one slash
		-- command. Each attempt announces itself FIRST, so a line with no
		-- verdict after it is the verdict: that call is the one that bites.
		for _, fn in ipairs( { "GetStateRelatedGroupTexture",
				"GetAddonRelatedGroupTexture" } ) do
			local f = common[ fn ]
			if type( f ) == "function" then
				for _, g in ipairs( { "QuestIcons", "OvertipMarks" } ) do
					local probe = (g == "QuestIcons") and "QuestHighSoloCommon"
						or "MarkTrader"
					say( "tex direct try " .. fn .. " " .. g .. "/" .. probe )
					say( "tex direct " .. fn .. " " .. g .. " = "
						.. tostring( f( g, probe ) ~= nil ) )
				end
			end
		end
		-- см. docs/lua-exceptions.md#3
		---@diagnostic disable-next-line: undefined-field
		local plain = common.GetStateRelatedTexture -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
		if type( plain ) == "function" then
			say( "tex direct try GetStateRelatedTexture QuestHighSoloCommon" )
			say( "tex direct GetStateRelatedTexture = "
				.. tostring( plain( "QuestHighSoloCommon" ) ~= nil ) )
		end
		return
	end
	-- /mui np3d quest — the quest flavours behind the mark on the current
	-- target: what the client knows about each quest it is offering or taking.
	if sub == "quest" then
		local tid = avatar.IsExist() and avatar.GetTarget() or nil
		if not (tid and object.IsExist( tid )) then
			say( "quest: select a target first" )
			return
		end
		-- What the mark pipeline decided, and whether the client handed the art
		-- over. layersApi=true means the client's own resolver lives in this
		-- addon state, and then its answer is the one we draw.
		local iinfo = type( object.GetInteractorInfo ) == "function"
			and object.GetInteractorInfo( tid ) or nil
		-- см. docs/lua-exceptions.md#3
		---@diagnostic disable-next-line: undefined-field
		local layersApi = type( avatar.GetInteractorQuestIconLayers ) == "function" -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
		say( "quest: giver=" .. tostring( type( iinfo ) == "table" and iinfo.isQuestGiver )
			.. " secretFinisher=" .. tostring( type( iinfo ) == "table" and iinfo.isSecretFinisher )
			.. " layersApi=" .. tostring( layersApi ) )
		if layersApi then
			-- см. docs/lua-exceptions.md#3
			---@diagnostic disable-next-line: undefined-field
			local layers = avatar.GetInteractorQuestIconLayers( tid ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
			if type( layers ) == "table" then
				say( "quest layers list=" .. tostring( layers.listName )
					.. " icon=" .. tostring( layers.iconName )
					.. " front=" .. tostring( layers.iconFrontName )
					.. " outline=" .. tostring( layers.outlineName ) )
			end
		end
		-- Gated exactly like the production path: off a giver the client's
		-- resolver answers its catch-all scroll, which we must never draw.
		local name = (type( iinfo ) == "table"
			and (iinfo.isQuestGiver or iinfo.isSecretFinisher))
			and npQuestIconFor( tid ) or nil
		say( "quest icon=" .. tostring( name ) .. " texture="
			.. tostring( name and npStockTexture( "quest", name ) ~= nil )
			.. " via " .. npTexHow( "quest" ) )
		local q = type( object.GetInteractorQuests ) == "function"
			and object.GetInteractorQuests( tid ) or nil
		if type( q ) ~= "table" then
			say( "quest: no interactor quests" )
			return
		end
		for _, bucket in ipairs( { "readyToGive", "readyToAccept",
				"soonToGive", "soonToAccept" } ) do
			local b = q[ bucket ]
			if type( b ) == "table" then
				for i = 0, 9 do
					local qid = b[ i ]
					if not qid then break end
					local info = type( avatar.GetQuestInfo ) == "function"
						and avatar.GetQuestInfo( qid ) or nil
					if type( info ) == "table" then
						say( bucket .. "[" .. i .. "] type=" .. tostring( info.type )
							.. " repeat=" .. tostring( info.isRepeatable )
							.. " secret=" .. tostring( info.isSecret )
							.. " seq=" .. tostring( info.isInSecretSequence )
							.. " low=" .. tostring( info.isLowPriority )
							.. " pvp=" .. tostring( info.isPvP )
							.. " inst=" .. tostring( info.isForInstance )
							.. " auto=" .. tostring( info.isAutomatic ) )
					else
						say( bucket .. "[" .. i .. "] no quest info" )
					end
				end
			end
		end
		return
	end
	-- /mui np3d markers — the interface-map marker types of the current zone:
	-- system name plus whether the engine hands out an icon texture for it.
	-- This is the one route left to REAL stock art for the portal mark; the
	-- quest marks have no texture source in the addon API at all (GetQuestInfo
	-- carries no icon, and GetOvertipTexture came back nil in game).
	if sub == "markers" then
		if type( cartographer ) ~= "table" then
			say( "markers: no cartographer lib" )
			return
		end
		local zone = cartographer.GetCurrentZoneInfo()
		if not (zone and zone.zonesMapId) then
			say( "markers: no zonesMapId for this zone" )
			return
		end
		local list = cartographer.GetMapMarkers( zone.zonesMapId )
		if type( list ) ~= "table" then
			say( "markers: GetMapMarkers gave nothing" )
			return
		end
		local n = 0
		for _, mid in pairs( list ) do
			local info = cartographer.GetMarkerInfo( mid )
			local objs = cartographer.GetMapMarkerObjects( zone.zonesMapId, mid )
			local cnt = 0
			if type( objs ) == "table" then
				for i = 0, 199 do
					if not objs[ i ] then break end
					cnt = cnt + 1
				end
			end
			if info then
				n = n + 1
				say( "marker " .. n .. " sys=" .. tostring( info.sysName )
					.. " image=" .. tostring( info.image ~= nil )
					.. " prio=" .. tostring( info.priority )
					.. " objects=" .. cnt )
			end
		end
		say( "markers: " .. n .. " type(s) in this zone" )
		return
	end
	-- /mui np3d unit — everything the v2 milestone wants to read off a unit,
	-- on the current target, in one line-set. GetQuality is the interesting
	-- one: UnitGetQuality.md promises UNIT_QUALITY_COMMON for players, unlike
	-- HasBossPlate which throws a C-side "not a Mob?" and kills the chunk.
	if sub == "unit" then
		local tid = avatar.IsExist() and avatar.GetTarget() or nil
		if not (tid and object.IsExist( tid ) and object.IsUnit( tid )) then
			say( "unit: select a target first" )
			return
		end
		local isPlayer = object.IsPlayer( tid )
		say( "unit: id=" .. tostring( tid ) .. " player=" .. tostring( isPlayer )
			.. " enemy=" .. tostring( object.IsEnemy( tid ) )
			.. " friend=" .. tostring( object.IsFriend( tid ) )
			.. " type=" .. tostring( npUnitType( tid ) ) )
		say( "quality=" .. tostring( unit.GetQuality and unit.GetQuality( tid ) )
			.. " level=" .. tostring( unit.GetLevel and unit.GetLevel( tid ) )
			.. " mylevel=" .. tostring( unit.GetLevel
				and unit.GetLevel( avatar.GetId() ) ) )
		-- Tag APIs read as mob-only by their wording ("moб потэган игроком"),
		-- so they stay behind the player gate even in a probe.
		if not isPlayer then
			say( "tagged=" .. tostring( unit.IsTagged and unit.IsTagged( tid ) )
				.. " byMe=" .. tostring( unit.IsTaggedByMainPlayer
					and unit.IsTaggedByMainPlayer( tid ) ) )
		end
		-- IsPet also covers assistants. GetFollowerMaster works for them and
		-- returns nil quietly for units without a master.
		say( "incombat=" .. tostring( object.IsInCombat( tid ) )
			.. " pet=" .. tostring( object.IsPet( tid ) )
			.. " master=" .. tostring( unit.GetFollowerMaster
				and unit.GetFollowerMaster( tid ) ) )
		-- Ersatz threat: unlike unit.GetTarget (documented as avatar-or-my-target
		-- only), GetPrimaryTarget carries no such caveat. If it answers for an
		-- arbitrary mob, "aggro on me" becomes a 15-line feature.
		local pt = unit.GetPrimaryTarget and unit.GetPrimaryTarget( tid )
		say( "primaryTarget=" .. tostring( pt ) .. " isMe="
			.. tostring( pt ~= nil and pt == avatar.GetId() ) )
		-- Marker sources: which of the two the client offers for THIS unit
		-- decides whether our plate can reproduce the stock quest / portal icon
		-- exactly, or has to fall back to a glyph.
		-- Marker sources, in the order npMarkOf consults them. The quest buckets
		-- are what the corpus calls the way to COMPUTE a quest mark, and the
		-- interactor flags carry the services (teleport master = the portal).
		local q = type( object.GetInteractorQuests ) == "function"
			and object.GetInteractorQuests( tid ) or nil
		local function bucket( name )
			local b = type( q ) == "table" and q[ name ] or nil
			return (type( b ) == "table" and b[ 0 ] ~= nil) and "yes" or "no"
		end
		local info = type( object.GetInteractorInfo ) == "function"
			and object.GetInteractorInfo( tid ) or nil
		say( "overtipTex=" .. tostring( type( unit.GetOvertipTexture ) == "function"
				and unit.GetOvertipTexture( tid ) or nil )
			.. " hasQuest=" .. tostring( object.HasQuest( tid ) )
			.. " give=" .. bucket( "readyToGive" )
			.. " accept=" .. bucket( "readyToAccept" )
			.. " soonGive=" .. bucket( "soonToGive" )
			.. " soonAccept=" .. bucket( "soonToAccept" ) )
		local zt = npZoneMarkTextures()
		say( "zoneMarkTex: mail=" .. tostring( zt.mail ~= nil )
			.. " teleport=" .. tostring( zt.teleport ~= nil )
			.. " vendor=" .. tostring( zt.vendor ~= nil )
			.. " trainer=" .. tostring( zt.trainer ~= nil ) )
		say( "interactor: teleport=" .. tostring( info and info.isTeleportMaster )
			.. " vendor=" .. tostring( info and info.isVendor )
			.. " trainer=" .. tostring( info and info.isTrainer )
			.. " questGiver=" .. tostring( info and info.isQuestGiver )
			.. " mail=" .. tostring( info and info.isMailBox )
			.. " auction=" .. tostring( info and info.isAuction )
			.. " storage=" .. tostring( info and info.isDepositeBoxAccessor ) )
		return
	end
	local bl = 0
	for _ in pairs( npBlacklist ) do bl = bl + 1 end
	say( "enabled=" .. tostring( settings and settings.nameplatesEnabled )
		.. " ops=" .. tostring( npOps ~= false and npOps ~= nil )
		.. " ready=" .. tostring( npOps and npOps.ready() or false )
		.. " avatar=" .. tostring( avatar.IsExist() )
		.. " active=" .. tostring( npActive() )
		.. " overtipApi=" .. tostring( npOvertipSetter() )
		.. " ctxOvertipLoaded=" .. tostring( (common.GetAddonMainForm
			and common.GetAddonMainForm( "ContextOvertip" ) ~= nil) or false ) )
	say( "plates=" .. npRoster:Count() .. " free=" .. #npFree
		.. " allocated=" .. npAllocated .. " blacklist=" .. bl
		.. " reused=" .. npStat.reused
		.. " target=" .. tostring( npCurrentTarget ) )
	say( "ticks=" .. npStat.ticks .. " recons=" .. npStat.recons
		.. " lastCands=" .. npStat.cands .. " attaches=" .. npStat.attaches
		.. " factoryNil=" .. npStat.factoryNil
		.. " cannot=" .. npStat.cannotOurs .. "/" .. npStat.cannotAll )
	say( "cast selection grace=" .. npStat.castGrace .. " return checks=" .. npStat.castRechecks
		.. " resumed=" .. npStat.castResumed )
	say( "scene failures add/remove=" .. npStat.sceneAddFailed .. "/" .. npStat.sceneRemoveFailed )
	local delta = ""
	for _, b in ipairs( { "late", "250", "500", "1k", "1k+" } ) do
		delta = delta .. " " .. b .. "=" .. ( npStat.castDelta[ b ] or 0 )
	end
	say( "resizes=" .. npStat.resizes .. " fades=" .. npStat.fades
		.. " cutaways=" .. npStat.cutaways
		.. " | castEarly=" .. npStat.castEarly
		.. " castOnTime=" .. npStat.castOnTime .. " delta" .. delta )
	local trec = npCurrentTarget and npRoster:Get( npCurrentTarget )
	if trec then
		local tp = trec.h.w.GetPlacementPlain and trec.h.w:GetPlacementPlain()
		say( "target plate: widget=" .. trec.h.w:GetName()
			.. " 2dW=" .. tostring( type( tp ) == "table" and tp.sizeX )
			.. " sceneW=" .. tostring( trec.h.sceneW )
			.. " nameOnly=" .. tostring( trec.nameOnly and true or false )
			.. " markOnly=" .. tostring( trec.markOnly and true or false ) )
	end
	if not avatar.IsExist() then return end
	-- Live filter breakdown over the current unit list: how many ids fall at
	-- each npWanted step. Slash context — engine calls + logging are legal.
	local list = avatar.GetUnitList()
	if type( list ) ~= "table" then say( "GetUnitList: not a table" ); return end
	local myId = avatar.GetId()
	local n = { total = #list, black = 0, gone = 0, self = 0, dead = 0,
		sel = 0, far = 0, rel = 0, want = 0, nocombat = 0, pet = 0 }
	local byType = {}
	for i = 1, #list do
		local id = list[ i ]
		if npBlacklist[ id ] then n.black = n.black + 1
		elseif not object.IsExist( id ) then n.gone = n.gone + 1
		elseif id == myId then n.self = n.self + 1
		elseif object.IsDead( id ) then n.dead = n.dead + 1
		elseif not unit.CanSelectTarget( id ) then n.sel = n.sel + 1
		else
			local dist = object.GetDistance( id, false, true )
			if dist and dist > settings.npMaxDistance then n.far = n.far + 1
			else
				local utype = npUnitType( id )
				if not npT( utype, "Enabled" ) then n.rel = n.rel + 1
				elseif settings.npCombatOnly and id ~= npCurrentTarget
						and not object.IsInCombat( id ) then
					n.nocombat = n.nocombat + 1
				elseif (settings.npHideFriendlyPets or settings.npHideEnemyPets)
						and npIsMinion( id ) then
					n.pet = n.pet + 1
				else
					n.want = n.want + 1
					byType[ utype ] = (byType[ utype ] or 0) + 1
				end
			end
		end
	end
	say( "units=" .. n.total .. " want=" .. n.want .. " | black=" .. n.black
		.. " gone=" .. n.gone .. " self=" .. n.self .. " dead=" .. n.dead
		.. " nosel=" .. n.sel .. " far=" .. n.far .. " filtered=" .. n.rel
		.. " nocombat=" .. n.nocombat .. " pet=" .. n.pet )
	local types = ""
	for _, t in ipairs( NP_TYPES ) do
		types = types .. " " .. t .. "=" .. ( byType[ t ] or 0 )
	end
	say( "types" .. types )
	-- Debuff-pipeline probe over the current target: counts per filter step.
	local tid = avatar.GetTarget()
	if not (tid and object.IsExist( tid ) and object.HasBuffManager( tid )) then return end
	local buffs = object.GetBuffsInfo( tid, true, true )
	local b = { total = 0, tex = 0, neg = 0, mine = 0 }
	if type( buffs ) == "table" then
		for buffId, info in pairs( buffs ) do
			b.total = b.total + 1
			if info and info.texture then b.tex = b.tex + 1 end
			if info and info.isPositive == false then
				b.neg = b.neg + 1
				local caster = buffCasterId( info, buffId )
				if caster == myId then b.mine = b.mine + 1 end
			end
		end
	end
	say( "target buffs=" .. b.total .. " withTex=" .. b.tex
		.. " negative=" .. b.neg .. " mine=" .. b.mine )
end
