-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local NP = E.Nameplates

-- Per-plate filters use the same groups as party/raid frames.
local lists = {}

local function nameKey( name )
	if not name then return end
	local key = name:gsub( "<[^>]+>", "" ):match( "^%s*(.-)%s*$" )
	if key ~= "" then return E.Formatting.LowerCp1251( key ) end
end

local function lookup( spec, name, id )
	if not spec or spec == "" then return end
	local entries = lists[ spec ]
	if not entries then
		entries = {}
		local n = 0
		for token in spec:gmatch( "[^,;\n]+" ) do
			local key, hex = token:match( "^(.-)%s*=%s*#(%x%x%x%x%x%x)%s*$" )
			key = nameKey( key or token )
			if key and not entries[ key ] then
				n = n + 1
				local color
				if hex then
					color = { r=tonumber(hex:sub(1,2),16)/255, g=tonumber(hex:sub(3,4),16)/255,
						b=tonumber(hex:sub(5,6),16)/255, a=1 }
				end
				entries[ key ] = { rank=n, color=color }
			end
		end
		lists[ spec ] = entries
	end
	local byName, byId = entries[ name ], entries[ id ]
	if byId and (not byName or byId.rank < byName.rank) then return byId end
	return byName
end

function NP.NpListEntry( spec, name, id )
	if spec and spec ~= "" then return lookup( spec, nameKey( name ), id and nameKey( tostring( id ) ) ) end
end

function NP.NpClearLists() lists = {} end


local function matchAura( info )
	local s, pos = Config.profile, info.isPositive
	if not info.texture or info.isNeedVisualize == false then return end
	local duration = info.durationMs or 0
	if duration > 0 and info.remainingMs == 0 then return end
	if s.npAuraTime > 0 and duration > s.npAuraTime * 1000 then return end
	local rule, defensive
	if s.npAuraList ~= "" or s.npAuraBlock ~= "" or (pos and s.npAuraDefense ~= "") then
		local name = info.name and nameKey( userMods.FromWString( info.name ) )
		local sys = nameKey( info.sysName )
		if lookup( s.npAuraBlock, name, sys ) then return end
		rule = lookup( s.npAuraList, name, sys )
		if pos then defensive = lookup( s.npAuraDefense, name, sys ) end
	end
	if s.npAuraStrict and not rule then return end
	return true, rule, defensive
end

-- Only ask for a producer when the source affects inclusion or sort.
-- An event may carry a caster missing from a subsequent stack refresh.
local function source( info, id, ownId, casters, special )
	local s, pos = Config.profile, info.isPositive
	local mineOnly = (special and s.npAuraSource == "mine") or (not special and not pos and s.npDebuffsOnlyMine)
	local mine
	if ownId and (mineOnly or not special) then
		local caster = info.casterId or (casters and casters[ id ])
		if not caster then
			if object.IsValidBuff and not object.IsValidBuff( id ) then return end
			caster = E.Formatting.BuffCasterId( info, id )
		end
		mine = caster == ownId
	end
	if mineOnly and not mine then return end
	return true, mine
end

local function aura( info, id, index, ownId, casters )
	local eligible, rule, defensive = matchAura( info )
	if not eligible then return end
	local s, g, pos = Config.profile, info.groups or {}, info.isPositive
	local control = not pos and s.npAuraControl and E.Auras.IsControl( g )
	local magic = s.npAuraMagic and (g.magics or g.stackablemagics)
	local important = defensive or (s.npAuraImportant and g.buffsofinterest)
	local slow = not pos and s.npAuraSlows and g.movementimpairing
	local special = control or important or slow or magic or rule
	if pos and not special and not s.npAuraBuffs then return end
	local allowed, mine = source( info, id, ownId, casters, special )
	if not allowed then return end
	local rank = (control and 1) or (important and 2) or (magic and 3) or (slow and 4) or (mine and 5 or 6)
	return { id=id, tex=info.texture, stack=info.stackCount or 0, index=index,
		rank=rank, listed=rule and rule.rank, positive=pos, control=control, remaining=info.remainingMs,
		priority=info.priority, showTime=info.isNeedVisualizeDuration ~= false,
		color=rule and rule.color or defensive and defensive.color or (magic and s.colors.npChannel)
			or (important and s.colors.npDanger) or (slow and s.colors.npQuestTint) }
end

local function before( a, b )
	if a.listed ~= b.listed then return (a.listed or math.huge) < (b.listed or math.huge) end
	if a.rank ~= b.rank then return a.rank < b.rank end
	if a.rank == 1 then
		-- ENUM_UIBuffPriority is ordered. Prefer longer control at equal priority.
		local ap, bp = a.priority or 0, b.priority or 0
		if ap ~= bp then return ap > bp end
		local ar, br = a.remaining or 0, b.remaining or 0
		if ar ~= br then return ar > br end
	end
	return a.index < b.index
end

