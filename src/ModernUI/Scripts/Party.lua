-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Party
--------------------------------------------------------------------------------

-- Party buff strip params — placed to the right of each slot. Eight 14×14
-- icons with 2px gap pack into 126px; slot itself stays 200 wide so the
-- combined slot+strip is 200 + 2 + 126 = 328 inside a 340-wide group.
-- Buffs split into two rows (positive top, negative bottom), like the
-- player/target frames. PARTY_BUFF_COUNT is PER ROW, so bindBuffSlots with
-- splitRows=true allocates 2*COUNT slots. Two 14px rows + 2px gap = 30px,
-- top-anchored at Y=3 so the pair is vertically centred in the 36px slot.
local PARTY_BUFF_COUNT = 6
local PARTY_BUFF_SZ    = 14
local PARTY_BUFF_GAP   = 2
local PARTY_BUFF_BASE_X = 202
local PARTY_BUFF_BASE_Y = 3

-- Aspect slot (top-right corner of the slot). PartyName.xdb's HighPos was
-- bumped 4→22 to make room. Slot/refresh logic lives in GroupSlot.lua and
-- is shared with the raid frame.
local PARTY_ASPECT_SZ = 18
local PARTY_ASPECT_X  = 180
local PARTY_ASPECT_Y  = 2

local slots = newGroupSlots( "party", wtPartyBuffs, wtPartyWatch, wtPartyDispel, BUFF_MODE_SPLIT )

function memberStateText( state )
	if state == GROUP_MEMBER_STATE_OFFLINE then return L.STATE_OFFLINE
	elseif state == GROUP_MEMBER_STATE_FAR  then return L.STATE_FAR
	elseif state == GROUP_MEMBER_STATE_AFK  then return L.STATE_AFK
	elseif state == GROUP_MEMBER_STATE_MERC then return L.STATE_MERC
	end
	return nil
end

function partyClassCssName( className )
	if not settings.classColorName or not className then return "ColorWhite" end
	return CLASS_CSS[ className ] or "ColorWhite"
end

function partyClassColor( className )
	if not settings.classColorHP or not className then return settings.colors.hpGeneric end
	return settings.classColors[ className ] or settings.colors.hpGeneric
end

function resolveGroupMemberClass( m, liveId )
	if m.className and m.className ~= "" then return end
	local info = unit.GetClass( liveId )
	if info then m.className = info.className end
end



-- HP bar, dead state, range dim and absorb of a live slot — shared by the full
-- refresh and the health path. `unavail` is the member's OFFLINE/FAR state.
local function paintPartyHealth( n, m, id, unavail, cachedRange )
	local barW, fillW, textW = wtPartyHPBar[ n ], wtPartyHPFill[ n ], wtPartyHPText[ n ]
	local dead = isDeadLive( id )
	-- a live member can also be dimmed for distance (Range tab); the health
	-- path takes the last measurement (cachedRange), a full repaint measures
	local dimMul = not unavail and not dead and groupToolsRangeDim and groupToolsRangeDim( "party", n )
		or groupSlotDimMul( unavail, id, dead, cachedRange )
	local info = hpInfoLive( id )
	if groupToolsHealth then groupToolsHealth( "party", n, info, dead ) end
	local fill = hpFillColor( info, dead, partyClassColor( m.className ) )
	if dimMul < 1 then fill = dimColorAlpha( fill, dimMul ) end
	local liveW = liveBarW( barW, MINI_BAR_WIDTH )
	refreshBar( barW, fillW, textW, info, fill, liveW )
	if dead then
		setBarText( textW, L.STATE_DEAD )
		setFillPercent( fillW, 100, liveW )
	end
	-- A dead unit has no absorb to show.
	refreshAbsorb( wtPartyHPAbsorb[ n ], fillW, not dead and info or nil, liveW )
end

