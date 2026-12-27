local ok, BASE, inject = ...

-- Group tool integration runs over a separate roster and widget tree.
do
	local function widget( name )
		local node = { name = name, rect = {}, children = {}, shown = false }
		function node:GetName() return self.name end
		function node:SetName( value ) self.name = value end
		function node:GetParent() return self.parent end
		function node:GetChildChecked( key ) return self.children[ key ] end
		node.GetChildUnchecked = node.GetChildChecked
		function node:CreateChildByDesc( desc )
			local child = widget( desc )
			child.parent = self
			self.children[ #self.children + 1 ] = child
			return child
		end
		function node:AddChild( child )
			for i, w in ipairs( child.parent.children ) do
				if w == child then table.remove( child.parent.children, i ); break end
			end
			child.parent = self
			self.children[ #self.children + 1 ] = child
		end
		function node:GetWidgetDesc() return self.name end
		function node:IsValid() return true end
		function node:Show( value ) self.shown = value end
		function node:Enable( value ) self.enabled = value end
		function node:SetVal( _, value ) self.value = value end
		function node:SetClassVal( _, value ) self.css = value end
		function node:SetBackgroundColor( color ) self.background = color end
		function node:GetPlacementPlain() return self.rect end
		function node:SetPlacementPlain( rect ) self.rect = rect end
		function node:PlayRotationEffect( _, angle ) self.angle = angle end
		function node:DNDRegisterGeneric() self.dnd = self.number; return self.dnd end
		function node:DNDUnregister() self.dnd = nil end
		function node:DNDCancelDrag() self.dragging = false end
		function node:DNDConfirmPickAttempt() self.dragging = true end
		function node:DNDConfirmDropAttempt() self.dragging = false end
		return node
	end

	local members = {
		{ { id = 101, uniqueId = 11, className = "MAGE" }, { id = 102, uniqueId = 12 } },
		{ { id = 103, uniqueId = 13 } },
	}
	local e = setmetatable( {
		settings = E.Formatting.DeepCopy( E.Config.schema.defaults ), raidMembers = {}, partyMembers = {},
		wtRaidHPAbsorb = {}, wtRaidDispel = {}, wtPartyDispel = {},
		wtRaidSlot = {}, roleUnit = { player = 100, raid1 = 101, raid2 = 102, raid7 = 103, party1 = 101 },
		KBF_SHIFT = 1, KBF_ALT = 2, KBF_CTRL = 4, DND_INVALID_ID = -1,
		CLASS_CSS = { MAGE = "ColorBlue" }, uiHidden = false,
	}, { __index = _G } )
	inject(e, E)
	local inRaid, leader, helper, inPvp, target = true, true, false, false, nil
	local ready, readyRefresh, saves, sweeps = 0, 0, 0, {}
	local lastMove, lastCast, lastItem, lastNotice, menu
	e.raid = {
		IsExist = function() return inRaid end,
		GetMembers = function() return members end,
		GetMaxGroupCount = function() return 4 end,
		IsLeader = function() return leader end,
		StartReadyCheck = function() ready = ready + 1 end,
		SwapMembers = function( from, to ) lastMove = { "swap", from, to } end,
		MoveMemberToGroup = function( from, dest ) lastMove = { "move", from, dest } end,
		IsolateMember = function( from ) lastMove = { "isolate", from } end,
	}
	e.group = {
		IsExist = function() return not inRaid end,
		IsLeader = function() return leader end,
		StartReadyCheck = function() ready = ready + 1 end,
	}
	local checking = false
	e.raid.GetReadyCheckInfo = function() return { isInProgress = checking } end
	e.group.GetReadyCheckInfo = e.raid.GetReadyCheckInfo
	e.group.GetLeader = function() return leader and 10 or 11 end
	e.isReadyCheckActive = function() return checking end
	e.common = { GetAbsTimeMs = function() return 100 end }
	e.RAID_MEMBER_RIGHT_LEADER_HELPER = 17
	e.raid.GetLeader = e.group.GetLeader
	e.raid.GetMemberRights = function( uid ) return { [17] = uid == 10 and helper } end
	for _, name in ipairs( { "FREE_FOR_ALL", "MASTER", "GROUP" } ) do e[ "LOOT_SCHEME_TYPE_" .. name ] = name end
	for _, name in ipairs( { "JUNK", "GOODS", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY", "RELIC", "DRAGON" } ) do
		e[ "ITEM_QUALITY_" .. name ] = name
	end
	e.isUnitLeader = function() return leader end
	e.isLocalRaidHelper = function() return helper end
	e.object = {
		IsExist = function() return true end,
		GetDistance = function( id ) sweeps[ id ] = (sweeps[ id ] or 0) + 1; return 10 end,
		GetPos = function() return { posX = 1, posY = 0 } end,
		IsDead = function() return true end,
	}
	e.avatar = {
		IsExist = function() return true end,
		GetUniqueId = function() return 10 end,
		GetTarget = function() return target end,
		SelectTarget = function( id ) target = id end,
		GetPos = function() return { posX = 0, posY = 0 } end,
		GetDir = function() return 0 end,
		GetSpellBook = function() return { "spell1" } end,
		RunSpell = function( spell ) lastCast = spell end,
		CheckCanUseItem = function() return true end,
		UseItem = function( id ) lastItem = id end,
	}
	e.matchMaking = { GetCurrentBattleInfo = function() return { isPvE = not inPvp } end }
	e.spellLib = {
		GetDescription = function() return { name = userMods.ToWString( "Test spell" ) } end,
		CanRunAvatar = function() return true end,
	}
	e.itemLib = { IsItem = function() return true end, GetName = function() return userMods.ToWString( "Bandage" ) end }
	e.containerLib = { GetItems = function() return { [0] = 900 } end }
	e.unit = { CanSelectTarget = function() return true end, GetTarget = function() return 901 end }
	e.L = Locales.eng
	e.chatSay = function( _, message ) lastNotice = message end
	e.refreshReadyCheck = function() readyRefresh = readyRefresh + 1 end
	e.saveSettings = function() saves = saves + 1 end
	e.invalidateBarW = function() end
	e.auraBuffNameKey = function( info ) return info.name:lower() end
	for _, file in ipairs( { "Shared/Roster.lua", "Modules/Group/Layout.lua", "Modules/Group/Toolbar.lua", "Modules/Group/Indicators.lua", "Modules/Group/Preview.lua", "Modules/Group/Range.lua", "Modules/Group/Auras.lua", "Modules/Group/GroupClicks.lua", "Modules/Group/RaidMove.lua", "Config/Import.lua", "Modules/UnitMenu/UnitMenu.lua" } ) do
		setfenv( assert( loadfile( BASE .. file ) ), e )()
	end
	local bindPlan = assert( e.muiUniversePreview( [=[{$version=%3.45,$bindFormSettings={$actionLeftSwitchRaidShift=%5,$actionLeftRaidShiftBind=?Test spell,$actionRightSwitchRaidCtrl=%5,$actionRightRaidCtrlBind=$Bandage,$actionRightSwitchRaidSimple=%5,$actionRightRaidSimpleBind=$Unknown,$actionLeftSwitchRaidAlt=%2,$actionLeftRaidAltBind=$Bandage}}]=] ) )
	ok( bindPlan.clicks.groupClickLeftShift == "spell" and bindPlan.clicks.groupClickRightCtrl == "item"
		and not bindPlan.clicks.groupClickRight and not bindPlan.clicks.groupClickLeftAlt and #bindPlan.manual == 2
		and not target and not lastCast and not lastItem, "Universe bindings resolve without executing, skip unknown or compound actions" )
	local function panel( kind, slots )
		local root = widget( kind )
		root.children.GroupToolButton = widget( "GroupToolButton" )
		e.groupToolsBindPanel( kind, root )
		local frames = {}
		for n = 1, slots do
			local slot = widget( kind .. n )
			slot.number = n
			slot.children.GroupFrameDetail = widget( "GroupFrameDetail" )
			slot.children.GroupFrameAccent = widget( "GroupFrameAccent" )
			slot.children.MinimapAvatarArrow = widget( "MinimapAvatarArrow" )
			e.groupToolsBindSlot( kind, n, slot, {}, nil )
			frames[ n ] = slot
		end
		return frames, root
	end
	local raidRoot
	e.wtRaidSlot, raidRoot = panel( "raid", 24 )
	local partySlots, partyRoot = panel( "party", 6 )
	local function tool( root, key )
		for _, child in ipairs( root.children ) do
			if child.name == "GroupTool" .. root.name .. key then return child.shown end
		end
	end
	e.settings.groupFrameDetails = true
	e.raidMembers[1], e.raidMembers[2], e.raidMembers[7] = members[1][1], members[1][2], members[2][1]
	e.partyMembers[1] = members[1][1]
	e.refreshRaid = function()
		e.raidMoveSync()
		e.groupToolsLayout( "raid", inRaid and not e.settings.useStockRaid )
		for n, member in pairs( e.raidMembers ) do
			e.groupToolsSetMember( "raid", n, e.groupToolsRaidSlotVisible( n ) and member.id or nil, member )
		end
	end
	e.refreshParty = function()
		e.groupToolsLayout( "party", not inRaid and not e.settings.useStockParty )
		e.groupToolsSetMember( "party", 1, 101, e.partyMembers[1] )
	end
	e.applyAllRefresh = function() e.refreshParty(); e.refreshRaid() end
	local function press( sender ) e.OnReactionMuiGroupTool( { sender = "GroupTool" .. sender, active = true } ) end
	local function openMenu( frame ) menu = frame end
	e.groupToolsRosterChanged( "raid", true )
	e.applyAllRefresh()

	local function part( slot, name )
		for _, child in ipairs( slot.children ) do
			if child.name == name then return child end
		end
	end
	do
		local a, b = e.wtRaidSlot[1], e.wtRaidSlot[2]
		e.settings.groupFrameDetails = false
		e.roleUnit.target = 101
		e.groupToolsTargetChanged()
		for i = 1, 4 do
			ok( part( a, "GroupTarget" .. i ).shown, "target ring independent of detail text" )
		end
		e.OnReactionMuiGroupDetailHover( { widget = a, active = true } )
		ok( part( a, "GroupHover" ).shown and part( a, "GroupTarget1" ).shown, "hover and target coexist" )
		e.OnReactionMuiGroupDetailHover( { widget = b, active = true } )
		e.OnReactionMuiGroupDetailHover( { widget = a, active = false } )
		ok( not part( a, "GroupHover" ).shown and part( b, "GroupHover" ).shown, "late leave preserves new hover" )
		e.roleUnit.target = 102
		e.groupToolsTargetChanged()
		ok( not part( a, "GroupTarget1" ) and part( b, "GroupTarget1" ).shown, "selection follows target" )
		e.groupToolsSetMember( "raid", 2, nil )
		ok( not part( b, "GroupTarget1" ).shown and not part( b, "GroupHover" ).shown, "hidden member clears highlights" )
		e.roleUnit.target, e.settings.groupFrameDetails = nil, true
		e.refreshRaid()
	end
	ok( e.wtRaidSlot[7].rect.posX > e.wtRaidSlot[1].rect.posX, "group tools: raid layout keeps subgroup columns" )
	press( "raidReady" )
	ok( tool( raidRoot, "1" ) and not tool( raidRoot, "3" ) and tool( raidRoot, "Size" ) == nil
		and not tool( raidRoot, "Ready" ) and ready == 0, "group tools: idle raid has only occupied subgroup buttons" )
	e.OnReactionMuiGroupHover( { widget = raidRoot, active = true } )
	ok( tool( raidRoot, "Ready" ) and tool( raidRoot, "Consumables" ), "group tools: leader actions appear on hover" )
	e.OnReactionMuiGroupHover( { widget = raidRoot, active = false } )
	e.groupToolsTick( 449 )
	ok( tool( raidRoot, "Ready" ), "group tools: hover survives a brief gap" )
	e.groupToolsTick( 450 )
	ok( not tool( raidRoot, "Ready" ), "group tools: delayed hide" )
	sweeps = {}
	e.OnReactionMuiGroupHover( { widget = raidRoot, active = true } )
	checking = true
	e.groupToolsRefreshToolbar()
	press( "raidReady" )
	ok( not tool( raidRoot, "Ready" ) and ready == 0, "group tools: active ready check hides the action" )
	checking = false
	e.groupToolsRefreshToolbar()
	press( "raid1" )
	ok( not e.groupToolsRaidSlotVisible( 1 ) and e.wtRaidSlot[7].rect.posX == 0 and readyRefresh == 1,
		"group tools: hiding a subgroup compacts the visible subgroup and refreshes the ready indicators" )
	e.groupToolsTick( 1000 )
	ok( not sweeps[101] and not sweeps[102] and sweeps[103] == 1, "group tools: only visible members are sampled" )
	press( "raid1" )
	e.groupToolsTick( 1200 )
	ok( sweeps[101] == 1 and sweeps[102] == 1, "group tools: restored members resume sampling" )

	do
		local slot = e.wtRaidSlot[1]
		local label, arrow = slot.children[1], slot.children.MinimapAvatarArrow
		local fullHealth = { valuePercents = 100 }
		e.settings.groupFrameHP = true
		e.groupToolsHealth( "raid", 1, fullHealth, false )
		e.groupToolsTick( 1400 )
		local first = label.value
		e.groupToolsTick( 1600 )
		ok( first and label.value == first, "raid detail: stable labels stay in place" )
		fullHealth.valuePercents = 47
		e.groupToolsHealth( "raid", 1, fullHealth, false )
		e.groupToolsTick( 1800 )
		ok( label.value ~= first, "raid detail: changes inside a reused health table repaint the label" )
		e.settings.groupFrameArrow = false
		e.groupToolsTick( 2000 )
		ok( not arrow.shown, "raid detail: disabling the arrow hides it" )
		e.settings.groupFrameArrow = true
		e.groupToolsTick( 2200 )
		ok( arrow.shown, "raid detail: re-enable a stationary arrow at the same bearing" )
	end

	leader, helper = false, true
	press( "raidReady" )
	helper = false
	e.OnReactionMuiPartyMenuReadyCheck( { active = true } )
	press( "raidReady" )
	e.groupToolsRefreshToolbar()
	ok( not tool( raidRoot, "Ready" ) and ready == 1, "group tools: assistant can start a raid ready check and a member cannot" )

	local food = { id = 1, name = "Other Food", isPositive = true, groups = { Food = true } }
	local known = { id = 2, name = "Elixir of Proficiency", isPositive = true }
	local magic = { id = 3, name = "Silence", isPositive = false, groups = { magics = true } }
	local custom = { id = 4, name = "Custom", isPositive = true }
	local other = { id = 5, name = "Other", isPositive = true }
	local infos = { magic, other, custom, food, known }
	e.settings.groupCustomizeAuras = true
	e.settings.groupAuraList = { "Custom" }
	e.groupToolsAuraSettingsChanged()
	local filtered = e.groupToolsAuras( "raid", 1, infos )
	ok( #filtered == 2 and filtered[1] == custom and filtered[2] == magic,
		"group tools: configured auras are ordered ahead of dispellable debuffs" )
	press( "raidConsumables" )
	filtered = e.groupToolsAuras( "raid", 1, infos )
	ok( #filtered == 4 and filtered[1] == food and filtered[2] == known and filtered[3] == custom,
		"group tools: consumables toggle adds food and named effects ahead of other auras" )

	press( "raid2" )
	press( "raid1" )
	ok( not e.groupToolsRaidSlotVisible( 1 ) and not e.groupToolsRaidSlotVisible( 7 ) and tool( raidRoot, "2" ),
		"group tools: even a fully collapsed raid can be restored" )
	press( "raid2" )
	press( "raid1" )
	leader = true
	e.raidMoveStart( 13 )
	ok( not e.raidMoveShowingSlot( 8 ) and not e.raidMoveShowingSlot( 13 ) and e.raidMoveShowingSlot( 3 )
		and tool( raidRoot, "Cancel" ) and not tool( raidRoot, "1" ) and not tool( raidRoot, "Ready" ),
		"group tools: moving a sole member hides source and isolate destinations and keeps cancel" )
	press( "raidCancel" )
	ok( not e.raidMoveActive() and tool( raidRoot, "1" ), "group tools: cancel restores toolbar" )
	e.raidMoveStart( 11 )
	e.OnGroupRaidDndPick( { srcId = 1 } )
	e.OnGroupRaidDndDrop( { srcId = 1, targetId = 7 } )
	ok( lastMove and lastMove[1] == "swap" and lastMove[2] == 11 and lastMove[3] == 13
		and not e.raidMoveActive() and not e.wtRaidSlot[1].dnd, "group tools: drag swaps members and releases the drag registrations" )
	e.raidMoveStart( 11 )
	e.raidMoveDestination( 8 )
	ok( lastMove and lastMove[1] == "move" and lastMove[3] == 1, "group tools: move uses a zero-based existing group index" )
	e.raidMoveStart( 11 )
	e.raidMoveDestination( 13 )
	ok( lastMove and lastMove[1] == "isolate", "group tools: drop in a new subgroup isolates the member" )
	lastMove = nil
	e.raidMoveStart( 11 )
	e.raidMoveDestination( 2 )
	ok( not lastMove, "group tools: the client only exchanges members of different subgroups" )
	lastMove = nil
	e.raidMoveStart( 11 )
	members[2][1] = { id = 104, uniqueId = 14 }
	e.raidMoveDestination( 7 )
	ok( not lastMove, "group tools: a pending roster change cannot redirect a drop to someone else" )
	members[2][1] = e.raidMembers[7]
	e.raidMoveStart( 11 )
	leader = false
	e.raidMoveDestination( 7 )
	ok( not lastMove and not e.raidMoveActive(), "group tools: a drop rechecks raid permissions" )

	e.settings.groupClickLeftShift = "spell"
	e.settings.groupClickLeftShiftName = "Test spell"
	e.groupFrameClick( "raid1", false, { kbFlags = 1 }, openMenu )
	ok( target == 101 and lastCast == "spell1", "group tools: modified click casts on the selected member" )
	inPvp, lastCast = true, nil
	e.groupFrameClick( "raid2", false, { kbFlags = 1 }, openMenu )
	ok( not lastCast and target == 101 and lastNotice == e.L.GROUP_BIND_PVP,
		"group tools: PvP click cannot cast or retarget" )

	inRaid, inPvp, leader = false, false, true
	e.groupToolsRosterChanged( "raid", false )
	e.groupToolsRosterChanged( "party", true )
	e.applyAllRefresh()
	e.OnReactionMuiGroupHover( { widget = partyRoot, active = true } )
	press( "partyReady" )
	e.groupFrameClick( "party1", true, {}, openMenu )
	ok( ready == 2 and menu == "party1" and partySlots[1].rect.sizeX == e.settings.groupPartyWidth + 140,
		"group tools: party inherits the chosen dimensions, ready action, and normal menu" )
	e.settings.groupClickRightAlt = "item"
	e.settings.groupClickRightAltName = "Bandage"
	e.groupFrameClick( "party1", true, { kbFlags = 2 }, openMenu )
	ok( lastItem == 900, "group tools: party item bind resolves an inventory slot indexed from zero" )
	e.settings.groupClickLeftCtrl = "target"
	e.groupFrameClick( "party1", false, { kbFlags = 4 }, openMenu )
	ok( target == 901, "group tools: a bind can select the selected member's current target" )
	leader = false
	e.groupToolsRefreshToolbar()
	ok( not tool( partyRoot, "Ready" ) and tool( partyRoot, "Size" ) == nil and saves == 0,
		"group tools: party member has no ready or size button" )
	e.settings.groupPartyWidth, e.settings.groupPartyHeight = 245, 60
	e.refreshParty()
	ok( partySlots[1].rect.sizeX == 385 and partySlots[1].rect.sizeY == 75
		and partySlots[1].background == nil, "group tools: a custom party size leaves its widget styling alone" )
	e.roleUnit.target = 101
	e.groupToolsTargetChanged()
	e.OnReactionMuiGroupDetailHover( { widget = partySlots[1], active = true } )
	local edge = part( partySlots[1], "GroupTarget1" )
	ok( edge.shown and edge.rect.sizeX == e.settings.groupPartyWidth and part( partySlots[1], "GroupHover" ).shown,
		"party highlights cover the resized frame without the separate aura strip" )
	e.settings.groupFrameTarget = false
	e.refreshParty()
	ok( not edge.shown and part( partySlots[1], "GroupHover" ).shown, "the target option leaves hover independent" )
	e.settings.useStockParty = true
	e.refreshParty()
	target = nil
	e.groupFrameClick( "party1", false, {}, openMenu )
	press( "partyReady" )
	ok( not target and ready == 2, "group tools: stock party selection takes priority over toolbar and slot actions" )

	-- Drive the same mouse reaction as the client, including the inactive edge.
	local combat, dead, friendly, player, casterDead = false, true, true, true, false
	local selectable, selectWorks, valid, hasManager = true, true, true, true
	local buffs, reads, casts = {}, 0, 0
	local distance, globalCooldown, runnable = 30, 0, true
	local cooldown, state, values = { remainingMs = 0 }, { enabled = true }, { minRange = 2, range = 30 }
	local book = { "other", "gift", "spell1" }
	local names = { gift = "<b>Gift of Tensess</b>", other = "Life Transfusion", spell1 = "Test spell" }
	e.avatar.GetId = function() return 100 end
	e.avatar.GetSpellBook = function() return book end
	e.avatar.GetGlobalCooldown = function() return { remaining = globalCooldown } end
	e.avatar.SelectTarget = function( id ) if selectWorks then target = id end end
	e.avatar.RunSpell = function( spell ) casts, lastCast = casts+1, spell end
	e.unit.CanSelectTarget = function() return selectable end
	e.object.IsExist = function( id ) return id == 100 or valid end
	e.object.IsDead = function( id ) if id == 100 then return casterDead end; return dead end
	e.object.IsPlayer = function() return player end
	e.object.IsFriend = function() return friendly end
	e.object.IsInCombat = function( id ) assert( id == 100 ); return combat end
	e.object.HasBuffManager = function( id ) assert( id == 100 ); return hasManager end
	e.object.GetBuffsInfo = function( id, resource, ignoreInvisible )
		assert( id == 100 and resource and not ignoreInvisible and hasManager )
		reads = reads+1
		return buffs
	end
	e.object.GetDistance = function( id ) assert( id == 101 ); return distance end
	e.spellLib.GetDescription = function( spell ) return { name = userMods.ToWString( names[spell] ) } end
	e.spellLib.CanRunAvatar = function() return runnable end
	e.spellLib.GetCooldown = function( spell ) assert( spell == "gift" ); return cooldown end
	e.spellLib.GetState = function( spell ) assert( spell == "gift" ); return state end
	e.spellLib.GetCurrentValues = function( spell ) assert( spell == "gift" ); return values end
	e.settings.groupClickLeft, e.settings.groupClickLeftName = "item", "Bandage"
	e.settings.groupSmartResOutOfCombat = true
	local function click( flags, initial )
		target, casts, lastCast, lastItem, menu = initial, 0, nil, nil, nil
		local params = { sender = inRaid and "RaidSlot1" or "PartySlot1", active = true, kbFlags = flags }
		e.E.UnitMenu.OnReactionMuiUnitLmb( params )
		params.active = false
		e.E.UnitMenu.OnReactionMuiUnitLmb( params )
	end
	local function launched( label )
		click()
		ok( target == 101 and casts == 1 and lastCast == "gift" and not lastItem, "smart res: " .. label )
	end
	local function selected( label )
		click()
		ok( target == 101 and casts == 0 and not lastItem and not menu, "smart res: select only, " .. label )
	end
	click()
	ok( not target and casts == 0, "smart res: stock party owns clicks" )
	e.settings.useStockParty = false
	launched( "ordinary click overrides the item binding at maximum range" )
	distance = 2
	launched( "minimum range is inclusive" )
	ok( reads == 0, "smart res: no debt checks outside combat" )
	click( e.KBF_SHIFT )
	ok( lastCast == "spell1" and casts == 1, "smart res: modifier still uses its binding" )
	e.groupFrameClick( "party1", true, {}, openMenu )
	ok( menu == "party1" and casts == 1, "smart res: right click still opens the menu" )
	for _, field in ipairs( { "alive", "hostile", "non-player" } ) do
		dead, friendly, player = field ~= "alive", field ~= "hostile", field ~= "non-player"
		click()
		ok( lastItem == 900 and casts == 0, "smart res: original binding for " .. field )
	end
	dead, friendly, player = true, true, true
	combat = true
	click()
	ok( lastItem == 900 and casts == 0, "smart res: out-of-combat setting does not enable combat casts" )
	e.settings.groupSmartResCombat, e.settings.groupSmartResOutOfCombat = true, false
	combat = false
	click()
	ok( lastItem == 900 and casts == 0, "smart res: combat setting does not enable out-of-combat casts" )
	combat = true
	launched( "no debt" )
	buffs[7] = { name = userMods.ToWString( "Other" ), stackCount = 3 }
	buffs[9] = { name = userMods.ToWString( "Mortal Debt" ), stackCount = 1 }
	launched( "one debt stack" )
	buffs[9].stackCount = 2
	selected( "two debt stacks" )
	e.L, names.gift = Locales.rus, "<b>Дар Тенсеса</b>"
	buffs[9].name = userMods.ToWString( "Долг перед смертью" )
	selected( "two debt stacks in Russian" )
	buffs[9].stackCount = 1
	launched( "localized Russian spell on the last charge" )
	e.L, names.gift = Locales.eng, "<b>Gift of Tensess</b>"
	buffs[9].name = userMods.ToWString( "Mortal Debt" )
	buffs[9].stackCount = nil
	selected( "missing debt stack count" )
	buffs, hasManager = {}, false
	selected( "missing buff manager" )
	hasManager, inPvp = true, true
	selected( "PvP" )
	inPvp, casterDead = false, true
	selected( "dead caster" )
	casterDead, runnable = false, false
	selected( "unavailable ability" )
	runnable, book = true, { "other" }
	selected( "no fallback to another resurrection" )
	book, state.enabled = { "gift" }, false
	selected( "disabled ability" )
	state.enabled, cooldown.remainingMs = true, 1
	selected( "ability cooldown" )
	cooldown.remainingMs, globalCooldown = 0, 1
	selected( "global cooldown" )
	cooldown.ignoreGlobalCooldown = true
	launched( "spell ignores global cooldown" )
	globalCooldown, distance = 0, 31
	selected( "too far" )
	distance = 1
	selected( "too close" )
	distance = nil
	selected( "unknown distance" )
	distance, values = 10, nil
	selected( "unknown spell range" )
	values = { minRange = 0, range = 30 }
	local getValues = e.spellLib.GetCurrentValues
	e.spellLib.GetCurrentValues = function() e.roleUnit.party1 = 102; return values end
	selected( "roster slot changed while selecting" )
	e.roleUnit.party1 = 101
	e.spellLib.GetCurrentValues = function() target = 102; return values end
	click()
	ok( target == 102 and casts == 0 and not lastItem, "smart res: lost target before cast" )
	e.spellLib.GetCurrentValues = getValues
	selectWorks = false
	click( nil, 102 )
	ok( target == 102 and casts == 0 and not lastItem, "smart res: failed target change" )
	selectWorks, selectable = true, false
	click( nil, 101 )
	ok( casts == 0 and not lastItem, "smart res: previously selected ally is now unavailable" )
	selectable, valid = true, false
	click()
	ok( not target and casts == 0 and not lastItem, "smart res: invalid member" )
	valid, inRaid, leader = true, true, true
	e.settings.groupClickLeft = "disabled"
	launched( "raid click takes priority over disabled binding" )
	e.raidMoveStart( 13 )
	click()
	ok( not target and casts == 0 and lastMove and lastMove[1] == "swap", "smart res: raid move takes priority" )
end
