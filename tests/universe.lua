-- SPDX-License-Identifier: GPL-3.0-or-later
local function testPlatePages( ok )
	local plates = buildOptionsFromContent().args.nameplates
	local pages = plates.args
	ok( plates.childGroups == "select" and pages.tab_types.childGroups == "select"
		and pages.tab_quests.args.npObjective and pages.tab_filters.args.npAuraList
		and pages.tab_threat.args.npThreat and pages.tab_presets.args.npActionUNDO
		and pages.tab_presets.args.npActionIMPORT and not pages.tab_general.args.npActionIMPORT,
		"nameplates expose the new pages and keep transfers off the main page" )
	for _, unit in ipairs( { "npEnemyNpc", "npNeutralNpc", "npFriendlyNpc", "npEnemyPlayer", "npFriendlyPlayer" } ) do
		local page = pages.tab_types.args["unit_" .. unit]
		ok( page and page.args[unit .. "Copy"] and page.args[unit .. "Width"].step == 1,
			unit .. " exposes copy and displays imported widths at pixel precision" )
	end
	local fields, count = {}, 0
	local function collect( group )
		for key, node in pairs( group.args ) do
			if node.type == "group" then
				collect( node )
			elseif node.type ~= "execute" then
				local path = (node.type == "color" and "colors." or "") .. key
				assert( not fields[path], "duplicate editor: " .. path )
				fields[path], count = true, count + 1
			end
		end
	end
	collect( plates )
	local decoded, payload = LibStub( "AceSerializer-3.0" ):Deserialize( npExportString() )
	assert( decoded )
	for key, row in pairs( npProfileFields() ) do
		local path = (row.kind == "color" and "colors." or "") .. row.key
		assert( fields[path] and payload.values[key] ~= nil, "missing or duplicate nameplate field: " .. path )
		fields[path] = nil
	end
	ok( count > 0 and not next( fields ), "all nameplate editors have distinct exported profile keys" )
end

