-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

function NP.NpActive()
	return Config.profile and Config.profile.nameplatesEnabled
		and NP.ops and NP.ops.ready() and avatar.IsExist() and true or false
end

-- Friendly units carry a name-only plate (no HP/cast/debuffs) — the classic
-- nameplate convention; hostile and neutral keep the full plate.
-- The unit you are aiming at is the one you actually need to read. Its type may
-- be set to name-only, or switched off entirely (a merchant, a mail box), and
-- until now that meant targeting it got you a name and nothing else — or just
-- an icon — where every other nameplate addon shows a health bar. This lifts
-- both, for the current target only, so the plate you are looking at is a real
-- plate. One extra plate at most: you can only target one thing.
function NP.NpTargetOverride( id )
	return Config.profile.npTargetFullPlate and id ~= nil and id == NP.npCurrentTarget
end

-- markOnly means "the profile is off, we are here only for the icon".
function NP.NpIsMarkOnly( id, utype )
	if NP.NpTargetOverride( id ) or (Config.profile.npPersonal and id == (E.UnitEvents.roleUnit.player or NP.rules.player)) then return false end
	return not (NP.NpT( utype, "Enabled" ) and true or false)
end

-- nil = not sampled, false = unavailable, number = metres.
NP.distances = {}
function NP.NpIsNameOnly( id, utype )
	if NP.NpTargetOverride( id ) or (Config.profile.npPersonal and id == (E.UnitEvents.roleUnit.player or NP.rules.player)) then return false end
	return NP.rules.nameOnly( id, utype or NP.NpUnitType( id ), NP.distances[ id ] or nil )
end

-- Unit classification for the per-type profiles. Allods has no numeric
-- reaction like WoW: three relation states (enemy / friend / neither) cross
-- the player flag. A neutral PLAYER (other faction, no war flag up) reads as
-- friendly here on purpose. The personal plate shares friendly player geometry.
function NP.NpUnitType( id )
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
function NP.NpT( utype, key )
	local prefix = NP.prefixByType[ utype ]
	if prefix then return Config.profile[ prefix .. key ] end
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
function NP.NpDebuffIcon()
	return Config.profile and Config.profile.npDebuffSize or NP.NP_DEBUFF_ICON
end
function NP.NpDebuffRowH() return NP.NpDebuffIcon() + 2 end

function NP.NpBoxHeight( barH, nameOnly, markOnly, h )
	if markOnly then return NP.NP_MARK_BIG_W end
	local base = NP.TopSpace() + NP.NameHeight( h ) + (h and h.detailText and NP.rules.detailHeight or 0)
		+ NP.MarkerHeight( h, nameOnly, markOnly )
	if nameOnly then return base + (Config.profile.npAuraNames and NP.NpAuraHeight() or 0) end
	return base + NP.NpAuraHeight() + (barH or NP.NP_BASE_BARH) + Config.profile.npCastGap + NP.CastHeight()
end

-- Is this unit worth a bigger plate? Boss and raid boss only: elite is common
-- enough that scaling it would just make a pull look noisy. Guarded exactly
-- like npPriority — GetQuality answers COMMON for players, but the player gate
-- stays as defence in depth (HasBossPlate once killed a chunk from here).
function NP.NpIsBig( id )
	if object.IsPlayer( id ) or not NP.NpQualityApi() then return false end
	local q = unit.GetQuality( id )
	return q == UNIT_QUALITY_BOSS or q == UNIT_QUALITY_RAID_BOSS
end

-- The one place plate geometry is decided. Global so the harness can drive the
-- truth table with no widgets in sight, the same reason npSelect and npUnitType
-- are global. The two scales MULTIPLY: a boss you are targeting is both, and
-- that is exactly the plate that should be largest on screen.
function NP.NpGeomFor( utype, isTarget, big, scale )
	local w  = NP.NpT( utype, "Width" )     or NP.NP_BASE_W
	local bh = NP.NpT( utype, "BarHeight" ) or NP.NP_BASE_BARH
	local k = scale or 1
	if isTarget then k = k * (Config.profile.npTargetScale or 1) end
	if big      then k = k * (Config.profile.npBossScale   or 1) end
	w  = math.floor( w  * k + 0.5 )
	bh = math.floor( bh * k + 0.5 )
	if w  < NP.NP_W_MIN    then w  = NP.NP_W_MIN
	elseif w  > NP.NP_W_MAX    then w  = NP.NP_W_MAX end
	if bh < NP.NP_BARH_MIN then bh = NP.NP_BARH_MIN
	elseif bh > NP.NP_BARH_MAX then bh = NP.NP_BARH_MAX end
	return w, bh
