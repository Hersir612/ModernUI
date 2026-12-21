local function child(kind)
	return assert(wtClassBar:GetChildChecked("ClassBarBar"..kind.."_DruidMana", true))
end

local function check(value, limit)
	assert(wtClassBar:IsVisible() and child("Bg"):IsVisible())
	local text = userMods.FromWString(child("Text"):GetWString())
	assert(text == value.." / "..limit, text)
	assert(npClassResource() == value.."/"..limit)
	local fill = child("Fill")
	assert(fill:IsVisible() == (value > 0))
	if value > 0 then
		local w = child("Bg"):GetPlacementPlain().sizeX
		assert(fill:GetPlacementPlain().sizeX == math.floor(w * value / limit))
	end
end

return {
	[32] = function(ui)
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		settings.smoothbars = true
		check(1000, 1000)
		ui.mark()
	end,
	[38] = function(ui)
		ui.limit("created", 0)
		ui.limit("destroyed", 0)
		ui.limit("writes", 0)
		ui.limit("object.GetManaType", 1)
		ui.limit("object.GetManaInfo", 1)
		local width = child("Fill"):GetPlacementPlain().sizeX
		assert(width > child("Bg"):GetPlacementPlain().sizeX / 2, "smooth transition")
	end,
	[45] = function() check(500, 1000) end,
	[47] = function() check(0, 1000) end,
	[56] = function(ui)
		check(1000, 1000)
		ui.mark()
	end,
	[62] = function(ui)
		ui.limit("object.GetManaInfo", 0)
		ui.limit("object.GetManaType", 0)
		settings.smoothbars = false
	end,
	[69] = function(ui)
		assert(roleUnit.target == avatar.GetId())
		ui.mark()
	end,
	[72] = function(ui)
		-- One read per role when the avatar is also the target.
		ui.limit("object.GetManaInfo", 2)
		ui.limit("object.GetManaType", 1)
		assert(roleUnit.target == avatar.GetId() and wtTargetMPBar:IsVisible())
		check(500, 1000)
		ui.mark()
		-- 0.47 changes the pool value but has no maxMana scenario verb.
		local original = object.GetManaInfo
		object.GetManaInfo = function() return {value=500, limit=2000} end
		refreshClassBar()
		check(500, 2000)
		object.GetManaInfo = original
		refreshClassBar()
		ui.limit("created", 0)
		ui.limit("destroyed", 0)
		ui.limit("writes", 0)
	end,
	[73] = function()
		local fill = child("Fill")
		settings.colors.mpMana.r = 0.73
		refreshClassBar()
		assert(math.abs(fill:GetBackgroundColor().r - 0.73) < 0.01)
		settings.classBarPipWidth = 100
		settings.classBarPipHeight = 24
		settings.classBarFontSize = 14
		refreshClassBar()
		assert(child("Bg"):GetPlacementPlain().sizeX == 304 and child("Bg"):GetPlacementPlain().sizeY == 24)
		OnReactionMuiClassBarPipHover({active=true, sender=child("Bg"):GetName()})
		assert(wtClassBarTooltip:IsVisible())
		hideClassBarTooltip()
		muiTestCommand("class")
		assert(muiTest.class and npClassResource():match("/100$"))
	end,
	[79] = function()
		muiTestStop()
		check(500, 1000)
	end
}
