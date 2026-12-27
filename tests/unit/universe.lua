-- SPDX-License-Identifier: GPL-3.0-or-later
local function testPlatePages( ok )
	local plates = E.Config.BuildOptionsFromContent().args.nameplates
	local pages = plates.args
	ok( plates.childGroups == "select" and pages.tab_types.childGroups == "select"
		and pages.tab_quests.args.npObjective and pages.tab_filters.args.npAuraList
		and pages.tab_threat.args.npThreat and pages.tab_presets.args.npActionUNDO
		and pages.tab_presets.args.npActionIMPORT and not pages.tab_general.args.npActionIMPORT,
		"nameplates expose the new pages and keep transfers off the main page" )
	for _, unit in ipairs( { "npEnemyNpc", "npNeutralNpc", "npFriendlyNpc", "npEnemyPlayer", "npFriendlyPlayer" } ) do
		local page = pages.tab_types.args["unit_" .. unit]
		ok( page.args[unit.."NameBackdropWidth"].type == "select" and page.args[unit.."CenterLongNames"].type == "toggle"
			and E.Config.schema.defaults[unit.."NameBackdropWidth"] == "text"
			and E.Config.schema.defaults[unit.."CenterLongNames"] == (unit == "npEnemyNpc"), unit.." name layout and defaults" )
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
	local decoded, payload = LibStub( "AceSerializer-3.0" ):Deserialize( E.Config.NpExportString() )
	assert( decoded )
	for key, row in pairs( E.Config.NpProfileFields() ) do
		local path = (row.kind == "color" and "colors." or "") .. row.key
		assert( fields[path] and payload.values[key] ~= nil, "missing or duplicate nameplate field: " .. path )
		fields[path] = nil
	end
	ok( count > 0 and not next( fields ), "all nameplate editors have distinct exported profile keys" )
end

