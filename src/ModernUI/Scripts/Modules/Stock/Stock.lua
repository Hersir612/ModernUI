-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local Stock = E.Stock

-- Maps each useStock* setting to the stock addon names it controls.
-- true = use stock (load addon, hide our equivalent widget)
-- false (default) = use our widget (unload stock addon)
-- Managed addons that respond to StateLoad/UnloadManagedAddon. The remaining
-- stock frames (player/target/party/pet/ToT) live INSIDE the Plates addon
-- and are toggled via applyStockPlates() — see below.
Stock.STOCK_GROUPS = {
	useStockCastbar = { "Castbar"         },
	useStockBuffs   = { "Buffs"           },
	useStockMinimap = { "Minimap"         },
	useStockTarget  = { "TargetSelection" },
	useStockRaid    = { "Raid"            },
}

-- Stock player/target/party/mount/ToT panels are children of the "Plates" addon.
-- Discovered via Universe addon (which uses common.GetAddonMainForm("Plates")).
-- Plates stays loaded while any of its panels is stock (useStockMount is on by
-- default); with all of them hidden applyStockPlates unloads it whole.
-- Verified on the live client with /mui dumpplates: Plates has exactly FIVE
-- direct children —
--   Avatar        — stock player frame (Bars/Health, Mana, Rage, portrait, …)
--   Target        — stock target frame
--   TargetsTarget — stock ToT frame
--   Mount         — mount frame
--   Party         — stock party/group panel (Member01..N, each with its own PetBar)
-- There is NO "Pet" widget: the stock pet bar hangs off the stock PLAYER frame
-- as Avatar -> PetBar, which is why useStockPet used to flip nothing at all.
-- Entries are therefore slash-separated PATHS, resolved by platesChild(). Note
-- the consequence of that nesting: useStockPet is only visible while
-- useStockPlayer is on, since hiding Avatar hides its PetBar along with it.
Stock.PLATES_CHILDREN = {
	useStockPlayer = { "Avatar"        },
	useStockMount  = { "Mount"         },
	useStockParty  = { "Party"         },
	useStockPet    = { "Avatar/PetBar" },
	useStockTarget = { "Target"        },
	useStockToT    = { "TargetsTarget" },
}

-- Resolve a PLATES_CHILDREN entry ("Avatar", "Avatar/PetBar") to a widget, or
-- nil if any segment is absent. GetChildUnchecked per segment — a foreign tree
-- is never read with the checked variant (see applyStockPlates below).
function Stock:Child( plates, path )
	local w = plates
	for part in string.gmatch( path, "[^/]+" ) do
		if not w then return nil end
		w = w:GetChildUnchecked( part, false )
	end
	return w
end

local function plateEnabled( setting )
	return Config.profile[ setting ] or (setting == "useStockPlayer" and Config.ClassStockPlayer())
end

-- The class override keeps Plates loaded even if all global toggles are off.
function Stock.AllPlatesChildrenHidden()
	if not Config.profile then return false end
	for setting, _ in pairs( Stock.PLATES_CHILDREN ) do
		if plateEnabled( setting ) then return false end
	end
	return true
end

-- Plates can re-show these children after our target/roster event handlers.
-- Listen only while replacing a panel. The engine counts each subscription.
---@type table<string, WidgetSafe>
local watched = {}
local function watchPlate( key, widget )
	local old = watched[ key ]
	if old == widget then return end
	if old and old:IsValid() then
		---@cast old +ResourceId
		if widget and old:IsEqual( widget ) then return end
		old:SetOnShowNotification( false )
	end
	watched[ key ] = widget
	if widget then widget:SetOnShowNotification( true ) end
end

local function releasePlates()
	watchPlate( "useStockPlayer", nil )
	watchPlate( "useStockTarget", nil )
	watchPlate( "useStockToT", nil )
	watchPlate( "useStockParty", nil )
end

