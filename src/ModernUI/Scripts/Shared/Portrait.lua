-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local Config = E.Config
local Constants = E.Constants
local Group = E.Group
local Player = E.Player
local Portraits = E.Portraits
local Roster = E.Roster
local Target = E.Target

--------------------------------------------------------------------------------
-- ModernUI :: Portrait
--
-- Wraps mission.SetPortraitBackgroundTexture / mission.FreePortrait and the
-- EVENT_MISSION_FREE_PORTRAIT_SLOT engine notification. Engine reserves slot
-- indices (Client\GlobalScript.lua):
--   big   (0..3 )  PORTRAIT_AVATAR=0, PORTRAIT_TARGET=1, PORTRAIT_ASTRAL_UNIT=2
--   small (0..15)  PORTRAIT_TARGETS_TARGET=0, PORTRAIT_PET=1,
--                  PORTRAIT_PSIONIC_CONTACT=3, PORTRAIT_CRUDE_PSIONIC_CONTACT=4,
--                  PORTRAIT_PARTY_MEMBER_01..05 = 5..9
-- We respect those reservations (the engine treats SetPortrait as "render this
-- unit into THIS slot"; using the stock-reserved slots avoids conflicting
-- with addons/the engine that also touch them).
--
-- Engine rules:
--   - FreePortrait + EVENT_MISSION_FREE_PORTRAIT_SLOT both REQUIRE us to clear
--     every widget that used the slot. The event fires when the engine itself
--     frees a slot — we must drop the stale texture or it can render garbage.
--   - Skip SetPortraitBackgroundTexture when (slot, unitId) hasn't changed —
--     each call hits the renderer and is wasteful per tick.
--------------------------------------------------------------------------------

-- role -> { slot, isSmall, sizeX, sizeY, posX, posY }
-- Slot assignments match the stock PORTRAIT_* enum semantics (slot 0 big
-- = AVATAR, 1 big = TARGET, 1 small = PET, 0 small = TARGETS_TARGET).
-- The engine appears to be picky about slot semantics — earlier attempts
-- to put the player on big slot 3 still showed a white square. The trick
-- for player specifically is calling FreePortrait at bind time to evict
-- any ghost binding the stock Avatar widget left behind; see bindPortraits.
Portraits.PORTRAIT_ROLES = {
	player = { slot = 0, isSmall = false, size = 56, posX = 0,   posY = 2 },
	target = { slot = 1, isSmall = false, size = 56, posX = 0,   posY = 2 },
	pet    = { slot = 1, isSmall = true,  size = 32, posX = 0,   posY = 2 },
	tot    = { slot = 0, isSmall = true,  size = 32, posX = 0,   posY = 2 },
}

-- role -> live state. Populated by bindPortraits().
Portraits.portraitState = {}
-- Per-role snapshot of the original Name + HP-bar placement so we can
-- restore them when the user toggles portraits off.
Portraits.portraitLayoutOrig = {}

-- Party slots use a single shared config: small portraits anchored to the
-- side of each PartySlot. Each slot gets a unique engine slot index in the
-- 10..15 small range (10..15 are unreserved — PARTY_MEMBER_01..05 take
-- 5..9 and we deliberately don't share with stock, since it leaves ghost
-- bindings — see bindPortraits for the same gotcha on PORTRAIT_AVATAR).
local PARTY_PORTRAIT_CFG = {
	isSmall = true,
	size    = 28,
	posX    = 2,
	posY    = 4,
	slotBase = 10,
}
Portraits.partyPortraitState = {}
Portraits.partyPortraitOrig = {}

local function widgetForRole( role )
	if role == "player" then return Player.wtPlayerGroup, Player.wtPlayerName, Player.wtPlayerHPBar, Player.wtPlayerResolveBar end
	if role == "target" then return Target.wtTargetGroup, Target.wtTargetName, Target.wtTargetHPBar, Target.wtTargetMPBar end
	if role == "pet"    then return Target.wtPetGroup,    Target.wtPetName,    Target.wtPetHPBar,    nil end
	if role == "tot"    then return Target.wtToTGroup,    Target.wtToTName,    Target.wtToTHPBar,    nil end
	return nil, nil, nil, nil
end

local function snapshotPlain( w )
	if not w then return nil end
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return nil end
	return { posX = p.posX, posY = p.posY, sizeX = p.sizeX, sizeY = p.sizeY,
		highPosX = p.highPosX, highPosY = p.highPosY }
