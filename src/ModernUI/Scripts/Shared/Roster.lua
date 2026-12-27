-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Roster
--
-- Plain-Lua re-implementation of SampleCommon's advWidgetDynamicList API
-- (objectId → widget map with Add / Remove / SetList / Intersect / RemoveAll
-- semantics). The original lives on top of the Class()/TWidget OOP stack and
-- pulls in ~1600 lines of infrastructure to use; this version stays a few
-- closures over our existing WidgetPool, so it costs ~80 lines and zero new
-- globals beyond `makeRoster`.
--
-- Intended use: any feature where a set of objectIds (party members, visible
-- nameplates, in-range hostiles, floating-combat-text owners, …) maps 1:1
-- to widgets that need to come/go with the set. Caller provides:
--
--   factory( objectId )   - must return a widget (or nil to skip). Typically
--                           wraps poolAcquire(K, parent) → if nil, CreateChildByDesc.
--   cleanup( widget )     - hide + release back to pool. Typically wraps
--                           poolRelease( K, widget ).
--
-- API:
--   r:Get( id )           - widget or nil
--   r:Add( id )           - returns (widget, isNew). Existing → (w, false).
--   r:Remove( id )        - returns the widget that was removed (or nil).
--   r:SetList( ids )      - add every id in the array, remove any current id
--                           not in the new array. Single Intersect call.
--   r:RemoveAll()         - drop every entry.
--   r:IsEmpty()           - bool.
--   r:Pairs()             - iterator over (id, widget).
--   r:Count()             - current size.
--
-- Use site: Nameplates (`npRoster`, Scene.lua:460) maps visible object ids
-- to plate records. Written ahead of it so the next dynamic-set feature
-- (floating text, in-range hostiles, …) doesn't have to invent the wheel either.
--------------------------------------------------------------------------------

function E.Roster.MakeRoster( factory, cleanup )
	local hash = {}
	local count = 0  -- #entries; Count() is asked once per spawned unit
	local roster = {}

	function roster:Get( id )
		if id == nil then return nil end
		return hash[ id ]
	end

	function roster:Add( id )
		if id == nil then return nil, false end
		local w = hash[ id ]
		if w then return w, false end
		w = factory and factory( id ) or nil
		if w then hash[ id ] = w; count = count + 1 end
		return w, true
	end

	function roster:Remove( id )
		if id == nil then return nil end
		local w = hash[ id ]
		if w then
			if cleanup then cleanup( w ) end
			hash[ id ] = nil
			count = count - 1
		end
		return w
	end

	-- Set the roster to exactly `ids`. Existing widgets for ids still in the
	-- list stay; ids no longer present get released via cleanup; new ids get
	-- added via factory. O(N+M) where N=current, M=new.
	--
	-- Release BEFORE acquire, and that order is load-bearing whenever the
	-- factory draws from a fixed pool: adding first makes the peak size
	-- |old ∪ new|, so a churning set of nearly cap size runs the pool dry and
	-- the factory answers nil for ids that had a widget waiting for them one
	-- statement later. Measured in game 2026-08-23: a city with ~92 plates of a
	-- 100 ceiling logged 49 such misses, each one a unit left without a
	-- nameplate until some later tick. Removing first caps the peak at
	-- max(|old|, |new|).
	function roster:SetList( ids )
		if type( ids ) ~= "table" then return end
		local present = {}
		for i = 1, #ids do present[ ids[ i ] ] = true end
		for id, _ in pairs( hash ) do
			if not present[ id ] then self:Remove( id ) end
		end
		for i = 1, #ids do self:Add( ids[ i ] ) end
	end

	function roster:RemoveAll()
		for id, _ in pairs( hash ) do
			if cleanup then cleanup( hash[ id ] ) end
			hash[ id ] = nil
		end
		count = 0
	end

	function roster:IsEmpty()
		return next( hash ) == nil
	end

	function roster:Pairs()
		return pairs( hash )
	end

	function roster:Count()
		return count
	end

	return roster
end

-- True when the avatar may run raid-management actions on members: the raid
-- leader OR a leader's helper (assistant). The stock raid menu gates ready
-- check / move-to-group / kick on this, not on leadership alone — so before
-- this an assistant saw a stunted menu (those items hid behind raid.IsLeader).
-- raid.GetMemberRights is keyed by RAID_MEMBER_RIGHT_*; LEADER_HELPER is the
-- assistant flag. avatar.GetUniqueId gives the key to query our own rights.
function E.Roster.AmRaidAdmin()
	if not raid.IsExist() then return false end
	local me = avatar.GetUniqueId()
	if not me then return false end
	if raid.GetLeader() == me then return true end
	local rights = raid.GetMemberRights(me)
	return type( rights ) == "table" and rights[ RAID_MEMBER_RIGHT_LEADER_HELPER ] == true
end
