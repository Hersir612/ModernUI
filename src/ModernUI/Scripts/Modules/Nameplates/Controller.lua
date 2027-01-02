-- SPDX-License-Identifier: GPL-3.0-or-later

local Cast = E.Cast
local Config = E.Config
local NP = E.Nameplates

local npApplyModes
-- Projected coordinates are a snapshot. Dim lower-priority neighbours
-- without moving attachments, hiding targets or allocating extra widgets.
local function dimOverlap( ids )
	local boxes = {}
	local width, height = E.Widgets.AceScreenSize()
	for _, id in ipairs( ids ) do
		local rec = NP.npRoster:Get( id )
		if rec then
			rec.overlap = nil
			local p = object.GetInstantProjectedInfo( id, ATTACHED_OBJECT_POS_UP )
			if p and p.canProject ~= false and p.posX and p.posY and math.abs(p.posX)<1 and math.abs(p.posY)<1 then
				local x, y = p.posX*width/2, p.posY*height/2
				local half = (rec.h.fullW or NP.NP_BASE_W)/2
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

-- A capped roster may attach a returning caster one or two frames after
-- its spawn. Keep eligibility only until the first ranking of that spawn.
local timelyReturns

function NP.TakeCastReturn( id )
	local deadline = NP.returningCasters[ id ]
	NP.returningCasters[ id ] = nil
	if timelyReturns and timelyReturns[ id ] then
		timelyReturns[ id ] = nil
		return true
	end
	return deadline and common.GetAbsTimeMs() <= deadline
end

local function expireReturningCasters( active )
	if not active and not next( NP.returningCasters ) then return end
	local now = common.GetAbsTimeMs()
	for id, deadline in pairs( NP.returningCasters ) do
		if now > deadline then NP.returningCasters[ id ] = nil end
	end
	return now
end

local function reconcileDisabled( applying )
	timelyReturns = nil
	if not NP.npRoster:IsEmpty() then NP.npRoster:RemoveAll() end
	-- Even without an initial spawn event, the target resolver knows who
	-- is present. Use it at the periodic sync without scanning the world.
	-- Applying settings alone says nothing about a new unit's arrival.
	local target = E.UnitEvents.roleUnit.target
	if not applying and target then NP.seenUnits[ target ] = true end
end

-- Type quotas require ranking the whole list. Keep one request per burst,
-- not a snapshot of ids: a unit may leave or be replaced before the flush.
-- A synchronous pass (target, settings, periodic sweep) supersedes it.
local pendingReconcile
local function requestReconcile()
	if pendingReconcile then return end
	local profile = Config.profile
	local function flush()
		if pendingReconcile ~= flush then return end
		pendingReconcile = nil
		if Config.profile == profile then NP.NpReconcile() end
	end
	pendingReconcile = flush
	NP:Delay( 1, flush )
end

