-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ModernUI :: Monitor
--
-- Thin wrapper over the roleUnit / unitWatchers / dispatchUnit machinery in
-- PE.lua. Keeps PE.lua's existing implementation; this module just provides a
-- nicer API for the typical pattern of "this role's refresh fn is X, current
-- unit id is Y" — instead of editing two scattered tables (roleRefresh + the
-- setRoleUnit calls) you express it in one place.
--
-- API:
--   monitor(role, refreshFn)     — register a role's refresh fn. Equivalent
--                                  to `roleRefresh[role] = refreshFn`.
--   monitorAssign(role, id)      — set the unit id for a role. Calls
--                                  setRoleUnit (which manages PE subscribe/
--                                  unsubscribe), then invokes the refresh fn
--                                  exactly once. id may be nil to clear.
--   monitorId(role)              — return current unit id for role (or nil).
--   monitorRefresh(role)         — invoke the registered refresh fn once
--                                  without changing the assigned unit. Useful
--                                  after settings/widget state changes.
--
-- Why so thin: the existing PE/role machinery is already minimal (~60 lines
-- in PE.lua); a full advWidgetObjectMonitor port from SampleCommon would
-- require vendoring the entire class-system stack (~2500 lines) just to
-- rename existing operations. This wrapper is the 95%-value/5%-cost option.
-- Future expansion candidates: auto-Show/hide a widget on assign(nil)/assign(id),
-- per-role event filtering, attached widget refs.
--
-- LOAD ORDER: must come AFTER PE.lua (uses setRoleUnit). Init.lua may use it
-- in place of the scattered `roleRefresh[...] = ...` block.
--------------------------------------------------------------------------------

function monitor( role, refreshFn )
	if not role or type( refreshFn ) ~= "function" then return end
	roleRefresh[ role ] = refreshFn
end

-- The role's health-only repaint for EVENT_OBJECT_HEALTH_CHANGED (PE.lua);
-- without one the health event takes the full refresh.
function monitorHealth( role, healthFn )
	if not role or type( healthFn ) ~= "function" then return end
	roleHealth[ role ] = healthFn
end

function monitorAssign( role, id )
	if not role then return end
	setRoleUnit( role, id )
	local fn = roleRefresh[ role ]
	if fn then fn() end
end

function monitorId( role )
	return role and roleUnit[ role ] or nil
end

function monitorRefresh( role )
	local fn = role and roleRefresh[ role ]
	if fn then fn() end
end
