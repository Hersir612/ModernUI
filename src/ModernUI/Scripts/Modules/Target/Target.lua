-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local Bars = E.Bars
local ClassBar = E.ClassBar
local Config = E.Config
local Portraits = E.Portraits
local Pvp = E.Pvp
local Target = E.Target
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents
local Units = E.Units
local Visibility = E.Visibility
local Widgets = E.Widgets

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
	if Units.HasMana( id ) then
		Bars.RefreshBar( Target.wtTargetMPBar, Target.wtTargetMPFill, Target.wtTargetMPText,
			Units.MpInfo( id ), Units.ManaColor( id ), Bars.LiveBarW( Target.wtTargetMPBar ) )
		Target.wtTargetMPBar:Show( true )
	else
		Target.wtTargetMPBar:Show( false )
	end
end

-- EVENT_OBJECT_MANA_CHANGED path (Init.lua OnManaChanged): repaint the MP bar
-- and nothing else. A full refreshTarget per mana tick redrew name, HP, buffs
-- and threat for a value that only this bar shows.
function Target.RefreshTargetMana()
	if TestMode.active and TestMode.active.target then return end
	if Visibility.uiHidden or not Target.wtTargetMPBar then return end
	if Config.profile and Config.profile.useStockTarget then return end
	local id = UnitEvents.roleUnit.target
	if not id or not object.IsExist( id ) then return end
	paintTargetMana( id )
end

-- The id each frame was last fully painted for (nil = not painted, or hidden
-- since). A health path only repaints on top of a full paint.
local _targetPainted, _petPainted, _totPainted = nil, nil, nil

-- HP bar, dead state, range dim and absorb — shared by the full refresh and
-- the health path.
local function paintTargetHealth( id )
	local dead = Units.IsDeadLive( id )
	local tInfo = Units.HpInfoLive( id )
	local tBarW = Bars.LiveBarW( Target.wtTargetHPBar )
	-- ElvUI Range: dim the HP fill when the target is beyond reach (same
	-- color-dim technique as the party dimUnavailable cue; SetFade does not
	-- cascade to children so panel alpha is not an option).
	local tFill = Bars.HpFillColor( tInfo, dead, Units.ClassColor( id ) )
	if Config.profile.rangeFadeTarget and not dead then
		local d = object.GetDistance(id)
		if d and d > (Config.profile.rangeFadeDistance or 40) and Bars.DimColorAlpha then
			tFill = Bars.DimColorAlpha( tFill, Config.profile.rangeFadeAlpha or 0.55 )
		end
	end
	Bars.RefreshBar( Target.wtTargetHPBar, Target.wtTargetHPFill, Target.wtTargetHPText,
		tInfo, tFill, tBarW, true )
	if dead then
		Bars.SetBarText( Target.wtTargetHPText, L.STATE_DEAD )
		Bars.SetFillPercent( Target.wtTargetHPFill, 100, tBarW )
	end
	-- A dead unit has no absorb to show.
	Bars.RefreshAbsorb( Target.wtTargetHPAbsorb, Target.wtTargetHPFill, not dead and tInfo or nil, tBarW )
end

-- EVENT_OBJECT_HEALTH_CHANGED path (UnitEvents.lua roleHealth): the HP part only; name,
-- mana, buffs, threat, info line, PvP flag and portrait have their own events
-- and the 500 ms tick. Falls back to the full refresh until the frame has been
-- painted for this unit.
function Target.RefreshTargetHealth()
	if TestMode.active and TestMode.active.target then return end
	if Visibility.uiHidden or not Target.wtTargetGroup then return end
	local id = UnitEvents.roleUnit.target
	if not id or _targetPainted ~= id then Target.RefreshTarget(); return end
	if not object.IsExist( id ) then return end
	paintTargetHealth( id )
end

