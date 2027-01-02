-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local Config = E.Config
local Player = E.Player
local Pvp = E.Pvp
local Target = E.Target
local UnitEvents = E.UnitEvents

--------------------------------------------------------------------------------
-- ModernUI :: PvpFlag
--
-- A small coloured square in the reserved column to the LEFT of the Player
-- and Target name (PlayerName / TargetName were shifted +18px in their XDB
-- to make room). It mirrors the war-flag (Флаг войны) status the stock UI
-- shows in its buff tooltip, matching the colour the stock tooltip paints
-- the state word in:
--   * raised permanently — "Поднят вами" / server-forced   → red    (атакуют)
--   * raised temporarily — "Поднят на время" (timeLeft set) → orange (ещё атакуют)
--   * lowered            — "Спущен" (не могут атаковать)    → green  (safe)
--
-- Source: unit.GetPvPFlagInfo(id) → { isOn, serverFlag, playerFlag,
-- timeLeft = { h, m, s, overallMs } }. Live updates arrive via
-- EVENT_UNIT_PVP_FLAG_CHANGED (fires for any unit; we only act on the
-- player / current target). Built like the ReadyCheck swatch: an outer
-- panel painted in the border colour + an inner 14×14 fill carrying the
-- state colour, so the square reads with a 1px dark edge.
--------------------------------------------------------------------------------

local FLAG_BORDER = { r = 0.05, g = 0.05, b = 0.05, a = 1.00 }
local FLAG_RAISED    = { r = 0.90, g = 0.20, b = 0.20, a = 1.00 }  -- raised (hostile can attack)
local FLAG_TEMPORARY = { r = 0.95, g = 0.55, b = 0.10, a = 1.00 }  -- counting down (still attackable)
local FLAG_LOWERED   = { r = 0.20, g = 0.80, b = 0.25, a = 1.00 }  -- safe (hostile cannot attack)

-- applyPortraitLayout shifts the name right by PVPFLAG_NAME_RESERVE px when
-- the flag is enabled (and reclaims it when off), so the 16px square sits in
-- that reserved column at name.posX - FLAG_COL.
local FLAG_COL = E.Constants.PVPFLAG_NAME_RESERVE or 18

-- Set true while the cursor is over the player flag square (from its hover
-- reaction); read by pvpFlagConsumeClick to route the PlayerGroup click.
local _playerFlagHovered = false

-- One source of truth for every flag state — keyed by what GetPvPFlagInfo
-- reports. `color` paints the inner square; `css` tints the tooltip's state
-- word (a named AllDefinedStyles class); `word` / `desc` are locale keys.
-- Raised sub-states (forced / by-you / generic) share red + the same
-- "can attack" description, matching the stock tooltip; temporary is amber
-- (counting down); lowered is green (safe).
local FLAG_STATE = {
	lowered = { color = FLAG_LOWERED,   css = "ColorGreen",      word = "PVPFLAG_LOWERED", desc = "PVPFLAG_DESC_SAFE"    },
	temp    = { color = FLAG_TEMPORARY, css = "ColorWarmYellow", word = "PVPFLAG_TEMP",    desc = "PVPFLAG_DESC_TEMP"    },
	forced  = { color = FLAG_RAISED,    css = "ColorRed",        word = "PVPFLAG_FORCED",  desc = "PVPFLAG_DESC_HOSTILE" },
	byyou   = { color = FLAG_RAISED,    css = "ColorRed",        word = "PVPFLAG_BY_YOU",  desc = "PVPFLAG_DESC_HOSTILE" },
	raised  = { color = FLAG_RAISED,    css = "ColorRed",        word = "PVPFLAG_RAISED",  desc = "PVPFLAG_DESC_HOSTILE" },
}

