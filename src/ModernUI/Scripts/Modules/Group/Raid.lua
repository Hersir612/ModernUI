-- SPDX-License-Identifier: GPL-3.0-or-later

local Bars = E.Bars
local Config = E.Config
local Group = E.Group
local Roster = E.Roster
local UnitEvents = E.UnitEvents
local Visibility = E.Visibility

--------------------------------------------------------------------------------
-- ModernUI :: Raid
--------------------------------------------------------------------------------

function Group.RaidMemberStateText( state )
	if state == RAID_MEMBER_STATE_OFFLINE then return L.STATE_OFFLINE
	elseif state == RAID_MEMBER_STATE_FAR  then return L.STATE_FAR
	elseif state == RAID_MEMBER_STATE_AFK  then return L.STATE_AFK
	end
	return nil
end

-- HPFill spans the slot's name row at full HP. Origin moved from X=2 → 22
-- to leave 20px for the aspect slot at the left edge; available width
-- shrunk from 126 → 106 (130 slot − 22 left − 2 right).
local RAID_HPFILL_W = Group.RAID_SLOT_W - 24

local slots = Group.NewGroupSlots( "raid", Group.wtRaidBuffs, Group.wtRaidWatch, Group.wtRaidDispel, nil )
local _moveSlot = {}

-- Per-slot HP-fill cache. At raid scale (up to 24 slots) HP events storm, but the
-- integer fill width + the colour only change on a real HP / state transition.
-- Skip SetPlacementPlain (and the SetBackgroundColor) when neither
-- moved since the last dispatch — sub-pixel HP ticks round to the same width and
-- pay nothing. Weak-keyed so recycled slot fills GC out. (Colour compared by
-- value: hpFillColor can hand back a fresh table, e.g. the OFFLINE/FAR dim.)
local _raidFillCache = setmetatable( {}, { __mode = "k" } )
function Group.SetRaidHPFill( fillW, pct, color, width )
	if not fillW then return end
	if pct == nil then pct = 0 end
	if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
	local w = math.floor( (pct / 100) * (width or RAID_HPFILL_W) )
	local c = _raidFillCache[ fillW ]
	if not c then c = {}; _raidFillCache[ fillW ] = c end
	if c.w ~= w then
		c.w = w
		fillW:SetPlacementPlain( { sizeX = w } )
	end
	if color and (c.r ~= color.r or c.g ~= color.g or c.b ~= color.b or c.a ~= color.a) then
		c.r, c.g, c.b, c.a = color.r, color.g, color.b, color.a
		fillW:SetBackgroundColor(color)
	end
end

-- Buff strip params for the raid slot's bottom row (Y=24..36 inside a 38px
-- slot). Icons are 10×10 with a 2px gap; ten slots pack into 118px, fitting
-- the 130px-wide raid row with 2px padding either side.
local RAID_BUFF_COUNT  = 10
local RAID_BUFF_SZ     = 10
local RAID_BUFF_GAP    = 2
local RAID_BUFF_BASE_Y = 24

-- Aspect slot (top-left of the slot, ahead of the shifted HP bar / name).
-- Bind/refresh logic lives in GroupSlot.lua and is shared with the party
-- frame.
local RAID_ASPECT_SZ = 18
local RAID_ASPECT_X  = 2
local RAID_ASPECT_Y  = 2



local function raidFillWidth()
	if Group.GroupFrameCoreSize then return Group.GroupFrameCoreSize( "raid" ) - 24 end
	return RAID_HPFILL_W
end

-- HP fill, dead state, range dim and absorb of a live slot — shared by the full
-- refresh and the health path. `unavail` is the member's OFFLINE/FAR state.
local function paintRaidHealth( n, m, id, unavail, cachedRange )
	local fillW = Group.wtRaidHPFill[ n ]
	local info, dead, fill = slots:Health( n, m, id, unavail, cachedRange )
	local pct  = 100
	if info and info.value and info.limit and info.limit > 0 then
		pct = (info.value / info.limit) * 100
	elseif info and info.valuePercents then
		pct = info.valuePercents
	end
	local width = raidFillWidth()
	Group.SetRaidHPFill( fillW, pct, fill, width )
	-- RaidHPFill spans RAID_HPFILL_W after the left-edge aspect slot
	-- moved HPFill origin to X=22; pass that width to refreshAbsorb.
	-- A dead unit has no absorb to show.
	Bars.RefreshAbsorb( Group.wtRaidHPAbsorb[ n ], fillW, not dead and info or nil, width )
end