local reputation
local suppressed = {}
-- A widget can be locally shown inside a panel another addon has disabled.
-- Watching its next show is independent of taking responsibility for hiding it.
function Stock.CanHide( w )
	return w:IsVisibleEx() and w:IsEnabledEx() and w:GetFade() > 0
end

local function suppress( name, widget, hide )
	local old = suppressed[ name ]
	if old and (not hide or not widget or (old ~= widget and (not old:IsValid() or not old:IsEqual( widget )))) then
		suppressed[ name ] = nil
		if old:IsValid() and not old:IsVisible() then old:Show( true ) end
	end
	if hide and widget and Stock.CanHide( widget ) then
		suppressed[ name ] = widget
		widget:Show( false )
	end
end

-- Only undo unloads initiated here. Missing, disabled and transitioning addons
-- belong to the client or to another addon, even when a profile is reapplied.
local unloaded = {}
local function addonStates()
	local states = {}
	for _, info in ipairs( common.GetStateManagedAddons() ) do
		states[ info.name ] = info.state
	end
	return states
end

function Stock.UseAddon( name, stock, states )
	if stock and not unloaded[ name ] then return end
	local state = (states or addonStates())[ name ]
	if state == ADDON_STATE_LOADED then
		unloaded[ name ] = nil
		if not stock then
			unloaded[ name ] = true
			common.StateUnloadManagedAddon( name )
		end
	elseif stock and unloaded[ name ] and state == ADDON_STATE_NOT_LOADED then
		unloaded[ name ] = nil
		common.StateLoadManagedAddon( name )
	end
end

local function onStockShow( params )
	local addon = params and params.addonName
	if addon ~= "Plates" and addon ~= "ContextActionbar" and not Stock.IsClassAddon( addon ) then return end
	local w = params.widget
	if not w or not w:IsValid() or not w:IsVisible() then return end
	if Stock.OnClassWidgetShow( params.addonName, w ) then return end
	if params.addonName == "ContextActionbar" and reputation and reputation:IsValid() and reputation:IsEqual(w) then
		suppress( "Reputation", w, true )
		return
	end
	if params.addonName ~= "Plates" then return end
	for key, child in pairs( watched ) do
		---@cast child +ResourceId
		if not plateEnabled( key ) and child:IsValid() and (child == w or child:IsEqual( w )) then
			suppress( key, w, true )
			return
		end
	end
end

local function syncPlates( plates )
	if not plates then releasePlates(); return end
	for setting, names in pairs( Stock.PLATES_CHILDREN ) do
		local stock = plateEnabled( setting ) and true or false
		for _, path in ipairs( names ) do
			local w = Stock:Child( plates, path )
			local guarded = setting == "useStockPlayer" or setting == "useStockTarget" or setting == "useStockToT" or setting == "useStockParty"
			if guarded then watchPlate( setting, not stock and w or nil ) end
			suppress( setting, w, not stock )
		end
	end
end

-- Foreign (stock) widget trees are read with GetChildUnchecked, never
-- GetChildChecked: the checked variant logs an engine error + stack and bumps
-- the addon's ErrorStatistics counter for every miss — and this runs from a 1Hz
-- enforce loop, so a single wrong name is a permanent error stream in mods.txt
-- (that is exactly what the "Pet" name did). Our OWN mainForm keeps
-- GetChildChecked (fail-fast).
local function applyPlates( states )
	local plates = common.GetAddonMainForm( "Plates" )
	if Stock.AllPlatesChildrenHidden() then
		Stock.SyncClassPanels()
		syncPlates( plates )
		releasePlates()
		Stock.UseAddon( "Plates", false, states )
		return
	end
	if not plates and unloaded.Plates then
		Stock.UseAddon( "Plates", true, states )
		plates = common.GetAddonMainForm( "Plates" )
	end
	syncPlates( plates )
	-- Embedded resources can become visible when we return the player frame.
	Stock.SyncClassPanels()
end

function Stock.ApplyStockPlates()
	if Config.profile then applyPlates() end
