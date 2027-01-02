local ok, BASE, load = ...

------------------------------------------------------- inspect: the model
-- InspectModel.lua is the widget-free half of the inspect popup: a snapshot of
-- a unit's equipment and the comparison rows built from two of them.
do
	local saved = { avatar = avatar, unit = unit, itemLib = itemLib, common = common }
	local names = { "HELM", "MANTLE", "CLOAK", "ARMOR", "SHIRT", "GLOVES", "BRACERS", "BELT",
		"PANTS", "BOOTS", "NECKLACE", "EARRING1", "EARRING2", "RING1", "RING2", "MAINHAND",
		"OFFHAND", "RANGED", "TRINKET", "ARTIFACT1", "ARTIFACT2", "ARTIFACT3",
		"OFFENSIVERUNE1", "OFFENSIVERUNE2", "OFFENSIVERUNE3",
		"DEFENSIVERUNE1", "DEFENSIVERUNE2", "DEFENSIVERUNE3", "LIFESTYLEHEAD" }
	for i, n in ipairs( names ) do _G[ "DRESS_SLOT_" .. n ] = i - 1 end
	local qualities = { "JUNK", "GOODS", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY", "RELIC", "DRAGON" }
	for i, n in ipairs( qualities ) do _G[ "ITEM_QUALITY_" .. n ] = 100 + i end
	ITEM_CONT_EQUIPMENT = 7
	load(BASE .. "Modules/Inspect/InspectModel.lua")

	local W = userMods.ToWString
	-- item id -> what the engine knows about it
	local items = {
		[ 1 ] = { info = { name = W( "My helm" ), icon = "tex1", level = 60 }, q = ITEM_QUALITY_EPIC, gs = 500,
			bonus = {
				miscStats   = { power = { base = 100, enchants = 10, effective = 999 }, weaponSpeed = { base = 2 } },
				innateStats = { { sysName = "ENUM_InnateStats_Plain", name = W( "Mastery" ), base = 40 } },
				specStats   = { { name = W( "Crit" ), value = 30 } },
				resistances = { { sysName = "ENUM_EDIVINE", base = 5 }, { sysName = "RESISTANCE_PHYSICAL", base = 9 } },
			} },
		[ 2 ] = { info = { name = W( "My ring" ), icon = "tex2", level = 60 }, q = ITEM_QUALITY_RARE,
			bonus = { specStats = { { name = W( "Haste" ), value = 20 } } } },
		[ 3 ] = { info = { name = W( "Costume" ), icon = "tex3", level = 1 }, q = ITEM_QUALITY_JUNK,
			bonus = { miscStats = { stamina = { base = 7 } } } },
		[ 11 ] = { info = { name = W( "Their helm" ), icon = "tex11", level = 66 }, q = ITEM_QUALITY_DRAGON, gs = 650,
			bonus = {
				miscStats   = { power = { base = 150, effective = 0 } },
				specStats   = { { name = W( "Crit" ), value = 50 }, { name = W( "Haste" ), value = 5 } },
			} },
		[ 12 ] = { info = nil }, -- the engine has nothing for this id
		[ 21 ] = { rune = { level = 13 } }, [ 22 ] = { rune = { level = 12 } },
		[ 31 ] = { info = { name = W( "Art" ), level = 50 } },
		[ 32 ] = { info = { name = W( "Rented art" ), level = 50 }, temp = true },
	}
	local equip = {
		[ 42 ] = { [ DRESS_SLOT_HELM ] = 1, [ DRESS_SLOT_RING1 ] = 2, [ DRESS_SLOT_LIFESTYLEHEAD ] = 3,
			[ DRESS_SLOT_OFFENSIVERUNE1 ] = 21, [ DRESS_SLOT_DEFENSIVERUNE2 ] = 22,
			[ DRESS_SLOT_ARTIFACT1 ] = 31 },
		[ 77 ] = { [ DRESS_SLOT_HELM ] = 11, [ DRESS_SLOT_BOOTS ] = 12,
			[ DRESS_SLOT_OFFENSIVERUNE1 ] = 21, [ DRESS_SLOT_OFFENSIVERUNE2 ] = 21, [ DRESS_SLOT_OFFENSIVERUNE3 ] = 21,
			[ DRESS_SLOT_ARTIFACT2 ] = 32 },
	}
	local p2p = false
	avatar = { GetId = function() return 42 end,
		GetGearScoreInfo = function() return { currentValue = 9000 } end,
		GetInnateStats = function()
			return { [ 0 ] = { sysName = "ENUM_InnateStats_Plain", name = W( "Mastery" ), effective = 300 } }
		end }
	unit = { GetGearScore = function( id ) return id == 77 and 9500 or nil end,
		GetEquipmentItemIds = function( id ) return equip[ id ] end,
		GetFairyInfo = function( id )
			if id == 42 then return { isExist = true, rank = 2, powerBonus = 25 } end
			return { isExist = false }
		end }
	itemLib = {
		GetItemInfo = function( id ) return items[ id ] and items[ id ].info end,
		GetQuality = function( id ) return items[ id ] and items[ id ].q and { quality = items[ id ].q } end,
		GetGearScore = function( id ) return items[ id ] and items[ id ].gs end,
		GetBonus = function( id ) return items[ id ] and items[ id ].bonus end,
		GetRuneInfo = function( id ) return items[ id ] and items[ id ].rune end,
		GetTemporaryInfo = function( id ) return items[ id ] and items[ id ].temp and {} or nil end,
	}
	common = setmetatable( { IsOnPayToPlayShard = function() return p2p end }, { __index = saved.common } )

	local mine, theirs = E.Inspect.InspectSnapshot( 42 ), E.Inspect.InspectSnapshot( 77 )
	ok( mine.own and not theirs.own, "inspect snapshot: own flag" )
	ok( mine.gs == 9000 and theirs.gs == 9500, "inspect snapshot: gear score, own from avatar, foreign from unit" )
	local helm = mine.slots[ DRESS_SLOT_HELM ]
	ok( helm and helm.name == "My helm" and helm.icon == "tex1" and helm.style == "Epic" and helm.gs == 500,
		"inspect snapshot: item name is a plain string, icon, quality style, item gear score" )
	ok( helm.misc.power == 110, "inspect snapshot: base + enchants, not effective" )
	ok( helm.innate.Plain == 40 and helm.innateNames.Plain == "Mastery", "inspect snapshot: innate keyed by sysName" )
	ok( helm.spec.Crit == 30 and helm.spec[ "1" ] == nil, "inspect snapshot: a stat without sysName is keyed by its name" )
	ok( helm.res.DIVINE == 5, "inspect snapshot: resistance key loses the enum prefix" )
	-- a bare stat: no sysName and no name, only its place in the table. It used
	-- to be keyed and labelled by that place ("1" in the popup).
	do
		local savedBonus = items[ 1 ].bonus
		items[ 1 ].bonus = { innateStats = { [ 0 ] = { base = 7 } }, specStats = { { id = "sid", value = 3 } } }
		common.GetSpecialStatInfo = function( id ) return id == "sid" and { name = W( "Fury" ) } or nil end
		local bare = E.Inspect.InspectSnapshot( 42 ).slots[ DRESS_SLOT_HELM ]
		ok( bare.innate.Plain == 7 and bare.innateNames.Plain == "Mastery" and bare.innate[ "0" ] == nil,
			"inspect snapshot: a bare innate stat takes the key and name of the avatar's stat at its place" )
		ok( bare.spec.Fury == 3 and bare.spec[ "1" ] == nil,
			"inspect snapshot: a nameless special stat is named by its id" )
		items[ 1 ].bonus = savedBonus
		common.GetSpecialStatInfo = nil
	end
	ok( mine.totals.spec.Crit == 30 and mine.totals.spec.Haste == 20,
		"inspect snapshot: totals keep different spec stats of different items apart" )
	ok( mine.slots[ DRESS_SLOT_LIFESTYLEHEAD ] == nil and mine.totals.misc.stamina == 7,
		"inspect snapshot: a slot outside the list gets no block but counts in the totals" )
	ok( theirs.slots[ DRESS_SLOT_BOOTS ] == nil, "inspect snapshot: an item the engine knows nothing about is skipped" )
	ok( theirs.slots[ DRESS_SLOT_HELM ].style == "Dragon", "inspect snapshot: dragon quality has a style" )
	ok( mine.fairyRank == 2 and mine.fairyPower == 25 and theirs.fairyRank == 0 and theirs.fairyPower == 0,
		"inspect snapshot: patron rank and power, zero without a patron" )
	ok( mine.runes.off[ 1 ] == 13 and mine.runes.off[ 2 ] == 0 and mine.runes.def[ 2 ] == 12,
		"inspect snapshot: rune ranks by slot" )
	ok( mine.arts[ 1 ] == 50 and theirs.arts[ 2 ] == 10 and theirs.arts[ 1 ] == 0,
		"inspect snapshot: artifact levels, a rented one divided by 5" )

	ok( E.Inspect.InspectRuneString( theirs.runes.off, theirs.runes.def ) == "13 13 13 / - - -",
		"inspect runes: ranks by slot, a dash for an empty slot" )
	local off, def = E.Inspect.InspectPayloadRunes( { runes = {
		[ DRESS_SLOT_OFFENSIVERUNE1 ] = { runeQuality = 13 }, [ DRESS_SLOT_OFFENSIVERUNE2 ] = { runeQuality = 11 },
		[ DRESS_SLOT_DEFENSIVERUNE3 ] = { runeQuality = 9 } } } )
	ok( off and E.Inspect.InspectRuneString( off, def ) == "13 11 - / - - 9", "inspect runes: out of a LibGS payload" )
	ok( E.Inspect.InspectPayloadRunes( { gearscore = 1 } ) == nil and E.Inspect.InspectPayloadRunes( nil ) == nil,
		"inspect runes: nil for a payload without runes" )

	local rows = E.Inspect.InspectCompare( mine, theirs, { gearscoreStyle = "Epic", runesStyleOffensive = "Legendary" } )
	local function find( label )
		for i, r in ipairs( rows ) do if r.label == label then return r, i end end
	end
	local gs = find( L.INSPECT_ROW_GS )
	ok( gs and gs.p == 9000 and gs.t == 9500 and gs.d == 500 and gs.tClass == "Epic",
		"inspect rows: gear score row coloured by the payload style" )
	local ro = find( L.INSPECT_ROW_RUNES_OFF )
	ok( ro and ro.p == "13 - -" and ro.t == "13 13 13" and ro.d == 26 and ro.tClass == "Legendary",
		"inspect rows: rune ranks by slot, the difference is the sum of ranks" )
	local fr = find( L.INSPECT_ROW_FAIRY )
	ok( fr and fr.p == "II" and fr.t == "-" and fr.d == -2, "inspect rows: patron rank" )
	local a2 = find( string.format( L.INSPECT_ROW_ART_FMT, 2 ) )
	ok( a2 and a2.p == 0 and a2.t == 10, "inspect rows: artifact levels" )
	local mastery, masteryAt = find( "Mastery" )
	local _, innateAt = find( L.INSPECT_HDR_INNATE )
	ok( mastery and innateAt and masteryAt == innateAt + 1 and mastery.p == 40 and mastery.t == 0,
		"inspect rows: Mastery is compared using gear contributions" )
	local power, powerAt = find( L.INSPECT_MISC_POWER )
	ok( power and power.p == 135 and power.t == 150 and power.d == 15,
		"inspect rows: total Power includes the patron's power" )
	ok( find( L.INSPECT_RES_PREFIX .. L.INSPECT_RES_DIVINE ) and find( L.INSPECT_RES_PREFIX .. L.INSPECT_RES_PHYSICAL ),
		"inspect rows: a resistance is named whatever prefix its sysName carries" )
	local fp = find( L.INSPECT_ROW_FAIRY_POWER )
	ok( fp and fp.p == 25 and fp.t == 0, "inspect rows: the patron's power also has its own row" )
	local total = find( L.INSPECT_ROW_SUM )
	-- mine: Plain 40 + Crit 30 + Haste 20; theirs: Crit 50 + Haste 5
	ok( total and total.hl and total.p == 90 and total.t == 55 and total.d == -35,
		"inspect rows: the highlighted total sums innate and spec points only" )
	local _, itemsAt = find( L.INSPECT_HDR_ITEMS )
	ok( itemsAt and itemsAt > powerAt, "inspect rows: the item blocks come after the totals" )
	local head = rows[ itemsAt + 1 ]
	ok( head.item and head.pName == "My helm" and head.tName == "Their helm"
		and head.pStyle == "Epic" and head.tStyle == "Dragon" and head.tIcon == "tex11",
		"inspect rows: an item header carries both names, icons and quality styles" )
	local igs = rows[ itemsAt + 2 ]
	ok( igs.label == L.INSPECT_ROW_ITEM_GS and igs.p == 500 and igs.t == 650, "inspect rows: per-item gear score" )
	local itemPower
	for i = itemsAt + 3, #rows do
		if rows[ i ].item then break end
		if rows[ i ].label == L.INSPECT_MISC_POWER then itemPower = rows[ i ] end
	end
	ok( itemPower and itemPower.p == 110 and itemPower.t == 150, "inspect rows: an item's own stats, without the patron" )
	local ring
	for _, r in ipairs( rows ) do if r.item and r.pName == "My ring" then ring = r end end
	ok( ring and ring.tName == nil and ring.tIcon == nil, "inspect rows: a slot only one side wears still gets a block" )
	local blocks = 0
	for _, r in ipairs( rows ) do if r.item then blocks = blocks + 1 end end
	ok( blocks == 4, "inspect rows: one block per slot either side wears (helm, ring, two artifacts)" )
	ok( #E.Inspect.InspectCompare( mine, nil, nil ) == 0, "inspect rows: nothing without the target's snapshot" )

	p2p = true
	local noRunes = E.Inspect.InspectSnapshot( 77 )
	ok( noRunes.runes == nil, "inspect snapshot: no runes on a pay-to-play shard" )
	rows = E.Inspect.InspectCompare( E.Inspect.InspectSnapshot( 42 ), noRunes, nil )
	ok( find( L.INSPECT_ROW_RUNES_OFF ) == nil and find( L.INSPECT_ROW_FAIRY ) ~= nil,
		"inspect rows: the rune rows drop out on a pay-to-play shard" )

	-- acquisition: the pure step function
	p2p = false
	local function facts( t )
		local f = { exists = true, readable = false, isTarget = true, busy = false }
		for k, v in pairs( t or {} ) do f[ k ] = v end
		return f
	end
	local st = {}
	ok( E.Inspect.InspectAcquire( st, "open", { unit = 77 } ) == "request", "inspect acquire: opening asks LibGS" )
	ok( E.Inspect.InspectAcquire( st, "open", { unit = 77 } ) == nil and st.ticks == 0,
		"inspect acquire: opening the same unit again changes nothing" )
	ok( E.Inspect.InspectAcquire( st, "started", { readable = false } ) == nil, "inspect acquire: somebody else's inspect is not data" )
	ok( E.Inspect.InspectAcquire( st, "started", { readable = true } ) == "snapshot", "inspect acquire: the lock is on the unit — read" )
	E.Inspect.InspectAcquire( st, "have" )
	ok( E.Inspect.InspectAcquire( st, "started", { readable = true } ) == nil and E.Inspect.InspectAcquire( st, "tick", facts() ) == nil,
		"inspect acquire: one snapshot is enough" )

	st = {}
	E.Inspect.InspectAcquire( st, "open", { unit = 77 } )
	ok( E.Inspect.InspectAcquire( st, "tick", facts() ) == nil, "inspect acquire: the first second just waits" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts( { busy = true } ) ) == nil, "inspect acquire: no own inspect while another is in flight" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts( { isTarget = false } ) ) == nil, "inspect acquire: no own inspect on a unit that is not the target" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts() ) == "ownStart", "inspect acquire: nothing came — one own inspect" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts() ) == "nodata", "inspect acquire: still nothing — say so" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts() ) == nil, "inspect acquire: the own inspect and the notice happen once" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts( { readable = true } ) ) == "snapshot", "inspect acquire: late data is still taken" )
	E.Inspect.InspectAcquire( st, "have" )
	ok( st.have and not st.nodata, "inspect acquire: data clears the notice" )

	st = {}
	E.Inspect.InspectAcquire( st, "open", { unit = 77 } )
	ok( E.Inspect.InspectAcquire( st, "tick", facts( { exists = false } ) ) == "nodata", "inspect acquire: the unit is gone" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts( { exists = false, readable = true } ) ) == nil
		and E.Inspect.InspectAcquire( st, "tick", facts( { exists = false } ) ) == nil
		and not st.ownTried, "inspect acquire: nothing is read or started for a unit that is gone" )

	st = {}
	ok( E.Inspect.InspectAcquire( st, "open", { unit = 77, enemy = true } ) == nil
		and E.Inspect.InspectAcquire( st, "tick", facts( { readable = true } ) ) == nil
		and E.Inspect.InspectAcquire( st, "started", { readable = true } ) == nil, "inspect acquire: an enemy is never read" )
	E.Inspect.InspectAcquire( st, "close" )
	ok( E.Inspect.InspectAcquire( st, "tick", facts( { readable = true } ) ) == nil, "inspect acquire: closed" )
	ok( E.Inspect.InspectAcquire( st, "open", { unit = 77 } ) == "request", "inspect acquire: reopening the same unit starts over" )

	-- acquisition: Inspect.lua executing the steps against a fake engine
	local savedG = { object = object, GS = GS, hideBuffTooltip = E.Auras.HideBuffTooltip,
		wtInspectForm = E.Inspect.wtInspectForm, toolkit = LibStub.libs[ "AceGUI-Allods" ] }
	load(BASE .. "Modules/Inspect/Inspect.lua")
	-- a stand-in for the AceGUI toolkit: the window is its Frame with a ScrollFrame inside
	local statusText
	local gui = { created = 0, released = 0 }
	local elements, log = {}, {}
	local container = {
		RemoveItems = function() elements = {}; log[ #log + 1 ] = "remove" end,
		PushBack = function( _, w ) elements[ #elements + 1 ] = w; log[ #log + 1 ] = "push" end,
		ForceReposition = function() log[ #log + 1 ] = "reposition" end,
	}
	local bar = { Show = function( self, v ) self.shown = v end }
	local toolkit = { AllodsBackend = { Open = function( _, f ) f.opened = true end } }
	function toolkit:Create( kind )
		local w = { kind = kind, callbacks = {}, kids = {}, frame = { h = 544 } }
		function w:SetWidth() end
		function w:SetHeight() end
		function w:SetLayout( name ) self.layout = name end
		function w:DoLayout() end
		function w:SetCallback( name, fn ) self.callbacks[ name ] = fn end
		function w:SetPosition( x, y ) self.frame.x, self.frame.y = x, y end
		function w:AddChild( c ) self.kids[ #self.kids + 1 ] = c end
		function w:SetTitle( t ) self.title = t end
		function w:SetStatusText( t ) statusText = t end
		if kind == "ScrollFrame" and not gui.exhausted then w.frame.real, w.frame._scrollBar = container, bar end
		if kind == "Frame" then gui.frame = w; gui.created = gui.created + 1 end
		return w
	end
	function toolkit:Release( w )
		if w == gui.frame then gui.frame = nil end
		gui.released = gui.released + 1
	end
	LibStub.libs[ "AceGUI-Allods" ] = toolkit
	E.Auras.HideBuffTooltip = function() end
	local eng = { allowed = true, inspected = nil, target = 77, exists = true, enemy = false,
		starts = {}, ends = 0, requests = {} }
	avatar.IsInspectAllowed  = function() return eng.allowed end
	avatar.IsTargetInspected = function() return eng.inspected ~= nil end
	avatar.GetInspectInfo    = function() return { playerId = eng.inspected } end
	avatar.GetTarget         = function() return eng.target end
	avatar.StartInspect      = function( id ) eng.starts[ #eng.starts + 1 ] = id end
	avatar.EndInspect        = function() eng.ends = eng.ends + 1; eng.inspected = nil end
	object = setmetatable( { IsExist = function( id ) return id ~= nil and eng.exists end,
		IsEnemy = function() return eng.enemy end }, { __index = savedG.object } )
	unit.GetLevel = function() return 60 end
	GS = { RequestInfo = function( id ) eng.requests[ #eng.requests + 1 ] = id end }

	LibStub.libs[ "AceGUI-Allods" ] = nil
	ok( E.Inspect.OpenInspect( 77 ) == false and not E.Inspect.inspectState.active, "inspect popup: does not open without the AceGUI toolkit" )
	LibStub.libs[ "AceGUI-Allods" ] = toolkit

	-- LibGS path: its inspect, its callback, its EndInspect
	ok( E.Inspect.OpenInspect( 77 ) and gui.frame and gui.frame.opened and E.Inspect.inspectState.active, "inspect popup: opens an AceGUI frame" )
	ok( gui.frame.layout == "Fill" and #gui.frame.kids == 1 and gui.frame.kids[ 1 ].kind == "ScrollFrame",
		"inspect popup: the frame holds one scroll frame" )
	ok( gui.frame.title == string.format( L.INSPECT_TITLE_FMT, "Tester", 60 ), "inspect popup: name and level in the frame title" )
	ok( #eng.requests == 1 and eng.requests[ 1 ] == 77 and #eng.starts == 0,
		"inspect popup: asks LibGS and starts no inspect of its own" )
	ok( statusText:find( L.INSPECT_GS_SUFFIX_LOADING, 1, true ), "inspect popup: says it is waiting" )
	E.Inspect.OpenInspect( 77 )
	ok( #eng.requests == 1 and gui.created == 1, "inspect popup: a second open on the same unit asks nothing and makes no second frame" )
	eng.inspected = 77
	E.Inspect.InspectOnLibGSData( 77 )
	ok( E.Inspect.inspectState.theirs and E.Inspect.inspectState.theirs.unitId == 77 and E.Inspect.inspectState.mine.own and E.Inspect.inspectState.dirty,
		"inspect popup: the LibGS callback takes both snapshots" )
	ok( eng.ends == 0, "inspect popup: the callback leaves ending the inspect to LibGS" )
	eng.inspected = nil
	E.Inspect.OnInspectStarted()
	ok( eng.ends == 0 and not E.Inspect.inspectState.dirty, "inspect popup: never ends an inspect it did not start; rows drawn" )
	ok( not statusText:find( L.INSPECT_GS_SUFFIX_LOADING, 1, true ), "inspect popup: the waiting note goes away" )
	E.Inspect.InspectOnLibGSData( 78 )
	ok( E.Inspect.inspectState.theirs.unitId == 77, "inspect popup: the callback for another unit is ignored" )
	E.Inspect.HideInspect()
	ok( not gui.frame and gui.released == 1 and not E.Inspect.inspectState.active and E.Inspect.inspectState.theirs == nil and eng.ends == 0,
		"inspect popup: closing releases the frame, drops the snapshots and ends no inspect" )
	E.Inspect.HideInspect()
	ok( gui.released == 1, "inspect popup: closing twice releases once" )
	-- the frame's own close button / Esc, and the place the window was dragged to
	E.Inspect.OpenInspect( 77 )
	gui.frame:SetPosition( 640, 300 )
	gui.frame.callbacks.OnClose()
	ok( not gui.frame and not E.Inspect.inspectState.active and gui.released == 2, "inspect popup: the frame's close button closes it" )
	E.Inspect.OpenInspect( 77 )
	ok( gui.frame.frame.x == 640 and gui.frame.frame.y == 300, "inspect popup: reopens where it was left" )
	E.Inspect.HideInspect()
	E.Inspect.InspectOnLibGSData( 77 )
	ok( E.Inspect.inspectState.theirs == nil, "inspect popup: the callback does nothing while closed" )

	-- foreign master: no callback, but our own handler sees the lock
	E.Inspect.OpenInspect( 77 )
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	ok( E.Inspect.inspectState.theirs ~= nil and eng.ends == 0, "inspect popup: reads under somebody else's inspect without ending it" )
	eng.inspected = nil
	E.Inspect.HideInspect()

	-- an inspect already open on the unit (the stock window)
	eng.inspected = 77
	E.Inspect.OpenInspect( 77 )
	ok( E.Inspect.inspectState.theirs ~= nil, "inspect popup: reads at once when the unit is already inspected" )
	eng.inspected = nil
	E.Inspect.HideInspect()

	-- fallback: nothing came, one own inspect, ended by us
	eng.starts, eng.ends = {}, 0
	E.Inspect.OpenInspect( 77 )
	E.Inspect.InspectTick()
	ok( #eng.starts == 0, "inspect popup: waits before its own inspect" )
	E.Inspect.InspectTick()
	ok( #eng.starts == 1 and eng.starts[ 1 ] == 77, "inspect popup: starts its own inspect when nothing came" )
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	ok( E.Inspect.inspectState.theirs ~= nil and eng.ends == 1, "inspect popup: reads under its own inspect and ends it" )
	E.Inspect.OnInspectFinished()
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	ok( eng.ends == 1, "inspect popup: after its inspect finished it ends nobody's" )
	eng.inspected = nil
	E.Inspect.HideInspect()

	-- closed between the own StartInspect and its answer: still ended by us
	eng.starts, eng.ends = {}, 0
	E.Inspect.OpenInspect( 77 )
	E.Inspect.InspectTick(); E.Inspect.InspectTick()
	E.Inspect.HideInspect()
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	ok( #eng.starts == 1 and eng.ends == 1 and E.Inspect.inspectState.theirs == nil,
		"inspect popup: an own inspect answered after closing is still ended" )
	E.Inspect.OnInspectFinished()

	-- timeout
	eng.starts, eng.ends = {}, 0
	E.Inspect.OpenInspect( 77 )
	for _ = 1, 5 do E.Inspect.InspectTick() end
	ok( #eng.starts == 1 and statusText:find( L.INSPECT_GS_SUFFIX_NODATA, 1, true ),
		"inspect popup: says so when nothing came, after one own inspect" )
	E.Inspect.OnInspectFinished()
	E.Inspect.HideInspect()

	-- the unit vanished
	E.Inspect.OpenInspect( 77 )
	eng.exists = false
	E.Inspect.InspectTick()
	ok( E.Inspect.inspectState.acq.nodata and #eng.starts == 1, "inspect popup: a vanished unit is not inspected" )
	eng.exists = true
	E.Inspect.HideInspect()

	-- an enemy
	eng.enemy, eng.requests = true, {}
	E.Inspect.OpenInspect( 77 )
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	E.Inspect.InspectTick()
	ok( #eng.requests == 0 and E.Inspect.inspectState.theirs == nil and statusText:find( L.INSPECT_GS_SUFFIX_ENEMY, 1, true ),
		"inspect popup: an enemy is neither requested nor read" )
	eng.inspected, eng.enemy = nil, false
	E.Inspect.HideInspect()

	-- inspect forbidden on this map
	eng.allowed = false
	ok( E.Inspect.OpenInspect( 77 ) == false and not E.Inspect.inspectState.active and CHAT_TAIL().msg:find( L.MSG_INSPECT_BLOCKED, 1, true ),
		"inspect popup: refuses to open where inspect is forbidden" )
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	ok( eng.ends == 0 and E.Inspect.inspectState.theirs == nil, "inspect popup: touches no inspect call where inspect is forbidden" )
	eng.allowed, eng.inspected = true, nil

	-- rendering: pooled row clones as elements of the scroll container
	local savedR = { mainForm = mainForm }
	local created = { stat = 0, item = 0, head = 0 }
	local function createdN() return created.stat + created.item + created.head end
	local function fakeRow( kind )
		local row = { kind = kind, shown = false, kids = {} }
		function row:Show( v ) self.shown = v end
		function row:GetChildChecked( name )
			local kid = self.kids[ name ]
			if not kid then
				kid = { vals = {}, class = {} }
				function kid:SetVal( k, w ) self.vals[ k ] = w.ws end
				function kid:SetClassVal( k, v ) self.class[ k ] = v end
				function kid:SetBackgroundTexture( t ) self.tex = t; self.texSet = true end
				self.kids[ name ] = kid
			end
			return kid
		end
		return row
	end
	local function proto( kind )
		return { GetWidgetDesc = function() return kind end, Show = function() end }
	end
	local holderShown
	E.Inspect.wtInspectForm = { Show = function( _, v ) holderShown = v end, GetChildChecked = function( _, name )
		if name == "InspectStatRow" then return proto( "stat" ) end
		if name == "InspectItemRow" then return proto( "item" ) end
		if name == "InspectHeadRow" then return proto( "head" ) end
	end }
	mainForm = { CreateChildByDesc = function( _, kind )
		created[ kind ] = created[ kind ] + 1
		return fakeRow( kind )
	end }
	E.Inspect.BindInspectStats()
	ok( holderShown == false, "inspect render: the template holder is never shown" )

	log = {}
	E.Inspect.OpenInspect( 77 )
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	eng.inspected = nil
	local expect = E.Inspect.InspectCompare( E.Inspect.InspectSnapshot( 42 ), E.Inspect.InspectSnapshot( 77 ), nil )
	ok( #elements == #expect and #elements > 20, "inspect render: one container element per row" )
	ok( log[ 1 ] == "remove" and log[ #log ] == "reposition", "inspect render: emptied first, repositioned last" )
	ok( bar.shown == true, "inspect render: a list longer than the window shows the scrollbar" )
	local allShown, kindsMatch = true, true
	for i, w in ipairs( elements ) do
		if not w.shown then allShown = false end
		local want = expect[ i ].item and "item" or expect[ i ].sep and "head" or "stat"
		if w.kind ~= want then kindsMatch = false end
	end
	ok( allShown and kindsMatch, "inspect render: every element is shown and uses the template of its row" )
	local function elementFor( pred )
		for i, r in ipairs( expect ) do if pred( r ) then return elements[ i ], r end end
	end
	local sepW = elementFor( function( r ) return r.sep end )
	ok( sepW.kind == "head" and sepW.kids.InspectHeadText.vals.text == L.INSPECT_HDR_PROGRESS,
		"inspect render: a section header is a heading row" )
	local sumW = elementFor( function( r ) return r.hl end )
	ok( sumW.kids.InspectStatName.class.color == "ColorWarmYellow" and sumW.kids.InspectStatD.class.color == "ColorRed"
		and sumW.kids.InspectStatD.vals.text == "-35", "inspect render: the total is highlighted, a loss is red" )
	local masteryW = elementFor( function( r ) return r.label == "Mastery" end )
	ok( masteryW and masteryW.kids.InspectStatP.vals.text == "40" and masteryW.kids.InspectStatT.vals.text == "0",
		"inspect render: the first Mastery row shows the gear comparison" )
	local runeW = elementFor( function( r ) return r.label == L.INSPECT_ROW_RUNES_OFF end )
	ok( runeW.kids.InspectStatT.vals.text == "13 13 13" and runeW.kids.InspectStatD.vals.text == "+26"
		and runeW.kids.InspectStatD.class.color == "ColorGreen", "inspect render: ready text in a value cell, a gain is green" )
	local helmW = elementFor( function( r ) return r.item and r.pName == "My helm" end )
	ok( helmW.kids.InspectItemIconP.tex == "tex1" and helmW.kids.InspectItemIconT.tex == "tex11"
		and helmW.kids.InspectItemNameP.class.color == "Epic" and helmW.kids.InspectItemNameT.vals.text == "Their helm",
		"inspect render: an item header shows both icons and names in quality colours" )
	local ringW = elementFor( function( r ) return r.item and r.pName == "My ring" end )
	ok( ringW.kids.InspectItemIconT.texSet and ringW.kids.InspectItemIconT.tex == nil
		and ringW.kids.InspectItemNameT.vals.text == "—" and ringW.kids.InspectItemNameT.class.color == "Goods",
		"inspect render: the empty side of an item header is cleared" )

	-- the payload arrives later and only recolours
	local before = createdN()
	E.Inspect.OnGearScoreAvailable( { unitId = 77, gearscoreStyle = "Relic" } )
	local gsW = elements[ 1 ]
	ok( gsW.kids.InspectStatT.class.color == "Relic" and createdN() == before,
		"inspect render: the LibGS payload recolours the rows without creating widgets" )
	E.Inspect.OnGearScoreAvailable( { unitId = 78, gearscoreStyle = "Junk" } )
	ok( elements[ 1 ].kids.InspectStatT.class.color == "Relic", "inspect render: a payload for another unit changes nothing" )

	-- closing hides, reopening reuses
	local pooled = {}
	for _, w in ipairs( elements ) do pooled[ #pooled + 1 ] = w end
	E.Inspect.HideInspect()
	local anyShown = false
	for _, w in ipairs( pooled ) do if w.shown then anyShown = true end end
	ok( #elements == 0 and not anyShown, "inspect render: closing empties the container and hides the rows" )
	E.Inspect.OpenInspect( 77 )
	eng.inspected = 77
	E.Inspect.OnInspectStarted()
	eng.inspected = nil
	ok( #elements == #expect and createdN() == before and elements[ 1 ] == pooled[ 1 ],
		"inspect render: reopening reuses the same row widgets" )
	-- a shorter list (an enemy: no rows) leaves the spare rows hidden and out of the container
	eng.enemy = true
	eng.target = 78
	E.Inspect.OpenInspect( 78 )
	anyShown = false
	for _, w in ipairs( pooled ) do if w.shown then anyShown = true end end
	ok( #elements == 0 and not anyShown and bar.shown == false,
		"inspect render: switching to a unit without rows clears the old ones and the scrollbar" )
	eng.enemy, eng.target = false, 77
	E.Inspect.HideInspect()

	gui.exhausted = true
	local releases = gui.released
	ok( not E.Inspect.OpenInspect( 77 ) and not E.Inspect.inspectState.active and gui.released == releases + 1,
		"inspect: an exhausted scroll pool releases the partial window" )
	gui.exhausted = false
	E.Inspect.OpenInspect( 77 )
	local former = gui.frame
	former.kids[ 1 ].frame.real = nil
	ok( E.Inspect.OpenInspect( 77 ) and gui.frame ~= former, "inspect: reopen after losing a scroll container" )
	former.callbacks.OnResizeStop()
	former.callbacks.OnClose()
	ok( E.Inspect.inspectState.active and gui.frame, "inspect: callbacks from the old window cannot close its successor" )
	E.Inspect.HideInspect()
	mainForm = savedR.mainForm

	-- the target line: GS in the colour of the gear, runes slot by slot in the tooltip
	local savedT = { wtTargetGroup = E.Target.wtTargetGroup, wtTargetInfoLine = E.Target.wtTargetInfoLine, target = E.UnitEvents.roleUnit.target,
		showClassBarTooltip = E.ClassBar.ShowClassBarTooltip, hideClassBarTooltip = E.ClassBar.HideClassBarTooltip,
		wtClassBarTooltip = E.ClassBar.wtClassBarTooltip, wtClassBarTooltipText = E.ClassBar.wtClassBarTooltipText,
		clampTooltipOnScreen = E.Bars.ClampTooltipOnScreen, shouldShowTooltip = E.Bars.ShouldShowTooltip,
		IsPlayer = object.IsPlayer, IsPet = object.IsPet, IsUnit = object.IsUnit }
	load(BASE .. "Modules/Target/TargetInfoLine.lua")
	E.Target:RegisterMessage( "MUI_GEAR_UPDATED", "GearUpdated" )
	local line = { vals = {}, class = {}, classSets = 0 }
	function line:SetVal( k, w ) self.vals[ k ] = w.ws end
	function line:SetClassVal( k, v ) self.class[ k ] = v; self.classSets = self.classSets + 1 end
	function line:Show( v ) self.shown = v end
	E.Target.wtTargetGroup = { GetChildChecked = function() return line end }
	object.IsPlayer = function() return true end
	object.IsPet = function() return false end
	object.IsUnit = function(id) return id ~= 92 end
	unit.GetPlayerSoulLevel = function() return 80 end
	unit.GetGearScore = function() return 9500 end
	E.Target.BindTargetInfoLine()
	E.UnitEvents.roleUnit.target = 91
	eng.target = 91
	E.Target.RefreshTargetInfoLine()
	ok( line.shown and line.vals.gs == "9500" and line.class.gsC == "Goods",
		"target line: GS is white until LibGS has inspected the target" )
	E.UnitEvents.roleUnit.target = 92
	E.Target.RefreshTargetInfoLine()
	ok(not line.shown, "target line: a selectable device does not show player info")
	E.UnitEvents.roleUnit.target = 91
	E.Target.RefreshTargetInfoLine()
	local sets = line.classSets
	E.Target.RefreshTargetInfoLine()
	ok( line.classSets == sets, "target line: a resolved line is left alone" )
	E.Inspect.OnGearScoreAvailable( { unitId = 92, gearscore = 1, gearscoreStyle = "Junk" } )
	ok( line.class.gsC == "Goods", "target line: a payload for another unit does not recolour it" )
	E.Inspect.OnGearScoreAvailable( { unitId = 91, gearscore = 9500, gearscoreStyle = "Epic", inspected = true, fairy = "III",
		runesStyle = "Legendary", artefactLvl1 = 1, artefactLvl2 = 2, artefactLvl3 = 3,
		runes = { [ DRESS_SLOT_OFFENSIVERUNE1 ] = { runeQuality = 13 }, [ DRESS_SLOT_DEFENSIVERUNE1 ] = { runeQuality = 12 } } } )
	ok( line.class.gsC == "Epic", "target line: the payload colours an already resolved GS" )
	sets = line.classSets
	E.Inspect.OnGearScoreAvailable( { unitId = 91, gearscore = 9500, gearscoreStyle = "Epic" } )
	ok( line.classSets == sets, "target line: the same style is not set twice" )
	E.UnitEvents.roleUnit.target = 93
	eng.target = 93
	E.Target.RefreshTargetInfoLine()
	ok( line.class.gsC == "Goods", "target line: a new target without a payload is white again" )

	E.UnitEvents.roleUnit.target = 91
	local tip = {}
	E.ClassBar.ShowClassBarTooltip = function( text, _, _, values ) tip.text, tip.values = text, values end
	E.ClassBar.HideClassBarTooltip = function() end
	E.Inspect.OnGearScoreAvailable( { unitId = 91, gearscore = 9500, gearscoreStyle = "Epic", inspected = true, fairy = "III",
		runesStyle = "Legendary", artefactLvl1 = 1, artefactLvl2 = 2, artefactLvl3 = 3,
		runes = { [ DRESS_SLOT_OFFENSIVERUNE1 ] = { runeQuality = 13 }, [ DRESS_SLOT_DEFENSIVERUNE1 ] = { runeQuality = 12 } } } )
	E.Target.OnReactionMuiTargetInfoHover( { active = true, x = 1, y = 2 } )
	local tipLines = {}
	for l in ( tip.text .. "\n" ):gmatch( "([^\n]*)\n" ) do tipLines[ #tipLines + 1 ] = l end
	local runeAt
	for i, l in ipairs( tipLines ) do if l == L.TIL_TT_RUNES then runeAt = i end end
	ok( runeAt and tip.values[ runeAt ][ 1 ] == "13 - - / 12 - -" and tip.values[ runeAt ][ 2 ] == "Legendary",
		"target line tooltip: rune ranks slot by slot as a coloured value of their line" )
	ok( tipLines[ #tipLines ] == string.format( L.TIL_TT_ARTS, 1, 2, 3 ), "target line tooltip: artifacts still listed" )
	E.Inspect.OnGearScoreAvailable( { unitId = 91, gearscore = 9500, inspected = true, fairy = "III" } )
	E.Target.OnReactionMuiTargetInfoHover( { active = true, x = 1, y = 2 } )
	ok( tip.values == nil and not tip.text:find( L.TIL_TT_RUNES, 1, true ),
		"target line tooltip: no rune line without runes in the payload" )

	-- the shared tooltip: a coloured value on any line, nothing left over from the previous show
	E.ClassBar.ShowClassBarTooltip = savedT.showClassBarTooltip
	load(BASE .. "Modules/ClassBar/Resources.lua")
	load(BASE .. "Modules/ClassBar/Layout.lua")
	load(BASE .. "Modules/ClassBar/Rows.lua")
	load(BASE .. "Modules/ClassBar/Barriers.lua")
	load(BASE .. "Modules/ClassBar/Wounds.lua")
	load(BASE .. "Modules/ClassBar/WoundTimeline.lua")
	load(BASE .. "Modules/ClassBar/Tooltip.lua")
	load(BASE .. "Modules/ClassBar/Controller.lua")
	local tt = { vals = {}, class = {} }
	function tt:SetVal( k, w ) self.vals[ k ] = w.ws end
	function tt:SetClassVal( k, v ) self.class[ k ] = v end
	local place
	E.ClassBar.wtClassBarTooltipText = tt
	E.ClassBar.wtClassBarTooltip = { GetPlacementPlain = function() return {} end,
		SetPlacementPlain = function( _, p ) place = p end, Show = function() end }
	E.Bars.ClampTooltipOnScreen = function( x, y ) return x, y end
	E.Bars.ShouldShowTooltip = nil
	E.ClassBar.ShowClassBarTooltip( "a\nRunes: \nc", 0, 0, { [ 2 ] = { "13 13 13 / 12 12 12", "Legendary" } } )
	ok( tt.vals.L2 == "Runes: " and tt.vals.V2 == "13 13 13 / 12 12 12" and tt.class.c2 == "Legendary",
		"tooltip: a value with its own colour on the second line" )
	ok( tt.vals.V1 == "" and tt.vals.V3 == "" and tt.class.color == "ColorWhite" and tt.class.c3 == "ColorWhite",
		"tooltip: the other value slots are empty and neutral" )
	local wide = place.sizeX
	E.ClassBar.ShowClassBarTooltip( "a\nRunes: \nc", 0, 0 )
	ok( tt.vals.V2 == "" and tt.class.c2 == "ColorWhite", "tooltip: the next plain tooltip clears the value and its colour" )
	ok( place.sizeX < wide, "tooltip: the width accounts for the value" )
	E.ClassBar.ShowClassBarTooltip( "a\nb", 0, 0, { [ 2 ] = { "v", "Epic" } } )
	E.ClassBar.ShowStatusTooltip( "Label: ", "val", "ColorRed", "desc", 0, 0 )
	ok( tt.vals.V1 == "val" and tt.class.color == "ColorRed" and tt.vals.V2 == "" and tt.class.c2 == "ColorWhite",
		"tooltip: a status tooltip keeps its own value and clears the others" )

	E.Target.wtTargetGroup, E.Target.wtTargetInfoLine, E.UnitEvents.roleUnit.target = savedT.wtTargetGroup, savedT.wtTargetInfoLine, savedT.target
	E.ClassBar.ShowClassBarTooltip, E.ClassBar.HideClassBarTooltip = savedT.showClassBarTooltip, savedT.hideClassBarTooltip
	E.ClassBar.wtClassBarTooltip, E.ClassBar.wtClassBarTooltipText = savedT.wtClassBarTooltip, savedT.wtClassBarTooltipText
	E.Bars.ClampTooltipOnScreen, E.Bars.ShouldShowTooltip = savedT.clampTooltipOnScreen, savedT.shouldShowTooltip
	object.IsPlayer, object.IsPet, object.IsUnit = savedT.IsPlayer, savedT.IsPet, savedT.IsUnit
	unit.GetPlayerSoulLevel = nil
	eng.target = 77

	object, GS, E.Auras.HideBuffTooltip = savedG.object, savedG.GS, savedG.hideBuffTooltip
	E.Inspect.wtInspectForm = savedG.wtInspectForm
	LibStub.libs[ "AceGUI-Allods" ] = savedG.toolkit

	avatar, unit, itemLib, common = saved.avatar, saved.unit, saved.itemLib, saved.common
end