-- EVENT_OBJECT_HEALTH_CHANGED path (UnitEvents.lua roleHealth): the HP part of a live
-- slot. Name, buffs, aspect, aura watch and dispel have their own events; a
-- health tick used to redo all of them. Anything but a live slot for this very
-- unit takes the full refresh.
function Group.RefreshRaidSlotHealth( n )
	if Config.profile.useStockRaid or (Group.GroupToolsRaidSlotVisible and not Group.GroupToolsRaidSlotVisible( n )) then return end
	local id = UnitEvents.roleUnit[ Group.RAID_ROLE_KEYS[ n ] ]
	local m = Roster.raidMembers[ n ]
	if not slots:Available( n, m, id ) then
		Group.RefreshRaidSlot( n ); return
	end
	paintRaidHealth( n, m, id,
		m.state == RAID_MEMBER_STATE_OFFLINE or m.state == RAID_MEMBER_STATE_FAR, true )
end

local function paintEmptyRaidSlot( n, slotW, empty )
	local emptyDestination = empty and Group.RaidMoveShowingSlot and Group.RaidMoveShowingSlot( n ) or false
	if _moveSlot[ n ] ~= emptyDestination then
		_moveSlot[ n ] = emptyDestination
		if slotW.SetBackgroundColor then
			slotW:SetBackgroundColor( emptyDestination and { r = 0.13, g = 0.27, b = 0.30, a = 0.86 }
				or Config.profile.colors.barBg )
		end
	end
	if empty then
		slots:Clear( n )
		if Group.GroupToolsSetMember then Group.GroupToolsSetMember( "raid", n, nil ) end
		if emptyDestination then
			local name = Group.wtRaidName[ n ]
			if name then
				name:SetVal( "text", userMods.ToWString( L.GROUP_MOVE_HERE ) )
				name:SetClassVal( "color", "ColorWhite" )
				slots.names[ n ] = nil
			end
			Group.SetRaidHPFill( Group.wtRaidHPFill[ n ], 0 )
			if Group.wtRaidHPAbsorb[ n ] then Bars.HideAbsorb( Group.wtRaidHPAbsorb[ n ] ) end
		end
		slots:Show( slotW, emptyDestination )
	end

end

function Group.RefreshRaidSlot( n, now )
	local slotW = Group.wtRaidSlot[ n ]
	if not slotW then return end

	if Visibility.uiHidden or Config.profile.useStockRaid or (Group.GroupToolsRaidSlotVisible and not Group.GroupToolsRaidSlotVisible( n )) then
		if Group.GroupToolsSetMember then Group.GroupToolsSetMember( "raid", n, nil ) end
		slots:Clear( n )
		slots:Show( slotW, false ); return
	end

	local m = Roster.raidMembers[ n ]
	paintEmptyRaidSlot( n, slotW, not m )
	if not m then return end

	local id = UnitEvents.roleUnit[ Group.RAID_ROLE_KEYS[ n ] ]
	local live = id and object.IsExist( id )
	if live then Group.ResolveGroupMemberClass( m, id ) end
	if Group.GroupToolsSetMember then Group.GroupToolsSetMember( "raid", n, live and id or nil, m ) end

	slots:Name( n, Group.wtRaidName[ n ], m, Group.RaidMemberStateText( m.state ) )

	local fillW   = Group.wtRaidHPFill[ n ]
	local absorbW = Group.wtRaidHPAbsorb[ n ]
	-- Universe-style ghost cue: same condition shape as the party frame, but
	-- against the raid-specific state constants.
	local unavail = not live
		or m.state == RAID_MEMBER_STATE_OFFLINE
		or m.state == RAID_MEMBER_STATE_FAR
	local dimMul  = Bars.GroupSlotDimMul( unavail )
	if live then
		paintRaidHealth( n, m, id, unavail )
		slots:Paint( n, id, now )
	else
		local fill = (m.state == RAID_MEMBER_STATE_OFFLINE)
			and Config.profile.colors.offlineFill
			or  Config.profile.colors.farFill
		if dimMul < 1 then fill = Bars.DimColorAlpha( fill, dimMul ) end
		Group.SetRaidHPFill( fillW, 100, fill, raidFillWidth() )
		if absorbW then Bars.HideAbsorb( absorbW ) end
		-- Offline / far / unselectable: hide the strip so old icons don't linger.
		slots:Clear( n )
	end

	slots:Show( slotW, true )
end

function Group.RaidHasAnyMember()
	for n = 1, Group.RAID_SLOTS do
		if Roster.raidMembers[ n ] then return true end
	end
	return false
end

-- The spawn catch-up also covers an already-bound object whose row still
-- shows a placeholder from when it was unavailable.
function Group.RecoverRaidSlots()
	if Config.profile.useStockRaid then return end
	if slots:NeedsRecovery( Roster.raidMembers, Group.wtRaidSlot, RAID_MEMBER_STATE_OFFLINE, RAID_MEMBER_STATE_FAR ) then
		Group.RecomputeRaidRoles()
		Group.RefreshRaid()
	end