function NP.NpReconcile( applying )
	pendingReconcile = nil
	local active = NP.NpActive()
	local now = expireReturningCasters( active )
	if not active then return reconcileDisabled( applying ) end
	NP.npStat.recons = NP.npStat.recons + 1
	NP.rules.refresh()
	local cands = NP.NpCollectCandidates()
	NP.npStat.cands = #cands
	local b = E.Diagnostics.muiPerfB
	if b then
		b.np = b.np + 1
		if #cands > b.npMax then b.npMax = #cands end
	end
	local selected = NP.NpSelect( cands, NP.NpCap() )
	NP.npRoster:SetList( selected )
	timelyReturns = nil
	if Config.profile.npReduceOverlap and object.GetInstantProjectedInfo then dimOverlap( selected ) end
	-- Threat costs one engine call per plate per second, so the gates are
	-- ordered cheapest first and the avatar id is read once, not per unit.
	-- NPC types only: threat is meaningless between players, and unit.* getters
	-- have thrown C-side on players before (HasBossPlate).
	local threatOn = Config.profile.npThreat and (not Config.profile.npThreatGroup or NP.rules.raid or NP.rules.party)
		and type( unit.GetPrimaryTarget ) == "function"
	local myId = (threatOn or Config.profile.npAttackers) and avatar.IsExist() and avatar.GetId() or nil
	threatOn = threatOn and myId ~= nil
	for _, rec in NP.npRoster:Pairs() do
		rec.dist = NP.distances[ rec.id ] or nil
		if not applying and (Config.profile.npFarName > 0 or Config.profile.npInjured or Config.profile.npParty ~= "normal"
				or Config.profile.npRaid ~= "normal" or Config.profile.npWorld ~= "normal" or Config.profile.npBattle ~= "normal"
				or Config.profile.npInCombat ~= "normal") and not rec.markOnly and rec.nameOnly ~= NP.NpIsNameOnly( rec.id, rec.utype ) then
			npApplyModes( rec )
		end
		if not Config.profile.npReduceOverlap then rec.overlap = nil end
		if Config.profile.npFadeDistance or Config.profile.npReduceOverlap then NP.NpApplyFade( rec ) end
		-- npWanted checked every selected id in this pass.
		if not applying then
			NP.PaintHealth( rec, true )
			NP.NpPaintDebuffs( rec, now, true )
		end
		local st, victim
		local attacking
		if not rec.nameOnly and (rec.utype == "ENEMY_NPC" or rec.utype == "NEUTRAL_NPC") then
			if threatOn then
				st, victim, attacking = NP.rules.threat( rec.id, myId )
			elseif Config.profile.npAttackers and myId then
				attacking = unit.GetPrimaryTarget( rec.id ) == myId
			end
		end
		rec.victim, rec.attacking = victim, attacking
		local tint = NP.rules.tint( rec.id )
		if st ~= rec.threat or tint ~= rec.tint then
			local old = rec.threat
			rec.threat, rec.tint = st, tint
			if Config.profile.npThreatScale ~= 1 and (old == "bad" or st == "bad") then
				NP.Rescale( rec )
				NP.NpCastBoot( rec )
			end
			if Config.profile.npThreatMode == "name" then
				NP.ops.paintStatic( rec.h, rec.id, NP.NpMarkFor( rec.id ), st )
			end
			NP.ops.setFillColor( rec.h, NP.NpRecFill( rec ) )
		end
		if not applying then
			if NP.rules.updateDetail( rec ) then
				NP.Rescale( rec )
				NP.NpCastBoot( rec )
			else
				NP.rules.details( rec )
			end
		end
		-- Lost-FINISH failsafe (pet despawn / LoS drop the event, see the
		-- mobCasts GC note in Cast.lua): hide overrun casts at 1 Hz.
		if rec.castOn and now > rec.castEndMs + NP.NP_CAST_OVERRUN_MS then
			NP.NpCastStop( rec )
		end
	end
end

function NP.NpEnforceTick()
	NP.npStat.ticks = NP.npStat.ticks + 1
	for id in pairs( NP.distances ) do NP.distances[ id ] = nil end
	if not NP.npStockSynced and avatar.IsExist() then
		NP.npStockSynced = true
		NP.NpStockLegacyRestore()
	end
	-- The engine re-shows ContextOvertip on its own events — re-assert.
	if NP.NpActive() and Config.profile.npHideStockOvertips then
		NP.NpOvertipLayerSet( false )
	end
	NP.NpReconcile()
end

function NP.NpResetAll()
	pendingReconcile = nil
	timelyReturns = nil
	if Cast.mobCasts then for id in pairs( Cast.mobCasts ) do Cast.ForgetMobCast( id ) end end
	NP.seenUnits, NP.returningCasters = {}, {}
	NP.rules.reset()
	NP.distances = {}
	NP.npRoster:RemoveAll()
	NP.npBlacklist = {}
	NP.npMarkCache = {}
	NP.npZoneMarkTex = nil   -- marker types belong to the zone map we just left
	-- Texture lists belong to the UI state, not to the zone, but a zone change
	-- is the one cheap moment to give a failed sweep a second chance: six
	-- optional group lookups, once, against a client that may have finished
	-- registering its lists since we last asked.
	NP.npTexKind  = {}
	NP.npTexCache = {}