local function testPlateActions( ok )
	local original = E.Config.ProfileActive()
	local temp = original .. " - test plate actions"
	assert( E.Config.ProfileSlotEmpty( temp ) and E.Config.ProfileSnapshot( temp ) and E.Config.ProfileActivate( temp ) )
	local ser = LibStub( "AceSerializer-3.0" )
	local width = E.Config.profile.groupRaidWidth
	E.Config.profile.npTexture, E.Config.profile.npBorder, E.Config.profile.npNameFont = "flat", 0, 13
	local applied, changed = E.Config.NpAction( "CONTRAST" )
	ok( applied and changed >= 3 and E.Config.profile.npTexture == "stripes" and E.Config.profile.npBorder == 2,
		"style applies a counted patch" )
	local same, count = E.Config.NpAction( "CONTRAST" )
	ok( same and count == 0 and not E.Config.NpImportString( "bad" ), "no-op and invalid actions keep previous undo" )
	E.Config.profile.npNameFont = 17
	E.Config.profile.groupRaidWidth = width + 1
	local undone, restored, skipped = E.Config.NpAction( "UNDO" )
	ok( undone and restored == changed-1 and skipped == 1 and E.Config.profile.npTexture == "flat"
		and E.Config.profile.npBorder == 0 and E.Config.profile.npNameFont == 17 and E.Config.profile.groupRaidWidth == width+1,
		"undo reverts a preset without clobbering later edits" )
	ok( not E.Config.NpAction( "UNDO" ) and not E.Config.NpAction( "UNKNOWN" ) and not E.Config.NpCopyType( "group" ),
		"undo is consumed, unsupported actions and sources are refused" )
	E.Config.profile.npEnemyNpcWidth, E.Config.profile.npEnemyNpcAuras = 163, false
	E.Config.profile.npNeutralNpcWidth, E.Config.profile.npFriendlyNpcAuras = 100, true
	local enabled = E.Config.profile.npFriendlyNpcEnabled
	E.Config.profile.npEnemyNpcNameBackdropWidth, E.Config.profile.npEnemyNpcCenterLongNames = "bar", true
	assert( E.Config.NpCopyType( "npEnemyNpc" ) )
	ok( E.Config.profile.npNeutralNpcWidth == 163 and not E.Config.profile.npFriendlyNpcAuras
		and E.Config.profile.npFriendlyNpcEnabled == enabled, "copy type applies only shared fields including false" )
	for _, prefix in ipairs( E.Nameplates.prefixes ) do
		assert( E.Config.profile[prefix.."NameBackdropWidth"] == "bar" and E.Config.profile[prefix.."CenterLongNames"] )
	end
	E.Config.profile.npEnemyNpcWidth = 160
	ok( E.Config.NpAction( "UNDO" ) and E.Config.profile.npNeutralNpcWidth == 100 and E.Config.profile.npFriendlyNpcAuras
		and E.Config.profile.npEnemyNpcWidth == 160, "undo of type copy never rewrites the source" )

	local names = E.Config.NpExportString()
	for _, prefix in ipairs( E.Nameplates.prefixes ) do
		local enemy = prefix == "npEnemyNpc"
		assert( E.Config.profile[prefix.."NameBackdropWidth"] == (enemy and "bar" or "text") )
		assert( E.Config.profile[prefix.."CenterLongNames"] == enemy )
		E.Config.profile[prefix.."NameBackdropWidth"] = enemy and "text" or "bar"
		E.Config.profile[prefix.."CenterLongNames"] = not enemy
	end
	applied, changed = E.Config.NpImportString( names )
	ok( applied and changed == 10 and E.Config.profile.npEnemyNpcCenterLongNames
		and not E.Config.profile.npFriendlyPlayerCenterLongNames, "five independent name layouts round-trip" )
	local invalid = { format="MUI-NP-1", values={ npEnemyNpcCenterLongNames=false, npEnemyNpcNameBackdropWidth="other" } }
	ok( not E.Config.NpImportString( ser:Serialize( invalid ) ) and E.Config.profile.npEnemyNpcCenterLongNames,
		"unknown name width rejects all changes" )
	local old = E.Formatting.DeepCopy( E.Config.profile.colors.npOutline )
	local oldList = E.Config.profile.npAuraList
	local payload = { format="MUI-NP-1", values={ npAuraList="Aspect of Defense, Battle ^Z Call",
		npOutline={ r=0.25, g=0.2, b=0.8, a=0.9 } } }
	local text = ser:Serialize( payload )
	local wrapped = "\n " .. text:sub(1,21) .. "\r\n" .. text:sub(22) .. "\n"
	ok( not E.Config.MuiProfileImportString( text ) and E.Config.profile.groupRaidWidth == width+1,
		"nameplates cannot replace a full profile through the general import" )
	ok( not E.Config.NpImportString( nil ) and not E.Config.NpImportString( 7 ) and not E.Config.NpImportString( text.."tail" )
		and not E.Config.NpImportString( ser:Serialize( payload, nil ) )
		and not E.Config.NpImportString( ser:Serialize( payload, nil, "third" ) )
		and not E.Config.NpImportString( ser:Serialize( payload, false ) )
		and not E.Config.NpImportString( text..text ), "only one complete nameplate payload is accepted" )
	payload.values.npOutline.other = "unexpected"
	ok( not E.Config.NpImportString( ser:Serialize( payload ) ) and E.Config.profile.npAuraList == oldList,
		"extra colour fields abort the whole import" )
	payload.values.npOutline.other = nil
	payload.extra = "unexpected"
	ok( not E.Config.NpImportString( ser:Serialize( payload ) ), "extra envelope fields rejected" )
	ok( E.Config.NpImportString( wrapped ) and E.Config.profile.npAuraList == payload.values.npAuraList
		and E.Config.profile.colors.npOutline.b == 0.8, "paste whitespace preserves embedded spaces and escaped carets" )
	E.Config.profile.colors.npOutline.b = 0.7
	undone, restored, skipped = E.Config.NpAction( "UNDO" )
	ok( undone and restored == 1 and skipped == 1 and E.Config.profile.npAuraList == oldList
		and E.Config.profile.colors.npOutline.b == 0.7, "an in-place colour edit survives undo of an import" )
	E.Config.profile.colors.npOutline = old
	assert( E.Config.NpImportString( wrapped ) )
	ok( E.Config.NpAction( "UNDO" ) and E.Config.profile.colors.npOutline.b == old.b and E.Config.profile.npAuraList == oldList,
		"untouched colour is restored from an independent snapshot" )

	for _, enabled in ipairs( { true, false } ) do
		E.Config.profile.npCutaway, E.Config.profile.colors.npCutaway.r = enabled, 0.25
		local exported = E.Config.NpExportString()
		E.Config.profile.npCutaway, E.Config.profile.colors.npCutaway.r = not enabled, 0.75
		applied, changed = E.Config.NpImportString( exported )
		ok( applied and changed == 2 and E.Config.profile.npCutaway == enabled and E.Config.profile.colors.npCutaway.r == 0.25
			and E.Config.profile.npCutawayEnabled == nil, "cutaway switch and colour round-trip independently" )
		undone, restored, skipped = E.Config.NpAction( "UNDO" )
		ok( undone and restored == 2 and skipped == 0 and E.Config.profile.npCutaway ~= enabled
			and E.Config.profile.colors.npCutaway.r == 0.75, "undo restores both cutaway values" )
	end
	local legacy = { format="MUI-NP-1", values={ npCutaway={ r=0, g=1, b=1, a=1 } } }
	ok( E.Config.NpImportString( ser:Serialize( legacy ) ) and E.Config.profile.npCutaway and E.Config.profile.colors.npCutaway.r == 0
		and E.Config.NpAction( "UNDO" ) and E.Config.profile.colors.npCutaway.r == 0.75,
		"legacy nameplate colour imports leave the switch untouched" )

	assert( E.Config.NpAction( "CONTRAST" ) )
	local full = E.Config.MuiProfileExportString()
	ok( E.Config.MuiProfileImportString( full ) and not E.Config.NpAction( "UNDO" ), "in-place profile replacement invalidates history" )
	assert( E.Config.NpAction( "MINIMAL" ) )
	assert( E.Config.ProfileActivate( original ) )
	ok( not E.Config.NpAction( "UNDO" ) and E.Config.profile.groupRaidWidth == width, "undo cannot cross to another profile" )
	assert( E.Config.ProfileActivate( temp ) )
	ok( not E.Config.NpAction( "UNDO" ) and E.Config.profile.npTexture == "flat"
		and E.Config.profile.npEnemyNpcNameBackdropWidth == "bar", "switching back does not revive stale undo" )
	assert( E.Config.ProfileActivate( original ) )
	E.Config.ProfileClear( temp )
