-- SPDX-License-Identifier: GPL-3.0-or-later

local Widgets = E.Widgets

--------------------------------------------------------------------------------
-- ModernUI :: WidgetPool
--
-- Tiny widget pool — alternative to DestroyWidget+CreateChildByDesc churn for
-- widgets that get rebuilt during a session (buff slots when settings.maxBuffs
-- changes, clones during raid roster updates, etc).
--
-- Pool semantics:
--   poolAcquire(key, parent) → re-parents a parked widget into `parent` and
--                          returns it, or nil if the pool is empty. Caller MUST
--                          then set name, placement, visibility.
--   poolRelease(key, w)  → hides w and parks it in pool `key` for later reuse
--                          (or destroys it once the pool holds POOL_CAP). After
--                          release, caller must not touch the widget.
--   poolFreeCount(key)   → number of available widgets in the pool (diag).
--   poolClear(key)       → destroy all parked widgets and drop the pool.
--
-- Design notes:
--   - Parked widgets live in the engine's FactoryCache (mainForm:GetFactoryCache(),
--     one per addon; first real consumer here — AceGUI's factory stayed
--     backend-agnostic and parks off-screen instead). Unlike a hidden child of
--     a live group, the cache is outside the widget tree: no tree traversal,
--     no reactions, and its AddChild is the engine's optimized parking path
--     (see FactoryCache in the Allods Lua API reference). Re-parenting on acquire also
--     fixes the old cross-group hazard: a widget released from one group can
--     now be acquired by another and actually move there.
--   - POOL_CAP bounds a pool at the worst rebind working set (2×MAX_BUFF_SLOTS
--     per group) so a shrunk maxBuffs doesn't strand an unbounded hidden fleet.
--   - Pool key is an arbitrary string — typically the template name
--     ("BuffSlot", "PartyMenuBtn", etc). Caller decides granularity.
--   - SampleCommon's advWidgetFactory adds OOP/limits/cache-TTL on top of the
--     same FactoryCache; we keep the tiny subset we actually use.
--------------------------------------------------------------------------------

local pools = {}
local wtCache

local POOL_CAP = 64  -- ≥ 2×MAX_BUFF_SLOTS: a full rebind cycles through the pool

local function factoryCache()
	if not wtCache then wtCache = mainForm:GetFactoryCache() end
	return wtCache
end

function Widgets.PoolAcquire( poolKey, parent )
	local p = pools[ poolKey ]
	if not p or #p.free == 0 then return nil end
	-- Drain stale (destroyed externally) entries until we find a live one.
	while #p.free > 0 do
		local w = table.remove( p.free )
		if w and w.IsValid and w:IsValid() then
			parent:AddChild( w )
			return w
		end
	end
	return nil
end

function Widgets.PoolRelease( poolKey, widget )
	if not (widget and widget.IsValid and widget:IsValid()) then return end
	local p = pools[ poolKey ]
	if not p then p = { free = {} }; pools[ poolKey ] = p end
	if #p.free >= POOL_CAP then
		widget:DestroyWidget()
		return
	end
	widget:Show(false)
	factoryCache():AddChild( widget )
	table.insert( p.free, widget )
end

function Widgets.PoolFreeCount( poolKey )
	local p = pools[ poolKey ]
	return p and #p.free or 0
end

function Widgets.PoolClear( poolKey )
	local p = pools[ poolKey ]
	if not p then return end
	for _, w in ipairs( p.free ) do
		if w and w.DestroyWidget then w:DestroyWidget() end
	end
	pools[ poolKey ] = nil
end