end

function Group.RaidRosterResolved()
	if not raid.IsExist() then return true end
	for n = 1, Group.RAID_SLOTS do
		local m = Roster.raidMembers[ n ]
		if m and m.state ~= RAID_MEMBER_STATE_OFFLINE then
			local id = UnitEvents.roleUnit[ Group.RAID_ROLE_KEYS[ n ] ]
			local pending = not id or (slots.shown[ Group.wtRaidSlot[ n ] ] and slots.live[ n ] ~= id)
			if m.state == RAID_MEMBER_STATE_FAR then
				if slots.live[ n ] and not object.IsExist( slots.live[ n ] ) then return false end
				if pending and m.id and object.IsExist( m.id ) then return false end
			elseif pending or not object.IsExist( id ) then
				return false
			end
		end
	end
	return true
end

local function hideSlots()
	for n = 1, Group.RAID_SLOTS do
		local s = Group.wtRaidSlot[ n ]
		-- through the slot's shown-state memory, or refreshRaidSlot would
		-- skip showing it again once the panel is back
		slots:Clear( n )
		if s then slots:Show( s, false ) end
	end
end

function Group.RefreshRaid()
	if Group.GroupToolsPreview and Group.GroupToolsPreview( "raid" ) then hideSlots(); return end
	if not Group.wtRaidGroup then return end
	if Group.RaidMoveSync then Group.RaidMoveSync() end
	-- Authoritative on raid.IsExist(): after leaving a raid (e.g. auto-dropped on
	-- battleground exit) raidMembers can be momentarily stale if the recompute
	-- didn't run, so hide directly when we're no longer in a raid rather than
	-- trusting the cached roster.
	local hide = Visibility.uiHidden or Config.profile.useStockRaid or not raid.IsExist() or not Group.RaidHasAnyMember()
	local start, created
	if not hide then
		start, created = slots:Prepare( Roster.raidMembers, Group.wtRaidSlot, Group.EnsureRaidSlot )
	end
	if Group.GroupToolsLayout then Group.GroupToolsLayout( "raid", not hide ) end
	if hide then
		Group.wtRaidGroup:Show(false)
		hideSlots()
		return
	end
	Group.wtRaidGroup:Show(true)
	local now = common.GetAbsTimeMs()
	for n = 1, Group.RAID_SLOTS do Group.RefreshRaidSlot( n, now ) end
	if start then
		if Group.IsReadyCheckActive() then Group.RefreshReadyCheck() end
		E.Diagnostics.RecordGroupInit( "raid", start, created )
	end
end

local raidSlotByRole = {}
for n = 1, Group.RAID_SLOTS do
	slots:WatchAuras( n, Group.RAID_ROLE_KEYS[ n ], Roster.raidMembers )
	Group.refreshRaidN[ n ] = function() Group.RefreshRaidSlot( n ) end
	Group.refreshRaidHealthN[ n ] = function() Group.RefreshRaidSlotHealth( n ) end
	raidSlotByRole[ Group.RAID_ROLE_KEYS[ n ] ] = n
end