-- EVENT_OBJECT_HEALTH_CHANGED path (PE.lua roleHealth): the HP part of a live
-- slot. Name, buffs, aspect, aura watch, dispel and portrait have their own
-- events; a health tick used to redo all of them. Anything but a live slot
-- for this very unit takes the full refresh.
function refreshPartySlotHealth( n )
	local id = roleUnit[ PARTY_ROLE_KEYS[ n ] ]
	local m = partyMembers[ n ]
	if uiHidden or not id or not m or slots.live[ n ] ~= id or not object.IsExist( id ) then
		refreshPartySlot( n ); return
	end
	paintPartyHealth( n, m, id,
		m.state == GROUP_MEMBER_STATE_OFFLINE or m.state == GROUP_MEMBER_STATE_FAR, true )
end

function refreshPartySlot( n, now )
	local slotW = wtPartySlot[ n ]
	if not slotW then return end

	if uiHidden or not settings.showParty or settings.useStockParty then
		if groupToolsSetMember then groupToolsSetMember( "party", n, nil ) end
		slots:Clear( n )
		slots:Show( slotW, false ); return
	end

	local m = partyMembers[ n ]
	if not m then
		if groupToolsSetMember then groupToolsSetMember( "party", n, nil ) end
		slots:Clear( n )
		slots:Show( slotW, false ); return
	end

	local id = roleUnit[ PARTY_ROLE_KEYS[ n ] ]
	local live = id and object.IsExist( id )
	if live then resolveGroupMemberClass( m, id ) end
	if groupToolsSetMember then groupToolsSetMember( "party", n, live and id or nil, m ) end

	slots:Name( n, wtPartyName[ n ], m )

	local fillW, textW = wtPartyHPFill[ n ], wtPartyHPText[ n ]
	local absorbW = wtPartyHPAbsorb[ n ]
	local placeholder = memberStateText( m.state )
	-- Universe-style "ghosted" cue. unavail covers the explicit OFFLINE/FAR
	-- states and the implicit id-missing case (also unreachable). AFK and
	-- DEAD-in-range stay at full opacity — those get the text label only.
	local unavail = not live
		or m.state == GROUP_MEMBER_STATE_OFFLINE
		or m.state == GROUP_MEMBER_STATE_FAR
	local dimMul  = groupSlotDimMul( unavail )
	if live then
		paintPartyHealth( n, m, id, unavail )
		slots:Paint( n, id, now )
	else
		local fill
		if m.state == GROUP_MEMBER_STATE_OFFLINE then fill = settings.colors.offlineFill
		else                                          fill = settings.colors.farFill end
		if dimMul < 1 then fill = dimColorAlpha( fill, dimMul ) end
		setFillColor( fillW, fill )
		setFillPercent( fillW, 100, liveBarW( wtPartyHPBar[ n ], MINI_BAR_WIDTH ) )
		setBarText( textW, placeholder or "?" )
		if absorbW then hideAbsorb( absorbW ) end
		slots:Clear( n )
	end

	slots:Show( slotW, true )
	if live and refreshPartyPortrait then refreshPartyPortrait( n, id ) end
end

function partyHasAnyMember()
	for n = 1, PARTY_SLOTS do
		if partyMembers[ n ] then return true end
	end
	return false
end

-- A visible placeholder needs a full paint when its object becomes available.
function recoverPartySlots()
	if settings.useStockParty or not settings.showParty or not next( partyMembers ) or raid.IsExist() then return end
	if slots:NeedsRecovery( partyMembers, wtPartySlot, GROUP_MEMBER_STATE_OFFLINE, GROUP_MEMBER_STATE_FAR ) then
		recomputePartyRoles()
		refreshParty()
	end
end

function partyRosterResolved()
	for n = 1, PARTY_SLOTS do
		local m = partyMembers[ n ]
		if m and m.state ~= GROUP_MEMBER_STATE_OFFLINE then
			local id = roleUnit[ PARTY_ROLE_KEYS[ n ] ]
			local pending = not id or (slots.shown[ wtPartySlot[ n ] ] and slots.live[ n ] ~= id)
			if m.state == GROUP_MEMBER_STATE_FAR then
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
	for n = 1, PARTY_SLOTS do
		local s = wtPartySlot[ n ]
		-- through the slot's shown-state memory, or refreshPartySlot would
		-- skip showing it again once the panel is back
		slots:Clear( n )
		if s then slots:Show( s, false ) end
	end
