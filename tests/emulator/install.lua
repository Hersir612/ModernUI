return {
	[32] = function()
		assert(not settings.installCompleted and profileActive()=="Default")
		nextInstallPage()
	end,
	[33] = function()
		assert(profileActivate("Raid") and profileActive()=="Raid")
		settings.classBarPipHeight = 33
		saveSettings(true)
		nextInstallPage()
	end,
	[34] = function()
		assert(profileActivate("Default") and settings.classBarPipHeight ~= 33)
		nextInstallPage()
	end,
	[35] = function()
		assert(profileActivate("Raid") and settings.classBarPipHeight == 33)
		nextInstallPage()
	end,
	[36] = function() nextInstallPage() end,
	[37] = function(ui)
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		assert(settings.installCompleted)
	end
}