end

-- ElvUI per-unit Portrait > position — one setting per unit, no
-- inheritance between Player↔Pet or Target↔ToT.
local _PORTRAIT_SIDE_KEY = {
	player = "portraitSidePlayer",
	target = "portraitSideTarget",
	pet    = "portraitSidePet",
	tot    = "portraitSideToT",
}
local function portraitSideForRole( role )
	local k = _PORTRAIT_SIDE_KEY[ role ]
	return (k and Config.profile and Config.profile[ k ]) or "LEFT"
end

local function frameWForRole( role )
	if role == "player" then return (Config.profile and Config.profile.playerFrameW) or 300 end
	if role == "target" then return (Config.profile and Config.profile.targetFrameW) or 300 end
	if role == "pet"    then return (Config.profile and Config.profile.petFrameW)    or 200 end
	if role == "tot"    then return (Config.profile and Config.profile.totFrameW)    or 200 end
	return 300
end

-- Generalised "make room for the portrait" placement. shiftLeft makes the
-- widget's left edge move right (portrait on left); shiftRight pulls the
-- widget's right edge in (portrait on right). Works for both ALIGN_LOW
-- (explicit pixel posX + sizeX) and ALIGN_BOTH (posX/highPosX are insets,
-- sizeX = 0). For ALIGN_LOW the total size shrinks by shiftLeft+shiftRight;
-- for ALIGN_BOTH we just adjust whichever inset moved.
local function applyPlain( w, orig, shiftLeft, shiftRight )
	if not w or not orig then return end
	local p = w:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	p.posY  = orig.posY
	p.sizeY = orig.sizeY
	p.highPosY = orig.highPosY or orig.posY
	if (orig.sizeX or 0) > 0 then
		p.posX     = orig.posX + shiftLeft
		p.sizeX    = math.max( 1, orig.sizeX - shiftLeft - shiftRight )
		p.highPosX = (orig.highPosX or orig.posX) + shiftLeft
	else
		p.posX     = (orig.posX     or 0) + shiftLeft
		p.highPosX = (orig.highPosX or 0) + shiftRight
		p.sizeX    = orig.sizeX or 0
	end
	w:SetPlacementPlain(p)
	-- This is the sole resize path for the unit-frame bar widgets, so drop their
	-- cached liveBarW here (Bars.lua) — the next read re-picks the new width. A
	-- harmless no-op for the name / extra widgets applyPlain also moves (they're
	-- never bar-cached).
	if Bars.InvalidateBarW then Bars.InvalidateBarW( w ) end
end

-- Apply size + position to the Portrait widget itself. cfg.posX is treated
-- as the inset from whichever side we're on, so portraits visually mirror
-- when toggling left↔right without needing per-side cfg fields.
local function applyPortraitPlacement( wtPortrait, cfg, side, frameW )
	if not wtPortrait then return end
	local p = wtPortrait:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	local x = (side == "RIGHT")
		and (frameW - cfg.size - (cfg.posX or 0))
		or  (cfg.posX or 0)
	p.posX, p.highPosX = x, x
	p.posY, p.highPosY = cfg.posY, cfg.posY
	p.sizeX, p.sizeY   = cfg.size, cfg.size
	wtPortrait:SetPlacementPlain(p)
end

function Portraits.BindPortraits()
	for role, cfg in pairs( Portraits.PORTRAIT_ROLES ) do
		local group, nameW, hpW, extraW = widgetForRole( role )
		if group then
			local pw = group:GetChildChecked( "Portrait", false )
			if pw then
				-- applyPortraitPlacement is called per applyPortraitLayout
				-- so flipping LEFT↔RIGHT at runtime re-anchors the widget.
				pw:Show(false)
				-- Evict any ghost binding the stock UI (Plates/Avatar,
				-- TargetSelection, etc.) left in the slot. Without this the
				-- engine's first SetPortraitBackgroundTexture call for
				-- PORTRAIT_AVATAR (player) returns ok=true but never paints
				-- a face — the widget renders its empty BackLayer as a
				-- white square. Free is a no-op when the slot is already
				-- empty, so it's safe for all roles.
				mission.FreePortrait(cfg.slot, cfg.isSmall)
				Portraits.portraitState[ role ] = { slot = cfg.slot, isSmall = cfg.isSmall,
					widget = pw, unitId = nil, shown = false }
				Portraits.portraitLayoutOrig[ role ] = {
					name  = snapshotPlain( nameW  ),
					hp    = snapshotPlain( hpW    ),
					extra = snapshotPlain( extraW ),
				}
			end
		end
	end
