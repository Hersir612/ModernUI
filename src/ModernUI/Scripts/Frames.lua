-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Frames
--
-- Target / Pet / ToT frame refresh + Target HP tooltip. Player frame lives
-- in Player.lua; cast-bar bookkeeping moved to Cast.lua.
--------------------------------------------------------------------------------

-- Threat edges: only touch the edge widgets on an aggro transition rather than
-- re-colouring + Show-ing all of them every refreshTarget tick. aggroOnMe is
-- recomputed each call, so a target change or combat/threat change is a natural
-- transition. The edge colour is a constant (settings.colors.threatHigh),
-- applied once (first time the edges light) and then it sticks on the widget.
local _lastThreatAggro = nil
local _threatColored   = false

-- The target's own MP bar is independent of the player's class resource.
local function paintTargetMana( id )
	if hasMana( id ) then
		refreshBar( wtTargetMPBar, wtTargetMPFill, wtTargetMPText,
			mpInfo( id ), manaColor( id ), liveBarW( wtTargetMPBar ) )
		wtTargetMPBar:Show( true )
	else
		wtTargetMPBar:Show( false )
	end
end

-- EVENT_OBJECT_MANA_CHANGED path (Init.lua OnManaChanged): repaint the MP bar
-- and nothing else. A full refreshTarget per mana tick redrew name, HP, buffs
-- and threat for a value that only this bar shows.
function refreshTargetMana()
	if muiTest and muiTest.target then return end
	if uiHidden or not wtTargetMPBar then return end
	if settings and settings.useStockTarget then return end
	local id = roleUnit.target
	if not id or not object.IsExist( id ) then return end
	paintTargetMana( id )
end

-- The id each frame was last fully painted for (nil = not painted, or hidden
-- since). A health path only repaints on top of a full paint.
local _targetPainted, _petPainted, _totPainted = nil, nil, nil

-- HP bar, dead state, range dim and absorb — shared by the full refresh and
-- the health path.
local function paintTargetHealth( id )
	local dead = isDeadLive( id )
	local tInfo = hpInfoLive( id )
	local tBarW = liveBarW( wtTargetHPBar )
	-- ElvUI Range: dim the HP fill when the target is beyond reach (same
	-- color-dim technique as the party dimUnavailable cue; SetFade does not
	-- cascade to children so panel alpha is not an option).
	local tFill = hpFillColor( tInfo, dead, classColor( id ) )
	if settings.rangeFadeTarget and not dead then
		local d = object.GetDistance(id)
		if d and d > (settings.rangeFadeDistance or 40) and dimColorAlpha then
			tFill = dimColorAlpha( tFill, settings.rangeFadeAlpha or 0.55 )
		end
	end
	refreshBar( wtTargetHPBar, wtTargetHPFill, wtTargetHPText,
		tInfo, tFill, tBarW, true )
	if dead then
		setBarText( wtTargetHPText, L.STATE_DEAD )
		setFillPercent( wtTargetHPFill, 100, tBarW )
	end
	-- A dead unit has no absorb to show.
	refreshAbsorb( wtTargetHPAbsorb, wtTargetHPFill, not dead and tInfo or nil, tBarW )
end

-- EVENT_OBJECT_HEALTH_CHANGED path (PE.lua roleHealth): the HP part only; name,
-- mana, buffs, threat, info line, PvP flag and portrait have their own events
-- and the 500 ms tick. Falls back to the full refresh until the frame has been
-- painted for this unit.
function refreshTargetHealth()
	if muiTest and muiTest.target then return end
	if uiHidden or not wtTargetGroup then return end
	local id = roleUnit.target
	if not id or _targetPainted ~= id then refreshTarget(); return end
	if not object.IsExist( id ) then return end
	paintTargetHealth( id )
end

