return {
	[33] = function(ui)
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		local class = unit.GetClass(avatar.GetId()).className
		assert(not wtClassBar:GetChildUnchecked("ClassBarBarBg_DruidMana", true))
		if class == "WARRIOR" then assert(not wtClassBar:IsVisible())
		else assert(wtClassBar:IsVisible() and npClassResource(), class) end
		muiTestCommand("class")
		assert(muiTest.class and wtClassBar:IsVisible() and npClassResource())
		ui.mark()
	end,
	[39] = function(ui)
		ui.limit("object.GetManaInfo",0)
		muiTestStop()
	end
}
