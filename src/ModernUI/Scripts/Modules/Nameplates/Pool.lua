-- SPDX-License-Identifier: GPL-3.0-or-later

local NP = E.Nameplates

local function npFactory( id )
	local h = table.remove( NP.npFree )
	if h then
		NP.npStat.reused = NP.npStat.reused + 1
	else
		h = NP.ops.makePlate()
	end
	if not h then NP.npStat.factoryNil = NP.npStat.factoryNil + 1; return nil end
	local utype = NP.NpUnitType( id )
	local markOnly = NP.NpIsMarkOnly( id, utype )
	local big = NP.NpIsBig( id )
	local scale = NP.rules.scale( id, utype )
	local nameOnly = markOnly or NP.NpIsNameOnly( id, utype )
	local rec = { id = id, h = h, lastPct = -1, utype = utype, big = big,
		markOnly = markOnly, nameOnly = nameOnly, baseScale = scale, dist = NP.distances[ id ] or nil }
	NP.LayoutPlate( rec, true )
	NP.ops.paintStatic( h, id, NP.NpMarkFor( id ) )
	NP.ops.castShow( h, false )
	NP.ops.setNameOnly( h, rec.nameOnly )
	NP.ops.setMarkOnly( h, markOnly )
	if not NP.ops.attach( h, id ) then
		NP.npStat.factoryNil = NP.npStat.factoryNil + 1
		NP.ops.destroy( h )
		return nil
	end
	local deadline = NP.returningCasters[ id ]
	NP.returningCasters[ id ] = nil
	local returning = deadline and common.GetAbsTimeMs() <= deadline
	local s = E.Config.profile
	if h.detailText or s.npClassResources or s.npClassBadge or s.npQualityBadge or s.npDistance then
		NP.rules.details( rec )
	end
	if returning or not rec.nameOnly then NP.NpCastBoot( rec, true, returning ) end
	if returning and rec.castOn then NP.npStat.castResumed = NP.npStat.castResumed + 1 end
	-- Rebinding a casting mob must not restart a 200 ms fade from zero.
	if E.Config.profile.npFadeIn and not rec.castOn then
		NP.ops.fadeIn( h, NP.NpFadeFor( rec ) )
	else
		h.fadeApplied = nil
		NP.ops.setFade( h, NP.NpFadeFor( rec ) )
	end
	NP.NpOvertipSuppress( rec )
	return rec
end

local function npCleanup( rec )
	NP.NpAuraRelease( rec )
	NP.NpCastStop( rec, true )
	NP.NpOvertipRestore( rec )
	if NP.ops.detach( rec.h, rec.id ) then
		NP.npFree[ #NP.npFree + 1 ] = rec.h
	else
		NP.ops.destroy( rec.h )
	end
end

NP.npRoster = E.Roster.MakeRoster( npFactory, npCleanup )

function NP.NpResourceTarget() return NP.npCurrentTarget end

function NP.NpUpdateResource()
	local rec = NP.npRoster:Get( NP.npCurrentTarget )
	if rec and rec.h.w and not rec.markOnly and avatar.IsExist() then NP.rules.resource( rec ) end
end

--------------------------------------------------------------- selection

-- Stock art where the client will hand it over. The interface map marks
-- permanent objects with typed markers, and cartographer gives both an icon
-- texture and a system name per type (SysPostman confirmed in game). The
-- mapping is by system-name substring: anything unrecognised falls back to a
-- glyph, and the table is built once per zone and dropped on a zone change,
-- because marker types belong to the zone map.
