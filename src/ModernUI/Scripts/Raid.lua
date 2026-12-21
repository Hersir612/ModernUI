-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Raid
--------------------------------------------------------------------------------

function raidMemberStateText( state )
	if state == RAID_MEMBER_STATE_OFFLINE then return L.STATE_OFFLINE
	elseif state == RAID_MEMBER_STATE_FAR  then return L.STATE_FAR
	elseif state == RAID_MEMBER_STATE_AFK  then return L.STATE_AFK
	end
	return nil
end

-- HPFill spans the slot's name row at full HP. Origin moved from X=2 → 22
-- to leave 20px for the aspect slot at the left edge; available width
-- shrunk from 126 → 106 (130 slot − 22 left − 2 right).
local RAID_HPFILL_W = RAID_SLOT_W - 24

local slots = newGroupSlots( "raid", wtRaidBuffs, wtRaidWatch, wtRaidDispel, nil )
local _moveSlot = {}

-- Per-slot HP-fill cache. At raid scale (up to 24 slots) HP events storm, but the
-- integer fill width + the colour only change on a real HP / state transition.
-- Skip SetPlacementPlain (and the SetBackgroundColor) when neither
-- moved since the last dispatch — sub-pixel HP ticks round to the same width and
-- pay nothing. Weak-keyed so recycled slot fills GC out. (Colour compared by
-- value: hpFillColor can hand back a fresh table, e.g. the OFFLINE/FAR dim.)
local _raidFillCache = setmetatable( {}, { __mode = "k" } )
function setRaidHPFill( fillW, pct, color, width )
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
	if groupFrameCoreSize then return groupFrameCoreSize( "raid" ) - 24 end
	return RAID_HPFILL_W
end

-- HP fill, dead state, range dim and absorb of a live slot — shared by the full
-- refresh and the health path. `unavail` is the member's OFFLINE/FAR state.
local function paintRaidHealth( n, m, id, unavail, cachedRange )
	local fillW = wtRaidHPFill[ n ]
	local dead = isDeadLive( id )
	-- a live member can also be dimmed for distance (Range tab); the health
	-- path takes the last measurement (cachedRange), a full repaint measures
	local dimMul = not unavail and not dead and groupToolsRangeDim and groupToolsRangeDim( "raid", n )
		or groupSlotDimMul( unavail, id, dead, cachedRange )
	local info = hpInfoLive( id )
	local pct  = 100
	if info and info.value and info.limit and info.limit > 0 then
		pct = (info.value / info.limit) * 100
	elseif info and info.valuePercents then
		pct = info.valuePercents
	end
	local fill = hpFillColor( info, dead, partyClassColor( m.className ) )
	if dimMul < 1 then fill = dimColorAlpha( fill, dimMul ) end
	local width = raidFillWidth()
	setRaidHPFill( fillW, pct, fill, width )
	if groupToolsHealth then groupToolsHealth( "raid", n, info, dead ) end
	-- RaidHPFill spans RAID_HPFILL_W after the left-edge aspect slot
	-- moved HPFill origin to X=22; pass that width to refreshAbsorb.
	-- A dead unit has no absorb to show.
	refreshAbsorb( wtRaidHPAbsorb[ n ], fillW, not dead and info or nil, width )
end

-- EVENT_OBJECT_HEALTH_CHANGED path (PE.lua roleHealth): the HP part of a live
-- slot. Name, buffs, aspect, aura watch and dispel have their own events; a
-- health tick used to redo all of them. Anything but a live slot for this very
-- unit takes the full refresh.
function refreshRaidSlotHealth( n )
	if settings.useStockRaid or (groupToolsRaidSlotVisible and not groupToolsRaidSlotVisible( n )) then return end
	local id = roleUnit[ RAID_ROLE_KEYS[ n ] ]
	local m = raidMembers[ n ]
	if uiHidden or not id or not m or slots.live[ n ] ~= id or not object.IsExist( id ) then
		refreshRaidSlot( n ); return
	end
	paintRaidHealth( n, m, id,
		m.state == RAID_MEMBER_STATE_OFFLINE or m.state == RAID_MEMBER_STATE_FAR, true )
end

local function paintEmptyRaidSlot( n, slotW, empty )
	local emptyDestination = empty and raidMoveShowingSlot and raidMoveShowingSlot( n ) or false
	if _moveSlot[ n ] ~= emptyDestination then
		_moveSlot[ n ] = emptyDestination
		if slotW.SetBackgroundColor then
			slotW:SetBackgroundColor( emptyDestination and { r = 0.13, g = 0.27, b = 0.30, a = 0.86 }
				or settings.colors.barBg )
		end
	end
	if empty then
		slots:Clear( n )
		if groupToolsSetMember then groupToolsSetMember( "raid", n, nil ) end
		if emptyDestination then
			local name = wtRaidName[ n ]
			if name then
				name:SetVal( "text", userMods.ToWString( L.GROUP_MOVE_HERE ) )
				name:SetClassVal( "color", "ColorWhite" )
				slots.names[ n ] = nil
			end
			setRaidHPFill( wtRaidHPFill[ n ], 0 )
			if wtRaidHPAbsorb[ n ] then hideAbsorb( wtRaidHPAbsorb[ n ] ) end
		end
		slots:Show( slotW, emptyDestination )
	end

