-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

local probes = {}
local function say( msg )
	E.Formatting.ChatSay( "notice", "[np] " .. msg )
	common.LogInfo( "ModernUI", "[np] " .. msg )
end

-- Report the measurement that drove layout. Reading the now constrained
-- TextView again could hide clipping and would bypass the frame budget.
local function reportName( h, source )
	local m = NP.view.nameMeasurement( h )
	local box = h.extras and h.extras.StyleNameBg
	local status = h.replaced and "cast" or h.markOnly and "mark"
		or not (Config.profile.npShowName or h.nameOnlyOn) and "hidden"
		or not m and "inactive" or m.due and "pending" or m.fallback and "estimate"
		or m.width and "measured" or "empty"
	say( "names " .. source .. " " .. tostring( h.unitType ) .. " " .. status
		.. " px=" .. tostring( m and m.pixels or "-" ) .. " text=" .. tostring( m and m.width or "-" )
		.. " bg=" .. tostring( box and box.on and box.width or 0 )
		.. " bar=" .. tostring( h.nameOnlyOn and 0 or h.fullW )
		.. " limit=" .. tostring( h.labelWidth ) .. " align=" .. tostring( h.nameAlign )
		.. " rect=" .. tostring( m and m.rect or "-" )
		.. " hpWidth=" .. tostring( h.hpWidth ) .. " hpInside=" .. tostring( h.hpInside )
		.. " attempts=" .. tostring( m and m.tries or 0 ) .. " fallback=" .. tostring( m and m.fallback or "-" ) )
end

-- Report cumulative selection counters without sampling the world again.
function probes.distance()
	local reads, missing, reused = 0, 0, 0
	for _, kind in ipairs( NP.types ) do
		local stats = NP.npStat.distance[ kind ]
		if stats then
			say( "distance " .. kind .. " reads=" .. stats.reads .. " nil=" .. stats.missing .. " reused=" .. stats.reused )
			reads = reads + stats.reads
			missing = missing + stats.missing
			reused = reused + stats.reused
		end
	end
	say( "distance total reads=" .. reads .. " nil=" .. missing .. " reused=" .. reused .. " ticks=" .. NP.npStat.ticks )
end

function probes.names()
	local target = NP.npCurrentTarget and NP.npRoster:Get( NP.npCurrentTarget )
	if target then reportName( target.h, "target" ) end
	if NP.editor and NP.editor.plate then reportName( NP.editor.plate, "preview" ) end
	local count = 0
	for _, rec in NP.npRoster:Pairs() do
		if rec ~= target and not rec.markOnly then
			reportName( rec.h, "unit=" .. tostring( rec.id ) )
			count = count + 1
			if count == 3 then break end
		end
	end
	if not target and not NP.editor and count == 0 then say( "names: no plates" ) end
end

	-- /mui np3d overtip — probe the undocumented overtip setter on the
	-- current target: toggles NEVER<->previous, eyeball what disappears.