end

-- Also catch a replaced form after a managed addon reload.
function Stock.EnforceStockPlates()
	if not Config.profile then return end
	syncPlates( common.GetAddonMainForm( "Plates" ) )
end

-- The stock experience + spark gauges live under the always-loaded
-- ContextActionbar addon as its "Experience" child. We can't StateUnload that
-- addon (it also owns the action bars), so we hide the child widget — the same
-- Show() approach used for Plates. The engine re-shows it on internal events,
-- so enforceHideStockProgress() re-asserts the hidden state once per second.
local STOCK_PROGRESS_ADDON    = "ContextActionbar"
-- Both stock progress gauges are direct children of ContextActionbar:
-- "Experience" (character XP) and "SoulExperience" (spark XP). Verified via
-- /mui dumpstock.
local STOCK_PROGRESS_CHILDREN = { "Experience", "SoulExperience" }

function Stock.ApplyHideStockProgress()
	if not Config.profile then return end
	local form = common.GetAddonMainForm(STOCK_PROGRESS_ADDON)
	for _, name in ipairs( STOCK_PROGRESS_CHILDREN ) do
		suppress( name, form and form:GetChildUnchecked( name, false ), Config.profile.hideStockProgressBars )
	end
end

-- Some client layouts do not expose a separate reputation gauge.
function Stock.ReputationVisible( visible )
	local form = visible and common.GetAddonMainForm(STOCK_PROGRESS_ADDON)
	local gauge = form and (form:GetChildUnchecked("Reputation", false) or form:GetChildUnchecked("ReputationBar", false))
	if reputation and reputation:IsValid() then reputation:SetOnShowNotification(false) end
	reputation = gauge
	if gauge then gauge:SetOnShowNotification(true) end
	suppress( "Reputation", gauge, visible )
end

-- Cheap re-assert: only walks the widget tree while hiding is opted into.
function Stock.EnforceHideStockProgress()
	if not (Config.profile and Config.profile.hideStockProgressBars) then return end
	Stock.ApplyHideStockProgress()
end

function Stock.ApplyStockAddons()
	if not Config.profile then return end
	if not Config.profile.useStockMinimap then E.Minimap.MinimapStockShutdown() end
	local states = addonStates()
	for setting, addons in pairs( Stock.STOCK_GROUPS ) do
		for _, name in ipairs( addons ) do Stock.UseAddon( name, Config.profile[ setting ], states ) end
	end
	applyPlates( states )
	Stock.ApplyHideStockProgress()
end

function Stock.OnAddonLoadStateChanged( params )
	if not params or not params.name then return end
	if params.state == ADDON_STATE_LOADED then unloaded[ params.name ] = nil end
	if params.state == ADDON_STATE_LOADED and not E.stopped and (params.name == "Plates" or Stock.IsClassAddon( params.name )) then
		if params.name == "Plates" then Stock.EnforceStockPlates() end
		Stock.SyncClassPanels()
		return
	end
	local myName    = common.GetAddonName()    or ""
	local mySysName = common.GetAddonSysName() or ""
	if params.name ~= myName and params.name ~= mySysName then return end
	if params.state ~= ADDON_STATE_UNLOADING then return end
	E:Shutdown()
end

function Stock:Register()
	self:RegisterMessage( "MUI_CLASS_AVAILABILITY", Stock.SyncClassPanels )
	self:Listen( "EVENT_WIDGET_SHOW_CHANGED", function( _, params ) onStockShow( params ) end )
	self:EngineEvent( "EVENT_ADDON_LOAD_STATE_CHANGED", Stock.OnAddonLoadStateChanged )
end

function Stock:Shutdown()
	Stock.ReleaseClassPanels()
	releasePlates()
	Stock.ReputationVisible(false)
	for name in pairs( suppressed ) do suppress( name, nil, false ) end
	local states = addonStates()
	for name in pairs( unloaded ) do Stock.UseAddon( name, true, states ) end
end
