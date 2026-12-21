return {
	[33] = function(ui)
		assert(settings.installCompleted and settings.sparkBarLength == 300)
		local s = common.GetPosConverterParams()
		local second = settings.classicPositions ~= nil
		assert((wtPlayerGroup:GetRealRect().y1 < s.realSizeY/2) == second)
		assert(wtClassBar:IsVisible() and not wtMinimap:IsVisible())
		for _, info in pairs(DnD.Widgets) do
			local r = info.wtMovable:GetRealRect()
			local saved = assert(GetConfig(info.CfgName), info.CfgName)
			assert(saved.posX == r.x1 and saved.posY == r.y1, info.CfgName)
		end
		ui.click("SparkBar")
		if second then
			assert(settings.classicPositions.ClassBar.posY == wtClassBar:GetRealRect().y1)
			assert(settings.modernPositions.ClassBar.posY > s.realSizeY/2)
			return
		end
		captureModernLayout()
		local pos = settings.modernPositions.ClassBar
		applyInstallLayout(false)
		captureClassicLayout()
		applyInstallLayout(true)
		assert(wtClassBar:GetRealRect().y1 == pos.posY)
		assert(settings.modernPositions.ClassBar == pos)
		applyInstallLayout(false)
		assert(wtClassBar:GetRealRect().y1 == settings.classicPositions.ClassBar.posY)
	end
}