local function limit() return math.max( 1, math.min( 12, Config.profile.npMaxDebuffs or 4 ) ) end
-- Leave room for a compact duration even at the 12 px minimum icon
-- size. With timers off the slot pitch stays exactly icon size plus two.
local function grid()
	local step = NP.NpDebuffRowH()
	local dx = Config.profile.npAuraTimers and math.max( 18, step ) or step
	local dy = Config.profile.npAuraTimers and step+NP.view.auraTimerHeight or step
	local cols = math.min( limit(), math.max( 1, Config.profile.npAuraPerRow ), math.floor( 252 / dx ) )
	return dx, dy, cols, math.ceil( limit()/cols )
end

function NP.NpAuraHeight()
	local _, dy, _, rows = grid()
	local positive = Config.profile.npAuraBuffs or Config.profile.npAuraImportant or Config.profile.npAuraMagic
		or Config.profile.npAuraList ~= "" or Config.profile.npAuraDefense ~= ""
	local control = Config.profile.npAuraControl and 30 + (Config.profile.npAuraTimers and NP.view.auraTimerHeight or 0) or 0
	return math.max( control, rows*dy*(positive and 2 or 1) )
end

function NP.NpPlaceAuras( h, entries )
	local s, icon = Config.profile, NP.NpDebuffIcon()
	local dx, dy, cols, rows = grid()
	local negative, positive = 0, 0
	for _, e in ipairs( entries ) do
		if e.positive then positive = positive+1 elseif not e.control then negative = negative+1 end
		-- Two digits and a unit need 21 px. Even twelve slots fit the
		-- 252 px grid, so reserving this space never changes the row count.
		if s.npAuraTimers and dx < 21 and not e.control and e.ends and (e.remaining or 0) >= 60000 then
			dx = 21
		end
	end
	local neg, pos = 0, 0
	for _, e in ipairs( entries ) do
		local x, y = h.pad, h.top
		if e.control then
			e.size = math.max( 28, icon )
			-- A preview may demonstrate control with the option switched off.
			if not s.npAuraControl and s.npAuraTimers then
				e.size = math.min( e.size, NP.NpAuraHeight()-NP.view.auraTimerHeight-2 )
			end
			e.x, e.y = 2, y
		else
			local n = e.positive and pos or neg
			local row = math.floor( n/cols )
			local count = math.min( cols, (e.positive and positive or negative)-row*cols )
			local col = s.npAuraReverse and count-1-n%cols or n%cols
			local shift = h.fullW - (count-1)*dx - icon
			if s.npAuraAlign == "center" then x = x + shift/2
			elseif s.npAuraAlign == "right" then x = x + shift end
			x = math.max( 36, math.min( x+s.npAuraOffset, 2*h.pad+h.fullW-count*dx ) )
			e.x, e.y, e.size = math.floor(x)+col*dx, y+(row+(e.positive and rows or 0))*dy, icon
			if e.positive then pos=pos+1 else neg=neg+1 end
		end
		e.timeWidth = s.npAuraTimers and math.max( dx, e.size ) or nil
	end
end

local tracked, dirty = {}, {}
local first, last = 1, 0
local nextExpiry
local events = { "EVENT_OBJECT_BUFF_ADDED", "EVENT_OBJECT_BUFF_REMOVED", "EVENT_OBJECT_BUFF_CHANGED" }

-- FIFO, one pending read per plate even if several stacks changed together.
local function enqueue( rec )
	if rec.queuedAura then return end
	last = last + 1
	dirty[ last ], rec.queuedAura = rec, last
end

local function cancel( rec )
	if rec.queuedAura then dirty[ rec.queuedAura ], rec.queuedAura = nil, nil end
end

local function changed( event, p )
	local rec = p and tracked[ p.objectId ]
	if not rec then return end
	if p.buffId then
		if event == "EVENT_OBJECT_BUFF_REMOVED" or p.isNeedVisualize == false then
			if rec.auraCasters then rec.auraCasters[ p.buffId ] = nil end
		elseif p.casterId then
			rec.auraCasters = rec.auraCasters or {}
			rec.auraCasters[ p.buffId ] = p.casterId
		end
	end
	-- CHANGED and REMOVED can make a previously visible icon invisible.
	if event ~= "EVENT_OBJECT_BUFF_ADDED" or p.isNeedVisualize ~= false then enqueue( rec ) end
end

function NP.NpAuraRelease( rec )
	if tracked[ rec.id ] ~= rec then return end
	NP:UnregisterPersonalEvents( events, rec.id, rec )
	cancel( rec )
	tracked[ rec.id ], rec.auraDue, rec.auraExpires, rec.auraCasters = nil, nil, nil, nil
	-- AceEvent releases the personal filter only. Once the last plate
	-- leaves, also stop receiving the party/raid frames' aura callbacks.
	if not next( tracked ) then
		nextExpiry = nil
		for _, event in ipairs( events ) do NP:UnregisterEvent( event ) end
	end
