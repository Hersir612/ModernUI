-- SPDX-License-Identifier: GPL-3.0-or-later

local Cast = E.Cast
local Config = E.Config
local NP = E.Nameplates

function NP.NpCastStop( rec, leaving )
	if not rec.castOn then return end
	rec.castOn, rec.castEndMs, rec.castFrozen = nil, nil, nil
	rec.castEntry = nil
	NP.ops.castShow( rec.h, false )
	if not leaving and Config.profile.npCastScale ~= 1 then NP.Rescale( rec ) end
end

-- A FINISH this far ahead of the announced end reads as "interrupted" rather
-- than "completed". Nothing acts on the verdict yet — npCastNoteFinish only
-- counts, so a later milestone can size B6 on evidence instead of feel.
local NP_CAST_EARLY_MS = 250

function NP.NpCastNoteFinish( rec )
	-- Frozen casts have a TTL, not an end: their delta means nothing.
	if not rec.castOn or rec.castFrozen or not rec.castEndMs then return end
	local d = rec.castEndMs - common.GetAbsTimeMs()
	if d > NP_CAST_EARLY_MS then
		NP.npStat.castEarly = NP.npStat.castEarly + 1
	else
		NP.npStat.castOnTime = NP.npStat.castOnTime + 1
	end
	local b = (d <= 0 and "late") or (d <= 250 and "250")
		or (d <= 500 and "500") or (d <= 1000 and "1k") or "1k+"
	NP.npStat.castDelta[ b ] = (NP.npStat.castDelta[ b ] or 0) + 1
end

function NP.NpCastSync( rec, e, now )
	if not Config.profile.npShowCast or rec.nameOnly or (Config.profile.npCastTargetOnly and rec.id ~= NP.npCurrentTarget) then
		NP.NpCastStop( rec )
		return
	end
	now = now or common.GetAbsTimeMs()
	local progress = Cast.MobCastProgress( e, now )
	if not progress then NP.NpCastStop( rec ); return end
	local was = rec.castOn
	local remain = math.max( 0, e.duration-progress )
	rec.castOn, rec.castFrozen, rec.castEntry = true, e.frozen or false, e
	rec.castEndMs = e.frozen and (e.recordedMs or now)+NP.NP_CAST_FROZEN_TTL or now+remain
	if not was and Config.profile.npCastScale ~= 1 then NP.Rescale( rec ) end
	NP.ops.castShow( rec.h, true )
	NP.ops.castSync( rec.h, math.min( 1, progress/e.duration ), remain, rec.castFrozen )
	if rec.h.w then
		local victim
		if Config.profile.npCastVictim and object.IsExist( rec.id ) and not object.IsPlayer( rec.id ) then
			victim = NP.NpUnitLabel( unit.GetPrimaryTarget( rec.id ) )
		end
		NP.view.cast( rec.h, e, remain, now, victim )
	end
end

function NP.NpRecoverCast( id, returning )
	if not unit.GetMobActionProgress or not object.IsExist( id ) or not object.IsUnit( id )
			or object.IsPlayer( id ) then return end
	if returning then NP.npStat.castRechecks = NP.npStat.castRechecks + 1 end
	local info = unit.GetMobActionProgress( id )
	if not info then return end
	Cast.RecordMobCast( { id=id, duration=info.duration, progress=info.progress,
		name=info.name, spellId=info.spellId, isChannel=info.isChannel, isPrecast=info.isPrecast } )
	if id == E.UnitEvents.roleUnit.target then Cast.SwapTargetCast( id ) end
	return Cast.mobCasts[ id ]
end

function NP.NpCastBoot( rec, recover, returning )
	-- Returning mobs also feed the target frame, even when plate casts are hidden.
	if not returning and (not Config.profile.npShowCast or rec.nameOnly
			or (Config.profile.npCastTargetOnly and rec.id ~= NP.npCurrentTarget)) then
		NP.NpCastStop( rec )
		return
	end
	local e = Cast.mobCasts and Cast.mobCasts[ rec.id ]
	local check = returning or (recover and Config.profile.npCastRecover)
	if not e and not rec.castOn and not check then return end
	local now = common.GetAbsTimeMs()
	if check and not Cast.MobCastProgress( e, now ) then e = NP.NpRecoverCast( rec.id, returning ) end
	NP.NpCastSync( rec, e, now )
end
