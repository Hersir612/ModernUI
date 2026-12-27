-- SPDX-License-Identifier: GPL-3.0-or-later

local Diagnostics = E.Diagnostics
local Formatting = E.Formatting
local Stock = E.Stock

-- Diagnostic: list ALL stock addons. Writes to Personal/Logs/mods.txt via
-- common.LogInfo (more reliable than chatSay; no truncation on long messages).
function Diagnostics.DiagListAddons()
	local function log( msg ) common.LogInfo("ModernUI", tostring( msg )) end
	local addons = common.GetStateManagedAddons()
	if type( addons ) ~= "table" then
		log( "[addons] not a table: " .. type( addons ) )
		return
	end
	local total = 0
	for _, a in ipairs( addons ) do
		if a and a.name then
			total = total + 1
			log( "[addons] " .. a.name .. " state=" .. tostring( a.state ) )
		end
	end
	log( "[addons] total=" .. total )
end

-- Diagnostic: dump the soul/talent/exp managed-addon states + the
-- ContextActionbar widget tree (action slots collapsed) to mods.txt, so the
-- spark-bar click target and the residual stock-bar texture can be wired
-- against real names. Trigger: /mui dumpstock.
-- Focused dump of just the SoulTalents addon tree (no action-bar noise), so the
-- whole thing fits the push-log tail. Run it with the soul-talents window CLOSED
-- to see which child is hidden (= the window widget we toggle on the spark click).
function Diagnostics.DiagDumpSoul()
	local function log( m ) common.LogInfo("ModernUI", tostring( m )) end
	local form = common.GetAddonMainForm("SoulTalents")
	if not form then log( "[soul] GetAddonMainForm -> nil" ); return end
	log( string.format( "[soul] mainForm '%s' vis=%s visEx=%s",
		tostring( form:GetName() ),
		tostring( form:IsVisible() ),
		tostring( form:IsVisibleEx() ) ) )
	local function walk( w, prefix, depth )
		if depth > 4 then return end
		local kids = w:GetNamedChildren()
		if type( kids ) ~= "table" then return end
		for _, c in ipairs( kids ) do
			log( string.format( "[soul] %s%s vis=%s", prefix,
				tostring( c:GetName() or "?" ),
				tostring( c:IsVisible() ) ) )
			walk( c, prefix .. "  ", depth + 1 )
		end
	end
	walk( form, "  ", 0 )
	Formatting.ChatSay("notice", "[MUI] SoulTalents дамп → mods.txt")
end

-- ADDON_STATE_* is an enum with no documented numeric values, so keep a reverse
-- map to log "3 (ADDON_STATE_LOADED)" instead of a bare "3". Read the constants
-- by NAME, the way DataBars/OnAddonLoadStateChanged already do: a lookup through
-- rawget(_G, …) came back nil on the live client (the addon runs in its own
-- environment, so the engine enums are not in its _G) and logged "1 (?)".
-- Guarded per constant: a missing one must not make a nil table key.
local ADDON_STATE_NAMES = {}
local function nameAddonState( value, name )
	if value ~= nil then ADDON_STATE_NAMES[ value ] = name end
end
nameAddonState( ADDON_STATE_NOT_INITED, "ADDON_STATE_NOT_INITED" )
nameAddonState( ADDON_STATE_NOT_LOADED, "ADDON_STATE_NOT_LOADED" )
nameAddonState( ADDON_STATE_LOADING,    "ADDON_STATE_LOADING"    )
nameAddonState( ADDON_STATE_LOADED,     "ADDON_STATE_LOADED"     )
nameAddonState( ADDON_STATE_UNLOADING,  "ADDON_STATE_UNLOADING"  )
nameAddonState( ADDON_STATE_RELOADING,  "ADDON_STATE_RELOADING"  )