end

-- Re-apply Name / HPBar / (extra) placement and (re)anchor the Portrait
-- widget itself. Idempotent so toggling enabled OR flipping side can't
-- drift across runs; everything is computed from the original snapshot.
--
-- The Portrait widget placement is only touched when the side ACTUALLY
-- changed for that role. Reason: SetPlacementPlain on a widget that
-- currently holds a portrait texture silently invalidates the engine-side
-- slot↔widget binding (observed on big slot 3 / player — the widget
-- renders its bare EmptyScalingLayer as a white square). When we do flip
-- the side we explicitly free the slot so the next setPortrait re-binds.
-- "Is any portrait kind visible for this role?" — drives the Name/HP/extra
-- shift in applyPortraitLayout. 2D (settings.showPortraits) is the master
-- toggle for every role; 3D adds a per-role override (Player/Target).
local function rolePortraitVisible( role )
	if not Config.profile then return false end
	if role == "player" and Config.profile.portraits3DPlayer then return true end
	if role == "target" and Config.profile.portraits3DTarget then return true end
	if Config.profile.showPortraits then return true end
	return false
end

function Portraits.ApplyPortraitLayout()
	for role, cfg in pairs( Portraits.PORTRAIT_ROLES ) do
		local orig = Portraits.portraitLayoutOrig[ role ]
		if orig then
			local side    = portraitSideForRole( role )
			local visible = rolePortraitVisible( role )
			local size    = visible and (cfg.size + 4) or 0
			local sL      = (side == "LEFT")  and size or 0
			local sR      = (side == "RIGHT") and size or 0
			local _, nameW, hpW, extraW = widgetForRole( role )
			-- Reserve a left column on the name for the PvP-flag square when
			-- it's enabled for this role (PvpFlag.lua positions the square in
			-- it). When the flag is off the name reclaims the space — this is
			-- the single authority for the name's posX, so adding the reserve
			-- here stays idempotent (no per-tick drift).
			local nameSL = sL
			if Constants.PVPFLAG_NAME_RESERVE and Config.profile then
				local on = (role == "target") and (Config.profile.showTargetPvpFlag ~= false)
				        or (role == "player") and (Config.profile.showPlayerPvpFlag ~= false)
				if on then nameSL = sL + Constants.PVPFLAG_NAME_RESERVE end
			end
			applyPlain( nameW,  orig.name,  nameSL, sR )
			applyPlain( hpW,    orig.hp,    sL, sR )
			applyPlain( extraW, orig.extra, sL, sR )
			local state = Portraits.portraitState[ role ]
			if state and state.widget and state.side ~= side then
				applyPortraitPlacement( state.widget, cfg, side, frameWForRole( role ) )
				if state.unitId then
					mission.FreePortrait(state.slot, state.isSmall)
					state.unitId = nil
				end
				state.side = side
			end
			-- Mirror side flip onto the 3D widget when present. Clear the scene
			-- before SetPlacementPlain — analogous to the 2D FreePortrait dance,
			-- repositioning a bound 3D widget can desync the engine binding.
			local state3D = Portraits.portraitState3D and Portraits.portraitState3D[ role ]
			if state3D and state3D.widget3D and state3D.side ~= side then
				if state3D.unitId then
					mission.ClearCharacterScene(state3D.sceneSlot)
					state3D.unitId = nil
				end
				applyPortraitPlacement( state3D.widget3D, cfg, side, frameWForRole( role ) )
				state3D.side = side
			end
		end
	end
	-- 2D master toggle off → drop every 2D slot to free engine textures.
	if not (Config.profile and Config.profile.showPortraits) then
		for role, _ in pairs( Portraits.portraitState ) do Portraits.ClearPortrait( role ) end
	end
	-- Per-role 3D toggles: clear immediately when flipped off so the widget
	-- hides and the engine slot is released.
	if not (Config.profile and Config.profile.portraits3DPlayer) then Portraits.ClearPortrait3D( "player" ) end
	if not (Config.profile and Config.profile.portraits3DTarget) then Portraits.ClearPortrait3D( "target" ) end
	-- Push the current Player slider values into the live 3D scene so the
	-- ConfigForm steppers feel responsive (engine no-ops on identical values).
	local pstate = Portraits.portraitState3D and Portraits.portraitState3D.player
	if pstate and pstate.unitId and pstate.sceneSlot and Config.profile.portraits3DPlayer then
		mission.SetCharacterSceneScaleFactor(pstate.sceneSlot, (Config.profile.portraits3DPlayerScale or 4.0))
		mission.SetCharacterScenePosition(pstate.sceneSlot, { posX = 0.0, posY = 0.0, posZ = (Config.profile.portraits3DPlayerPosZ or -6.0) })
	end
	-- Cascade so any caller of applyPortraitLayout (ConfigForm settings
	-- change, Init bootstrap) refreshes party slots too.
	if Portraits.ApplyPartyPortraitLayout then Portraits.ApplyPartyPortraitLayout() end
	-- This pass is the only thing that shifts the unit-name posX, and the PvP-flag
	-- square is parked relative to that name. Tell PvpFlag to re-read it on the
	-- next refresh instead of having it poll the name's placement every tick.
	if E.Pvp.PvpFlagLayoutChanged then E.Pvp.PvpFlagLayoutChanged() end