end

-- Compare the visible values directly. A refreshed buff can keep its id
-- and stacks while switching texture, border or expiry within the same second.
local function same( old, entries )
	if not old or #old ~= #entries then return false end
	for i, e in ipairs( entries ) do
		local prev = old[ i ]
		if e.id ~= prev.id or e.stack ~= prev.stack or e.tex ~= prev.tex or e.color ~= prev.color
			or e.positive ~= prev.positive or e.control ~= prev.control or e.ends ~= prev.ends then return false end
	end
	return true
end

local function canRead( id, checked )
	return (checked or object.IsExist( id )) and object.HasBuffManager( id )
end

local function paint( rec, now )
	local ids = object.GetBuffs( rec.id, true )
	local infos = type( ids ) == "table" and #ids > 0 and object.GetBuffsInfo( ids, true, true )
	local result, expiry = {}, nil
	if infos then
		local ownId = E.UnitEvents.roleUnit.player or avatar.GetId()
		local rows = rec.auraRows or { {}, {}, {} }
		rec.auraRows = rows
		for _, row in ipairs( rows ) do
			for i = #row, 1, -1 do row[ i ] = nil end
		end
		local neg, pos, cc = rows[ 1 ], rows[ 2 ], rows[ 3 ]
		-- The batch is a map keyed by instance id. The original list alone
		-- defines application order, including ties and missing entries.
		for i, id in ipairs( ids ) do
			local info = infos[ id ]
			local e = info and aura( info, id, i, ownId, rec.auraCasters )
			if e then
				local list = e.control and cc or e.positive and pos or neg
				list[ #list+1 ] = e
			end
		end
		if #cc > 1 then
			table.sort( cc, before )
			-- Keep the strongest control large and place the others in the
			-- negative row, where they share the player's icon cap.
			for i = #cc, 2, -1 do
				cc[ i ].control = nil
				neg[ #neg+1 ], cc[ i ] = cc[ i ], nil
			end
		end
		local timed = Config.profile.npAuraTimers or Config.profile.npAuraExpire > 0
		for _, list in ipairs( rows ) do
			if #list > 1 then table.sort( list, before ) end
			for i=1, math.min( #list, limit() ) do
				local e = list[ i ]
				if (e.remaining or 0) > 0 then
					local deadline = now + e.remaining
					if not expiry or deadline < expiry then expiry = deadline end
					if timed and e.showTime then e.ends = deadline end
				end
				result[ #result+1 ] = e
			end
		end
	end
	if Config.profile.npAuraEvents then
		rec.auraDue, rec.auraExpires = now + 5000, expiry
		if expiry and (not nextExpiry or expiry < nextExpiry) then nextExpiry = expiry end
		if rec.auraCasters then
			for id in pairs( rec.auraCasters ) do
				if not infos or not infos[ id ] then rec.auraCasters[ id ] = nil end
			end
		end
	end
	if not same( rec.debuffSig, result ) then
		rec.debuffSig = #result > 0 and result or ""
		NP.ops.setDebuffs( rec.h, result )
	end
end

function NP.NpPaintDebuffs( rec, now, checked )
	local enabled = Config.profile.npShowDebuffs and not rec.markOnly and (not rec.nameOnly or Config.profile.npAuraNames)
		and NP.NpT( rec.utype, "Auras" ) and canRead( rec.id, checked )
	if not enabled or not Config.profile.npAuraEvents then NP.NpAuraRelease( rec ) end
	if not enabled then
		if rec.debuffSig ~= "" then rec.debuffSig = ""; NP.ops.setDebuffs( rec.h, {} ) end
		return
	end
	if Config.profile.npAuraEvents then
		if not tracked[ rec.id ] then
			tracked[ rec.id ] = rec
			NP:RegisterPersonalEvents( events, rec.id, changed, rec )
		end
		if rec.debuffSig and rec.auraDue and now and now < rec.auraDue then return end
		cancel( rec )
	end
	paint( rec, now or common.GetAbsTimeMs() )
end

function NP.NpDrainAuras( now )
	-- A missing REMOVED must not leave the icon for the entire 5 s resync.
	-- Re-read at the first visible expiry, even when timers are hidden.
	if nextExpiry and now >= nextExpiry then
		nextExpiry = nil
		for _, rec in pairs( tracked ) do
			local expiry = rec.auraExpires
			if expiry and expiry <= now then
				rec.auraExpires = nil
				enqueue( rec )
			elseif expiry and (not nextExpiry or expiry < nextExpiry) then
				nextExpiry = expiry
			end
		end
	end
	local budget = 12
	while first <= last and budget > 0 do
		local rec = dirty[ first ]
		dirty[ first ], first = nil, first+1
		if rec then
			rec.queuedAura = nil
			if canRead( rec.id ) and avatar.IsExist() then paint( rec, now ) end
			budget = budget-1
		end
	end
	if first > last then first, last = 1, 0 end
end
