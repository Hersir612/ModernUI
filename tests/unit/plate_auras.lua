-- SPDX-License-Identifier: GPL-3.0-or-later
-- Isolated plate records, real personal subscriptions and event dispatcher.
return function( ok )
	local original, oldOps, oldObject, oldAvatar = E.Config.profile, E.Nameplates.ops, object, avatar
	E.Config.profile = E.Formatting.DeepCopy( E.Config.schema.defaults )
	E.Config.profile.npAuraEvents, E.Config.profile.npAuraTimers, E.Config.profile.npAuraControl = true, true, true
	local ids, infos, reads, paints, producers = {}, {}, {}, 0, 0
	local me = 42
	avatar = { IsExist=function() return true end, GetId=function() return me end }
	object = {
		IsExist=function() return true end,
		HasBuffManager=function() return true end,
		GetBuffs=function( id, visible )
			assert( visible )
			reads[id] = (reads[id] or 0)+1
			return ids[id] or {}
		end,
		GetBuffsInfo=function( batch, resources, visible )
			assert( type(batch) == "table" and resources and visible )
			return infos
		end,
		IsValidBuff=function( id ) return infos[id] and infos[id].valid ~= false end,
		GetBuffProducer=function( id )
			assert( object.IsValidBuff( id ), "queried a removed instance" )
			producers = producers + 1
			return { casterId=infos[id].producer }
		end,
	}
	E.Nameplates.ops = { setDebuffs=function( h, entries )
		paints = paints+1
		h.entries = entries
	end }
	local rec = { id=7755, h={}, utype="ENEMY_NPC" }
	local function event( action, buffId, visible, caster )
		FIRE( "EVENT_OBJECT_BUFF_"..action, { objectId=rec.id, buffId=buffId, isNeedVisualize=visible, casterId=caster } )
	end

	ids[rec.id] = { 7, 9, 3, 5, 6, 8, 2, 1 }
	infos[7] = { texture="hidden", isNeedVisualize=false }
	infos[3] = { texture="help", isPositive=true }
	infos[5] = { texture="expired", remainingMs=0, durationMs=1000 }
	infos[6] = { texture="gone", valid=false }
	infos[8] = { texture="eight", casterId=me, durationMs=0, remainingMs=0 }
	infos[1] = { texture="one", casterId=99 }
	infos[2] = { texture="two", producer=me, stackCount=2, remainingMs=1100, durationMs=1500 }
	E.Nameplates.NpPaintDebuffs( rec, 1000 )
	local e = rec.h.entries
	ok( #e == 2 and e[1].id == 8 and e[2].id == 2 and not e[1].ends and e[2].ends == 2100,
		"plate auras: visible instances in engine order, stale, invisible and expired entries skipped" )
	ok( producers == 1, "plate auras: source fallback only for eligible valid instances" )
	E.Nameplates.NpPaintDebuffs( rec, 1100 )
	ok( reads[rec.id] == 1, "plate auras: no polling before the event backstop" )
	infos[2].remainingMs, infos[2].producer = 1000, nil
	event( "CHANGED", 2, true, me )
	event( "CHANGED", 2, true )
	E.Nameplates.NpDrainAuras( 1100 )
	ok( paints == 1 and producers == 1 and reads[rec.id] == 2,
		"plate auras: burst coalesced, event caster retained, natural countdown avoids repaint" )
	infos[2].remainingMs = 960
	event( "CHANGED", 2, true )
	E.Nameplates.NpDrainAuras( 1200 )
	ok( paints == 2 and rec.h.entries[2].ends == 2160,
		"plate auras: refresh inside the same quarter second updates the deadline" )
	infos[2].texture, infos[2].remainingMs = "replacement", 860
	event( "CHANGED", 2, true )
	E.Nameplates.NpDrainAuras( 1300 )
	ok( rec.h.entries[2].tex == "replacement", "plate auras: replacement texture with identical id and timer" )
	infos[2].stackCount, infos[2].remainingMs = 5, 760
	event( "CHANGED", 2, true )
	E.Nameplates.NpDrainAuras( 1400 )
	ok( rec.h.entries[2].stack == 5, "plate auras: event refreshes stacks without changing expiry" )
	infos[2].isNeedVisualize = false
	event( "CHANGED", 2, false )
	E.Nameplates.NpDrainAuras( 1500 )
	ok( #rec.h.entries == 1 and rec.h.entries[1].id == 8, "plate auras: hidden update actively clears old icon" )
	infos[8] = nil
	event( "REMOVED", 8, false )
	E.Nameplates.NpDrainAuras( 1600 )
	ok( #rec.h.entries == 0, "plate auras: removal with false visibility never reads dead id" )

	ids[rec.id] = { 10, 11, 12, 13 }
	infos[10] = { texture="first", groups={ fears=true }, casterId=me, priority=1, remainingMs=6000 }
	infos[11] = { texture="second", groups={ stuns=true }, casterId=99, priority=2, remainingMs=2000 }
	infos[12] = { texture="third", groups={ controls=true }, casterId=99, priority=2, remainingMs=3000,
		name={ ws="<b>Оглушение</b>" }, sysName="Stun" }
	infos[13] = { texture="shield", isPositive=true, name={ ws="Shield" }, casterId=99, remainingMs=1500,
		isNeedVisualizeDuration=false }
	E.Config.profile.npAuraDefense = " Shield=#11AAAA "
	event( "ADDED", 12, true )
	E.Nameplates.NpDrainAuras( 1700 )
	e = rec.h.entries
	ok( #e == 4 and e[4].control and e[4].id == 12 and not e[1].control and e[1].id == 11 and e[2].id == 10,
		"plate auras: main control by client priority and remaining time, additional controls in regular row" )
	ok( e[3].id == 13 and e[3].color.r == 17/255 and not e[3].ends,
		"plate auras: defense list color, hidden duration has no countdown" )
	E.Config.profile.npAuraList = "  , stun=#AABBCC, ОГЛУШЕНИЕ=#111111, stun=#000000"
	event( "CHANGED", 12, true )
	E.Nameplates.NpDrainAuras( 1800 )
	e = rec.h.entries
	ok( e[4].color.r == 170/255 and E.Nameplates.NpListEntry( "ОГЛУШЕНИЕ", "<b>Оглушение</b>" ).rank == 1
		and E.Nameplates.NpListEntry( "\168\198", "\184\230" ).rank == 1 and not E.Nameplates.NpListEntry( " , ; ", "" ),
		"plate auras: first matching color, markup, Cyrillic case in UTF-8 and cp1251, skip blank names" )
	E.Config.profile.npAuraBlock = "оглушение"
	E.Config.profile.npAuraSource = "mine"
	event( "CHANGED", 12, true )
	E.Nameplates.NpDrainAuras( 1900 )
	ok( #rec.h.entries == 1 and rec.h.entries[1].id == 10, "plate auras: source and block filters apply to controls" )

	E.Config.profile.npAuraTimers = false
	ids[rec.id] = { 10 }
	infos[10].remainingMs = 300
	event( "CHANGED", 10, true )
	E.Nameplates.NpDrainAuras( 2000 )
	local n = reads[rec.id]
	ids[rec.id], infos[10] = {}, nil
	E.Nameplates.NpDrainAuras( 2200 )
	ok( reads[rec.id] == n, "plate auras: no reads before the nearest deadline" )
	E.Nameplates.NpDrainAuras( 2300 )
	ok( reads[rec.id] == n+1 and #rec.h.entries == 0,
		"plate auras: missed removal recovered at expiry with timers disabled" )
	E.Nameplates.NpPaintDebuffs( rec, 7300 )
	ok( reads[rec.id] == n+2, "plate auras: five-second safety scan for lost events" )
	event( "CHANGED", 10, true )
	E.Nameplates.NpAuraRelease( rec )
	E.Nameplates.NpDrainAuras( 7400 )
	ok( reads[rec.id] == n+2, "plate auras: pending read cancelled on release" )

	local many = {}
	for i=1,13 do
		many[i] = { id=8000+i, h={}, utype="ENEMY_NPC" }
		E.Nameplates.NpPaintDebuffs( many[i], 7500 )
		FIRE( "EVENT_OBJECT_BUFF_CHANGED", {objectId=many[i].id} )
	end
	E.Nameplates.NpDrainAuras( 7600 )
	ok( reads[8012] == 2 and reads[8013] == 1, "plate auras: maximum twelve event-driven reads per tick" )
	for i=1,12 do FIRE( "EVENT_OBJECT_BUFF_CHANGED", {objectId=many[i].id} ) end
	E.Nameplates.NpDrainAuras( 7700 )
	ok( reads[8013] == 2 and reads[8012] == 2, "plate auras: queued reads precede events in a new burst" )
	for _, r in ipairs(many) do E.Nameplates.NpAuraRelease( r ) end
	E.Nameplates.NpDrainAuras( 7800 )

	-- The live and preview widgets share this geometry. Capture the text
	-- boxes at the smallest icon size and check both row groups plus CC.
	local h, label, labels = { pad=120, fullW=60, top=6 }, E.Nameplates.view.label, {}
	E.Config.profile.npAuraTimers, E.Config.profile.npAuraBuffs, E.Config.profile.npAuraControl = true, true, true
	E.Config.profile.npDebuffSize, E.Config.profile.npMaxDebuffs, E.Config.profile.npAuraPerRow, E.Config.profile.npAuraExpire = 12, 4, 2, 0
	local entries, now = {}, common.GetAbsTimeMs()
	for i, seconds in ipairs( { 59, 3300, 7200, 172800, 18, 12 } ) do
		entries[i] = { stack=i, positive=i==5, control=i==6, remaining=seconds*1000, ends=now+seconds*1000 }
	end
	E.Nameplates.view.label = function( _, key, value, x, y, width, font )
		labels[key] = { text=value, left=x, right=x+width, top=y, bottom=y+font+4 }
	end
	E.Nameplates.NpPlaceAuras( h, entries )
	E.Nameplates.view.auraDetails( h, entries )
	E.Nameplates.view.forget( h )
	E.Nameplates.view.label = label
	local a, b = labels.Aura1Time, labels.Aura2Time
	ok( a.text == "59" and b.text == "55"..L.UNIT_M and labels.Aura3Time.text == "2"..L.UNIT_H
		and labels.Aura4Time.text == "2"..L.BAGS_CD_DAY,
		"plate auras: compact localized seconds, minutes, hours and days" )
	ok( b.top >= entries[2].y+entries[2].size and b.bottom <= entries[3].y and a.right <= b.left
		and b.right-b.left >= 21 and labels.Aura4Time.bottom <= entries[5].y,
		"plate auras: timers clear stacks, adjacent labels and following rows at 12 px" )
	ok( labels.Aura6Time.top == h.top+28 and labels.Aura6Time.bottom <= h.top+E.Nameplates.NpAuraHeight()
		and labels.Aura5Time.bottom <= h.top+E.Nameplates.NpAuraHeight(), "plate auras: control and buff timers fit above the name" )
	E.Config.profile.npAuraTimers, E.Config.profile.npAuraControl, E.Config.profile.npAuraBuffs = false, false, false
	E.Config.profile.npAuraDefense, E.Config.profile.npAuraList = "", ""
	E.Nameplates.NpPlaceAuras( h, entries )
	ok( entries[2].x-entries[1].x == 14 and entries[3].y-entries[1].y == 14 and E.Nameplates.NpAuraHeight() == 28,
		"plate auras: original tight icon layout with timers off" )
	E.Nameplates.NpClearLists()
	E.Config.profile, E.Nameplates.ops, object, avatar = original, oldOps, oldObject, oldAvatar
end