end

-- Full widget teardown for addon unload.
function NP.NpDestroyPlates()
	NP.NpResetAll()
	if NP.ops then
		for _, h in ipairs( NP.npFree ) do NP.ops.destroy( h ) end
	end
	NP.npFree = {}
end

-- Full teardown (addon unload): plates go AND the stock overtip layer
-- comes back.
function NP.NpShutdown()
	if NP.editor then NP.editor.frame:Fire( "OnClose" ) end
	NP.NpDestroyPlates()
	NP.NpOvertipLayerSet( true )
end

local lastOffset = NP.NP_OFFSET_M
local function setModes( rec )
	local wasName, wasMark = rec.nameOnly, rec.markOnly
	rec.markOnly = NP.NpIsMarkOnly( rec.id, rec.utype )
	rec.nameOnly = rec.markOnly or NP.NpIsNameOnly( rec.id, rec.utype )
	return rec.nameOnly ~= wasName or rec.markOnly ~= wasMark
end

local function resetHealth( rec, clearText )
	rec.lastPct, rec.healthValid, rec.hpBucket = -1, nil, nil
	if clearText then rec.hpStr = nil end
end

local function repaintPlate( rec, applying )
	if rec.h.w then NP.view.clear( rec.h ); rec.h.debuffEntries = nil; rec.hpStr = nil end
	rec.utype    = NP.NpUnitType( rec.id )
	rec.big      = NP.NpIsBig( rec.id )
	rec.baseScale = NP.rules.scale( rec.id, rec.utype )
	if setModes( rec ) then rec.hpStr = nil end
	NP.ops.setMarkOnly( rec.h, rec.markOnly )
	-- The HP-text format is per type, and it owns the name column width;
	-- so is the geometry now, and the target/boss scales ride on top.
	NP.LayoutPlate( rec, true )
	NP.ops.paintStatic( rec.h, rec.id, NP.NpMarkFor( rec.id ),
		NP.NpThreatPaint( rec.threat ) )
	NP.ops.setNameOnly( rec.h, rec.nameOnly )
	NP.NpApplyFade( rec )
	-- Invalidate the cached percent when geometry or health options change.
	resetHealth( rec )
	NP.PaintHealth( rec, true )
	rec.debuffSig = nil  -- max/onlyMine may have changed: force repaint
	NP.NpPaintDebuffs( rec, nil, true )
	NP.NpCastBoot( rec, applying )
	NP.rules.details( rec )
end

function NP.ApplyNameplatesSettings()
	if not NP.ops then return end
	NP.distances = {}
	NP.layoutGeneration = NP.layoutGeneration+1
	NP.NpClearLists()
	NP.RefreshEditor()
	NP.rules.reset()
	NP.npMarkCache = {}
	if lastOffset ~= Config.profile.npOffset then
		lastOffset = Config.profile.npOffset
		NP.npRoster:RemoveAll()
	end
	NP.NpOvertipLayerSet( not (Config.profile.nameplatesEnabled
		and Config.profile.npHideStockOvertips) )
	-- Geometry used to force npDestroyPlates() here: the scene width was fixed
	-- at AddWidget3D and the only way to change it was to throw the pool away
	-- and register new plates. npSyncScene moves it in place now, so the width
	-- slider is a live control and the pool outlives it.
	-- npReconcile runs FIRST on purpose: SetList drops every id the engine no
	-- longer has, so the loop below is walking live units only. The event
	-- handlers have no such luxury and check for themselves.
	NP.NpReconcile( true )
	for _, rec in NP.npRoster:Pairs() do
		repaintPlate( rec, true )
		-- npHideStockOvertips flipped live: suppress or restore in place.
		if Config.profile.npHideStockOvertips then
			if rec.overtipPrev == nil then NP.NpOvertipSuppress( rec ) end
		else
			NP.NpOvertipRestore( rec )
		end
	end
