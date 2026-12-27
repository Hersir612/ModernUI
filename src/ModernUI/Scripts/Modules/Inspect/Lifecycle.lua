-- SPDX-License-Identifier: GPL-3.0-or-later

local Inspect = E.Inspect

function Inspect:Bind()
	Inspect.wtInspectForm = mainForm:GetChildChecked( "InspectForm", false )
	if Inspect.wtInspectForm then
		Inspect.BindInspectStats()
	end
end

function Inspect:Register()
	self:Listen( "EVENT_INSPECT_STARTED", function( owner, params ) owner.OnInspectStarted( params ) end )
	self:Listen( "EVENT_INSPECT_FINISHED", function( owner, params ) owner.OnInspectFinished( params ) end )
	self:EngineEvent( "LIBGS_GEARSCORE_AVAILABLE", Inspect.OnGearScoreAvailable )
	if GS and GS.Init then
		GS.OnInspectData = Inspect.InspectOnLibGSData
		GS.Init(true, true)
	end
end

function Inspect:Shutdown()
	if Inspect.inspectState.active then Inspect.HideInspect() end
	if GS then
		GS.OnInspectData = nil
		if GS.EnableTargetInspection then GS.EnableTargetInspection( false ) end
	end
end