local function testPlateActions( ok )
	local original = profileActive()
	local temp = original .. " - test plate actions"
	assert( profileSlotEmpty( temp ) and profileSnapshot( temp ) and profileActivate( temp ) )
	local ser = LibStub( "AceSerializer-3.0" )
	local width = settings.groupRaidWidth
	settings.npTexture, settings.npBorder, settings.npNameFont = "flat", 0, 13
	local applied, changed = npAction( "CONTRAST" )
	ok( applied and changed >= 3 and settings.npTexture == "stripes" and settings.npBorder == 2,
		"style applies a counted patch" )
	local same, count = npAction( "CONTRAST" )
	ok( same and count == 0 and not npImportString( "bad" ), "no-op and invalid actions keep previous undo" )
	settings.npNameFont = 17
	settings.groupRaidWidth = width + 1
	local undone, restored, skipped = npAction( "UNDO" )
	ok( undone and restored == changed-1 and skipped == 1 and settings.npTexture == "flat"
		and settings.npBorder == 0 and settings.npNameFont == 17 and settings.groupRaidWidth == width+1,
		"undo reverts a preset without clobbering later edits" )
	ok( not npAction( "UNDO" ) and not npAction( "UNKNOWN" ) and not npCopyType( "group" ),
		"undo is consumed, unsupported actions and sources are refused" )
	settings.npEnemyNpcWidth, settings.npEnemyNpcAuras = 163, false
	settings.npNeutralNpcWidth, settings.npFriendlyNpcAuras = 100, true
	local enabled = settings.npFriendlyNpcEnabled
	assert( npCopyType( "npEnemyNpc" ) )
	ok( settings.npNeutralNpcWidth == 163 and not settings.npFriendlyNpcAuras
		and settings.npFriendlyNpcEnabled == enabled, "copy type applies only shared fields including false" )
	settings.npEnemyNpcWidth = 160
	ok( npAction( "UNDO" ) and settings.npNeutralNpcWidth == 100 and settings.npFriendlyNpcAuras
		and settings.npEnemyNpcWidth == 160, "undo of type copy never rewrites the source" )

	local old = deepCopy( settings.colors.npOutline )
	local oldList = settings.npAuraList
	local payload = { format="MUI-NP-1", values={ npAuraList="Aspect of Defense, Battle ^Z Call",
		npOutline={ r=0.25, g=0.2, b=0.8, a=0.9 } } }
	local text = ser:Serialize( payload )
	local wrapped = "\n " .. text:sub(1,21) .. "\r\n" .. text:sub(22) .. "\n"
	ok( not muiProfileImportString( text ) and settings.groupRaidWidth == width+1,
		"nameplates cannot replace a full profile through the general import" )
	ok( not npImportString( nil ) and not npImportString( 7 ) and not npImportString( text.."tail" )
		and not npImportString( ser:Serialize( payload, nil ) )
		and not npImportString( ser:Serialize( payload, nil, "third" ) )
		and not npImportString( ser:Serialize( payload, false ) )
		and not npImportString( text..text ), "only one complete nameplate payload is accepted" )
	payload.values.npOutline.other = "unexpected"
	ok( not npImportString( ser:Serialize( payload ) ) and settings.npAuraList == oldList,
		"extra colour fields abort the whole import" )
	payload.values.npOutline.other = nil
	payload.extra = "unexpected"
	ok( not npImportString( ser:Serialize( payload ) ), "extra envelope fields rejected" )
	ok( npImportString( wrapped ) and settings.npAuraList == payload.values.npAuraList
		and settings.colors.npOutline.b == 0.8, "paste whitespace preserves embedded spaces and escaped carets" )
	settings.colors.npOutline.b = 0.7
	undone, restored, skipped = npAction( "UNDO" )
	ok( undone and restored == 1 and skipped == 1 and settings.npAuraList == oldList
		and settings.colors.npOutline.b == 0.7, "an in-place colour edit survives undo of an import" )
	settings.colors.npOutline = old
	assert( npImportString( wrapped ) )
	ok( npAction( "UNDO" ) and settings.colors.npOutline.b == old.b and settings.npAuraList == oldList,
		"untouched colour is restored from an independent snapshot" )

	for _, enabled in ipairs( { true, false } ) do
		settings.npCutaway, settings.colors.npCutaway.r = enabled, 0.25
		local exported = npExportString()
		settings.npCutaway, settings.colors.npCutaway.r = not enabled, 0.75
		applied, changed = npImportString( exported )
		ok( applied and changed == 2 and settings.npCutaway == enabled and settings.colors.npCutaway.r == 0.25
			and settings.npCutawayEnabled == nil, "cutaway switch and colour round-trip independently" )
		undone, restored, skipped = npAction( "UNDO" )
		ok( undone and restored == 2 and skipped == 0 and settings.npCutaway ~= enabled
			and settings.colors.npCutaway.r == 0.75, "undo restores both cutaway values" )
	end
	local legacy = { format="MUI-NP-1", values={ npCutaway={ r=0, g=1, b=1, a=1 } } }
	ok( npImportString( ser:Serialize( legacy ) ) and settings.npCutaway and settings.colors.npCutaway.r == 0
		and npAction( "UNDO" ) and settings.colors.npCutaway.r == 0.75,
		"legacy nameplate colour imports leave the switch untouched" )

	assert( npAction( "CONTRAST" ) )
	local full = muiProfileExportString()
	ok( muiProfileImportString( full ) and not npAction( "UNDO" ), "in-place profile replacement invalidates history" )
	assert( npAction( "MINIMAL" ) )
	assert( profileActivate( original ) )
	ok( not npAction( "UNDO" ) and settings.groupRaidWidth == width, "undo cannot cross to another profile" )
	assert( profileActivate( temp ) )
	ok( not npAction( "UNDO" ) and settings.npTexture == "flat", "switching back does not revive stale undo" )
	assert( profileActivate( original ) )
	profileClear( temp )
end

local function testAboveHead( ok )
	local function group( fields )
		return "{$version=%3.45,$buffFormSettings={$buffGroups={%7={$aboveHeadButton=t," .. fields .. "}}}}"
	end
	local source = group( [=[$w=%3,$h=%2,$aboveHeadNotFriendMobsButton=f,$buffs={%2={$name=?Shield Wall,$useHighlightBuff=t,$highlightColor={$r=%0.5,$g=%0,$b=%1}},%6={$name=?A\,B},%7={$name=?Spell,$isSpell=t,$isBuff=f},%12={$name=?Ice},%15={$name=?Fire;Frost}}]=] )
	local plan = assert( muiUniversePreview( source ) )
	ok( plan.selected.plates == false and plan.plates.npAuraPerRow == 3 and plan.plates.npMaxDebuffs == 6
		and plan.plates.npNeutralNpcAuras == false and plan.plates.npEnemyNpcAuras == false,
		"sparse Universe above-head group retains both dimensions and non-friendly mob filter" )
	ok( plan.skipped == 3 and plan.plates.npAuraList == "Shield Wall=#8000FF, Ice",
		"spell-only or unrepresentable names are skipped and colours round to nearest byte" )
	local _, unchanged = muiUniverseChanges( plan )
	plan.selected.plates = true
	local merged, changed = muiUniverseChanges( plan )
	ok( unchanged == 0 and changed > 0 and merged.npAuraList == plan.plates.npAuraList
		and merged.groupRaidWidth == settings.groupRaidWidth, "above-head import is opt-in and scoped" )
	plan = assert( muiUniversePreview( group( "$w=%8,$h=%2" ) ) )
	ok( plan.plates.npMaxDebuffs == 12 and plan.plates.npAuraList == nil, "clipped area and missing list leave names intact" )
	plan = assert( muiUniversePreview( group( "$w=%3,$buffs={%1={$name=?A;B}}" ) ) )
	ok( plan.plates.npAuraList == nil and plan.skipped == 1, "an unrepresentable list cannot clear existing names" )
	plan = assert( muiUniversePreview( group( "$buffs={}" ) ) )
	ok( plan.plates.npAuraList == "", "explicit empty aura list can clear names" )
	ok( not muiUniversePreview( group( "$w=%3,$buffs=f" ) )
		and not muiUniversePreview( group( "$w=%4,$h=$abc" ) )
		and not muiUniversePreview( "{$version=%3.45,$buffFormSettings={$buffGroups={$bad=t}}}" ),
		"malformed group dimensions, lists and keys rejected" )
