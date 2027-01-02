-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local Bars = E.Bars
local ClassBar = E.ClassBar
local Config = E.Config
local Player = E.Player
local Portraits = E.Portraits
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents
local Units = E.Units
local Visibility = E.Visibility
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: Player
--
-- Player-frame logic split out of Target.lua so the file structure
-- mirrors Party.lua / Raid.lua / Minimap.lua. Hosts the cross-class
-- Resolve bar that lives under HP/MP — engine API for it is the unit-
-- level rage counter (unit.GetRage / EVENT_UNIT_RAGE_CHANGED), not the
-- GameDesigner variable "Resolve" (which doesn't exist in this build).
--------------------------------------------------------------------------------

local RESOLVE_COLOR = { r = 1.00, g = 0.50, b = 0.10, a = 0.95 }

local function resolveBg()
	if Config.profile and Config.profile.colors and Config.profile.colors.groupBg then
		return Config.profile.colors.groupBg
	end
	return { r = 0, g = 0, b = 0, a = 0.30 }
end

function Player.BindPlayerResolveBar()
	if not Player.wtPlayerResolveBar then return end
	Player.wtPlayerResolveFill = Player.wtPlayerResolveBar:GetChildChecked( "Fill",    false )
	Player.wtPlayerResolveText = Player.wtPlayerResolveBar:GetChildChecked( "BarText", false )
	Player.wtPlayerResolveBar:SetBackgroundColor(resolveBg())
	if Player.wtPlayerResolveFill then
		Player.wtPlayerResolveFill:SetBackgroundColor(RESOLVE_COLOR)
	end
	Player.wtPlayerResolveBar:Show(false)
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

function Player.RefreshPlayerResolveBar()
	if not Player.wtPlayerResolveBar then return end
	local id = UnitEvents.roleUnit and UnitEvents.roleUnit.player
	if not id or not object.IsExist( id ) then
		if _lastResolveShown ~= false then _lastResolveShown = false; Player.wtPlayerResolveBar:Show(false) end
		return
	end
	local rage = TestMode.active and TestMode.active.player and TestMode.MuiTestPercent( common.GetAbsTimeMs(), 6 ) or unit.GetRage(id)
	if type( rage ) ~= "number" then
		if _lastResolveShown ~= false then _lastResolveShown = false; Player.wtPlayerResolveBar:Show(false) end
		return
	end
	local p    = Player.wtPlayerResolveBar:GetPlacementPlain()
	local barW = (type( p ) == "table" and p.sizeX) or 300
	if _lastResolveShown == true and _lastResolveRage == rage and _lastResolveBarW == barW then
		return
	end
	_lastResolveRage, _lastResolveBarW = rage, barW
	local frac = math.max( 0, math.min( 1, rage / 100 ) )
	if Player.wtPlayerResolveFill then
		-- Rage is a 0-100 percent, so the shared smoothbars path applies as-is:
		-- engine-animated transition when smoothbars is on, dirty-checked snap
		-- when off (setFillPercent owns both plus the toggle-off cleanup).
		Bars.SetFillPercent( Player.wtPlayerResolveFill, rage, barW )
		Player.wtPlayerResolveFill:Show(frac > 0)
	end
	if Player.wtPlayerResolveText then
		Bars.SetBarText( Player.wtPlayerResolveText, string.format( "%d / 100", rage ) )
	end
	_lastResolveShown = true
	Player.wtPlayerResolveBar:Show(true)
end

-- EVENT_UNIT_RAGE_CHANGED params: { unitId }. Filter to the avatar.
function Player.OnUnitRageChanged( params )
	if not params or not UnitEvents.roleUnit or not UnitEvents.roleUnit.player then return end
	if params.unitId ~= UnitEvents.roleUnit.player then return end
	Player.RefreshPlayerResolveBar()
end

-- Hover tooltip for the player HP bar — current/max HP + HP regen.
-- avatar.GetHealthRegen() returns a TABLE { base, talents, equipment, buffs,
-- effective, tickMs }, not a scalar. tickMs is the regen tick interval; the
-- stock tooltip shows "Регенерация: <effective>, интервал <tickMs/1000>с".
function Player.OnReactionMuiPlayerHpHover( params )
	if TestMode.active and TestMode.active.player then return end
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( Player.wtPlayerHPBar ); return end
	local id = UnitEvents.roleUnit and UnitEvents.roleUnit.player
	if not id then return end
	local info = Units.HpInfo( id )
	if not info or not info.value or not info.limit or info.limit <= 0 then return end
	local hp, mhp = info.value, info.limit
	local pct = info.valuePercents or math.floor( hp / mhp * 100 )
	local style    = Config.profile and Config.profile.numberPrefixStyle
	local decimals = Config.profile and Config.profile.decimalLength
	local fmt = (L and L.MSG_PLAYER_HP_TOOLTIP)
		or "Здоровье: %s / %s (%d%%)"
	local txt = string.format( fmt, Units.FormatNumber( hp, style, decimals ),
		Units.FormatNumber( mhp, style, decimals ), pct )
	local r = avatar.GetHealthRegen()
	if type( r ) == "table" and type( r.effective ) == "number" and r.effective > 0 then
		local interval = math.floor( ((r.tickMs or 3000) / 1000) + 0.5 )
		local rfmt = (L and L.MSG_PLAYER_HP_REGEN)
			or "Регенерация: %d, интервал %dс"
		txt = txt .. "\n" .. string.format( rfmt, r.effective, interval )
	end
	if ClassBar.ShowClassBarTooltip then
		ClassBar.ShowClassBarTooltip( txt, params.x or 0, params.y or 0, nil, Player.wtPlayerHPBar )
	end
end

-- Hover tooltip for the resolve bar (reuses the ClassBarTooltip widget).
function Player.OnReactionMuiResolveHover( params )
	if TestMode.active and TestMode.active.player then return end
	if not params then return end
	if not params.active then ClassBar.HideClassBarTooltip( Player.wtPlayerResolveBar ); return end
	local txt = L and L.MSG_PLAYER_RESOLVE_TOOLTIP
	if not txt or not ClassBar.ShowClassBarTooltip then return end
	ClassBar.ShowClassBarTooltip( txt, params.x or 0, params.y or 0, nil, Player.wtPlayerResolveBar )
end

-- The id the player frame was last fully painted for (nil = not painted, or
-- hidden since). The health path only repaints on top of a full paint.
local _playerPainted = nil

-- HP bar, dead state and absorb — shared by the full refresh and the health path.
local function paintPlayerHealth( id )
	local dead = Units.IsDeadLive( id )
	local pInfo = Units.HpInfoLive( id )
	local pBarW = Bars.LiveBarW( Player.wtPlayerHPBar )
	Bars.RefreshBar( Player.wtPlayerHPBar, Player.wtPlayerHPFill, Player.wtPlayerHPText,
		pInfo, Bars.HpFillColor( pInfo, dead, Units.ClassColor( id ) ), pBarW, true )
	if dead then
		Bars.SetBarText( Player.wtPlayerHPText, L.STATE_DEAD )
		Bars.SetFillPercent( Player.wtPlayerHPFill, 100, pBarW )
	end
	-- A dead unit has no absorb to show.
	Bars.RefreshAbsorb( Player.wtPlayerHPAbsorb, Player.wtPlayerHPFill, not dead and pInfo or nil, pBarW )
end

-- Combat indicator: show '!' glyph (CombatIcon TextView) while in combat.
-- The one criterion is the client's own combat flag of the avatar: the event
-- sets it at once, and the 500 ms tick (probe = true) asks the client again:
-- the client's "combat is over" event for the avatar is late or does not come
-- at all (seven times in twelve minutes of play, Allods Lua API errata), and the
-- glyph used to stay up until the next event. No log line here: the tick can
-- run inside a frame handler, where the client forbids common.Log*.
local function paintPlayerCombat( id, probe )
	if not Player.wtPlayerCombat then return end
	if Config.profile.combatIndicator then
		local inCombat = Units.combatStatus[ id ]
		if inCombat == nil or probe then
			local live = object.IsInCombat( id ) == true
			inCombat = live
			Units.combatStatus[ id ] = live
		end
		Player.wtPlayerCombat:Show(inCombat)
	else
		Player.wtPlayerCombat:Show(false)
	end
end

-- EVENT_OBJECT_HEALTH_CHANGED path (UnitEvents.lua roleHealth): the HP part only. Name,
-- buffs, combat icon and portrait have their own events and the 500 ms tick; a
-- health change used to repaint all of them. Falls back to the full refresh
-- until the frame has been painted for this unit.
function Player.RefreshPlayerHealth()
	if TestMode.active and TestMode.active.player then return end
	if Visibility.uiHidden or not Player.wtPlayerGroup then return end
	local id = UnitEvents.roleUnit.player
	if not id or _playerPainted ~= id then Player.RefreshPlayer(); return end
	if not object.IsExist( id ) then return end
	paintPlayerHealth( id )
end

-- OnCombatStatusChanged (Init.lua) for the player: the icon, at once.
function Player.RefreshPlayerCombat()
	if Visibility.uiHidden then return end
	local id = UnitEvents.roleUnit.player
	if id and _playerPainted == id then paintPlayerCombat( id ) end
end

function Player.RefreshPlayer( nowMs, aurasOnly )
	if TestMode.active and TestMode.active.player then
		Auras.UpdateLiveStrip( Player.wtPlayerBuffsFrame, Player.wtPlayerBuffs, UnitEvents.roleUnit.player, Config.profile.showPlayerBuffs, Auras.BUFF_MODE_SPLIT, nowMs )
		return
	end
	if Visibility.uiHidden then return end
	if not Player.wtPlayerGroup then return end
	-- The player frame can go while the rest stays: buffs, cast bar and aura
	-- bars keep their own switches. Both portraits are let go with it — the
	-- 3D one holds a scene slot — and refreshPortrait binds them again when
	-- the frame comes back.
	if Config.profile and (Config.profile.showPlayer == false or Config.ClassStockPlayer()) then
		if Config.ClassStockPlayer() then
			Auras.UpdateLiveStrip( Player.wtPlayerBuffsFrame, Player.wtPlayerBuffs, UnitEvents.roleUnit.player,
				Config.profile.showPlayerBuffs, Auras.BUFF_MODE_SPLIT, nowMs )
		end
		_playerPainted = nil
		Player.wtPlayerGroup:Show( false )
		if Portraits.ClearPortrait   then Portraits.ClearPortrait( "player" )   end
		if Portraits.ClearPortrait3D then Portraits.ClearPortrait3D( "player" ) end
		return
	end
	local id = UnitEvents.roleUnit.player
	if not id then _playerPainted = nil; return end
	if not object.IsExist( id ) then _playerPainted = nil; return end

	local showBuffs = not (Config.profile and Config.profile.showPlayerBuffs == false)
	-- Only skip the rest of the frame after a complete paint for this id.
	-- UnitEvents requests a full paint when a health update is pending.
	local stripOnly = aurasOnly and _playerPainted == id
	if not stripOnly then
		Bars.SetUnitName( Player.wtPlayerName, id )
		paintPlayerHealth( id )
	end
	if showBuffs and not (TestMode.active and TestMode.active.buffs) then
		Auras.RefreshBuffSlots( Player.wtPlayerBuffs, id, Auras.BUFF_MODE_SPLIT, nil, nil, nil, nowMs )
	end
	if stripOnly then return end

	paintPlayerCombat( id, true )

	_playerPainted = id
	Player.wtPlayerGroup:Show( true )
	if Player.wtPlayerBuffsFrame and not (TestMode.active and TestMode.active.buffs) then Player.wtPlayerBuffsFrame:Show(showBuffs) end
	if Widgets.AssertReactorLocked then
		Widgets.AssertReactorLocked( Player.wtPlayerName )
		Widgets.AssertReactorLocked( Player.wtPlayerBuffsFrame )
	end
	if Player.RefreshPlayerResolveBar then Player.RefreshPlayerResolveBar() end
	if Portraits.RefreshPortrait then Portraits.RefreshPortrait( "player", id ) end
end
