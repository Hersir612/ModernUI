-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local Bars = E.Bars
local Config = E.Config
local Group = E.Group
local Roster = E.Roster
local UnitEvents = E.UnitEvents
local Units = E.Units
local Visibility = E.Visibility

--------------------------------------------------------------------------------
-- ModernUI :: Party
--------------------------------------------------------------------------------

-- Party buff strip params — placed to the right of each slot. Six 14×14
-- icons with 2px gaps fit within the 140px extension of the health bar.
-- Buffs split into two rows (positive top, negative bottom), like the
-- player/target frames. PARTY_BUFF_COUNT is PER ROW, with fixed indices
-- for both rows even before any icons are needed. Two 14px rows + 2px gap = 30px,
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

local slots = Group.NewGroupSlots( "party", Group.wtPartyBuffs, Group.wtPartyWatch, Group.wtPartyDispel, Auras.BUFF_MODE_SPLIT )

function Group.MemberStateText( state )
	if state == GROUP_MEMBER_STATE_OFFLINE then return L.STATE_OFFLINE
	elseif state == GROUP_MEMBER_STATE_FAR  then return L.STATE_FAR
	elseif state == GROUP_MEMBER_STATE_AFK  then return L.STATE_AFK
	elseif state == GROUP_MEMBER_STATE_MERC then return L.STATE_MERC
	end
	return nil
end

function Group.PartyClassCssName( className )
	if not Config.profile.classColorName or not className then return "ColorWhite" end
	return Units.CLASS_CSS[ className ] or "ColorWhite"
end

function Group.PartyClassColor( className )
	if not Config.profile.classColorHP or not className then return Config.profile.colors.hpGeneric end
	return Config.profile.classColors[ className ] or Config.profile.colors.hpGeneric
end

function Group.ResolveGroupMemberClass( m, liveId )
	if m.className and m.className ~= "" then return end
	local info = unit.GetClass( liveId )
	if info then m.className = info.className end
end



-- HP bar, dead state, range dim and absorb of a live slot — shared by the full
-- refresh and the health path. `unavail` is the member's OFFLINE/FAR state.
local function paintPartyHealth( n, m, id, unavail, cachedRange )
	local barW, fillW, textW = Group.wtPartyHPBar[ n ], Group.wtPartyHPFill[ n ], Group.wtPartyHPText[ n ]
	local info, dead, fill = slots:Health( n, m, id, unavail, cachedRange )
	local liveW = Bars.LiveBarW( barW, E.Constants.MINI_BAR_WIDTH )
	Bars.RefreshBar( barW, fillW, textW, info, fill, liveW )
	if dead then
		Bars.SetBarText( textW, L.STATE_DEAD )
		Bars.SetFillPercent( fillW, 100, liveW )
	end
	-- A dead unit has no absorb to show.
	Bars.RefreshAbsorb( Group.wtPartyHPAbsorb[ n ], fillW, not dead and info or nil, liveW )
end

-- EVENT_OBJECT_HEALTH_CHANGED path (UnitEvents.lua roleHealth): the HP part of a live
-- slot. Name, buffs, aspect, aura watch, dispel and portrait have their own
-- events; a health tick used to redo all of them. Anything but a live slot
-- for this very unit takes the full refresh.
function Group.RefreshPartySlotHealth( n )
	local id = UnitEvents.roleUnit[ Group.PARTY_ROLE_KEYS[ n ] ]
	local m = Roster.partyMembers[ n ]
	if not slots:Available( n, m, id ) then
		Group.RefreshPartySlot( n ); return
	end
	paintPartyHealth( n, m, id,
		m.state == GROUP_MEMBER_STATE_OFFLINE or m.state == GROUP_MEMBER_STATE_FAR, true )
end

