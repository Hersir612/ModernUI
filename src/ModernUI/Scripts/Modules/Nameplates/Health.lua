-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

NP.PaintMark = function( rec )
	-- "off" is a sentinel, not nil: callers clear markSig to force a repaint,
	-- and a nil-means-off cache would swallow exactly that clear (the same
	-- trap the health text fell into on the name-only flip).
	if not Config.profile.npShowQuestMark then
		if rec.markSig ~= "off" then
			rec.markSig = "off"
			rec.h.hasMark = false
			NP.ops.setInteractMark( rec.h, nil, nil, nil )
		end
		return
	end
	if not object.IsExist( rec.id ) then return end
	local tex, glyph, css = NP.NpMarkOf( rec.id )
	local sig = tostring( tex ) .. "/" .. tostring( glyph ) .. "/" .. tostring( css )
	if sig == rec.markSig then return end
	rec.markSig = sig
	rec.h.hasMark = (tex or glyph) and true or false
	NP.ops.setInteractMark( rec.h, tex, glyph, css )
end

NP.PaintHealth = function( rec, checked )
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
	local extras = Config.profile.npAbsorb or Config.profile.npInvulnerable or Config.profile.npCriticalGlow
	if rec.healthValid and rec.lastPct == pct and rec.hpValue == hi.value and (not extras or
		(rec.absorb == hi.additionalValue and rec.absorbPct == hi.additionalPercents
			and rec.invulnerable == hi.isInvulnerable and rec.hpLimit == hi.limit)) then return end
	rec.healthValid, rec.hpValue, rec.hpLimit = true, hi.value, hi.limit
	rec.absorb, rec.absorbPct, rec.invulnerable = hi.additionalValue, hi.additionalPercents, hi.isInvulnerable
	if extras and rec.h.barY then NP.view.health( rec.h, pct, hi ) end
	if pct ~= rec.lastPct then
		-- Cutaway: the strip the hit just took, parked where the fill now ends
		-- and shrunk to nothing by the engine. Read BEFORE lastPct moves, and
		-- only downwards — a heal must not leave a tail. lastPct starts at -1,
		-- so the first paint of a plate never fires one.
		if Config.profile.npCutaway and rec.lastPct >= 0 and pct < rec.lastPct then
			NP.ops.setCutaway( rec.h, rec.lastPct, pct, Config.profile.npCutawayMs )
		end
		rec.lastPct = pct
		NP.ops.setHp( rec.h, pct )
		-- Repaint on bucket CHANGE only: a mob bleeding from 39% to 38% must
		-- not cost a colour call per tick.
		local bucket = NP.NpHpBucket( pct )
		if bucket ~= rec.hpBucket then
			rec.hpBucket = bucket
			NP.ops.setFillColor( rec.h, NP.NpRecFill( rec ) )
		end
	end
	local fmt = NP.NpT( rec.utype, "HealthText" )
	if fmt and fmt ~= "none" then
		local str = NP.NpHpString( fmt, pct, hi.value )
		if str ~= rec.hpStr then
			rec.hpStr = str
			NP.ops.setHpText( rec.h, str )
		end
	elseif rec.hpStr ~= nil then
		rec.hpStr = nil
		NP.ops.setHpText( rec.h, nil )
	end
end
