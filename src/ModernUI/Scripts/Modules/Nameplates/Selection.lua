-- SPDX-License-Identifier: GPL-3.0-or-later

local Cast = E.Cast
local Config = E.Config
local NP = E.Nameplates

function NP.NpIsMinion( id )
	if object.IsPet( id ) then return true end
	if object.IsUnit( id ) and type( unit.GetFollowerMaster ) == "function"
		and unit.GetFollowerMaster( id ) then return true end
	return false
end

-- A single failed selection check while crossing a casting unit should
-- not tear down its entire projection. Never admit new or changed units
-- this way. Death, range, context and explicit despawn still win.
local function selectable( id )
	local rec = NP.npRoster:Get( id )
	if unit.CanSelectTarget( id ) then
		if rec then rec.selectionLost = nil end
		return true
	end
	if not rec or not rec.castOn or rec.utype ~= NP.NpUnitType( id ) then return false end
	local now = common.GetAbsTimeMs()
	if not Cast.MobCastProgress( rec.castEntry, now ) then return false end
	if not rec.selectionLost then
		rec.selectionLost = now
		NP.npStat.castGrace = NP.npStat.castGrace + 1
	end
	return now - rec.selectionLost < NP.NP_SELECTION_GRACE_MS
end

-- The client filters distances for user addons. Cache unknown values
-- explicitly so event bursts and target changes share the same sample.
-- Retry every periodic sweep, including for previously hidden distances.
NP.npStat.distance = {}
local function sampleDistance( id, utype )
	local stats = NP.npStat.distance[ utype ]
	if not stats then
		stats = { reads=0, missing=0, reused=0 }
		NP.npStat.distance[ utype ] = stats
	end
	local known = NP.distances[ id ]
	if known ~= nil then
		stats.reused = stats.reused + 1
		return known or nil
	end
	local distance = object.GetDistance( id )
	stats.reads = stats.reads + 1
	if distance == nil then stats.missing = stats.missing + 1 end
	NP.distances[ id ] = distance or false
	return distance
end

-- Guard CanSelectTarget with IsExist and reuse the type and distance in selection.
function NP.NpWanted( id )
	if NP.npBlacklist[ id ] then return false end
	if not object.IsExist( id ) then return false end
	-- the avatar's id: the player role mirrors it (one engine call per unit
	-- in the zone list otherwise); callers hold npActive()
	if id == (E.UnitEvents.roleUnit.player or avatar.GetId()) then
		return Config.profile.npPersonal and not object.IsDead( id ), "FRIENDLY_PLAYER", 0
	end
	if object.IsDead( id ) then return false end
	if not selectable( id ) then return false end
	local utype = NP.NpUnitType( id )
	local dist = sampleDistance( id, utype )
	-- Unknown distance alone must never remove a selectable unit.
	local range = NP.NpT( utype, "Range" ) or 0
	if dist and dist > (range > 0 and range or Config.profile.npMaxDistance) then return false end
	if not NP.rules.allowed( id, utype, dist, id == NP.npCurrentTarget ) then return false end
	if not NP.NpT( utype, "Enabled" ) then
		-- ...unless it is what you are aiming at: a merchant whose profile is
		-- off still deserves a plate while it is the target. IsUnit gates it,
		-- because a target need not be a unit at all — devices and world
		-- objects are selectable too, and every unit.* getter on the paint
		-- path throws C-side on one. The doc's own example for IsUnit is
		-- exactly this: check before calling unit.* on avatar.GetTarget().
		local ok
		if NP.NpTargetOverride( id ) then
			ok = type( object.IsUnit ) ~= "function" or object.IsUnit( id )
		else
			ok = NP.NpMarkOnlyWanted( id, utype )
		end
		return ok, utype, dist
	end
	-- Visibility rules last, and behind their own switches: they are the only
	-- checks here that cost extra C calls, so distance and profile filter the
	-- crowd down before anyone pays for them. The current target is exempt
	-- from the combat rule — losing the plate you are aiming at is never what
	-- the option meant.
	if Config.profile.npCombatOnly and id ~= NP.npCurrentTarget
			and not object.IsInCombat( id ) then
		return false
	end
	if (Config.profile.npHideFriendlyPets or Config.profile.npHideEnemyPets)
			and NP.NpIsMinion( id ) then
		local friendly = (utype == "FRIENDLY_NPC" or utype == "FRIENDLY_PLAYER")
		if friendly and Config.profile.npHideFriendlyPets then return false end
		if not friendly and Config.profile.npHideEnemyPets then return false end
	end
	return true, utype, dist
end

