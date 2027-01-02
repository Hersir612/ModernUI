-- SPDX-License-Identifier: GPL-3.0-or-later

function E:Bind()
	if self.bound then return true end
	for _, name in ipairs( E.moduleOrder ) do
		local m = self[ name ]
		if m.Bind then
			local start = E.Diagnostics.StartupTime()
			if m:Bind() == false then return false end
			local finish = E.Diagnostics.StartupTime()
			if finish - start >= 5 then E.Diagnostics.StartupReport( "bind-" .. name, start, finish, finish ) end
		end
	end
	self.bound = true
	return true
end

function E:Register()
	if self.registered then return end
	self.registered = true
	for _, name in ipairs( E.moduleOrder ) do
		local m = self[ name ]
		if m.Register then m:Register() end
	end
	self:RegisterEvent( "EVENT_AVATAR_CREATED", function() E:AvatarSetup() end )
end

function E:AvatarSetup()
	if self.stopped then return end
	local start = E.Diagnostics.StartupTime()
	self.ClassBar._classCache = nil
	if self.ClassBar.AvatarClassName then self.ClassBar.AvatarClassName() end
	local id = E.Config.BindCharacter()
	if not id then self.entered = false; return end
	self.entered = true
	if E.TestMode.active then E.TestMode.MuiTestStop( true ) end
	self.AuraBars:Setup()
	self.Player:Setup( id )
	self.Target:Setup()
	self.Group:Setup()
	local frames = E.Diagnostics.StartupTime()
	self.Minimap:Setup()
	self.ClassBar:Setup()
	self.waitingForClass = not self.ClassBar._classCache and self.ClassBar.AvatarClassName ~= nil
	E.Stock.ApplyStockPlates()
	if E.ClassBar.InitBardBuffs then E.ClassBar.InitBardBuffs() end
	self.DataBars:Setup()
	self.Interface:Setup()
	self.Fixators:Setup()
	self.Bags:Setup()
	self.Config:Setup()
	E.Diagnostics.StartupReport( "frames+modules", start, frames, E.Diagnostics.StartupTime() )
end

-- A mid-session enable can happen without AVATAR_CREATED. The second
-- timer handles this case for a bound form, once the avatar exists.
function E:OnEnable()
	if not self.bound then
		self:AvatarSetup()
		self:RegisterEvent( "EVENT_AVATAR_CREATED", function() E:AvatarSetup() end )
	end
end

function E:Shutdown()
	if self.stopped then return end
	self.stopped = true
	self:UnregisterAllEvents()
	self:CancelAllTimers()
	for i = #E.moduleOrder, 1, -1 do
		local m = self[ E.moduleOrder[ i ] ]
		m:Release()
		if m.Shutdown then m:Shutdown() end
	end
end
