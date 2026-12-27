-- SPDX-License-Identifier: GPL-3.0-or-later

local Bags = E.Bags

function Bags:Setup()
	if Bags.ApplyBagsSettings then Bags.ApplyBagsSettings() end
end

function Bags:Shutdown()
	Bags.BagsShutdown()
	E.Diagnostics.BagsProbeShutdown()
end

function Bags:ApplySettings() Bags.ApplyBagsSettings() end