-- isSelf: this is the avatar's OWN flag (player frame). info.playerFlag means
-- "this unit chose to raise its flag" — only the player's own counts as "by you";
-- on a target it's just "raised" (the target flagged itself, not you).
local function flagStateKey( info, isSelf )
	if type( info ) ~= "table" or not info.isOn then return "lowered" end
	if info.timeLeft   then return "temp"   end
	if info.serverFlag then return "forced" end
	if info.playerFlag then return isSelf and "byyou" or "raised" end
	return "raised"
end

-- Keep the square glued just left of the name, at name.posX - FLAG_COL
-- (clamped at 0). The flag's posX is written ONLY here and is a pure function of
-- the name's posX, which moves on exactly one event: a portrait / pvp-flag layout
-- shift via applyPortraitLayout. So instead of reading the name's placement every
-- tick to notice a move that almost never happens, the layout pass tells us —
-- pvpFlagLayoutChanged() re-arms the roles and the next refresh does the read.
-- Dragging a frame moves the whole group, not the name inside it, so it needs no
-- re-arm. Both roles start armed, which covers load and reload.
local _namePosDirty = { player = true, target = true }
function Pvp.PvpFlagLayoutChanged()
	_namePosDirty.player = true
	_namePosDirty.target = true
end
local function positionFlag( flagW, nameW, role )
	if not (flagW and nameW) then return end
	if not _namePosDirty[ role ] then return end
	local np = nameW:GetPlacementPlain()
	if type( np ) ~= "table" then return end
	local npx = np.posX or FLAG_COL
	local fp = flagW:GetPlacementPlain()
	if type( fp ) ~= "table" then return end
	_namePosDirty[ role ] = false
	local x = npx - FLAG_COL
	if x < 0 then x = 0 end
	if fp.posX ~= x then
		fp.posX, fp.highPosX = x, x
		flagW:SetPlacementPlain(fp)
	end
end

-- Inner square side (StatusSquareInner Size) — the cast-bar fill grows
-- across this width.
local INNER_W = 14

-- Peak remaining-ms seen during the current temporary period, per role.
-- GetPvPFlagInfo only reports remaining (timeLeft.overallMs), not the
-- original duration, so the peak (≈ the value at flag-up, refreshed upward
-- if combat re-extends it) is our denominator for the fill fraction.
local _animTotal = {}
-- Per-role `total` used at the last PlayResizeEffect launch, so a steady temp
-- countdown isn't relaunched every 500ms tick (only on a new / extended period,
-- which bumps the peak `total`).
local _animLaunched = {}
-- Per-role "the green fill is currently shown" flag so a non-temp state runs
-- FinishResizeEffect + Show(false) once on the transition out of temp instead
-- of every tick (and Show(true) is skipped once already shown).
local _fillShown = {}

-- Drive the green cast-bar fill: while the flag is temporary, the green
-- portion grows left→right from 0 to full as the timer runs down, so it
-- reads as "filling up to safe/green". Cleared (hidden) in any other state.
local function refreshFill( fillW, role, key, info )
	if not fillW then return end
	if key ~= "temp" or type( info ) ~= "table" or type( info.timeLeft ) ~= "table" then
		_animTotal[ role ]    = nil
		_animLaunched[ role ] = nil
		if _fillShown[ role ] ~= false then
			_fillShown[ role ] = false
			fillW:FinishResizeEffect()
			fillW:Show(false)
		end
		return
	end
	local rem   = info.timeLeft.overallMs or 0
	local total = math.max( _animTotal[ role ] or 0, rem )
	_animTotal[ role ] = total
	local frac = (total > 0) and (1 - rem / total) or 1
	if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
	local w = math.floor( INNER_W * frac + 0.5 )
	-- Native fill-up: the green square grows current→full as the timer runs
	-- down; hand that to the engine over the remaining time. `total` is the
	-- stable peak-remaining denominator, so relaunch only when the period
	-- changes/extends (new peak) — a steady countdown fills in one
	-- uninterrupted effect instead of 500ms steps. Seeding sizeX only on
	-- relaunch (and accounting for any extension jump-down) avoids fighting the
	-- running effect each tick.
	if _animLaunched[ role ] ~= total then
		_animLaunched[ role ] = total
		local fp = fillW:GetPlacementPlain()
		if type( fp ) == "table" then
			fp.posX, fp.highPosX = 0, 0
			fp.sizeX = w
			fillW:SetPlacementPlain(fp)
		end
		if rem > 0 and w < INNER_W then
			fillW:PlayResizeEffect({ sizeX = w }, { sizeX = INNER_W }, rem, EA_MONOTONOUS_INCREASE)
		else
			-- full / expired: stop the effect; the seeded sizeX (= w ≈ INNER_W) holds.
			-- FinishResizeEffect's 2nd arg is a bool (jump-to-final), NOT a size table.
			fillW:FinishResizeEffect()
		end
	end
	if _fillShown[ role ] ~= true then
		_fillShown[ role ] = true
		fillW:Show(true)
	end
