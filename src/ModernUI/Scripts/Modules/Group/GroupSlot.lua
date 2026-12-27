-- SPDX-License-Identifier: GPL-3.0-or-later

local Auras = E.Auras
local Config = E.Config
local Group = E.Group
local UnitEvents = E.UnitEvents
local Units = E.Units

--------------------------------------------------------------------------------
-- ModernUI :: GroupSlot
--
-- Shared logic for the Party/Raid "aspect" slot — a single 18×18 buff icon
-- pinned to a corner of each member slot, separate from the regular buff
-- strip so it never scrolls off. Each Allods class carries exactly one of
-- four cross-class aspect buffs at a time (Assault/Defense/Support/Healing).
-- Name matching is delegated to isAspectBuffName (UnitInfo.lua) which uses
-- L.ASPECT_PREFIX — that lives in rus.lua and survives the CP1251 re-encode
-- the CI does, so the literal stays comparable to engine strings on both
-- UTF-8 and CP1251 installs.
--
-- The aspect uses index 0, separate from the two ordinary aura rows.
--------------------------------------------------------------------------------

-- Clone the BuffSlot template inside `parent`, position it at (x,y) with
-- side `sz`, and stash a record at bucket[n][0]. `namePrefix` becomes
-- "<prefix><n>BuffSlot0" so OnReactionMuiBuffHover can route the tooltip
-- back to the right list/slot.
function Group.BindGroupAspectSlot( parent, namePrefix, n, sz, x, y, bucket )
	local tpl = parent:GetChildChecked( "BuffSlot", false )
	if not tpl then return end
	local desc = tpl:GetWidgetDesc()
	if not desc then return end
	local clone = parent:CreateChildByDesc( desc )
	if not (clone and clone.IsValid and clone:IsValid()) then return end
	clone:SetName(namePrefix .. n .. "BuffSlot0")
	local p = clone:GetPlacementPlain()
	if type( p ) == "table" then
		p.posX, p.highPosX = x, x
		p.posY, p.highPosY = y, y
		p.sizeX, p.sizeY   = sz, sz
		clone:SetPlacementPlain(p)
	end
	-- 18px is too cramped for stack / time text; detach the children so the
	-- shared _applyBuff path (used by the hover tooltip) skips them.
	local stack = clone:GetChildChecked( "BuffStackText", false )
	local timeW = clone:GetChildChecked( "BuffTimeText",  false )
	if stack then stack:Show(false) end
	if timeW then timeW:Show(false) end
	clone:Show(false)
	bucket[ n ][ 0 ] = {
		slot  = clone,
		stack = nil,
		time  = nil,
		state = { buffId = nil, expiresAt = 0, stackCount = 0 },
	}
end

-- Decode bucket for callers that pass only the id-list; reused call to call.
local _decoded = {}

