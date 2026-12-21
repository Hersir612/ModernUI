-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Player
--
-- Player-frame logic split out of Frames.lua so the file structure
-- mirrors Party.lua / Raid.lua / Minimap.lua. Hosts the cross-class
-- Resolve bar that lives under HP/MP — engine API for it is the unit-
-- level rage counter (unit.GetRage / EVENT_UNIT_RAGE_CHANGED), not the
-- GameDesigner variable "Resolve" (which doesn't exist in this build).
--------------------------------------------------------------------------------

local RESOLVE_COLOR = { r = 1.00, g = 0.50, b = 0.10, a = 0.95 }

local function resolveBg()
	if settings and settings.colors and settings.colors.groupBg then
		return settings.colors.groupBg
	end
	return { r = 0, g = 0, b = 0, a = 0.30 }
end

function bindPlayerResolveBar()
	if not wtPlayerResolveBar then return end
	wtPlayerResolveFill = wtPlayerResolveBar:GetChildChecked( "Fill",    false )
	wtPlayerResolveText = wtPlayerResolveBar:GetChildChecked( "BarText", false )
	wtPlayerResolveBar:SetBackgroundColor(resolveBg())
	if wtPlayerResolveFill then
		wtPlayerResolveFill:SetBackgroundColor(RESOLVE_COLOR)
	end
	wtPlayerResolveBar:Show(false)
end

-- Rage is event-driven (OnUnitRageChanged) but refreshPlayer calls this every
-- tick. Cache the last-applied rage + bar width so a steady rage skips the
-- setFillPercent call + string.format + both Show calls.
-- A rage change is a natural cache-miss (value differs) so the event path still
-- repaints; a portrait-layout resize changes barW, also a miss. Singleton
-- widget, so file-local scalars suffice. _lastResolveShown gates the bar's own
-- Show and forces a full repaint after any hide→show transition.
local _lastResolveRage  = nil
local _lastResolveBarW  = nil
local _lastResolveShown = nil

function refreshPlayerResolveBar()
	if not wtPlayerResolveBar then return end
	local id = roleUnit and roleUnit.player
	if not id or not object.IsExist( id ) then
		if _lastResolveShown ~= false then _lastResolveShown = false; wtPlayerResolveBar:Show(false) end
		return
	end
	local rage = muiTest and muiTest.player and muiTestPercent( common.GetAbsTimeMs(), 6 ) or unit.GetRage(id)
	if type( rage ) ~= "number" then
		if _lastResolveShown ~= false then _lastResolveShown = false; wtPlayerResolveBar:Show(false) end
		return
	end
	local p    = wtPlayerResolveBar:GetPlacementPlain()
	local barW = (type( p ) == "table" and p.sizeX) or 300
	if _lastResolveShown == true and _lastResolveRage == rage and _lastResolveBarW == barW then
		return
	end
	_lastResolveRage, _lastResolveBarW = rage, barW
	local frac = math.max( 0, math.min( 1, rage / 100 ) )
	if wtPlayerResolveFill then
		-- Rage is a 0-100 percent, so the shared smoothbars path applies as-is:
		-- engine-animated transition when smoothbars is on, dirty-checked snap
		-- when off (setFillPercent owns both plus the toggle-off cleanup).
		setFillPercent( wtPlayerResolveFill, rage, barW )
		wtPlayerResolveFill:Show(frac > 0)
	end
	if wtPlayerResolveText then
		setBarText( wtPlayerResolveText, string.format( "%d / 100", rage ) )
	end
	_lastResolveShown = true
	wtPlayerResolveBar:Show(true)
end

-- EVENT_UNIT_RAGE_CHANGED params: { unitId }. Filter to the avatar.
function OnUnitRageChanged( params )
	if not params or not roleUnit or not roleUnit.player then return end
	if params.unitId ~= roleUnit.player then return end
	refreshPlayerResolveBar()
end

-- Hover tooltip for the player HP bar — current/max HP + HP regen.
-- avatar.GetHealthRegen() returns a TABLE { base, talents, equipment, buffs,
-- effective, tickMs }, not a scalar. tickMs is the regen tick interval; the
-- stock tooltip shows "Регенерация: <effective>, интервал <tickMs/1000>с".
function OnReactionMuiPlayerHpHover( params )
	if muiTest and muiTest.player then return end
	if not params then return end
	if not params.active then if hideClassBarTooltip then hideClassBarTooltip() end; return end
	local id = roleUnit and roleUnit.player
	if not id then return end
	local info = hpInfo( id )
	if not info or not info.value or not info.limit or info.limit <= 0 then return end
	local hp, mhp = info.value, info.limit
	local pct = info.valuePercents or math.floor( hp / mhp * 100 )
	local style    = settings and settings.numberPrefixStyle
	local decimals = settings and settings.decimalLength
	local fmt = (L and L.MSG_PLAYER_HP_TOOLTIP)
		or "Здоровье: %s / %s (%d%%)"
	local txt = string.format( fmt, formatNumber( hp, style, decimals ),
		formatNumber( mhp, style, decimals ), pct )
	local r = avatar.GetHealthRegen()
	if type( r ) == "table" and type( r.effective ) == "number" and r.effective > 0 then
		local interval = math.floor( ((r.tickMs or 3000) / 1000) + 0.5 )
		local rfmt = (L and L.MSG_PLAYER_HP_REGEN)
			or "Регенерация: %d, интервал %dс"
		txt = txt .. "\n" .. string.format( rfmt, r.effective, interval )
	end
	if showClassBarTooltip then
		showClassBarTooltip( txt, params.x or 0, params.y or 0 )
	end
end

-- Hover tooltip for the resolve bar (reuses the ClassBarTooltip widget).
function OnReactionMuiResolveHover( params )
	if muiTest and muiTest.player then return end
	if not params then return end
	if not params.active then if hideClassBarTooltip then hideClassBarTooltip() end; return end
	local txt = L and L.MSG_PLAYER_RESOLVE_TOOLTIP
	if not txt or not showClassBarTooltip then return end
	showClassBarTooltip( txt, params.x or 0, params.y or 0 )
end

-- The id the player frame was last fully painted for (nil = not painted, or
-- hidden since). The health path only repaints on top of a full paint.
local _playerPainted = nil

-- HP bar, dead state and absorb — shared by the full refresh and the health path.
local function paintPlayerHealth( id )
	local dead = isDeadLive( id )
	local pInfo = hpInfoLive( id )
	local pBarW = liveBarW( wtPlayerHPBar )
	refreshBar( wtPlayerHPBar, wtPlayerHPFill, wtPlayerHPText,
		pInfo, hpFillColor( pInfo, dead, classColor( id ) ), pBarW, true )
	if dead then
		setBarText( wtPlayerHPText, L.STATE_DEAD )
		setFillPercent( wtPlayerHPFill, 100, pBarW )
	end
	-- A dead unit has no absorb to show.
	refreshAbsorb( wtPlayerHPAbsorb, wtPlayerHPFill, not dead and pInfo or nil, pBarW )
end

-- Combat indicator: show '!' glyph (CombatIcon TextView) while in combat.
-- The one criterion is the client's own combat flag of the avatar: the event
-- sets it at once, and the 500 ms tick (probe = true) asks the client again:
-- the client's "combat is over" event for the avatar is late or does not come
-- at all (seven times in twelve minutes of play, Allods Lua API errata), and the
-- glyph used to stay up until the next event. No log line here: the tick can
-- run inside a frame handler, where the client forbids common.Log*.
local function paintPlayerCombat( id, probe )
	if not wtPlayerCombat then return end
	if settings.combatIndicator then
		local inCombat = combatStatus[ id ]
		if inCombat == nil or probe then
			local live = object.IsInCombat( id ) == true
			inCombat = live
			combatStatus[ id ] = live
		end
		wtPlayerCombat:Show(inCombat)
	else
		wtPlayerCombat:Show(false)
	end
end

-- EVENT_OBJECT_HEALTH_CHANGED path (PE.lua roleHealth): the HP part only. Name,
-- buffs, combat icon and portrait have their own events and the 500 ms tick; a
-- health change used to repaint all of them. Falls back to the full refresh
-- until the frame has been painted for this unit.
function refreshPlayerHealth()
	if muiTest and muiTest.player then return end
	if uiHidden or not wtPlayerGroup then return end
	local id = roleUnit.player
	if not id or _playerPainted ~= id then refreshPlayer(); return end
	if not object.IsExist( id ) then return end
	paintPlayerHealth( id )
end

-- OnCombatStatusChanged (Init.lua) for the player: the icon, at once.
function refreshPlayerCombat()
	if uiHidden then return end
	local id = roleUnit.player
	if id and _playerPainted == id then paintPlayerCombat( id ) end
end

function refreshPlayer( nowMs )
	if muiTest and muiTest.player then
		updateLiveStrip( wtPlayerBuffsFrame, wtPlayerBuffs, roleUnit.player, settings.showPlayerBuffs, BUFF_MODE_SPLIT, nowMs )
		return
	end
	if uiHidden then return end
	if not wtPlayerGroup then return end
	-- The player frame can go while the rest stays: buffs, cast bar and aura
	-- bars keep their own switches. Both portraits are let go with it — the
	-- 3D one holds a scene slot — and refreshPortrait binds them again when
	-- the frame comes back.
	if settings and settings.showPlayer == false then
		_playerPainted = nil
		wtPlayerGroup:Show( false )
		if clearPortrait   then clearPortrait( "player" )   end
		if clearPortrait3D then clearPortrait3D( "player" ) end
		return
	end
	local id = roleUnit.player
	if not id then _playerPainted = nil; return end
	if not object.IsExist( id ) then _playerPainted = nil; return end

	setUnitName( wtPlayerName, id )
	paintPlayerHealth( id )
	-- MP bar removed: Allods doesn't have a generic mana pool; per-class
	-- resources live on the ClassBar / Resolve bar instead.
	local showBuffs = not (settings and settings.showPlayerBuffs == false)
	if showBuffs and not (muiTest and muiTest.buffs) then
		refreshBuffSlots( wtPlayerBuffs, id, BUFF_MODE_SPLIT, nil, nil, nil, nowMs )
	end

	paintPlayerCombat( id, true )

	_playerPainted = id
	wtPlayerGroup:Show( true )
	if wtPlayerBuffsFrame and not (muiTest and muiTest.buffs) then wtPlayerBuffsFrame:Show(showBuffs) end
	if assertReactorLocked then
		assertReactorLocked( wtPlayerName )
		assertReactorLocked( wtPlayerBuffsFrame )
	end
	if refreshPlayerResolveBar then refreshPlayerResolveBar() end
	if refreshPortrait then refreshPortrait( "player", id ) end
end
