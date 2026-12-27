-- SPDX-License-Identifier: GPL-3.0-or-later

local Group = E.Group

--------------------------------------------------------------------------------
-- ModernUI :: DispelHighlight — Universe-style "cleanable debuff" slot wash.
--
-- Tints a party/raid slot when the member carries a DISPELLABLE (cleanable)
-- debuff — a non-positive buff in the Allods "magics" / "stackablemagics"
-- school group (object.GetBuffInfo(id).groups). This is the healer-dispellable
-- test Universe uses (NOT canDetach — that is the RMB self-remove flag, a
-- different concept). Allods has no Magic/Curse/Disease/Poison split, so it is a
-- single highlight colour, not per-type like ElvUI.
--
-- Mirrors AuraWatch/ReadyCheck: a full-slot overlay panel cloned from the slot's
-- BuffSlot template, shown when a cleanable debuff is present. Priority 0 keeps
-- it above the HP fill (both priority 0, but the clone is created later so it
-- draws on top) yet below the name (priority 1), so names stay readable; buff
-- icons / aspect / ready-check swatch (priority 80+) also stay on top. Rides the
-- shared object.GetBuffs already fetched once per slot refresh.
--------------------------------------------------------------------------------

-- Semi-transparent wash so the class-coloured HP bar still reads underneath.
-- Purple = "magic" (the dispellable school). Tune in-game.
local DEFAULT_COLOR = { r = 0.62, g = 0.20, b = 0.90, a = 0.34 }

-- A non-positive buff in the magics / stackablemagics group = healer-cleanable.
local function isCleanable( info )
	if not info or info.isPositive then return false end
	local g = info.groups
	if type( g ) ~= "table" then return false end
	return (g.magics or g.stackablemagics) and true or false
end

-- Spawn the full-slot wash overlay from the slot's BuffSlot template.
function Group.BindDispelSlot( parent )
	if not parent then return nil end
	local tpl = parent:GetChildChecked( "BuffSlot", false )
	if not tpl then return nil end
	local desc = tpl:GetWidgetDesc()
	if not desc then return nil end
	local pp = parent:GetPlacementPlain()
	local w  = (type( pp ) == "table" and pp.sizeX) or Group.RAID_SLOT_W
	local h  = (type( pp ) == "table" and pp.sizeY) or 18

	local clone = parent:CreateChildByDesc( desc )
	if not (clone and clone.IsValid and clone:IsValid()) then return nil end
	clone:SetName( "DispelWash" )
	clone:SetPlacementPlain({ posX = 0, posY = 0, sizeX = w, sizeY = h })
	clone:SetPriority( 0 )              -- above HP fill (created later), below name (prio 1)
	clone:SetBackgroundTexture( nil )   -- drop the BuffSlot icon; paint a flat colour
	clone:SetBackgroundColor( DEFAULT_COLOR )
	local stack = clone:GetChildChecked( "BuffStackText", false )
	local timeW = clone:GetChildChecked( "BuffTimeText",  false )
	if stack then stack:Show( false ) end
	if timeW then timeW:Show( false ) end
	clone:SetTransparentInput( true )   -- clicks pass through to the slot
	clone:Show( false )
	return { wash = clone, lit = nil }
end

-- Decode bucket for callers that pass only the id-list; reused call to call.
local _decoded = {}

-- Refresh one slot's wash from the already-fetched buff list.
function Group.RefreshDispelSlot( rec, id, buffs, infos )
	if not rec or not rec.wash then return end
	local lit = false
	if E.Config.profile and E.Config.profile.dispelHighlight ~= false and id then
		-- infos: pre-decoded buff infos shared by the party/raid refresh
		-- (decodeBuffInfos). Iterate it when present; else decode the id-list.
		if infos == nil and type( buffs ) == "table" then
			infos = E.Auras.DecodeBuffInfos( buffs, _decoded )  -- one batch call
		end
		if infos then
			for i = 1, #infos do
				if isCleanable( infos[ i ] ) then lit = true; break end
			end
		end
	end
	if lit ~= rec.lit then
		rec.lit = lit
		rec.wash:Show( lit )
	end
end