end

-- Geometry for a plate that already has a record: one call site instead of the
-- same three arguments spelled out at each of them.
local function npGeomOf( rec )
	local scale = rec.baseScale or 1
	if rec.castOn then scale = scale * Config.profile.npCastScale end
	if rec.threat == "bad" then scale = scale * Config.profile.npThreatScale end
	return NP.NpGeomFor( rec.utype, rec.id == NP.npCurrentTarget, rec.big, scale )
end

-- How bright this plate should be. The target is always full: dimming it would
-- undo the one thing the dim exists for. Unlike the old colour dim this covers
-- the NAME too, so name-only and marker-only plates finally dim as well —
-- which is the point, they were the loudest thing left in a crowd.
function NP.NpFadeFor( rec )
	if rec.id == NP.npCurrentTarget or (Config.profile.npHoverBright and rec.id == NP.npHoverId) then return 1 end
	local alpha = Config.profile.npDimOthers and (not Config.profile.npDimWithTarget or NP.npCurrentTarget) and Config.profile.npDimAlpha or 1
	if Config.profile.npFadeDistance and rec.dist then
		local range = NP.NpT( rec.utype, "Range" ) or 0
		local limit = range > 0 and range or Config.profile.npMaxDistance
		alpha = alpha * math.max( 0.25, math.min( 1, 2 - 1.75*rec.dist/limit ) )
	end
	return rec.overlap and alpha*0.25 or alpha
end

function NP.NpApplyFade( rec )
	NP.ops.setFade( rec.h, NP.NpFadeFor( rec ) )
end

-- The live plate budget. Global so the harness can exercise the clamp: the
-- setting is user-editable and travels in shared profiles, and the pool can
-- never hand out more than NP_HARD_CAP widgets — reading it raw would let a
-- foreign profile ask for plates the factory answers nil for, which shows up
-- only as a rising npStat.factoryNil.
function NP.NpCap()
	local n = Config.profile.npMaxCount or NP.NP_HARD_CAP
	if n > NP.NP_HARD_CAP then return NP.NP_HARD_CAP end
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
function NP.NpOvertipSetter()
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	return type( unit.SetOvertipCustomView ) == "function" -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
end

function NP.NpOvertipSuppress( rec )
	if not Config.profile.npHideStockOvertips or not NP.NpOvertipSetter() then return end
	if not object.IsExist( rec.id ) then return end
	rec.overtipPrev = unit.GetOvertipCustomView( rec.id )
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	unit.SetOvertipCustomView( rec.id, ENUM_MobWorld_OvertipCustomView_NEVER ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
end

function NP.NpOvertipRestore( rec )
	if rec.overtipPrev == nil then return end
	if NP.NpOvertipSetter() and object.IsExist( rec.id ) then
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
function NP.NpOvertipLayerSet( shown )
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
NP.npStockSynced = false
function NP.NpStockLegacyRestore()
	local prev = Config.profile and Config.profile.npStockBarsPrev
	if type( prev ) ~= "table" or next( prev ) == nil then return end
	for sys in pairs( prev ) do prev[ sys ] = nil end
	if Config.SaveSettings then Config.SaveSettings() end
end



-- Resolve content before computing the box, including on a pooled widget.
function NP.LayoutPlate( rec, refreshMark )
	if refreshMark then
		rec.markSig = nil
		NP.PaintMark( rec )
	end
	NP.rules.updateDetail( rec )
	rec.h.unitType = rec.utype
	NP.ops.setLayout( rec.h, NP.NpHpTextOn( rec.utype ), rec.markOnly, rec.nameOnly, npGeomOf( rec ) )
end

function NP.Rescale( rec )
	if not object.IsExist( rec.id ) then return end
	rec.h.unitType = rec.utype
	NP.ops.setLayout( rec.h, NP.NpHpTextOn( rec.utype ), rec.markOnly, rec.nameOnly, npGeomOf( rec ) )
	rec.lastPct, rec.healthValid, rec.hpBucket, rec.hpStr = -1, nil, nil, nil
	NP.PaintHealth( rec, true )
	rec.debuffSig = nil
	NP.NpPaintDebuffs( rec )
	if rec.h.w then
		NP.ops.paintStatic( rec.h, rec.id, NP.NpMarkFor( rec.id ), NP.NpThreatPaint( rec.threat ) )
		NP.ops.setFillColor( rec.h, NP.NpRecFill( rec ) )
		NP.rules.details( rec )
	end
end