end

local function testAboveHead( ok )
	local function group( fields )
		return "{$version=%3.45,$buffFormSettings={$buffGroups={%7={$aboveHeadButton=t," .. fields .. "}}}}"
	end
	local source = group( [=[$w=%3,$h=%2,$aboveHeadNotFriendMobsButton=f,$buffs={%2={$name=?Shield Wall,$useHighlightBuff=t,$highlightColor={$r=%0.5,$g=%0,$b=%1}},%6={$name=?A\,B},%7={$name=?Spell,$isSpell=t,$isBuff=f},%12={$name=?Ice},%15={$name=?Fire;Frost}}]=] )
	local plan = assert( E.Config.MuiUniversePreview( source ) )
	ok( plan.selected.plates == false and plan.plates.npAuraPerRow == 3 and plan.plates.npMaxDebuffs == 6
		and plan.plates.npNeutralNpcAuras == false and plan.plates.npEnemyNpcAuras == false,
		"sparse Universe above-head group retains both dimensions and non-friendly mob filter" )
	ok( plan.skipped == 3 and plan.plates.npAuraList == "Shield Wall=#8000FF, Ice",
		"spell-only or unrepresentable names are skipped and colours round to nearest byte" )
	local _, unchanged = E.Config.MuiUniverseChanges( plan )
	plan.selected.plates = true
	local merged, changed = E.Config.MuiUniverseChanges( plan )
	ok( unchanged == 0 and changed > 0 and merged.npAuraList == plan.plates.npAuraList
		and merged.groupRaidWidth == E.Config.profile.groupRaidWidth, "above-head import is opt-in and scoped" )
	plan = assert( E.Config.MuiUniversePreview( group( "$w=%8,$h=%2" ) ) )
	ok( plan.plates.npMaxDebuffs == 12 and plan.plates.npAuraList == nil, "clipped area and missing list leave names intact" )
	plan = assert( E.Config.MuiUniversePreview( group( "$w=%3,$buffs={%1={$name=?A;B}}" ) ) )
	ok( plan.plates.npAuraList == nil and plan.skipped == 1, "an unrepresentable list cannot clear existing names" )
	plan = assert( E.Config.MuiUniversePreview( group( "$buffs={}" ) ) )
	ok( plan.plates.npAuraList == "", "explicit empty aura list can clear names" )
	ok( not E.Config.MuiUniversePreview( group( "$w=%3,$buffs=f" ) )
		and not E.Config.MuiUniversePreview( group( "$w=%4,$h=$abc" ) )
		and not E.Config.MuiUniversePreview( "{$version=%3.45,$buffFormSettings={$buffGroups={$bad=t}}}" ),
		"malformed group dimensions, lists and keys rejected" )
