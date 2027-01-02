-- SPDX-License-Identifier: GPL-3.0-or-later

local Config = E.Config
local DataBars = E.DataBars

function DataBars:Bind()
	DataBars.wtExpBar = mainForm:GetChildChecked( "ExperienceBar", false )
	if DataBars.wtExpBar and DataBars.BindDataBar then DataBars.BindDataBar( DataBars.wtExpBar, "exp" ) end
	DataBars.wtRepBar = mainForm:GetChildChecked( "ReputationBar", false )
	if DataBars.wtRepBar and DataBars.BindDataBar then DataBars.BindDataBar( DataBars.wtRepBar, "rep" ) end
	DataBars.wtSparkBar = mainForm:GetChildChecked( "SparkBar", false )
	if DataBars.wtSparkBar and DataBars.BindDataBar then DataBars.BindDataBar( DataBars.wtSparkBar, "spark" ) end
	DataBars.wtDataTexts = mainForm:GetChildChecked( "DataTextsPanel", false )
	if DataBars.wtDataTexts then
		DataBars.wtDataTextsText = DataBars.wtDataTexts:GetChildChecked( "BarText", false )
		DataBars.wtDataTexts:SetBackgroundColor((Config.profile and Config.profile.colors and Config.profile.colors.dataBarBg) or { r = 0.1, g = 0.1, b = 0.1, a = 0.8 })
	end
end

function DataBars:Register()
	self:Listen( "EVENT_AVATAR_EXPERIENCE_CHANGED", function( owner, params ) owner.OnAvatarExperienceChanged( params ) end )
	self:Listen( "EVENT_UNIT_LEVEL_CHANGED", function( owner, params )
		if params and params.unitId and params.unitId == E.UnitEvents.roleUnit.player then owner.RefreshExpBar() end
	end )
	self:Listen( "EVENT_REPUTATION_VALUE_CHANGED", function( owner, params ) owner.OnReputationChanged( params ) end )
	self:Listen( "EVENT_REPUTATION_LEVEL_CHANGED", function( owner, params ) owner.OnReputationChanged( params ) end )
	self:Listen( "EVENT_NEW_REPUTATION_APPEARED", function( owner, params ) owner.OnReputationChanged( params ) end )
	self:Listen( "EVENT_SOUL_PROGRESS_EXPERIENCE_CHANGED", function( owner, params ) owner.OnSoulProgressChanged( params ) end )
	self:Reaction( "mui_exp_hover", DataBars.OnReactionMuiExpHover )
	self:Reaction( "mui_rep_hover", DataBars.OnReactionMuiRepHover )
	self:Reaction( "mui_spark_hover", DataBars.OnReactionMuiSparkHover )
	self:Reaction( "mui_spark_lmb", DataBars.OnReactionMuiSparkLmb )
end

function DataBars:Setup()
	if DataBars.InitDataBars then DataBars.InitDataBars() end
	if E.Stock.EnforceHideStockProgress then E.Stock.EnforceHideStockProgress() end
end

function DataBars:ApplySettings( flags )
	if flags.barLayout then DataBars.RebindDataBars(); return end
	DataBars.InitDataBars()
end

function DataBars:Schedule( scheduler )
	scheduler:Periodic( { period = "tickMs", fallback = 500, due = 0, run = function( nowMs )
		local b = E.Diagnostics.muiPerfB
		if b then b.tk = b.tk + 1 end
		-- exp/rep/spark are NOT polled here: all three are event-driven
		-- (EVENT_AVATAR_EXPERIENCE_CHANGED / EVENT_REPUTATION_*_CHANGED /
		-- EVENT_SOUL_PROGRESS_EXPERIENCE_CHANGED); their 0.5Hz safety sweep lives
		-- in OnSecondTimer.
		if DataBars.RefreshDataTexts then DataBars.RefreshDataTexts( nowMs ) end
		-- the player's square; the target slice painted the target's
		if E.Pvp.RefreshPvpFlagFor then E.Pvp.RefreshPvpFlagFor( "player" ) end
		if E.Pvp.PvpFlagTooltipTick then E.Pvp.PvpFlagTooltipTick() end
		E.Target.RefreshPet()
		E.Target.RefreshToT( nowMs )
		if E.Auras.tooltipActiveRec and E.Auras.tooltipActiveRec.state.buffId then
			local rem = 0
			if E.Auras.tooltipActiveRec.state.expiresAt and E.Auras.tooltipActiveRec.state.expiresAt > 0 then
				rem = E.Auras.tooltipActiveRec.state.expiresAt - nowMs
				if rem < 0 then rem = 0 end
			end
			E.Auras.SetTooltipTime( rem )
		end
	end } )
end
