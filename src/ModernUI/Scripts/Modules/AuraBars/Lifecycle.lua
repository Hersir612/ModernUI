-- SPDX-License-Identifier: GPL-3.0-or-later

local AuraBars = E.AuraBars

function AuraBars:Bind()
	local AURA_HOLDER_BG = { r = 0, g = 0, b = 0, a = 0 }
	AuraBars.wtPlayerAuraBars = mainForm:GetChildChecked( "PlayerAuraBars", false )
	if AuraBars.wtPlayerAuraBars and AuraBars.BindAuraBars then
		AuraBars.BindAuraBars( AuraBars.wtPlayerAuraBars, "PlayerAuraBar", AuraBars.wtPlayerAuraBarList, "Player" )
		AuraBars.wtPlayerAuraBars:SetBackgroundColor(AURA_HOLDER_BG)
		AuraBars.wtPlayerAuraBars:Show(false)
	end
	AuraBars.wtTargetAuraBars = mainForm:GetChildChecked( "TargetAuraBars", false )
	if AuraBars.wtTargetAuraBars and AuraBars.BindAuraBars then
		AuraBars.BindAuraBars( AuraBars.wtTargetAuraBars, "TargetAuraBar", AuraBars.wtTargetAuraBarList, "Target" )
		AuraBars.wtTargetAuraBars:SetBackgroundColor(AURA_HOLDER_BG)
		AuraBars.wtTargetAuraBars:Show(false)
	end
end

function AuraBars:Setup()
	if AuraBars.ResetAuraBars then AuraBars.ResetAuraBars() end
end

function AuraBars:ApplySettings( flags )
	if flags.auraLayout then AuraBars.ResizeAuraBars() end
	AuraBars.AuraBarsSettingsChanged()
	local now = common.GetAbsTimeMs()
	AuraBars.RefreshPlayerAuraBars( now )
	AuraBars.RefreshTargetAuraBars( now )
end

function AuraBars:Schedule( scheduler )
	scheduler:EveryFrame( function( now )
		if self.AurasOnFrameTick then self.AurasOnFrameTick( now ) end
	end )
end