-- utype: npUnitType( id ), which npWanted already worked out. It carries both
-- facts this needs — enemy or not, player or not — so they cost no engine call.
local function npPriority( id, utype )
	utype = utype or NP.NpUnitType( id )
	local isPlayer = (utype == "ENEMY_PLAYER" or utype == "FRIENDLY_PLAYER")
	if Config.profile.npPersonal and id == (E.UnitEvents.roleUnit.player or NP.rules.player) then return 90 end
	local p = (utype == "ENEMY_NPC" or utype == "ENEMY_PLAYER") and 2 or 1
	-- A marker-only plate is a courtesy, not a target: it must never evict a
	-- real one when the cap bites. It stops being a courtesy the moment you
	-- aim at it, which is why this asks npIsMarkOnly and not the raw profile —
	-- the early return would otherwise swallow the +100 the target is owed.
	if NP.NpIsMarkOnly( id, utype ) then return 0 end
	-- Elitness rides unit.GetQuality: one call, a full scale, and documented
	-- to answer COMMON for players — where HasBossPlate threw a C-side
	-- "not a Mob?" that killed the reconcile chunk (pcall would not have
	-- silenced the C log either). The player gate stays as defence in depth.
	if not isPlayer and NP.NpQualityApi() then
		local q = unit.GetQuality( id )
		if q == UNIT_QUALITY_BOSS or q == UNIT_QUALITY_RAID_BOSS then p = 4
		elseif q == UNIT_QUALITY_ELITE or q == UNIT_QUALITY_FLAVOR_ELITE
			or q == UNIT_QUALITY_MINI_BOSS or q == UNIT_QUALITY_RAID_ELITE then p = 3
		elseif q == UNIT_QUALITY_CRITTER then p = 0
		end
	end
	if Config.profile.npPrioritizeCast and Cast.mobCasts and Cast.MobCastProgress( Cast.mobCasts[id], common.GetAbsTimeMs() ) then p = p + 5 end
	if not isPlayer and Config.profile.npObjective then
		local objective = NP.rules.quest( id, NP.NpIsCurrentQuest )
		if objective and Config.profile.npQuestPriority then p = p + 3 end
	end
	if Config.profile.npTargetAlwaysShow and id == NP.npCurrentTarget then p = p + 100 end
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
function NP.CappedTypes()
	for _, kind in ipairs( NP.types ) do
		if (NP.NpT( kind, "Cap" ) or 0) > 0 then return true end
	end
end

function NP.NpSelect( cands, cap )
	local capped = Config.profile and NP.CappedTypes()
	if capped or (Config.profile and Config.profile.npReduceOverlap) or (cap and #cands > cap) then
		for _, candidate in ipairs( cands ) do
			candidate.prio = candidate.prio or npPriority( candidate.id, candidate.utype )
		end
		table.sort( cands, npCandBefore )
	end
	local ids, counts = {}, {}
	for _, candidate in ipairs( cands ) do
		if cap and #ids >= cap then break end
		local kind = candidate.utype
		local max = capped and kind and NP.NpT( kind, "Cap" ) or 0
		if max == 0 or (counts[ kind ] or 0) < max then
			ids[ #ids+1 ] = candidate.id
			if max > 0 then counts[ kind ] = (counts[ kind ] or 0)+1 end
		end
	end
	return ids
end

local candidates = {}
function NP.NpCollectCandidates()
	local list = avatar.GetUnitList()
	local cands, count = candidates, 0
	if type( list ) ~= "table" then return {} end
	-- The world list includes units that never had a plate. Keep evidence of
	-- a missed despawn while a cast of the absent id can still be replayed.
	for id in pairs( NP.seenUnits ) do
		if not (Cast.mobCasts and Cast.mobCasts[ id ]) then NP.seenUnits[ id ] = nil end
	end
	local personal = Config.profile.npPersonal and NP.rules.player
	for i = 1, #list + (personal and 1 or 0) do
		local id = list[ i ] or personal
		if id == personal then personal = nil end
		if not id then break end
		NP.seenUnits[ id ] = true
		local wanted, utype, dist = NP.NpWanted( id )
		if wanted then
			-- A missed despawn can leave the same id in both snapshots.
			-- Rebuild the static name, style and attachment on a type change.
			local rec = NP.npRoster:Get( id )
			if rec and rec.utype ~= utype then
				-- Discard stale ownership, but keep a new action received
				-- after the relation event and before this deferred pass.
				local entry = Cast.mobCasts[ id ]
				if not entry or rec.castBeforeRelation == nil or rec.castBeforeRelation == entry then
					Cast.ForgetMobCast( id )
				end
				NP.npRoster:Remove( id )
				NP.npMarkCache[ id ] = nil
			elseif rec and rec.castBeforeRelation ~= nil then
				rec.castBeforeRelation = nil
			end
			count = count + 1
			local item = cands[ count ] or {}
			item.id, item.utype, item.dist, item.order, item.prio = id, utype, dist, i, nil
			cands[ count ] = item
		end
	end
	for i = #cands, count + 1, -1 do cands[ i ] = nil end
	return cands
end