function Group.BindRaidSlots()
	if not Group.wtRaidGroup then return end
	local template = Group.wtRaidGroup:GetChildChecked( "RaidSlot", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end

	template:Show(false)

	slots.desc = desc
	if Group.GroupToolsBindPanel then Group.GroupToolsBindPanel( "raid", Group.wtRaidGroup ) end
end

function Group.EnsureRaidSlot( n )
	if Group.wtRaidSlot[ n ] then return Group.wtRaidSlot[ n ] end
	if not slots.desc then return end
	local clone = Group.wtRaidGroup:CreateChildByDesc( slots.desc )
	if not (clone and clone:IsValid()) then return end
	clone:SetName( "RaidSlot" .. n )
	Group.wtRaidSlot[ n ]     = clone
	Group.wtRaidName[ n ]     = clone:GetChildChecked( "RaidName",   false )
	Group.wtRaidHPFill[ n ]   = clone:GetChildChecked( "RaidHPFill", false )
	Group.wtRaidHPAbsorb[ n ] = clone:GetChildChecked( "Absorb",     false )
	-- Match the flat dark backdrop the other unit frames use (PlayerHPBar
	-- etc.) instead of the previous ButtonRegularNormal chrome.
	clone:SetBackgroundColor(Config.profile.colors.barBg)
	clone:Show(false)
	-- Buff strip — bindBuffSlots looks up the BuffSlot template
	-- declared as a child of RaidSlot.xdb. Slot names follow
	-- Raid<N>BuffSlot<M> so OnReactionMuiBuffHover can route the
	-- tooltip back to wtRaidBuffs[N][M].
	Group.wtRaidBuffs[ n ] = {}
	if E.Auras.BindBuffSlots then
		E.Auras.BindBuffSlots( clone, "Raid" .. n .. "BuffSlot", Group.wtRaidBuffs[ n ],
			RAID_BUFF_COUNT, false, RAID_BUFF_BASE_Y,
			RAID_BUFF_SZ, RAID_BUFF_GAP, nil, true )
	end
	Group.BindGroupAspectSlot( clone, "Raid", n,
		RAID_ASPECT_SZ, RAID_ASPECT_X, RAID_ASPECT_Y, Group.wtRaidBuffs )
	-- Ready-check swatch — pinned to the top-right corner of the
	-- slot (the aspect icon lives in the top-LEFT, so the two
	-- never collide). 16px square inset 2px from the right edge.
	if Group.BindReadyCheckSlot then
		Group.wtRaidCheck[ n ] = Group.BindReadyCheckSlot(
			clone, "RaidCheck" .. n,
			Group.RAID_SLOT_W - 16 - 2, 2 )
	end
	if Group.BindAuraWatchSlot then
		Group.wtRaidWatch[ n ] = Group.BindAuraWatchSlot( clone, "RaidWatch" .. n, 2, 2 )
	end
	if Group.BindDispelSlot then
		Group.wtRaidDispel[ n ] = Group.BindDispelSlot( clone )
	end
	if Group.GroupToolsBindSlot then
		Group.GroupToolsBindSlot( "raid", n, clone, Group.wtRaidBuffs[ n ], Group.wtRaidCheck[ n ] )
	end
	if Group.IsReadyCheckActive() and Group.wtRaidName[ n ] then
		Group.wtRaidName[ n ]:SetPlacementPlain( { highPosX = 20 } )
	end
	slots:ApplyFonts( n )
	return clone
end

function Group.RecomputeRaidRoles()
	local exists = raid.IsExist()
	local groups = exists and raid.GetMembers() or nil
	if Group.GroupToolsRosterChanged then Group.GroupToolsRosterChanged( "raid", exists ) end

	-- Assign each occupied slot directly instead of clearing all 24 first.
	-- setRoleUnit's oldId==newId early-out then no-ops a member whose slot is
	-- unchanged, so it keeps its PE subscription. The old clear-all-then-
	-- reassign set oldId=nil on every slot first, so the early-out never fired
	-- and every member was DisablePersonalEvent'd + EnablePersonalEvent'd
	-- (~4 calls each, ~192 wasted C-calls per full-raid recompute). Track which
	-- slots got an occupant and release only the rest.
	local filled = {}
	if type( groups ) == "table" then
		for gIdx = 1, 4 do
			local grp = groups[ gIdx ]
			if type( grp ) == "table" then
				for mIdx = 1, 6 do
					local m = grp[ mIdx ]
					if m then
						local n = (gIdx - 1) * 6 + mIdx
						Roster.raidMembers[ n ] = m
						UnitEvents.SetRoleUnit( "raid" .. n, m.id or nil )
						filled[ n ] = true
					end
				end
			end
		end
	end
	for n = 1, Group.RAID_SLOTS do
		if not filled[ n ] then
			Roster.raidMembers[ n ] = nil
			UnitEvents.SetRoleUnit( "raid" .. n, nil )
		end
	end
end

function Group.OnRaidChanged( _params ) Group.RecomputeRaidRoles(); Group.RefreshRaid(); Group.RefreshParty() end
-- First position updates can arrive as members stream in. A selected target
-- can already have an oUF binding while its raid row still needs a first paint.
local _lastRaidCatchMs = 0
Group.OnRaidMemberPositionUpdated = function( params )
	if Config.profile and Config.profile.useStockRaid then return end
	local id = params and params.id
	if not id then return end
	local watchers = UnitEvents.unitWatchers[ id ]
	if watchers then
		for role in pairs( watchers ) do
			local n = raidSlotByRole[ role ]
			if n and (Visibility.uiHidden or slots.live[ n ] == id
				or (Group.GroupToolsRaidSlotVisible and not Group.GroupToolsRaidSlotVisible( n ))) then return end
		end
	end
	-- Coalesce: many members can stream in together, each firing its own
	-- position update; one diffed recompute binds every currently-loaded member.
	local nowMs = common.GetAbsTimeMs() or 0
	if (nowMs - _lastRaidCatchMs) < 250 then return end
	_lastRaidCatchMs = nowMs
	if Group.RecomputeRaidRoles then Group.RecomputeRaidRoles() end
	if Group.RefreshRaid then Group.RefreshRaid() end
end
