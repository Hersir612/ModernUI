-- SPDX-License-Identifier: GPL-3.0-or-later

local Cast = E.Cast

--------------------------------------------------------------------------------
-- ModernUI :: CastIcon
--
-- Builds a name -> textureId map used by the cast bar icon as a fallback
-- when EVENT_ACTION_PROGRESS_START / EVENT_MOB_ACTION_PROGRESS_START arrives
-- without a spellId. Matches the resolution path used by the PicCastbar
-- reference addon: spellbook + usable inventory items + mounts + context
-- actions. Spell icons by spellId still come from spellLib.GetIcon directly
-- in castStart; this map is consulted only when spellId is nil.
--
--------------------------------------------------------------------------------

local function nameKey( wstr )
	if not wstr then return nil end
	return userMods.FromWString(wstr)
end

local function rememberSpell( spellId )
	if not spellId then return end
	local desc = spellLib.GetDescription(spellId)
	local key  = desc and nameKey( desc.name )
	local tex  = spellLib.GetIcon(spellId)
	if key and tex then Cast.castIconByName[ key ] = tex end
end

local function rememberInventorySlot( slot )
	if slot == nil then return end
	local itemId = containerLib.GetItem(ITEM_CONT_INVENTORY, slot)
	if not itemId then return end
	local info = itemLib.GetItemInfo(itemId)
	if not info or not info.isUsable then return end
	-- Item may grant a spell whose name differs from item name; populate the
	-- entry under the spell description name so EVENT_ACTION_PROGRESS_START's
	-- params.name matches. Item icon is the right texture for use-cast.
	local spellId = itemLib.GetSpell(itemId)
	if spellId then
		local desc = spellLib.GetDescription(spellId)
		local key  = desc and nameKey( desc.name )
		if key and info.icon then Cast.castIconByName[ key ] = info.icon end
	end
	-- Also store under item name as a safety net (some items use their own
	-- name on the cast event rather than the spell name).
	local itemName = nameKey( info.name )
	if itemName and info.icon then Cast.castIconByName[ itemName ] = info.icon end
end

function Cast.CastIconRebuild()
	-- Wipe and refill. Called on EVENT_AVATAR_CREATED and after addon reload.
	for k in pairs( Cast.castIconByName ) do Cast.castIconByName[ k ] = nil end

	local spellbook = avatar.GetSpellBook() or {}
	for _, id in pairs( spellbook ) do rememberSpell( id ) end

	local items = containerLib.GetItems(ITEM_CONT_INVENTORY) or {}
	for slot in pairs( items ) do rememberInventorySlot( slot ) end

	local mounts = mount.GetMounts() or {}
	for _, m in ipairs( mounts ) do
		local info = mount.GetInfo(m)
		local key  = info and nameKey( info.name )
		---@cast info table -- key is nil whenever info is
		if key and info.image then Cast.castIconByName[ key ] = info.image end
	end
end

function Cast.OnSpellbookElementAdded( params )
	if params and params.id then rememberSpell( params.id ) end
end

function Cast.OnContextActionPointStarted( params )
	if not params or not params.id then return end
	local info = avatar.GetContextActionInfo(params.id)
	local key  = info and nameKey( info.name )
	-- Read only under `key`, which is nil whenever info is.
	---@cast info -nil
	if key and info.image then Cast.castIconByName[ key ] = info.image end
end