function Target.RefreshTarget( nowMs, aurasOnly )
	if TestMode.active and TestMode.active.target then
		Auras.UpdateLiveStrip( Target.wtTargetBuffsFrame, Target.wtTargetBuffs, UnitEvents.roleUnit.target,
			Config.profile.showTargetBuffs and not Config.profile.useStockTarget, Auras.BUFF_MODE_TARGET_SPLIT, nowMs )
		return
	end
	if Visibility.uiHidden then return end
	if not Target.wtTargetGroup then return end
	if Config.profile and Config.profile.useStockTarget then
		_targetPainted = nil
		Target.wtTargetGroup:Show( false )
		if Target.wtTargetBuffsFrame and not (TestMode.active and TestMode.active.buffs) then Target.wtTargetBuffsFrame:Show(false) end
		if Portraits.ClearPortrait then Portraits.ClearPortrait( "target" ) end
		if Pvp.RefreshPvpFlagFor then Pvp.RefreshPvpFlagFor( "target" ) end
		return
	end
	local id = UnitEvents.roleUnit.target
	if not id or not object.IsExist( id ) then
		_targetPainted = nil
		Target.wtTargetGroup:Show( false )
		if Target.wtTargetBuffsFrame and not (TestMode.active and TestMode.active.buffs) then Target.wtTargetBuffsFrame:Show(false) end
		if Portraits.ClearPortrait then Portraits.ClearPortrait( "target" ) end
		-- the square hides with the group; keep its own shown-state in step
		if Pvp.RefreshPvpFlagFor then Pvp.RefreshPvpFlagFor( "target" ) end
		return
	end
	local showBuffs = not (Config.profile and Config.profile.showTargetBuffs == false)
	-- Only skip the rest of the frame after a complete paint for this id.
	-- UnitEvents requests a full paint when a health update is pending.
	local stripOnly = aurasOnly and _targetPainted == id
	if not stripOnly then
		Bars.SetUnitName( Target.wtTargetName, id )
		paintTargetHealth( id )
		paintTargetMana( id )
	end
	if showBuffs and not (TestMode.active and TestMode.active.buffs) then
		Auras.RefreshBuffSlots( Target.wtTargetBuffs, id, Auras.BUFF_MODE_TARGET_SPLIT, nil, nil, nil, nowMs )
	end
	if stripOnly then return end

	-- Threat indicator: thin red border around the target frame when target's
	-- target == player (i.e. it's attacking us). Only fires when the player
	-- is in a group or raid — in solo every mob you target attacks you, so
	-- the indicator carries no useful information.
	local aggroOnMe = false
	if Config.profile.showThreat then
		local inGroupOrRaid = group.IsExist() or raid.IsExist()
		if inGroupOrRaid then
			local inCombat = object.IsInCombat(id) == true
			if inCombat then
				aggroOnMe = unit.GetTarget(id) == UnitEvents.roleUnit.player
			end
		end
	end
	if Target.wtTargetThreatEdges and _lastThreatAggro ~= aggroOnMe then
		_lastThreatAggro = aggroOnMe
		for _, edge in ipairs( Target.wtTargetThreatEdges ) do
			if edge then
				if aggroOnMe and Config.profile.colors.threatHigh and not _threatColored then
					edge:SetBackgroundColor(Config.profile.colors.threatHigh)
				end
				edge:Show(aggroOnMe)
			end
		end
		if aggroOnMe and Config.profile.colors.threatHigh then _threatColored = true end
	end

	if Target.RefreshTargetInfoLine then Target.RefreshTargetInfoLine( id ) end
	-- The target PvP flag isn't event-refreshed on target change
	-- (EVENT_UNIT_PVP_FLAG_CHANGED only fires on actual flag state changes), so
	-- refresh it here or the square stays hidden for a freshly acquired target
	-- until the setting is toggled. The target's square only: the player's
	-- rides the 500 ms tick.
	if Pvp.RefreshPvpFlagFor then Pvp.RefreshPvpFlagFor( "target" ) end

	_targetPainted = id
	Target.wtTargetGroup:Show( true )
	if Target.wtTargetBuffsFrame and not (TestMode.active and TestMode.active.buffs) then Target.wtTargetBuffsFrame:Show(showBuffs) end
	if Widgets.AssertReactorLocked then
		Widgets.AssertReactorLocked( Target.wtTargetName )
		Widgets.AssertReactorLocked( Target.wtTargetBuffsFrame )
	end
	if Portraits.RefreshPortrait then Portraits.RefreshPortrait( "target", id ) end
end

local function paintMiniHealth( barW, fillW, textW, id, absorbW )
	local dead = Units.IsDeadLive( id )
	local info = Units.HpInfoLive( id )
	local liveW = Bars.LiveBarW( barW, E.Constants.MINI_BAR_WIDTH )
	Bars.RefreshBar( barW, fillW, textW,
		info, Bars.HpFillColor( info, dead, Units.ClassColor( id ) ), liveW )
	if dead then
		Bars.SetBarText( textW, L.STATE_DEAD )
		Bars.SetFillPercent( fillW, 100, liveW )
	end
	-- A dead unit has no absorb to show.
	Bars.RefreshAbsorb( absorbW, fillW, not dead and info or nil, liveW )
end

-- Returns true when the frame was painted for `id`, false when it was hidden.
function Target.RefreshMini( group, nameW, barW, fillW, textW, id, absorbW )
	if Visibility.uiHidden then return false end
	if not group then return false end
	if not id or not object.IsExist( id ) then
		group:Show(false)
		return false
	end
	Bars.SetUnitName( nameW, id )
	paintMiniHealth( barW, fillW, textW, id, absorbW )
	group:Show(true)
	if Widgets.AssertReactorLocked then Widgets.AssertReactorLocked( nameW ) end
	return true
end

function Target.RefreshPet()
	if TestMode.active and TestMode.active.pet then return end
	if not Config.profile.showPet or Config.profile.useStockPet then
		_petPainted = nil
		if Target.wtPetGroup then Target.wtPetGroup:Show(false) end
		if Portraits.ClearPortrait then Portraits.ClearPortrait( "pet" ) end
		return
	end
	local id = UnitEvents.roleUnit.pet
	_petPainted = Target.RefreshMini( Target.wtPetGroup, Target.wtPetName, Target.wtPetHPBar, Target.wtPetHPFill, Target.wtPetHPText,
		id, Target.wtPetHPAbsorb ) and id or nil
	if Portraits.RefreshPortrait then Portraits.RefreshPortrait( "pet", id ) end
end

function Target.RefreshToT( nowMs, aurasOnly )
	if TestMode.active and TestMode.active.tot then return end
	if not Config.profile.showToT or Config.profile.useStockToT then
		_totPainted = nil
		if Target.wtToTGroup then Target.wtToTGroup:Show(false) end
		if Portraits.ClearPortrait then Portraits.ClearPortrait( "tot" ) end
		return
	end
	local id = UnitEvents.roleUnit.tot
	if aurasOnly and id and _totPainted == id and object.IsExist( id ) then
		Auras.RefreshBuffSlots( Target.wtToTBuffs, id, Auras.BUFF_MODE_SPLIT, nil, nil, nil, nowMs )
		return
	end
	_totPainted = Target.RefreshMini( Target.wtToTGroup, Target.wtToTName, Target.wtToTHPBar, Target.wtToTHPFill, Target.wtToTHPText,
		id, Target.wtToTHPAbsorb ) and id or nil
	Auras.RefreshBuffSlots( Target.wtToTBuffs, id, Auras.BUFF_MODE_SPLIT, nil, nil, nil, nowMs )
	if Portraits.RefreshPortrait then Portraits.RefreshPortrait( "tot", id ) end
end

-- EVENT_OBJECT_HEALTH_CHANGED paths for the mini frames (UnitEvents.lua roleHealth):
-- the HP part only, on top of a full paint for this unit.
function Target.RefreshPetHealth()
	if TestMode.active and TestMode.active.pet then return end
	if Visibility.uiHidden then return end
	local id = UnitEvents.roleUnit.pet
	if not id or _petPainted ~= id then Target.RefreshPet(); return end
	if not object.IsExist( id ) then return end
	paintMiniHealth( Target.wtPetHPBar, Target.wtPetHPFill, Target.wtPetHPText, id, Target.wtPetHPAbsorb )
end

function Target.RefreshToTHealth()
	if TestMode.active and TestMode.active.tot then return end
	if Visibility.uiHidden then return end
	local id = UnitEvents.roleUnit.tot
	if not id or _totPainted ~= id then Target.RefreshToT(); return end
	if not object.IsExist( id ) then return end
	paintMiniHealth( Target.wtToTHPBar, Target.wtToTHPFill, Target.wtToTHPText, id, Target.wtToTHPAbsorb )
end

-- Hover tooltip for the target HP bar. Friendlies (players, pets, party,
-- some NPCs) expose exact HP — render the full "Здоровье: 512k / 826k (62%)".
-- Enemies/most mobs only expose valuePercents (info.value and info.limit are
-- nil per object.GetHealthInfo doc) — fall back to the percent-only readout.
function Target.OnReactionMuiTargetHpHover( params )
	if TestMode.active and TestMode.active.target then return end
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( Target.wtTargetHPBar ); return end
	local id = UnitEvents.roleUnit and UnitEvents.roleUnit.target
	if not id then return end
	local info = Units.HpInfo( id )
	if not info then return end
	local pct = info.valuePercents
	if not pct and info.value and info.limit and info.limit > 0 then
		pct = math.floor( info.value / info.limit * 100 )
	end
	if type( pct ) ~= "number" then return end
	local txt
	if info.value and info.limit and info.limit > 0 then
		local style    = Config.profile and Config.profile.numberPrefixStyle
		local decimals = Config.profile and Config.profile.decimalLength
		local fmt = (L and L.MSG_TARGET_HP_FULL) or "Здоровье: %s / %s (%d%%)"
		txt = string.format( fmt, Units.FormatNumber( info.value, style, decimals ),
			Units.FormatNumber( info.limit, style, decimals ), pct )
	else
		local fmt = (L and L.MSG_TARGET_HP_TOOLTIP) or "Здоровье: %d%%"
		txt = string.format( fmt, pct )
	end
	if ClassBar.ShowClassBarTooltip then
		ClassBar.ShowClassBarTooltip( txt, params.x or 0, params.y or 0, nil, Target.wtTargetHPBar )
	end
end