end

--------------------------------------------------------------- event handlers

-- A repeated spawn may replace a mob with another of exactly the same type.
-- Discard the old snapshot on both paths. A returning caster gets one live
-- progress check when its new plate attaches.
local function releaseUnit( id, rec )
	NP.distances[ id ] = nil
	if timelyReturns then timelyReturns[ id ] = nil end
	if (rec and rec.castOn) or (Cast.mobCasts and Cast.mobCasts[ id ]) then
		NP.returningCasters[ id ] = common.GetAbsTimeMs() + NP.NP_CAST_RETURN_MS
	else
		NP.returningCasters[ id ] = nil
	end
	NP.npRoster:Remove( id )
	Cast.ForgetMobCast( id )
	NP.npMarkCache[ id ] = nil
end

local function spawnUnit( id, active, capped )
	-- A first spawn can already have a valid START. On later spawns even
	-- an offscreen unit may still own a cached action on the target frame.
	local previous = NP.npRoster:Get( id )
	if previous or NP.seenUnits[ id ] then releaseUnit( id, previous ) end
	NP.seenUnits[ id ] = true
	if not active then return end
	local deadline = NP.returningCasters[ id ]
	if capped and deadline and common.GetAbsTimeMs() <= deadline then
		timelyReturns = timelyReturns or {}
		timelyReturns[ id ] = true
	end
	NP.OnNpObjective( { unitId=id } )
	if not capped and NP.npRoster:Count() < NP.NpCap() and NP.NpWanted( id ) then
		local rec = NP.npRoster:Add( id )
		if rec then NP.PaintHealth( rec ) end
	end
end

function NP.OnNpUnitsChanged( params )
	if not params then return end
	if type( params.despawned ) == "table" then
		for _, id in ipairs( params.despawned ) do
			releaseUnit( id, NP.npRoster:Get( id ) )
			NP.OnNpObjective( { unitId=id } )
			NP.seenUnits[ id ], NP.npBlacklist[ id ] = nil, nil
		end
	end
	if type( params.spawned ) ~= "table" then return end
	local active, target = NP.NpActive(), E.UnitEvents.roleUnit.target
	local capped, targetSpawned = active and NP.CappedTypes(), false
	for _, id in ipairs( params.spawned ) do
		spawnUnit( id, active, capped )
		if id == target then targetSpawned = true end
	end
	if capped then
		-- A returning target needs its cast snapshot before the fallback below.
		if targetSpawned and NP.returningCasters[ target ] then NP.NpReconcile()
		else requestReconcile() end
	end
	-- A newly attached plate already consumed its deadline. A filtered
	-- target needs the same single check without creating a plate.
	if targetSpawned and NP.TakeCastReturn( target ) and not Cast.mobCasts[ target ] then
		NP.NpRecoverCast( target, true )
	end
end

-- params IS the id array (indexed from 1) — the event has no named field.
function NP.OnNpObjectsHealth( params )
	if type( params ) ~= "table" or not NP.NpActive() then return end
	for i = 1, #params do
		local rec = NP.npRoster:Get( params[ i ] )
		if rec and Config.profile.npInjured and rec.utype == "FRIENDLY_PLAYER" and not rec.markOnly
				and object.IsExist( rec.id ) and rec.nameOnly ~= NP.NpIsNameOnly( rec.id, rec.utype ) then
			npApplyModes( rec )
		elseif rec then
			NP.PaintHealth( rec )
		end
	end
end