-- Find the active aspect buff on `id` and update bucket[n][0]'s slot. Hides
-- the slot when nothing matches or `id` is missing / non-existent.
function Group.RefreshGroupAspectSlot( bucket, n, id, buffs, infos, nowMs )
	local rec = bucket[ n ] and bucket[ n ][ 0 ]
	if not rec or not rec.slot then return end
	-- buffs may be shared from the caller (party/raid refresh fetch it once
	-- for both the aspect slot and the buff strip); only fetch when absent.
	-- `infos`, when supplied, is the pre-decoded buff-info array shared across
	-- all four consumers (decodeBuffInfos) — we then skip our own GetBuffInfo.
	if buffs == nil and infos == nil and id and object.IsExist( id ) then
		buffs = object.GetBuffs(id, true)
	end
	-- Fast path: the aspect we already show is still on the unit. A plain
	-- ObjectId == scan (value-indexable) avoids the FromWString + tag-strip +
	-- isAspectBuffName work for every buff of every member every tick — the
	-- aspect buff is long-lived, so this hits almost always. Scan the raw
	-- id-list (party/raid always pass it alongside infos) so a buff whose
	-- GetBuffInfo momentarily returns nil still counts as present, exactly as
	-- before the shared decode was introduced.
	local prev = rec.state.buffId
	if prev and type( buffs ) == "table" then
		for i = 1, #buffs do
			if buffs[ i ] == prev then return end  -- unchanged; nothing to redo
		end
	end
	-- not pre-decoded: one batch call for the id-list (decodeBuffInfos)
	if infos == nil and type( buffs ) == "table" then
		infos = Auras.DecodeBuffInfos( buffs, _decoded )
	end
	local found
	if infos then
		for i = 1, #infos do
			local info = infos[ i ]
			if info and info.texture and info.name then
				local nameStr = userMods.FromWString( info.name )
				if Units.IsAspectBuffName( nameStr ) then
					found = info
					break
				end
			end
		end
	end
	if found then
		if rec.state.buffId ~= found.id then
			rec.slot:SetBackgroundTexture(found.texture)
			Auras.SetBuffTint( rec.slot, rec.state, Config.profile.colors.buffPositive )
		end
		nowMs = nowMs or common.GetAbsTimeMs()
		rec.state.buffId    = found.id
		rec.state.expiresAt = (found.remainingMs and found.remainingMs > 0)
			and (nowMs + found.remainingMs) or 0
		rec.state.stackCount = found.stackCount or 0
		rec.slot:Show(true)
	else
		if not prev then return end
		rec.state.stackCount = 0
		rec.state.buffId    = nil
		rec.state.expiresAt = 0
		rec.slot:Show(false)
	end
end

-- One reusable decode buffer per member. The aspect, beacon, dispel wash
-- and strip share the same snapshot, including an empty result.
local buckets = {}
local slots = {}
slots.__index = slots

function Group.NewGroupSlots( kind, strips, watches, dispels, mode )
	local bucket = setmetatable( {
		kind = kind, strips = strips, watches = watches, dispels = dispels, mode = mode,
		live = {}, names = {}, shown = setmetatable( {}, { __mode = "k" } ),
	}, slots )
	buckets[ kind ] = bucket
	return bucket
end

function Group.ApplySlotFonts()
	for n in pairs( Group.wtPartySlot ) do buckets.party:ApplyFonts( n ) end
	for n in pairs( Group.wtRaidSlot ) do buckets.raid:ApplyFonts( n ) end
end

-- Role changes can fire during recompute. Wait for the complete roster
-- before creating rows so the first layout and paint use the final grid.
function slots:Prepare( members, widgets, ensure )
	local start, count = nil, 0
	for n in pairs( members ) do
		if not widgets[ n ] then
			start = start or E.Diagnostics.StartupTime()
			if ensure( n ) then count = count + 1 end
		end
	end
	return start, count
end

local nameFont = { baseSize = 16, classColor = true }
local healthFont = { baseSize = 12, alignx = "center" }
function slots:ApplyFonts( n )
	local party = self.kind == "party"
	self.names[ n ] = nil
	E.Fonts.ApplyFontTo( (party and Group.wtPartyName or Group.wtRaidName)[ n ], nameFont )
	if party then E.Fonts.ApplyFontTo( Group.wtPartyHPText[ n ], healthFont ) end
end

function slots:Show( widget, on )
	if self.shown[ widget ] == on then return end
	self.shown[ widget ] = on
	widget:Show( on )
end

function slots:Name( n, widget, member, placeholder )
	if not widget then return end
	member.__nameStr = member.__nameStr or (member.name and userMods.FromWString( member.name )) or "?"
	local prefix = ""
	if Config.profile.showLeaderMarker then
		if Units.IsMemberLeader and Units.IsMemberLeader( member ) then prefix = "* "
		elseif Units.IsMemberHelper and Units.IsMemberHelper( member ) then prefix = "+ " end
	end
	local suffix = placeholder and (" [" .. placeholder .. "]")
		or (Config.profile.showLevel and member.level and (" " .. tostring( member.level ))) or ""
	local text, css = prefix .. member.__nameStr .. suffix, Group.PartyClassCssName( member.className )
	local cache = self.names[ n ]
	if not cache then cache = {}; self.names[ n ] = cache end
	if cache.text ~= text then
		cache.text = text
		widget:SetVal( "text", userMods.ToWString( text ) )
	end
	if cache.css ~= css then
		cache.css = css
		widget:SetClassVal( "color", css )
	end