local function dumpPlatesForm( plates, log )
	log( string.format( "[plates] mainForm '%s' vis=%s visEx=%s",
		tostring( plates:GetName() ),
		tostring( plates:IsVisible() ),
		tostring( plates:IsVisibleEx() ) ) )
	-- Census: every DIRECT named child + its own named-children count. Run
	-- with mobs on screen: if the stock world nameplates are named widgets
	-- they surface here (the depth-capped tree below truncates too early).
	-- Only 5 rows = they are unnamed/internal and can't be hidden via the tree.
	local direct = plates:GetNamedChildren()
	if type( direct ) == "table" then
		log( "[plates] census: " .. #direct .. " direct named children" )
		for _, c in ipairs( direct ) do
			local kids = c:GetNamedChildren()
			log( string.format( "[plates] census '%s' vis=%s kids=%d",
				tostring( c:GetName() or "?" ), tostring( c:IsVisible() ),
				type( kids ) == "table" and #kids or 0 ) )
		end
	end
	-- Verdicts FIRST: they are the answer we need, and they survive the
	-- push-log.bat tail truncation even when the tree dump below is long.
	for setting, names in pairs( Stock.PLATES_CHILDREN ) do
		for _, path in ipairs( names ) do
			-- Resolved along its real path, plus a recursive probe of the LAST
			-- segment: that is what found the pet bar (path "Pet" was missing, but
			-- "PetBar" existed deeper, under Avatar).
			local leaf      = string.match( path, "[^/]+$" ) or path
			local resolved  = Stock:Child( plates, path )
			local recursive = plates:GetChildUnchecked( leaf, true )
			local found     = resolved or recursive
			local verdict   = "MISSING"
			if resolved then verdict = "resolved"
			elseif recursive then verdict = "ELSEWHERE (recursive hit on '" .. leaf .. "')" end
			log( string.format( "[plates] %s -> '%s': %s vis=%s", setting, path, verdict,
				found and tostring( found:IsVisible() ) or "-" ) )
		end
	end
	-- Plates also owns the nameplates drawn over every visible mob, so the tree
	-- can be huge. Cap it and say so rather than silently flooding mods.txt.
	local budget = 200
	local function walk( w, prefix, depth )
		if depth > 3 then return end
		local kids = w:GetNamedChildren()
		if type( kids ) ~= "table" then return end
		for _, c in ipairs( kids ) do
			if budget <= 0 then return end
			budget = budget - 1
			log( string.format( "[plates] tree %s%s vis=%s", prefix,
				tostring( c:GetName() or "?" ),
				tostring( c:IsVisible() ) ) )
			walk( c, prefix .. "  ", depth + 1 )
		end
	end
	walk( plates, "  ", 0 )
	if budget <= 0 then log( "[plates] tree TRUNCATED at 200 lines (depth<=3)" ) end
end

-- Diagnostic: per-name verdict for every PLATES_CHILDREN entry + the Plates
-- widget tree, so the useStock* toggles can be wired against the names the live
-- client actually uses (it is how the stock pet bar was found under
-- Avatar/PetBar, see PLATES_CHILDREN). Trigger: /mui dumpplates.
-- ASCII-only log/chat strings here: CI re-encodes to cp1251 only Locales/rus.lua.
function Diagnostics.DiagDumpPlates()
	local function log( m ) common.LogInfo("ModernUI", tostring( m )) end
	local state, petLike = "NOT FOUND", {}
	local addons = common.GetStateManagedAddons()
	if type( addons ) == "table" then
		for _, a in ipairs( addons ) do
			if a and a.name then
				if a.name == "Plates" then
					state = tostring( a.state )
						.. " (" .. ( ADDON_STATE_NAMES[ a.state ] or "?" ) .. ")"
				end
				-- The stock pet frame may not live under Plates at all — list any
				-- managed addon whose name hints at pets so we can look there next.
				local n = string.lower( a.name )
				if n:find( "pet" ) or n:find( "minion" ) or n:find( "follow" ) then
					petLike[ #petLike + 1 ] = a.name .. "=" .. tostring( a.state )
				end
			end
		end
	end
	log( "[plates] managed state=" .. state )
	if #petLike > 0 then log( "[plates] pet-ish managed addons: " .. table.concat( petLike, ", " ) ) end

	local plates = common.GetAddonMainForm("Plates")
	if plates then
		dumpPlatesForm( plates, log )
		Formatting.ChatSay("notice", "[MUI] Plates dump -> mods.txt")
		return
	end
	-- Every useStock* toggle is off, so applyStockPlates() unloaded the addon and
	-- there is no tree to inspect. Load it, dump once the engine has built the
	-- widgets, then hand control back to applyStockPlates() so the user's setting
	-- (including the unload) is restored.
	log( "[plates] mainForm nil -> StateLoadManagedAddon, dumping in 2s" )
	Formatting.ChatSay("notice", "[MUI] Plates unloaded: loading it, dump in 2s -> mods.txt")
	common.StateLoadManagedAddon("Plates")
	Diagnostics:ScheduleTimer( function()
		local f = common.GetAddonMainForm("Plates")
		if f then
			dumpPlatesForm( f, log )
		else
			log( "[plates] STILL nil 2s after StateLoadManagedAddon" )
		end
		Stock.ApplyStockPlates()
		Formatting.ChatSay("notice", "[MUI] Plates dump -> mods.txt")
	end, 2 )
end

-- Diagnostic: census of the map-layer stock addons. History (user memory):
-- hiding the MAP frames once accidentally killed the over-head labels
-- (HP + name) for every mob and player — so the overtip layer lives under
-- ContextOvertip (the name says it) or Map, not under Plates and not behind
-- the healthbar game options. Run with mobs on screen: direct named children
-- + visibility + named-kids count per form, /mui dumpovertip.
function Diagnostics.DiagDumpOvertip()
	local function log( m ) common.LogInfo( "ModernUI", tostring( m ) ) end
	for _, addonName in ipairs( { "ContextOvertip", "Map" } ) do
		local form = common.GetAddonMainForm( addonName )
		if not form then
			log( "[overtip] '" .. addonName .. "' form: NIL" )
		else
			log( string.format( "[overtip] '%s' vis=%s visEx=%s", addonName,
				tostring( form:IsVisible() ), tostring( form:IsVisibleEx() ) ) )
			local kids = form:GetNamedChildren()
			if type( kids ) ~= "table" then
				log( "[overtip]   no named children" )
			else
				log( "[overtip]   " .. #kids .. " direct named children" )
				for _, c in ipairs( kids ) do
					local sub = c:GetNamedChildren()
					log( string.format( "[overtip]   '%s' vis=%s kids=%d",
						tostring( c:GetName() or "?" ),
						tostring( c:IsVisible() ),
						type( sub ) == "table" and #sub or 0 ) )
				end
			end
		end
	end
	Formatting.ChatSay( "notice", "[MUI] overtip census -> mods.txt" )
end

-- Diagnostic: walk the game-options tree (pages > groups > blocks > options)
-- and log one line per option — sysCustomId, localized name, current/count.
-- Goal: find the option that governs the stock over-head HP bars, so the
-- nameplates module can flip it (the per-unit overtip setter does not exist
-- on the live client, and the per-mob plate widgets are unnamed). Optional
-- substring filter matches the lowercased name OR sysCustomId. Collection
-- id tables are indexed from 0 (engine convention) — hence the while loops.
function Diagnostics.DiagDumpOpts( filter )
	local function log( m ) common.LogInfo( "ModernUI", tostring( m ) ) end
	local function w2s( ws )
		if ws == nil then return "" end
		local s = userMods.FromWString( ws )
		return s and tostring( s ) or ""
	end
	-- lowerCp1251 (BagsModel.lua): a Cyrillic filter like "полос" never matches
	-- "Полоски" without folding the cp1251 capitals by hand.
	filter = (filter and filter ~= "") and Formatting.LowerCp1251( filter ) or nil
	-- The option tree may be unpopulated until an explicit refresh (the
	-- EVENT_OPTION_CHANGED doc mandates options.Update() before reads).
	options.Update()
	-- Header line: even a zero-match run leaves evidence in the log.
	log( "[opts] walk start, filter=" .. (filter and ("'" .. filter .. "'") or "none") )
	local total, shown, budget = 0, 0, 400
	-- Client 18.0: the id lists of options.Get*Ids are indexed from 1.
	local pages = options.GetPageIds() or {}
	local nPages = #pages
	for _, pageId in ipairs( pages ) do
		local pInfo = options.GetCollectionInfo( pageId )
		local pName = w2s( pInfo and pInfo.name )
		for _, groupId in ipairs( options.GetGroupIds( pageId ) or {} ) do
			local gInfo = options.GetCollectionInfo( groupId )
			local gName = w2s( gInfo and gInfo.name )
			for _, blockId in ipairs( options.GetBlockIds( groupId ) or {} ) do
				for _, optId in ipairs( options.GetOptionIds( blockId ) or {} ) do
					total = total + 1
					local info = options.GetOptionInfo( optId )
					-- First run came back "108 total, 0 logged": every info
					-- was nil (pre-Update ids?). Probe the first few misses.
					if not info and total <= 3 then
						log( "[opts] probe: GetOptionInfo nil for optId="
							.. tostring( optId ) )
					end
					if info then
						local name = w2s( info.name )
						local sysId = tostring( info.sysCustomId or "" )
						local hay = Formatting.LowerCp1251( name .. " " .. sysId )
						if (not filter or string.find( hay, filter, 1, true ))
								and budget > 0 then
							budget = budget - 1
							shown = shown + 1
							log( string.format(
								"[opts] %s > %s | sys='%s' | '%s' | cur=%s/%s",
								pName, gName, sysId, name,
								tostring( info.currentIndex ),
								tostring( info.valueCount ) ) )
						end
					end
				end
			end
		end
	end
	if budget <= 0 then log( "[opts] TRUNCATED at 400 lines - use a filter" ) end
	-- Page/total counts in CHAT: if they read 0 the tree is empty and the
	-- log is legitimately silent — report the numbers, not just "saved".
	Formatting.ChatSay( "notice", "[MUI] opts: pages=" .. nPages .. " options=" .. total
		.. " logged=" .. shown .. " -> mods.txt" )
end

-- Report whether this client loads the shared core scripts (WidgetCore) into an
-- addon environment. Everything hangs off that answer: under WidgetCore a widget
-- handle is a TWidget table (GetRaw() unwraps it, children are filed under
-- "wt"..name, CreateChildByDesc takes a third "name" argument), while a bare
-- client hands out raw widgets where all three of those are absent -- and the
-- third argument is silently dropped instead of renaming the clone.
-- ASCII only: mods.txt writes Cyrillic as '?'.
function Diagnostics.DiagEnv()
	local function log( m ) common.LogInfo("ModernUI", tostring( m )) end
	local function yn( v ) return v and "yes" or "no" end

	local mfType = type( mainForm )
	log( string.format( "[env] mainForm type=%s getraw=%s", mfType,
		-- см. docs/lua-exceptions.md#4
		---@diagnostic disable-next-line: undefined-field
		yn( mainForm and mainForm.GetRaw ~= nil ) ) )
	log( string.format( "[env] apitype=%s IsTWidget=%s GetTWidget=%s",
		yn( rawget( _G, "apitype" ) ~= nil ),
		yn( rawget( _G, "IsTWidget" ) ~= nil ),
		yn( rawget( _G, "GetTWidget" ) ~= nil ) ) )
	log( string.format( "[env] common.IsWidget=%s verdict=%s",
		yn( common.IsWidget ~= nil ),
		yn( common.IsWidget and mainForm and common.IsWidget( mainForm ) ) ) )
	-- WidgetCore files every named child of a form under "wt"..name on the
	-- TWidget table itself; on a raw userdata handle there is nothing to read.
	if mfType == "table" then
		log( string.format( "[env] wtchild PlayerGroup=%s",
			yn( rawget( mainForm, "wtPlayerGroup" ) ~= nil ) ) )
	else
		log( "[env] wtchild: mainForm is not a table, skipped" )
	end

	-- Naming a clone at creation is a TWidget affordance, not an engine one: the
	-- native call takes exactly (self, desc) and RAISES on anything longer --
	-- "Widgets::LuaCreateChildByDesc: wrong params count (4, should be 2)",
	-- measured on the live client 2026-08-22, which also kills the rest of the
	-- handler. So probe it only where the wrapper actually exists.
	-- см. docs/lua-exceptions.md#4
	---@diagnostic disable-next-line: undefined-field
	if mainForm and mainForm.GetRaw then
		local tpl = mainForm:GetChildChecked( "UIButton", false )
		local desc = tpl and tpl:GetWidgetDesc()
		if desc then
			local PROBE = "MuiEnvProbe"
			-- см. docs/lua-exceptions.md#4
			---@diagnostic disable-next-line: redundant-parameter
			local clone = mainForm:CreateChildByDesc( desc, false, PROBE )
			if clone and clone.IsValid and clone:IsValid() then
				local got = clone:GetName() or "?"
				log( string.format( "[env] createchild3 name=%s match=%s", got,
					yn( got == PROBE ) ) )
				clone:DestroyWidget()
			else
				log( "[env] createchild3: clone did not materialize" )
			end
		else
			log( "[env] createchild3: no UIButton template desc" )
		end
	else
		log( "[env] createchild3: skipped, no TWidget wrapper (engine takes 2 params)" )
	end
	Formatting.ChatSay( "notice", "env dump -> mods.txt" )
end

-- Which handles this client compares and indexes BY VALUE (isindexableudata):
-- ObjectId, SpellId, a buff instance, a BuffId resource, UniqueId, WString and
-- a widget -- each obtained twice, independently, then compared with ==, used
-- as a table key and, where the card gives the method, with IsEqual. Also
-- whether a config section keeps a ResourceId across a reload (rulebook O.11,
-- O.12): run it twice with an add-on reload in between; the second run reads
-- the section the first one wrote before writing again. ASCII only: mods.txt
-- writes Cyrillic as '?'. Every risky call is logged before it is made.
function Diagnostics.DiagUdata()
	local function log( m ) common.LogInfo("ModernUI", tostring( m )) end
	local function yn( v ) return v and "yes" or "no" end
	local hasApiType = rawget( _G, "apitype" ) ~= nil
	local isIdx = rawget( _G, "isindexableudata" )
	local function tn( v )
		if v == nil then return "nil" end
		local at = hasApiType and apitype( v ) or "?"
		return type( v ) .. "/" .. tostring( at )
	end
	log( "[udata] isindexableudata=" .. yn( isIdx ~= nil ) .. " apitype=" .. yn( hasApiType ) )

	-- a and b: the same thing, obtained by two separate calls.
	local function report( label, a, b, hasIsEqual )
		if a == nil or b == nil then
			log( "[udata] " .. label .. ": nil, skipped" )
			return
		end
		local t = {}
		t[ a ] = true
		local isEq = "n/a"
		if hasIsEqual then isEq = yn( a:IsEqual( b ) ) end
		log( string.format( "[udata] %s: %s indexable=%s eq=%s key=%s IsEqual=%s",
			label, tn( a ), isIdx and yn( isIdx( a ) ) or "?",
			yn( a == b ), yn( t[ b ] ~= nil ), isEq ) )
	end

	if not avatar.IsExist() then
		log( "[udata] no avatar, skipped" )
		return
	end
	local id = avatar.GetId()
	report( "ObjectId", id, avatar.GetId(), false )
	local uid = avatar.GetUniqueId()
	report( "UniqueId", uid, avatar.GetUniqueId(), false )
	local spell = avatar.GetHearthStoneSpell()
	report( "SpellId", spell, avatar.GetHearthStoneSpell(), true )

	local buffs = object.GetBuffs( id )
	local inst = type( buffs ) == "table" and buffs[ 1 ] or nil
	local buffs2 = object.GetBuffs( id )
	report( "buff instance", inst, type( buffs2 ) == "table" and buffs2[ 1 ] or nil, false )
	local buffRes
	if inst then
		local info = object.GetBuffInfo( inst )
		local info2 = object.GetBuffInfo( inst )
		buffRes = info and info.buffId or nil
		report( "BuffId resource", buffRes, info2 and info2.buffId or nil, true )
	else
		log( "[udata] BuffId resource: no buff on the avatar, skipped" )
	end

	local form2 = common.GetAddonMainForm( common.GetAddonName() )
	report( "widget mainForm", mainForm, form2, true )
	-- WString: the card says its comparison operators are overloaded (that is
	-- what `eq` measures) and gives it a Compare method; neither is a key by value.
	local ws, ws2 = userMods.ToWString( "probe" ), userMods.ToWString( "probe" )
	report( "WString", ws, ws2, false )
	if ws.Compare then
		log( "[udata] WString Compare(other, true)=" .. tostring( ws:Compare( ws2, true ) ) )
	else
		log( "[udata] WString Compare: no such method" )
	end

	-- O.12: a ResourceId through a config section.
	local SECTION = "MUI_udata_probe"
	local prev = userMods.GetGlobalConfigSection( SECTION )
	local runs = 0
	if type( prev ) == "table" then
		runs = tonumber( prev.n ) or 0
		log( string.format( "[udata] section from run %d: spell=%s buff=%s uid=%s",
			runs, tn( prev.spell ), tn( prev.buff ), tn( prev.uid ) ) )
		if spell ~= nil then
			log( "[udata] section spell == live spell: " .. yn( prev.spell == spell ) )
		end
		if uid ~= nil then
			log( "[udata] section uid == live uid: " .. yn( prev.uid == uid ) )
		end
	else
		log( "[udata] section from an earlier run: none (first run, or it did not survive)" )
	end
	log( "[udata] writing the section: n, spell, buff, uid" )
	userMods.SetGlobalConfigSection( SECTION, { n = runs + 1, spell = spell, buff = buffRes, uid = uid } )
	local back = userMods.GetGlobalConfigSection( SECTION )
	if type( back ) == "table" then
		log( string.format( "[udata] section read back now: n=%s spell=%s buff=%s uid=%s",
			tostring( back.n ), tn( back.spell ), tn( back.buff ), tn( back.uid ) ) )
	else
		log( "[udata] section read back now: " .. tn( back ) )
	end
	Formatting.ChatSay( "notice", "udata probe -> mods.txt; reload the add-on and run it again" )
end

function Diagnostics.DiagDumpStock()
	local function log( m ) common.LogInfo("ModernUI", tostring( m )) end
	-- Widget tree first (it's long); addon states last so they survive the
	-- push-log.bat tail-500 truncation.
	local form = common.GetAddonMainForm("ContextActionbar")
	if form then
		local skip = { ActionBar = true, AddLeft = true, AddRight = true, AddSide01 = true, AddSide02 = true }
		local function dump( w, prefix )
			local kids = w:GetNamedChildren()
			if type( kids ) ~= "table" then return end
			for _, c in ipairs( kids ) do
				local nm  = c:GetName() or "?"
				local vis = c:IsVisible()
				log( string.format( "[stock] %s%s vis=%s", prefix, nm, tostring( vis ) ) )
				if not skip[ nm ] then dump( c, prefix .. "  " ) end
			end
		end
		log( "[stock] ContextActionbar tree (action slots collapsed):" )
		dump( form, "  " )
	else
		log( "[stock] ContextActionbar: NO MAIN FORM" )
	end
	-- Managed-addon states (logged LAST). Explicitly report SoulTalents so we
	-- know whether the soul-talents window can be opened via StateLoad at all.
	local soulState, total = "NOT FOUND", 0
	local addons = common.GetStateManagedAddons()
	if type( addons ) == "table" then
		for _, a in ipairs( addons ) do
			if a and a.name then
				total = total + 1
				if a.name == "SoulTalents" then soulState = tostring( a.state ) end
				local n = string.lower( a.name )
				if n:find( "soul" ) or n:find( "talent" ) or n:find( "spark" ) then
					log( "[stock] addon " .. a.name .. " state=" .. tostring( a.state ) )
				end
			end
		end
	end
	log( "[stock] SoulTalents managed state=" .. soulState .. " (total managed=" .. total .. ")" )
	-- SoulTalents own tree + visibility, to find the real window widget to toggle.
	local stForm = common.GetAddonMainForm("SoulTalents")
	if not stForm then
		log( "[stock] SoulTalents: GetAddonMainForm -> nil" )
	else
		log( string.format( "[stock] SoulTalents mainForm '%s' vis=%s visEx=%s",
			tostring( stForm:GetName() ),
			tostring( stForm:IsVisible() ),
			tostring( stForm:IsVisibleEx() ) ) )
		local function dumpST( w, prefix, depth )
			if depth > 3 then return end
			local kids = w:GetNamedChildren()
			if type( kids ) ~= "table" then return end
			for _, c in ipairs( kids ) do
				log( string.format( "[stock] ST %s%s vis=%s", prefix,
					tostring( c:GetName() or "?" ),
					tostring( c:IsVisible() ) ) )
				dumpST( c, prefix .. "  ", depth + 1 )
			end
		end
		dumpST( stForm, "  ", 0 )
	end
	Formatting.ChatSay("notice", "[MUI] стоковый дамп → mods.txt (push-log.bat)")
end

function Diagnostics:Register()
	self:Listen( "EVENT_ADDON_REDUCE_PERFOMANCE", function( owner, params ) owner.OnPerfReducePerformance( params ) end )
	self:Listen( "EVENT_FPS_RANGE_CHANGED", function( owner, params ) owner.OnPerfFpsRangeChanged( params ) end )
end

function Diagnostics:Shutdown()
	Diagnostics.PerfStopRaw()
end
