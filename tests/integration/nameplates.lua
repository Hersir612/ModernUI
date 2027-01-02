local ok = ...

--------------------------------------------- Nameplates: selection + event routing
-- The widget/scene work hides behind npOps; a counting fake lets the whole
-- state machine (roster, pool, cap, blacklist, dirty HP) run headless.
do
	local savedSettings = E.Config.profile
	local savedObject, savedUnit, savedAvatar = {}, {}, {}
	for k, v in pairs(object) do savedObject[k] = v end
	for k, v in pairs(unit) do savedUnit[k] = v end
	for k, v in pairs(avatar) do savedAvatar[k] = v end

	-- toy world: [id] = { enemy=, friend=, dead=, dist=, hp= }
	local world, unitList = {}, {}
	local function addUnit(id, t)
		world[id] = t
		unitList[#unitList + 1] = id
	end
	local function dropUnit(id)
		world[id] = nil
		for i = #unitList, 1, -1 do
			if unitList[i] == id then table.remove(unitList, i) end
		end
	end
	object.IsExist = function(id) return world[id] ~= nil end
	object.IsDead = function(id) return (world[id] and world[id].dead) or false end
	-- These THROW on an id the world no longer has, exactly as the engine does
	-- ("InteractiveObject with ObjectId [...] not found"). A C error there cuts
	-- the rest of the handler, so anything that paints must check IsExist
	-- first -- and the suite is where that gets enforced, not the game log.
	local function liveOrThrow(id, who)
		if world[id] == nil then error(who .. ": object " .. tostring(id) .. " not found") end
		return world[id]
	end
	-- A target need not be a unit: devices and world objects are selectable,
	-- and unit.* on one throws the same way.
	object.IsUnit = function(id) return not (world[id] and world[id].device) end
	object.IsEnemy = function(id) return liveOrThrow(id, "IsEnemy").enemy or false end
	object.IsFriend = function(id) return liveOrThrow(id, "IsFriend").friend or false end
	object.IsPlayer = function(id) return liveOrThrow(id, "IsPlayer").player or false end
	object.GetDistance = function(id) return world[id] and world[id].dist end
	object.GetHealthInfo = function(id)
		local u = world[id]
		if not u then return nil end
		-- value/limit feed the health-text formats; percent-only units leave
		-- them nil, exactly like the engine does for some foreign objects.
		return { valuePercents = u.hp or 100, value = u.hpVal, limit = u.hpMax }
	end
	unit.CanSelectTarget = function(id) return world[id] ~= nil end
	-- Mob-only engine API: a player id makes the C side throw (live verdict).
	-- The mock STAYS after the module moved to GetQuality: if anything calls it
	-- on a player id again, these tests blow up the way the live client did.
	unit.HasBossPlate = function(id)
		if world[id] and world[id].player then error("LuaUnitHasBossPlate: not a Mob") end
		return (world[id] and world[id].boss) or false
	end
	-- Elitness scale. Documented to answer COMMON for players, so the mock does.
	_G.UNIT_QUALITY_COMMON, _G.UNIT_QUALITY_ELITE = 0, 1
	_G.UNIT_QUALITY_FLAVOR_ELITE, _G.UNIT_QUALITY_MINI_BOSS = 2, 3
	_G.UNIT_QUALITY_BOSS, _G.UNIT_QUALITY_RAID_BOSS = 4, 5
	_G.UNIT_QUALITY_RAID_ELITE, _G.UNIT_QUALITY_CRITTER = 6, 7
	unit.GetQuality = function(id)
		local u = world[id]
		if not u or u.player then return UNIT_QUALITY_COMMON end
		if u.boss then return UNIT_QUALITY_BOSS end
		return u.quality or UNIT_QUALITY_COMMON
	end
	-- Ersatz threat source. It THROWS on a player on purpose: the module must
	-- never ask about one, exactly as the HasBossPlate mock enforces.
	_G.__primaryCalls = 0
	unit.GetPrimaryTarget = function(id)
		__primaryCalls = __primaryCalls + 1
		local u = world[id]
		if u and u.player then error("GetPrimaryTarget: not a Mob?") end
		return u and u.hitting or nil
	end
	unit.IsTagged = function(id) return liveOrThrow(id, "IsTagged").tagged or false end
	unit.IsTaggedByMainPlayer = function(id)
		return (world[id] and world[id].taggedByMe) or false
	end
	object.HasBuffManager = function(id) return world[id] ~= nil end
	object.GetBuffs = function(id) return liveOrThrow(id, "GetBuffs").buffIds or {} end
	object.GetBuffsInfo = function(data)
		if type(data) == "table" then  -- batch variant: array of buff ids
			local out = {}
			for _, bid in ipairs(data) do
				for _, u in pairs(world) do
					if u.buffs and u.buffs[bid] then out[bid] = u.buffs[bid] end
				end
			end
			return out
		end
		return (world[data] and world[data].buffs) or {}
	end
	object.GetBuffProducer = function() return nil end
	object.IsInCombat = function(id) return (world[id] and world[id].combat) or false end
	object.HasQuest = function(id)
		local u = world[id]
		return (u and not u.player and u.quest) or false   -- false for players by contract
	end
	-- Quest buckets are indexed from ZERO by contract (ObjectGetInteractorQuests.md).
	object.GetInteractorQuests = function(id)
		local u = world[id]
		if not u or not u.quests then return nil end
		local out = {}
		for bucket, qid in pairs(u.quests) do out[bucket] = { [0] = qid } end
		return out
	end
	object.GetInteractorInfo = function(id)
		local u = world[id]
		if not u then return nil end
		-- isQuestGiver gates the whole quest branch, exactly as it does in the
		-- client's own resolver: with no quests its answer is a catch-all
		-- "unavailable" scroll that must never reach a plate.
		return { isQuestGiver = u.quests ~= nil, isSecretFinisher = u.secretFinisher or false,
			isTeleportMaster = u.teleport or false, isVendor = u.vendor or false,
			isMailBox = u.mailbox or false, isTrainer = u.trainer or false,
			canTakeRestedExp = u.rested or false }
	end
	-- Interface-map marker types: one carries a system name we recognise
	-- (SysPostman, seen in game), one does not.
	cartographer = cartographer or {}
	cartographer.GetCurrentZoneInfo = function() return { zonesMapId = 7 } end
	cartographer.GetMapMarkers = function() return { 1, 2 } end
	cartographer.GetMarkerInfo = function(mid)
		if mid == 1 then return { sysName = "SysPostman", image = "postTex", priority = 4 } end
		return { sysName = "", image = "otherTex", priority = 0 }
	end
	unit.GetOvertipTexture = function(id) return world[id] and world[id].overtipTex end
	-- Quest flavours: the harness stores one info table per quest id.
	_G.QUEST_TYPE_SOLO, _G.QUEST_TYPE_PARTY = 0, 1
	_G.QUEST_TYPE_RAID, _G.QUEST_TYPE_MINI_RAID = 2, 3
	local questInfos = {}
	_G.__questInfos = questInfos
	avatar.GetQuestInfo = function(qid) return questInfos[qid] end
	_G.__currentQuest = nil
	avatar.GetCurrentQuest = function() return __currentQuest end
	-- The client's texture lists. Empty by default, so the mark pipeline falls
	-- back to glyphs the way it does on a client that hands nothing over;
	-- __texGroups[name] = { texName = true } switches a list on.
	_G.__texGroups = {}
	local function relatedGroup(g, optional)
		local names = __texGroups[g]
		if not names then
			-- optional=false is the caller's promise the group exists; the engine
			-- logs an error then, so the harness records the misuse instead.
			if not optional then _G.__texGroupErrors = (__texGroupErrors or 0) + 1 end
			return nil
		end
		return {
			HasTexture = function(_, n) return names[n] and true or false end,
			GetTexture = function(_, n) return names[n] and (g .. "/" .. n) or nil end,
			GetList = function()
				local out = {}
				for n in pairs(names) do out[#out + 1] = n end
				table.sort(out)
				return out
			end,
		}
	end
	common.GetStateRelatedTextureGroup = relatedGroup
	common.GetAddonRelatedTextureGroup = function() return nil end
	object.IsPet = function(id) return (world[id] and world[id].pet) or false end
	unit.GetFollowerMaster = function(id) return world[id] and world[id].master end
	avatar.GetUnitList = function() return unitList end
	__targetId = nil

	local made, detached, hpPaints, attached = 0, 0, 0, {}
	local hpByH, paintCalls = {}, 0
	local castOnN, castOffN, castSyncs, lastSync = 0, 0, 0, nil
	local debuffPaints, lastDebuffs, debuffsByH = 0, nil, {}
	local nameOnlyTrue, nameOnlyH = 0, {}
	local fillColors, lastFill, hpTexts, lastHpText = 0, nil, 0, nil
	local marks, markCalls = {}, 0
	local fillByH = {}
	local layoutCalls, layoutByH, destroyed = 0, {}, 0
	local fadeByH, fadeCalls, fadeInCalls = {}, 0, 0
	local cutCalls, lastCut = 0, nil
	local markPaints, lastMark, markOnlyH, markByH = 0, nil, {}, {}
	local function attachedCount()
		local n = 0
		for _ in pairs(attached) do n = n + 1 end
		return n
	end
	E.Nameplates.ops = {
		ready = function() return true end,
		makePlate = function() made = made + 1; return { n = made } end,
		-- Geometry is an ARGUMENT now, so the fake can assert on it: the real
		-- ops turn (w, barH) into placements, and nothing else may read the
		-- settings behind the layout's back.
		setLayout = function(h, hpTextOn, markOnly, nameOnly, w, barH)
			layoutCalls = layoutCalls + 1
			layoutByH[h] = { hpTextOn = hpTextOn, markOnly = markOnly,
				nameOnly = nameOnly, w = w, barH = barH }
		end,
		-- Counted, not just accepted: the real paintStatic asks the engine
		-- about the unit (IsPlayer / IsTagged / IsEnemy / IsFriend / GetName /
		-- GetLevel), every one of which throws C-side on an id the engine no
		-- longer has. Headless those calls live behind the fake, so what the
		-- suite CAN prove is the thing that matters — that the module does not
		-- ask at all once the unit is gone.
		paintStatic = function() paintCalls = paintCalls + 1 end,
		setMark = function(h, mode) marks[h] = mode; markCalls = markCalls + 1 end,
		-- The real setHp writes an ABSOLUTE pixel width off the bar's current
		-- width, so a repaint after a resize is not cosmetic — record who was
		-- repainted, not just how many times.
		setHp = function(h, pct) hpPaints = hpPaints + 1; hpByH[h] = pct end,
		attach = function(h, id) attached[id] = h; return true end,
		detach = function(h, id) attached[id] = nil; detached = detached + 1; return true end,
		setShown = function() end,
		-- The real setFade skips when the value is unchanged; the fake counts
		-- every call so a test can prove a target switch costs two, not N.
		setFade = function(h, f) fadeCalls = fadeCalls + 1; fadeByH[h] = f end,
		fadeIn = function(h, f) fadeInCalls = fadeInCalls + 1; fadeByH[h] = f end,
		setCutaway = function(h, from, to, ms)
			cutCalls = cutCalls + 1
			lastCut = { h = h, from = from, to = to, ms = ms }
		end,
		destroy = function() destroyed = destroyed + 1 end,
		castShow = function(h, on)
			if on then castOnN = castOnN + 1 else castOffN = castOffN + 1 end
		end,
		castSync = function(h, frac, remain, frozen)
			castSyncs = castSyncs + 1
			lastSync = { frac = frac, remain = remain, frozen = frozen }
		end,
		setDebuffs = function(h, textures)
			debuffPaints = debuffPaints + 1
			lastDebuffs = textures
			debuffsByH[h] = textures
		end,
		setNameOnly = function(h, on)
			if on then nameOnlyTrue = nameOnlyTrue + 1 end
			nameOnlyH[h] = on and true or false
		end,
		-- The colour is COPIED: dimColorAlpha hands back a shared reusable
		-- buffer, so holding the reference would make every recorded fill
		-- change under us — the same contract the real ops rely on.
		setFillColor = function(h, c)
			fillColors = fillColors + 1
			lastFill = c
			fillByH[h] = c and { r = c.r, g = c.g, b = c.b, a = c.a } or nil
		end,
		setHpText = function(h, s) hpTexts = hpTexts + 1; lastHpText = s end,
		setInteractMark = function(h, tex, glyph, css)
			markPaints = markPaints + 1
			lastMark = { tex = tex, glyph = glyph, css = css }
			markByH[h] = lastMark
		end,
		setMarkOnly = function(h, on) markOnlyH[h] = on end,
	}
	E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)

	-- 1) reconcile: enemies in range yes, friendly (default off) + far no;
	-- an undetectable unit (GetDistance nil) fails OPEN
	addUnit(1, { enemy = true, dist = 10, hp = 100 })
	addUnit(2, { enemy = true, dist = 20, hp = 100 })
	addUnit(3, { friend = true, dist = 5 })
	addUnit(4, { enemy = true, dist = 90 })
	addUnit(5, { enemy = true, hp = 100 })  -- dist = nil (undetectable)
	E.Nameplates.NpEnforceTick()
	ok(attached[1] ~= nil and attached[2] ~= nil and attached[3] == nil
		and attached[4] == nil, "np: reconcile attaches enemies in range only")
	ok(attached[5] ~= nil, "np: nil distance fails open (unit stays plated)")
	ok(made == 3, "np: one plate widget per shown unit")
	do
		local np, original = E.Nameplates, object.GetDistance
		local stats = np.npStat.distance.ENEMY_NPC
		local reads, misses, reused = stats.reads, stats.missing, stats.reused
		local calls = 0
		object.GetDistance = function(id, _, internal)
			assert(not internal and object.IsExist(id))
			if id == 5 then calls = calls + 1 end
			return original(id)
		end
		local function selectedDistance()
			local wanted, _, dist = np.NpWanted(5)
			assert(wanted and dist == np.npRoster:Get(5).dist)
			return dist
		end
		ok(selectedDistance() == nil and calls == 0 and stats.reused == reused+1,
			"np: selection reuses a missing distance without treating it as zero")
		world[5].dist = 18
		np.NpEnforceTick()
		ok(selectedDistance() == 18 and calls == 1 and stats.missing == misses,
			"np: the next sweep retries missing distances and reuses a successful reading")
		world[5].dist = nil
		np.NpEnforceTick()
		ok(selectedDistance() == nil and calls == 2 and stats.missing == misses+1,
			"np: a lost distance clears the value on an attached plate")
		local current = stats.reads
		E.Diagnostics.DiagNp3d("distance")
		ok(current > reads and stats.reads == current and calls == 2,
			"np: reading distance counters makes no new distance requests")
		world[5].dist = 90
		np.OnNpUnitsChanged({spawned={5}})
		ok(not attached[5] and calls == 3, "np: a replacement id never inherits the previous nil sample")
		object.GetDistance = original
	end
	dropUnit(5); E.Nameplates.OnNpUnitsChanged({ despawned = { 5 } })

	-- 2) despawn pools the plate, respawn reuses it (no new widget)
	local dBase = detached
	local oldPlate = attached[2]
	E.Nameplates.OnNpUnitsChanged({ despawned = { 2 } })
	local d2 = world[2]; dropUnit(2)
	ok(attached[2] == nil and detached == dBase + 1, "np: despawn detaches the plate")
	local mBase = made
	addUnit(2, d2)
	E.Nameplates.OnNpUnitsChanged({ spawned = { 2 } })
	ok(attached[2] == oldPlate and made == mBase, "np: respawn immediately reuses the pooled 2D widget")

	-- 3) cap + target always shown: nearest win, the target jumps the queue
	E.Config.profile.npMaxCount = 3
	addUnit(10, { enemy = true, dist = 1 })
	addUnit(11, { enemy = true, dist = 2 })
	addUnit(12, { enemy = true, dist = 3 })
	E.Nameplates.NpEnforceTick()
	ok(attachedCount() == 3 and attached[10] ~= nil and attached[11] ~= nil
		and attached[12] ~= nil and attached[1] == nil,
		"np: over the cap the nearest units win")
	__targetId = 1
	E.Nameplates.NpOnTargetChanged()
	ok(attached[1] ~= nil and attachedCount() == 3,
		"np: the target gets a plate over the cap by evicting the worst")

	-- 4) batched HP repaint is dirty-checked per plate
	local base = hpPaints
	world[10].hp = 55
	E.Nameplates.OnNpObjectsHealth({ 10 })
	ok(hpPaints == base + 1, "np: HP batch repaints a changed plate")
	E.Nameplates.OnNpObjectsHealth({ 10 })
	ok(hpPaints == base + 1, "np: unchanged HP percent skips the repaint")
	E.Nameplates.OnNpObjectsHealth({ 999 })
	ok(hpPaints == base + 1, "np: HP batch ignores untracked ids")

	-- 5) death drops the plate
	E.Nameplates.OnNpUnitDead({ unitId = 10 })
	ok(attached[10] == nil, "np: dead unit loses its plate")

	-- 6) CANNOT_ATTACH: ours -> release + blacklist; foreign ids -> noise
	E.Nameplates.OnNpCannotAttach({ objectId = 11 })
	ok(attached[11] == nil, "np: CANNOT_ATTACH releases our plate")
	E.Nameplates.NpEnforceTick()
	ok(attached[11] == nil, "np: a blacklisted id is not re-attached")
	local dBefore = detached
	E.Nameplates.OnNpCannotAttach({ objectId = 424242 })
	ok(detached == dBefore, "np: foreign CANNOT_ATTACH ids are ignored")

	-- 7) zone reset clears everything (incl. the blacklist), tick rebuilds
	E.Nameplates.OnNpZoneChanged()
	ok(attachedCount() == 0, "np: zone change drops every plate")
	E.Nameplates.NpEnforceTick()
	ok(attached[11] ~= nil, "np: after the zone reset the blacklist is clear")

	-- 8) npSelect is a pure priority/distance sort
	local sel = E.Nameplates.NpSelect({
		{ id = 1, prio = 1, dist = 5 },
		{ id = 2, prio = 2, dist = 50 },
		{ id = 3, prio = 1, dist = 1 },
	}, 2)
	ok(sel[1] == 2 and sel[2] == 3 and #sel == 2,
		"np: npSelect ranks by priority, then distance")

	-- 9) settings migration v53 -> v54 seeds every np key
	local s = { version = 53, colors = {} }
	E.Config.MigrateSettings(s)
	ok(s.version == E.Config.CURRENT_SETTINGS_VERSION and s.nameplatesEnabled == true
		and s.npMaxCount == 100 and type(s.colors.npEnemy) == "table",
		"np: v53 settings gain the nameplate defaults")

	-- 10) disabling the feature clears the roster on the next tick
	E.Config.profile.nameplatesEnabled = false
	E.Nameplates.NpEnforceTick()
	ok(attachedCount() == 0, "np: disable clears every plate on the next tick")

	-- 11) cast strip: sync / freeze / finish / overrun / bootstrap
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.nameplatesEnabled = true
	addUnit(50, { enemy = true, dist = 10, hp = 100 })
	E.Nameplates.NpEnforceTick()
	ok(attached[50] ~= nil, "np: cast fixture unit attached")
	local onB, syncB = castOnN, castSyncs
	E.Nameplates.OnNpMobCast({ id = 50, duration = 3000, progress = 0 })
	ok(castOnN == onB + 1 and castSyncs == syncB + 1
		and lastSync.frac == 0 and lastSync.remain == 3000
		and lastSync.frozen == false, "np: cast START shows + syncs the strip")
	E.Nameplates.OnNpMobCast({ id = 50, duration = 3000, progress = 1500 })
	ok(castSyncs == syncB + 2 and lastSync.frac == 0.5 and lastSync.remain == 1500,
		"np: cast UPDATE re-syncs with the new progress")
	E.Nameplates.OnNpMobCastFreeze({ id = 50, progress = 2000 })
	ok(castSyncs == syncB + 3 and lastSync.frozen == true,
		"np: cast FREEZE syncs frozen")
	local offB = castOffN
	E.Nameplates.OnNpMobCastFinish({ id = 50 })
	ok(castOffN == offB + 1, "np: cast FINISH hides the strip")
	local sB = castSyncs
	E.Nameplates.OnNpMobCast({ id = 424242, duration = 1000, progress = 0 })
	ok(castSyncs == sB, "np: cast events for untracked ids are ignored")
	-- overrun failsafe: FINISH lost, the 1Hz tick hides it past the end
	E.Nameplates.OnNpMobCast({ id = 50, duration = 1000, progress = 0 })
	offB = castOffN
	PUMP(2000)
	E.Nameplates.NpEnforceTick()
	ok(castOffN == offB + 1, "np: overrun cast is hidden by the tick failsafe")
	-- bootstrap: a freshly attached unit already mid-cast (mobCasts snapshot)
	E.Cast.mobCasts = { [51] = { duration = 5000, progress = 1000,
		recordedMs = common.GetAbsTimeMs() } }
	sB = castSyncs
	addUnit(51, { enemy = true, dist = 12, hp = 100 })
	E.Nameplates.OnNpUnitsChanged({ spawned = { 51 } })
	ok(attached[51] ~= nil and castSyncs == sB + 1,
		"np: attach bootstraps a mid-flight cast from mobCasts")
	E.Cast.mobCasts = nil
	-- npShowCast off: no strip work
	E.Config.profile.npShowCast = false
	sB = castSyncs
	E.Nameplates.OnNpMobCast({ id = 50, duration = 1000, progress = 0 })
	ok(castSyncs == sB, "np: npShowCast=false suppresses the strip")
	E.Config.profile.npShowCast = true

	do
		local original = __targetId
		E.Cast.mobCasts = {}
		E.Config.profile.npCastTargetOnly = true
		E.Nameplates.ApplyNameplatesSettings()
		local sync = castSyncs
		E.Cast.OnMobActionStart({ id=50, name="Lightning", duration=4000, progress=50 })
		E.Cast.OnMobActionFreeze({ id=50, progress=1200 })
		ok(castSyncs == sync and E.Cast.mobCasts[50].name == "Lightning" and E.Cast.mobCasts[50].frozen,
			"np: target filter retains the shared cast snapshot, including FREEZE without duration")
		PUMP(5000)
		__targetId = 50
		E.Nameplates.NpOnTargetChanged()
		ok(castSyncs > sync and lastSync.remain == 2800 and lastSync.frozen,
			"np: targeting a frozen caster restores exact progress even past its nominal finish")
		E.Config.profile.npShowCast = false
		E.Nameplates.ApplyNameplatesSettings()
		local afterOff = castSyncs
		E.Config.profile.npShowCast = true
		E.Nameplates.ApplyNameplatesSettings()
		ok(castSyncs == afterOff+1 and lastSync.remain == 2800 and lastSync.frozen,
			"np: enabling casts restores a frozen cast")
		ok(not E.Cast.MobCastProgress(E.Cast.mobCasts[50],common.GetAbsTimeMs()+30000), "np: frozen snapshots expire")
		E.Cast.OnMobActionFinish({ id=50 })
		ok(E.Cast.mobCasts[50] == nil, "np: FINISH clears the shared snapshot")
		local oldGetter, oldUnit = unit.GetMobActionProgress, object.IsUnit
		object.IsUnit = function() return true end
		unit.GetMobActionProgress = function(id)
			if id == 50 then return { duration=2500, progress=1500, name="Renew" } end
		end
		E.Config.profile.npCastRecover = true
		E.Nameplates.ApplyNameplatesSettings()
		ok(lastSync.remain == 1000 and not lastSync.frozen and E.Cast.mobCasts[50].name == "Renew",
			"np: recover a missed START from a live NPC")
		unit.GetMobActionProgress, object.IsUnit = oldGetter, oldUnit
		E.Config.profile.npCastRecover, E.Config.profile.npCastTargetOnly = false, false
		E.Cast.OnMobActionFinish({ id=50 })
		__targetId = original
		E.Nameplates.NpOnTargetChanged()
		E.Cast.mobCasts = nil
	end

	-- 12) debuff row: own-negative filter, engine order + own-first, stacks,
	-- cap, dirty-signature, toggle. (Single-unit world: lastDebuffs records
	-- the LAST painted rec, so the fixture must be the only one plated.)
	dropUnit(51); E.Nameplates.OnNpUnitsChanged({ despawned = { 51 } })
	world[50].buffIds = { "b2", "b1", "b3", "b4" }  -- foreign first on purpose
	world[50].buffs = {
		b1 = { texture = "t1", isPositive = false, casterId = 42 },
		b2 = { texture = "t2", isPositive = false, casterId = 77 },
		b3 = { texture = "t3", isPositive = true,  casterId = 42 },
		b4 = { texture = "t4", isPositive = false, casterId = 42,
			stackCount = 3 },
	}
	E.Nameplates.NpEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 2 and lastDebuffs[1].tex == "t1"
		and lastDebuffs[2].tex == "t4",
		"np: only own negative debuffs, in engine order")
	ok(lastDebuffs[2].stack == 3, "np: stack count rides the entry")
	-- client 18.0: a refresh that leaves casterId out - GetBuffProducer names the caster
	local savedProducer = object.GetBuffProducer
	object.GetBuffProducer = function(id) if id == "b5" then return { casterId = 42 } end return nil end
	world[50].buffIds = { "b2", "b1", "b3", "b4", "b5" }
	world[50].buffs.b5 = { texture = "t5", isPositive = false }
	E.Nameplates.NpEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 3 and lastDebuffs[3].tex == "t5",
		"np: a debuff without casterId is still ours when GetBuffProducer says so")
	object.GetBuffProducer = savedProducer
	world[50].buffIds = { "b2", "b1", "b3", "b4" }
	world[50].buffs.b5 = nil
	E.Nameplates.NpEnforceTick()
	local dpB = debuffPaints
	E.Nameplates.NpEnforceTick()
	ok(debuffPaints == dpB, "np: unchanged debuff set skips the repaint")
	world[50].buffs.b4.stackCount = 5
	E.Nameplates.NpEnforceTick()
	ok(debuffPaints == dpB + 1 and lastDebuffs[2].stack == 5,
		"np: a stack change alone triggers the repaint")
	E.Config.profile.npDebuffsOnlyMine = false
	E.Nameplates.ApplyNameplatesSettings()
	ok(lastDebuffs and #lastDebuffs == 3 and lastDebuffs[1].tex == "t1"
		and lastDebuffs[3].tex == "t2",
		"np: onlyMine off appends foreign debuffs after own")
	E.Config.profile.npDebuffsOnlyMine = true
	do
		local oldSettings = E.Config.profile
		E.Config.profile = E.Formatting.DeepCopy(E.Config.profile)
		local b = world[50].buffs
		b.b1.sysName, b.b2.groups, b.b3.name = "Bleed", { controls=true }, "Shield"
		b.b4.remainingMs, b.b4.durationMs = 3500, 7000
		E.Config.profile.npAuraControl, E.Config.profile.npAuraTimers, E.Config.profile.npAuraDefense = true, true, "Shield"
		E.Config.profile.npAuraList, E.Config.profile.npAuraBlock = "Bleed=#00ff55", "not present"
		E.Nameplates.ApplyNameplatesSettings()
		ok(#lastDebuffs == 4 and lastDebuffs[1].color.g == 1 and lastDebuffs[1].color.r == 0
			and lastDebuffs[2].ends == common.GetAbsTimeMs()+3500 and lastDebuffs[3].positive and lastDebuffs[4].control,
			"np: custom color and countdown, positive row and dedicated foreign control")
		E.Config.profile.npAuraAlign, E.Config.profile.npAuraPerRow = "right", 1
		E.Nameplates.NpPlaceAuras({pad=120,fullW=110,top=10},lastDebuffs)
		ok(lastDebuffs[1].x > 120 and lastDebuffs[2].y > lastDebuffs[1].y
			and lastDebuffs[3].y > lastDebuffs[2].y and lastDebuffs[4].x < 32, "np: wrap and align rows independently")
		E.Config.profile.npAuraBlock, E.Config.profile.npAuraTime, E.Config.profile.npAuraSource = "Bleed", 6, "mine"
		E.Nameplates.ApplyNameplatesSettings()
		ok(#lastDebuffs == 1 and lastDebuffs[1].positive, "np: deny list, duration and caster restrictions")
		E.Config.profile.npAuraStrict = true
		E.Nameplates.ApplyNameplatesSettings()
		ok(#lastDebuffs == 0, "np: blacklist wins in strict list mode")
		E.Config.profile.npEnemyNpcAuras = false
		E.Config.profile.npAuraStrict = false
		E.Nameplates.ApplyNameplatesSettings()
		ok(#lastDebuffs == 0, "np: per-type aura switch suppresses every row")
		E.Config.profile.npEnemyNpcCap = 1
		local ids = E.Nameplates.NpSelect({ {id=1,prio=2,utype="ENEMY_NPC"}, {id=2,prio=3,utype="ENEMY_NPC"},
			{id=3,prio=1,utype="ENEMY_PLAYER"} }, 3)
		ok(#ids == 2 and ids[1] == 2 and ids[2] == 3, "np: type quota preserves highest priority without starving other types")
		local oldRelated, oldInfo = unit.GetRelatedQuestObjectives, avatar.GetQuestObjectiveInfo
		local reads, progress = 0, 2
		unit.GetRelatedQuestObjectives = function() reads=reads+1; return {301} end
		avatar.GetQuestObjectiveInfo = function()
			return { questId=70,progress=progress,required=4,showCounterValue=true }
		end
		local function current(id) return id == 70 end
		E.Config.profile.npObjective, E.Config.profile.npQuestCount, E.Config.profile.npQuestCurrent = true,true,true
		local objective = E.Nameplates.rules.quest(50,current)
		ok(objective.text == "! 2/4" and objective.active and E.Nameplates.rules.quest(50,current) == objective and reads == 1,
			"np: quest selection, counter and cache")
		E.Nameplates.OnNpObjective({unitId=50})
		progress = 4
		ok(not E.Nameplates.rules.quest(50,current) and reads == 2, "np: completed objective disappears after invalidation")
		unit.GetRelatedQuestObjectives, avatar.GetQuestObjectiveInfo = oldRelated, oldInfo
		E.Config.profile = oldSettings
		E.Nameplates.ApplyNameplatesSettings()
	end
	world[50].buffIds = { "c1", "c2", "c3", "c4", "c5" }
	world[50].buffs = {
		c1 = { texture = "x1", isPositive = false, casterId = 42 },
		c2 = { texture = "x2", isPositive = false, casterId = 42 },
		c3 = { texture = "x3", isPositive = false, casterId = 42 },
		c4 = { texture = "x4", isPositive = false, casterId = 42 },
		c5 = { texture = "x5", isPositive = false, casterId = 42 },
	}
	E.Nameplates.NpEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 4, "np: the icon row caps at npMaxDebuffs")
	E.Config.profile.npShowDebuffs = false
	E.Nameplates.NpEnforceTick()
	ok(lastDebuffs and #lastDebuffs == 0,
		"np: npShowDebuffs=false clears the row once")
	E.Config.profile.npShowDebuffs = true

	-- 13) boss priority + friendly name-only plates
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npMaxCount = 2
	addUnit(70, { enemy = true, dist = 1 })
	addUnit(71, { enemy = true, dist = 2 })
	addUnit(72, { enemy = true, dist = 3, boss = true })
	E.Nameplates.NpEnforceTick()
	ok(attached[72] ~= nil and attached[70] ~= nil and attached[71] == nil,
		"np: a boss plate survives eviction over nearer trash")
	E.Config.profile.npMaxCount = 30
	E.Config.profile.npFriendlyNpcEnabled = true
	local noB = nameOnlyTrue
	addUnit(73, { friend = true, dist = 5, hp = 100 })
	E.Nameplates.OnNpUnitsChanged({ spawned = { 73 } })
	ok(attached[73] ~= nil and nameOnlyTrue == noB + 1,
		"np: a friendly unit gets a name-only plate")
	local hpB = hpPaints
	world[73].hp = 50
	E.Nameplates.OnNpObjectsHealth({ 73 })
	ok(hpPaints == hpB, "np: name-only plates skip HP paints")
	E.Config.profile.npFriendlyNpcEnabled = false

	-- 13b) per-type classification: three relation states cross the player flag
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	addUnit(90, { enemy = true, dist = 1, hp = 100 })
	addUnit(91, { friend = true, dist = 1, hp = 100 })
	addUnit(92, { dist = 1, hp = 100 })
	addUnit(93, { enemy = true, player = true, dist = 1, hp = 100 })
	addUnit(94, { friend = true, player = true, dist = 1, hp = 100 })
	addUnit(95, { player = true, dist = 1, hp = 100 })  -- neutral player
	ok(E.Nameplates.NpUnitType(90) == "ENEMY_NPC" and E.Nameplates.NpUnitType(91) == "FRIENDLY_NPC"
		and E.Nameplates.NpUnitType(92) == "NEUTRAL_NPC",
		"np: NPC relations map onto the three NPC profiles")
	ok(E.Nameplates.NpUnitType(93) == "ENEMY_PLAYER" and E.Nameplates.NpUnitType(94) == "FRIENDLY_PLAYER"
		and E.Nameplates.NpUnitType(95) == "FRIENDLY_PLAYER",
		"np: the player flag splits the profiles, a neutral player reads friendly")

	-- 13c) every profile gates its own units, live
	E.Config.profile.npEnemyNpcEnabled      = true
	E.Config.profile.npNeutralNpcEnabled    = false
	E.Config.profile.npFriendlyNpcEnabled   = false
	E.Config.profile.npEnemyPlayerEnabled   = true
	E.Config.profile.npFriendlyPlayerEnabled = false
	E.Nameplates.NpEnforceTick()
	ok(attached[90] ~= nil and attached[93] ~= nil and attached[92] == nil
		and attached[91] == nil and attached[94] == nil and attached[95] == nil,
		"np: a profile plates its own type and nothing else")
	E.Config.profile.npNeutralNpcEnabled = true
	E.Nameplates.NpEnforceTick()
	ok(attached[92] ~= nil, "np: re-enabling a profile brings its plates back")
	E.Config.profile.npNeutralNpcEnabled = false
	E.Nameplates.NpEnforceTick()
	ok(attached[92] == nil, "np: disabling a profile drops its plates again")

	-- 13d) name-only rides the profile now, so a hostile type can carry it
	local noC = nameOnlyTrue
	E.Config.profile.npEnemyNpcNameOnly = true
	E.Nameplates.ApplyNameplatesSettings()
	local hpC = hpPaints
	world[90].hp = 40
	E.Nameplates.OnNpObjectsHealth({ 90 })
	ok(nameOnlyTrue > noC and hpPaints == hpC,
		"np: NameOnly on a hostile profile suppresses the HP paint")
	E.Config.profile.npEnemyNpcNameOnly = false
	E.Nameplates.ApplyNameplatesSettings()

	-- 13e) crossing profiles re-profiles the record, it does not rebuild it
	local madeBefore = made
	world[90].enemy, world[90].friend = false, true
	E.Config.profile.npFriendlyNpcEnabled = true
	E.Nameplates.OnNpRelationChanged({ unitId = 90 })
	ok(attached[90] ~= nil and made == madeBefore,
		"np: a relation change keeps the plate widget it already had")
	E.Config.profile.npFriendlyNpcEnabled = false
	E.Nameplates.OnNpRelationChanged({ unitId = 90 })
	ok(attached[90] == nil, "np: crossing into a disabled profile releases the plate")

	-- 13f) v59 -> v60 splits the two blanket toggles across five profiles
	local s59 = { version = 59, colors = {},
		npShowNeutral = false, npShowFriendly = true }
	E.Config.MigrateSettings(s59)
	ok(s59.npNeutralNpcEnabled == false and s59.npFriendlyNpcEnabled == true
		and s59.npFriendlyPlayerEnabled == true and s59.npEnemyNpcEnabled == true
		and s59.npEnemyPlayerEnabled == true,
		"np: v59 relation toggles land in the per-type profiles")
	ok(s59.npShowNeutral == nil and s59.npShowFriendly == nil
		and s59.npFriendlyNpcNameOnly == true and s59.npEnemyNpcNameOnly == false,
		"np: the old toggles are gone and name-only keeps its old meaning")
	-- 13g) health text: five formats off one unit, per type
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npEnemyNpcEnabled = true
	E.Config.profile.npEnemyNpcNameOnly = false
	addUnit(100, { enemy = true, dist = 1, hp = 50, hpVal = 5000, hpMax = 10000 })
	E.Config.profile.npEnemyNpcHealthText = "percent"
	E.Nameplates.NpEnforceTick()
	ok(lastHpText == "50%", "np: percent format prints the percentage")
	local hpTextsB = hpTexts
	E.Config.profile.npEnemyNpcHealthText = "none"
	E.Nameplates.ApplyNameplatesSettings()
	ok(lastHpText == nil and hpTexts == hpTextsB + 1,
		"np: switching to none clears the text once")
	E.Config.profile.npEnemyNpcHealthText = "percent"
	E.Nameplates.ApplyNameplatesSettings()
	ok(lastHpText == "50%", "np: switching back re-writes it")

	-- 13i) low-health buckets repaint on the CROSSING, not on every tick
	E.Config.profile.npLowHealthPct, E.Config.profile.npCriticalHealthPct = 40, 20
	E.Nameplates.ApplyNameplatesSettings()
	local fcB = fillColors
	world[100].hp = 39; E.Nameplates.OnNpObjectsHealth({ 100 })
	world[100].hp = 38; E.Nameplates.OnNpObjectsHealth({ 100 })
	world[100].hp = 19; E.Nameplates.OnNpObjectsHealth({ 100 })
	ok(fillColors == fcB + 2,
		"np: two threshold crossings cost two colour calls, 39->38 costs none")
	ok(lastFill == E.Config.profile.colors.npHealthCrit,
		"np: below the critical threshold the fill turns critical")
	world[100].hp = 100; E.Nameplates.OnNpObjectsHealth({ 100 })
	ok(lastFill ~= E.Config.profile.colors.npHealthCrit,
		"np: healing back out of the bucket restores the relation colour")
	E.Config.profile.npLowHealthPct, E.Config.profile.npCriticalHealthPct = 0, 0
	E.Nameplates.ApplyNameplatesSettings()

	-- 13j) v60 -> v61 seeds the health-text keys, thresholds and colours
	local s60 = { version = 60, colors = {} }
	E.Config.MigrateSettings(s60)
	ok(s60.npEnemyNpcHealthText == "percent" and s60.npFriendlyNpcHealthText == "none"
		and s60.npLowHealthPct == 40 and s60.npCriticalHealthPct == 20
		and s60.npBackdropFromFill == false,
		"np: v60 gains the health-text defaults and thresholds")
	ok(type(s60.colors.npHealthLow) == "table"
		and type(s60.colors.npHealthCrit) == "table",
		"np: v60 gains the two threshold colours")
	-- 13k) cursor rim: the target outranks it, and losing the cursor clears it
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npHoverHighlight, E.Config.profile.npTargetHighlight = true, true
	addUnit(110, { enemy = true, dist = 1, hp = 100 })
	addUnit(111, { enemy = true, dist = 2, hp = 100 })
	E.Nameplates.NpEnforceTick()
	E.Nameplates.OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 110 })
	ok(marks[attached[110]] == "hover", "np: the cursor lights the rim it is over")
	ok(E.Nameplates.NpBoxWidth(110) == 110 + 2 * 120 and E.Nameplates.NpBoxWidth(300) - 300 == E.Nameplates.NpBoxWidth(60) - 60,
		"np: the plate's surface is the bar plus the same room for a long name on each side")
	E.Nameplates.OnNpUnderCursor({ state = "main_view_3d_none" })
	ok(marks[attached[110]] == nil, "np: leaving the unit clears the cursor rim")
	__targetId = 110
	E.Nameplates.NpOnTargetChanged()
	E.Nameplates.OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 110 })
	ok(marks[attached[110]] == "target",
		"np: hovering your own target keeps the target rim")
	local marksB = markCalls
	E.Nameplates.OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 110 })
	ok(markCalls == marksB, "np: the same hover twice costs no repaint")
	E.Nameplates.OnNpUnderCursor({ state = "interface" })
	__targetId = nil
	E.Nameplates.NpOnTargetChanged()

	-- 13l) dim: everything but the target fades, and the FILL stops carrying it.
	-- This used to be colour alpha, on the documented promise that SetFade does
	-- not cascade to children. On a scene-attached plate the game says
	-- otherwise, so the dim is one call on the plate now — and it reaches the
	-- name, which colour alpha never could.
	E.Config.profile.npDimOthers, E.Config.profile.npDimAlpha = true, 0.5
	__targetId = 111
	E.Nameplates.NpOnTargetChanged()
	-- Flipping the setting itself is what the config path does; plates created
	-- before it stay as they were painted until this repaint.
	E.Nameplates.ApplyNameplatesSettings()
	ok(fadeByH[attached[110]] == 0.5 and fadeByH[attached[111]] == 1,
		"np: non-targets fade while the target stays bright")
	ok(fillByH[attached[110]] and fillByH[attached[110]].a == 1,
		"np: ...and the fill colour no longer carries the dim")
	local fadeB = fadeCalls
	__targetId = 110
	E.Nameplates.NpOnTargetChanged()
	ok(fadeByH[attached[110]] == 1 and fadeByH[attached[111]] == 0.5,
		"np: switching targets hands the brightness over")
	ok(fadeCalls - fadeB == 2,
		"np: ...and costs exactly two fades, not one per plate")
	E.Config.profile.npDimOthers = false
	E.Nameplates.ApplyNameplatesSettings()
	ok(fadeByH[attached[110]] == 1 and fadeByH[attached[111]] == 1,
		"np: turning the dim off restores every plate")
	__targetId = nil
	E.Nameplates.NpOnTargetChanged()

	-- 13m) v61 -> v62 seeds the cursor rim, the dim and the rim thickness
	local s61 = { version = 61, colors = {} }
	E.Config.MigrateSettings(s61)
	ok(s61.npHoverHighlight == true and s61.npDimOthers == false
		and s61.npDimAlpha == 0.55 and s61.npTargetGlowSize == 2
		and type(s61.colors.npHoverBorder) == "table",
		"np: v61 gains the cursor rim, the dim pass and the rim thickness")
	-- 13n) elitness comes off the quality scale, critters sink
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npMaxCount = 2
	addUnit(120, { enemy = true, dist = 1, hp = 100 })
	addUnit(121, { enemy = true, dist = 2, hp = 100, quality = UNIT_QUALITY_CRITTER })
	addUnit(122, { enemy = true, dist = 9, hp = 100, quality = UNIT_QUALITY_RAID_ELITE })
	E.Nameplates.NpEnforceTick()
	ok(attached[122] ~= nil and attached[120] ~= nil and attached[121] == nil,
		"np: a raid elite outranks trash, a critter is dropped first")
	E.Config.profile.npMaxCount = 30

	-- 13o) a player never reaches the mob-only boss probe (it would throw)
	addUnit(123, { enemy = true, player = true, dist = 3, hp = 100 })
	E.Config.profile.npEnemyPlayerEnabled = true
	E.Nameplates.NpEnforceTick()
	ok(attached[123] ~= nil,
		"np: an enemy player is plated without touching the mob-only APIs")

	-- 13p) tapped: another player's mob greys out, and only mobs do
	E.Config.profile.npTappedColor = true
	world[120].tagged, world[120].taggedByMe = true, false
	E.Nameplates.OnNpTagChanged({ unitId = 120 })
	ok(fillByH[attached[120]]
		and fillByH[attached[120]].r == E.Config.profile.colors.npTapped.r
		and fillByH[attached[120]].g == E.Config.profile.colors.npTapped.g,
		"np: a mob tagged by someone else paints in the tapped colour")
	world[120].taggedByMe = true
	E.Nameplates.OnNpTagChanged({ unitId = 120 })
	ok(fillByH[attached[120]].r ~= E.Config.profile.colors.npTapped.r
		or fillByH[attached[120]].g ~= E.Config.profile.colors.npTapped.g,
		"np: your own tag is not a warning, the relation colour returns")
	world[123].tagged, world[123].taggedByMe = true, false
	E.Nameplates.OnNpTagChanged({ unitId = 123 })
	ok(fillByH[attached[123]] == nil
		or fillByH[attached[123]].r ~= E.Config.profile.colors.npTapped.r,
		"np: players are never painted as tapped")
	world[120].tagged, world[120].taggedByMe = false, false

	-- 13q) v62 -> v63 seeds the level line, the marks and the tapped colour
	local s62 = { version = 62, colors = {} }
	E.Config.MigrateSettings(s62)
	ok(s62.npShowLevel == true and s62.npQualityMark == true
		and s62.npLevelDiffColor == true and s62.npTappedColor == true
		and type(s62.colors.npTapped) == "table",
		"np: v62 gains the level line, the elite marks and the tapped colour")
	-- 13r) combat-only: peaceful mobs go, the target stays regardless
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npEnemyNpcEnabled, E.Config.profile.npTappedColor = true, false
	addUnit(130, { enemy = true, dist = 1, hp = 100 })
	addUnit(131, { enemy = true, dist = 2, hp = 100, combat = true })
	E.Nameplates.NpEnforceTick()
	E.Config.profile.npCombatOnly = true
	E.Nameplates.NpEnforceTick()
	ok(attached[131] ~= nil and attached[130] == nil,
		"np: combat-only keeps the fighting mob and drops the idle one")
	__targetId = 130
	E.Nameplates.NpOnTargetChanged()
	ok(attached[130] ~= nil, "np: the current target is exempt from combat-only")
	__targetId = nil
	E.Nameplates.NpOnTargetChanged()

	-- 13s) the combat event adds and removes without waiting for the tick
	world[130].combat = true
	E.Nameplates.OnNpCombatStatus({ objectId = 130, inCombat = true })
	ok(attached[130] ~= nil, "np: entering combat plates the unit immediately")
	world[130].combat = false
	E.Nameplates.OnNpCombatStatus({ objectId = 130, inCombat = false })
	ok(attached[130] == nil, "np: leaving combat drops the plate immediately")
	E.Config.profile.npCombatOnly = false
	E.Nameplates.NpEnforceTick()

	-- 13t) pets: friendly hidden, hostile kept by default
	addUnit(132, { friend = true, dist = 3, hp = 100, pet = true })
	addUnit(133, { enemy = true, dist = 4, hp = 100, pet = true })
	addUnit(134, { enemy = true, dist = 5, hp = 100, master = 133 })
	E.Config.profile.npFriendlyNpcEnabled = true
	E.Config.profile.npHideFriendlyPets = true
	E.Nameplates.NpEnforceTick()
	ok(attached[132] == nil and attached[133] ~= nil,
		"np: a friendly pet hides while the hostile one stays")
	E.Config.profile.npHideEnemyPets = true
	E.Nameplates.NpEnforceTick()
	ok(attached[133] == nil and attached[134] == nil,
		"np: hiding hostile pets also covers turrets, which answer GetFollowerMaster")
	E.Config.profile.npHideFriendlyPets, E.Config.profile.npHideEnemyPets = false, false
	E.Config.profile.npFriendlyNpcEnabled = false

	-- 13u) v63 -> v64 adds the three switches, all off
	local s63 = { version = 63, colors = {} }
	E.Config.MigrateSettings(s63)
	ok(s63.npCombatOnly == false and s63.npHideFriendlyPets == false
		and s63.npHideEnemyPets == false,
		"np: v63 gains the visibility switches without changing what is shown")
	-- 13v) current health with percent fallback, migration of legacy formats
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npEnemyNpcEnabled, E.Config.profile.npEnemyNpcNameOnly = true, false
	addUnit(140, { enemy = true, dist = 1, hp = 37 })    -- percent only, no value
	E.Config.profile.npEnemyNpcHealthText = "percent"
	E.Nameplates.NpEnforceTick()
	ok(lastHpText == "37%", "np: the percentage is what a plate can actually show")
	do
		local original = E.Config.profile
		E.Config.profile = E.Formatting.DeepCopy(original)
		E.Config.profile.npEnemyNpcHealthText = "current"
		E.Nameplates.ApplyNameplatesSettings()
		ok(lastHpText == "37%", "np: exact health falls back to percent")
		world[140].hpVal = 375
		E.Nameplates.OnNpObjectsHealth({140})
		ok(lastHpText == "375", "np: when available an exact value replaces fallback without a change in percent")
		world[140].hpVal = nil
		E.Config.profile.npEnemyNpcRange = 20
		world[140].dist = 25
		E.Nameplates.NpEnforceTick()
		ok(not attached[140], "np: per-type range supersedes the global distance")
		world[140].dist = 1
		local oldPlayer = E.UnitEvents.roleUnit.player
		E.UnitEvents.roleUnit.player = 42
		world[42] = {friend=true, player=true, hp=93}
		E.Config.profile.npPersonal, E.Config.profile.npFriendlyPlayerEnabled = true, false
		E.Nameplates.ApplyNameplatesSettings()
		ok(attached[42] and not nameOnlyH[attached[42]], "np: avatar missing from unit list uses a personal full bar")
		E.Config.profile.npPersonal, E.Config.profile.npFriendlyPlayerEnabled = false, true
		E.Config.profile.npInjured, E.Config.profile.npFriendlyPlayerNameOnly = true, true
		addUnit(141, {friend=true,player=true,hp=100,dist=2})
		E.Nameplates.ApplyNameplatesSettings()
		ok(not attached[42] and nameOnlyH[attached[141]], "np: healthy ally starts with name only")
		world[141].hp = 70
		E.Nameplates.OnNpObjectsHealth({141})
		ok(not nameOnlyH[attached[141]] and hpByH[attached[141]] == 70, "np: ally injury reveals health on the event")
		world[141].hp = 100
		E.Nameplates.OnNpObjectsHealth({141})
		ok(nameOnlyH[attached[141]], "np: fully healed ally returns to name only")
		local oldScreen, oldProjection = E.Widgets.AceScreenSize, object.GetInstantProjectedInfo
		E.Widgets.AceScreenSize = function() return 1920,1080 end
		object.GetInstantProjectedInfo = function() return {posX=0.1,posY=0.1,canProject=true} end
		E.Config.profile.npReduceOverlap, E.Config.profile.npDimOthers = true, false
		E.Nameplates.ApplyNameplatesSettings()
		ok(fadeByH[attached[140]] == 1 and fadeByH[attached[141]] == 0.25, "np: lower-priority neighbour dims on overlap")
		object.GetInstantProjectedInfo = function() return nil end
		E.Nameplates.NpEnforceTick()
		ok(fadeByH[attached[141]] == 1, "np: missing projection cannot leave a neighbour dimmed")
		E.Widgets.AceScreenSize, object.GetInstantProjectedInfo = oldScreen, oldProjection
		world[42], E.UnitEvents.roleUnit.player = nil, oldPlayer
		dropUnit(141)
		E.Config.profile = original
		E.Nameplates.ApplyNameplatesSettings()
	end
	local s65 = { version = 65, colors = {}, npEnemyNpcHealthText = "current_max",
		npFriendlyNpcHealthText = "deficit", npNeutralNpcHealthText = "none" }
	E.Config.MigrateSettings(s65)
	ok(s65.npEnemyNpcHealthText == "percent" and s65.npFriendlyNpcHealthText == "percent"
		and s65.npNeutralNpcHealthText == "none",
		"np: v65 rewrites the formats the client cannot honour, leaving none alone")

	-- 13w) toggling name-only brings the health text back (in-game regression)
	E.Config.profile.npEnemyNpcHealthText = "percent"
	E.Nameplates.ApplyNameplatesSettings()
	E.Config.profile.npEnemyNpcNameOnly = true
	E.Nameplates.ApplyNameplatesSettings()
	local textsB = hpTexts
	E.Config.profile.npEnemyNpcNameOnly = false
	E.Nameplates.ApplyNameplatesSettings()
	ok(hpTexts > textsB and lastHpText == "37%",
		"np: leaving name-only re-writes the health text instead of leaving it hidden")

	-- 13x) interaction marker: texture first, then the quest buckets, then services
	E.Config.profile.npShowQuestMark = true
	world[140].overtipTex = "specialTex"
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.tex == "specialTex" and lastMark.glyph == nil,
		"np: an engine overtip texture wins over any computed glyph")
	world[140].overtipTex = nil
	__questInfos[11] = { type = QUEST_TYPE_SOLO }
	__questInfos[12] = { type = QUEST_TYPE_SOLO }
	__questInfos[13] = { type = QUEST_TYPE_SOLO }
	world[140].quests = { readyToGive = 11 }
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "!" and lastMark.css == "ColorYellow",
		"np: a quest ready to give shows the take-it mark")
	world[140].quests = { readyToGive = 11, readyToAccept = 12 }
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "?",
		"np: hand-it-in outranks take-it, as the stock UI does")
	world[140].quests = { soonToGive = 13 }
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "!" and lastMark.css == "ColorGray60",
		"np: a quest that is not offered yet is the dimmed mark")
	-- The client's Progress art is a fully transparent texture: the stock UI
	-- shows nothing for a quest you are still running, so neither do we.
	world[140].quests = { soonToAccept = 13 }
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == nil and lastMark.tex == nil,
		"np: a quest still in progress carries no mark, like the stock UI")
	world[140].quests, world[140].teleport = nil, true
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(lastMark and lastMark.glyph == "*",
		"np: a teleport master gets the portal mark from the interactor flags")
	world[140].teleport = nil
	world[140].quests = { readyToGive = 11 }
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	local paintsB = markPaints
	E.Nameplates.OnNpQuestMark({ objectId = 140 })
	ok(markPaints == paintsB, "np: an unchanged marker costs no repaint")
	E.Config.profile.npShowQuestMark = false
	E.Nameplates.ApplyNameplatesSettings()
	ok(lastMark and lastMark.tex == nil and lastMark.glyph == nil,
		"np: turning the marker off clears it")
	E.Config.profile.npShowQuestMark = true

	-- 13y) v64 -> v65 turns the marker on for existing profiles
	local s64 = { version = 64, colors = {} }
	E.Config.MigrateSettings(s64)
	ok(s64.npShowQuestMark == true,
		"np: v64 gains the interaction marker, on by default")
	-- 13z) marker-only plates: a unit whose profile is off still shows its mark
	-- once we have taken the stock overtip layer away
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npFriendlyNpcEnabled = false
	E.Config.profile.npShowQuestMark, E.Config.profile.npHideStockOvertips = true, true
	addUnit(150, { friend = true, dist = 2, hp = 100 })                    -- plain
	__questInfos[21] = { type = QUEST_TYPE_SOLO }
	addUnit(151, { friend = true, dist = 3, hp = 100, quests = { readyToGive = 21 } } )
	E.Nameplates.NpEnforceTick()
	ok(attached[151] ~= nil and attached[150] == nil,
		"np: a quest giver gets a plate even with its profile off, a plain NPC does not")
	ok(markOnlyH[attached[151]] == true,
		"np: that plate is marker-only — no name, no bar")
	E.Config.profile.npHideStockOvertips = false
	E.Nameplates.OnNpZoneChanged()
	E.Nameplates.NpEnforceTick()
	ok(attached[151] == nil,
		"np: with the stock layer left alone the marker-only plate is not ours to draw")
	E.Config.profile.npHideStockOvertips = true

	-- 13za) a marker-only plate never evicts a real one
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npMaxCount = 1
	E.Config.profile.npEnemyNpcEnabled = true
	addUnit(152, { enemy = true, dist = 9, hp = 100 })
	E.Nameplates.NpEnforceTick()
	ok(attached[152] ~= nil and attached[151] == nil,
		"np: the real plate wins the last slot over the courtesy marker")
	E.Config.profile.npMaxCount = 30
	E.Config.profile.npFriendlyNpcEnabled = false
	-- 13zb) service marks: real map-marker art where the zone names it, glyph
	-- where it does not, and a vendor never earns a plate of its own
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npFriendlyNpcEnabled = false
	E.Config.profile.npShowQuestMark, E.Config.profile.npHideStockOvertips = true, true
	addUnit(160, { friend = true, dist = 2, hp = 100, mailbox = true })
	addUnit(161, { friend = true, dist = 3, hp = 100, teleport = true })
	addUnit(162, { friend = true, dist = 4, hp = 100, vendor = true })
	E.Nameplates.NpEnforceTick()
	ok(attached[160] ~= nil and attached[161] ~= nil,
		"np: a postman and a teleport master earn a courtesy plate")
	ok(attached[162] == nil,
		"np: a plain vendor does not — cities are full of them")
	ok(markByH[attached[160]] and markByH[attached[160]].tex == "postTex",
		"np: the postman wears the map marker art, not a glyph")
	ok(markByH[attached[161]] and markByH[attached[161]].tex == nil
		and markByH[attached[161]].glyph == "*"
		and markByH[attached[161]].css == "ColorBlue",
		"np: an unnamed marker type leaves the teleport master on the blue glyph")
	-- 13zc) quest flavour rides the glyph colour until the stock icons arrive
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	E.Config.profile.npEnemyNpcEnabled, E.Config.profile.npEnemyNpcNameOnly = true, false
	E.Config.profile.npShowQuestMark = true
	__questInfos[30] = { type = QUEST_TYPE_SOLO }
	__questInfos[31] = { type = QUEST_TYPE_PARTY }
	__questInfos[32] = { type = QUEST_TYPE_SOLO, isRepeatable = true }
	__questInfos[33] = { type = QUEST_TYPE_SOLO, isLowPriority = true }
	__questInfos[34] = { type = QUEST_TYPE_SOLO, isInSecretSequence = true }
	addUnit(170, { enemy = true, dist = 1, hp = 100, quests = { readyToGive = 30 } })
	E.Nameplates.NpEnforceTick()
	local function flavour(qid)
		world[170].quests = { readyToGive = qid }
		E.Nameplates.OnNpQuestMark({ objectId = 170 })
		return markByH[attached[170]] and markByH[attached[170]].css
	end
	ok(flavour(30) == "ColorYellow", "np: a plain quest keeps the yellow mark")
	ok(flavour(31) == "ColorCian", "np: a group quest is told apart by colour")
	ok(flavour(32) == "ColorGreen", "np: a repeatable one too")
	ok(flavour(33) == "ColorGray60", "np: a second-rate quest is dimmed")
	-- Measured in game: hub NPCs hand out quests flagged low-priority AND
	-- repeatable at once, so second-rate must lose to every other flavour or it
	-- paints the whole hub grey.
	__questInfos[35] = { type = QUEST_TYPE_PARTY, isRepeatable = true, isLowPriority = true }
	ok(flavour(35) == "ColorCian",
		"np: group beats the second-rate flag when a quest carries both")
	__questInfos[36] = { type = QUEST_TYPE_SOLO, isRepeatable = true, isLowPriority = true }
	ok(flavour(36) == "ColorGreen", "np: repeatable beats it too")
	ok(flavour(34) == "ColorMagenta", "np: a secret-line quest stands out")

	-- 13zd) the stock icon NAME, by the client's own rules
	-- (avatar.GetQuestIconName in ScriptQuestBookExtension.lua)
	__questInfos[40] = { type = QUEST_TYPE_SOLO }
	__questInfos[41] = { type = QUEST_TYPE_PARTY }
	__questInfos[42] = { type = QUEST_TYPE_MINI_RAID }
	__questInfos[43] = { type = QUEST_TYPE_SOLO, isLowPriority = true }
	__questInfos[44] = { type = QUEST_TYPE_RAID, isSecret = true, isLowPriority = true }
	__questInfos[45] = { type = QUEST_TYPE_PARTY, isRepeatable = true }
	__questInfos[46] = { type = QUEST_TYPE_SOLO, isNextQuestFinder = true,
		isLowPriority = true }
	ok(E.Nameplates.NpQuestIconName(40) == "QuestHighSoloCommon", "np: a plain solo quest names the gold scroll")
	ok(E.Nameplates.NpQuestIconName(41) == "QuestHighPartyCommon", "np: a party quest names the party scroll")
	ok(E.Nameplates.NpQuestIconName(42) == "QuestHighRaidCommon", "np: a mini-raid counts as raid")
	ok(E.Nameplates.NpQuestIconName(43) == "QuestLowSoloCommon", "np: a second-rate quest names the pale scroll")
	ok(E.Nameplates.NpQuestIconName(44) == "QuestHighRaidSecret",
		"np: a world secret is High even when the quest is flagged second-rate")
	ok(E.Nameplates.NpQuestIconName(45) == "QuestLowPartyRepeatable",
		"np: repeatable forces Low, as it does in the client")
	ok(E.Nameplates.NpQuestIconName(46) == "QuestHighSoloCommon",
		"np: the next-quest finder is High and plain")
	ok(E.Nameplates.NpQuestIconName(40, "done") == "QuestDone", "np: a finished quest is the tick")
	ok(E.Nameplates.NpQuestIconName(41, "unavailable") == "QuestHighUnavailable",
		"np: an unavailable quest drops its participants from the name")
	ok(E.Nameplates.NpQuestIconName(41, "progress") == "QuestHighProgress",
		"np: so does one in progress")
	ok(E.Nameplates.NpQuestIconName(99) == nil, "np: an unknown quest names nothing")
	__currentQuest = 40
	ok(E.Nameplates.NpQuestIconName(40) == "QuestHighCurrent", "np: the tracked quest wears the target ring")
	ok(E.Nameplates.NpQuestIconName(40, nil, true) == "QuestHighSoloCommon",
		"np: ...unless the caller asks to ignore that")
	ok(E.Nameplates.NpQuestIconName(40, "done") == "QuestDoneCurrent",
		"np: a tracked quest ready to hand in is the tracked tick")
	__currentQuest = nil
	-- Several quests at once: the client's sysQuestgiverIconPriority decides
	ok(E.Nameplates.NpPickQuestIcon({ [0] = 43, [1] = 41, [2] = 40 }) == "QuestHighPartyCommon",
		"np: among several quests the highest-ranked icon wins")
	ok(E.Nameplates.NpPickQuestIcon({ [0] = 43 }) == "QuestLowSoloCommon",
		"np: one quest answers with its own icon")
	ok(E.Nameplates.NpPickQuestIcon(nil) == nil, "np: an empty bucket answers nothing")

	-- 13ze) stock art: the mark takes the client's own texture when the client
	-- publishes its lists, and never copies anything into the addon
	for id in pairs(world) do dropUnit(id) end
	__texGroups.QuestIcons = { QuestHighSoloCommon = true, QuestDone = true,
		QuestHighSoloSecret = true }
	__texGroups.OvertipMarks = { MarkTrader = true, MarkTeleporter = true }
	__texGroupErrors = 0
	E.Nameplates.OnNpZoneChanged()          -- drops the resolver cache, so the sweep re-runs
	E.Config.profile.npEnemyNpcEnabled, E.Config.profile.npShowQuestMark = true, true
	addUnit(180, { enemy = true, dist = 1, hp = 100, quests = { readyToGive = 40 } })
	E.Nameplates.NpEnforceTick()
	ok(markByH[attached[180]] and markByH[attached[180]].tex == "QuestIcons/QuestHighSoloCommon",
		"np: a quest giver wears the client's own scroll")
	world[180].quests = { readyToAccept = 40 }
	E.Nameplates.OnNpQuestMark({ objectId = 180 })
	ok(markByH[attached[180]].tex == "QuestIcons/QuestDone",
		"np: handing one in wears the client's own tick")
	-- A name the client's list does not carry falls back to the glyph, and the
	-- flavour survives in its colour
	world[180].quests = { readyToGive = 41 }
	E.Nameplates.OnNpQuestMark({ objectId = 180 })
	ok(markByH[attached[180]].tex == nil and markByH[attached[180]].glyph == "!"
		and markByH[attached[180]].css == "ColorCian",
		"np: a missing texture falls back to the glyph, flavour intact")
	-- The client's own resolver wins when the addon state has it
	avatar.GetInteractorQuestIconLayers = function()
		return { listName = "QuestIcons", iconName = "QuestHighSoloCommon",
			iconFrontName = "QuestDone", outlineName = "QuestOutline" }
	end
	E.Nameplates.OnNpQuestMark({ objectId = 180 })
	ok(markByH[attached[180]].tex == "QuestIcons/QuestDone",
		"np: the client's own icon layers win, front icon first")
	avatar.GetInteractorQuestIconLayers = nil
	-- Services: the stock mark, and the vendor still never earns a plate
	addUnit(181, { enemy = true, dist = 2, hp = 100, vendor = true })
	E.Nameplates.NpEnforceTick()
	ok(markByH[attached[181]] and markByH[attached[181]].tex == "OvertipMarks/MarkTrader",
		"np: a vendor wears the client's money bag instead of a clipped $")
	ok(__texGroupErrors == 0,
		"np: every group lookup passes optional=true, so a miss is not an engine error")
	__texGroups.QuestIcons, __texGroups.OvertipMarks = nil, nil
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()

	-- 13zf) the plate budget is clamped to the pool ceiling
	E.Config.profile.npMaxCount = 30
	ok(E.Nameplates.NpCap() == 30, "np: the configured budget is used as it stands")
	E.Config.profile.npMaxCount = 5000
	ok(E.Nameplates.NpCap() == 100, "np: a foreign profile cannot ask for more plates than the pool holds")
	E.Config.profile.npMaxCount = nil
	ok(E.Nameplates.NpCap() == 100, "np: a missing budget falls back to the ceiling")
	E.Config.profile.npMaxCount = 100
	-- 13zg) v66 -> v67 raises the old budget, but not a deliberate one
	local s66 = { version = 66, colors = {}, npMaxCount = 30 }
	E.Config.MigrateSettings(s66)
	ok(s66.npMaxCount == 100, "np: v66 raises the old 30-plate budget")
	local s66b = { version = 66, colors = {}, npMaxCount = 15 }
	E.Config.MigrateSettings(s66b)
	ok(s66b.npMaxCount == 15, "np: a budget someone lowered on purpose is left alone")

	-- 13zi) the shipped mark set covers every name the resolver can compute.
	-- The art is carried by the addon (the client keeps its lists to itself), so
	-- a combination nobody thought to extract would show up in game as a unit
	-- with no mark and nowhere else. Read the published group and walk the
	-- matrix the client's rules can produce.
	do
		local f = io.open("src/ModernUI/Widgets/Nameplates/Texture/"
			.. "StockMarks.(UIRelatedTextures).xdb", "r")
		ok(f ~= nil, "marks: the addon publishes a texture group")
		local shipped = {}
		if f then
			for name in f:read("*a"):gmatch("<name>([^<]+)</name>") do
				shipped[name] = true
			end
			f:close()
		end
		local missing, checked = {}, 0
		local qid = 900
		for _, t in ipairs({ QUEST_TYPE_SOLO, QUEST_TYPE_PARTY, QUEST_TYPE_RAID,
				QUEST_TYPE_MINI_RAID }) do
			for _, flavour in ipairs({ {}, { isSecret = true },
					{ isInSecretSequence = true }, { isRepeatable = true },
					{ isLowPriority = true }, { isNextQuestFinder = true },
					{ isRepeatable = true, isLowPriority = true } }) do
				qid = qid + 1
				local info = { type = t }
				for k, v in pairs(flavour) do info[k] = v end
				__questInfos[qid] = info
				-- the three states a giver can put a quest in, plus "tracked"
				for _, state in ipairs({ "none", "done", "unavailable" }) do
					local name = E.Nameplates.NpQuestIconName(qid, state ~= "none" and state or nil)
					checked = checked + 1
					if name and not shipped[name] then missing[name] = true end
				end
				__currentQuest = qid
				local cur = E.Nameplates.NpQuestIconName(qid)
				if cur and not shipped[cur] then missing[cur] = true end
				__currentQuest = nil
			end
		end
		local names = {}
		for n in pairs(missing) do names[#names + 1] = n end
		table.sort(names)
		ok(#names == 0 and checked > 80,
			"marks: every computable quest icon is shipped (" .. checked
			.. " combinations, missing: " .. table.concat(names, " ") .. ")")
		-- ...and one per service flag the mark pipeline reads
		local svcMissing = {}
		for _, n in ipairs({ "MarkTeleporter", "MarkMail", "MarkAuction",
				"MarkSafe", "MarkTrainer", "MarkRemort", "MarkCurrencyExchanger",
				"MarkChangeRoom", "MarkRewardsExchange", "MarkMug", "MarkTrader" }) do
			if not shipped[n] then svcMissing[#svcMissing + 1] = n end
		end
		ok(#svcMissing == 0,
			"marks: every service mark is shipped (missing: "
			.. table.concat(svcMissing, " ") .. ")")
	end

	-- 13zh) SetList releases before it acquires. With a fixed pool the other
	-- order peaks at |old ∪ new| and starves the factory: measured in game, a
	-- city at 92 of 100 plates logged 49 refusals, each a unit left nameless.
	do
		local POOL = 4
		local live, pool, refused = 0, {}, 0
		local r = E.Roster.MakeRoster(
			function(id)
				if #pool > 0 then return table.remove(pool) end
				if live >= POOL then refused = refused + 1; return nil end
				live = live + 1
				return { id = id }
			end,
			function(w) pool[#pool + 1] = w end)
		r:SetList({ 1, 2, 3, 4 })
		ok(r:Count() == 4 and refused == 0, "roster: a full set fills the pool exactly")
		r:SetList({ 5, 6, 7, 8 })
		ok(r:Count() == 4 and refused == 0,
			"roster: swapping the whole set reuses the released widgets, none refused")
		r:SetList({ 7, 8, 9, 10 })
		ok(r:Get(9) ~= nil and r:Get(10) ~= nil and r:Get(5) == nil and refused == 0,
			"roster: a half-churned set keeps the survivors and still finds widgets")
		-- Count is a kept number now, not a walk: it must follow every path
		r:Remove(7)
		local afterRemove = r:Count()
		r:Remove(7)
		local afterMiss = r:Count()
		r:RemoveAll()
		local afterAll = r:Count()
		r:Add(1); r:Add(1)
		ok(afterRemove == 3 and afterMiss == 3 and afterAll == 0 and r:Count() == 1,
			"roster: Count follows Remove, a missed Remove, RemoveAll and a repeated Add")
	end
	-- 17) geometry reaches the layout as ARGUMENTS, and changing it no longer
	-- costs the pool. AddWidget3D fixes a plate's scene size once, so until
	-- SetWidget3DSize was proven the only way to re-size was npDestroyPlates()
	-- plus a rebuild — every plate in sight blinking on each slider step.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10
		addUnit(60, { enemy = true, dist = 5, hp = 100 })
		addUnit(61, { enemy = true, dist = 6, hp = 100 })
		E.Nameplates.NpEnforceTick()
		local h60 = attached[60]
		local mBase, dBase = made, destroyed
		ok(h60 ~= nil and layoutByH[h60] ~= nil, "np: a fresh plate is laid out")
		ok(layoutByH[h60].w == E.Config.profile.npEnemyNpcWidth
			and layoutByH[h60].barH == E.Config.profile.npEnemyNpcBarHeight,
			"np: the layout is handed its geometry, it does not read it")

		E.Config.profile.npEnemyNpcWidth, E.Config.profile.npEnemyNpcBarHeight = 160, 20
		E.Nameplates.ApplyNameplatesSettings()
		ok(layoutByH[h60].w == 160 and layoutByH[h60].barH == 20,
			"np: a geometry change reaches the live plates")
		ok(destroyed == dBase, "np: ...without destroying a single plate")
		ok(made == mBase, "np: ...and without building a new one")
		ok(attached[60] == h60 and attached[61] ~= nil,
			"np: the plates keep their units across a geometry change")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 18) npGeomFor is the single resolver: per-type size, the target and boss
	-- scales on top of it, and clamps because these numbers ride in shared
	-- profiles the way npMaxCount does.
	do
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npEnemyNpcWidth,    E.Config.profile.npEnemyNpcBarHeight    = 120, 10
		E.Config.profile.npFriendlyNpcWidth, E.Config.profile.npFriendlyNpcBarHeight = 80, 8
		E.Config.profile.npTargetScale, E.Config.profile.npBossScale = 1.5, 2

		local w, bh = E.Nameplates.NpGeomFor("ENEMY_NPC", false, false)
		ok(w == 120 and bh == 10, "npGeomFor: a plain plate is its type's size")
		w = E.Nameplates.NpGeomFor("FRIENDLY_NPC", false, false)
		ok(w == 80, "npGeomFor: each type carries its own width")
		w, bh = E.Nameplates.NpGeomFor("ENEMY_NPC", true, false)
		ok(w == 180 and bh == 15, "npGeomFor: the target scale grows both axes")
		w = E.Nameplates.NpGeomFor("ENEMY_NPC", false, true)
		ok(w == 240, "npGeomFor: a boss grows on its own")
		w = E.Nameplates.NpGeomFor("ENEMY_NPC", true, true)
		ok(w == 300, "npGeomFor: a boss you are targeting gets both scales")

		E.Config.profile.npEnemyNpcWidth, E.Config.profile.npEnemyNpcBarHeight = 200, 40
		w, bh = E.Nameplates.NpGeomFor("ENEMY_NPC", true, true)
		ok(w == 300 and bh == 48,
			"npGeomFor: a shared profile cannot hand us a plate wider than the clamp")
		E.Config.profile.npEnemyNpcWidth = 10
		E.Config.profile.npTargetScale, E.Config.profile.npBossScale = 1, 1
		w = E.Nameplates.NpGeomFor("ENEMY_NPC", false, false)
		ok(w == 60, "npGeomFor: ...nor one too small to read")

		-- Taking a target re-lays exactly the two plates whose scale changed.
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount, E.Config.profile.npTargetScale = 10, 1.5
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		addUnit(70, { enemy = true, dist = 5, hp = 100 })
		addUnit(71, { enemy = true, dist = 6, hp = 100 })
		__targetId = nil
		E.Nameplates.NpEnforceTick()
		local h70, h71 = attached[70], attached[71]
		local plainW = layoutByH[h70].w
		__targetId = 70
		E.Nameplates.NpOnTargetChanged()
		ok(layoutByH[h70].w > plainW, "np: taking a target grows its plate")
		ok(layoutByH[h71].w == plainW, "np: ...and leaves everyone else alone")
		__targetId = 71
		E.Nameplates.NpOnTargetChanged()
		ok(layoutByH[h70].w == plainW and layoutByH[h71].w > plainW,
			"np: switching targets hands the scale over")
		__targetId = nil
		E.Nameplates.NpOnTargetChanged()

		local ids3 = {}
		for id in pairs(world) do ids3[#ids3 + 1] = id end
		for _, id in ipairs(ids3) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 19) migration [67]: geometry goes per type, carrying whatever the profile
	-- had, and the old global keys must leave the profile AND the defaults —
	-- AceDB's defaults metatable would hand a deleted key straight back.
	do
		local s = { version = 67, npWidth = 150, npBarHeight = 18 }
		E.Config.MigrateSettings(s)
		ok(s.version == E.Config.CURRENT_SETTINGS_VERSION,
			"settings: [67] runs to the current version")
		ok(s.npEnemyNpcWidth == 150 and s.npFriendlyPlayerWidth == 150
			and s.npNeutralNpcBarHeight == 18,
			"settings: [67] spreads the old geometry to every type")
		ok(s.npWidth == nil and s.npBarHeight == nil,
			"settings: [67] retires the global geometry keys")
		ok(E.Config.schema.defaults.npWidth == nil and E.Config.schema.defaults.npBarHeight == nil,
			"settings: the retired keys are gone from the defaults too")
		ok(s.npTargetScale == 1.15 and s.npBossScale == 1.25,
			"settings: [67] seeds the target and boss scales")
		ok(s.npFadeIn == true, "settings: [68] seeds the fade-in switch")
	end

	-- 20) fade-in is a switch, and the dim now reaches plates that have no bar
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10
		__targetId = nil

		E.Config.profile.npFadeIn = false
		local fiB = fadeInCalls
		addUnit(80, { enemy = true, dist = 3, hp = 100 })
		E.Nameplates.NpEnforceTick()
		ok(fadeInCalls == fiB and fadeByH[attached[80]] == 1,
			"np: with the fade-in off a new plate is simply set to its brightness")

		E.Config.profile.npFadeIn = true
		addUnit(81, { enemy = true, dist = 4, hp = 100 })
		E.Nameplates.NpEnforceTick()
		ok(fadeInCalls == fiB + 1, "np: with it on the new plate fades in")

		-- A name-only plate has no bar to tint, so under the old colour dim it
		-- stayed at full brightness — the loudest thing left in a crowd.
		E.Config.profile.npFriendlyNpcEnabled = true
		E.Config.profile.npFriendlyNpcNameOnly = true
		E.Config.profile.npDimOthers, E.Config.profile.npDimAlpha = true, 0.4
		addUnit(82, { friend = true, dist = 2, hp = 100 })
		E.Nameplates.NpEnforceTick()
		E.Nameplates.ApplyNameplatesSettings()
		ok(attached[82] ~= nil and nameOnlyH[attached[82]] == true,
			"np: the friendly NPC is plated name-only")
		ok(fadeByH[attached[82]] == 0.4,
			"np: a name-only plate dims too, which colour alpha could never do")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 21) cutaway: damage leaves a tail, healing does not, and the tail never
	-- rides a pooled plate onto the next unit
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount, E.Config.profile.npCutaway, E.Config.profile.npCutawayMs = 10, true, 300
		__targetId = nil

		addUnit(90, { enemy = true, dist = 3, hp = 100 })
		E.Nameplates.NpEnforceTick()
		local cB = cutCalls
		ok(cutCalls == cB, "np: a plate's first paint leaves no tail")

		world[90].hp = 70
		E.Nameplates.OnNpObjectsHealth({ 90 })
		ok(cutCalls == cB + 1 and lastCut.from == 100 and lastCut.to == 70
			and lastCut.ms == 300,
			"np: damage hands the tail the span it just lost")

		world[90].hp = 85
		E.Nameplates.OnNpObjectsHealth({ 90 })
		ok(cutCalls == cB + 1, "np: healing leaves no tail")

		E.Config.profile.npCutaway = false
		world[90].hp = 40
		E.Nameplates.OnNpObjectsHealth({ 90 })
		ok(cutCalls == cB + 1, "np: the switch off means not a single call")
		E.Config.profile.npCutaway = true

		-- A pooled plate arrives with a fresh record, so the new unit's FIRST
		-- health reading is a baseline and not a 100-to-whatever plunge. (The
		-- other half of this — the widget arriving without a live effect still
		-- running on it — is ops.detach's job and only the game can show it.)
		local h90 = attached[90]
		E.Nameplates.OnNpUnitsChanged({ despawned = { 90 } })
		dropUnit(90)
		addUnit(91, { enemy = true, dist = 3, hp = 60 })
		E.Nameplates.OnNpUnitsChanged({ spawned = { 91 } })
		E.Nameplates.NpEnforceTick()
		ok(attached[91] == h90 and h90 ~= nil, "np: the next unit gets the released plate")
		local cC = cutCalls
		ok(cutCalls == cC,
			"np: ...and arriving at 60% is a baseline, not a 40-point hit")
		world[91].hp = 50
		E.Nameplates.OnNpObjectsHealth({ 91 })
		ok(cutCalls == cC + 1 and lastCut.from == 60 and lastCut.to == 50,
			"np: real damage on the reused plate still leaves its tail")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 22) migration [69] seeds the cutaway switch, its duration and its colour
	do
		local s = { version = 69, colors = {} }
		E.Config.MigrateSettings(s)
		ok(s.npCutaway == true and s.npCutawayMs == 400,
			"settings: [69] seeds the cutaway")
		ok(s.colors.npCutaway ~= nil
			and s.colors.npCutaway ~= E.Config.schema.defaults.colors.npCutaway,
			"settings: [69] copies the colour rather than sharing the default table")
	end

	-- 23) ersatz threat: only the wrong state is painted, players are never
	-- asked, and the colour cannot knock the health bucket off the bar
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount, E.Config.profile.npThreat = 10, true
		E.Config.profile.npEnemyPlayerEnabled = true
		__targetId = nil
		local ME = 42  -- avatar.GetId in this harness

		addUnit(100, { enemy = true, dist = 3, hp = 100, hitting = ME })
		addUnit(101, { enemy = true, dist = 4, hp = 100, hitting = 999 })
		addUnit(102, { enemy = true, dist = 5, hp = 100 })  -- hitting nobody
		E.Nameplates.NpEnforceTick()
		local BAD = E.Config.schema.defaults.colors.npThreatBad
		local GOOD = E.Config.schema.defaults.colors.npThreatGood
		local function isCol(h, c)
			local f = fillByH[h]
			return f ~= nil and c ~= nil and f.r == c.r and f.g == c.g and f.b == c.b
		end
		ok(isCol(attached[100], BAD),
			"np: as a damage dealer, the mob that came for you is marked")
		ok(not isCol(attached[101], BAD) and not isCol(attached[101], GOOD),
			"np: the mob hitting someone else is left alone")
		ok(not isCol(attached[102], BAD),
			"np: a mob hitting nobody is left alone")

		-- Unchanged state must not cost a repaint: this runs every second on
		-- every plate in a fight.
		local fcB = fillColors
		E.Nameplates.NpEnforceTick()
		ok(fillColors == fcB, "np: a threat state that did not change costs nothing")

		world[101].hitting = ME
		E.Nameplates.NpEnforceTick()
		ok(isCol(attached[101], BAD), "np: the mob switching to you repaints")

		E.Config.profile.npThreatTank = true
		world[100].hitting, world[101].hitting = ME, 999
		E.Nameplates.NpResetAll(); E.Nameplates.NpEnforceTick()
		ok(isCol(attached[100], GOOD),
			"np: in tank mode the mob on you is the good one")
		ok(isCol(attached[101], BAD),
			"np: ...and the one that walked off is the problem")
		E.Config.profile.npThreatTank = false

		-- A player plate must never reach GetPrimaryTarget: the mock throws.
		E.Nameplates.NpResetAll()
		addUnit(103, { enemy = true, player = true, dist = 2, hp = 100 })
		E.Nameplates.NpEnforceTick()
		ok(attached[103] ~= nil, "np: the enemy player is plated")

		-- Off means no engine call at all, not just no paint.
		E.Config.profile.npThreat = false
		E.Nameplates.ApplyNameplatesSettings()
		ok(not isCol(attached[100], BAD), "np: disabling threat clears assigned plate colours")
		E.Nameplates.NpResetAll(); E.Nameplates.NpEnforceTick()
		local pcB = __primaryCalls
		E.Nameplates.NpEnforceTick()
		ok(__primaryCalls == pcB, "np: with threat off nothing is asked")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 25) the box is only as tall as what it carries. A name-only plate used to
	-- reserve the debuff row, the bar band and the cast strip and show none of
	-- them, which left the name floating well above the head; the 3D bind point
	-- holds the BOTTOM edge, so a shorter box sits back down on the unit.
	do
		local full = E.Nameplates.NpBoxHeight(12, false, false)
		local named = E.Nameplates.NpBoxHeight(12, true, false)
		local marked = E.Nameplates.NpBoxHeight(12, true, true)
		ok(full > named and named > 0, "npBoxHeight: a name-only box is shorter")
		ok(marked ~= full and marked > 0, "npBoxHeight: a marker-only box is its icon")
		ok(E.Nameplates.NpBoxHeight(20, false, false) - full == 8,
			"npBoxHeight: a taller bar makes a taller box, one for one")
		ok(E.Nameplates.NpBoxHeight(12, true, true) == E.Nameplates.NpBoxHeight(20, true, true),
			"npBoxHeight: a trimmed box does not care about the bar height")
		-- the debuff row is as tall as the user's icons
		local savedIcon = E.Config.profile.npDebuffSize
		E.Config.profile.npDebuffSize = 24
		ok(E.Nameplates.NpBoxHeight(12, false, false) - full == 8 and E.Nameplates.NpDebuffRowH() == 26,
			"npDebuffSize: bigger icons make a taller row and a taller box, one for one")
		ok(E.Nameplates.NpBoxHeight(12, true, false) == named,
			"npDebuffSize: a name-only box has no debuff row to grow")
		E.Config.profile.npDebuffSize = nil
		ok(E.Nameplates.NpBoxHeight(12, false, false) == full, "npDebuffSize: unset reads as the 16 px default")
		E.Config.profile.npDebuffSize = savedIcon

		-- ...and the live path actually asks for it
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10
		E.Config.profile.npFriendlyNpcEnabled, E.Config.profile.npFriendlyNpcNameOnly = true, true
		addUnit(120, { enemy = true, dist = 3, hp = 100 })
		addUnit(121, { friend = true, dist = 4, hp = 100 })
		E.Nameplates.NpEnforceTick()
		ok(layoutByH[attached[120]].nameOnly == false
			and layoutByH[attached[121]].nameOnly == true,
			"np: the layout is told which plates are name-only")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 26) a plate must not arrive at its new unit wearing the old one's state.
	-- Found in game: friendly plates showed debuffs the player had cast on a
	-- mob that used to own the widget. The clear was guarded by "did this
	-- record ever paint debuffs", and a record fresh out of the factory never
	-- did — so a name-only unit inheriting a decorated plate cleared nothing.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Nameplates.NpDestroyPlates()   -- an empty pool: the plate 130 frees is the only one to inherit
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10
		E.Config.profile.npFriendlyNpcEnabled, E.Config.profile.npFriendlyNpcNameOnly = true, true
		__targetId = nil

		addUnit(130, { enemy = true, dist = 3, hp = 100,
			buffIds = { "d1" },
			buffs = { d1 = { texture = "dot", isPositive = false,
				casterId = 42 } } })
		E.Nameplates.NpEnforceTick()
		local h130 = attached[130]
		ok(debuffsByH[h130] and #debuffsByH[h130] == 1,
			"np: the hostile plate shows the debuff we cast")

		E.Nameplates.OnNpUnitsChanged({ despawned = { 130 } })
		dropUnit(130)
		addUnit(131, { friend = true, dist = 3, hp = 100 })
		E.Nameplates.OnNpUnitsChanged({ spawned = { 131 } })
		E.Nameplates.NpEnforceTick()
		ok(attached[131] == h130, "np: the friendly unit inherits that plate (the only one pooled)")
		ok(debuffsByH[h130] and #debuffsByH[h130] == 0,
			"np: ...and the debuff row is cleared, not left wearing our DoT")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 27) the target rim must never light up on a plate that has no bar to rim.
	-- Found in game: a merchant taken as target went solid white. The cursor
	-- handler repainted the plate the cursor LEFT without asking whether it had
	-- a bar, and for the current target that means "show the target rim" — a
	-- full-width white strip on a plate whose only content is an icon.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10
		E.Config.profile.npFriendlyNpcEnabled, E.Config.profile.npFriendlyNpcNameOnly = true, true

		-- With the default on, the answer to "a merchant should show a bar" is
		-- that it now does: the target is exempt from its type's name-only.
		E.Config.profile.npTargetFullPlate = true
		addUnit(140, { friend = true, dist = 3, hp = 100 })
		__targetId = nil
		E.Nameplates.NpEnforceTick()
		local h140 = attached[140]
		ok(h140 ~= nil and nameOnlyH[h140] == true,
			"np: an untargeted friendly NPC is a name-only plate")
		__targetId = 140
		E.Nameplates.NpOnTargetChanged()
		ok(nameOnlyH[h140] == false,
			"np: taking it as target gives it a real plate, bar and all")
		ok(marks[h140] == "target",
			"np: ...which is exactly the plate a target rim belongs on")
		__targetId = nil
		E.Nameplates.NpOnTargetChanged()
		ok(nameOnlyH[h140] == true, "np: dropping the target puts it back")

		-- With the exemption off the plate stays bar-less, and then the rim
		-- must never light: that white strip WAS the bug. (`marks` remembers
		-- the last mode ASKED for, so clear it first — otherwise we would be
		-- reading the rim the full plate legitimately had a moment ago. The
		-- real backend hides the glow on the way into name-only, via
		-- setNameOnly.)
		marks[h140] = nil
		E.Config.profile.npTargetFullPlate = false
		__targetId = 140
		E.Nameplates.NpOnTargetChanged()
		ok(nameOnlyH[h140] == true, "np: with the exemption off it stays name-only")
		ok(marks[h140] ~= "target",
			"np: ...and targeting lights no rim it has no bar for")
		E.Nameplates.OnNpUnderCursor({ state = "main_view_3d_unit", unitId = 140 })
		E.Nameplates.OnNpUnderCursor({ state = "main_view_3d_none" })
		ok(marks[h140] ~= "target",
			"np: nor does the cursor leaving it while it stays the target")

		__targetId = nil
		E.Nameplates.NpOnTargetChanged()
		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 29) a plate that changes SIZE must repaint its bar. The fill is an
	-- absolute pixel width measured off the bar, so a target scaled up while
	-- holding yesterday's fill shows a gap where the missing health would be —
	-- and switching away "fixes" it only because the plate shrinks back to the
	-- width the fill still had. Found in game.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount, E.Config.profile.npTargetScale = 10, 1.5
		__targetId = nil

		addUnit(160, { enemy = true, dist = 3, hp = 100 })
		addUnit(161, { enemy = true, dist = 4, hp = 100 })
		E.Nameplates.NpEnforceTick()
		local h160, h161 = attached[160], attached[161]
		local wPlain = layoutByH[h160].w

		local hpB = hpPaints
		__targetId = 160
		E.Nameplates.NpOnTargetChanged()
		ok(layoutByH[h160].w > wPlain, "np: the target's bar got wider")
		ok(hpPaints > hpB and hpByH[h160] == 100,
			"np: ...and its fill was repainted against that new width")

		-- ...and the same on the way out AND in, or the old target keeps a fill
		-- sized for the bar it no longer has.
		local hpC = hpPaints
		__targetId = 161
		E.Nameplates.NpOnTargetChanged()
		ok(hpPaints >= hpC + 2,
			"np: switching targets repaints both bars, the shrinking one too")
		ok(layoutByH[h160].w == wPlain and layoutByH[h161].w > wPlain,
			"np: ...and the width went with the target")

		__targetId = nil
		E.Nameplates.NpOnTargetChanged()
		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 30) painting a unit the engine no longer has. npOnTargetChanged repaints
	-- the OLD target before the reconcile that would drop it, and you stop
	-- targeting things mostly by killing them — so the record outlives the
	-- object by exactly one handler. Every getter behind paintStatic throws
	-- C-side on a missing id, and a C error cuts the rest of the handler.
	-- Seen in the game log: five throws in one EVENT_AVATAR_TARGET_CHANGED.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10

		-- The record has to be one whose MODE flips when the target drops,
		-- because that is what makes npApplyModes repaint at all: a name-only
		-- type held a full plate only by the target exemption. That is exactly
		-- the shape in the log — five throws under one target change.
		E.Config.profile.npFriendlyNpcEnabled, E.Config.profile.npFriendlyNpcNameOnly = true, true
		addUnit(170, { friend = true, dist = 3, hp = 100 })
		__targetId = 170
		E.Nameplates.NpEnforceTick()
		E.Nameplates.NpOnTargetChanged()
		ok(attached[170] ~= nil and nameOnlyH[attached[170]] == false,
			"np: the targeted friendly NPC holds a full plate")

		-- It dies and the engine forgets it before our handler runs. Losing the
		-- target flips the mode back to name-only, which is exactly what makes
		-- npApplyModes repaint — so without a liveness check this repaints a
		-- unit that is not there. Five C errors under one target change, in
		-- the log.
		dropUnit(170)
		local pcB = paintCalls
		__targetId = nil
		E.Nameplates.NpOnTargetChanged()
		ok(paintCalls == pcB,
			"np: a despawned target is not repainted, it is simply let go")

		-- 30b) a selectable NON-unit (mailbox, portal device) must not be
		-- plated by the target exemption: unit.* throws on it just the same.
		E.Nameplates.NpResetAll()
		E.Config.profile.npFriendlyNpcEnabled = false
		addUnit(171, { friend = true, dist = 2, hp = 100, device = true })
		__targetId = 171
		E.Nameplates.NpOnTargetChanged()
		ok(attached[171] == nil,
			"np: a targeted device gets no plate, whatever the exemption says")

		__targetId = nil
		E.Nameplates.NpOnTargetChanged()
		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 24) migration [70] seeds the threat switches and their two colours
	do
		local s = { version = 70, colors = {} }
		E.Config.MigrateSettings(s)
		ok(s.npThreat == false and s.npThreatTank == false,
			"settings: [70] adds the threat switches OFF, it does not repaint anyone")
		ok(s.colors.npThreatBad ~= nil and s.colors.npThreatGood ~= nil
			and s.colors.npThreatBad ~= E.Config.schema.defaults.colors.npThreatBad,
			"settings: [70] copies the threat colours")
		ok(s.npTargetFullPlate == true,
			"settings: [71] gives the target its full plate")
	end

	-- 28) a targeted unit whose type is switched off must survive the cap.
	-- npPriority returned 0 for any disabled type and returned it EARLY, which
	-- swallowed the +100 the target is owed — so the plate the exemption had
	-- just created could be evicted by any trash mob in a crowd.
	do
		local ids = {}
		for id in pairs(world) do ids[#ids + 1] = id end
		for _, id in ipairs(ids) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 2          -- room for two, three want in
		E.Config.profile.npFriendlyNpcEnabled = false   -- merchants: profile off
		addUnit(150, { enemy = true, dist = 1, hp = 100 })
		addUnit(151, { enemy = true, dist = 2, hp = 100 })
		addUnit(152, { friend = true, dist = 30, hp = 100 })  -- far merchant
		E.Nameplates.NpEnforceTick()
		ok(attached[152] == nil,
			"np: an untargeted merchant with its profile off gets no plate")
		-- npCurrentTarget only moves through the handler, as in game.
		__targetId = 152
		E.Nameplates.NpOnTargetChanged()
		ok(attached[152] ~= nil,
			"np: the targeted merchant keeps its plate over closer mobs")
		__targetId = nil
		E.Nameplates.NpOnTargetChanged()
		ok(attached[152] == nil,
			"np: ...and loses it again the moment it stops being the target")
		ok(attached[150] ~= nil and attached[151] ~= nil,
			"np: ...and the slot it frees goes straight back to the mob it evicted")

		local ids2 = {}
		for id in pairs(world) do ids2[#ids2 + 1] = id end
		for _, id in ipairs(ids2) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 28b) tab-targeting through plated units walks no zone list; a target
	-- that has no plate yet still gets the full pass
	do
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
		E.Config.profile.npMaxCount = 10
		addUnit(160, { enemy = true, dist = 5, hp = 100 })
		addUnit(161, { enemy = true, dist = 6, hp = 100 })
		E.Nameplates.NpEnforceTick()
		local lists = 0
		local unitList = avatar.GetUnitList
		avatar.GetUnitList = function() lists = lists + 1; return unitList() end
		__targetId = 160; E.Nameplates.NpOnTargetChanged()
		__targetId = 161; E.Nameplates.NpOnTargetChanged()
		ok(lists == 0 and attached[160] ~= nil and attached[161] ~= nil,
			"np: tab-targeting plated units runs no reconcile (" .. lists .. ")")
		addUnit(162, { enemy = true, dist = 4, hp = 100 })  -- no plate yet
		__targetId = 162; E.Nameplates.NpOnTargetChanged()
		ok(lists == 1 and attached[162] ~= nil, "np: a target without a plate gets the full pass")
		avatar.GetUnitList = unitList
		__targetId = nil; E.Nameplates.NpOnTargetChanged()
		for _, id in ipairs({ 160, 161, 162 }) do dropUnit(id) end
		E.Nameplates.NpResetAll()
		E.Config.profile = E.Formatting.DeepCopy(E.Config.schema.defaults)
	end

	-- 14) stock-overtip suppression rides attach/release, feature-detected
	_G.ENUM_MobWorld_OvertipCustomView_NEVER = 99
	local overtips = {}
	unit.GetOvertipCustomView = function(id) return overtips[id] or 7 end
	unit.SetOvertipCustomView = function(id, v) overtips[id] = v end
	for id in pairs(world) do dropUnit(id) end
	E.Nameplates.OnNpZoneChanged()
	addUnit(80, { enemy = true, dist = 5, hp = 100 })
	E.Nameplates.NpEnforceTick()
	ok(overtips[80] == 99, "np: attach suppresses the stock overtip (NEVER)")
	world[80].dist = 90  -- ranged out, unit still exists -> restore path
	E.Nameplates.NpEnforceTick()
	ok(attached[80] == nil and overtips[80] == 7,
		"np: release restores the previous overtip view")
	unit.SetOvertipCustomView = nil
	addUnit(81, { enemy = true, dist = 5, hp = 100 })
	E.Nameplates.NpEnforceTick()
	ok(attached[81] ~= nil and overtips[81] == nil,
		"np: without the setter suppression degrades to a no-op")

	-- 15) a PLAYER candidate must not touch the Mob-only HasBossPlate
	-- (the stub throws for players, mirroring the live client)
	addUnit(82, { enemy = true, dist = 6, hp = 100, player = true })
	local okTick = pcall(E.Nameplates.NpEnforceTick)
	ok(okTick and attached[82] ~= nil,
		"np: player ids bypass HasBossPlate (Mob-only API)")

	-- 16) the stock overtip layer (ContextOvertip ADDON) unloads while our
	-- plates are on, re-asserted by the tick; reloaded on toggle-off/shutdown
	local ctxLoaded = true
	local states = common.GetStateManagedAddons
	common.GetStateManagedAddons = function()
		return {{name="ContextOvertip", state=ctxLoaded and ADDON_STATE_LOADED or ADDON_STATE_NOT_LOADED}}
	end
	local loadStock, unloadStock = common.StateLoadManagedAddon, common.StateUnloadManagedAddon
	common.StateLoadManagedAddon = function(name)
		if name == "ContextOvertip" then ctxLoaded = true end
	end
	common.StateUnloadManagedAddon = function(name)
		if name == "ContextOvertip" then ctxLoaded = false end
	end
	E.Config.profile.nameplatesEnabled = true
	E.Config.profile.npHideStockOvertips = true
	E.Nameplates.NpEnforceTick()
	ok(ctxLoaded == false, "np: the tick unloads the ContextOvertip addon")
	ctxLoaded = true  -- pretend the engine brought it back
	E.Nameplates.NpEnforceTick()
	ok(ctxLoaded == false, "np: the tick re-asserts the unload each second")
	E.Config.profile.npHideStockOvertips = false
	E.Nameplates.ApplyNameplatesSettings()
	ok(ctxLoaded == true, "np: toggling off reloads the stock overtip layer")
	E.Config.profile.npHideStockOvertips = true
	E.Nameplates.ApplyNameplatesSettings()
	ok(ctxLoaded == false, "np: toggling back on unloads it again")
	E.Nameplates.NpShutdown()
	ok(ctxLoaded == true, "np: shutdown reloads the stock overtip layer")
	common.GetStateManagedAddons = states
	common.StateLoadManagedAddon, common.StateUnloadManagedAddon = loadStock, unloadStock
	E.Nameplates.ops = nil
	__targetId = nil
	E.Config.profile = savedSettings
	for k in pairs(object) do object[k] = nil end
	for k, v in pairs(savedObject) do object[k] = v end
	for k in pairs(unit) do unit[k] = nil end
	for k, v in pairs(savedUnit) do unit[k] = v end
	for k in pairs(avatar) do avatar[k] = nil end
	for k, v in pairs(savedAvatar) do avatar[k] = v end
end
