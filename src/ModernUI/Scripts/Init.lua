-- SPDX-License-Identifier: GPL-3.0-or-later

-- Last script in AddonDesc. The form exists before the avatar does.
function Init()
	if not mainForm or E.bound then return end
	settings = loadSettings()
	saveSettings( true )
	if not E:Bind() then return end
	E:Register()
	wtTargetGroup:Show( false )
	applyStockAddons()
	if settings and settings.loginMessage then
		local msg = L.MSG_LOGIN or "ModernUI {version} loaded"
		msg = msg:gsub( "{version}", ADDON_VERSION or "dev" )
		chatSay( "notice", msg )
	end
	common.LogInfo( "ModernUI", "[init] ready " .. tostring( ADDON_VERSION or "dev" ) )
end

Init()
