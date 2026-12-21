-- SPDX-License-Identifier: GPL-3.0-or-later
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
	if not muiTest then return end
	for _, key in ipairs( keys ) do
		if muiTest[ key ] then active[ #active + 1 ] = key end
	end
end

local units = { player = 1, target = 2, pet = 3, tot = 4 }
local classes = { "BARD", "MAGE", "DRUID", "PRIEST" }
local groups = { { buffsofinterest = true }, { magics = true }, {}, { controls = true },
	{ Food = true }, { movementimpairing = true } }

function muiTestPercent( now, phase )
	return math.floor( 62 + 35 * math.sin( now / 1800 + phase * 1.7 ) )
end

-- Reuse the spellbook textures already resolved by CastIcon. No spell, unit
-- or buff API ever receives a synthetic identifier.
function muiTestIcon( i )
	if not icons then
		icons = {}
		for _, texture in pairs( castIconByName ) do
			icons[ #icons + 1 ] = texture
			if #icons == 16 then break end
		end
		if #icons == 0 then
			local button = wtPartyGroup:GetChildChecked( "GroupToolButton", false )
			for _, name in ipairs( { "Ready", "Consumables" } ) do
				local child = button and button:GetChildUnchecked( name, false )
				if child then icons[ #icons + 1 ] = child:GetBackgroundTexture() end
			end
		end
	end
	if #icons > 0 then return icons[ (i - 1) % #icons + 1 ] end
end

function muiTestEffects( out, now, phase, count, names )
	out.nextExpiry = math.huge
	for i = 1, count do
		local item = out[ i ]
		if not item then
			local n = (i - 1) % #groups + 1
			local entry = names and names[ i ]
			local label = type( entry ) == "table" and entry.name or entry
			if type( label ) ~= "string" then label = L.TEST_EFFECTS[ n ] end
			item = { id = "preview" .. i, _index = i, texture = muiTestIcon( i + phase ),
				isPositive = i % 2 == 1, groups = groups[ n ], name = userMods.ToWString( label ),
				casterId = (entry or i % 4 ~= 0) and roleUnit.player or false,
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
	local hp = health( muiTestPercent( now, i ), i < 3 and 12 or 0 )
	local width = liveBarW( bar )
	local cls = classes[ i ]
	setFrameName( name, L.TEST_NAMES[ i ] .. (settings.showLevel and " 115" or ""), partyClassCssName( cls ) )
	refreshBar( bar, fill, text, hp, hpFillColor( hp, false, partyClassColor( cls ) ), width, i < 3 )
	refreshAbsorb( absorb, fill, hp, width )
	root:Show( true )
	assertReactorLocked( name )
end

local function drawUnit( key, now, full )
	if full then
		refreshPortrait( key, roleUnit.player )
		if key == "target" then refreshTargetInfoLine() end
	end
	if key == "player" then
		paintUnit( key, now, wtPlayerGroup, wtPlayerName, wtPlayerHPBar, wtPlayerHPFill, wtPlayerHPText, wtPlayerHPAbsorb )
		refreshPlayerResolveBar()
	elseif key == "target" then
		paintUnit( key, now, wtTargetGroup, wtTargetName, wtTargetHPBar, wtTargetHPFill, wtTargetHPText, wtTargetHPAbsorb )
		refreshBar( wtTargetMPBar, wtTargetMPFill, wtTargetMPText, health( muiTestPercent( now, 5 ), 0 ), settings.colors.mpMana )
		wtTargetMPBar:Show( true )
	elseif key == "pet" then
		paintUnit( key, now, wtPetGroup, wtPetName, wtPetHPBar, wtPetHPFill, wtPetHPText, wtPetHPAbsorb )
	else
		paintUnit( key, now, wtToTGroup, wtToTName, wtToTHPBar, wtToTHPFill, wtToTHPText, wtToTHPAbsorb )
		testBuffSlots( wtToTBuffs, muiTest.tot, now, 3, full )
	end
end

local function drawBuffs( key, now, full )
	local state = muiTest[ key ]
	state.player, state.target = state.player or {}, state.target or {}
	testBuffSlots( wtPlayerBuffs, state.player, now, 1, full )
	testBuffSlots( wtTargetBuffs, state.target, now, 2, full )
	if not full then return end
	wtPlayerBuffsFrame:Show( true )
	wtTargetBuffsFrame:Show( true )
	assertReactorLocked( wtPlayerBuffsFrame )
	assertReactorLocked( wtTargetBuffsFrame )
end

local function drawGroup( key, now, full )
	if full then
		refreshParty()
		refreshRaid()
	else
		groupToolsTestTick( key, now )
	end
end

local function drawData( key, now, full )
	testDataBar( key, now, full )
end

local render = {
	player = drawUnit, target = drawUnit, pet = drawUnit, tot = drawUnit,
	party = drawGroup, raid = drawGroup, buffs = drawBuffs,
	exp = drawData, rep = drawData, spark = drawData,
	auras = function( _, now, full ) testAuraBars( now, full ) end,
	cast = function( _, now, full ) testCastBars( now, full ) end,
	class = function() refreshClassBar() end,
	bard = function() refreshBardBuffs(); tickBardBuffs() end,
	nameplates = function( _, now, full ) testNameplates( now, full ) end,
}
local periods = { party = 100, raid = 40, cast = 100, buffs = 400, auras = 400, bard = 500, nameplates = 250 }
local function paint( key, now, full )
	local state = muiTest[ key ]
	state.next = now + (periods[ key ] or 250)
	render[ key ]( key, now, full )
end

function OnReactionMuiTestExit( params )
	if muiTest and params and params.active then muiTestStop() end
end

local function updateBadge()
	if muiTest and not uiHidden and not badge then
		badge = mainForm:GetChildChecked( "TestModeExit", false )
		badge:SetVal( "button_label", userMods.ToWString( L.TEST_EXIT ) )
		badge:SetBackgroundColor( { r = 0.06, g = 0.08, b = 0.12, a = 0.96 } )
	end
	if badge then badge:Show( muiTest ~= nil and not uiHidden ) end
end

function muiTestHide()
	updateBadge()
	if muiTest.auras then wtPlayerAuraBars:Show( false ); wtTargetAuraBars:Show( false ) end
	if muiTest.nameplates then testNameplatesHide() end
end

function muiTestRefresh( refreshedFrames )
	if not muiTest or uiHidden then return end
	local now = common.GetAbsTimeMs()
	for _, key in ipairs( keys ) do
		if muiTest[ key ] and not (refreshedFrames and (key == "party" or key == "raid")) then
			paint( key, now, true )
		end
	end
	updateBadge()
end

local function restore( old, resetting )
	if old.nameplates then testNameplatesHide() end
	if old.cast then testCastEnd( resetting ) end
	if old.auras then testAuraEnd( resetting ) end
	if old.buffs or old.tot then testBuffEnd( old ) end
	if old.party or old.raid then groupToolsTestEnd() end
	for key in pairs( units ) do
		if old[ key ] then clearPortrait( key ); clearPortrait3D( key ) end
	end
	if resetting or uiHidden then return end
	if old.party or old.raid then refreshParty(); refreshRaid() end
	if old.player or old.buffs then refreshPlayer() end
	if old.buffs and settings.showPlayer == false and not (muiTest and muiTest.player) then
		updateLiveStrip( wtPlayerBuffsFrame, wtPlayerBuffs, roleUnit.player, settings.showPlayerBuffs, BUFF_MODE_SPLIT )
	end
	if old.target or old.buffs then refreshTarget() end
	if old.tot then refreshToT() end
	if old.pet then refreshPet() end
	if old.class then refreshClassBar() end
	if old.bard then refreshBardBuffs(); tickBardBuffs() end
	if old.exp or old.rep or old.spark then rebindDataBars() end
end

function muiTestStop( resetting, key )
	if not muiTest then return end
	local old = muiTest
	if key then
		old = { [ key ] = muiTest[ key ] }
		muiTest[ key ] = nil
	end
	if not key or not next( muiTest ) then muiTest, icons = nil, nil end
	indexActive()
	restore( old, resetting )
	updateBadge()
	muiTestOptionsChanged()
end

function muiTestRosterChanged()
	if muiTest and (muiTest.party or muiTest.raid) and (group.IsExist() or raid.IsExist()) then
		muiTestStop( false, muiTest.party and "party" or "raid" )
	end
end

local function available()
	local id = roleUnit.player
	return not uiHidden and avatar.IsExist() and id and object.IsExist( id ) and not object.IsInCombat( id )
end

function muiTestCommand( key )
	if key == "off" then muiTestStop(); return end
	if not render[ key ] then
		local labels = {}
		for _, k in ipairs( keys ) do labels[ #labels + 1 ] = muiTest and muiTest[ k ] and ("[" .. k .. "]") or k end
		chatSay( "notice", L.TEST_LIST .. table.concat( labels, " " ) .. " off" )
		return
	end
	if muiTest and muiTest[ key ] then muiTestStop( false, key ); return end
	if not available() then chatSay( "notice", L.TEST_UNAVAILABLE ); return end
	if key == "party" or key == "raid" then
		if group.IsExist() or raid.IsExist() then chatSay( "notice", L.TEST_SOLO ); return end
		if muiTest then muiTest[ key == "party" and "raid" or "party" ] = nil end
	end
	hidePartyMenu()
	hideBuffTooltipInstant()
	hideClassBarTooltip()
	muiTest = muiTest or {}
	muiTest[ key ] = {}
	indexActive()
	paint( key, common.GetAbsTimeMs(), true )
	updateBadge()
	muiTestOptionsChanged()
end

-- Work on one due renderer per frame. Only the active session pays this cost.
function muiTestTick( now )
	if now >= nextCheck then
		nextCheck = now + 250
		if not available() then muiTestStop(); return end
		muiTestRosterChanged()
		if not muiTest then return end
	end
	for _ = 1, #active do
		cursor = cursor % #active + 1
		local key = active[ cursor ]
		if now >= muiTest[ key ].next then paint( key, now, false ); return end
	end
end
