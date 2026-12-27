-- SPDX-License-Identifier: GPL-3.0-or-later

local NP = E.Nameplates

local NP_MARK_SYS = {
	{ pat = "postman",   key = "mail"     },
	{ pat = "post",      key = "mail"     },
	{ pat = "mail",      key = "mail"     },
	{ pat = "teleport",  key = "teleport" },
	{ pat = "portal",    key = "teleport" },
	{ pat = "transport", key = "teleport" },
	{ pat = "trainer",   key = "trainer"  },
	{ pat = "vendor",    key = "vendor"   },
	{ pat = "trade",     key = "vendor"   },
	{ pat = "auction",   key = "auction"  },
	{ pat = "bank",      key = "storage"  },
	{ pat = "deposit",   key = "storage"  },
}

NP.npZoneMarkTex = nil
function NP.NpZoneMarkTextures()
	if NP.npZoneMarkTex then return NP.npZoneMarkTex end
	NP.npZoneMarkTex = {}
	if type( cartographer ) ~= "table" then return NP.npZoneMarkTex end
	local zone = cartographer.GetCurrentZoneInfo()
	if not (zone and zone.zonesMapId) then return NP.npZoneMarkTex end
	local list = cartographer.GetMapMarkers( zone.zonesMapId )
	if type( list ) ~= "table" then return NP.npZoneMarkTex end
	for _, mid in pairs( list ) do
		local info = cartographer.GetMarkerInfo( mid )
		local sys = info and info.sysName
		if info and info.image and type( sys ) == "string" and sys ~= "" then
			local low = sys:lower()
			for _, m in ipairs( NP_MARK_SYS ) do
				if low:find( m.pat, 1, true ) and not NP.npZoneMarkTex[ m.key ] then
					NP.npZoneMarkTex[ m.key ] = info.image
				end
			end
		end
	end
	return NP.npZoneMarkTex
end

-- Services a unit offers, in the order they deserve the single slot we have.
-- Vendors come last: they are everywhere and their mark is the least useful.
-- `stock` is the client's OWN name for the mark it draws over that head (the
-- OvertipMarks set); `key` is the interface-map marker that stood in for it
-- before the stock art was reachable; `glyph` is the last-resort letter.
-- info.extended[ INTERACTION_... ] would add the zone teleporter, the badge
-- seller and the soul master, but reading an undeclared global aborts the
-- chunk and those enums are unproven in an addon state — a probe first.
local NP_MARK_SERVICE = {
	{ flag = "isTeleportMaster",      stock = "MarkTeleporter",        key = "teleport", glyph = "*" },
	{ flag = "isMailBox",             stock = "MarkMail",              key = "mail",     glyph = "@" },
	{ flag = "isAuction",             stock = "MarkAuction",           key = "auction",  glyph = "A" },
	{ flag = "isDepositeBoxAccessor", stock = "MarkSafe",              key = "storage",  glyph = "B" },
	{ flag = "isTrainer",             stock = "MarkTrainer",           key = "trainer",  glyph = "T" },
	{ flag = "isRemortMaster",        stock = "MarkRemort",            key = nil,        glyph = "R" },
	{ flag = "isCurrencyExchanger",   stock = "MarkCurrencyExchanger", key = nil,        glyph = "C" },
	{ flag = "isChangeRoomMaster",    stock = "MarkChangeRoom",        key = nil,        glyph = "W" },
	{ flag = "isRewardsExchange",     stock = "MarkRewardsExchange",   key = nil,        glyph = "X" },
	{ flag = "canTakeRestedExp",      stock = "MarkMug",               key = nil,        glyph = "Z" },
	{ flag = "isVendor",              stock = "MarkTrader",            key = "vendor",   glyph = "$" },
}

--------------------------------------------------------- stock mark textures

-- Stock art, borrowed from the client instead of copied into the addon: we
-- compute the NAME the client uses and ask the client for the texture, so a
-- patch that redraws an icon redraws ours with it.
--
-- Group candidates per kind. "QuestIcons" is the client's own listName (see
-- avatar.GetInteractorQuestIconLayers in Interface/Common/Script/
-- ScriptQuestBookExtension.lua); the size-suffixed spellings are guesses at
-- how the resource lists are registered, and the service names come from the
-- texture folders the stock overtip draws from.
-- "marks" is OUR group (AddonDesc texturesGroups): the same art, carried by the
-- addon because the client declines to share its own — measured in game
-- 2026-08-23, none of the client names below resolved, the per-texture getters
-- do not exist in an addon state, and neither does GetInteractorQuestIconLayers.
-- The client names stay FIRST and cost six optional lookups once per session:
-- the day a patch does publish them, the marks come from the client again with
-- no code change, which is what we wanted in the first place.
local NP_TEX_GROUPS = {
	quest   = { "QuestIcons", "QuestIconsLarge", "QuestIconsMedium",
		"QuestIconsSmall", "marks" },
	service = { "OvertipMarks", "DetectorIcons", "marks" },
}
-- One name per kind that MUST exist if the group is the right one.
local NP_TEX_PROBE = { quest = "QuestHighSoloCommon", service = "MarkTrader" }