end

function refreshParty()
	if groupToolsPreview and groupToolsPreview( "party" ) then hideSlots(); return end
	if settings and settings.useStockParty then
		hideSlots()
		if groupToolsLayout then groupToolsLayout( "party", false ) end
		if wtPartyGroup then wtPartyGroup:Show(false) end
		return
	end
	if not wtPartyGroup then return end
	local inRaid = raid.IsExist() and true or false
	local hide = uiHidden or not settings.showParty or not partyHasAnyMember() or inRaid
	if groupToolsLayout then groupToolsLayout( "party", not hide ) end
	if hide then
		wtPartyGroup:Show(false)
		hideSlots()
		return
	end
	wtPartyGroup:Show(true)
	local now = common.GetAbsTimeMs()
	for n = 1, PARTY_SLOTS do refreshPartySlot( n, now ) end
end

for n = 1, PARTY_SLOTS do
	refreshPartyN[ n ] = function() refreshPartySlot( n ) end
	refreshPartyHealthN[ n ] = function() refreshPartySlotHealth( n ) end
end

function bindPartySlots()
	if not wtPartyGroup then return end
	local template = wtPartyGroup:GetChildChecked( "PartySlot", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end
	template:Show(false)

	-- Slot widens to 340 so the buff strip at X=202..328 lives INSIDE
	-- the pickable bounds — outside-bounds children render but Allods
	-- doesn't pick them on hover, so tooltips silently fail. HPBar /
	-- Name keep their XDB-declared 0..200 / 4..(W-22) placements.
	local SLOT_W, SLOT_H, GAP = 340, 36, 2
	for n = 1, PARTY_SLOTS do
		local clone = wtPartyGroup:CreateChildByDesc( desc )
		if clone and clone.IsValid and clone:IsValid() then
			clone:SetName("PartySlot" .. n)
			local p = clone:GetPlacementPlain()
			if type( p ) == "table" then
				p.posX     = 0
				p.highPosX = 0
				p.posY     = (n - 1) * (SLOT_H + GAP)
				p.highPosY = p.posY
				p.sizeX    = SLOT_W
				p.sizeY    = SLOT_H
				clone:SetPlacementPlain(p)
			end
			wtPartySlot[ n ]   = clone
			wtPartyName[ n ]   = clone:GetChildChecked( "PartyName",   false )
			local hpBar        = clone:GetChildChecked( "PartyHPBar",  false )
			wtPartyHPBar[ n ]  = hpBar
			if hpBar then
				wtPartyHPFill[ n ]   = hpBar:GetChildChecked( "Fill",    false )
				wtPartyHPText[ n ]   = hpBar:GetChildChecked( "BarText", false )
				wtPartyHPAbsorb[ n ] = hpBar:GetChildChecked( "Absorb",  false )
				-- Match the flat dark backdrop the other unit frames use
				-- (PlayerHPBar / TargetHPBar / RaidSlot). Init.lua sets this
				-- only on singleton bars; per-slot clones need the same
				-- treatment at bind time so PlayerHPBar and PartyHPBar share
				-- visual style.
				hpBar:SetBackgroundColor(settings.colors.barBg)
			end
			clone:Show(false)
			-- Buff strip — bindBuffSlots reuses the BuffSlot template
			-- declared as a 4th child of PartySlot.xdb. Names follow
			-- Party<N>BuffSlot<M> so OnReactionMuiBuffHover can route
			-- the tooltip back to wtPartyBuffs[N][M]. baseX moves the
			-- whole strip right of the slot's HP bar; bindBuffSlots
			-- records it on the list so refreshBuffSlots reuses it
			-- (otherwise the per-tick refresh would re-pack at X=0).
			wtPartyBuffs[ n ] = {}
			if bindBuffSlots then
				-- splitRows=true → 2 rows of PARTY_BUFF_COUNT (positive top,
				-- negative bottom), driven by BUFF_MODE_SPLIT in the refresh.
				bindBuffSlots( clone, "Party" .. n .. "BuffSlot", wtPartyBuffs[ n ],
					PARTY_BUFF_COUNT, true, PARTY_BUFF_BASE_Y,
					PARTY_BUFF_SZ, PARTY_BUFF_GAP, PARTY_BUFF_BASE_X )
			end
			bindGroupAspectSlot( clone, "Party", n,
				PARTY_ASPECT_SZ, PARTY_ASPECT_X, PARTY_ASPECT_Y, wtPartyBuffs )
			-- Ready-check swatch — anchored just to the left of the aspect
			-- corner (PARTY_ASPECT_X) so it occupies the same top-right
			-- band, lit only during an active group/raid ready check.
			if bindReadyCheckSlot then
				wtPartyCheck[ n ] = bindReadyCheckSlot(
					clone, "PartyCheck" .. n,
					PARTY_ASPECT_X - 16 - 2, PARTY_ASPECT_Y )
			end
			if bindAuraWatchSlot then
				wtPartyWatch[ n ] = bindAuraWatchSlot( clone, "PartyWatch" .. n, 2, 2 )
			end
			if bindDispelSlot then
				wtPartyDispel[ n ] = bindDispelSlot( clone )
			end
			if groupToolsBindSlot then
				groupToolsBindSlot( "party", n, clone, wtPartyBuffs[ n ], wtPartyCheck[ n ] )
			end
		end
	end
	if groupToolsBindPanel then groupToolsBindPanel( "party", wtPartyGroup ) end
end

-- /mui partydiag — dump leader cache + per-slot member uniqueId/name so
-- we can see why the leader marker isn't appearing.
function diagParty()
	log( string.format( "[party] showLeaderMarker=%s",
		tostring( settings and settings.showLeaderMarker ) ) )
	for n = 1, PARTY_SLOTS do
		local m = partyMembers[ n ]
		if m then
			local nameStr = (m.name and userMods.FromWString( m.name )) or "?"
			local hasUid  = m.uniqueId ~= nil
			local isLead  = isMemberLeader and isMemberLeader( m )
			log( string.format( "[party] slot=%d name=%s hasUid=%s isLeader=%s",
				n, tostring( nameStr ), tostring( hasUid ), tostring( isLead ) ) )
		end
	end
end

function recomputePartyRoles()
	-- Snapshot group.GetMembers() (self at index 1, others 2..6).
	local exists = group.IsExist()
	local members = exists and group.GetMembers() or nil
	if groupToolsRosterChanged then groupToolsRosterChanged( "party", exists ) end

	-- Build the compacted slot -> member mapping and assign each occupied slot
	-- directly (no clear-all pass first), then release the trailing slots. This
	-- lets setRoleUnit's oldId==newId early-out no-op a member whose slot is
	-- unchanged so it keeps its PE subscription, instead of the old clear-all-
	-- then-reassign that re-subscribed every member every recompute.
	-- Skip self — per API docs members[1] is always the avatar. Compact others
	-- (members[2..N]) into our slots 1..5.
	local slot = 0
	if type( members ) == "table" then
		local first = settings.groupFrameShowSelf and 1 or 2
		for i = first, PARTY_SLOTS + 1 do
			local m = members[ i ]
			if m then
				slot = slot + 1
				if slot > PARTY_SLOTS then break end
				partyMembers[ slot ] = m
				setRoleUnit( "party" .. slot, m.id or nil )
			end
		end
	end
	for n = slot + 1, PARTY_SLOTS do
		partyMembers[ n ] = nil
		setRoleUnit( "party" .. n, nil )
	end
end
