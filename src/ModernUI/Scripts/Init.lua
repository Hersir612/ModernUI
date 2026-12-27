-- SPDX-License-Identifier: GPL-3.0-or-later

-- Last script in AddonDesc. The form exists before the avatar does.
function E:Init()
	if not mainForm or E.bound then return end
	local start = E.Diagnostics.StartupTime()
	E.Config.profile = E.Config.LoadSettings()
	E.Config.SaveSettings( true )
	local settings = E.Diagnostics.StartupTime()
	if not E:Bind() then return end
	E:Register()
	E.Target.wtTargetGroup:Show( false )
	E.Stock.ApplyStockAddons()
	E.Diagnostics.StartupReport( "settings+bind", start, settings, E.Diagnostics.StartupTime() )
	if E.Config.profile and E.Config.profile.loginMessage then
		local msg = L.MSG_LOGIN or "ModernUI {version} loaded"
		msg = msg:gsub( "{version}", E:BuildLabel() )
		E.Formatting.ChatSay( "notice", msg )
	end
	common.LogInfo( "ModernUI", "[init] ready " .. tostring( E:BuildLabel() ) )
end

E:Init()
