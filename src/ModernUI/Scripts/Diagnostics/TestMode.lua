-- SPDX-License-Identifier: GPL-3.0-or-later

local AuraBars = E.AuraBars
local Auras = E.Auras
local Bars = E.Bars
local Cast = E.Cast
local ClassBar = E.ClassBar
local Config = E.Config
local Formatting = E.Formatting
local Group = E.Group
local NP = E.Nameplates
local Player = E.Player
local Portraits = E.Portraits
local Target = E.Target
local TestMode = E.TestMode
local UnitEvents = E.UnitEvents
local Visibility = E.Visibility
local Widgets = E.Widgets

-- Preview data belongs to a session, never to the profile or the unit roster.
-- Each renderer owns its widgets. Removing the session entry before repainting
-- lets normal refreshes resume from the current world, even after a target swap.
local keys = { "party", "raid", "player", "target", "pet", "tot", "cast", "buffs",
	"auras", "class", "bard", "exp", "rep", "spark", "nameplates" }
local badge, icons
local cursor, nextCheck = 0, 0
local active = {}
local function indexActive()
	active, cursor = {}, 0
	if not TestMode.active then return end
	for _, key in ipairs( keys ) do
		if TestMode.active[ key ] then active[ #active + 1 ] = key end
	end
end

local units = { player = 1, target = 2, pet = 3, tot = 4 }
local classes = { "BARD", "MAGE", "DRUID", "PRIEST" }
local groups = { { buffsofinterest = true }, { magics = true }, {}, { controls = true },
	{ Food = true }, { movementimpairing = true } }

function TestMode.MuiTestPercent( now, phase )
	return math.floor( 62 + 35 * math.sin( now / 1800 + phase * 1.7 ) )
end

-- Reuse the spellbook textures already resolved by CastIcon. No spell, unit
-- or buff API ever receives a synthetic identifier.
function TestMode.MuiTestIcon( i )
	if not icons then
		icons = {}
		for _, texture in pairs( Cast.castIconByName ) do
			icons[ #icons + 1 ] = texture
			if #icons == 16 then break end
		end
		if #icons == 0 then
			local button = Group.wtPartyGroup:GetChildChecked( "GroupToolButton", false )
			for _, name in ipairs( { "Ready", "Consumables" } ) do
				local child = button and button:GetChildUnchecked( name, false )
				if child then icons[ #icons + 1 ] = child:GetBackgroundTexture() end
			end
		end
	end
	if #icons > 0 then return icons[ (i - 1) % #icons + 1 ] end
end

function TestMode.MuiTestEffects( out, now, phase, count, names )
	out.nextExpiry = math.huge
	for i = 1, count do
		local item = out[ i ]
		if not item then
			local n = (i - 1) % #groups + 1
			local entry = names and names[ i ]
			local label = type( entry ) == "table" and entry.name or entry
			if type( label ) ~= "string" then label = L.TEST_EFFECTS[ n ] end
			item = { id = "preview" .. i, _index = i, texture = TestMode.MuiTestIcon( i + phase ),
				isPositive = i % 2 == 1, groups = groups[ n ], name = userMods.ToWString( label ),
				casterId = (entry or i % 4 ~= 0) and UnitEvents.roleUnit.player or false,
				durationMs = 7000 + (i % 7) * 3000, stackCount = i % 3 == 2 and 3 or 1 }
			out[ i ] = item
		end
		item.remainingMs = item.durationMs - (now + phase * 1177 + i * 2831) % item.durationMs
		item._expiresAt = now + item.remainingMs
		if item._expiresAt < out.nextExpiry then out.nextExpiry = item._expiresAt end
	end
	return out
end

local function health( pct, shield )
	return { value = pct * 12500, limit = 1250000, valuePercents = pct,
		additionalValue = shield * 12500, additionalPercents = shield }
end

local function paintUnit( key, now, root, name, bar, fill, text, absorb )
	local i = units[ key ]
	local hp = health( TestMode.MuiTestPercent( now, i ), i < 3 and 12 or 0 )
	local width = Bars.LiveBarW( bar )
	local cls = classes[ i ]
	Bars.SetFrameName( name, L.TEST_NAMES[ i ] .. (Config.profile.showLevel and " 115" or ""), Group.PartyClassCssName( cls ) )
	Bars.RefreshBar( bar, fill, text, hp, Bars.HpFillColor( hp, false, Group.PartyClassColor( cls ) ), width, i < 3 )
	Bars.RefreshAbsorb( absorb, fill, hp, width )
	root:Show( true )
	Widgets.AssertReactorLocked( name )
end

local function drawUnit( key, now, full )
	if full then
		Portraits.RefreshPortrait( key, UnitEvents.roleUnit.player )
		if key == "target" then Target.RefreshTargetInfoLine() end
	end
	if key == "player" then
		paintUnit( key, now, Player.wtPlayerGroup, Player.wtPlayerName, Player.wtPlayerHPBar, Player.wtPlayerHPFill, Player.wtPlayerHPText, Player.wtPlayerHPAbsorb )
		Player.RefreshPlayerResolveBar()
	elseif key == "target" then
		paintUnit( key, now, Target.wtTargetGroup, Target.wtTargetName, Target.wtTargetHPBar, Target.wtTargetHPFill, Target.wtTargetHPText, Target.wtTargetHPAbsorb )
		Bars.RefreshBar( Target.wtTargetMPBar, Target.wtTargetMPFill, Target.wtTargetMPText, health( TestMode.MuiTestPercent( now, 5 ), 0 ), Config.profile.colors.mpMana )
		Target.wtTargetMPBar:Show( true )
	elseif key == "pet" then
		paintUnit( key, now, Target.wtPetGroup, Target.wtPetName, Target.wtPetHPBar, Target.wtPetHPFill, Target.wtPetHPText, Target.wtPetHPAbsorb )
	else
		paintUnit( key, now, Target.wtToTGroup, Target.wtToTName, Target.wtToTHPBar, Target.wtToTHPFill, Target.wtToTHPText, Target.wtToTHPAbsorb )
		Auras.TestBuffSlots( Target.wtToTBuffs, TestMode.active.tot, now, 3, full )
	end
end

local function drawBuffs( key, now, full )
	local state = TestMode.active[ key ]
	state.player, state.target = state.player or {}, state.target or {}
	Auras.TestBuffSlots( Player.wtPlayerBuffs, state.player, now, 1, full )
	Auras.TestBuffSlots( Target.wtTargetBuffs, state.target, now, 2, full )
	if not full then return end
	Player.wtPlayerBuffsFrame:Show( true )
	Target.wtTargetBuffsFrame:Show( true )
	Widgets.AssertReactorLocked( Player.wtPlayerBuffsFrame )
	Widgets.AssertReactorLocked( Target.wtTargetBuffsFrame )
end

local function drawGroup( key, now, full )
	if full then
		Group.RefreshParty()
		Group.RefreshRaid()
	else
		Group.GroupToolsTestTick( key, now )
	end
end

local function drawData( key, now, full )
	E.DataBars.TestDataBar( key, now, full )
end

local render = {
	player = drawUnit, target = drawUnit, pet = drawUnit, tot = drawUnit,
	party = drawGroup, raid = drawGroup, buffs = drawBuffs,
	exp = drawData, rep = drawData, spark = drawData,
	auras = function( _, now, full ) AuraBars.TestAuraBars( now, full ) end,
	cast = function( _, now, full ) Cast.TestCastBars( now, full ) end,
	class = function() ClassBar.RefreshClassBar() end,
	bard = function() ClassBar.RefreshBardBuffs(); ClassBar.TickBardBuffs() end,
	nameplates = function( _, now, full ) NP.TestNameplates( now, full ) end,
}
local periods = { party = 100, raid = 40, cast = 100, buffs = 400, auras = 400, bard = 500, nameplates = 250 }
local function paint( key, now, full )
	local state = TestMode.active[ key ]
	state.next = now + (periods[ key ] or 250)
	render[ key ]( key, now, full )
end

function TestMode.OnReactionMuiTestExit( params )
	if TestMode.active and params and params.active then TestMode.MuiTestStop() end
end

local function updateBadge()
	if TestMode.active and not Visibility.uiHidden and not badge then
		badge = mainForm:GetChildChecked( "TestModeExit", false )
		badge:SetVal( "button_label", userMods.ToWString( L.TEST_EXIT ) )
		badge:SetBackgroundColor( { r = 0.06, g = 0.08, b = 0.12, a = 0.96 } )
	end
	if badge then badge:Show( TestMode.active ~= nil and not Visibility.uiHidden ) end
end

function TestMode.MuiTestHide()
	updateBadge()
	if TestMode.active.auras then AuraBars.wtPlayerAuraBars:Show( false ); AuraBars.wtTargetAuraBars:Show( false ) end
	if TestMode.active.nameplates then NP.TestNameplatesHide() end
end

function TestMode.MuiTestRefresh( refreshedFrames )
	if not TestMode.active or Visibility.uiHidden then return end
	local now = common.GetAbsTimeMs()
	for _, key in ipairs( keys ) do
		if TestMode.active[ key ] and not (refreshedFrames and (key == "party" or key == "raid")) then
			paint( key, now, true )
		end
	end
	updateBadge()
end

local function restore( old, resetting )
	if old.nameplates then NP.TestNameplatesHide() end
	if old.cast then Cast.TestCastEnd( resetting ) end
	if old.auras then AuraBars.TestAuraEnd( resetting ) end
	if old.buffs or old.tot then Auras.TestBuffEnd( old ) end
	if old.party or old.raid then Group.GroupToolsTestEnd() end
	for key in pairs( units ) do
		if old[ key ] then Portraits.ClearPortrait( key ); Portraits.ClearPortrait3D( key ) end
	end
	if resetting or Visibility.uiHidden then return end
	if old.party or old.raid then Group.RefreshParty(); Group.RefreshRaid() end
	if old.player or old.buffs then Player.RefreshPlayer() end
	if old.buffs and Config.profile.showPlayer == false and not (TestMode.active and TestMode.active.player) then
		Auras.UpdateLiveStrip( Player.wtPlayerBuffsFrame, Player.wtPlayerBuffs, UnitEvents.roleUnit.player, Config.profile.showPlayerBuffs, Auras.BUFF_MODE_SPLIT )
	end
	if old.target or old.buffs then Target.RefreshTarget() end
	if old.tot then Target.RefreshToT() end
	if old.pet then Target.RefreshPet() end
	if old.class then ClassBar.RefreshClassBar() end
	if old.bard then ClassBar.RefreshBardBuffs(); ClassBar.TickBardBuffs() end
	if old.exp or old.rep or old.spark then E.DataBars.RebindDataBars() end
end

function TestMode.MuiTestStop( resetting, key )
	if not TestMode.active then return end
	local old = TestMode.active
	if key then
		old = { [ key ] = TestMode.active[ key ] }
		TestMode.active[ key ] = nil
	end
	if not key or not next( TestMode.active ) then TestMode.active, icons = nil, nil end
	indexActive()
	restore( old, resetting )
	if old.class then E:SendMessage( "MUI_CLASS_PREVIEW" ) end
	updateBadge()
	Config.MuiTestOptionsChanged()
end

function TestMode.MuiTestRosterChanged()
	if TestMode.active and (TestMode.active.party or TestMode.active.raid) and (group.IsExist() or raid.IsExist()) then
		TestMode.MuiTestStop( false, TestMode.active.party and "party" or "raid" )
	end
end

local function available()
	local id = UnitEvents.roleUnit.player
	return not Visibility.uiHidden and avatar.IsExist() and id and object.IsExist( id ) and not object.IsInCombat( id )
end

function TestMode.MuiTestCommand( key, class )
	if key == "off" then TestMode.MuiTestStop(); return end
	if not render[ key ] then
		local labels = {}
		for _, k in ipairs( keys ) do labels[ #labels + 1 ] = TestMode.active and TestMode.active[ k ] and ("[" .. k .. "]") or k end
		Formatting.ChatSay( "notice", L.TEST_LIST .. table.concat( labels, " " ) .. " off" )
		return
	end
	if TestMode.active and TestMode.active[ key ] then TestMode.MuiTestStop( false, key ); return end
	if not available() then Formatting.ChatSay( "notice", L.TEST_UNAVAILABLE ); return end
	if key == "party" or key == "raid" then
		if group.IsExist() or raid.IsExist() then Formatting.ChatSay( "notice", L.TEST_SOLO ); return end
		if TestMode.active then TestMode.active[ key == "party" and "raid" or "party" ] = nil end
	end
	E.UnitMenu.HidePartyMenu()
	Auras.HideBuffTooltipInstant()
	ClassBar.HideClassBarTooltip()
	TestMode.active = TestMode.active or {}
	TestMode.active[ key ] = { className = class }
	if key == "class" then E:SendMessage( "MUI_CLASS_PREVIEW" ) end
	indexActive()
	paint( key, common.GetAbsTimeMs(), true )
	updateBadge()
	Config.MuiTestOptionsChanged()
end

-- Work on one due renderer per frame. Only the active session pays this cost.
function TestMode.MuiTestTick( now )
	if now >= nextCheck then
		nextCheck = now + 250
		if not available() then TestMode.MuiTestStop(); return end
		TestMode.MuiTestRosterChanged()
		if not TestMode.active then return end
	end
	for _ = 1, #active do
		cursor = cursor % #active + 1
		local key = active[ cursor ]
		if now >= TestMode.active[ key ].next then paint( key, now, false ); return end
	end
end

function TestMode:Schedule( scheduler )
	scheduler:EveryFrame( function( now )
		if self.active then self.MuiTestTick( now ) end
	end )
end
