-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local Inspect = E.Inspect
local Target = E.Target
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents

--------------------------------------------------------------------------------
-- ModernUI :: TargetInfoLine — "GS | spark level" on the target frame
--
-- Right-aligned TextView on the target name row (opposite edge from the
-- name). Shows the target's gear score and spark (soul) level, separated
-- by " | ", for player targets only.
--
-- Data sources:
--   GS     — unit.GetGearScore (live) with LibGS event-cache fallback
--            (getLibGSParams, populated by auto-inspection in Inspect.lua).
--   Spark  — unit.GetPlayerSoulLevel( target ). Dev-provided API returning a
--            player's soul (spark) level for any player unit id. Undocumented in
--            the shipped ModdingDocuments corpus as of this writing, so it is
--            guarded: a client without it simply omits the value. (unit.GetLevel
--            is the *character* level, capped ~120 — not the spark level.)
--   Own spark (tooltip) — soulProgressLib.GetCurrentExperience →
--            GetSoulLevelForExperience.
--------------------------------------------------------------------------------

-- Spark value is tinted like the stock spark bar (cyan/azure) via the global
-- 'Legendary' quality style; separator grey ('Junk'). GS takes the style of the
-- target's prevailing gear quality once LibGS has inspected it (the payload's
-- gearscoreStyle), white ('Goods') until then.
local SPARK_STYLE = "Legendary"
local GS_STYLE    = "Goods"

local _last = nil  -- "gs|spark" memo so per-tick refreshes skip redundant SetVal
-- Fast-path memo: the target id the line was last resolved for, and whether its
-- GS came back > 0. GS/spark are static per target, so once resolved we skip the
-- engine reads entirely on subsequent ticks for the same target. A target
-- change moves _lastId (natural miss); while GS is still 0 (inspect pending)
-- _lastResolved stays false so we keep polling — and the OnGearScoreAvailable
-- hook's refreshTargetInfoLine() call then resolves it (Inspect.lua).
local _lastId       = nil
local _lastResolved = false
local _lastStyle    = GS_STYLE  -- the gsC class the widget currently has

-- unit.GetGearScore / unit.GetPlayerSoulLevel require inspect capability, which
-- the engine forbids on some maps (e.g. battlegrounds, where inspect is off
-- entirely). Calling them there C-logs "This method not allowed on current map"
-- every refresh — and pcall does NOT suppress that log. Gate on
-- avatar.IsInspectAllowed() (the quiet predicate IER3 and our own Inspect.lua
-- use) and skip both APIs when inspect is unavailable.

function Target.BindTargetInfoLine()
	Target.wtTargetInfoLine = Target.wtTargetGroup and Target.wtTargetGroup:GetChildChecked( "TargetInfoLine", false )
	if not Target.wtTargetInfoLine then return end
	Target.wtTargetInfoLine:SetClassVal( "gsC",    GS_STYLE )
	Target.wtTargetInfoLine:SetClassVal( "sepC",   "Junk" )
	Target.wtTargetInfoLine:SetClassVal( "sparkC", SPARK_STYLE )
	Target.wtTargetInfoLine:SetVal( "sep", userMods.ToWString( " | " ) )
	Target.wtTargetInfoLine:Show( false )
end

-- Callers gate on avatar.IsInspectAllowed() first, so these direct calls are safe.
local function targetGS( id )
	local gs = unit.GetGearScore( id )
	if not gs or gs == 0 then
		local p = Inspect.GetLibGSParams and Inspect.GetLibGSParams( id )
		if p and p.gearscore then gs = p.gearscore end
	end
	return gs or 0
end

local function ownSoulLevel()
	if not soulProgressLib then return nil end
	local exp = soulProgressLib.GetCurrentExperience()
	if not exp then return nil end
	return soulProgressLib.GetSoulLevelForExperience( exp )
end

-- Target's soul (spark) level via the dev-provided unit.GetPlayerSoulLevel.
-- Undocumented in the corpus, so guarded: a client without it returns nil and
-- the spark value is omitted.
local function targetSoulLevel( id )
	if not unit.GetPlayerSoulLevel then return nil end
	local lvl = unit.GetPlayerSoulLevel( id )
	if type( lvl ) == "number" and lvl > 0 then return lvl end
	return nil
end

-- GS colour for the current target out of the LibGS cache. The payload comes
-- after the GS itself (which resolves the fast path below), so this is also
-- called straight from OnGearScoreAvailable (Inspect.lua).
function Target.TargetInfoLineStyle()
	if not Target.wtTargetInfoLine then return end
	local p = Inspect.GetLibGSParams and Inspect.GetLibGSParams( UnitEvents.roleUnit.target )
	local style = p and p.gearscoreStyle or GS_STYLE
	if style == _lastStyle then return end
	_lastStyle = style
	Target.wtTargetInfoLine:SetClassVal( "gsC", style )