end

local function widgetsOnSlot( slot, isSmall )
	local out = {}
	for role, state in pairs( Portraits.portraitState ) do
		if state.slot == slot and state.isSmall == isSmall then
			out[ #out + 1 ] = role
		end
	end
	return out
end

function Portraits.SetPortrait( role, unitId )
	local state = Portraits.portraitState[ role ]
	if not state or not state.widget then return end
	if not unitId or not object.IsExist(unitId) then
		Portraits.ClearPortrait( role )
		return
	end
	if state.unitId == unitId then
		-- Already rendering this unit into this slot; just ensure visible.
		if state.shown ~= true then state.shown = true; state.widget:Show(true) end
		return
	end
	-- ALWAYS free the slot before re-binding, even when state.unitId is nil
	-- (we have no prior owner from our point of view). Observed on the
	-- player on big slot 3: the very first SetPortraitBackgroundTexture
	-- after login reports pcall ok=true but doesn't actually paint — the
	-- widget renders its bare EmptyScalingLayer as a white square. Flipping
	-- the portrait side (which already FreePortrait'd the slot) made the
	-- next bind succeed. So: always free first; FreePortrait on an
	-- already-free slot is a safe no-op.
	mission.FreePortrait(state.slot, state.isSmall)
	mission.SetPortraitBackgroundTexture( state.slot, state.isSmall, state.widget, unitId )
	state.unitId = unitId
	if state.shown ~= true then state.shown = true; state.widget:Show(true) end
end

function Portraits.ClearPortrait( role )
	local state = Portraits.portraitState[ role ]
	if not state then return end
	if state.unitId then
		mission.FreePortrait(state.slot, state.isSmall)
		state.unitId = nil
	end
	if state.widget and state.shown ~= false then
		state.shown = false
		state.widget:Show(false)
	end
end

function Portraits.ClearAllPortraits()
	for role, _ in pairs( Portraits.portraitState ) do Portraits.ClearPortrait( role ) end
	if Portraits.ClearAllPortraits3D then Portraits.ClearAllPortraits3D() end
end

-- Engine fires this when it frees a slot on its own (e.g. unit went out of
-- range, mission unloaded, slot count exceeded). The script is REQUIRED to
-- drop the texture from every widget that was using the slot. The event
-- params only carry `slot`; isSmall is not specified, so wipe both buckets
-- to be safe — the no-op for buckets we didn't own is cheap.
function Portraits.OnMissionFreePortraitSlot( params )
	if not params then return end
	local slot = params.slot
	if type( slot ) ~= "number" then return end
	for _, isSmall in ipairs( { false, true } ) do
		for _, role in ipairs( widgetsOnSlot( slot, isSmall ) ) do
			local state = Portraits.portraitState[ role ]
			if state then
				state.unitId = nil
				-- Keep state.shown in sync with this engine-driven direct hide so
				-- setPortrait's Show(true) isn't skipped on the next re-bind.
				if state.widget and state.shown ~= false then
					state.shown = false
					state.widget:Show(false)
				end
			end
		end
	end
end

-- Per-role 3D-portrait opt-in flag. Player and Target are independent so the
-- user can enable 3D for one without the other.
local function portrait3DEnabledForRole( role )
	if role == "player" then return Config.profile and Config.profile.portraits3DPlayer and true or false end
	if role == "target" then return Config.profile and Config.profile.portraits3DTarget and true or false end
	return false
end

-- Refresh entrypoints called from Player/Frames refresh*().
function Portraits.RefreshPortrait( role, unitId )
	-- 3D path: per-role opt-in, INDEPENDENT of settings.showPortraits (the
	-- master 2D toggle). Only requires its own per-role 3D flag, a bound 3D
	-- widget, scene-slot capacity, and a humanoid unit.
	if portrait3DEnabledForRole( role ) and Portraits.FeasiblePortrait3D()
	   and Portraits.portraitState3D and Portraits.portraitState3D[ role ]
	   and Portraits.Portrait3DEligible( unitId ) then
		Portraits.ClearPortrait( role )
		if Portraits.SetPortrait3D( role, unitId ) then return end
	end
	Portraits.ClearPortrait3D( role )
	-- 2D path: gated by the master showPortraits toggle.
	if not Config.profile or not Config.profile.showPortraits then
		Portraits.ClearPortrait( role )
		return
	end
	Portraits.SetPortrait( role, unitId )
end

--------------------------------------------------------------------------------
-- Party-slot portraits. Each of the PARTY_SLOTS PartySlot clones owns its
-- own Portrait widget; engine slot indices live in 10..15 small (free —
-- party-member reservation only covers 5..9).
--------------------------------------------------------------------------------

local function partyPortraitSide()
	return (Config.profile and Config.profile.portraitSideParty) or "LEFT"
end

-- Snapshot each clone once, before applying portrait and ready-check insets.
function Portraits.BindPartyPortrait( n )
	local slotW = Group.wtPartySlot[ n ]
	if slotW then
		local pw = slotW:GetChildChecked( "Portrait", false )
		if pw then
			pw:Show(false)
			local engineSlot = PARTY_PORTRAIT_CFG.slotBase + (n - 1)
			mission.FreePortrait(engineSlot, PARTY_PORTRAIT_CFG.isSmall)
			Portraits.partyPortraitState[ n ] = {
				slot    = engineSlot,
				isSmall = PARTY_PORTRAIT_CFG.isSmall,
				widget  = pw,
				unitId  = nil,
				side    = nil,
				shown   = false,
			}
			Portraits.partyPortraitOrig[ n ] = {
				name = snapshotPlain( Group.wtPartyName[ n ]  ),
				hp   = snapshotPlain( Group.wtPartyHPBar[ n ] ),
			}
		end
	end
end

function Portraits.PartyPortraitRightInset()
	return Config.profile.showPortraitsParty and partyPortraitSide() == "RIGHT" and PARTY_PORTRAIT_CFG.size + 4 or 0
end

function Portraits.ApplyPartyPortraitLayout( only )
	local enabled = Config.profile and Config.profile.showPortraitsParty and true or false
	local side    = partyPortraitSide()
	local cfg     = PARTY_PORTRAIT_CFG
	local width, height = Constants.MINI_BAR_WIDTH, 36
	if Group.GroupFrameCoreSize then width, height = Group.GroupFrameCoreSize( "party" ) end
	local size    = enabled and (cfg.size + 4) or 0
	local sL      = (side == "LEFT")  and size or 0
	local sR      = (side == "RIGHT") and size or 0
	for n = only or 1, only or Roster.PARTY_SLOTS do
		local orig = Portraits.partyPortraitOrig[ n ]
		if orig then
			local name = orig.name and E.Formatting.DeepCopy( orig.name )
			if name and Group.GroupFrameCoreSize then
				name.highPosX = name.highPosX + 140 + (Group.IsReadyCheckActive and Group.IsReadyCheckActive() and 18 or 0)
			end
			local hp = orig.hp and E.Formatting.DeepCopy( orig.hp )
			if hp then hp.sizeX, hp.sizeY = width, height - hp.posY end
			applyPlain( Group.wtPartyName[ n ], name, sL, sR )
			applyPlain( Group.wtPartyHPBar[ n ], hp, sL, sR )
			if Bars.InvalidateBarW then Bars.InvalidateBarW( Group.wtPartyHPBar[ n ] ) end
			local state = Portraits.partyPortraitState[ n ]
			if state and state.widget and (state.side ~= side or state.frameWidth ~= width) then
				applyPortraitPlacement( state.widget, cfg, side, width )
				if state.unitId then
					mission.FreePortrait(state.slot, state.isSmall)
					state.unitId = nil
				end
				state.side, state.frameWidth = side, width
			end
		end
	end
	if not enabled then
		for n = only or 1, only or Roster.PARTY_SLOTS do
			local state = Portraits.partyPortraitState[ n ]
			if state then
				if state.unitId then
					mission.FreePortrait(state.slot, state.isSmall)
					state.unitId = nil
				end
				if state.widget and state.shown ~= false then
					state.shown = false
					state.widget:Show(false)
				end
			end
		end
	end
end

function Portraits.RefreshPartyPortrait( n, unitId )
	local state = Portraits.partyPortraitState[ n ]
	if not state or not state.widget then return end
	if not Config.profile or not Config.profile.showPortraitsParty then
		if state.unitId then
			mission.FreePortrait(state.slot, state.isSmall)
			state.unitId = nil
		end
		if state.shown ~= false then state.shown = false; state.widget:Show(false) end
		return
	end
	if not unitId or not object.IsExist(unitId) then
		if state.unitId then
			mission.FreePortrait(state.slot, state.isSmall)
			state.unitId = nil
		end
		if state.shown ~= false then state.shown = false; state.widget:Show(false) end
		return
	end
	if state.unitId == unitId then
		if state.shown ~= true then state.shown = true; state.widget:Show(true) end
		return
	end
	if state.unitId then
		mission.FreePortrait(state.slot, state.isSmall)
	end
	mission.SetPortraitBackgroundTexture( state.slot, state.isSmall, state.widget, unitId )
	state.unitId = unitId
	if state.shown ~= true then state.shown = true; state.widget:Show(true) end
end

--------------------------------------------------------------------------------
-- Live 3D portraits (experimental, gated by settings.portraits3D).
--
-- Uses mission.SetCharacterScene / mission.ClearCharacterScene against a
-- WidgetControl3D sibling of the flat Portrait widget. First iteration:
-- Player and Target only.
--
-- Scene-slot accounting on Allods:
--   mission.GetMaxCharacterSceneCount() returned 7 on this build (indices
--   0..6). The stock UI already names all of them:
--     0 CHARACTER   3 MOUNT        6 ACHIEVEMENT
--     1 ITEMMALL    4 CHECKROOM
--     2 INSPECT     5 FITTING
--   There is no free range above — we have to SHARE slots with stock. We
--   pick FITTING (5) for player and ACHIEVEMENT (6) for target on the
--   premise that the user rarely opens these mid-gameplay. When the user
--   opens the stock fitting/achievements window the engine stomps our
--   binding for that slot; on close we'd need to re-bind. Iteration 1b
--   does not yet wire that re-bind: if the user opens FITTING during a
--   session the player portrait will go blank until they re-enter the
--   toggle or rebind via target change.
--
-- We probe mission.GetMaxCharacterSceneCount() at bind time and require
-- it to be at least 7 (i.e. our chosen slots must be addressable). On any
-- bind failure the 3D path silently falls back to the flat 2D portrait.
--------------------------------------------------------------------------------

Portraits.PORTRAIT_3D_ROLES = {
	player = { sceneSlot = 5 },  -- CHAR_SCENE_FITTING
	target = { sceneSlot = 6 },  -- CHAR_SCENE_ACHIEVEMENT
}

Portraits.portraitState3D = {}    -- role -> { sceneSlot, widget3D, unitId }
Portraits.PORTRAIT_3D_MAX_SCENES = nil   -- result of GetMaxCharacterSceneCount(); nil = not yet probed
Portraits.PORTRAIT_3D_USABLE = false -- cached "are our chosen slots addressable"

local function group3DForRole( role )
	if role == "player" then return Player.wtPlayerGroup end
	if role == "target" then return Target.wtTargetGroup end
	return nil
end

function Portraits.FeasiblePortrait3D()
	return Portraits.PORTRAIT_3D_USABLE == true
end

function Portraits.BindPortraits3D()
	local cap = mission.GetMaxCharacterSceneCount()
	Portraits.PORTRAIT_3D_MAX_SCENES = cap
	-- Highest index we want is target = 6, so we need cap >= 7 (indices 0..6).
	Portraits.PORTRAIT_3D_USABLE = (type( cap ) == "number" and cap >= 7) or false

	for role, cfg in pairs( Portraits.PORTRAIT_3D_ROLES ) do
		local group = group3DForRole( role )
		local w3d = group and group:GetChildChecked( "Portrait3D", false ) or nil
		if w3d then
			w3d:Show(false)
			-- Mirror the flat portrait's configured side onto the 3D widget so
			-- a user with portraitSide=RIGHT doesn't see the 3D variant jump
			-- to the XDB-default LEFT corner on first bind.
			local flatCfg = Portraits.PORTRAIT_ROLES and Portraits.PORTRAIT_ROLES[ role ]
			if flatCfg then
				applyPortraitPlacement( w3d, flatCfg, portraitSideForRole( role ), frameWForRole( role ) )
			end
			Portraits.portraitState3D[ role ] = {
				sceneSlot = cfg.sceneSlot,
				widget3D  = w3d,
				unitId    = nil,
				side      = portraitSideForRole( role ),
				shown     = false,
			}
		end
	end
end

-- Engine has no GetModelSize/BoundingBox/AutoFrameOnHead — different races
-- (elf vs gibberling) and different sexes have noticeably different model
-- heights, so one fixed {scale, posZ} can't frame all of them. We key
-- composition by race + sex and let the user tweak per (race, sex) via
-- /mui 3dsave (slash command in ConfigForm).
local PORTRAIT_3D_DEFAULT_TUNE = { scale = 4.0, posZ = -6.0 }

-- Curated defaults that ship in the addon — extended over time as we
-- identify race strings + good tune values from in-game testing. Lookup
-- order is user-save (settings.portraits3DTune) → this preset table →
-- PORTRAIT_3D_DEFAULT_TUNE. Format: <raceKey> or <raceKey>:<sex_enum>.
-- raceKey is unit.GetRace(id).sysCharacterRaceName (short string, no
-- ENUM_ prefix on this build). sex_enum is unit.GetSex(id).sex:
-- 1 = male, 2 = female (engine SEX_* convention).
-- Once /mui 3dsave produces a value you like, paste it here so future
-- users get it out of the box.
Portraits.PORTRAIT_3D_PRESETS = {
	-- Empire / League players, both sexes seeded from in-game tuning.
	["Kania:1"]      = { scale = 4.0, posZ = -5.5 },  -- Kanian male (mirrors female until tuned)
	["Kania:2"]      = { scale = 4.0, posZ = -5.5 },  -- Kanian female
	["Elf:1"]        = { scale = 4.0, posZ = -5.0 },  -- Elven male (mirrors female until tuned)
	["Elf:2"]        = { scale = 4.0, posZ = -5.0 },  -- Elven female
	["Praiden:1"]    = { scale = 4.0, posZ = -6.5 },  -- Priden male (tall lion-folk)
	["Praiden:2"]    = { scale = 4.0, posZ = -6.5 },  -- Priden female (mirrors male until tuned)
	["Gibberling:1"] = { scale = 4.0, posZ = -2.5 },  -- Gibberling male (small trio)
	["Gibberling:2"] = { scale = 4.0, posZ = -2.0 },  -- Gibberling female
	["Orc:1"]        = { scale = 4.0, posZ = -5.0 },  -- Orc male
	["Orc:2"]        = { scale = 4.0, posZ = -5.0 },  -- Orc female (mirrors male until tuned)
	["Undead:1"]     = { scale = 4.0, posZ = -6.0 },  -- Undead male (Empire Aiden / Arun)
	["Undead:2"]     = { scale = 4.0, posZ = -6.0 },  -- Undead female (mirrors male until tuned)
	-- TODO: Hadagan and any race we haven't seen yet — fill in via /mui 3dsave.
}

-- 3D is opt-in for HUMANOID units only — players (always humanoid per
-- unit.GetRace doc) and humanoid NPCs/mobs. Non-humanoid creatures (beasts,
-- demons, undead, slimes, …) vary too wildly in model size for the same
-- {scale, posZ} composition to look right, so they fall back to the 2D
-- portrait path.
function Portraits.Portrait3DEligible( unitId )
	if not unitId then return false end
	if not object.IsExist(unitId) then return false end
	if object.IsPlayer(unitId) then return true end
	local race = unit.GetRace(unitId)
	return type( race ) == "table"
		and race.sysCreatureRace == "ENUM_CreatureRace_HUMANOID"
end

-- Build the (race:sex) or (race-only) key for the unit. Used by /mui 3dsave
-- to write under the right key, and by setPortrait3D for the bind-state's
-- raceKey field.
function Portraits.Portrait3DRaceKey( unitId )
	local race    = unit.GetRace(unitId)
	local raceStr = (type( race ) == "table" and (race.sysCharacterRaceName or race.sysCreatureRace)) or "?"
	if object.IsPlayer(unitId) then
		local sex = unit.GetSex(unitId)
		if type( sex ) == "table" and sex.sex ~= nil then
			return raceStr .. ":" .. tostring( sex.sex )
		end
	end
	return raceStr
end

-- Single resolver — returns (tune, key, source). Source ∈ {"user","preset","default"}.
-- IMPORTANT: unit.GetSex is players-only; calling it on a mob emits a C-side
-- "Player with ObjectId [...] not found (not a Player?)" warning that pcall
-- does NOT swallow. Gate the call via object.IsPlayer (unitId is guaranteed
-- to exist here — setPortrait3D IsExist-gates before reaching this resolver).
function Portraits.Portrait3DResolveTune( unitId )
	local tuneMap = (Config.profile and Config.profile.portraits3DTune) or {}
	local race    = unit.GetRace(unitId)
	local raceStr = (type( race ) == "table" and (race.sysCharacterRaceName or race.sysCreatureRace)) or "?"

	local sexKey = nil
	if object.IsPlayer(unitId) then
		local sex = unit.GetSex(unitId)
		if type( sex ) == "table" and sex.sex ~= nil then
			sexKey = raceStr .. ":" .. tostring( sex.sex )
		end
	end

	-- 1. User-saved tune wins. Precise (race:sex) first, then race-only (legacy).
	if sexKey and tuneMap[ sexKey ] then return tuneMap[ sexKey ], sexKey, "user" end
	if tuneMap[ raceStr ] then return tuneMap[ raceStr ], raceStr, "user" end
	-- 2. Curated preset.
	if sexKey and Portraits.PORTRAIT_3D_PRESETS[ sexKey ] then return Portraits.PORTRAIT_3D_PRESETS[ sexKey ], sexKey, "preset" end
	if Portraits.PORTRAIT_3D_PRESETS[ raceStr ] then return Portraits.PORTRAIT_3D_PRESETS[ raceStr ], raceStr, "preset" end
	-- 3. Hardcoded fallback.
	return PORTRAIT_3D_DEFAULT_TUNE, (sexKey or raceStr), "default"
end

function Portraits.SetPortrait3D( role, unitId )
	local state = Portraits.portraitState3D[ role ]
	if not state or not state.widget3D then return false end
	if not unitId or not object.IsExist(unitId) then
		Portraits.ClearPortrait3D( role )
		return true
	end
	if state.unitId == unitId then
		if state.shown ~= true then state.shown = true; state.widget3D:Show(true) end
		return true
	end

	-- For the Player role, the ConfigForm steppers bypass the race lookup —
	-- the player's own avatar deserves explicit per-frame tuning that beats
	-- any racial default. For other roles fall back to the race:sex resolver.
	local tune, raceKey
	if role == "player" and Config.profile then
		tune = {
			scale = Config.profile.portraits3DPlayerScale or 4.0,
			posZ  = Config.profile.portraits3DPlayerPosZ  or -6.0,
		}
		raceKey = Portraits.Portrait3DRaceKey and Portraits.Portrait3DRaceKey( unitId ) or "player"
	else
		tune, raceKey = Portraits.Portrait3DResolveTune( unitId )
	end

	mission.SetCharacterScene( state.sceneSlot, state.widget3D, unitId )
	mission.SetCharacterSceneScaleFactor(state.sceneSlot, tune.scale)
	mission.SetCharacterScenePosition(state.sceneSlot, { posX = 0.0, posY = 0.0, posZ = tune.posZ })
	state.unitId    = unitId
	state.raceKey   = raceKey
	state.tuneScale = tune.scale
	state.tunePosZ  = tune.posZ
	if state.shown ~= true then state.shown = true; state.widget3D:Show(true) end
	return true
end

function Portraits.ClearPortrait3D( role )
	local state = Portraits.portraitState3D[ role ]
	if not state then return end
	if state.unitId then
		mission.ClearCharacterScene(state.sceneSlot)
		state.unitId = nil
	end
	if state.widget3D and state.shown ~= false then
		state.shown = false
		state.widget3D:Show(false)
	end
end

function Portraits.ClearAllPortraits3D()
	for role, _ in pairs( Portraits.portraitState3D ) do Portraits.ClearPortrait3D( role ) end
end