function NP.OnNpRelationChanged( params )
	local id = params and params.unitId
	if not id or not NP.NpActive() then return end
	NP.distances[ id ] = nil
	local rec = NP.npRoster:Get( id )
	if NP.CappedTypes() then
		-- START replaces the snapshot, FREEZE updates it in place. Keep
		-- the first boundary even if faction and relation both fire.
		if rec and rec.castBeforeRelation == nil then rec.castBeforeRelation = Cast.mobCasts[ id ] or false end
		requestReconcile()
		return
	end
	if rec then
		if NP.NpWanted( id ) then
			rec.dist = NP.distances[ id ] or nil
			rec.threat, rec.tint, rec.victim, rec.attacking = nil, nil, nil, nil
			repaintPlate( rec, false )
		else
			NP.npRoster:Remove( id )
		end
	elseif NP.npRoster:Count() < NP.NpCap() and NP.NpWanted( id ) then
		local newRec = NP.npRoster:Add( id )
		if newRec then NP.PaintHealth( newRec ) end
	end
end

function NP.OnNpNameChanged( params )
	local rec = params and NP.npRoster:Get( params.id )
	-- IsExist before any paint: every getter behind paintStatic throws C-side
	-- on an id the engine no longer has, and that cuts the handler.
	if rec and NP.ops and object.IsExist( rec.id ) then
		NP.ops.paintStatic( rec.h, rec.id, NP.NpMarkFor( rec.id ),
			NP.NpThreatPaint( rec.threat ) )
	end
end

-- Mob cast progress (EVENT_MOB_ACTION_PROGRESS_*): START syncs the bar (mobs get
-- no UPDATE event, see Init.lua), FREEZE snaps the fill in the freeze colour,
-- FINISH hides. Only tracked ids react — Cast.lua keeps the global mobCasts
-- snapshot anyway.
function NP.OnNpMobCast( params )
	local rec = params and params.id and NP.npRoster:Get( params.id )
	if rec then NP.NpCastSync( rec, (Cast.mobCasts and Cast.mobCasts[ rec.id ]) or params ) end
end

function NP.OnNpMobCastFreeze( params )
	local rec = params and params.id and NP.npRoster:Get( params.id )
	if not rec then return end
	local prev = rec.castEntry or (Cast.mobCasts and Cast.mobCasts[ rec.id ])
	if not prev then return end
	NP.NpCastSync( rec, { duration=prev.duration, progress=params.progress, name=prev.name, spellId=prev.spellId,
		isChannel=prev.isChannel, frozen=true, recordedMs=common.GetAbsTimeMs() } )
end

function NP.OnNpMobCastFinish( params )
	local rec = params and params.id and NP.npRoster:Get( params.id )
	if not rec then return end
	NP.NpCastNoteFinish( rec )
	NP.NpCastStop( rec )
end

function NP.OnNpUnitDead( params )
	local id = params and params.unitId
	if id then
		NP.distances[ id ] = nil
		if timelyReturns then timelyReturns[ id ] = nil end
		NP.returningCasters[ id ] = nil
		Cast.ForgetMobCast( id )
		NP.npRoster:Remove( id )
	end
end

