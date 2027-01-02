-- SPDX-License-Identifier: GPL-3.0-or-later

local Stock, Config = E.Stock, E.Config

-- Only passive indicators. Never hide a container with spell, stance or pet buttons.
-- Shared parts belong to the whole replacement. An empty pool removes the
-- ModernUI row but must not bring back the stock shield or barrier frames.
local paths = {
	WARRIOR = { "ClassAddonWarrior", WarriorCombatAdvantage = "MainPanel/Advantage", shared = "MainPanel/DamagePool" },
	MAGE = { "ClassAddonMage", MageFireInstability = "MainPanel/Fire", MageIceInstability = "MainPanel/Ice",
		MageEnergyInstability = "MainPanel/Lightning" },
	ENGINEER = { "ClassAddonEngineer", EngineerOverheating = {
		"MainPanel/Arrow", "MainPanel/OverheatingCounter", "MainPanel/IndicatorFlame", "MainPanel/IndicatorIce" } },
	PALADIN = { "ClassAddonPaladin", LightCanon = "PaladinPanel/LightCanons",
		PurityCanon = "PaladinPanel/PurityCanons", shared = { "PaladinPanel/Back", "PaladinPanel/Barriers" } },
	PSIONIC = { "ClassAddonPsionic", PsionicContacts = "MainPanel/PsiPanel/Contact" },
	STALKER = { "StalkerCartridgeBelt2", StalkerWounds = "MainPanel/BattleWounds" },
}

-- The client toggles these leaf widgets independently while we replace them.
-- Mask their appearance and input without overwriting the client's Show flag.
local dynamic = {
	["MainPanel/IndicatorFlame"] = true,
	["MainPanel/IndicatorIce"] = true,
	["MainPanel/PsiPanel/Contact"] = true,
}

local managed = {}

local function release( key, record )
	managed[ key ] = nil
	local w = record.widget
	if w:IsValid() then
		w:SetOnShowNotification( false )
		if record.hidden and not w:IsVisible() then w:Show( true ) end
		if record.fade and w:GetFade() == 0 then w:SetFade( record.fade ) end
		if record.input and w:GetTransparentInput() then w:SetTransparentInput( false ) end
	end
end

function Stock.ReleaseClassPanels()
	for key, record in pairs( managed ) do release( key, record ) end
end

local function hide( record )
	local w = record.widget
	if not Stock.CanHide( w ) then return end
	if record.dynamic then
		record.fade = w:GetFade()
		if not w:GetTransparentInput() then
			record.input = true
			w:SetTransparentInput( true )
		end
		w:SetFade( 0 )
	else
		record.hidden = true
		w:Show( false )
	end
end

function Stock.OnClassWidgetShow( addon, widget )
	for _, record in pairs( managed ) do
		local w = record.widget
		if record.addon == addon and w:IsValid() and (w == widget or w:IsEqual( widget )) then
			hide( record )
			return true
		end
	end
end

local function claim( addon, form, path )
	local w = Stock:Child( form, path )
	if not w or not w:IsValid() then return end
	local key = addon .. "/" .. path
	local old = managed[ key ]
	if old and not (old.widget:IsValid() and (old.widget == w or old.widget:IsEqual( w ))) then
		release( key, old )
		old = nil
	end
	if not old then
		old = { widget = w, addon = addon, dynamic = dynamic[ path ] and not next( w:GetNamedChildren() ) }
		managed[ key ] = old
		w:SetOnShowNotification( true )
	end
	old.keep = true
	hide( old )
end

function Stock.SyncClassPanels()
	local class, resources = E.ClassBar.liveClass, E.ClassBar.resources
	local panel = Config.ClassPanel( class )
	if not class or not resources or (panel and panel.stock) or E.stopped then
		Stock.ReleaseClassPanels()
		return
	end
	local embedded = Config.playerResources[ class ]
	if embedded and Config.profile.useStockPlayer then
		local names = Config.classResources[ class ]
		-- Faith and zeal share a single gauge. A partial replacement would lose information.
		if resources[ names[ 1 ] ] and (class ~= "PRIEST" or resources.PriestZeal) then
			claim( "Plates", common.GetAddonMainForm( "Plates" ), "Avatar/" .. embedded )
		end
	end
	local spec = paths[ class ]
	if spec then
		local form
		for name, path in pairs( spec ) do
			if resources[ name ] or (name == "shared" and next( resources )) then
				if form == nil then form = common.GetAddonMainForm( spec[ 1 ] ) or false end
				if type( path ) == "string" then claim( spec[ 1 ], form, path )
				else
					for _, part in ipairs( path ) do claim( spec[ 1 ], form, part ) end
				end
			end
		end
	end
	for key, record in pairs( managed ) do
		if not record.keep then release( key, record ) else record.keep = false end
	end
end

function Stock.IsClassAddon( name )
	local spec = paths[ E.ClassBar.liveClass ]
	return spec and spec[ 1 ] == name
end