end

local function flagEnabled( role )
	if not Config.profile then return true end
	if role == "target" then return Config.profile.showTargetPvpFlag ~= false end
	return Config.profile.showPlayerPvpFlag ~= false
end

-- Last rendered state key per role, so the inner-square repaint only fires on
-- an actual state transition rather than every tick.
local _lastFlagKey = {}
-- Per-role "the square is currently shown" flag, so the 2Hz refresh stops
-- re-issuing an unchanged Show() into the engine — same guard shape as
-- _fillShown above and DataBars' rec.lastShown.
local _flagShown = {}
local function refreshOne( flagW, innerW, fillW, nameW, unitId, role )
	if not flagW then return end
	if E.Visibility.uiHidden or not flagEnabled( role ) or not (unitId and object.IsExist( unitId )) then
		if _flagShown[ role ] ~= false then
			_flagShown[ role ] = false
			flagW:Show(false)
		end
		_animTotal[ role ] = nil
		_lastFlagKey[ role ] = nil
		return
	end
	local info = unit.GetPvPFlagInfo(unitId)
	local key  = flagStateKey( info, role == "player" )
	positionFlag( flagW, nameW, role )
	if innerW and _lastFlagKey[ role ] ~= key then
		_lastFlagKey[ role ] = key
		innerW:SetBackgroundColor(FLAG_STATE[ key ].color)
	end
	refreshFill( fillW, role, key, info )
	if _flagShown[ role ] ~= true then
		_flagShown[ role ] = true
		flagW:Show(true)
	end
end

-- One side only: refreshTarget paints the target's square (on every target
-- refresh, including the 500 ms tick and a target change), the tick paints the
-- player's. Painting both from each used to draw the target's twice per tick.
function Pvp.RefreshPvpFlagFor( role )
	if role == "player" then
		refreshOne( Player.wtPlayerPvpFlag, Player.wtPlayerPvpFlagInner, Player.wtPlayerPvpFlagFill, Player.wtPlayerName,
			UnitEvents.roleUnit and UnitEvents.roleUnit.player, "player" )
	elseif role == "target" then
		refreshOne( Target.wtTargetPvpFlag, Target.wtTargetPvpFlagInner, Target.wtTargetPvpFlagFill, Target.wtTargetName,
			UnitEvents.roleUnit and UnitEvents.roleUnit.target, "target" )
	end
end

function Pvp.RefreshPvpFlag()
	Pvp.RefreshPvpFlagFor( "player" )
	Pvp.RefreshPvpFlagFor( "target" )
end

