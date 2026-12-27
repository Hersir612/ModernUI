-- SPDX-License-Identifier: GPL-3.0-or-later

local Group = E.Group
local Roster = E.Roster

--------------------------------------------------------------------------------
-- ModernUI :: ReadyCheck
--
-- Per-slot indicator that lights up while a raid- or group-leader ready-
-- check is active. Subscribes to EVENT_READY_CHECK_STARTED /
-- INFO_CHANGED / ENDED, walks raid.GetReadyCheckInfo() /
-- group.GetReadyCheckInfo() and matches each entry to a party/raid slot
-- by uniqueId. Pattern lifted from Universe GUIController.lua:597–608
-- and the per-bar Show/HideReadyStateInGUI helpers in GUIPanels.lua.
--
-- The indicator is a solid-coloured 16×16 panel on the right of the
-- name, painted green / red / yellow for READY / NOT_READY / UNKNOWN.
-- Stock textures aren't shipped in any addon archive we have access to,
-- so a colour swatch is the lightest path — no extra texture files,
-- no XDB.
--------------------------------------------------------------------------------

local CHECK_COLORS = {
	[ READY_CHECK_READY_STATE_READY     ] = { r = 0.20, g = 0.85, b = 0.20, a = 1.00 },
	[ READY_CHECK_READY_STATE_NOT_READY ] = { r = 0.90, g = 0.20, b = 0.20, a = 1.00 },
	[ READY_CHECK_READY_STATE_UNKNOWN   ] = { r = 0.85, g = 0.85, b = 0.20, a = 1.00 },
}
local CHECK_FALLBACK_COLOR = CHECK_COLORS[ READY_CHECK_READY_STATE_UNKNOWN ]
local CHECK_BORDER_COLOR   = { r = 0.05, g = 0.05, b = 0.05, a = 1.00 }

local CHECK_SZ = 16

-- Taskbar-icon flash count when a ready-check starts. common.SetIconFlash
-- flashes the game's taskbar icon this many times, or until the window regains
-- focus (whichever comes first) — so a player who has the client minimised or
-- in the background gets alerted to respond. Gated by settings.readyCheckFlash.
local FLASH_COUNT = 10

-- True only while a ready-check is in progress. refreshReadyCheck is also wired
-- into onGroupChanged (every group/raid composition event), so without this
-- gate each such event would pay a GetReadyCheckInfo C-call + a 30-swatch hide
-- sweep even when no check is running. Set by the start/info events, cleared on
-- end or when the engine reports the check finished.
local _activeReadyCheck = false

function Group.IsReadyCheckActive()
	return _activeReadyCheck
end

local function setActive( active )
	if _activeReadyCheck == active then return end
	_activeReadyCheck = active
	-- Reserve name space only while the swatch is displayed.
	if E.Portraits.ApplyPartyPortraitLayout then E.Portraits.ApplyPartyPortraitLayout() end
	for _, name in pairs( Group.wtRaidName ) do
		local p = name:GetPlacementPlain()
		if p then
			p.highPosX = active and 20 or 4
			name:SetPlacementPlain( p )
		end
	end
	if Group.GroupToolsRefreshToolbar then Group.GroupToolsRefreshToolbar() end
end

-- The swatch is a two-layer widget: an outer 16×16 painted in the
-- dark border colour, and an inner 14×14 child inset 1px on every
-- side carrying the actual state colour. paintCheckIcon updates only
-- the inner fill so the border stays consistent across READY /
-- NOT_READY / UNKNOWN.
local function paintCheckIcon( rec, state )
	if not rec or not rec.outer or not rec.outer.IsValid or not rec.outer:IsValid() then return end
	local color = CHECK_COLORS[ state ] or CHECK_FALLBACK_COLOR
	if rec.inner and rec.inner.IsValid and rec.inner:IsValid() then
		rec.inner:SetBackgroundTexture(nil)
		rec.inner:SetBackgroundColor(color)
	end
	rec.outer:Show(true)
end

local function hideCheckIcon( rec )
	if rec and rec.outer and rec.outer.IsValid and rec.outer:IsValid() then
		rec.outer:Show(false)
	end
end

-- Accept sparse and zero-based lists. Compare UniqueId values directly.
local function findMemberState( checkMembers, uniqueId )
	if uniqueId == nil or type( checkMembers ) ~= "table" then return nil end
	for _, m in pairs( checkMembers ) do
		if m and m.uniqueId == uniqueId then return m.state end
	end
	return nil
end

local function readCheckInfo()
	if raid.IsExist() then
		return raid.GetReadyCheckInfo()
	elseif group.IsExist() then
		return group.GetReadyCheckInfo()
	end
	return nil
