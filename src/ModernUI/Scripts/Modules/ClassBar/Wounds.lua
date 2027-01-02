-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar

-- Client 18.0.00.30: CombatHeat is the active Will to Live buff. All three
-- spell ranks use the same 40% base reduction. Duration can change with talents.
local WILL = "CombatHeat"
local BASE_PERCENT = 40

local function reduction( id )
	local source = object.GetBuffProducer( id )
	if source and source.spellId then
		for _, param in ipairs( spellLib.GetDescriptionParams( source.spellId ) or {} ) do
			if userMods.FromWString( param.key ) == "dmg_reduce_descr" then
				local value, n = param.value, nil
				if type( value ) == "number" then n = value
				elseif value then
					n = tonumber( (userMods.FromWString( value:ToWString() ):gsub( ",", "." )) )
				end
				if n and n > 0 and n <= 100 then return math.floor( n * 10 + 0.5 ) / 10 end
			end
		end
	end
	return BASE_PERCENT
end

local function protection( id, now )
	if not id or not object.IsValidBuff( id ) then return end
	local buff = object.GetBuffDynamicInfo( id )
	if buff and buff.remainingMs > 0 then
		return { id = id, expiresAt = now + buff.remainingMs, percent = reduction( id ) }
	end
end

local function earlier( a, b )
	if a.expiresAt == b.expiresAt then return a.internalId < b.internalId end
	return a.expiresAt < b.expiresAt
end

-- Keep the ordered list identity on damage-only updates. Grouping and motion
-- depend only on membership, deadlines and scale, never on the damage value.
local function snapshot( duration, list, now, old )
	local info = { duration = duration, entries = {}, byId = {}, totalDamage = 0 }
	local unchanged = old and old.duration == duration
	for _, item in pairs( list or {} ) do
		local damage, remaining = tonumber( item.damage ), tonumber( item.resolveTime )
		if damage and damage > 0 and remaining and remaining > 0 then
			local id = item.internalId
			local entry = old and old.byId[ id ]
			if not entry or entry.expiresAt ~= now + remaining then
				entry = { internalId = id, expiresAt = now + remaining }
				unchanged = false
			end
			entry.damage = damage
			info.byId[ id ] = entry
			info.entries[ #info.entries + 1 ] = entry
			info.totalDamage = info.totalDamage + damage
		end
	end
	if unchanged and #info.entries == #old.entries then info.entries = old.entries
	else table.sort( info.entries, earlier ) end
	return info
end

local function sample( preview )
	local now = preview.now
	local start = preview.woundStart
	if ClassBar.displayClass ~= "STALKER" or not start or now - start >= 10000 then
		preview.woundStart = now
		preview.wounds = snapshot( 8000, {
			{ internalId = 1, damage = 1350, resolveTime = 2400 },
			{ internalId = 2, damage = 2150, resolveTime = 4900 },
			{ internalId = 3, damage = 985, resolveTime = 5000 },
			{ internalId = 4, damage = 3200, resolveTime = 8000 },
		}, now )
		preview.wounds.protection = { expiresAt = now + 3600, percent = BASE_PERCENT }
	end
	return preview.wounds
end

function ClassBar.ReadWounds( preview, previous )
	if preview then return sample( preview ) end
	local duration = avatar.GetStalkerDamagePoolSize()
	if not duration or duration <= 0 then return end
	local now = common.GetAbsTimeMs()
	local info = snapshot( duration, avatar.GetStalkerDamagePoolInfo(), now, ClassBar.resources.StalkerWounds )
	if previous then
		info.protection = previous.protection
	else
		info.protection = protection( object.GetBuffBySysName( avatar.GetId(), WILL ), now )
	end
	return info
end

-- A buff can start or end without a damage pool event. The shared player
-- frame already owns the personal events. Never query a removed instance.
function ClassBar.OnWoundBuff( event, params )
	local info = ClassBar.resources.StalkerWounds
	if not info or not params or params.sysName ~= WILL then return end
	local now = common.GetAbsTimeMs()
	if event == "EVENT_OBJECT_BUFF_REMOVED" then
		if not info.protection or info.protection.id ~= params.buffId then return end
		info.protection = nil
	else
		info.protection = protection( params.buffId, now )
	end
	ClassBar.ExpireWounds( info, now )
	ClassBar.UpdateWoundTimeline( info, now )
end

function ClassBar.ExpireWounds( info, now )
	local changed = false
	if info.protection and info.protection.expiresAt <= now then
		info.protection, changed = nil, true
	end
	local list = info.entries
	if list[ 1 ] and list[ 1 ].expiresAt <= now then
		info.entries, changed = {}, true
		for _, entry in ipairs( list ) do
			if entry.expiresAt <= now then
				info.totalDamage = info.totalDamage - entry.damage
				info.byId[ entry.internalId ] = nil
			else
				info.entries[ #info.entries + 1 ] = entry
			end
		end
	end
	return changed
end

-- Grouping never participates in the forecast. Only hits with the same
-- deadline count as one incoming hit. Keep the raw pool intact for updates.
function ClassBar.WoundForecast( info )
	local first = info.entries[ 1 ]
	local will = info.protection
	-- Use integer tenths of a percent so a half point always rounds up.
	local multiplier = will and (1000 - math.floor( will.percent * 10 + 0.5 ))
	local nextDamage, saved = 0, 0
	for _, entry in ipairs( info.entries ) do
		local damage = entry.damage
		if will and entry.expiresAt < will.expiresAt then
			damage = math.floor( (damage * multiplier + 500) / 1000 )
			saved = saved + entry.damage - damage
		end
		if entry.expiresAt == first.expiresAt then nextDamage = nextDamage + damage end
	end
	return nextDamage, info.totalDamage - saved, saved
end