-- Compact "Хч Yм Zс" from a timeLeft sub-table, dropping leading zero units.
local function fmtTimeLeft( tl )
	if type( tl ) ~= "table" then return "" end
	local h, m, s = tl.h or 0, tl.m or 0, tl.s or 0
	local out = {}
	if h > 0 then out[ #out + 1 ] = h .. L.UNIT_H end
	if h > 0 or m > 0 then out[ #out + 1 ] = m .. L.UNIT_M end
	out[ #out + 1 ] = s .. L.UNIT_S
	return table.concat( out, " " )
end

-- Build + show the stock-style "Флаг войны: <состояние>" tooltip for a unit,
-- with the state word coloured to match the square (red raised / amber
-- temporary / green lowered) via the shared ClassBarTooltip widget. Returns
-- true if the shown flag is temporary (so the caller knows to keep ticking
-- the countdown).
local function showFlagTooltip( unitId, x, y, isSelf )
	if not (unitId and ClassBar.ShowStatusTooltip) then return false end
	local info  = unit.GetPvPFlagInfo(unitId)
	local key   = flagStateKey( info, isSelf )
	local st    = FLAG_STATE[ key ]
	local label = (L and L.PVPFLAG_TITLE_PREFIX) or "Флаг войны: "
	local word  = (L and L[ st.word ]) or st.word
	local desc  = (L and L[ st.desc ]) or ""
	if key == "temp" and type( info ) == "table" then
		desc = string.format( desc, fmtTimeLeft( info.timeLeft ) )
	end
	ClassBar.ShowStatusTooltip( label, word, st.css, desc, x, y, Pvp )
	return key == "temp"
end

-- Active hover context — kept so the per-tick refresh can re-render a
-- temporary flag's tooltip with a fresh countdown (the stock tooltip ticks
-- live; ours would otherwise freeze the time it had at hover-in).
local _hoverUnit, _hoverX, _hoverY, _hoverIsSelf = nil, nil, nil, false
-- Last whole-second rendered into the live countdown tooltip, so the 500ms
-- tick only rebuilds the tooltip text when the displayed second changes.
local _lastTooltipSec = nil

-- Hover on a flag square. Both squares fire mui_pvpflag_hover; the sender
-- name (set in bindPvpFlag) tells player from target.
function Pvp.OnReactionMuiPvpFlagHover( params )
	if E.TestMode.active and E.TestMode.active[ params and params.sender == "TargetPvpFlag" and "target" or "player" ] then return end
	if not params then return end
	if not params.active then
		_hoverUnit = nil
		_playerFlagHovered = false
		_lastTooltipSec = nil
		ClassBar.HideClassBarTooltip( Pvp )
		return
	end
	local unitId
	local isSelf = params.sender ~= "TargetPvpFlag"  -- player square = own flag ("вами")
	if params.sender == "TargetPvpFlag" then unitId = UnitEvents.roleUnit and UnitEvents.roleUnit.target
	else
		unitId = UnitEvents.roleUnit and UnitEvents.roleUnit.player
		-- Track whether the cursor is over the PLAYER square. The square is a
		-- child of the PlayerGroup button, which captures clicks itself — a
		-- child click reaction never fires (verified). So the click is handled
		-- in PlayerGroup's mui_unit_lmb via pvpFlagConsumeClick(), which keys
		-- off this hover flag instead of doing screen-rect math.
		_playerFlagHovered = true
	end
	_hoverUnit, _hoverX, _hoverY, _hoverIsSelf = unitId, params.x or 0, params.y or 0, isSelf
	_lastTooltipSec = nil
	showFlagTooltip( unitId, _hoverX, _hoverY, isSelf )
end

-- Called each tick (from Init's per-frame loop). While a temporary flag's
-- tooltip is up, re-render it so the "Будет спущен через …" countdown ticks
-- (the stock tooltip updates live; a static one would freeze at hover-in).
function Pvp.PvpFlagTooltipTick()
	if not _hoverUnit or ClassBar.tooltipOwner ~= Pvp then return end
	local info = unit.GetPvPFlagInfo(_hoverUnit)
	if type( info ) ~= "table" or not info.timeLeft then return end
	-- The countdown shows whole seconds; only re-render when the second flips
	-- (the tick is 500ms, so half the renders would be identical text).
	local sec = math.floor( (info.timeLeft.overallMs or 0) / 1000 )
	if sec == _lastTooltipSec then return end
	_lastTooltipSec = sec
	showFlagTooltip( _hoverUnit, _hoverX, _hoverY, _hoverIsSelf )
end

-- Called from PlayerGroup's mui_unit_lmb handler (UnitMenu.lua). If the
-- cursor is over the player flag square, toggle the avatar's own war flag
-- and return true so the caller skips its default target-self. Returns
-- false otherwise (normal click). avatar.SwitchPvPFlag is an engine action
-- run here inside the mouse reaction — the supported context.
function Pvp.PvpFlagConsumeClick()
	if not _playerFlagHovered then return false end
	local id   = UnitEvents.roleUnit and UnitEvents.roleUnit.player
	local info = id and unit.GetPvPFlagInfo(id) or nil
	-- Toggle the PLAYER-controlled flag (playerFlag), not isOn. A temporary
	-- flag (combat-raised, playerFlag=false but isOn=true) must switch to
	-- "Поднят вами" → SwitchPvPFlag(true); using isOn there sent (false) and
	-- tried to lower it instead, which did nothing.
	local own  = type( info ) == "table" and info.playerFlag or false
	avatar.SwitchPvPFlag(not own)
	return true
end

-- EVENT_UNIT_PVP_FLAG_CHANGED — fires for any unit. Only refresh when the
-- changed unit is one we display (player or current target).
function Pvp.OnUnitPvpFlagChanged( params )
	if not params or not params.unitId then return end
	local id = params.unitId
	if UnitEvents.roleUnit and (id == UnitEvents.roleUnit.player or id == UnitEvents.roleUnit.target) then
		Pvp.RefreshPvpFlag()
	end
end

function Pvp.BindPvpFlag()
	if Player.wtPlayerGroup then
		Player.wtPlayerPvpFlag = Player.wtPlayerGroup:GetChildChecked( "StatusSquare", false )
		if Player.wtPlayerPvpFlag then
			-- Unique name so the shared mui_pvpflag_hover reaction can tell
			-- the player square from the target square via params.sender.
			Player.wtPlayerPvpFlag:SetName("PlayerPvpFlag")
			Player.wtPlayerPvpFlagInner = Player.wtPlayerPvpFlag:GetChildChecked( "StatusSquareInner", false )
			---@type WidgetSafe?
			Player.wtPlayerPvpFlagFill  = Player.wtPlayerPvpFlagInner and Player.wtPlayerPvpFlagInner:GetChildChecked( "StatusSquareFill", false ) or nil
			if Player.wtPlayerPvpFlagFill then
				Player.wtPlayerPvpFlagFill:SetBackgroundColor(FLAG_LOWERED)
				Player.wtPlayerPvpFlagFill:Show(false)
			end
			Player.wtPlayerPvpFlag:SetBackgroundColor(FLAG_BORDER)
			Player.wtPlayerPvpFlag:Show(false)
		end
	end
	if Target.wtTargetGroup then
		Target.wtTargetPvpFlag = Target.wtTargetGroup:GetChildChecked( "StatusSquare", false )
		if Target.wtTargetPvpFlag then
			Target.wtTargetPvpFlag:SetName("TargetPvpFlag")
			Target.wtTargetPvpFlagInner = Target.wtTargetPvpFlag:GetChildChecked( "StatusSquareInner", false )
			---@type WidgetSafe?
			Target.wtTargetPvpFlagFill  = Target.wtTargetPvpFlagInner and Target.wtTargetPvpFlagInner:GetChildChecked( "StatusSquareFill", false ) or nil
			if Target.wtTargetPvpFlagFill then
				Target.wtTargetPvpFlagFill:SetBackgroundColor(FLAG_LOWERED)
				Target.wtTargetPvpFlagFill:Show(false)
			end
			Target.wtTargetPvpFlag:SetBackgroundColor(FLAG_BORDER)
			Target.wtTargetPvpFlag:Show(false)
		end
	end
end