end

-- refreshTarget passes the id whose existence it has just checked.
function Target.RefreshTargetInfoLine( liveId )
	if not Target.wtTargetInfoLine then return end
	if TestMode.active and TestMode.active.target then
		_last, _lastId, _lastResolved = nil, nil, false
		Target.wtTargetInfoLine:Show( false )
		return
	end
	local id = UnitEvents.roleUnit.target
	-- Fast path: same target whose GS is already resolved (>0). GS/spark are
	-- static per target, so nothing can change until the target does — skip the
	-- C-calls below. (While unresolved we fall through and keep polling, which is
	-- also what the inspect-completion hook relies on to fill the line in.)
	if id and id == _lastId and _lastResolved then return end
	local gs, spark
	-- avatar.IsInspectAllowed() is false where GS/spark are forbidden (e.g.
	-- battlegrounds) — skip both APIs there so the line just hides.
	if id and (id == liveId or object.IsExist( id )) and object.IsUnit( id )
			and object.IsPlayer( id ) and not object.IsPet( id )
			and avatar.IsInspectAllowed() then
		gs    = math.floor( targetGS( id ) )
		spark = targetSoulLevel( id ) or 0
	end
	_lastId       = id
	_lastResolved = (gs ~= nil and gs > 0)
	if gs then Target.TargetInfoLineStyle() end
	local key = gs and (gs .. "|" .. spark) or "off"
	if key == _last then return end
	_last = key
	if not gs then
		Target.wtTargetInfoLine:Show( false )
		return
	end
	Target.wtTargetInfoLine:SetVal( "gs",    userMods.ToWString( tostring( gs ) ) )
	Target.wtTargetInfoLine:SetVal( "spark", userMods.ToWString( tostring( spark ) ) )
	Target.wtTargetInfoLine:Show( true )
end

-- Hover tooltip: GS and spark level vs own values, plus patron/runes/artifact
-- details when LibGS auto-inspection has already delivered them.
function Target.OnReactionMuiTargetInfoHover( params )
	if TestMode.active and TestMode.active.target then return end
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( Target.wtTargetInfoLine ); return end
	local id = UnitEvents.roleUnit.target
	if not id or not object.IsExist( id ) then return end

	local lines = {}
	-- Skip GS/spark where inspect is forbidden (battlegrounds); the patron/runes/
	-- artefact lines below read the LibGS cache (no API call), so they still show.
	if avatar.IsInspectAllowed() then
		local tGS  = math.floor( targetGS( id ) )
		local myGS = 0
		local gsi  = avatar.GetGearScoreInfo()
		if type( gsi ) == "table" then myGS = gsi.currentValue or 0 end
		table.insert( lines, string.format( L.TIL_TT_GS, tGS, myGS, tGS - myGS ) )

		local tSpark  = targetSoulLevel( id ) or 0
		local mySpark = ownSoulLevel()
		if mySpark then
			table.insert( lines, string.format( L.TIL_TT_SPARK, tSpark, mySpark ) )
		else
			table.insert( lines, string.format( L.TIL_TT_SPARK_SOLO, tSpark ) )
		end
	end

	local values = nil
	local p = Inspect.GetLibGSParams and Inspect.GetLibGSParams( id )
	if p then
		if p.fairy then
			table.insert( lines, string.format( L.TIL_TT_FAIRY, tostring( p.fairy ) ) )
		end
		-- rune ranks slot by slot, in the colour LibGS gives the set
		local off, def = nil, nil
		if p.inspected and Inspect.InspectPayloadRunes then off, def = Inspect.InspectPayloadRunes( p ) end
		if off then
			table.insert( lines, L.TIL_TT_RUNES )
			values = { [ #lines ] = { Inspect.InspectRuneString( off, def ), p.runesStyle } }
		end
		if p.inspected and p.artefactLvl1 then
			table.insert( lines, string.format( L.TIL_TT_ARTS,
				p.artefactLvl1, p.artefactLvl2, p.artefactLvl3 ) )
		end
	end

	if ClassBar.ShowClassBarTooltip and #lines > 0 then
		ClassBar.ShowClassBarTooltip( table.concat( lines, "\n" ), params.x or 0, params.y or 0, values, Target.wtTargetInfoLine )
	elseif ClassBar.HideClassBarTooltip then
		ClassBar.HideClassBarTooltip( Target.wtTargetInfoLine )
	end
end

function Target:GearUpdated( _, params )
	-- Target frame line may be waiting on this GS (memoized — cheap no-op).
	if Target.RefreshTargetInfoLine then Target.RefreshTargetInfoLine() end
	if Target.TargetInfoLineStyle and params and params.unitId == UnitEvents.roleUnit.target then Target.TargetInfoLineStyle() end
end