end

-- Called from the harness with its real AceDB store and the active MUI profile.
return function( ok )
	testPlatePages( ok )
	local legacy = { version = 74, groupUseUniverseSize = true, groupUniverseWidth = 172, groupUniverseHeight = 46 }
	E.Config.MigrateSettings( legacy )
	ok( legacy.version == E.Config.CURRENT_SETTINGS_VERSION and legacy.groupPartyWidth == 172 and legacy.groupRaidWidth == 172
		and legacy.groupPartyHeight == 46 and legacy.groupRaidHeight == 46
		and legacy.groupUseUniverseSize == nil and legacy.groupUniverseWidth == nil, "active size preset becomes regular dimensions" )
	legacy = { version = 74, groupPartyWidth = 207, groupRaidWidth = 135, groupUniverseWidth = 237 }
	E.Config.MigrateSettings( legacy )
	ok( legacy.groupPartyWidth == 207 and legacy.groupRaidWidth == 135 and legacy.groupUniverseWidth == nil,
		"inactive preset preserves independent frame sizes" )
	legacy = { version = 74, groupUseUniverseSize = true }
	E.Config.MigrateSettings( legacy )
	ok( legacy.groupPartyWidth == 160 and legacy.groupRaidHeight == 50, "stripped preset defaults restored" )

	local file = assert( io.open( "tests/fixtures/universe-3.45.txt" ) )
	local input = file:read( "*a" )
	file:close()
	local before, profile, active = E.Formatting.DeepCopy( E.Config.profile ), E.Config.profile, E.Config.ProfileActive()
	local plan = assert( E.Config.MuiUniversePreview( input ) )
	ok( #input > 4096 and plan.version == 3.45 and plan.layout.groupRaidWidth == 160
		and plan.layout.groupPartyHeight == 50 and plan.indicators.groupFrameDetails and not plan.indicators.groupFrameHP
		and plan.distance.groupFrameArrow and plan.distance.groupFrameRange == 0,
		"AOUIEditor Universe export parses complete raid options" )
	ok( #plan.auras.groupAuraList == 8 and plan.auras.groupAuraList[1] == "Aspect of Defense"
		and plan.auras.groupAuraDispel and plan.auras.groupAuraSize == 20
		and plan.clicks.groupClickLeft == "select" and plan.clicks.groupClickRight == "menu"
		and plan.clicks.groupClickRightAlt == "disabled" and plan.selected.clicks == false and plan.bindingsOff,
		"ordered WString auras and opt-in binds" )
	ok( E.Config.profile.groupRaidWidth == before.groupRaidWidth and profile == E.Config.profile and E.Config.ProfileActive() == active,
		"preview never mutates the current profile" )
	ok(plan.selected.plates == false and plan.plates.npDebuffSize == 32 and plan.plates.npShowDebuffs
		and plan.plates.npAuraList:find("Aspect of Defense", 1, true), "Universe above-head group is limited and opt-in")
	do
		local export = E.Config.NpExportString()
		local ser = LibStub("AceSerializer-3.0")
		local success, data = ser:Deserialize(export)
		ok(success and data.values.npEnemyNpcWidth and data.values.npOutline and not data.values.groupRaidWidth,
			"nameplate export is scoped to its own fields")
		local old = E.Config.profile.npCastTimer
		E.Config.profile.npCastTimer = not old
		data.values.npEnemyNpcWidth = 10000
		ok(not E.Config.NpImportString(ser:Serialize(data)) and E.Config.profile.npCastTimer ~= old, "bad plate geometry rejects entire import")
		data.values.groupRaidWidth = 135
		data.values.npEnemyNpcWidth = 110
		ok(not E.Config.NpImportString(ser:Serialize(data)), "plate import rejects unrelated keys")
		ok(E.Config.NpImportString(export) and E.Config.profile.npCastTimer == old and E.Config.profile.groupRaidWidth == before.groupRaidWidth,
			"plate profile round trip preserves other settings")
	end
	plan.selected = {}
	local saved = E.Config.ProfileSnapshot
	local attempts = 0
	E.Config.ProfileSnapshot = function() attempts = attempts + 1; return false end
	ok( not E.Config.MuiUniverseApply( plan ) and attempts == 0, "empty selection does not create a backup" )
	plan.selected.layout = true
	ok( not E.Config.MuiUniverseApply( plan ) and attempts == 1 and E.Config.profile.groupRaidWidth == before.groupRaidWidth,
		"failed backup prevents apply" )
	E.Config.ProfileSnapshot = saved
	plan.active = "stale"
	ok( not E.Config.MuiUniverseApply( plan ), "stale profile is rejected" )
	plan.active = active
	local first = active .. " - " .. L.UNI_BACKUP
	assert( E.Config.ProfileSnapshot( first ) )
	local applied, backup = E.Config.MuiUniverseApply( plan )
	ok( applied and backup == first .. " 2" and not E.Config.ProfileSlotEmpty( backup )
		and E.Config.profile == profile and E.Config.ProfileActive() == active and E.Config.profile.groupRaidWidth == 160
		and E.Config.profile.groupFrameShard == before.groupFrameShard and E.Config.profile.groupAuraSize == before.groupAuraSize
		and E.Config.profile.useStockRaid == before.useStockRaid and E.Config.profile.tickMs == before.tickMs,
		"only selected fields change, name collision keeps both backups" )
	ok( not E.Config.MuiUniverseApply( plan ) and not E.Config.MuiUniverseApply( { profile = E.Config.profile, active = active,
		selected = { layout = true }, layout = plan.layout } ), "duplicate and no-change applies are ignored" )
	ok( E.Config.ProfileCopyFrom( backup, active ) and E.Config.profile.groupRaidWidth == before.groupRaidWidth
		and E.Config.profile.groupPartyWidth == before.groupPartyWidth, "copying the snapshot back restores dimensions" )
	E.Config.ProfileClear( first )
	E.Config.ProfileClear( backup )

	local prefix = "{$version=%3.45,$raidFormSettings={"
	local tricky = [=[{$name=?Test\,\}\=\\,$version=%3.45,$raidFormSettings={$raidWidthText=$999,$raidHeightText=$1,$raidBuffs={$customBuffs={%2={$name=?A\,B,$useHighlightBuff=t,$highlightColor={$r=%0.3,$g=%1,$b=%0}},%3={$name=$A\,B}}}}}]=]
	plan = assert( E.Config.MuiUniversePreview( tricky ) )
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
		ok( not E.Config.MuiUniversePreview( bad ), "malformed or unsupported Universe input refused" )
	end
	local options = E.Config.BuildOptionsFromContent().args.unitframes.args
	local group = options.tab_group.args
	ok( group.layout.args.groupPartyWidth and group.layout.args.groupRaidHeight and group.distance.args.groupFrameRange
		and group.auras.args.groupAuraList and group.indicators.args.groupFrameDetails and not group.layout.args.groupUseUniverseSize,
		"stable group path leads to four targeted pages without universe-specific controls" )
	ok( not group.indicators.args.groupFrameTarget.hidden, "target highlight stays accessible without details" )
	local key = E.Config.profile.groupClickLeft
	local field = options.tab_groupclicks.args.groupClickLeftName
	E.Config.profile.groupClickLeft = "menu"
	local hidden = field.hidden()
	E.Config.profile.groupClickLeft = "spell"
	ok( hidden and not field.hidden(), "click name is conditional on the active action" )
	E.Config.profile.groupClickLeft = key
	testPlateActions( ok )
	testAboveHead( ok )
end