end

-- A roster can arrive before both its id and its world object. If a
-- spawn/position event was missed, retry only visible placeholders. A fully
-- painted group does not need any engine reads or a fresh roster snapshot.
function slots:NeedsRecovery( members, widgets, offline, far )
	for n, m in pairs( members ) do
		if not self.live[ n ] and self.shown[ widgets[ n ] ] and m.state ~= offline then
			if m.id then
				if object.IsExist( m.id ) then return true end
			elseif m.state ~= far then
				return true
			end
		end
	end
	return false
end

---@param n number
---@param member table
---@param id ObjectId
---@param unavailable boolean
---@param cachedRange? boolean
function slots:Health( n, member, id, unavailable, cachedRange )
	local dead = Units.IsDeadLive( id )
	local dim = not unavailable and not dead and Group.GroupToolsRangeDim and Group.GroupToolsRangeDim( self.kind, n )
		or E.Bars.GroupSlotDimMul( unavailable, id, dead, cachedRange )
	local info = Units.HpInfoLive( id )
	if Group.GroupToolsHealth then Group.GroupToolsHealth( self.kind, n, info, dead ) end
	local fill = E.Bars.HpFillColor( info, dead, Group.PartyClassColor( member.className ) )
	if dim < 1 then fill = E.Bars.DimColorAlpha( fill, dim ) end
	return info, dead, fill
end

function slots:Available( n, member, id )
	return not E.Visibility.uiHidden and id and member and self.live[ n ] == id and object.IsExist( id )
end

-- Defer to the full renderer on a roster change or missing world object.
function slots:WatchAuras( n, role, members )
	UnitEvents.MonitorAura( role, function()
		local id, member = UnitEvents.roleUnit[ role ], members[ n ]
		if not id or not member or member.id ~= id or self.live[ n ] ~= id
			or not object.IsExist( id ) then
			UnitEvents.roleRefresh[ role ]()
			return
		end
		self:Paint( n, id )
	end )
end

function slots:Paint( n, id, now )
	if self.live[ n ] and self.live[ n ] ~= id then self:Clear( n ) end
	self.live[ n ] = id
	local strip = self.strips[ n ]
	local buffs = object.GetBuffs( id, true )
	if not strip then return end
	local infos = Auras.DecodeBuffInfos( buffs, strip._decoded )
	strip._decoded = infos
	if not now and #infos > 0 then now = common.GetAbsTimeMs() end
	Group.RefreshGroupAspectSlot( self.strips, n, id, buffs, infos, now )
	Group.RefreshAuraWatchSlot( self.watches[ n ], id, buffs, infos )
	Group.RefreshDispelSlot( self.dispels[ n ], id, buffs, infos )
	local aspect = strip[ 0 ]
	local filtered = Group.GroupToolsAuras( self.kind, n, infos )
	Auras.RefreshBuffSlots( strip, id, self.mode, aspect and aspect.state.buffId, buffs, filtered, now )
end

function slots:Clear( n )
	if not self.live[ n ] then return end
	self.live[ n ], self.names[ n ] = nil, nil
	if self.kind == "party" and E.Portraits.RefreshPartyPortrait then E.Portraits.RefreshPartyPortrait( n, nil ) end
	local strip = self.strips[ n ]
	if not strip then return end
	local hovered = Auras.tooltipActiveRec
	if hovered then
		if strip[ 0 ] == hovered then Auras.HideBuffTooltipInstant() end
		for _, rec in ipairs( strip.allocated or strip ) do
			if rec == hovered then Auras.HideBuffTooltipInstant(); break end
		end
	end
	Group.RefreshGroupAspectSlot( self.strips, n, nil )
	Group.RefreshAuraWatchSlot( self.watches[ n ], nil )
	Group.RefreshDispelSlot( self.dispels[ n ], nil )
	Auras.RefreshBuffSlots( strip, nil )
	strip._decoded, strip._entries, strip._pos, strip._neg, strip.groupTint = nil, nil, nil, nil, nil
end