function refreshTarget( nowMs )
	if muiTest and muiTest.target then
		updateLiveStrip( wtTargetBuffsFrame, wtTargetBuffs, roleUnit.target,
			settings.showTargetBuffs and not settings.useStockTarget, BUFF_MODE_TARGET_SPLIT, nowMs )
		return
	end
	if uiHidden then return end
	if not wtTargetGroup then return end
	if settings and settings.useStockTarget then
		_targetPainted = nil
		wtTargetGroup:Show( false )
		if wtTargetBuffsFrame and not (muiTest and muiTest.buffs) then wtTargetBuffsFrame:Show(false) end
		if clearPortrait then clearPortrait( "target" ) end
		if refreshPvpFlagFor then refreshPvpFlagFor( "target" ) end
		return
	end
	local id = roleUnit.target
	if not id or not object.IsExist( id ) then
		_targetPainted = nil
		wtTargetGroup:Show( false )
		if wtTargetBuffsFrame and not (muiTest and muiTest.buffs) then wtTargetBuffsFrame:Show(false) end
		if clearPortrait then clearPortrait( "target" ) end
		-- the square hides with the group; keep its own shown-state in step
		if refreshPvpFlagFor then refreshPvpFlagFor( "target" ) end
		return
	end
	setUnitName( wtTargetName, id )
	paintTargetHealth( id )
	paintTargetMana( id )
	local showBuffs = not (settings and settings.showTargetBuffs == false)
	if showBuffs and not (muiTest and muiTest.buffs) then
		refreshBuffSlots( wtTargetBuffs, id, BUFF_MODE_TARGET_SPLIT, nil, nil, nil, nowMs )
	end

	-- Threat indicator: thin red border around the target frame when target's
	-- target == player (i.e. it's attacking us). Only fires when the player
	-- is in a group or raid — in solo every mob you target attacks you, so
	-- the indicator carries no useful information.
	local aggroOnMe = false
	if settings.showThreat then
		local inGroupOrRaid = group.IsExist() or raid.IsExist()
		if inGroupOrRaid then
			local inCombat = object.IsInCombat(id) == true
			if inCombat then
				aggroOnMe = unit.GetTarget(id) == roleUnit.player
			end
		end
	end
	if wtTargetThreatEdges and _lastThreatAggro ~= aggroOnMe then
		_lastThreatAggro = aggroOnMe
		for _, edge in ipairs( wtTargetThreatEdges ) do
			if edge then
				if aggroOnMe and settings.colors.threatHigh and not _threatColored then
					edge:SetBackgroundColor(settings.colors.threatHigh)
				end
				edge:Show(aggroOnMe)
			end
		end
		if aggroOnMe and settings.colors.threatHigh then _threatColored = true end
	end

	if refreshTargetInfoLine then refreshTargetInfoLine( id ) end
	-- The target PvP flag isn't event-refreshed on target change
	-- (EVENT_UNIT_PVP_FLAG_CHANGED only fires on actual flag state changes), so
	-- refresh it here or the square stays hidden for a freshly acquired target
	-- until the setting is toggled. The target's square only: the player's
	-- rides the 500 ms tick.
	if refreshPvpFlagFor then refreshPvpFlagFor( "target" ) end

	_targetPainted = id
	wtTargetGroup:Show( true )
	if wtTargetBuffsFrame and not (muiTest and muiTest.buffs) then wtTargetBuffsFrame:Show(showBuffs) end
	if assertReactorLocked then
		assertReactorLocked( wtTargetName )
		assertReactorLocked( wtTargetBuffsFrame )
	end
	if refreshPortrait then refreshPortrait( "target", id ) end
end

local function paintMiniHealth( barW, fillW, textW, id, absorbW )
	local dead = isDeadLive( id )
	local info = hpInfoLive( id )
	local liveW = liveBarW( barW, MINI_BAR_WIDTH )
	refreshBar( barW, fillW, textW,
		info, hpFillColor( info, dead, classColor( id ) ), liveW )
	if dead then
		setBarText( textW, L.STATE_DEAD )
		setFillPercent( fillW, 100, liveW )
	end
	-- A dead unit has no absorb to show.
	refreshAbsorb( absorbW, fillW, not dead and info or nil, liveW )
end

-- Returns true when the frame was painted for `id`, false when it was hidden.
function refreshMini( group, nameW, barW, fillW, textW, id, absorbW )
	if uiHidden then return false end
	if not group then return false end
	if not id or not object.IsExist( id ) then
		group:Show(false)
		return false
	end
	setUnitName( nameW, id )
	paintMiniHealth( barW, fillW, textW, id, absorbW )
	group:Show(true)
	if assertReactorLocked then assertReactorLocked( nameW ) end
	return true
end

function refreshPet()
	if muiTest and muiTest.pet then return end
	if not settings.showPet or settings.useStockPet then
		_petPainted = nil
		if wtPetGroup then wtPetGroup:Show(false) end
		if clearPortrait then clearPortrait( "pet" ) end
		return
	end
	local id = roleUnit.pet
	_petPainted = refreshMini( wtPetGroup, wtPetName, wtPetHPBar, wtPetHPFill, wtPetHPText,
		id, wtPetHPAbsorb ) and id or nil
	if refreshPortrait then refreshPortrait( "pet", id ) end
end

function refreshToT( nowMs )
	if muiTest and muiTest.tot then return end
	if not settings.showToT or settings.useStockToT then
		_totPainted = nil
		if wtToTGroup then wtToTGroup:Show(false) end
		if clearPortrait then clearPortrait( "tot" ) end
		return
	end
	local id = roleUnit.tot
	_totPainted = refreshMini( wtToTGroup, wtToTName, wtToTHPBar, wtToTHPFill, wtToTHPText,
		id, wtToTHPAbsorb ) and id or nil
	refreshBuffSlots( wtToTBuffs, id, BUFF_MODE_SPLIT, nil, nil, nil, nowMs )
	if refreshPortrait then refreshPortrait( "tot", id ) end
end

-- EVENT_OBJECT_HEALTH_CHANGED paths for the mini frames (PE.lua roleHealth):
-- the HP part only, on top of a full paint for this unit.
function refreshPetHealth()
	if muiTest and muiTest.pet then return end
	if uiHidden then return end
	local id = roleUnit.pet
	if not id or _petPainted ~= id then refreshPet(); return end
	if not object.IsExist( id ) then return end
	paintMiniHealth( wtPetHPBar, wtPetHPFill, wtPetHPText, id, wtPetHPAbsorb )
end

function refreshToTHealth()
	if muiTest and muiTest.tot then return end
	if uiHidden then return end
	local id = roleUnit.tot
	if not id or _totPainted ~= id then refreshToT(); return end
	if not object.IsExist( id ) then return end
	paintMiniHealth( wtToTHPBar, wtToTHPFill, wtToTHPText, id, wtToTHPAbsorb )
end

-- Hover tooltip for the target HP bar. Friendlies (players, pets, party,
-- some NPCs) expose exact HP — render the full "Здоровье: 512k / 826k (62%)".
-- Enemies/most mobs only expose valuePercents (info.value and info.limit are
-- nil per object.GetHealthInfo doc) — fall back to the percent-only readout.
function OnReactionMuiTargetHpHover( params )
	if muiTest and muiTest.target then return end
	if not params then return end
	if not params.active then if hideClassBarTooltip then hideClassBarTooltip() end; return end
	local id = roleUnit and roleUnit.target
	if not id then return end
	local info = hpInfo( id )
	if not info then return end
	local pct = info.valuePercents
	if not pct and info.value and info.limit and info.limit > 0 then
		pct = math.floor( info.value / info.limit * 100 )
	end
	if type( pct ) ~= "number" then return end
	local txt
	if info.value and info.limit and info.limit > 0 then
		local style    = settings and settings.numberPrefixStyle
		local decimals = settings and settings.decimalLength
		local fmt = (L and L.MSG_TARGET_HP_FULL) or "Здоровье: %s / %s (%d%%)"
		txt = string.format( fmt, formatNumber( info.value, style, decimals ),
			formatNumber( info.limit, style, decimals ), pct )
	else
		local fmt = (L and L.MSG_TARGET_HP_TOOLTIP) or "Здоровье: %d%%"
		txt = string.format( fmt, pct )
	end
	if showClassBarTooltip then
		showClassBarTooltip( txt, params.x or 0, params.y or 0 )
	end
end
