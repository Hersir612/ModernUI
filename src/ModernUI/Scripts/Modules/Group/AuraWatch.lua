-- SPDX-License-Identifier: GPL-3.0-or-later

local Group = E.Group

--------------------------------------------------------------------------------
-- ModernUI :: AuraWatch — lean ElvUI BuffIndicator/AuraWatch: one corner
-- beacon per party/raid slot, lit when the unit carries ANY aura from the
-- shared watch list (settings.auraWatchList — same string format as the
-- aura-bar lists, edited by the same AuraListEditor popup; a per-name colour
-- swatch from the editor tints the beacon, default green).
--
-- The beacon rides the slot refresh that already fetched object.GetBuffs —
-- all indicators consume the same decoded array.
--------------------------------------------------------------------------------

local SZ = 10
local DEFAULT_COLOR = { r = 0.1, g = 0.85, b = 0.25, a = 1 }
local BORDER_COLOR  = { r = 0.05, g = 0.05, b = 0.05, a = 0.9 }

-- The editor mutates lists in place. Cache empty lists as well.
local dirty, members, tints = true, nil, nil
function Group.InvalidateAuraWatch()
	dirty, members, tints = true, nil, nil
end

local function watchMap()
	if dirty then
		members, tints = E.Auras.ParseList( E.Config.profile.auraWatchList or {} )
		dirty = false
	end
	return members, tints
end

-- Spawn the two-layer beacon (dark border + colored fill) from the slot's
-- BuffSlot template — the ReadyCheck swatch technique.
function Group.BindAuraWatchSlot( parent, name, x, y )
	if not parent then return nil end
	local tpl = parent:GetChildChecked( "BuffSlot", false )
	if not tpl then return nil end
	local desc = tpl:GetWidgetDesc()
	if not desc then return nil end
	local function spawn( host, nm, px, py, w, h, prio )
		local clone = host:CreateChildByDesc( desc )
		if not (clone and clone.IsValid and clone:IsValid()) then return nil end
		clone:SetName(nm)
		clone:SetPlacementPlain({ posX = px, posY = py, sizeX = w, sizeY = h })
		clone:SetPriority(prio)
		clone:Show(false)
		return clone
	end
	local outer = spawn( parent, name, x, y, SZ, SZ, 84 )
	if not outer then return nil end
	outer:SetBackgroundColor(BORDER_COLOR)
	local fill = spawn( outer, name .. "Fill", 1, 1, SZ - 2, SZ - 2, 85 )
	if fill then fill:SetBackgroundColor(DEFAULT_COLOR) end
	return { outer = outer, fill = fill, lit = nil }
end

-- Decode bucket for callers that pass only the id-list; reused call to call.
local _decoded = {}

-- Refresh one slot's beacon from the already-fetched buff list.
function Group.RefreshAuraWatchSlot( rec, id, buffs, infos )
	if not rec or not rec.outer then return end
	local map, colors
	if id and E.Config.profile.auraWatchEnabled then map, colors = watchMap() end
	local lit, color = false, nil
	if map then
		-- infos: pre-decoded buff infos shared by the party/raid refresh
		-- (decodeBuffInfos). Iterate it directly when present; otherwise fall
		-- back to decoding the id-list ourselves (nil-infos callers).
		if infos == nil and type( buffs ) == "table" then
			infos = E.Auras.DecodeBuffInfos( buffs, _decoded )  -- one batch call
		end
		if infos then
			for i = 1, #infos do
				local info = infos[ i ]
				if info then
					local k = E.AuraBars.AuraBuffNameKey and E.AuraBars.AuraBuffNameKey( info ) or ""
					local entry = (k ~= "") and map[ k ] or nil
					if entry then
						lit = true
						color = colors and colors[ k ] or nil
						break
					end
				end
			end
		end
	end
	if lit ~= rec.lit then
		rec.lit = lit
		rec.outer:Show(lit)
	end
	if lit and rec.fill then
		rec.fill:SetBackgroundColor(color or DEFAULT_COLOR)
	end
end
