local function check(ui, modern)
	local s = common.GetPosConverterParams()
	local rects = {}
	for _, info in pairs(DnD.Widgets) do
		local w = info.wtMovable
		local r = w:GetRealRect()
		local name = w:GetName()
		assert(r.x1 >= 0 and r.y1 >= 0 and r.x2 <= s.realSizeX and r.y2 <= s.realSizeY
			and r.x2 > r.x1 and r.y2 > r.y1, name.." outside screen")
		rects[name] = r
	end
	for _, name in ipairs({"PlayerGroup","TargetGroup","ToTGroup","PetGroup","RaidGroup","PartyGroup",
		"PlayerBuffsFrame","TargetBuffsFrame","PlayerCastBar","TargetCastBar","PlayerAuraBars","TargetAuraBars",
		"ClassBar","SparkBar","ReputationBar","ExperienceBar","DataTextsPanel","Minimap","BardBuffsFrame"}) do
		assert(rects[name], name)
	end
	for _, name in ipairs({"PlayerGroup","TargetGroup","ClassBar"}) do
		assert((rects[name].y1 > s.realSizeY/2) == modern, name)
	end
	for name, a in pairs(rects) do
		for other, b in pairs(rects) do
			local alternate = (name == "PartyGroup" and other == "RaidGroup") or
				(name == "RaidGroup" and other == "PartyGroup")
			assert(alternate or name == other or a.x2 <= b.x1 or b.x2 <= a.x1 or a.y2 <= b.y1 or b.y2 <= a.y1,
				name.." overlaps "..other)
		end
	end
	assert(wtClassBar:IsVisible() and npClassResource()=="1000/1000")
	assert(wtDataTexts:IsVisible() == settings.showDataTexts)
	assert(wtSparkBar:IsVisible() == settings.showSparkBar)
	if wtSparkBar:IsVisible() then ui.click("SparkBar") end
end

return {
	[0] = function() assert(not wtMinimap:IsVisible()) end,
	[32] = function(ui)
		assert(not settings.installCompleted and not wtMinimap:IsVisible())
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		assert(settings.installCompleted)
		ui.click("SparkBar")
		assert(applyInstallLayout(false))
	end,
	[33] = function(ui)
		check(ui, false)
		assert(applyInstallLayout(true))
	end,
	[34] = function(ui)
		check(ui, true)
		settings.sparkBarOrient, settings.repBarOrient = "vertical", "vertical"
		settings.sparkBarLength, settings.sparkBarThickness = 300, 22
		rebindDataBars()
		local spark = wtSparkBar:GetRealRect()
		assert(spark.y2 <= common.GetPosConverterParams().realSizeY)
		assert(GetConfig("DnD:ModernUI.SparkBar").posX == spark.x1)
		ui.click("SparkBar")
		settings.showDataTexts = false
		applyInstallLayout(false)
	end,
	[35] = function(ui)
		check(ui, false)
		assert(wtSparkBar:GetRealRect().x == 22)
		settings.expBarOrient, settings.showDataTexts = "vertical", true
		muiTestCommand("rep")
		applyInstallLayout(true)
	end,
	[36] = function(ui)
		check(ui, true)
		assert(wtRepBar:IsVisible() and wtExpBar:IsVisible())
		muiTestStop()
		settings.showSparkBar = false
		applyInstallLayout(false)
	end,
	[37] = function(ui)
		check(ui, false)
		settings.showSparkBar = true
		settings.expBarOrient, settings.repBarOrient, settings.sparkBarOrient = "horizontal", "horizontal", "horizontal"
		applyInstallLayout(true)
		saveSettings(true)
	end,
	[38] = function(ui) check(ui, true) end
}