end

function refreshRaidSlot( n, now )
	local slotW = wtRaidSlot[ n ]
	if not slotW then return end

	if uiHidden or settings.useStockRaid or (groupToolsRaidSlotVisible and not groupToolsRaidSlotVisible( n )) then
		if groupToolsSetMember then groupToolsSetMember( "raid", n, nil ) end
		slots:Clear( n )
		slots:Show( slotW, false ); return
	end

	local m = raidMembers[ n ]
	paintEmptyRaidSlot( n, slotW, not m )
	if not m then return end

	local id = roleUnit[ RAID_ROLE_KEYS[ n ] ]
	local live = id and object.IsExist( id )
	if live then resolveGroupMemberClass( m, id ) end
	if groupToolsSetMember then groupToolsSetMember( "raid", n, live and id or nil, m ) end

	slots:Name( n, wtRaidName[ n ], m, raidMemberStateText( m.state ) )

	local fillW   = wtRaidHPFill[ n ]
	local absorbW = wtRaidHPAbsorb[ n ]
	-- Universe-style ghost cue: same condition shape as the party frame, but
	-- against the raid-specific state constants.
	local unavail = not live
		or m.state == RAID_MEMBER_STATE_OFFLINE
		or m.state == RAID_MEMBER_STATE_FAR
	local dimMul  = groupSlotDimMul( unavail )
	if live then
		paintRaidHealth( n, m, id, unavail )
		slots:Paint( n, id, now )
	else
		local fill = (m.state == RAID_MEMBER_STATE_OFFLINE)
			and settings.colors.offlineFill
			or  settings.colors.farFill
		if dimMul < 1 then fill = dimColorAlpha( fill, dimMul ) end
		setRaidHPFill( fillW, 100, fill, raidFillWidth() )
		if absorbW then hideAbsorb( absorbW ) end
		-- Offline / far / unselectable: hide the strip so old icons don't linger.
		slots:Clear( n )
	end

	slots:Show( slotW, true )
end

function raidHasAnyMember()
	for n = 1, RAID_SLOTS do
		if raidMembers[ n ] then return true end
	end
	return false
end

-- The spawn catch-up also covers an already-bound object whose row still
-- shows a placeholder from when it was unavailable.
function recoverRaidSlots()
	if settings.useStockRaid then return end
	if slots:NeedsRecovery( raidMembers, wtRaidSlot, RAID_MEMBER_STATE_OFFLINE, RAID_MEMBER_STATE_FAR ) then
		recomputeRaidRoles()
		refreshRaid()
	end
end

function raidRosterResolved()
	if not raid.IsExist() then return true end
	for n = 1, RAID_SLOTS do
		local m = raidMembers[ n ]
		if m and m.state ~= RAID_MEMBER_STATE_OFFLINE then
			local id = roleUnit[ RAID_ROLE_KEYS[ n ] ]
			local pending = not id or (slots.shown[ wtRaidSlot[ n ] ] and slots.live[ n ] ~= id)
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
	for n = 1, RAID_SLOTS do
		local s = wtRaidSlot[ n ]
		-- through the slot's shown-state memory, or refreshRaidSlot would
		-- skip showing it again once the panel is back
		slots:Clear( n )
		if s then slots:Show( s, false ) end
	end
end

function refreshRaid()
	if groupToolsPreview and groupToolsPreview( "raid" ) then hideSlots(); return end
	if not wtRaidGroup then return end
	if raidMoveSync then raidMoveSync() end
	-- Authoritative on raid.IsExist(): after leaving a raid (e.g. auto-dropped on
	-- battleground exit) raidMembers can be momentarily stale if the recompute
	-- didn't run, so hide directly when we're no longer in a raid rather than
	-- trusting the cached roster.
	local hide = uiHidden or settings.useStockRaid or not raid.IsExist() or not raidHasAnyMember()
	if groupToolsLayout then groupToolsLayout( "raid", not hide ) end
	if hide then
		wtRaidGroup:Show(false)
		hideSlots()
		return
	end
	wtRaidGroup:Show(true)
	local now = common.GetAbsTimeMs()
	for n = 1, RAID_SLOTS do refreshRaidSlot( n, now ) end
end

local raidSlotByRole = {}
for n = 1, RAID_SLOTS do
	refreshRaidN[ n ] = function() refreshRaidSlot( n ) end
	refreshRaidHealthN[ n ] = function() refreshRaidSlotHealth( n ) end
	raidSlotByRole[ RAID_ROLE_KEYS[ n ] ] = n
end

