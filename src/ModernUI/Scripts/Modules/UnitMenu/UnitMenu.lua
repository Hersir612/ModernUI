-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Formatting = E.Formatting
local Group = E.Group
local Roster = E.Roster
local TestMode = E.TestMode
local UnitMenu = E.UnitMenu
local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: UnitMenu
--------------------------------------------------------------------------------

local PARTY_MENU_W       = 220
local PARTY_MENU_TOP     = 4
local PARTY_MENU_TITLE_H = 24
local PARTY_MENU_TITLE_GAP = 4
local PARTY_MENU_BTN_H   = 22
local PARTY_MENU_BTN_GAP = 0
local PARTY_MENU_CLOSE_GAP = 4
local PARTY_MENU_BOTTOM  = 8

-- Order mirrors the stock unit context menu (see the reference screenshots).
-- The FOREIGN-unit menu (target/member) is the interaction block (Whisper..
-- Follow) + leader actions (ReadyCheck/Leader/rights/move) + map/kick. The SELF
-- menu (the leader's own frame) is ReadyCheck + loot scheme/quality + form/
-- disband raid + move + leave. Every item hides itself via `vis`, so each
-- context collapses to its stock subset from this single ordered list.
local PARTY_MENU_REGULAR = {
	"ReturnAdventure", "LeaveAdventure",
	"Whisper", "Travel", "Friend", "Ignore", "Trade", "Inspect", "Follow",
	"Invite",
	"ReadyCheck", "Leader", "RaidAssistant", "LootMaster", "MoveToGroup",
	"MakeAllHelpers", "LootScheme", "LootQuality", "FormRaid", "FormSmallRaid",
	"ShowMap", "Kick", "DisbandRaid", "Leave",
	"FrameConfig",
}

-- Cursor anchor of the currently-open menu, so a submenu (loot scheme/quality)
-- can re-run the on-screen clamp against its new height instead of overflowing.
local unitMenuAnchorX, unitMenuAnchorY = 0, 0

-- Returns "leave" when the avatar can step out of a matchmaking instance
-- (still keeping their raid/group seat), "return" when they're outside
-- but the seat is still held and re-entry is allowed, or nil when neither
-- transition is currently permitted. matchMaking.Can* gates are the same
-- predicates the stock raid context menu shows the entry under, so the
-- click handler can call the matching action without re-checking.
local function adventureState()
	if not matchMaking then return nil end
	if matchMaking.CanAwayBattleEvent() then return "leave"  end
	if matchMaking.CanReturnToBattle() then return "return" end
	return nil
end

-- Loot-scheme submenu choices
local LOOT_SCHEME_CHOICES = { "FFA", "Group", "Master" }
-- Loot-quality submenu choices (in increasing quality order)
local LOOT_QUAL_CHOICES   = { "Junk", "Goods", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Relic" }

local LOOT_SCHEME_LABEL = {
	[LOOT_SCHEME_TYPE_FREE_FOR_ALL] = L.LOOT_FREE_FOR_ALL,
	[LOOT_SCHEME_TYPE_MASTER]       = L.LOOT_MASTER,
	[LOOT_SCHEME_TYPE_GROUP]        = L.LOOT_GROUP,
}
local ITEM_QUALITY_LABEL = {
	[ITEM_QUALITY_JUNK]      = L.QUAL_JUNK,
	[ITEM_QUALITY_GOODS]     = L.QUAL_GOODS,
	[ITEM_QUALITY_COMMON]    = L.QUAL_COMMON,
	[ITEM_QUALITY_UNCOMMON]  = L.QUAL_UNCOMMON,
	[ITEM_QUALITY_RARE]      = L.QUAL_RARE,
	[ITEM_QUALITY_EPIC]      = L.QUAL_EPIC,
	[ITEM_QUALITY_LEGENDARY] = L.QUAL_LEGENDARY,
	[ITEM_QUALITY_RELIC]     = L.QUAL_RELIC,
	[ITEM_QUALITY_DRAGON]    = L.QUAL_DRAGON,
}
local partyMenuEscHandle = nil

function UnitMenu.HidePartyMenu()
	if UnitMenu.wtPartyMenu then UnitMenu.wtPartyMenu:Show(false) end
	UnitMenu.unitMenuActiveFrame = nil
	if Widgets.EscPop and partyMenuEscHandle then Widgets.EscPop( partyMenuEscHandle ); partyMenuEscHandle = nil end
end

-- Close the menu when the player clicks the 3D world (object or empty terrain).
-- EVENT_PICK_OBJECT is a passive notification — the world click still selects /
-- moves, so this dismisses without eating the click, exactly like the stock
-- ContextPopup. Clicks on other unit frames are handled by their own
-- mui_unit_lmb / mui_unit_rmb reactions; clicks on the menu's own buttons run
-- the action (which closes it). No full-screen catcher = nothing consumed.
function UnitMenu.OnMuiPickObjectCloseMenu( _params )
	if UnitMenu.unitMenuActiveFrame then UnitMenu.HidePartyMenu() end
end

local function setBtnEnabled( name, cond )
	local btn = UnitMenu.wtPartyMenuBtn[ name ]
	if btn then btn:Show(cond and true or false) end
end

function UnitMenu.FrameContext( frame )
	if not frame then return nil end
	local n = tonumber( string.match( frame, "^party(%d)$" ) )
	if n then
		local m = Roster.partyMembers[ n ]
		if not m then return nil end
		local liveId = m.id and object.IsExist( m.id ) and m.id or nil
		return {
			id = liveId, name = m.name, uniqueId = m.uniqueId,
			inMyGroup = true, className = m.className,
		}
	end
	n = tonumber( string.match( frame, "^raid(%d+)$" ) )
	if n then
		local m = Roster.raidMembers[ n ]
		if not m then return nil end
		local liveId = m.id and object.IsExist( m.id ) and m.id or nil
		return {
			id = liveId, name = m.name, uniqueId = m.uniqueId,
			inMyGroup = true, className = m.className,
		}
	end
	local id = E.UnitEvents.roleUnit[ frame ]
	if not id or not object.IsExist( id ) then
		if frame == "player" then
			return { id = nil, name = nil, uniqueId = avatar.GetUniqueId(), inMyGroup = false }
		end
		return nil
	end
	local nameW = object.GetName(id)
	local inMyGroup = group.IsExist() and group.IsCreatureInGroup(id) or false
	-- For the self frame supply our own UniqueId. For foreign single frames
	-- (target/pet/tot) resolve the cross-server UniqueId + class from raid/group
	-- member info by ObjectId, so leader actions (ChangeLeader / AddRight / Kick)
	-- work off the target frame too — not just party/raid slots (which already
	-- carry the uniqueId). Raid is queried first: a target can be in the raid but
	-- a different sub-group, where group.GetMemberInfo would miss it.
	local uid, className = nil, nil
	if frame == "player" then
		uid = avatar.GetUniqueId()
	else
		-- Guard membership before GetMemberInfo so it's only queried for a unit
		-- that's actually in my raid/group (avoids poking the getter on strangers).
		local mi = (raid.IsExist() and raid.IsPlayerInAvatarsRaid(id) and raid.GetMemberInfo(id))
			or (group.IsExist() and group.IsCreatureInGroup(id) and group.GetMemberInfo(id)) or nil
		if type( mi ) == "table" then uid = mi.uniqueId; className = mi.className end
	end
	return { id = id, name = nameW, uniqueId = uid, inMyGroup = inMyGroup, className = className }
end


-- Self-correct an ABS panel's position from its ACTUAL rendered rect. The
-- reaction x/y (real cursor px) and the widget's posX don't share a unit on a
-- scaled client (4K real vs 1920 virtual), and GetPosConverterParams math alone
-- didn't reconcile them — the menu still ran off-screen. So: place first, then
-- read GetRealRect (real px) and nudge back by the measured overflow. The scale
-- between placement units and pixels is derived from the measured size, so this
-- is correct whatever units posX turns out to be.
local function nudgeMenuOnScreen( widget, placementW, placementH )
	if not widget then return end
	local rr = widget:GetRealRect()
	if type( rr ) ~= "table" then return end
	local screen = common.GetPosConverterParams()
	local sw = (type( screen ) == "table" and screen.realSizeX) or 1920
	local sh = (type( screen ) == "table" and screen.realSizeY) or 1080
	local m  = 6
	local realW = (rr.x2 or 0) - (rr.x1 or 0)
	local realH = (rr.y2 or 0) - (rr.y1 or 0)
	local scaleX = (placementW and placementW > 0 and realW > 0) and (realW / placementW) or 1
	local scaleY = (placementH and placementH > 0 and realH > 0) and (realH / placementH) or 1
	local dx, dy = 0, 0
	if (rr.x2 or 0) > sw - m then dx = (sw - m) - (rr.x2 or 0) end
	if (rr.y2 or 0) > sh - m then dy = (sh - m) - (rr.y2 or 0) end
	if (rr.x1 or 0) + dx < m then dx = m - (rr.x1 or 0) end
	if (rr.y1 or 0) + dy < m then dy = m - (rr.y1 or 0) end
	if dx == 0 and dy == 0 then return end
	local p = widget:GetPlacementPlain()
	if type( p ) ~= "table" then return end
	p.posX = (p.posX or 0) + dx / scaleX
	p.posY = (p.posY or 0) + dy / scaleY
	p.highPosX, p.highPosY = p.posX, p.posY
	widget:SetPlacementPlain( p )
end

local function menuVisibility( ctx, isSelf, isPlayer, inRaid, inGroup, hasExch, canSetLoot, advMode, amRaidLeader, iAmLeader, isSingleFrame )
	local id = ctx.id
	local otherUnit = id ~= nil and not isSelf
	local otherPlayer = isPlayer and not isSelf
	local canForm = iAmLeader and inGroup and not inRaid
	local vis = {
		LeaveAdventure  = isSelf and advMode == "leave",
		ReturnAdventure = isSelf and advMode == "return",
		Target  = false,
		Whisper = otherPlayer,
		Friend  = otherPlayer and ctx.name ~= nil,
		Ignore  = otherPlayer and ctx.name ~= nil,
		Trade   = otherPlayer and not hasExch,
		Inspect = otherPlayer,
		Follow  = otherUnit,
		Invite  = otherPlayer and not ctx.inMyGroup
		          and group.CanInvite() and id ~= nil,
		-- Pass leadership: raid leader -> any raid member (raid.ChangeLeader);
		-- group leader -> a member of my own group (group.SetLeader).
		Leader  = not isSelf and ctx.uniqueId ~= nil and (
			(inRaid and amRaidLeader)
			or (not inRaid and iAmLeader and ctx.inMyGroup)
		),
		-- Raid leader only: promote/demote assistant, set/unset loot master.
		RaidAssistant = amRaidLeader and not isSelf and ctx.uniqueId ~= nil,
		LootMaster    = amRaidLeader and not isSelf and ctx.uniqueId ~= nil,
		-- Kick: raid path by uniqueId reaches the whole raid; group path by name
		-- reaches my group only.
		Kick    = not isSelf and (
			(inRaid and raid.CanKick() and ctx.uniqueId ~= nil)
			or (not inRaid and group.CanKickMember() and ctx.inMyGroup and ctx.name ~= nil)
		),
		ReadyCheck = Group.GroupToolsCanReady(),
		LootScheme    = canSetLoot,
		LootQuality   = canSetLoot,
		FormRaid      = canForm,
		FormSmallRaid = canForm,
		Travel  = otherPlayer,
		ShowMap = otherUnit,
		-- Leave belongs to my own frame (the stock unit menu doesn't offer it on
		-- another member/target).
		Leave   = isSelf and (inGroup or inRaid),
		Close   = true,
		-- Raid-specific items (mirrors stock raid context menu)
		MoveToGroup = inRaid and Roster.AmRaidAdmin() and ctx.uniqueId ~= nil and not Config.profile.useStockRaid,
		MakeAllHelpers = inRaid and isSelf and amRaidLeader and not raid.IsAutomatic(),
		DisbandRaid = inRaid and amRaidLeader,
		-- Frame settings (our /mui deep-link): single frames only, matching where
		-- the stock menu shows it (not on party/raid slots).
		FrameConfig = isSingleFrame,
	}
	-- "Set target" isn't in the stock unit menu at all.
	-- Loot scheme/quality, form/disband raid and the adventure shortcut are
	-- SELF-frame items in stock (the leader's own menu — see the by-self
	-- screenshots), so hide them on any OTHER unit. On the self frame their
	-- own conditions above (canSetLoot / iAmLeader / advMode) decide.
	if not isSelf then
		vis.LeaveAdventure  = false
		vis.ReturnAdventure = false
		vis.LootScheme      = false
		vis.LootQuality     = false
		vis.FormRaid        = false
		vis.FormSmallRaid   = false
		vis.DisbandRaid     = false
	end
	-- Submenu items always hidden in main mode
	for _, c in ipairs( LOOT_SCHEME_CHOICES ) do vis[ "LScheme" .. c ] = false end
	for _, c in ipairs( LOOT_QUAL_CHOICES )   do vis[ "LQual"   .. c ] = false end
	for name, cond in pairs( vis ) do setBtnEnabled( name, cond ) end

	return vis
end

local function labelActions( vis, inRaid, isHelper, isLootMaster )
	local function setMenuBtnLabel( action, text )
		local btn = UnitMenu.wtPartyMenuBtn[ action ]
		if not btn then return end
		btn:SetVal("button_label", userMods.ToWString( text ))
	end
	if vis.LootScheme then
		local s = loot.GetLootScheme()
		setMenuBtnLabel( "LootScheme", L.MENU_LOOT_PREFIX .. (LOOT_SCHEME_LABEL[ s ] or "?") )
	end
	if vis.LootQuality then
		local q = loot.GetMinItemQualityForLootScheme()
		setMenuBtnLabel( "LootQuality", L.MENU_QUAL_PREFIX .. (ITEM_QUALITY_LABEL[ q ] or "?") )
		-- Tint the "Ценность: X" main button by the currently-selected quality
		-- so the threshold is visible at a glance.
		local QUAL_CSS_BY_ENUM = {
			[ITEM_QUALITY_JUNK]      = "ColorGray60",
			[ITEM_QUALITY_GOODS]     = "ColorWhite",
			[ITEM_QUALITY_COMMON]    = "ColorWarmGreen",
			[ITEM_QUALITY_UNCOMMON]  = "ColorBlue",
			[ITEM_QUALITY_RARE]      = "ColorMagenta",
			[ITEM_QUALITY_EPIC]      = "ColorWarmRed",
			[ITEM_QUALITY_LEGENDARY] = "ColorCian",
			[ITEM_QUALITY_RELIC]     = "ColorYellow",
		}
		local lqBtn = UnitMenu.wtPartyMenuBtn[ "LootQuality" ]
		if lqBtn then
			lqBtn:SetClassVal("color", QUAL_CSS_BY_ENUM[ q ] or "ColorWhite")
		end
	end
	if vis.FormRaid      then setMenuBtnLabel( "FormRaid",      L.MENU_FORM_RAID  ) end
	if vis.FormSmallRaid then setMenuBtnLabel( "FormSmallRaid", L.MENU_FORM_SMALL ) end
	if vis.Leave         then setMenuBtnLabel( "Leave",         inRaid and L.MENU_LEAVE_RAID or L.MENU_LEAVE ) end
	if vis.Kick          then setMenuBtnLabel( "Kick",          inRaid and L.MENU_KICK_RAID or L.MENU_KICK_GROUP ) end
	if vis.RaidAssistant then setMenuBtnLabel( "RaidAssistant", isHelper     and L.MENU_ASSISTANT_UNSET  or L.MENU_ASSISTANT_SET  ) end
	if vis.LootMaster    then setMenuBtnLabel( "LootMaster",    isLootMaster and L.MENU_LOOTMASTER_UNSET or L.MENU_LOOTMASTER_SET ) end
end

local function placeMenu( vis, x, y )
	local function placeBtn( name, posY )
		local btn = UnitMenu.wtPartyMenuBtn[ name ]
		if not btn or not vis[ name ] then return posY, false end
		local pp = btn:GetPlacementPlain()
		if type( pp ) == "table" then
			pp.posY  = posY
			pp.sizeY = PARTY_MENU_BTN_H
			btn:SetPlacementPlain(pp)
		end
		return posY + PARTY_MENU_BTN_H + PARTY_MENU_BTN_GAP, true
	end

	local cursorY = PARTY_MENU_TOP + PARTY_MENU_TITLE_H + PARTY_MENU_TITLE_GAP
	local anyRegularPlaced = false
	for _, action in ipairs( PARTY_MENU_REGULAR ) do
		local newY, placed = placeBtn( action, cursorY )
		cursorY = newY
		anyRegularPlaced = anyRegularPlaced or placed
	end
	-- Submenu items (visible only when mode != "main")
	for _, c in ipairs( LOOT_SCHEME_CHOICES ) do
		local newY, placed = placeBtn( "LScheme" .. c, cursorY )
		cursorY = newY
		anyRegularPlaced = anyRegularPlaced or placed
	end
	for _, c in ipairs( LOOT_QUAL_CHOICES ) do
		local newY, placed = placeBtn( "LQual" .. c, cursorY )
		cursorY = newY
		anyRegularPlaced = anyRegularPlaced or placed
	end
	if anyRegularPlaced then cursorY = cursorY + PARTY_MENU_CLOSE_GAP end
	local _, closePlaced = placeBtn( "Close", cursorY )
	if closePlaced then
		cursorY = cursorY + PARTY_MENU_BTN_H + PARTY_MENU_BTN_GAP
	end
	local totalH = cursorY - PARTY_MENU_BTN_GAP + PARTY_MENU_BOTTOM

	-- Remember the cursor anchor so a submenu can re-clamp against its height.
	unitMenuAnchorX, unitMenuAnchorY = x or 0, y or 0
	local p = UnitMenu.wtPartyMenu:GetPlacementPlain()
	if type( p ) == "table" then
		-- Keep the whole menu on-screen: clamp the top-left against the menu's own
		-- size (flip to the cursor's other side near an edge), the same helper the
		-- buff / class tooltips use.
		local nx, ny = E.Bars.ClampTooltipOnScreen( x, y, PARTY_MENU_W, totalH )
		-- ABS placement: anchor both edges at the clamped pos (highPos == pos),
		-- same as the fixators movers. Leaving highPos=0
		-- mis-anchors an _ABS panel at runtime (menu ran off a 4K screen), even
		-- though the XDB stores HighPos=0. reaction x/y and posX are REAL pixels
		-- (confirmed in-game: cursor 0..realSize), so clamp uses realSize.
		p.posX, p.posY         = nx, ny
		p.sizeX, p.sizeY       = PARTY_MENU_W, totalH
		p.highPosX, p.highPosY = nx, ny
		UnitMenu.wtPartyMenu:SetPlacementPlain(p)
	end
	UnitMenu.wtPartyMenu:Show(true)
	-- Correct the position against the panel's actual on-screen rect (see
	-- nudgeMenuOnScreen) — the pre-clamp can't know the real placement unit.
	nudgeMenuOnScreen( UnitMenu.wtPartyMenu, PARTY_MENU_W, totalH )
	if Widgets.EscPush then
		if Widgets.EscPop and partyMenuEscHandle then Widgets.EscPop( partyMenuEscHandle ) end
		partyMenuEscHandle = Widgets.EscPush( function()
			partyMenuEscHandle = nil
			UnitMenu.HidePartyMenu()
		end )
	end
end

function UnitMenu.ShowPartyMenu( frame, x, y )
	if not UnitMenu.wtPartyMenu then return end
	local ctx = UnitMenu.FrameContext( frame )
	if not ctx then UnitMenu.HidePartyMenu(); return end
	UnitMenu.unitMenuActiveFrame = frame

	if UnitMenu.wtPartyMenuTitle then
		local title = ctx.name or userMods.ToWString( frame )
		UnitMenu.wtPartyMenuTitle:SetVal("text", title)
	end

	local id        = ctx.id
	-- Targeting your OWN avatar and RMB-ing the target (or ToT) frame must show
	-- the self menu, not a stranger's — so isSelf is the player frame OR any
	-- frame whose unit is my avatar. It drives every not-self gate below and the
	-- self-only leader items. avatar.IsExist guards the throwing avatar.GetId.
	local myId      = avatar.IsExist() and avatar.GetId() or nil
	local isSelf    = (frame == "player") or (id ~= nil and myId ~= nil and id == myId)
	local isPlayer  = id and object.IsExist(id) and object.IsPlayer(id) or false
	local inGroup   = group.IsExist() and true or false
	local hasExch   = interaction.HasExchange() and true or false
	local inRaid       = raid.IsExist() and true or false
	local canSetLoot   = loot.CanSetLootScheme() and true or false

	-- Adventure shortcut on the avatar's own menu — exactly one of the
	-- two slots is filled, mirroring the stock raid context menu's
	-- "Вернуться в приключение" / "Выйти из приключения" toggle. The
	-- click handler re-resolves the spell/destination at click time, so
	-- we only need the mode here.
	local advMode = adventureState()
	-- Raid rights of the context unit — drive the toggle labels + visibility of
	-- the leader-helper / loot-master items (nil outside a raid).
	local memberRights = (inRaid and ctx.uniqueId) and raid.GetMemberRights(ctx.uniqueId) or nil
	local isHelper     = type(memberRights) == "table" and memberRights[RAID_MEMBER_RIGHT_LEADER_HELPER] == true
	local isLootMaster = type(memberRights) == "table" and memberRights[RAID_MEMBER_RIGHT_LOOT_MASTER] == true
	-- Only the raid leader may reassign leadership / rights; a leader-helper can
	-- still move members and run a ready check (amRaidAdmin).
	local myUid = myId and avatar.GetUniqueId()
	local amRaidLeader = inRaid and myUid ~= nil and raid.GetLeader() == myUid
	local iAmLeader = amRaidLeader or (not inRaid and inGroup and myUid ~= nil and group.GetLeader() == myUid)
	local isSingleFrame = frame == "player" or frame == "target"
	                   or frame == "pet"    or frame == "tot"
	local vis = menuVisibility( ctx, isSelf, isPlayer, inRaid, inGroup, hasExch, canSetLoot, advMode, amRaidLeader, iAmLeader, isSingleFrame )
	labelActions( vis, inRaid, isHelper, isLootMaster )
	placeMenu( vis, x, y )
end

local function decodeFrame( sender )
	if not sender then return nil end
	if     sender == "PlayerGroup" then return "player"
	elseif sender == "TargetGroup" then return "target"
	elseif sender == "PetGroup"    then return "pet"
	elseif sender == "ToTGroup"    then return "tot"
	end
	local n = tonumber( string.match( sender, "^PartySlot(%d)$" ) )
	if n then return "party" .. n end
	n = tonumber( string.match( sender, "^RaidSlot(%d+)$" ) )
	if n then return "raid" .. n end
	return nil
end

function UnitMenu.OnReactionMuiUnitLmb( params )
	if not params or not params.active or not params.sender then return end
	local frame = decodeFrame( params.sender )
	if not frame or (TestMode.active and TestMode.active[ frame ]) then return end
	UnitMenu.HidePartyMenu()
	if Group.GroupFrameClick and Group.GroupFrameClick( frame, false, params, UnitMenu.ShowPartyMenu ) then return end
	if frame == "player" then
		-- A click over the war-flag square (a child of PlayerGroup, whose own
		-- click reaction is swallowed by the group button) toggles the flag
		-- instead of targeting self.
		if E.Pvp.PvpFlagConsumeClick and E.Pvp.PvpFlagConsumeClick() then return end
		avatar.TargetSelf()
		return
	end
	local id = E.UnitEvents.roleUnit[ frame ]
	if not id or not object.IsExist( id ) then return end
	avatar.SelectTarget(id)
end

function UnitMenu.OnReactionMuiUnitRmb( params )
	if not params or not params.active or not params.sender then return end
	local frame = decodeFrame( params.sender )
	if not frame or (TestMode.active and TestMode.active[ frame ]) then return end
	if Group.GroupFrameClick and Group.GroupFrameClick( frame, true, params, UnitMenu.ShowPartyMenu ) then return end
	UnitMenu.ShowPartyMenu( frame, params.x, params.y )
end

local function withActiveCtx( fn )
	local frame = UnitMenu.unitMenuActiveFrame
	if not frame then UnitMenu.HidePartyMenu(); return end
	local ctx = UnitMenu.FrameContext( frame )
	if not ctx then UnitMenu.HidePartyMenu(); return end
	fn( ctx )
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuTarget( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if c.id then avatar.SelectTarget(c.id) end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuWhisper( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not c.name then return end
		local nameStr = userMods.FromWString( c.name ) or ""
		local raw     = "/whisper " .. nameStr .. " "
		local rawW    = userMods.ToWString( raw )
		mission.ClearChatInput()
		mission.SetChatInputType("whisper")
		mission.SetChatInputArg(c.name)
		if c.uniqueId then mission.SetChatInputTarget(c.uniqueId) end
		mission.SetChatInputText(rawW, string.len( raw ))
		Formatting.ChatSay( "notice", string.format( L.MSG_WHISPER_HINT, nameStr ) )
	end )
end

function UnitMenu.OnReactionMuiPartyMenuFollow( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not c.id then return end
		avatar.SelectTarget(c.id)
		avatar.SetFollowTarget(true)
	end )
end

function UnitMenu.OnReactionMuiPartyMenuLeader( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not c.uniqueId then return end
		-- Raid leadership is a separate API from the group one.
		if raid.IsExist() then raid.ChangeLeader(c.uniqueId)
		else group.SetLeader(c.uniqueId) end
	end )
end

-- Toggle the raid leader-helper (assistant) right on the context member.
-- Re-read the rights at click time so a change between menu-open and click
-- can't flip the wrong way.
function UnitMenu.OnReactionMuiPartyMenuRaidAssistant( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not (raid.IsExist() and c.uniqueId) then return end
		local r = raid.GetMemberRights(c.uniqueId)
		local has = type( r ) == "table" and r[ RAID_MEMBER_RIGHT_LEADER_HELPER ] == true
		if has then raid.RemoveRight(c.uniqueId, RAID_MEMBER_RIGHT_LEADER_HELPER)
		else        raid.AddRight(   c.uniqueId, RAID_MEMBER_RIGHT_LEADER_HELPER) end
	end )
end

-- Toggle the raid loot-master right on the context member.
function UnitMenu.OnReactionMuiPartyMenuLootMaster( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not (raid.IsExist() and c.uniqueId) then return end
		local r = raid.GetMemberRights(c.uniqueId)
		local has = type( r ) == "table" and r[ RAID_MEMBER_RIGHT_LOOT_MASTER ] == true
		if has then raid.RemoveRight(c.uniqueId, RAID_MEMBER_RIGHT_LOOT_MASTER)
		else        raid.AddRight(   c.uniqueId, RAID_MEMBER_RIGHT_LOOT_MASTER) end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuKick( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		-- In a raid, kick via raid.Kick(uniqueId) — group.KickMember only
		-- reaches my own group, but a leader/assistant can kick the whole raid.
		if raid.IsExist() and c.uniqueId then
			raid.Kick(c.uniqueId)
		elseif c.name then
			group.KickMember(c.name)
		end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuTrade( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not c.id then return end
		local nameW = c.name or object.GetName(c.id)
		if nameW then interaction.InviteToExchange(nameW) end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuInvite( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if c.id then group.Invite(c.id) end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuFriend( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if c.name then social.AddFriend(c.name, userMods.ToWString( "" )) end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuIgnore( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if c.name then social.AddIgnore(c.name, userMods.ToWString( "" )) end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuInspect( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not c.id then return end
		-- avatar.StartInspect requires the unit to be the current target;
		-- avatar.SelectTarget only works inside mouse-action handlers like this.
		avatar.SelectTarget(c.id)
		E.Inspect.OpenInspect( c.id )
	end )
end

function UnitMenu.OnReactionMuiPartyMenuReadyCheck( p )
	if not p or not p.active then return end
	Group.GroupToolsStartReady()
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuTravel( p )
	if not p or not p.active then return end
	withActiveCtx( function( c )
		if not c.id then return end
		local can = social.CanTeleport() and true or false
		if can then
			social.TeleportToBestFriend(c.id)
		else
			Formatting.ChatSay( "notice", L.MSG_TRAVEL_BF_ONLY )
		end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuShowMap( p )
	if not p or not p.active then return end
	withActiveCtx( function( _c )
		local addons = common.GetStateManagedAddons() or {}
		local matched = {}
		for _, a in ipairs( addons ) do
			local n = a and a.name and string.lower( a.name ) or ""
			if string.find( n, "map", 1, true )
			or string.find( n, "cartograph", 1, true ) then
				local f = common.GetAddonMainForm(a.name)
				if f then
					f:Show(true)
					table.insert( matched, a.name )
				end
			end
		end
		if #matched == 0 then
			Formatting.ChatSay( "notice", L.MSG_SHOWMAP_NO )
		end
	end )
end

function UnitMenu.OnReactionMuiPartyMenuLeave( p )
	if not p or not p.active then return end
	-- "Покинуть отряд" in a raid, "Покинуть группу" otherwise — match the label.
	if raid.IsExist() then raid.Leave() else group.Leave() end
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuClose( p )
	if not p or not p.active then return end
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuLootScheme( p )
	if not p or not p.active then return end
	if not loot.CanSetLootScheme() then return end
	UnitMenu.ShowSubmenu( "scheme" )
end

function UnitMenu.OnReactionMuiPartyMenuLootQuality( p )
	if not p or not p.active then return end
	if not loot.CanSetLootScheme() then return end
	UnitMenu.ShowSubmenu( "qual" )
end

-- Submenu open: hide all main-mode buttons, show the relevant choice subset.
-- Triggered from LootScheme / LootQuality main-menu buttons.
function UnitMenu.ShowSubmenu( mode )
	if not UnitMenu.wtPartyMenu then return end
	-- Title swap
	if UnitMenu.wtPartyMenuTitle then
		local t = (mode == "scheme" and L.MENU_LOOT_PREFIX)
		       or (mode == "qual"   and L.MENU_QUAL_PREFIX)
		       or ""
		UnitMenu.wtPartyMenuTitle:SetVal("text", userMods.ToWString( tostring( t ) ))
	end
	-- Hide all "main" buttons
	local MAIN = { "ReturnAdventure","LeaveAdventure",
	               "Target","Whisper","Travel","Friend","Ignore","Trade","Inspect","Follow",
	               "Invite","ReadyCheck","Leader","RaidAssistant","LootMaster","MoveToGroup",
	               "MakeAllHelpers","LootScheme","LootQuality","FormRaid","FormSmallRaid",
	               "ShowMap","Kick","DisbandRaid","Leave","FrameConfig" }
	for _, a in ipairs( MAIN ) do
		local b = UnitMenu.wtPartyMenuBtn[ a ]
		if b then b:Show(false) end
	end
	-- Show appropriate choice subset
	local cursorY = PARTY_MENU_TOP + PARTY_MENU_TITLE_H + PARTY_MENU_TITLE_GAP
	local choices = (mode == "scheme") and LOOT_SCHEME_CHOICES or LOOT_QUAL_CHOICES
	local prefix  = (mode == "scheme") and "LScheme" or "LQual"
	for _, c in ipairs( choices ) do
		local b = UnitMenu.wtPartyMenuBtn[ prefix .. c ]
		if b then
			local pp = b:GetPlacementPlain()
			if type( pp ) == "table" then
				pp.posY  = cursorY
				pp.sizeY = PARTY_MENU_BTN_H
				b:SetPlacementPlain(pp)
			end
			b:Show(true)
			cursorY = cursorY + PARTY_MENU_BTN_H + PARTY_MENU_BTN_GAP
		end
	end
	-- Hide all OTHER submenu items (the prefix we did NOT show)
	local otherChoices = (mode == "scheme") and LOOT_QUAL_CHOICES or LOOT_SCHEME_CHOICES
	local otherPrefix  = (mode == "scheme") and "LQual" or "LScheme"
	for _, c in ipairs( otherChoices ) do
		local b = UnitMenu.wtPartyMenuBtn[ otherPrefix .. c ]
		if b then b:Show(false) end
	end
	-- Re-place Close at the bottom
	cursorY = cursorY + PARTY_MENU_CLOSE_GAP
	local closeB = UnitMenu.wtPartyMenuBtn[ "Close" ]
	if closeB then
		local pp = closeB:GetPlacementPlain()
		if type( pp ) == "table" then
			pp.posY  = cursorY
			pp.sizeY = PARTY_MENU_BTN_H
			closeB:SetPlacementPlain(pp)
		end
		closeB:Show(true)
		cursorY = cursorY + PARTY_MENU_BTN_H + PARTY_MENU_BTN_GAP
	end
	-- Resize form and re-clamp against the new height so a tall submenu (the
	-- 8-entry loot-quality list) opened near the screen bottom doesn't overflow.
	local totalH = cursorY - PARTY_MENU_BTN_GAP + PARTY_MENU_BOTTOM
	local pf = UnitMenu.wtPartyMenu:GetPlacementPlain()
	if type( pf ) == "table" then
		local nx, ny = E.Bars.ClampTooltipOnScreen( unitMenuAnchorX, unitMenuAnchorY, PARTY_MENU_W, totalH )
		pf.posX, pf.posY         = nx, ny
		pf.highPosX, pf.highPosY = nx, ny
		pf.sizeY = totalH
		UnitMenu.wtPartyMenu:SetPlacementPlain(pf)
		-- Re-correct: a taller loot submenu opened low can overflow the bottom.
		nudgeMenuOnScreen( UnitMenu.wtPartyMenu, PARTY_MENU_W, totalH )
	end
end

-- Submenu choice handlers
function UnitMenu.OnReactionMuiPartyMenuLSchemeFFA( p )
	if not p or not p.active then return end
	loot.SetLootScheme(LOOT_SCHEME_TYPE_FREE_FOR_ALL)
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuLSchemeGroup( p )
	if not p or not p.active then return end
	loot.SetLootScheme(LOOT_SCHEME_TYPE_GROUP)
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuLSchemeMaster( p )
	if not p or not p.active then return end
	loot.SetLootScheme(LOOT_SCHEME_TYPE_MASTER)
	UnitMenu.HidePartyMenu()
end

local function setQualHandler( q )
	return function( p )
		if not p or not p.active then return end
		loot.SetMinItemQualityForLootScheme(q)
		UnitMenu.HidePartyMenu()
	end
end
UnitMenu.OnReactionMuiPartyMenuLQualJunk      = setQualHandler( ITEM_QUALITY_JUNK      )
UnitMenu.OnReactionMuiPartyMenuLQualGoods     = setQualHandler( ITEM_QUALITY_GOODS     )
UnitMenu.OnReactionMuiPartyMenuLQualCommon    = setQualHandler( ITEM_QUALITY_COMMON    )
UnitMenu.OnReactionMuiPartyMenuLQualUncommon  = setQualHandler( ITEM_QUALITY_UNCOMMON  )
UnitMenu.OnReactionMuiPartyMenuLQualRare      = setQualHandler( ITEM_QUALITY_RARE      )
UnitMenu.OnReactionMuiPartyMenuLQualEpic      = setQualHandler( ITEM_QUALITY_EPIC      )
UnitMenu.OnReactionMuiPartyMenuLQualLegendary = setQualHandler( ITEM_QUALITY_LEGENDARY )
UnitMenu.OnReactionMuiPartyMenuLQualRelic     = setQualHandler( ITEM_QUALITY_RELIC     )

function UnitMenu.OnReactionMuiPartyMenuFormRaid( p )
	if not p or not p.active then return end
	raid.Create()
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuFormSmallRaid( p )
	if not p or not p.active then return end
	raid.CreateSmall()
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuMoveToGroup( p )
	if not p or not p.active then return end
	local frame = UnitMenu.unitMenuActiveFrame
	local ctx = frame and UnitMenu.FrameContext( frame ) or nil
	UnitMenu.HidePartyMenu()
	if ctx and ctx.uniqueId then Group.RaidMoveStart( ctx.uniqueId ) end
end

function UnitMenu.OnReactionMuiPartyMenuDisbandRaid( p )
	if not p or not p.active then return end
	raid.Disband()
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuFrameConfig( p )
	if not p or not p.active then return end
	-- which frame's menu this is — capture BEFORE hidePartyMenu clears it — so we
	-- can deep-link the config to that unit's page (the old "frame settings" item
	-- opened the player's settings, not the default category).
	local frame = UnitMenu.unitMenuActiveFrame
	UnitMenu.HidePartyMenu()
	local ACD = E and E.Libs and E.Libs.ACD
	if ACD and ACD.SelectGroup and frame then
		if frame == "player" or frame == "target" or frame == "pet" or frame == "tot" then
			ACD:SelectGroup( "ModernUI", "unitframes", "tab_single", "unit_" .. frame )
		elseif frame:match( "^party" ) or frame:match( "^raid" ) then
			ACD:SelectGroup( "ModernUI", "unitframes", "tab_group" )
		end
	end
	if E and E.Config and Config.OpenDialog then Config:OpenDialog() end
end

-- Adventure toggle handlers — Can* gates are re-checked at click time so
-- a state shift between menu open and click can't fire a stale action.
function UnitMenu.OnReactionMuiPartyMenuLeaveAdventure( p )
	if not p or not p.active then return end
	if matchMaking and matchMaking.CanAwayBattleEvent() then
		matchMaking.AwayBattleEvent()
	end
	UnitMenu.HidePartyMenu()
end

function UnitMenu.OnReactionMuiPartyMenuReturnAdventure( p )
	if not p or not p.active then return end
	if matchMaking and matchMaking.CanReturnToBattle() then
		matchMaking.ReturnToBattle()
	end
	UnitMenu.HidePartyMenu()
end

local MENU_BUTTON_LIST = {
	{ action = "ReturnAdventure", label = L.MENU_RETURN_ADVENTURE },
	{ action = "LeaveAdventure",  label = L.MENU_LEAVE_ADVENTURE  },
	{ action = "Target",        label = L.MENU_TARGET     },
	{ action = "Whisper",       label = L.MENU_WHISPER    },
	{ action = "Friend",        label = L.MENU_FRIEND     },
	{ action = "Ignore",        label = L.MENU_IGNORE     },
	{ action = "Trade",         label = L.MENU_TRADE      },
	{ action = "Inspect",       label = L.MENU_INSPECT    },
	{ action = "Follow",        label = L.MENU_FOLLOW     },
	{ action = "Travel",        label = L.MENU_TRAVEL     },
	{ action = "ShowMap",       label = L.MENU_SHOWMAP        },
	{ action = "MoveToGroup",   label = L.GROUP_MOVE_MEMBER  },
	{ action = "MakeAllHelpers", label = L.GROUP_MAKE_HELPERS },
	{ action = "ReadyCheck",    label = L.MENU_READYCHECK     },
	{ action = "LootScheme",    label = ""                    },
	{ action = "LootQuality",   label = ""                    },
	{ action = "FormRaid",      label = L.MENU_FORM_RAID      },
	{ action = "FormSmallRaid", label = L.MENU_FORM_SMALL     },
	{ action = "Invite",        label = L.MENU_INVITE         },
	{ action = "Leader",        label = L.MENU_LEADER         },
	{ action = "RaidAssistant", label = L.MENU_ASSISTANT_SET  },
	{ action = "LootMaster",    label = L.MENU_LOOTMASTER_SET },
	{ action = "Kick",          label = L.MENU_KICK           },
	{ action = "DisbandRaid",   label = L.MENU_DISBAND_RAID   },
	{ action = "Leave",         label = L.MENU_LEAVE          },
	{ action = "FrameConfig",   label = L.MENU_FRAME_CONFIG   },
	{ action = "Close",         label = L.MENU_CLOSE          },

	-- Submenu choice buttons (loot scheme — 3, loot quality — 8)
	{ action = "LSchemeFFA",     label = L.LOOT_FREE_FOR_ALL },
	{ action = "LSchemeGroup",   label = L.LOOT_GROUP        },
	{ action = "LSchemeMaster",  label = L.LOOT_MASTER       },
	{ action = "LQualJunk",      label = L.QUAL_JUNK         },
	{ action = "LQualGoods",     label = L.QUAL_GOODS        },
	{ action = "LQualCommon",    label = L.QUAL_COMMON       },
	{ action = "LQualUncommon",  label = L.QUAL_UNCOMMON     },
	{ action = "LQualRare",      label = L.QUAL_RARE         },
	{ action = "LQualEpic",      label = L.QUAL_EPIC         },
	{ action = "LQualLegendary", label = L.QUAL_LEGENDARY    },
	{ action = "LQualRelic",     label = L.QUAL_RELIC        },
}

function UnitMenu.BindMenuButtons()
	if not UnitMenu.wtPartyMenu then return end
	local template = UnitMenu.wtPartyMenu:GetChildChecked( "MenuBtn", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end
	template:Show(false)

	for _, spec in ipairs( MENU_BUTTON_LIST ) do
		local clone = UnitMenu.wtPartyMenu:CreateChildByDesc( desc )
		if clone and clone.IsValid and clone:IsValid() then
			clone:SetName("PartyMenuBtn" .. spec.action)
			if spec.label ~= "" then
				clone:SetVal("button_label", userMods.ToWString( spec.label ))
			end
			clone:Show(true)
			UnitMenu.wtPartyMenuBtn[ spec.action ] = clone
		end
	end
	-- Paint LQual* buttons with their canonical Allods quality colours.
	-- WidgetButton doesn't support SetFormat on instances, so we use the
	-- standard <rs class='color'> wrapper in MenuBtnFormat.txt and call
	-- SetClassVal("color", "ColorX") per-button — the same path cssForClass
	-- uses on unit-name TextViews. ColorX is a named CSS class from
	-- AllDefinedStyles.WidgetCss.xdb.
	local QUAL_CSS = {
		LQualJunk      = "ColorGray60",     -- Хлам — gray
		LQualGoods     = "ColorWhite",      -- Обычные — white
		LQualCommon    = "ColorWarmGreen",  -- Добротные — green (was ColorLightGreen — doesn't exist)
		LQualUncommon  = "ColorBlue",       -- Замечательные — blue
		LQualRare      = "ColorMagenta",    -- Редкие — magenta
		LQualEpic      = "ColorWarmRed",    -- Легендарные — orange (ColorWarmRed = orange-red, ColorOrange doesn't exist)
		LQualLegendary = "ColorCian",       -- Чудесные — cyan
		LQualRelic     = "ColorYellow",     -- Реликвии — yellow
	}
	for act, css in pairs( QUAL_CSS ) do
		local b = UnitMenu.wtPartyMenuBtn[ act ]
		if b then b:SetClassVal("color", css) end
	end
end

local MENU_BTN_DISPATCH = {
	PartyMenuBtnTarget        = function( p ) UnitMenu.OnReactionMuiPartyMenuTarget(        p ) end,
	PartyMenuBtnWhisper       = function( p ) UnitMenu.OnReactionMuiPartyMenuWhisper(       p ) end,
	PartyMenuBtnFollow        = function( p ) UnitMenu.OnReactionMuiPartyMenuFollow(        p ) end,
	PartyMenuBtnLeader        = function( p ) UnitMenu.OnReactionMuiPartyMenuLeader(        p ) end,
	PartyMenuBtnRaidAssistant = function( p ) UnitMenu.OnReactionMuiPartyMenuRaidAssistant( p ) end,
	PartyMenuBtnLootMaster    = function( p ) UnitMenu.OnReactionMuiPartyMenuLootMaster(    p ) end,
	PartyMenuBtnKick          = function( p ) UnitMenu.OnReactionMuiPartyMenuKick(          p ) end,
	PartyMenuBtnTrade         = function( p ) UnitMenu.OnReactionMuiPartyMenuTrade(         p ) end,
	PartyMenuBtnInvite        = function( p ) UnitMenu.OnReactionMuiPartyMenuInvite(        p ) end,
	PartyMenuBtnFriend        = function( p ) UnitMenu.OnReactionMuiPartyMenuFriend(        p ) end,
	PartyMenuBtnIgnore        = function( p ) UnitMenu.OnReactionMuiPartyMenuIgnore(        p ) end,
	PartyMenuBtnInspect       = function( p ) UnitMenu.OnReactionMuiPartyMenuInspect(       p ) end,
	PartyMenuBtnReadyCheck    = function( p ) UnitMenu.OnReactionMuiPartyMenuReadyCheck(    p ) end,
	PartyMenuBtnTravel        = function( p ) UnitMenu.OnReactionMuiPartyMenuTravel(        p ) end,
	PartyMenuBtnShowMap       = function( p ) UnitMenu.OnReactionMuiPartyMenuShowMap(       p ) end,
	PartyMenuBtnLeave         = function( p ) UnitMenu.OnReactionMuiPartyMenuLeave(         p ) end,
	PartyMenuBtnClose         = function( p ) UnitMenu.OnReactionMuiPartyMenuClose(         p ) end,
	PartyMenuBtnLootScheme    = function( p ) UnitMenu.OnReactionMuiPartyMenuLootScheme(    p ) end,
	PartyMenuBtnLootQuality   = function( p ) UnitMenu.OnReactionMuiPartyMenuLootQuality(   p ) end,
	PartyMenuBtnFormRaid      = function( p ) UnitMenu.OnReactionMuiPartyMenuFormRaid(      p ) end,
	PartyMenuBtnFormSmallRaid = function( p ) UnitMenu.OnReactionMuiPartyMenuFormSmallRaid( p ) end,
	PartyMenuBtnMoveToGroup   = function( p ) UnitMenu.OnReactionMuiPartyMenuMoveToGroup(   p ) end,
	PartyMenuBtnMakeAllHelpers = function( p )
		if p and p.active then Group.RaidMakeAllHelpers(); UnitMenu.HidePartyMenu() end
	end,
	PartyMenuBtnDisbandRaid   = function( p ) UnitMenu.OnReactionMuiPartyMenuDisbandRaid(   p ) end,
	PartyMenuBtnFrameConfig   = function( p ) UnitMenu.OnReactionMuiPartyMenuFrameConfig(   p ) end,
	PartyMenuBtnLeaveAdventure  = function( p ) UnitMenu.OnReactionMuiPartyMenuLeaveAdventure(  p ) end,
	PartyMenuBtnReturnAdventure = function( p ) UnitMenu.OnReactionMuiPartyMenuReturnAdventure( p ) end,
	PartyMenuBtnLSchemeFFA     = function( p ) UnitMenu.OnReactionMuiPartyMenuLSchemeFFA(     p ) end,
	PartyMenuBtnLSchemeGroup   = function( p ) UnitMenu.OnReactionMuiPartyMenuLSchemeGroup(   p ) end,
	PartyMenuBtnLSchemeMaster  = function( p ) UnitMenu.OnReactionMuiPartyMenuLSchemeMaster(  p ) end,
	PartyMenuBtnLQualJunk      = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualJunk(      p ) end,
	PartyMenuBtnLQualGoods     = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualGoods(     p ) end,
	PartyMenuBtnLQualCommon    = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualCommon(    p ) end,
	PartyMenuBtnLQualUncommon  = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualUncommon(  p ) end,
	PartyMenuBtnLQualRare      = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualRare(      p ) end,
	PartyMenuBtnLQualEpic      = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualEpic(      p ) end,
	PartyMenuBtnLQualLegendary = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualLegendary( p ) end,
	PartyMenuBtnLQualRelic     = function( p ) UnitMenu.OnReactionMuiPartyMenuLQualRelic(     p ) end,
}

function UnitMenu.OnReactionMuiMenuBtn( params )
	if not params or not params.sender then return end
	local h = MENU_BTN_DISPATCH[ params.sender ]
	if h then h( params ) end
end

function UnitMenu:Bind()
	UnitMenu.wtPartyMenu = mainForm:GetChildChecked( "PartyMenu", false )
	if UnitMenu.wtPartyMenu then
		UnitMenu.wtPartyMenuTitle = UnitMenu.wtPartyMenu:GetChildChecked( "PartyMenuTitle", false )
		UnitMenu.BindMenuButtons()
		UnitMenu.wtPartyMenu:SetBackgroundColor({ r = 0, g = 0, b = 0, a = 0.85 })
		UnitMenu.wtPartyMenu:Show(false)
	end
end

function UnitMenu:Register()
	self:RegisterMessage( "MUI_GROUP_FRAME_SWITCH", function() UnitMenu.HidePartyMenu() end )
	self:Listen( "EVENT_PICK_OBJECT", function( owner, params ) owner.OnMuiPickObjectCloseMenu( params ) end )
	self:Reaction( "mui_unit_lmb", UnitMenu.OnReactionMuiUnitLmb )
	self:Reaction( "mui_unit_rmb", UnitMenu.OnReactionMuiUnitRmb )
	self:Reaction( "mui_menu_btn", UnitMenu.OnReactionMuiMenuBtn )
end

function UnitMenu:Shutdown()
	UnitMenu.HidePartyMenu()
end