-- EVENT_CANNOT_ATTACH_WIDGET_3D is a global stream (every addon's failures
-- land here) — react only to ids we actually track.
function NP.OnNpCannotAttach( params )
	NP.npStat.cannotAll = NP.npStat.cannotAll + 1
	local id = params and params.objectId
	if not id or not NP.npRoster:Get( id ) then return end
	NP.npStat.cannotOurs = NP.npStat.cannotOurs + 1
	NP.npRoster:Remove( id )
	NP.npBlacklist[ id ] = true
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
	local changed = setModes( rec )
	if changed then
		if rec.h.w then NP.view.clear( rec.h ) end
		resetHealth( rec )
		rec.debuffSig = nil
		NP.ops.setMarkOnly( rec.h, rec.markOnly )
	end
	NP.LayoutPlate( rec, changed )
	rec.h.animate = nil
	if changed or rec.h.fontKey then
		NP.ops.paintStatic( rec.h, rec.id, NP.NpMarkFor( rec.id ),
			NP.NpThreatPaint( rec.threat ) )
		NP.ops.setNameOnly( rec.h, rec.nameOnly )
	end
	if changed then NP.NpPaintDebuffs( rec ) end
	-- The bar fills are set in ABSOLUTE PIXELS off the bar's width, so a plate
	-- that just changed size is carrying a fill measured against the old one:
	-- a full-health target came up visibly short, and switching away "fixed"
	-- it only because the plate shrank back to the width the fill still had.
	-- Repaint unconditionally — the mode may be unchanged while the geometry
	-- is not (target scale, boss scale), and this runs on at most two plates.
	resetHealth( rec, true )
	NP.PaintHealth( rec, true )
	-- Same arithmetic, same problem: a running cast was launched toward the
	-- old full width. Re-sync from Cast.lua's snapshot, which is what a fresh
	-- plate does anyway.
	NP.NpCastBoot( rec, rec.id == NP.npCurrentTarget )
	NP.NpApplyFade( rec )
	NP.rules.details( rec )
	return changed
end

function NP.NpOnTargetChanged()
	local old = NP.npCurrentTarget
	NP.npCurrentTarget = avatar.GetTarget()
	if not NP.NpActive() then return end
	-- Exactly two plates change here: the one losing the target and the one
	-- gaining it. Everything else keeps its layoutKey and skips.
	local oldRec = NP.npRoster:Get( old )
	local needFull = false
	-- The old target may have held its plate only by being the target (a
	-- switched-off type, the combat-only exemption): it loses it at once, and
	-- the full pass below refills the slot it frees.
	if oldRec and old ~= NP.npCurrentTarget and not NP.NpWanted( old ) then
		NP.npRoster:Remove( old )
		oldRec = nil
		needFull = true
	end
	if oldRec then
		npApplyModes( oldRec )
		-- Guarded like the cursor handler: losing the target can only ever
		-- hand this plate the cursor rim, and a bar-less plate has no bar to
		-- put a rim around.
		if not oldRec.nameOnly or Config.profile.npNameTarget then
			NP.ops.setMark( oldRec.h, NP.NpMarkFor( old ) )
		end
	end
	-- A target that already has a plate needs nothing beyond the two mode
	-- switches around this; the full reconcile (the whole zone list, a
	-- distance per unit) is for a target without one — honouring
	-- npTargetAlwaysShow, which may evict for it — and for a slot the old
	-- target just freed. Tab-targeting through a plated pack used to pay the
	-- whole reconcile on every press.
	if needFull or (NP.npCurrentTarget ~= nil and not NP.npRoster:Get( NP.npCurrentTarget )) then
		NP.NpReconcile()
	end
	local rec = NP.npRoster:Get( NP.npCurrentTarget )
	if rec then
		npApplyModes( rec )
		if not rec.nameOnly or Config.profile.npNameTarget then NP.ops.setMark( rec.h, "target" ) end
	end
	if Config.profile.npDimWithTarget and Config.profile.npDimOthers and (old == nil) ~= (NP.npCurrentTarget == nil) then
		for _, other in NP.npRoster:Pairs() do NP.NpApplyFade( other ) end
	end
end

-- Combat state is the one visibility rule that flips constantly, so it gets a
-- point update instead of waiting for the 1 Hz reconcile.
function NP.OnNpCombatStatus( params )
	if not Config.profile.npCombatOnly then return end
	local id = params and params.objectId
	if not id or not NP.NpActive() then return end
	if NP.CappedTypes() then requestReconcile(); return end
	local rec = NP.npRoster:Get( id )
	if rec then
		if not NP.NpWanted( id ) then NP.npRoster:Remove( id ) end
	elseif NP.npRoster:Count() < NP.NpCap() and NP.NpWanted( id ) then
		local newRec = NP.npRoster:Add( id )
		if newRec then NP.PaintHealth( newRec ) end
	end