NP.npTexKind  = {}   -- kind -> { group, obj|direct, how } | false (swept, no luck)
NP.npTexCache = {}   -- kind .. "/" .. name -> TextureId | false

local function npGroupTexture( obj, name )
	if not (obj and obj.GetTexture) then return nil end
	if obj.HasTexture and not obj:HasTexture( name ) then return nil end
	return obj:GetTexture( name )
end

-- Which group name this client registers its lists under is unproven, so each
-- candidate is tried once per kind and the winner is remembered.
--
-- Only the two DOCUMENTED getters run here, and only with optional=true: their
-- contract says a miss is not an engine error. AddonBase also publishes
-- per-texture variants (common.GetStateRelatedGroupTexture and friends, bare
-- globals GetStateTextureFrom / GetTextureFrom) with no optional flag and no
-- documentation — an undocumented call that turns out to raise C-side would
-- abort this chunk and take the whole nameplate module with it, and pcall is
-- no protection against that in this engine. /mui np3d tex exercises them in
-- slash context instead; if they answer, they get wired in next round.
--
-- Everything goes through common.* FIELDS on purpose: reading an undeclared
-- bare global aborts the chunk, indexing the declared `common` table never does.
local function npTexEntry( kind )
	local cached = NP.npTexKind[ kind ]
	if cached ~= nil then return cached or nil end
	local probe = NP_TEX_PROBE[ kind ]
	for _, g in ipairs( NP_TEX_GROUPS[ kind ] or {} ) do
		for _, getter in ipairs( { "GetStateRelatedTextureGroup",
				"GetAddonRelatedTextureGroup" } ) do
			local f = common[ getter ]
			local obj = type( f ) == "function" and f( g, true ) or nil
			if npGroupTexture( obj, probe ) then
				local e = { group = g, obj = obj, how = getter }
				NP.npTexKind[ kind ] = e
				return e
			end
		end
	end
	NP.npTexKind[ kind ] = false
	return nil
end

-- Named stock texture or nil. Both answers are cached: the sweep runs once per
-- name, never per unit and never per tick. /mui np3d tex reports what resolved.
function NP.NpStockTexture( kind, name )
	if type( name ) ~= "string" or name == "" then return nil end
	local key = kind .. "/" .. name
	local hit = NP.npTexCache[ key ]
	if hit ~= nil then return hit or nil end
	local e = npTexEntry( kind )
	local tex = e and npGroupTexture( e.obj, name ) or nil
	NP.npTexCache[ key ] = tex or false
	return tex
end

function NP.NpTexHow( kind )
	local e = NP.npTexKind[ kind ]
	if e == nil then return "unswept" end
	if e == false then return "none" end
	return e.how .. " " .. e.group
end

------------------------------------------------------------ quest mark names

-- The client's names for the quest-giver scrolls, in the order it prefers them
-- when one giver offers several quests at once (sysQuestgiverIconPriority).
local NP_QUEST_ICON_PRIORITY = {
	"QuestHighCurrent", "QuestLowCurrent",
	"QuestHighRaidSecret", "QuestHighPartySecret", "QuestHighSoloSecret",
	"QuestHighRaidCommon", "QuestHighPartyCommon", "QuestHighSoloCommon",
	"QuestLowRaidCommon", "QuestLowPartyCommon", "QuestLowSoloCommon",
	"QuestLowRaidRepeatable", "QuestLowPartyRepeatable", "QuestLowSoloRepeatable",
	"QuestHighUnavailable", "QuestLowUnavailable",
	"QuestHighProgress", "QuestLowProgress",
}
local npQuestRankTbl = nil
local function npQuestRank( name )
	if not npQuestRankTbl then
		npQuestRankTbl = {}
		for i, n in ipairs( NP_QUEST_ICON_PRIORITY ) do npQuestRankTbl[ n ] = i end
	end
	return npQuestRankTbl[ name ]
end