function Group.RefreshPartySlot( n, now )
	local slotW = Group.wtPartySlot[ n ]
	if not slotW then return end

	if Visibility.uiHidden or not Config.profile.showParty or Config.profile.useStockParty then
		if Group.GroupToolsSetMember then Group.GroupToolsSetMember( "party", n, nil ) end
		slots:Clear( n )
		slots:Show( slotW, false ); return
	end

	local m = Roster.partyMembers[ n ]
	if not m then
		if Group.GroupToolsSetMember then Group.GroupToolsSetMember( "party", n, nil ) end
		slots:Clear( n )
		slots:Show( slotW, false ); return
	end

	local id = UnitEvents.roleUnit[ Group.PARTY_ROLE_KEYS[ n ] ]
	local live = id and object.IsExist( id )
	if live then Group.ResolveGroupMemberClass( m, id ) end
	if Group.GroupToolsSetMember then Group.GroupToolsSetMember( "party", n, live and id or nil, m ) end

	slots:Name( n, Group.wtPartyName[ n ], m )

	local fillW, textW = Group.wtPartyHPFill[ n ], Group.wtPartyHPText[ n ]
	local absorbW = Group.wtPartyHPAbsorb[ n ]
	local placeholder = Group.MemberStateText( m.state )
	-- Universe-style "ghosted" cue. unavail covers the explicit OFFLINE/FAR
	-- states and the implicit id-missing case (also unreachable). AFK and
	-- DEAD-in-range stay at full opacity — those get the text label only.
	local unavail = not live
		or m.state == GROUP_MEMBER_STATE_OFFLINE
		or m.state == GROUP_MEMBER_STATE_FAR
	local dimMul  = Bars.GroupSlotDimMul( unavail )
	if live then
		paintPartyHealth( n, m, id, unavail )
		slots:Paint( n, id, now )
	else
		local fill
		if m.state == GROUP_MEMBER_STATE_OFFLINE then fill = Config.profile.colors.offlineFill
		else                                          fill = Config.profile.colors.farFill end
		if dimMul < 1 then fill = Bars.DimColorAlpha( fill, dimMul ) end
		Bars.SetFillColor( fillW, fill )
		Bars.SetFillPercent( fillW, 100, Bars.LiveBarW( Group.wtPartyHPBar[ n ], E.Constants.MINI_BAR_WIDTH ) )
		Bars.SetBarText( textW, placeholder or "?" )
		if absorbW then Bars.HideAbsorb( absorbW ) end
		slots:Clear( n )
	end

	slots:Show( slotW, true )
	if live and E.Portraits.RefreshPartyPortrait then E.Portraits.RefreshPartyPortrait( n, id ) end
end

function Group.PartyHasAnyMember()
	for n = 1, Roster.PARTY_SLOTS do
		if Roster.partyMembers[ n ] then return true end
	end
	return false
end

-- A visible placeholder needs a full paint when its object becomes available.
function Group.RecoverPartySlots()
	if Config.profile.useStockParty or not Config.profile.showParty or not next( Roster.partyMembers ) or raid.IsExist() then return end
	if slots:NeedsRecovery( Roster.partyMembers, Group.wtPartySlot, GROUP_MEMBER_STATE_OFFLINE, GROUP_MEMBER_STATE_FAR ) then
		Group.RecomputePartyRoles()
		Group.RefreshParty()
	end
end

function Group.PartyRosterResolved()
	for n = 1, Roster.PARTY_SLOTS do
		local m = Roster.partyMembers[ n ]
		if m and m.state ~= GROUP_MEMBER_STATE_OFFLINE then
			local id = UnitEvents.roleUnit[ Group.PARTY_ROLE_KEYS[ n ] ]
			local pending = not id or (slots.shown[ Group.wtPartySlot[ n ] ] and slots.live[ n ] ~= id)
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
	for n = 1, Roster.PARTY_SLOTS do
		local s = Group.wtPartySlot[ n ]
		-- through the slot's shown-state memory, or refreshPartySlot would
		-- skip showing it again once the panel is back
		slots:Clear( n )
		if s then slots:Show( s, false ) end
	end
end