end

-- Called from the harness with its real AceDB store and the active MUI profile.
return function( ok )
	testPlatePages( ok )
	local legacy = { version = 74, groupUseUniverseSize = true, groupUniverseWidth = 172, groupUniverseHeight = 46 }
	migrateSettings( legacy )
	ok( legacy.version == CURRENT_SETTINGS_VERSION and legacy.groupPartyWidth == 172 and legacy.groupRaidWidth == 172
		and legacy.groupPartyHeight == 46 and legacy.groupRaidHeight == 46
		and legacy.groupUseUniverseSize == nil and legacy.groupUniverseWidth == nil, "active size preset becomes regular dimensions" )
	legacy = { version = 74, groupPartyWidth = 207, groupRaidWidth = 135, groupUniverseWidth = 237 }
	migrateSettings( legacy )
	ok( legacy.groupPartyWidth == 207 and legacy.groupRaidWidth == 135 and legacy.groupUniverseWidth == nil,
		"inactive preset preserves independent frame sizes" )
	legacy = { version = 74, groupUseUniverseSize = true }
	migrateSettings( legacy )
	ok( legacy.groupPartyWidth == 160 and legacy.groupRaidHeight == 50, "stripped preset defaults restored" )

	local file = assert( io.open( "tests/fixtures/universe-3.45.txt" ) )
	local input = file:read( "*a" )
	file:close()
	local before, profile, active = deepCopy( settings ), settings, profileActive()
	local plan = assert( muiUniversePreview( input ) )
	ok( #input > 4096 and plan.version == 3.45 and plan.layout.groupRaidWidth == 160
		and plan.layout.groupPartyHeight == 50 and plan.indicators.groupFrameDetails and not plan.indicators.groupFrameHP
		and plan.distance.groupFrameArrow and plan.distance.groupFrameRange == 0,
		"AOUIEditor Universe export parses complete raid options" )
	ok( #plan.auras.groupAuraList == 8 and plan.auras.groupAuraList[1] == "Aspect of Defense"
		and plan.auras.groupAuraDispel and plan.auras.groupAuraSize == 20
		and plan.clicks.groupClickLeft == "select" and plan.clicks.groupClickRight == "menu"
		and plan.clicks.groupClickRightAlt == "disabled" and plan.selected.clicks == false and plan.bindingsOff,
		"ordered WString auras and opt-in binds" )
	ok( settings.groupRaidWidth == before.groupRaidWidth and profile == settings and profileActive() == active,
		"preview never mutates the current profile" )
	ok(plan.selected.plates == false and plan.plates.npDebuffSize == 32 and plan.plates.npShowDebuffs
		and plan.plates.npAuraList:find("Aspect of Defense", 1, true), "Universe above-head group is limited and opt-in")
	do
		local export = npExportString()
		local ser = LibStub("AceSerializer-3.0")
		local success, data = ser:Deserialize(export)
		ok(success and data.values.npEnemyNpcWidth and data.values.npOutline and not data.values.groupRaidWidth,
			"nameplate export is scoped to its own fields")
		local old = settings.npCastTimer
		settings.npCastTimer = not old
		data.values.npEnemyNpcWidth = 10000
		ok(not npImportString(ser:Serialize(data)) and settings.npCastTimer ~= old, "bad plate geometry rejects entire import")
		data.values.groupRaidWidth = 135
		data.values.npEnemyNpcWidth = 110
		ok(not npImportString(ser:Serialize(data)), "plate import rejects unrelated keys")
		ok(npImportString(export) and settings.npCastTimer == old and settings.groupRaidWidth == before.groupRaidWidth,
			"plate profile round trip preserves other settings")
	end
	plan.selected = {}
	local saved = profileSnapshot
	local attempts = 0
	profileSnapshot = function() attempts = attempts + 1; return false end
	ok( not muiUniverseApply( plan ) and attempts == 0, "empty selection does not create a backup" )
	plan.selected.layout = true
	ok( not muiUniverseApply( plan ) and attempts == 1 and settings.groupRaidWidth == before.groupRaidWidth,
		"failed backup prevents apply" )
	profileSnapshot = saved
	plan.active = "stale"
	ok( not muiUniverseApply( plan ), "stale profile is rejected" )
	plan.active = active
	local first = active .. " - " .. L.UNI_BACKUP
	assert( profileSnapshot( first ) )
	local applied, backup = muiUniverseApply( plan )
	ok( applied and backup == first .. " 2" and not profileSlotEmpty( backup )
		and settings == profile and profileActive() == active and settings.groupRaidWidth == 160
		and settings.groupFrameShard == before.groupFrameShard and settings.groupAuraSize == before.groupAuraSize
		and settings.useStockRaid == before.useStockRaid and settings.tickMs == before.tickMs,
		"only selected fields change, name collision keeps both backups" )
	ok( not muiUniverseApply( plan ) and not muiUniverseApply( { profile = settings, active = active,
		selected = { layout = true }, layout = plan.layout } ), "duplicate and no-change applies are ignored" )
	ok( profileCopyFrom( backup, active ) and settings.groupRaidWidth == before.groupRaidWidth
		and settings.groupPartyWidth == before.groupPartyWidth, "copying the snapshot back restores dimensions" )
	profileClear( first )
	profileClear( backup )

	local prefix = "{$version=%3.45,$raidFormSettings={"
	local tricky = [=[{$name=?Test\,\}\=\\,$version=%3.45,$raidFormSettings={$raidWidthText=$999,$raidHeightText=$1,$raidBuffs={$customBuffs={%2={$name=?A\,B,$useHighlightBuff=t,$highlightColor={$r=%0.3,$g=%1,$b=%0}},%3={$name=$A\,B}}}}}]=]
	plan = assert( muiUniversePreview( tricky ) )
	local list = plan.auras.groupAuraList
	ok( plan.source == "Test,}=\\" and #list == 1 and list[1].name == "A,B" and list[1].color.r == 0.3
		and list[1].color.a == 1 and plan.layout.groupPartyHeight == 36 and plan.layout.groupRaidHeight == 38
		and plan.layout.groupRaidWidth == 320 and plan.skipped == 1, "escapes, duplicate names, sparse indices, color and bounds" )
	for _, bad in ipairs( {
		"", input:sub( 1, -3 ), input .. "garbage", "{$version=%3.46,$raidFormSettings={$showArrowButton=t}}",
		prefix .. "$showArrowButton=t,$showArrowButton=f}}", prefix .. "$showManaButton=%0}}",
		prefix .. "$raidWidthText=%nan}}", prefix .. "$raidWidthText=$abc}}", prefix .. "$raidWidthText=$42,}}",
		prefix .. "$raidBuffs={$customBuffs={%1=$oops}}}}", prefix .. "$raidWidthText=$12\\q}}",
		prefix .. "$raidHeightText=$40,$notCode=$" .. string.rep( "x", 524288 ) .. "}}",
		prefix .. string.rep( "$x={", 25 ) .. string.rep( "}", 27 ), "{$version=%3.45,$castFormSettings={}}",
	} ) do
		ok( not muiUniversePreview( bad ), "malformed or unsupported Universe input refused" )
	end
	local options = buildOptionsFromContent().args.unitframes.args
	local group = options.tab_group.args
	ok( group.layout.args.groupPartyWidth and group.layout.args.groupRaidHeight and group.distance.args.groupFrameRange
		and group.auras.args.groupAuraList and group.indicators.args.groupFrameDetails and not group.layout.args.groupUseUniverseSize,
		"stable group path leads to four targeted pages without universe-specific controls" )
	ok( not group.indicators.args.groupFrameTarget.hidden, "target highlight stays accessible without details" )
	local key = settings.groupClickLeft
	local field = options.tab_groupclicks.args.groupClickLeftName
	settings.groupClickLeft = "menu"
	local hidden = field.hidden()
	settings.groupClickLeft = "spell"
	ok( hidden and not field.hidden(), "click name is conditional on the active action" )
	settings.groupClickLeft = key
	testPlateActions( ok )
	testAboveHead( ok )
end