end

-- The stock overtip layer is what usually carries quest and portal marks, and
-- hiding it takes them away with it — this puts them back on our own plate.
function NP.OnNpQuestMark( params )
	local id = params and params.objectId
	if not id then return end
	NP.npMarkCache[ id ] = nil          -- the "does it carry a mark" answer changed
	local rec = NP.npRoster:Get( id )
	if rec and NP.ops then
		local hadMark = rec.h.hasMark
		NP.PaintMark( rec )
		if not rec.markOnly and hadMark ~= rec.h.hasMark then
			NP.Rescale( rec )
			if rec.castOn then NP.NpCastSync( rec, rec.castEntry ) end
		end
	end
end

-- Tag state flips mid-fight (another player pulls first), so the fill has to
-- follow. Only plated ids react; the event is per unit anyway.
function NP.OnNpTagChanged( params )
	local id = params and params.unitId
	local rec = id and NP.npRoster:Get( id )
	if rec and NP.ops then
		NP.ops.setFillColor( rec.h, NP.NpRecFill( rec ) )
	end
end

-- A new avatar level changes every NPC delta, even without a personal plate.
function NP.OnNpLevelChanged( params )
	local id = params and params.unitId
	if not id or not NP.ops or not Config.profile.npShowLevel then return end
	local rec = NP.npRoster:Get( id )
	if rec and object.IsExist( id ) then
		NP.ops.paintName( rec.h, id, NP.NpThreatPaint( rec.threat ) )
	end
	if Config.profile.npLevelDiffColor and avatar.IsExist() and id == avatar.GetId() then
		local mine = unit.GetLevel( id )
		for _, other in NP.npRoster:Pairs() do
			NP.ops.recolorLevel( other.h, mine )
		end
	end
end

-- EVENT_INGAME_UNDER_CURSOR_CHANGED carries the whole cursor story: a state
-- string plus the unit id when the cursor is over one. Anything that is not
-- "main_view_3d_unit" (interface, empty world) clears the hover, so a rim can
-- never be left burning on a unit the cursor has left.
function NP.OnNpUnderCursor( params )
	local id = nil
	if params and params.state == "main_view_3d_unit" then id = params.unitId end
	if id == NP.npHoverId then return end
	local old = NP.npHoverId
	NP.npHoverId = id
	if not NP.NpActive() then return end
	-- Both sides need the same guard. The plate the cursor LEFT is repainted
	-- with whatever mode it still qualifies for, and if it is the current
	-- target that mode is "target" — which on a bar-less plate used to light a
	-- white strip the moment the cursor moved away.
	local oldRec = old and NP.npRoster:Get( old )
	if oldRec and (not oldRec.nameOnly or Config.profile.npNameTarget) then
		NP.ops.setMark( oldRec.h, NP.NpMarkFor( old ) )
	end
	local rec = id and NP.npRoster:Get( id )
	if rec and (not rec.nameOnly or Config.profile.npNameTarget) then NP.ops.setMark( rec.h, NP.NpMarkFor( id ) ) end
	if Config.profile.npHoverBright then
		if oldRec then NP.NpApplyFade( oldRec ) end
		if rec then NP.NpApplyFade( rec ) end
	end
end

function NP.OnNpZoneChanged( _params )
	-- Despawn events are lost across a zone transition; drop everything and
	-- let the next 1 Hz reconcile rebuild from the fresh unit list.
	NP.NpResetAll()
end

function NP.OnNpInterfaceToggle( params )
	if not params then return end
	if params.toggleTarget ~= ENUM_InterfaceToggle_Target_All then return end
	NP.npUiHidden = params.hide and true or false
	if not NP.ops then return end
	for _, rec in NP.npRoster:Pairs() do
		NP.ops.setShown( rec.h, not NP.npUiHidden )
	end
end