function Group.RefreshParty()
	if Group.GroupToolsPreview and Group.GroupToolsPreview( "party" ) then hideSlots(); return end
	if Config.profile and Config.profile.useStockParty then
		hideSlots()
		if Group.GroupToolsLayout then Group.GroupToolsLayout( "party", false ) end
		if Group.wtPartyGroup then Group.wtPartyGroup:Show(false) end
		return
	end
	if not Group.wtPartyGroup then return end
	local inRaid = raid.IsExist() and true or false
	local hide = Visibility.uiHidden or not Config.profile.showParty or not Group.PartyHasAnyMember() or inRaid
	local start, created
	if not hide then
		start, created = slots:Prepare( Roster.partyMembers, Group.wtPartySlot, Group.EnsurePartySlot )
	end
	if Group.GroupToolsLayout then Group.GroupToolsLayout( "party", not hide ) end
	if hide then
		Group.wtPartyGroup:Show(false)
		hideSlots()
		return
	end
	Group.wtPartyGroup:Show(true)
	local now = common.GetAbsTimeMs()
	for n = 1, Roster.PARTY_SLOTS do Group.RefreshPartySlot( n, now ) end
	if start then
		if Group.IsReadyCheckActive() then Group.RefreshReadyCheck() end
		E.Diagnostics.RecordGroupInit( "party", start, created )
	end
end

for n = 1, Roster.PARTY_SLOTS do
	slots:WatchAuras( n, Group.PARTY_ROLE_KEYS[ n ], Roster.partyMembers )
	Group.refreshPartyN[ n ] = function() Group.RefreshPartySlot( n ) end
	Group.refreshPartyHealthN[ n ] = function() Group.RefreshPartySlotHealth( n ) end
end

