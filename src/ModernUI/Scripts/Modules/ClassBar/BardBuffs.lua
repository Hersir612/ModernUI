-- SPDX-License-Identifier: GPL-3.0-or-later

local ClassBar = E.ClassBar
local Config = E.Config
local TestMode = E.TestMode

local function tracker()
	return Config.profile.classPanels.BARD.tracker
end

--------------------------------------------------------------------------------
-- ModernUI :: BardBuffs
--
-- BardDrive-inspired buff tracker for the bard class. Renders three rows of
-- buff slots on a draggable frame:
--
--   Row 1 — Attack support  (Strength / Stat Increase / Power, plus their
--                            Rhythm: variants and a foreign-caster slot)
--   Row 2 — Defense support (Agility / Bloodlust / Will Power, plus their
--                            Rhythm: variants and a foreign-caster slot)
--   Row 3 — Gain stacks     (Solo / Requiem, up to three stack icons)
--
-- Each slot pairs an icon with a decay bar (animated full → 0 across the
-- buff's durationMs) and a numeric timer text. Only fires for class BARD;
-- on non-bard characters the frame stays hidden regardless of the user's
-- showBardBuffs toggle.
--
-- Buff name matching: we keep the localized wstrings from L.BARD_BUFF_* in
-- a `wstring → slotId` lookup built at init, then resolve via
-- userMods.FromWString(info.name). This way the runtime locale lookup
-- happens once and not per-buff per-tick.
--
-- Source widget pattern (icon + fill + timer) modelled on AuraBars.
--------------------------------------------------------------------------------

-- Stable internal slot identifiers. The frame layout grid below positions
-- each by (col, row) in icon-size units. Heights are uniform; widths are
-- iconSize + bar trail. Index 1..9 lets us iterate without pairs() in the
-- per-second tick.
local SLOT_ORDER = {
	"attackAlien", "attackOwn", "attackProxy",
	"defenseAlien", "defenseOwn", "defenseProxy",
	"gain1", "gain2", "gain3",
}

-- Layout grid: { col, row, kind }. col/row are integer cells; cell width
-- defaults to (iconSize + 60px bar trail) and cell height to iconSize.
-- "wide" cells show the decay bar + timer; "compact" cells show only the
-- icon (used by gain-stack indicators where stack count carries the info).
local SLOT_GRID = {
	attackAlien  = { col = 0, row = 0, kind = "wide" },
	attackOwn    = { col = 1, row = 0, kind = "wide" },
	attackProxy  = { col = 2, row = 0, kind = "wide" },
	defenseAlien = { col = 0, row = 1, kind = "wide" },
	defenseOwn   = { col = 1, row = 1, kind = "wide" },
	defenseProxy = { col = 2, row = 1, kind = "wide" },
	gain1        = { col = 0, row = 2, kind = "compact" },
	gain2        = { col = 1, row = 2, kind = "compact" },
	gain3        = { col = 2, row = 2, kind = "compact" },
}

-- Buff-name → slot resolver. Filled at init time from L (so locale switches
-- without a reload still work — L is a Lua table looked up per-key). Each
-- slot has up to one "primary" name and optionally a list of variant names
-- (the actual buff text engine returns: e.g. attack = Strength / StatIncr /
-- Power are three different buffs all routed to the same "attack" category).
local NAME_TO_CATEGORY = {}

-- Per-category fill colours. Rhythm proxies use a redder hue (matches the
-- BardDrive convention where "Ритм: мощь" overlays a red bar instead of
-- the blue main-cast bar).
local CATEGORY_COLOR = {
	attack  = { r = 0.40, g = 0.55, b = 1.00, a = 0.85 },  -- blue
	defense = { r = 0.40, g = 0.55, b = 1.00, a = 0.85 },
	proxy   = { r = 1.00, g = 0.45, b = 0.45, a = 0.85 },  -- red
	gain    = { r = 0.85, g = 0.75, b = 0.30, a = 0.85 },  -- amber
}

-- Maps each runtime category to the visual fill colour above. Alien follows
-- the same category as own; proxy is a separate hue.
local function fillColorFor( slotId )
	if slotId:find( "Proxy", 1, true ) then return CATEGORY_COLOR.proxy end
	if slotId:find( "attack", 1, true ) then return CATEGORY_COLOR.attack end
	if slotId:find( "defense", 1, true ) then return CATEGORY_COLOR.defense end
	return CATEGORY_COLOR.gain
end

-- Static per-row → category map for the name resolver, mirroring BardDrive.
-- Each list element is an L.* key whose RU value is what object.GetBuffInfo
-- returns on a Russian client. Engine returns the active-locale string, so
-- on EN clients these become BARD_BUFF_*'s English variants.
local NAME_KEYS_PER_CATEGORY = {
	attackOwn    = { "BARD_BUFF_STRENGTH",        "BARD_BUFF_STAT_INCR",        "BARD_BUFF_POWER"        },
	attackProxy  = { "BARD_BUFF_STRENGTH_PROXY",  "BARD_BUFF_STAT_INCR_PROXY",  "BARD_BUFF_POWER_PROXY"  },
	defenseOwn   = { "BARD_BUFF_AGILITY",         "BARD_BUFF_BLOODLUST",        "BARD_BUFF_WILLPOWER"    },
	defenseProxy = { "BARD_BUFF_AGILITY_PROXY",   "BARD_BUFF_BLOODLUST_PROXY",  "BARD_BUFF_WILLPOWER_PROXY" },
	-- gain: a single buff (Solo or Requiem) drives the stack rendering.
	-- Same slot id "gainStack" feeds all three icon widgets via stackCount.
	gainStack    = { "BARD_BUFF_SOLO",            "BARD_BUFF_REQUIEM" },
}

-- Module-local cache of the active bard avatarId so per-tick lookups skip
-- the throwing avatar.GetId() call. Set on EVENT_AVATAR_CREATED, cleared
-- on class-gate failure (non-bard).
local bardAvatarId

local function isBardClass()
	if not avatar.IsExist() then return false end
	local classId = avatar.GetClassId()
	if not classId or not classId.GetInfo then return false end
	local info = classId:GetInfo()
	return info and info.className == "BARD"
end

-- Build NAME_TO_CATEGORY from L. Skipped on locale switches — the L table
-- is a metatabled lookup, so name-to-slot mapping is rebuilt every refresh
-- via the closure below. Cheap enough; the table has ≤14 entries.
local function buildNameMap()
	NAME_TO_CATEGORY = {}
	for slotId, keys in pairs( NAME_KEYS_PER_CATEGORY ) do
		for _, key in ipairs( keys ) do
			local localized = L and L[ key ]
			if type( localized ) == "string" and localized ~= "" then
				NAME_TO_CATEGORY[ localized ] = slotId
			end
		end
	end
end

-- Helper: bind a clone with its inner children + initial colour / fill width.
local function bindSlotClone( clone, slotId, iconSize, fillWidth, kind )
	clone:SetName("BardBuffSlot_" .. slotId)
	local icon = clone:GetChildChecked( "BardBuffSlotIcon", false )
	local fill = clone:GetChildChecked( "BardBuffSlotFill", false )
	local timeW = clone:GetChildChecked( "BardBuffSlotTime", false )

	-- Slot bounds = iconSize × iconSize (compact) or (iconSize + fillWidth) × iconSize (wide).
	local slotW = (kind == "wide") and (iconSize + 4 + fillWidth) or iconSize
	local p = clone:GetPlacementPlain()
	if type( p ) == "table" then
		p.sizeX, p.sizeY = slotW, iconSize
		clone:SetPlacementPlain(p)
	end

	-- Resize children. Wide variant: icon + fill bar to the right with timer above.
	if icon then
		local ip = icon:GetPlacementPlain()
		if type( ip ) == "table" then
			ip.posX, ip.posY = 0, 0
			ip.sizeX, ip.sizeY = iconSize, iconSize
			icon:SetPlacementPlain(ip)
		end
	end
	if fill then
		if kind == "wide" then
			local fp = fill:GetPlacementPlain()
			if type( fp ) == "table" then
				fp.posX = iconSize + 4
				fp.posY = math.floor( iconSize * 0.45 )
				fp.sizeX = fillWidth
				fp.sizeY = math.max( 6, math.floor( iconSize * 0.30 ) )
				fill:SetPlacementPlain(fp)
			end
			fill:SetBackgroundColor(fillColorFor( slotId ))
		else
			fill:Show(false)
		end
	end
	if timeW then
		if kind == "wide" then
			local tp = timeW:GetPlacementPlain()
			if type( tp ) == "table" then
				tp.posX = iconSize + 4
				tp.posY = 0
				tp.sizeX = fillWidth
				tp.sizeY = math.floor( iconSize * 0.45 )
				timeW:SetPlacementPlain(tp)
			end
		else
			timeW:Show(false)
		end
	end
	clone:Show(false)
	ClassBar.wtBardBuffSlot[ slotId ] = {
		slot       = clone,
		icon       = icon,
		fill       = fill,
		time       = timeW,
		baseFillW  = fillWidth,
		kind       = kind,
		state      = { buffId = nil, expiresAt = 0, durationMs = 0 },
	}
end

-- Panel look: the backdrop and the timer digits. The frame's back layer is
-- an EmptyScalingLayer, which paints WHITE until it is given a colour, so the
-- backdrop is set here rather than trusted to the XDB. Cached: it runs on
-- every refresh, and a SetBackgroundColor / Show per slot is a C++ crossing.
local _lookBg, _lookTimer = nil, nil

function ClassBar.ApplyBardBuffsLook()
	if not ClassBar.wtBardBuffsFrame then return end
	local a = tonumber( Config.profile and tracker().bardBuffsAlpha ) or 0.30
	if a < 0 then a = 0 elseif a > 1 then a = 1 end
	local base = Config.profile and Config.profile.colors and Config.profile.colors.groupBg
	local r, g, b = base and base.r or 0, base and base.g or 0, base and base.b or 0
	local bg = _lookBg
	if not bg or bg.r ~= r or bg.g ~= g or bg.b ~= b or bg.a ~= a then
		_lookBg = { r = r, g = g, b = b, a = a }
		ClassBar.wtBardBuffsFrame:SetBackgroundColor( _lookBg )
	end
	local timerOn = not (Config.profile and tracker().bardBuffsShowTimer == false)
	if timerOn ~= _lookTimer then
		_lookTimer = timerOn
		for _, rec in pairs( ClassBar.wtBardBuffSlot ) do
			if rec and rec.kind == "wide" and rec.time then rec.time:Show( timerOn ) end
		end
	end
end

local appliedIconSize
function ClassBar.BindBardBuffs()
	if not ClassBar.wtBardBuffsFrame then return end
	local template = ClassBar.wtBardBuffsFrame:GetChildChecked( "BardBuffSlot", false )
	if not template then return end
	local desc = template:GetWidgetDesc()
	if not desc then return end
	template:Show(false)

	local iconSize  = math.max( 16, math.min( 96, tracker().bardBuffsIconSize or 32 ) )
	if iconSize == appliedIconSize then return end
	appliedIconSize = iconSize
	local fillWidth = 100
	local hGap      = 8
	local vGap      = 6
	local cellW     = iconSize + 4 + fillWidth + hGap
	local cellH     = iconSize + vGap
	local right, bottom = 0, 0

	for _, slotId in ipairs( SLOT_ORDER ) do
		local grid = SLOT_GRID[ slotId ]
		if grid then
			local old = ClassBar.wtBardBuffSlot[ slotId ]
			local clone = old and old.slot or ClassBar.wtBardBuffsFrame:CreateChildByDesc( desc )
			if clone and clone.IsValid and clone:IsValid() then
				bindSlotClone( clone, slotId, iconSize,
					grid.kind == "compact" and 0 or fillWidth, grid.kind )
				local p = clone:GetPlacementPlain()
				if type( p ) == "table" then
					if grid.kind == "compact" then
						-- Gain row: icons packed tightly; no bar trail.
						p.posX = grid.col * (iconSize + 4)
					else
						p.posX = grid.col * cellW
					end
					p.posY = grid.row * cellH
					p.highPosX, p.highPosY = p.posX, p.posY
					clone:SetPlacementPlain(p)
					right  = math.max( right,  p.posX + (p.sizeX or iconSize) )
					bottom = math.max( bottom, p.posY + (p.sizeY or iconSize) )
				end
			end
		end
	end

	-- The frame is 200x120 in the XDB and the grid is about twice as wide:
	-- a child past its parent's size is clipped even with clipContent=false,
	-- so the third column never drew, and a backdrop would have covered half
	-- the grid. The frame takes the grid's size; its position stays DnD's.
	local fp = ClassBar.wtBardBuffsFrame:GetPlacementPlain()
	if type( fp ) == "table" and right > 0 and bottom > 0 then
		fp.sizeX, fp.sizeY = right, bottom
		ClassBar.wtBardBuffsFrame:SetPlacementPlain( fp )
	end

	_lookBg, _lookTimer = nil, nil   -- new slots: apply the look afresh
	ClassBar.ApplyBardBuffsLook()
end

-- Build a category-to-info mapping from the current buffs on the bard. We
-- scan in one pass per refresh so the per-tick cost is one engine call.
-- Decode bucket for the snapshot below; reused call to call.
local _decoded = {}

local function snapshotBuffsByCategory()
	-- Each field is the info table of the buff in that category, when the bard has one.
	---@type table<string, table?>
	local out = { attackOwn = nil, attackAlien = nil, attackProxy = nil,
		defenseOwn = nil, defenseAlien = nil, defenseProxy = nil,
		gainStack  = nil }
	if not bardAvatarId then return out end
	if not object.IsExist( bardAvatarId ) then return out end
	local list = object.GetBuffs(bardAvatarId, true)
	if type( list ) ~= "table" then return out end
	-- one batch call for the whole list (decodeBuffInfos, Auras.lua)
	local infos = E.Auras.DecodeBuffInfos( list, _decoded )
	for i = 1, #infos do
		local info = infos[ i ]
		if info.name then
			local nameStr = userMods.FromWString( info.name ) or ""
			-- Strip stray <rs ...> wrapper if engine emits it (rare but seen).
			nameStr = nameStr:gsub( "<[^>]+>", "" )
			local cat = NAME_TO_CATEGORY[ nameStr ]
			if cat then
				if cat == "attackOwn" or cat == "defenseOwn" then
					-- "Alien" = same buff but caster is not the bard.
					local casterId = E.Formatting.BuffCasterId( info, info.id )
					local target = (casterId and casterId ~= bardAvatarId)
						and (cat == "attackOwn" and "attackAlien" or "defenseAlien")
						or  cat
					-- Keep the first match for each target; engine returns active
					-- buffs in arrival order, which is fine for our display.
					if not out[ target ] then out[ target ] = info end
				else
					if not out[ cat ] then out[ cat ] = info end
				end
			end
		end
	end
	return out
end

local function applyBuffToSlot( slotId, info, nowMs )
	local rec = ClassBar.wtBardBuffSlot[ slotId ]
	if not rec or not rec.slot then return end
	if not info or not info.texture then
		rec.slot:Show(false)
		rec.state.buffId = nil
		return
	end
	-- Show + texture (only re-set when buff id changes to skip needless calls).
	if rec.state.buffId ~= info.id then
		if rec.icon then rec.icon:SetBackgroundTexture(info.texture) end
		rec.state.buffId      = info.id
		rec.state.durationMs  = info.durationMs or 0
	end
	rec.state.expiresAt = (info.remainingMs and info.remainingMs > 0)
		and (nowMs + info.remainingMs) or 0
	rec.slot:Show(true)
end

local function sampleSong( nowMs )
	local samples = TestMode.MuiTestEffects( TestMode.active.bard, nowMs, 2, 6 )
	return { attackAlien = samples[ 1 ], attackOwn = samples[ 2 ], attackProxy = samples[ 3 ],
		defenseAlien = samples[ 4 ], defenseOwn = samples[ 5 ], defenseProxy = samples[ 6 ], gainStack = samples[ 2 ] }
end

function ClassBar.RefreshBardBuffs()
	local preview = TestMode.active and TestMode.active.bard
	if not preview and not bardAvatarId then
		if ClassBar.wtBardBuffsFrame then ClassBar.wtBardBuffsFrame:Show(false) end
		return
	end
	if E.Visibility.uiHidden or not (preview or tracker().showBardBuffs) then
		if ClassBar.wtBardBuffsFrame then ClassBar.wtBardBuffsFrame:Show(false) end
		return
	end

	-- Rebuild name map opportunistically — L is metatabled, so the cost is
	-- 14 lookups + table replace. Skipped after the first build unless cleared.
	if not next( NAME_TO_CATEGORY ) then buildNameMap() end

	if appliedIconSize ~= tracker().bardBuffsIconSize then ClassBar.BindBardBuffs() end
	local nowMs = common.GetAbsTimeMs()
	local snap = preview and sampleSong( nowMs ) or snapshotBuffsByCategory()
	local settings = tracker()

	applyBuffToSlot( "attackAlien",  settings.showBardBuffsAttack  and snap.attackAlien  or nil, nowMs )
	applyBuffToSlot( "attackOwn",    settings.showBardBuffsAttack  and snap.attackOwn    or nil, nowMs )
	applyBuffToSlot( "attackProxy",  settings.showBardBuffsAttack  and snap.attackProxy  or nil, nowMs )
	applyBuffToSlot( "defenseAlien", settings.showBardBuffsDefense and snap.defenseAlien or nil, nowMs )
	applyBuffToSlot( "defenseOwn",   settings.showBardBuffsDefense and snap.defenseOwn   or nil, nowMs )
	applyBuffToSlot( "defenseProxy", settings.showBardBuffsDefense and snap.defenseProxy or nil, nowMs )

	-- Gain row — single buff drives three icons via stackCount.
	if settings.showBardBuffsGain and snap.gainStack and snap.gainStack.texture then
		local stack = snap.gainStack.stackCount or 1
		if stack < 1 then stack = 1 elseif stack > 3 then stack = 3 end
		for i = 1, 3 do
			local rec = ClassBar.wtBardBuffSlot[ "gain" .. i ]
			if rec and rec.slot then
				if i <= stack then
					if rec.icon and rec.state.buffId ~= snap.gainStack.id then
						rec.icon:SetBackgroundTexture(snap.gainStack.texture)
						rec.state.buffId = snap.gainStack.id
					end
					rec.slot:Show(true)
				else
					rec.slot:Show(false)
				end
			end
		end
	else
		for i = 1, 3 do
			local rec = ClassBar.wtBardBuffSlot[ "gain" .. i ]
			if rec and rec.slot then rec.slot:Show(false) end
		end
	end

	ClassBar.ApplyBardBuffsLook()
	ClassBar.wtBardBuffsFrame:Show(true)
end

-- Per-second tick: update timer text + decay-bar widths on visible slots.
-- Cheaper to drive from EVENT_SECOND_TIMER than OnFrame — the user can't
-- distinguish 100ms from 500ms precision on a multi-second buff.
function ClassBar.TickBardBuffs()
	local preview = TestMode.active and TestMode.active.bard
	if not preview and not bardAvatarId then return end
	if E.Visibility.uiHidden or not (preview or tracker().showBardBuffs) then return end
	local nowMs = common.GetAbsTimeMs()
	local timerOn = tracker().bardBuffsShowTimer ~= false
	for _, rec in pairs( ClassBar.wtBardBuffSlot ) do
		if rec and rec.slot and rec.state.buffId then
			local exp = rec.state.expiresAt
			if exp and exp > 0 and rec.kind == "wide" then
				local rem = exp - nowMs
				if rem < 0 then rem = 0 end
				if rec.time and timerOn then
					rec.time:SetVal("text", userMods.ToWString( string.format( "%ds", math.ceil( rem / 1000 ) ) ))
				end
				if rec.fill and rec.baseFillW and rec.baseFillW > 0 and rec.state.durationMs > 0 then
					local pct = rem / rec.state.durationMs
					if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
					local fp = rec.fill:GetPlacementPlain()
					if type( fp ) == "table" then
						fp.sizeX = pct * rec.baseFillW
						rec.fill:SetPlacementPlain(fp)
					end
				end
				if rem <= 0 then
					rec.slot:Show(false)
					rec.state.buffId = nil
				end
			end
		end
	end
end

function ClassBar.InitBardBuffs()
	if not isBardClass() then
		bardAvatarId = nil
		if ClassBar.wtBardBuffsFrame then ClassBar.wtBardBuffsFrame:Show(false) end
		return false
	end
	bardAvatarId = avatar.GetId()
	if not bardAvatarId then return false end
	buildNameMap()
	ClassBar.BindBardBuffs()
	ClassBar.RefreshBardBuffs()
	return true
end

-- Engine event hooks (registered from Init.lua). We only react when the
-- bard is the affected unit. UnitEvents.lua filtering would be cleaner but the
-- per-event check is cheap enough.
function ClassBar.OnBardBuffAddedOrRemoved( params )
	if not bardAvatarId then return end
	if not params or params.objectId ~= bardAvatarId then return end
	ClassBar.RefreshBardBuffs()
end

function ClassBar.OnBardBuffChanged( params )
	if not bardAvatarId then return end
	if not params or params.objectId ~= bardAvatarId then return end
	ClassBar.RefreshBardBuffs()
end