function probes.overtip()
	local tid = avatar.IsExist() and avatar.GetTarget() or nil
	if not (tid and object.IsExist( tid )) then
		say( "overtip: select a target first" )
		return
	end
	if not NP.NpOvertipSetter() then
		say( "overtip: unit.SetOvertipCustomView ABSENT on this client" )
		return
	end
	local before = unit.GetOvertipCustomView( tid )
	local wanted = before == ENUM_MobWorld_OvertipCustomView_NEVER
		and ENUM_MobWorld_OvertipCustomView_DEFAULT
		or ENUM_MobWorld_OvertipCustomView_NEVER
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	unit.SetOvertipCustomView( tid, wanted ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
	say( "overtip: setter OK, view " .. tostring( before ) .. " -> "
		.. tostring( unit.GetOvertipCustomView( tid ) )
		.. " - did the stock plate over the target change?" )
	return
end
	-- /mui np3d size <px> — probe Control3DSafe:SetWidget3DSize on the plate
	-- over the current target. The scene size (metres, fixed at AddWidget3D)
	-- and the 2D placement (px) are DIFFERENT things: move only the 2D one and
	-- the plate keeps its world width while the content shrinks, so the probe
	-- moves both. Verdict is in and the code now rests on it: per-type geometry
	-- rides SetWidget3DSize instead of a destroy/rebuild. Kept as a probe
	-- because it is the one place that moves a single plate by hand.
function probes.size( val )
	local rec = NP.npCurrentTarget and NP.npRoster:Get( NP.npCurrentTarget )
	if not rec then
		say( "size: no plate over the current target" )
		return
	end
	local ctl = rec.h.scene
	if not (ctl and ctl:IsValid() and ctl.SetWidget3DSize) then
		say( "size: SetWidget3DSize ABSENT on this client" )
		return
	end
	local px = tonumber( val )
	if not px or px < 40 or px > 400 then
		say( "size: usage /mui np3d size <40..400>" )
		return
	end
	local p = rec.h.w:GetPlacementPlain()
	local was = (type( p ) == "table") and p.sizeX or -1
	if type( p ) == "table" then
		p.sizeX = px
		rec.h.w:SetPlacementPlain( p )
	end
	ctl:SetWidget3DSize( rec.h.w, { sizeX = px / NP.NP_3D_PX_PER_M, sizeY = 0 } )
	say( "size: 2d " .. tostring( was ) .. " -> " .. tostring( px )
		.. " scene " .. tostring( px / NP.NP_3D_PX_PER_M ) .. "m"
		.. " - is the plate WIDER and still proportional?" )
	return
end
	-- /mui np3d scale <k> — the size probe's follow-up: move the SCENE size
	-- only and leave the 2D placement alone. Verdict wanted: does the engine
	-- ZOOM the projected plate (text included) or merely STRETCH it along X?
	-- An honest zoom is the only way plate text can ever grow with the plate:
	-- those texts are clones and never enter FONT_TARGETS.
function probes.scale( val )
	local rec = NP.npCurrentTarget and NP.npRoster:Get( NP.npCurrentTarget )
	if not rec then
		say( "scale: no plate over the current target" )
		return
	end
	local ctl = rec.h.scene
	if not (ctl and ctl:IsValid() and ctl.SetWidget3DSize) then
		say( "scale: SetWidget3DSize ABSENT on this client" )
		return
	end
	local k = tonumber( val )
	if not k or k < 0.5 or k > 3 then
		say( "scale: usage /mui np3d scale <0.5..3>" )
		return
	end
	local p = rec.h.w:GetPlacementPlain()
	local w2d = (type( p ) == "table") and p.sizeX or rec.h.wantSceneW
	ctl:SetWidget3DSize( rec.h.w,
		{ sizeX = w2d * k / NP.NP_3D_PX_PER_M, sizeY = 0 } )
	say( "scale: 2d untouched at " .. tostring( w2d ) .. "px, scene "
		.. tostring( w2d * k / NP.NP_3D_PX_PER_M ) .. "m"
		.. " - ZOOMED (text bigger too) or only STRETCHED sideways?" )
	return
end
	-- /mui np3d interact — what object.GetInteractorInfo carries beyond the
	-- flags we already read. info.extended is documented as a bool table keyed
	-- by the INTERACTION_* enum VALUES, and those names are undeclared globals
	-- in an addon state: reading one would cut the chunk. So walk it with
	-- pairs and print RAW keys — the numbers name themselves once the probe
	-- runs over a zone teleporter, a badge vendor and a soul master.
function probes.interact()
	local tid = avatar.IsExist() and avatar.GetTarget() or nil
	if not (tid and object.IsExist( tid )) then
		say( "interact: select a target first" )
		return
	end
	local info = type( object.GetInteractorInfo ) == "function"
		and object.GetInteractorInfo( tid ) or nil
	if type( info ) ~= "table" then
		say( "interact: no interactor info for this target" )
		return
	end
	say( "interact: hasInteraction=" .. tostring( info.hasInteraction )
		.. " questGiver=" .. tostring( info.isQuestGiver )
		.. " vendor=" .. tostring( info.isVendor )
		.. " teleport=" .. tostring( info.isTeleportMaster )
		.. " trainer=" .. tostring( info.isTrainer ) )
	local ext = info.extended
	if type( ext ) ~= "table" then
		say( "interact: extended ABSENT (" .. type( ext ) .. ")" )
		return
	end
	local n = 0
	for k, v in pairs( ext ) do
		n = n + 1
		say( "interact: ext[" .. tostring( k ) .. "] = " .. tostring( v ) )
	end
	say( "interact: " .. n .. " extended entries" )
	return
end
	-- /mui np3d threat — cost and coverage of the ersatz threat source BEFORE
	-- anything paints on it. GetPrimaryTarget answering for arbitrary units is
	-- a verdict from the v2 round; how many of OUR plates it answers for is
	-- the open number, and it decides whether the feature is worth its tick.
function probes.threat()
	if type( unit.GetPrimaryTarget ) ~= "function" then
		say( "threat: unit.GetPrimaryTarget ABSENT on this client" )
		return
	end
	local myId = avatar.IsExist() and avatar.GetId() or nil
	local n = { plates = 0, asked = 0, none = 0, me = 0, other = 0 }
	for id in NP.npRoster:Pairs() do
		n.plates = n.plates + 1
		-- Players stay out: threat is meaningless for them, and unit.*
		-- getters have bitten us on players before (HasBossPlate).
		if not object.IsPlayer( id ) then
			n.asked = n.asked + 1
			local t = unit.GetPrimaryTarget( id )
			if not t then n.none = n.none + 1
			elseif t == myId then n.me = n.me + 1
			else n.other = n.other + 1 end
		end
	end
	say( "threat: plates=" .. n.plates .. " asked=" .. n.asked
		.. " nil=" .. n.none .. " me=" .. n.me .. " other=" .. n.other )
	return
end
	-- /mui np3d tex [group] — named texture groups. common.Get*RelatedTextureGroup
	-- resolves a group by system name and RelatedTexturesLua:GetList() enumerates
	-- every texture in it: the only mechanism left that could hand us the stock
	-- quest and service icons BY NAME. optional=true keeps a miss from counting
	-- as an addon error, so sweeping candidate names is free.
function probes.tex( val )
	-- The candidate names are no longer guesses: "QuestIcons" is the
	-- listName the client itself passes around (avatar.
	-- GetInteractorQuestIconLayers), and the service names are the folders
	-- the stock overtip draws its marks from.
	local names = (val ~= nil and val ~= "") and { val } or {
		"QuestIcons", "QuestIconsLarge", "QuestIconsMedium", "QuestIconsSmall",
		"OvertipMarks", "DetectorIcons", "Common",
	}
	local found = 0
	for _, g in ipairs( names ) do
		local st = common.GetStateRelatedTextureGroup
			and common.GetStateRelatedTextureGroup( g, true ) or nil
		local ad = common.GetAddonRelatedTextureGroup
			and common.GetAddonRelatedTextureGroup( g, true ) or nil
		local grp = st or ad
		if grp and grp.GetList then
			found = found + 1
			local list = grp:GetList()
			local n = (type( list ) == "table") and #list or 0
			say( "tex group " .. g .. " (" .. (st and "state" or "addon")
				.. ") entries=" .. n )
			for i = 1, math.min( n, 15 ) do
				say( "  tex " .. i .. " " .. tostring( list[ i ] ) )
			end
		end
	end
	say( "tex: " .. found .. " group(s) resolved of " .. #names )
	-- What the mark pipeline itself gets: the resolver runs its own sweep
	-- (group objects first, then the per-texture getters) and remembers the
	-- door that opened. These three names must all resolve for the stock
	-- marks to appear over heads.
	for _, t in ipairs( { { "quest", "QuestHighSoloCommon" },
			{ "quest", "QuestDone" }, { "service", "MarkTrader" } } ) do
		local got = NP.NpStockTexture( t[ 1 ], t[ 2 ] )
		say( "tex resolve " .. t[ 1 ] .. "/" .. t[ 2 ] .. " = "
			.. tostring( got ~= nil ) .. " via " .. NP.NpTexHow( t[ 1 ] ) )
	end
	-- Which accessors this client publishes at all.
	local api = ""
	for _, fn in ipairs( { "GetStateRelatedTextureGroup",
			"GetAddonRelatedTextureGroup", "GetStateRelatedGroupTexture",
			"GetAddonRelatedGroupTexture", "GetStateRelatedTexture",
			"GetAddonRelatedTexture" } ) do
		api = api .. " " .. fn .. "=" .. tostring( type( common[ fn ] ) == "function" )
	end
	say( "tex api" .. api )
	-- The undocumented per-texture getters, which the mark pipeline itself
	-- will not touch until they are proven: no optional flag, no doc page,
	-- and a C-side raise would abort the chunk. Here that costs one slash
	-- command. Each attempt announces itself FIRST, so a line with no
	-- verdict after it is the verdict: that call is the one that bites.
	for _, fn in ipairs( { "GetStateRelatedGroupTexture",
			"GetAddonRelatedGroupTexture" } ) do
		local f = common[ fn ]
		if type( f ) == "function" then
			for _, g in ipairs( { "QuestIcons", "OvertipMarks" } ) do
				local probe = (g == "QuestIcons") and "QuestHighSoloCommon"
					or "MarkTrader"
				say( "tex direct try " .. fn .. " " .. g .. "/" .. probe )
				say( "tex direct " .. fn .. " " .. g .. " = "
					.. tostring( f( g, probe ) ~= nil ) )
			end
		end
	end
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	local plain = common.GetStateRelatedTexture -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
	if type( plain ) == "function" then
		say( "tex direct try GetStateRelatedTexture QuestHighSoloCommon" )
		say( "tex direct GetStateRelatedTexture = "
			.. tostring( plain( "QuestHighSoloCommon" ) ~= nil ) )
	end
	return
end
	-- /mui np3d quest — the quest flavours behind the mark on the current
	-- target: what the client knows about each quest it is offering or taking.
function probes.quest()
	local tid = avatar.IsExist() and avatar.GetTarget() or nil
	if not (tid and object.IsExist( tid )) then
		say( "quest: select a target first" )
		return
	end
	-- What the mark pipeline decided, and whether the client handed the art
	-- over. layersApi=true means the client's own resolver lives in this
	-- addon state, and then its answer is the one we draw.
	local iinfo = type( object.GetInteractorInfo ) == "function"
		and object.GetInteractorInfo( tid ) or nil
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	local layersApi = type( avatar.GetInteractorQuestIconLayers ) == "function" -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
	say( "quest: giver=" .. tostring( type( iinfo ) == "table" and iinfo.isQuestGiver )
		.. " secretFinisher=" .. tostring( type( iinfo ) == "table" and iinfo.isSecretFinisher )
		.. " layersApi=" .. tostring( layersApi ) )
	if layersApi then
		-- см. docs/lua-exceptions.md#3
		---@diagnostic disable-next-line: undefined-field
		local layers = avatar.GetInteractorQuestIconLayers( tid ) -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
		if type( layers ) == "table" then
			say( "quest layers list=" .. tostring( layers.listName )
				.. " icon=" .. tostring( layers.iconName )
				.. " front=" .. tostring( layers.iconFrontName )
				.. " outline=" .. tostring( layers.outlineName ) )
		end
	end
	-- Gated exactly like the production path: off a giver the client's
	-- resolver answers its catch-all scroll, which we must never draw.
	local name = (type( iinfo ) == "table"
		and (iinfo.isQuestGiver or iinfo.isSecretFinisher))
		and NP.NpQuestIconFor( tid ) or nil
	say( "quest icon=" .. tostring( name ) .. " texture="
		.. tostring( name and NP.NpStockTexture( "quest", name ) ~= nil )
		.. " via " .. NP.NpTexHow( "quest" ) )
	local q = type( object.GetInteractorQuests ) == "function"
		and object.GetInteractorQuests( tid ) or nil
	if type( q ) ~= "table" then
		say( "quest: no interactor quests" )
		return
	end
	for _, bucket in ipairs( { "readyToGive", "readyToAccept",
			"soonToGive", "soonToAccept" } ) do
		local b = q[ bucket ]
		if type( b ) == "table" then
			for i = 0, 9 do
				local qid = b[ i ]
				if not qid then break end
				local info = type( avatar.GetQuestInfo ) == "function"
					and avatar.GetQuestInfo( qid ) or nil
				if type( info ) == "table" then
					say( bucket .. "[" .. i .. "] type=" .. tostring( info.type )
						.. " repeat=" .. tostring( info.isRepeatable )
						.. " secret=" .. tostring( info.isSecret )
						.. " seq=" .. tostring( info.isInSecretSequence )
						.. " low=" .. tostring( info.isLowPriority )
						.. " pvp=" .. tostring( info.isPvP )
						.. " inst=" .. tostring( info.isForInstance )
						.. " auto=" .. tostring( info.isAutomatic ) )
				else
					say( bucket .. "[" .. i .. "] no quest info" )
				end
			end
		end
	end
	return
end
	-- /mui np3d markers — the interface-map marker types of the current zone:
	-- system name plus whether the engine hands out an icon texture for it.
	-- This is the one route left to REAL stock art for the portal mark; the
	-- quest marks have no texture source in the addon API at all (GetQuestInfo
	-- carries no icon, and GetOvertipTexture came back nil in game).
function probes.markers()
	if type( cartographer ) ~= "table" then
		say( "markers: no cartographer lib" )
		return
	end
	local zone = cartographer.GetCurrentZoneInfo()
	if not (zone and zone.zonesMapId) then
		say( "markers: no zonesMapId for this zone" )
		return
	end
	local list = cartographer.GetMapMarkers( zone.zonesMapId )
	if type( list ) ~= "table" then
		say( "markers: GetMapMarkers gave nothing" )
		return
	end
	local n = 0
	for _, mid in pairs( list ) do
		local info = cartographer.GetMarkerInfo( mid )
		local objs = cartographer.GetMapMarkerObjects( zone.zonesMapId, mid )
		local cnt = 0
		if type( objs ) == "table" then
			for i = 0, 199 do
				if not objs[ i ] then break end
				cnt = cnt + 1
			end
		end
		if info then
			n = n + 1
			say( "marker " .. n .. " sys=" .. tostring( info.sysName )
				.. " image=" .. tostring( info.image ~= nil )
				.. " prio=" .. tostring( info.priority )
				.. " objects=" .. cnt )
		end
	end
	say( "markers: " .. n .. " type(s) in this zone" )
	return
end
	-- /mui np3d unit — everything the v2 milestone wants to read off a unit,
	-- on the current target, in one line-set. GetQuality is the interesting
	-- one: UnitGetQuality.md promises UNIT_QUALITY_COMMON for players, unlike
	-- HasBossPlate which throws a C-side "not a Mob?" and kills the chunk.
function probes.unit()
	local tid = avatar.IsExist() and avatar.GetTarget() or nil
	if not (tid and object.IsExist( tid ) and object.IsUnit( tid )) then
		say( "unit: select a target first" )
		return
	end
	local isPlayer = object.IsPlayer( tid )
	say( "unit: id=" .. tostring( tid ) .. " player=" .. tostring( isPlayer )
		.. " enemy=" .. tostring( object.IsEnemy( tid ) )
		.. " friend=" .. tostring( object.IsFriend( tid ) )
		.. " type=" .. tostring( NP.NpUnitType( tid ) ) )
	say( "quality=" .. tostring( unit.GetQuality and unit.GetQuality( tid ) )
		.. " level=" .. tostring( unit.GetLevel and unit.GetLevel( tid ) )
		.. " mylevel=" .. tostring( unit.GetLevel
			and unit.GetLevel( avatar.GetId() ) ) )
	-- Tag APIs read as mob-only by their wording ("moб потэган игроком"),
	-- so they stay behind the player gate even in a probe.
	if not isPlayer then
		say( "tagged=" .. tostring( unit.IsTagged and unit.IsTagged( tid ) )
			.. " byMe=" .. tostring( unit.IsTaggedByMainPlayer
				and unit.IsTaggedByMainPlayer( tid ) ) )
	end
	-- IsPet also covers assistants. GetFollowerMaster works for them and
	-- returns nil quietly for units without a master.
	say( "incombat=" .. tostring( object.IsInCombat( tid ) )
		.. " pet=" .. tostring( object.IsPet( tid ) )
		.. " master=" .. tostring( unit.GetFollowerMaster
			and unit.GetFollowerMaster( tid ) ) )
	-- Ersatz threat: unlike unit.GetTarget (documented as avatar-or-my-target
	-- only), GetPrimaryTarget carries no such caveat. If it answers for an
	-- arbitrary mob, "aggro on me" becomes a 15-line feature.
	local pt = unit.GetPrimaryTarget and unit.GetPrimaryTarget( tid )
	say( "primaryTarget=" .. tostring( pt ) .. " isMe="
		.. tostring( pt ~= nil and pt == avatar.GetId() ) )
	-- Marker sources: which of the two the client offers for THIS unit
	-- decides whether our plate can reproduce the stock quest / portal icon
	-- exactly, or has to fall back to a glyph.
	-- Marker sources, in the order npMarkOf consults them. The quest buckets
	-- are what the corpus calls the way to COMPUTE a quest mark, and the
	-- interactor flags carry the services (teleport master = the portal).
	local q = type( object.GetInteractorQuests ) == "function"
		and object.GetInteractorQuests( tid ) or nil
	local function bucket( name )
		local b = type( q ) == "table" and q[ name ] or nil
		return (type( b ) == "table" and b[ 0 ] ~= nil) and "yes" or "no"
	end
	local info = type( object.GetInteractorInfo ) == "function"
		and object.GetInteractorInfo( tid ) or nil
	say( "overtipTex=" .. tostring( type( unit.GetOvertipTexture ) == "function"
			and unit.GetOvertipTexture( tid ) or nil )
		.. " hasQuest=" .. tostring( object.HasQuest( tid ) )
		.. " give=" .. bucket( "readyToGive" )
		.. " accept=" .. bucket( "readyToAccept" )
		.. " soonGive=" .. bucket( "soonToGive" )
		.. " soonAccept=" .. bucket( "soonToAccept" ) )
	local zt = NP.NpZoneMarkTextures()
	say( "zoneMarkTex: mail=" .. tostring( zt.mail ~= nil )
		.. " teleport=" .. tostring( zt.teleport ~= nil )
		.. " vendor=" .. tostring( zt.vendor ~= nil )
		.. " trainer=" .. tostring( zt.trainer ~= nil ) )
	say( "interactor: teleport=" .. tostring( info and info.isTeleportMaster )
		.. " vendor=" .. tostring( info and info.isVendor )
		.. " trainer=" .. tostring( info and info.isTrainer )
		.. " questGiver=" .. tostring( info and info.isQuestGiver )
		.. " mail=" .. tostring( info and info.isMailBox )
		.. " auction=" .. tostring( info and info.isAuction )
		.. " storage=" .. tostring( info and info.isDepositeBoxAccessor ) )
	return
end
function E.Diagnostics.DiagNp3d( sub, val )
	if probes[ sub ] then return probes[ sub ]( val ) end
	local bl = 0
	for _ in pairs( NP.npBlacklist ) do bl = bl + 1 end
	say( "enabled=" .. tostring( Config.profile and Config.profile.nameplatesEnabled )
		.. " ops=" .. tostring( NP.ops ~= false and NP.ops ~= nil )
		.. " ready=" .. tostring( NP.ops and NP.ops.ready() or false )
		.. " avatar=" .. tostring( avatar.IsExist() )
		.. " active=" .. tostring( NP.NpActive() )
		.. " overtipApi=" .. tostring( NP.NpOvertipSetter() )
		.. " ctxOvertipLoaded=" .. tostring( (common.GetAddonMainForm
			and common.GetAddonMainForm( "ContextOvertip" ) ~= nil) or false ) )
	say( "plates=" .. NP.npRoster:Count() .. " free=" .. #NP.npFree
		.. " allocated=" .. NP.npAllocated .. " blacklist=" .. bl
		.. " reused=" .. NP.npStat.reused
		.. " target=" .. tostring( NP.npCurrentTarget ) )
	say( "ticks=" .. NP.npStat.ticks .. " recons=" .. NP.npStat.recons
		.. " lastCands=" .. NP.npStat.cands .. " attaches=" .. NP.npStat.attaches
		.. " factoryNil=" .. NP.npStat.factoryNil
		.. " cannot=" .. NP.npStat.cannotOurs .. "/" .. NP.npStat.cannotAll )
	say( "cast selection grace=" .. NP.npStat.castGrace .. " return checks=" .. NP.npStat.castRechecks
		.. " resumed=" .. NP.npStat.castResumed )
	say( "scene failures add/remove=" .. NP.npStat.sceneAddFailed .. "/" .. NP.npStat.sceneRemoveFailed )
	local delta = ""
	for _, b in ipairs( { "late", "250", "500", "1k", "1k+" } ) do
		delta = delta .. " " .. b .. "=" .. ( NP.npStat.castDelta[ b ] or 0 )
	end
	say( "resizes=" .. NP.npStat.resizes .. " fades=" .. NP.npStat.fades
		.. " cutaways=" .. NP.npStat.cutaways
		.. " | castEarly=" .. NP.npStat.castEarly
		.. " castOnTime=" .. NP.npStat.castOnTime .. " delta" .. delta )
	local trec = NP.npCurrentTarget and NP.npRoster:Get( NP.npCurrentTarget )
	if trec then
		local tp = trec.h.w.GetPlacementPlain and trec.h.w:GetPlacementPlain()
		say( "target plate: widget=" .. trec.h.w:GetName()
			.. " 2dW=" .. tostring( type( tp ) == "table" and tp.sizeX )
			.. " sceneW=" .. tostring( trec.h.sceneW )
			.. " nameOnly=" .. tostring( trec.nameOnly and true or false )
			.. " markOnly=" .. tostring( trec.markOnly and true or false ) )
	end
	if not avatar.IsExist() then return end
	-- Live filter breakdown over the current unit list: how many ids fall at
	-- each npWanted step. Slash context — engine calls + logging are legal.
	local list = avatar.GetUnitList()
	if type( list ) ~= "table" then say( "GetUnitList: not a table" ); return end
	local myId = avatar.GetId()
	local n = { total = #list, black = 0, gone = 0, self = 0, dead = 0,
		sel = 0, far = 0, rel = 0, want = 0, nocombat = 0, pet = 0 }
	local byType = {}
	for i = 1, #list do
		local id = list[ i ]
		if NP.npBlacklist[ id ] then n.black = n.black + 1
		elseif not object.IsExist( id ) then n.gone = n.gone + 1
		elseif id == myId then n.self = n.self + 1
		elseif object.IsDead( id ) then n.dead = n.dead + 1
		elseif not unit.CanSelectTarget( id ) then n.sel = n.sel + 1
		else
			local dist = NP.distances[ id ]
			if dist == nil then dist = object.GetDistance( id ) end
			if dist and dist > Config.profile.npMaxDistance then n.far = n.far + 1
			else
				local utype = NP.NpUnitType( id )
				if not NP.NpT( utype, "Enabled" ) then n.rel = n.rel + 1
				elseif Config.profile.npCombatOnly and id ~= NP.npCurrentTarget
						and not object.IsInCombat( id ) then
					n.nocombat = n.nocombat + 1
				elseif (Config.profile.npHideFriendlyPets or Config.profile.npHideEnemyPets)
						and NP.NpIsMinion( id ) then
					n.pet = n.pet + 1
				else
					n.want = n.want + 1
					byType[ utype ] = (byType[ utype ] or 0) + 1
				end
			end
		end
	end
	say( "units=" .. n.total .. " want=" .. n.want .. " | black=" .. n.black
		.. " gone=" .. n.gone .. " self=" .. n.self .. " dead=" .. n.dead
		.. " nosel=" .. n.sel .. " far=" .. n.far .. " filtered=" .. n.rel
		.. " nocombat=" .. n.nocombat .. " pet=" .. n.pet )
	local types = ""
	for _, t in ipairs( NP.types ) do
		types = types .. " " .. t .. "=" .. ( byType[ t ] or 0 )
	end
	say( "types" .. types )
	-- Debuff-pipeline probe over the current target: counts per filter step.
	local tid = avatar.GetTarget()
	if not (tid and object.IsExist( tid ) and object.HasBuffManager( tid )) then return end
	local buffs = object.GetBuffsInfo( tid, true, true )
	local b = { total = 0, tex = 0, neg = 0, mine = 0 }
	if type( buffs ) == "table" then
		for buffId, info in pairs( buffs ) do
			b.total = b.total + 1
			if info and info.texture then b.tex = b.tex + 1 end
			if info and info.isPositive == false then
				b.neg = b.neg + 1
				local caster = E.Formatting.BuffCasterId( info, buffId )
				if caster == myId then b.mine = b.mine + 1 end
			end
		end
	end
	say( "target buffs=" .. b.total .. " withTex=" .. b.tex
		.. " negative=" .. b.neg .. " mine=" .. b.mine )
end