function Group.BindPartySlots()
	if not Group.wtPartyGroup then return end
	local template = Group.wtPartyGroup:GetChildChecked( "PartySlot", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end
	template:Show(false)

	slots.desc = desc
	if Group.GroupToolsBindPanel then Group.GroupToolsBindPanel( "party", Group.wtPartyGroup ) end
end

function Group.EnsurePartySlot( n )
	if Group.wtPartySlot[ n ] then return Group.wtPartySlot[ n ] end
	if not slots.desc then return end
	local clone = Group.wtPartyGroup:CreateChildByDesc( slots.desc )
	if not (clone and clone:IsValid()) then return end
	clone:SetName( "PartySlot" .. n )
	Group.wtPartySlot[ n ]   = clone
	Group.wtPartyName[ n ]   = clone:GetChildChecked( "PartyName",   false )
	local hpBar        = clone:GetChildChecked( "PartyHPBar",  false )
	Group.wtPartyHPBar[ n ]  = hpBar
	if hpBar then
		Group.wtPartyHPFill[ n ]   = hpBar:GetChildChecked( "Fill",    false )
		Group.wtPartyHPText[ n ]   = hpBar:GetChildChecked( "BarText", false )
		Group.wtPartyHPAbsorb[ n ] = hpBar:GetChildChecked( "Absorb",  false )
		-- Match the flat dark backdrop the other unit frames use
		-- (PlayerHPBar / TargetHPBar / RaidSlot). Init.lua sets this
		-- only on singleton bars; per-slot clones need the same
		-- treatment at bind time so PlayerHPBar and PartyHPBar share
		-- visual style.
		hpBar:SetBackgroundColor(Config.profile.colors.barBg)
	end
	clone:Show(false)
	-- Buff strip — bindBuffSlots reuses the BuffSlot template
	-- declared as a 4th child of PartySlot.xdb. Names follow
	-- Party<N>BuffSlot<M> so OnReactionMuiBuffHover can route
	-- the tooltip back to wtPartyBuffs[N][M]. baseX moves the
	-- whole strip right of the slot's HP bar; bindBuffSlots
	-- records it on the list so refreshBuffSlots reuses it
	-- (otherwise the per-tick refresh would re-pack at X=0).
	Group.wtPartyBuffs[ n ] = {}
	if Auras.BindBuffSlots then
		-- splitRows=true → 2 rows of PARTY_BUFF_COUNT (positive top,
		-- negative bottom), driven by BUFF_MODE_SPLIT in the refresh.
		Auras.BindBuffSlots( clone, "Party" .. n .. "BuffSlot", Group.wtPartyBuffs[ n ],
			PARTY_BUFF_COUNT, true, PARTY_BUFF_BASE_Y,
			PARTY_BUFF_SZ, PARTY_BUFF_GAP, PARTY_BUFF_BASE_X, true )
	end
	Group.BindGroupAspectSlot( clone, "Party", n,
		PARTY_ASPECT_SZ, PARTY_ASPECT_X, PARTY_ASPECT_Y, Group.wtPartyBuffs )
	-- Ready-check swatch — anchored just to the left of the aspect
	-- corner (PARTY_ASPECT_X) so it occupies the same top-right
	-- band, lit only during an active group/raid ready check.
	if Group.BindReadyCheckSlot then
		Group.wtPartyCheck[ n ] = Group.BindReadyCheckSlot(
			clone, "PartyCheck" .. n,
			PARTY_ASPECT_X - 16 - 2, PARTY_ASPECT_Y )
	end
	if Group.BindAuraWatchSlot then
		Group.wtPartyWatch[ n ] = Group.BindAuraWatchSlot( clone, "PartyWatch" .. n, 2, 2 )
	end
	if Group.BindDispelSlot then
		Group.wtPartyDispel[ n ] = Group.BindDispelSlot( clone )
	end
	if Group.GroupToolsBindSlot then
		Group.GroupToolsBindSlot( "party", n, clone, Group.wtPartyBuffs[ n ], Group.wtPartyCheck[ n ] )
	end
	if E.Portraits.BindPartyPortrait then
		E.Portraits.BindPartyPortrait( n )
		E.Portraits.ApplyPartyPortraitLayout( n )
	end
	slots:ApplyFonts( n )
	return clone
end

-- /mui partydiag — dump leader cache + per-slot member uniqueId/name so
-- we can see why the leader marker isn't appearing.
function Group.DiagParty()
	E.Formatting.Log( string.format( "[party] showLeaderMarker=%s",
		tostring( Config.profile and Config.profile.showLeaderMarker ) ) )
	for n = 1, Roster.PARTY_SLOTS do
		local m = Roster.partyMembers[ n ]
		if m then
			local nameStr = (m.name and userMods.FromWString( m.name )) or "?"
			local hasUid  = m.uniqueId ~= nil
			local isLead  = Units.IsMemberLeader and Units.IsMemberLeader( m )
			E.Formatting.Log( string.format( "[party] slot=%d name=%s hasUid=%s isLeader=%s",
				n, tostring( nameStr ), tostring( hasUid ), tostring( isLead ) ) )
		end
	end
end

function Group.RecomputePartyRoles()
	-- Snapshot group.GetMembers() (self at index 1, others 2..6).
	local exists = group.IsExist()
	local members = exists and group.GetMembers() or nil
	if Group.GroupToolsRosterChanged then Group.GroupToolsRosterChanged( "party", exists ) end

	-- Build the compacted slot -> member mapping and assign each occupied slot
	-- directly (no clear-all pass first), then release the trailing slots. This
	-- lets setRoleUnit's oldId==newId early-out no-op a member whose slot is
	-- unchanged so it keeps its PE subscription, instead of the old clear-all-
	-- then-reassign that re-subscribed every member every recompute.
	-- Skip self — per API docs members[1] is always the avatar. Compact others
	-- (members[2..N]) into our slots 1..5.
	local slot = 0
	if type( members ) == "table" then
		local first = Config.profile.groupFrameShowSelf and 1 or 2
		for i = first, Roster.PARTY_SLOTS + 1 do
			local m = members[ i ]
			if m then
				slot = slot + 1
				if slot > Roster.PARTY_SLOTS then break end
				Roster.partyMembers[ slot ] = m
				UnitEvents.SetRoleUnit( "party" .. slot, m.id or nil )
			end
		end
	end
	for n = slot + 1, Roster.PARTY_SLOTS do
		Roster.partyMembers[ n ] = nil
		UnitEvents.SetRoleUnit( "party" .. n, nil )
	end
end
