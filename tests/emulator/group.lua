local function check()
	local count = raid.IsExist() and 24 or 2
	local slots = raid.IsExist() and wtRaidSlot or wtPartySlot
	local members = raid.IsExist() and raidMembers or partyMembers
	local seen = {}
	for n=1,count do
		local m = assert(members[n], "member "..n)
		assert(slots[n]:IsVisible() and not seen[m.uniqueId], "slot "..n)
		seen[m.uniqueId] = true
	end
	assert(not members[count+1])
end
return {
	[33] = function(ui)
		ui.click("AceGUIFrame_ElvUI/CloseBtn")
		applyInstallLayout(true)
		check()
		settings.useStockParty, settings.useStockRaid = true, true
		applyStockAddons()
		refreshParty()
		refreshRaid()
	end,
	[34] = function()
		assert(not wtPartyGroup:IsVisible() and not wtRaidGroup:IsVisible())
		settings.useStockParty, settings.useStockRaid = false, false
		applyStockAddons()
		refreshParty()
		refreshRaid()
	end,
	[35] = function()
		assert(wtRaidGroup:IsVisible() == raid.IsExist())
		assert(wtPartyGroup:IsVisible() ~= raid.IsExist())
		check()
	end
}
