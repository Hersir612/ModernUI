local wolf, handle
return {
	[32] = function(ui)
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		settings.npClassResources, settings.npDebuffsOnlyMine = true, false
		settings.npAuraEvents = true
		-- Materialize the editor’s stock 3D control for the addon’s unchecked lookup.
		assert(common.GetAddonMainForm("Main"):GetChildChecked("MainScreenControl3D", false))
		local resource = NPRules.resource
		NPRules.resource = function(rec)
			resource(rec)
			if rec.id == npResourceTarget() then handle = rec.h end
		end
		applyNameplatesSettings()
	end,
	[40] = function()
		wolf = assert(avatar.GetTarget())
		assert(wolf == npResourceTarget())
		assert(handle and handle.extras.ClassResource.text == "1000/1000", "target label")
	end,
	[45] = function()
		assert(handle.extras.ClassResource.text == "750/1000", "mana change")
	end,
	[68] = function()
		assert(mobCasts[wolf] and targetCast.active)
		assert(handle.debuffs[1].w:IsVisible(), "aura icon")
	end,
	[74] = function()
		assert(npResourceTarget() and npResourceTarget() ~= wolf and not targetCast.active)
		assert(handle.extras.ClassResource.text == "750/1000")
	end,
	[77] = function()
		assert(object.GetManaInfo(avatar.GetTarget()).value == 60)
		assert(npClassResource() == "750/1000")
	end,
	[81] = function()
		assert(not object.IsExist(wolf))
		OnMobActionStart({id=wolf, duration=1000, progress=0})
		assert(not mobCasts[wolf] and not targetCast.active)
	end
}
