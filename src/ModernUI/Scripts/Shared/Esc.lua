-- SPDX-License-Identifier: GPL-3.0-or-later

local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: Esc handling — thin shim over the LibAce AceGUI backend, which
-- owns the addon's SINGLE EscSequenceManager registration (engine allows one
-- per addon; a second raises DOUBLE_REG and can zombie-ban Esc until a full
-- client restart). The backend keeps the LIFO popup stack and the boolean
-- rank-locks; this file only maps ModernUI's historical API names onto it,
-- so UnitMenu/Cast/Core stay untouched (AceGUI windows get their Esc from
-- the backend's Open). Ranks (engine pops highest first): popup(6) > casting(3) >
-- target(1) — Esc closes a popup, else interrupts the cast, else clears
-- the target.
--------------------------------------------------------------------------------

local POPUP_RANK   = 6  -- ESCAPE_SEQUENCE_RANK_POPUP_MENU
local CASTING_RANK = 3  -- ESCAPE_SEQUENCE_RANK_CASTING
local TARGET_RANK  = 1  -- ESCAPE_SEQUENCE_RANK_TARGET

local function be()
	local AceGUI = LibStub and LibStub( "AceGUI-Allods", true )
	return AceGUI and AceGUI.AllodsBackend or nil
end

-- Push a close callback for a visible popup; returns an opaque handle for
-- escPop on non-Esc close paths (nil handle is a safe no-op there).
function Widgets.EscPush( fn )
	local b = be()
	return b and b:EscPush( fn, POPUP_RANK ) or nil
end

function Widgets.EscPop( handle )
	local b = be()
	if b then b:EscPop( handle ) end
end

-- Casting lock: armed by Cast.lua on cast start (gated by the setting here,
-- so callers stay ignorant of it), released on every cast-finish path. While
-- armed, Esc with no popup open interrupts the cast.
function Widgets.EscCastEnable()
	if E.Config.profile and E.Config.profile.interruptCastOnEsc == false then return end
	local b = be()
	if b then b:EscLock( CASTING_RANK, function() avatar.StopCasting() end ) end
end

function Widgets.EscCastDisable()
	local b = be()
	if b then b:EscUnlock( CASTING_RANK ) end
end

-- Target lock: armed while the avatar has a target so a bare Esc clears it.
-- OnTargetChanged re-evaluates arming after the engine pops the lock.
function Widgets.EscTargetEnable()
	local b = be()
	if b then b:EscLock( TARGET_RANK, function() avatar.UnselectTarget() end ) end
end

function Widgets.EscTargetDisable()
	local b = be()
	if b then b:EscUnlock( TARGET_RANK ) end
end

-- Init.lua back-compat no-op (registration happens in the backend on READY).
function Widgets.EscForceRegister() end