function bindRaidSlots()
	if not wtRaidGroup then return end
	local template = wtRaidGroup:GetChildChecked( "RaidSlot", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end

	template:Show(false)

	-- Slot grew from 24 → 38 to host a 10px buff strip at Y=24..36 below the
	-- name+HP row. Width and inter-slot gap stay; vertical pitch grows so
	-- groups don't visually overlap.
	local SLOT_W, SLOT_H, GAP = RAID_SLOT_W, 38, 2
	for n = 1, RAID_SLOTS do
		local clone = wtRaidGroup:CreateChildByDesc( desc )
		if clone and clone.IsValid and clone:IsValid() then
			clone:SetName("RaidSlot" .. n)
			local g = math.floor( (n - 1) / 6 ) + 1
			local s = ((n - 1) % 6) + 1
			local p = clone:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX     = (g - 1) * (SLOT_W + GAP)
				p.highPosX = p.posX
				p.posY     = (s - 1) * (SLOT_H + GAP)
				p.highPosY = p.posY
				p.sizeX    = SLOT_W
				p.sizeY    = SLOT_H
				clone:SetPlacementPlain(p)
			end
			wtRaidSlot[ n ]     = clone
			wtRaidName[ n ]     = clone:GetChildChecked( "RaidName",   false )
			wtRaidHPFill[ n ]   = clone:GetChildChecked( "RaidHPFill", false )
			wtRaidHPAbsorb[ n ] = clone:GetChildChecked( "Absorb",     false )
			-- Match the flat dark backdrop the other unit frames use (PlayerHPBar
			-- etc.) instead of the previous ButtonRegularNormal chrome.
			clone:SetBackgroundColor(settings.colors.barBg)
			clone:Show(false)
			-- Buff strip — bindBuffSlots looks up the BuffSlot template
			-- declared as a child of RaidSlot.xdb. Slot names follow
			-- Raid<N>BuffSlot<M> so OnReactionMuiBuffHover can route the
			-- tooltip back to wtRaidBuffs[N][M].
			wtRaidBuffs[ n ] = {}
			if bindBuffSlots then
				bindBuffSlots( clone, "Raid" .. n .. "BuffSlot", wtRaidBuffs[ n ],
					RAID_BUFF_COUNT, false, RAID_BUFF_BASE_Y,
					RAID_BUFF_SZ, RAID_BUFF_GAP )
			end
			bindGroupAspectSlot( clone, "Raid", n,
				RAID_ASPECT_SZ, RAID_ASPECT_X, RAID_ASPECT_Y, wtRaidBuffs )
			-- Ready-check swatch — pinned to the top-right corner of the
			-- slot (the aspect icon lives in the top-LEFT, so the two
			-- never collide). 16px square inset 2px from the right edge.
			if bindReadyCheckSlot then
				wtRaidCheck[ n ] = bindReadyCheckSlot(
					clone, "RaidCheck" .. n,
					RAID_SLOT_W - 16 - 2, 2 )
			end
			if bindAuraWatchSlot then
				wtRaidWatch[ n ] = bindAuraWatchSlot( clone, "RaidWatch" .. n, 2, 2 )
			end
			if bindDispelSlot then
				wtRaidDispel[ n ] = bindDispelSlot( clone )
			end
			if groupToolsBindSlot then
				groupToolsBindSlot( "raid", n, clone, wtRaidBuffs[ n ], wtRaidCheck[ n ] )
			end
		end
	end
	if groupToolsBindPanel then groupToolsBindPanel( "raid", wtRaidGroup ) end
end

function recomputeRaidRoles()
	local exists = raid.IsExist()
	local groups = exists and raid.GetMembers() or nil
	if groupToolsRosterChanged then groupToolsRosterChanged( "raid", exists ) end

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
						raidMembers[ n ] = m
						setRoleUnit( "raid" .. n, m.id or nil )
						filled[ n ] = true
					end
				end
			end
		end
	end
	for n = 1, RAID_SLOTS do
		if not filled[ n ] then
			raidMembers[ n ] = nil
			setRoleUnit( "raid" .. n, nil )
		end
	end
end

-- Phase B: invoked from Init.lua's group/raid AceBucket (one sweep per 0.2s
-- burst); the per-event aliases died with the direct registrations.
function OnRaidChanged( _params ) recomputeRaidRoles(); refreshRaid(); refreshParty() end
-- First position updates can arrive as members stream in. A selected target
-- can already have an oUF binding while its raid row still needs a first paint.
local _lastRaidCatchMs = 0
OnRaidMemberPositionUpdated = function( params )
	if settings and settings.useStockRaid then return end
	local id = params and params.id
	if not id then return end
	local watchers = unitWatchers[ id ]
	if watchers then
		for role in pairs( watchers ) do
			local n = raidSlotByRole[ role ]
			if n and (uiHidden or slots.live[ n ] == id
				or (groupToolsRaidSlotVisible and not groupToolsRaidSlotVisible( n ))) then return end
		end
	end
	-- Coalesce: many members can stream in together, each firing its own
	-- position update; one diffed recompute binds every currently-loaded member.
	local nowMs = common.GetAbsTimeMs() or 0
	if (nowMs - _lastRaidCatchMs) < 250 then return end
	_lastRaidCatchMs = nowMs
	if recomputeRaidRoles then recomputeRaidRoles() end
	if refreshRaid then refreshRaid() end
end
