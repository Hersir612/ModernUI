return {
	[32] = function(ui)
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		local p, t = wtPlayerGroup:GetRealRect(), wtTargetGroup:GetRealRect()
		assert(p.x1 == -8 and p.y1 == 41 and t.x1 == 530 and t.y1 == 170)
		local bar = wtClassBar:GetRealRect()
		assert(wtClassBar:IsVisible() and bar.y1 >= 0 and bar.y2 <= 720)
		assert(wtTargetCastBar:GetRealRect().y1 == t.y2 + 6)
		assert(wtSparkBar:GetRealRect().y2 <= wtDataTexts:GetRealRect().y1)
		ui.click("SparkBar")
		applyInstallLayout(true)
		assert(GetConfig("MoverAnchors").TargetCastBar.parent == "TargetName")
	end
}