-- QuestId is engine userdata in game and a plain value in the harness; the
-- corpus compares them with IsEqual, so use it when the value carries one.
function NP.NpIsCurrentQuest( qid )
	if type( avatar.GetCurrentQuest ) ~= "function" then return false end
	local cur = avatar.GetCurrentQuest()
	if cur == nil or qid == nil then return false end
	-- см. docs/lua-exceptions.md#8
	---@diagnostic disable-next-line: undefined-field
	if type( cur ) == "userdata" and cur.IsEqual then
		-- см. docs/lua-exceptions.md#8
		---@diagnostic disable-next-line: undefined-field
		return cur:IsEqual( qid ) and true or false
	end
	return cur == qid
end

-- Port of the client's avatar.GetQuestIconName (ScriptQuestBookExtension.lua):
-- priority High/Low, participants Solo/Party/Raid, flavour Common/Secret/
-- Repeatable, plus the three states the giver can be in. Kept as a pure
-- function of GetQuestInfo so the harness can walk every branch.
-- state: nil | "done" | "progress" | "unavailable".
function NP.NpQuestIconName( qid, state, ignoreCurrent )
	local info = qid ~= nil and type( avatar.GetQuestInfo ) == "function"
		and avatar.GetQuestInfo( qid ) or nil
	if type( info ) ~= "table" then return nil end
	local current = (not ignoreCurrent) and NP.NpIsCurrentQuest( qid ) or false
	if state == "done" then
		return "QuestDone" .. (current and "Current" or "")
	end
	local who = "Solo"
	local t = info.type
	if type( t ) == "number" then
		if t == QUEST_TYPE_PARTY then who = "Party"
		elseif t == QUEST_TYPE_RAID or t == QUEST_TYPE_MINI_RAID then who = "Raid"
		end
	end
	-- Order is the client's, and it matters: measured in game, a hub NPC hands
	-- back isLowPriority AND isRepeatable on the same quest, so whichever test
	-- runs first decides. Secret outranks everything, second-rate is implied by
	-- the flavour rather than tested on its own.
	local flavour, prio
	if info.isSecret or info.isInSecretSequence then flavour, prio = "Secret", "High"
	elseif info.isNextQuestFinder then flavour, prio = "Common", "High"
	elseif info.isRepeatable then flavour, prio = "Repeatable", "Low"
	else flavour = "Common"
	end
	if not prio then prio = info.isLowPriority and "Low" or "High" end
	if state == "unavailable" then flavour, who = "Unavailable", ""
	elseif state == "progress" then flavour, who = "Progress", ""
	elseif current then return "Quest" .. prio .. "Current"
	end
	return "Quest" .. prio .. who .. flavour
end

-- One bucket of object.GetInteractorQuests (arrays indexed from ZERO) reduced
-- to the single icon the client would show for it.
function NP.NpPickQuestIcon( bucket, state )
	if type( bucket ) ~= "table" then return nil end
	local best, bestRank = nil, nil
	for i = 0, 19 do
		local qid = bucket[ i ]
		if qid == nil then break end
		local name = NP.NpQuestIconName( qid, state )
		if name then
			local rank = npQuestRank( name ) or #NP_QUEST_ICON_PRIORITY + 1
			if bestRank == nil or rank < bestRank then best, bestRank = name, rank end
		end
	end
	return best
end

-- The buckets, mapped the way avatar.GetInteractorQuestIconLayers maps them:
--   readyToAccept — the giver takes a finished quest back -> the tick
--   readyToGive   — a quest to pick up -> the scroll for its flavour
--   soonToGive    — not offered yet -> the rolled-up scroll
--   soonToAccept  — in progress; the client's Progress texture is fully
--                   transparent, so the stock UI shows nothing and neither do we
local NP_QUEST_BUCKETS = {
	{ bucket = "readyToAccept", state = "done" },
	{ bucket = "readyToGive",   state = nil },
	{ bucket = "soonToGive",    state = "unavailable" },
}

