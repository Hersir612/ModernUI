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

-- True when every PLATES_CHILDREN toggle is set to "use our widget" (= hide stock).
function Stock.AllPlatesChildrenHidden()
	if not Config.profile then return false end
	for setting, _ in pairs( Stock.PLATES_CHILDREN ) do
		if Config.profile[ setting ] then return false end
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
local function onStockShow( params )
	local w = params and params.widget
	if not params or (params.addonName ~= "Plates" and params.addonName ~= "ContextActionbar") then return end
	if not w or not w:IsValid() or not w:IsVisible() then return end
	if params.addonName == "ContextActionbar" and reputation and reputation:IsValid() and reputation:IsEqual(w) then
		suppressed.Reputation = w
		w:Show(false)
		return
	end
	if params.addonName ~= "Plates" then return end
	for key, child in pairs( watched ) do
		---@cast child +ResourceId
		if not Config.profile[ key ] and child:IsValid() and (child == w or child:IsEqual( w )) then
			w:Show( false )
			return
		end
	end
end

local function syncPlates( plates, applying )
	if not plates then releasePlates(); return end
	for setting, names in pairs( Stock.PLATES_CHILDREN ) do
		local stock = Config.profile[ setting ] and true or false
		for _, path in ipairs( names ) do
			local w = Stock:Child( plates, path )
			local guarded = setting == "useStockPlayer" or setting == "useStockTarget" or setting == "useStockToT" or setting == "useStockParty"
			if guarded then watchPlate( setting, not stock and w or nil ) end
			-- Once handed back, let Plates decide whether a target or party exists.
			if w and (applying or not stock or not guarded) then w:Show( stock ) end
		end
	end
end

-- Foreign (stock) widget trees are read with GetChildUnchecked, never
-- GetChildChecked: the checked variant logs an engine error + stack and bumps
-- the addon's ErrorStatistics counter for every miss — and this runs from a 1Hz
-- enforce loop, so a single wrong name is a permanent error stream in mods.txt
-- (that is exactly what the "Pet" name did). Our OWN mainForm keeps
-- GetChildChecked (fail-fast).
function Stock.ApplyStockPlates()
	if not Config.profile then return end
	-- If all sub-frames are hidden, unload the whole Plates addon (also kills
	-- nameplates over enemies — that is the user-requested behavior).
	local plates = common.GetAddonMainForm( "Plates" )
	if Stock.AllPlatesChildrenHidden() then
		-- Turning off Mount often removes the last stock panel. Hide the
		-- children before the managed unload resets their visibility.
		syncPlates( plates, true )
		common.StateUnloadManagedAddon("Plates")
		releasePlates()
		return
	end
	if not plates then
		common.StateLoadManagedAddon("Plates")
		plates = common.GetAddonMainForm( "Plates" )
	end
	syncPlates( plates, true )
end

-- Also catch a replaced form after a managed addon reload.
function Stock.EnforceStockPlates()
	if not Config.profile then return end
	syncPlates( common.GetAddonMainForm( "Plates" ), false )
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

-- Never force a hidden stock gauge visible when a profile is selected.
-- Return only the widgets that were visible when ModernUI took them over.
local function suppress( name, widget, hide )
	if hide and widget then
		if widget:IsVisible() then
			suppressed[name] = widget
			widget:Show(false)
		end
	else
		local old = suppressed[name]
		suppressed[name] = nil
		if old and old:IsValid() then old:Show(true) end
	end
end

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
	for setting, addons in pairs( Stock.STOCK_GROUPS ) do
		local useStock = Config.profile[ setting ] and true or false
		for _, name in ipairs( addons ) do
			if useStock then
				common.StateLoadManagedAddon(name)
			else
				common.StateUnloadManagedAddon(name)
			end
		end
	end
	Stock.ApplyStockPlates()
	Stock.ApplyHideStockProgress()
end

function Stock.OnAddonLoadStateChanged( params )
	if not params or not params.name then return end
	if params.name == "Plates" and params.state == ADDON_STATE_LOADED and not E.stopped then
		Stock.EnforceStockPlates()
		return
	end
	local myName    = common.GetAddonName()    or ""
	local mySysName = common.GetAddonSysName() or ""
	if params.name ~= myName and params.name ~= mySysName then return end
	if params.state ~= ADDON_STATE_UNLOADING then return end
	E:Shutdown()
end

function Stock:Register()
	self:Listen( "EVENT_WIDGET_SHOW_CHANGED", function( _, params ) onStockShow( params ) end )
	self:EngineEvent( "EVENT_ADDON_LOAD_STATE_CHANGED", Stock.OnAddonLoadStateChanged )
end

function Stock:Shutdown()
	releasePlates()
	Stock.ReputationVisible(false)
	for name in pairs( suppressed ) do suppress( name, nil, false ) end
	for _, addons in pairs( Stock.STOCK_GROUPS ) do
		for _, name in ipairs( addons ) do
			common.StateLoadManagedAddon(name)
		end
	end
	-- Restore Plates: re-load the addon (in case we unloaded it because
	-- everything was hidden) and re-show every child we may have hidden.
	common.StateLoadManagedAddon("Plates")
	local plates = common.GetAddonMainForm("Plates")
	if plates then
		for _, names in pairs( Stock.PLATES_CHILDREN ) do
			for _, path in ipairs( names ) do
				local w = Stock:Child( plates, path )
				if w then w:Show(true) end
			end
		end
	end
end