end

function Group.HideAllReadyCheck()
	for n = 1, Roster.PARTY_SLOTS do hideCheckIcon( Group.wtPartyCheck[ n ] ) end
	for n = 1, Group.RAID_SLOTS  do hideCheckIcon( Group.wtRaidCheck[ n ]  ) end
end

function Group.RefreshReadyCheck( restore )
	if not (restore or _activeReadyCheck) then return end -- nothing shown; skip the C-call + sweep
	local info = readCheckInfo()
	if not info or not info.isInProgress then
		setActive( false )
		Group.HideAllReadyCheck()
		return
	end
	setActive( true )
	for n = 1, Roster.PARTY_SLOTS do
		local m = Roster.partyMembers[ n ]
		local state = m and m.uniqueId and findMemberState( info.members, m.uniqueId ) or nil
		if state then paintCheckIcon( Group.wtPartyCheck[ n ], state )
		else          hideCheckIcon(  Group.wtPartyCheck[ n ] ) end
	end
	for n = 1, Group.RAID_SLOTS do
		local m = Roster.raidMembers[ n ]
		local visible = not Group.GroupToolsRaidSlotVisible or Group.GroupToolsRaidSlotVisible( n )
		local state = visible and m and m.uniqueId and findMemberState( info.members, m.uniqueId ) or nil
		if state then paintCheckIcon( Group.wtRaidCheck[ n ], state )
		else          hideCheckIcon(  Group.wtRaidCheck[ n ] ) end
	end
end

function Group.OnReadyCheckStarted( _params )
	setActive( true )
	Group.RefreshReadyCheck()
	-- Flash the taskbar icon so a backgrounded/minimised client is noticed. The
	-- engine stops flashing as soon as the window regains focus, so the leader
	-- who started the check (already focused) effectively sees nothing.
	if E.Config.profile and E.Config.profile.readyCheckFlash ~= false and common.SetIconFlash then
		common.SetIconFlash( FLASH_COUNT )
	end
end
function Group.OnReadyCheckInfoChanged( _params ) Group.RefreshReadyCheck( true ) end
function Group.OnReadyCheckEnded(       _params ) setActive( false ); Group.HideAllReadyCheck()  end

-- Spawn one BuffSlot clone configured as a passive swatch panel: stack /
-- time children hidden, input transparent so clicks pass through to the
-- underlying unit slot. Returns the widget or nil. Used twice in
-- bindReadyCheckSlot — once for the dark border, once for the inner fill.
local function _spawnSwatchPanel( parent, desc, name, x, y, w, h, priority )
	local clone = parent:CreateChildByDesc( desc )
	if not (clone and clone.IsValid and clone:IsValid()) then return nil end
	clone:SetName(name)
	local p = clone:GetPlacementPlain()
	if type( p ) == "table" then
		p.posX, p.highPosX = x, x
		p.posY, p.highPosY = y, y
		p.sizeX, p.sizeY   = w, h
		clone:SetPlacementPlain(p)
	end
	local stack = clone:GetChildChecked( "BuffStackText", false )
	local timeW = clone:GetChildChecked( "BuffTimeText",  false )
	if stack then stack:Show(false) end
	if timeW then timeW:Show(false) end
	clone:SetTransparentInput(true)
	if priority then clone:SetPriority(priority) end
	return clone
end

-- Clone the BuffSlot template under `parent` twice: the outer holds the
-- dark 1px border, the inner sits 1px inset and carries the state colour
-- paintCheckIcon flips between READY / NOT_READY / UNKNOWN. The pair is
-- returned as { outer, inner } so callers can Show/Hide the whole swatch
-- without juggling two widgets. Outer priority 80 keeps it above the
-- strip / aspect (priority 50); inner is a child so it draws on top of
-- the outer's background.
function Group.BindReadyCheckSlot( parent, name, x, y )
	if not parent then return nil end
	local tpl = parent:GetChildChecked( "BuffSlot", false )
	if not tpl then return nil end
	local desc = tpl:GetWidgetDesc()
	if not desc then return nil end

	local outer = _spawnSwatchPanel( parent, desc, name, x, y, CHECK_SZ, CHECK_SZ, 80 )
	if not outer then return nil end
	outer:SetBackgroundColor(CHECK_BORDER_COLOR)

	local inner = _spawnSwatchPanel( outer, desc, name .. "Fill",
		1, 1, CHECK_SZ - 2, CHECK_SZ - 2, 90 )
	if inner then
		inner:SetBackgroundColor(CHECK_FALLBACK_COLOR)
		inner:Show(true)
	end

	outer:Show(false)
	return { outer = outer, inner = inner }
end