-- The stock icon name for a giver. The client's own resolver goes first when
-- the addon state has it: it also knows the cases we cannot see (secret
-- finishers, "your quest log is full"). Callers must have checked that this
-- object IS a giver — with no quests the client function answers its catch-all
-- QuestLowUnavailable, which would put a scroll over every NPC in town.
function NP.NpQuestIconFor( id )
	-- см. docs/lua-exceptions.md#3
	---@diagnostic disable-next-line: undefined-field
	local f = avatar.GetInteractorQuestIconLayers -- luacheck: ignore 143 (docs/lua-exceptions.md#3)
	if type( f ) == "function" then
		local layers = f( id )
		if type( layers ) == "table" and layers.iconName then
			-- iconFrontName is the tick the stock UI stacks ON TOP of the scroll.
			-- We own one layer, so the tick wins: "hand it in" is the actionable half.
			return layers.iconFrontName or layers.iconName
		end
	end
	local q = type( object.GetInteractorQuests ) == "function"
		and object.GetInteractorQuests( id ) or nil
	if type( q ) ~= "table" then return nil end
	for _, b in ipairs( NP_QUEST_BUCKETS ) do
		local name = NP.NpPickQuestIcon( q[ b.bucket ], b.state )
		if name then return name end
	end
	return nil
end

-- Glyph fallback flavour: when the client will not hand the art over, the
-- computed NAME still carries everything the colour used to say.
local function npQuestGlyph( name )
	local glyph = string.find( name, "Done", 1, true ) and "?" or "!"
	local css = "ColorYellow"
	if string.find( name, "Secret", 1, true ) then css = "ColorMagenta"
	elseif string.find( name, "Party", 1, true )
		or string.find( name, "Raid", 1, true ) then css = "ColorCian"
	elseif string.find( name, "Repeat", 1, true ) then css = "ColorGreen"
	elseif string.find( name, "Unavailable", 1, true )
		or string.find( name, "Low", 1, true ) then css = "ColorGray60"
	end
	return glyph, css
end

-- What marker a unit carries, in priority order:
--   1. unit.GetOvertipTexture — the creature own special icon. Measured nil for
--      quest givers and the teleport master on the live client (2026-08-23),
--      but when a creature script does set one it is the exact stock art.
--   2. the stock quest scroll, named by the client's own rules and fetched from
--      the client's own texture list (npQuestIconFor + npStockTexture). Only
--      for objects the interactor info calls a giver: with no quests the
--      client's resolver answers a catch-all "unavailable" scroll.
--   3. the stock service mark for the first service flag that fires.
--   4. the interface-map marker of that service type (the route that gave us
--      the postman before the texture lists were tried).
--   5. a glyph — the flavour survives in its colour.
function NP.NpMarkOf( id )
	if object.IsPlayer( id ) then return nil, nil, nil end
	local tex = type( unit.GetOvertipTexture ) == "function"
		and unit.GetOvertipTexture( id ) or nil
	if tex then return tex, nil, nil, "creature" end
	local info = type( object.GetInteractorInfo ) == "function"
		and object.GetInteractorInfo( id ) or nil
	if type( info ) ~= "table" then return nil, nil, nil, nil end
	if info.isQuestGiver or info.isSecretFinisher then
		local name = NP.NpQuestIconFor( id )
		if name then
			local qtex = NP.NpStockTexture( "quest", name )
			if qtex then return qtex, nil, nil, "quest" end
			local glyph, css = npQuestGlyph( name )
			return nil, glyph, css, "quest"
		end
	end
	for _, s in ipairs( NP_MARK_SERVICE ) do
		if info[ s.flag ] and NP.rules.service( s.key ) then
			local kind = s.key or s.flag
			local stock = NP.NpStockTexture( "service", s.stock )
			if stock then return stock, nil, nil, kind end
			local svcTex = s.key and NP.NpZoneMarkTextures()[ s.key ] or nil
			if svcTex then return svcTex, nil, nil, kind end
			return nil, s.glyph, "ColorBlue", kind
		end
	end
	return nil, nil, nil, nil
end

-- Hiding the stock overtip layer takes its quest and portal marks with it, and
-- those belong to units we mostly do NOT plate (friendly NPCs). Such a unit
-- gets a marker-ONLY plate so the information comes back. Cached per id: two
-- engine calls once per unit, not per tick — invalidated by the quest-mark
-- event, by despawn and by a zone change.
NP.npMarkCache = {}
function NP.NpMarkOnlyWanted( id, utype )
	if not (E.Config.profile.npShowQuestMark and E.Config.profile.npHideStockOvertips) then
		return false
	end
	if utype == "ENEMY_NPC" or utype == "ENEMY_PLAYER" then return false end
	-- the type already says it (npUnitType asks IsPlayer first)
	if utype == "FRIENDLY_PLAYER" then return false end
	local c = NP.npMarkCache[ id ]
	if c == nil then
		local tex, glyph, _, kind = NP.NpMarkOf( id )
		-- A vendor is not worth a plate of its own: cities are full of them and
		-- the mark says the least. It still shows on a unit we plate anyway.
		c = (tex ~= nil or glyph ~= nil) and kind ~= "vendor"
		NP.npMarkCache[ id ] = c
	end
	return c
end

-- IsPet also covers assistants and mercenaries. FollowerMaster catches other
-- summons that have a master, such as turrets.
