-- Profiles and rules: tools/allods-lua (allods-lua-guidelines, see VENDOR.txt).
--   globals   names this repository declares where discovery cannot see them
--   external  names another addon or library defines before this code runs
return require("tools.allods-lua.luacheck.allods").config({
	-- Top-level `X = <function>` aliases: reaction handlers that share one
	-- implementation (UnitMenu.lua) and a raid event that reuses another
	-- handler (Raid.lua). Legal in the client, invisible to discovery (G.1).
	globals = {
		"OnRaidMemberPositionUpdated",
		"OnReactionMuiPartyMenuLQualJunk",
		"OnReactionMuiPartyMenuLQualGoods",
		"OnReactionMuiPartyMenuLQualCommon",
		"OnReactionMuiPartyMenuLQualUncommon",
		"OnReactionMuiPartyMenuLQualRare",
		"OnReactionMuiPartyMenuLQualEpic",
		"OnReactionMuiPartyMenuLQualLegendary",
		"OnReactionMuiPartyMenuLQualRelic",
	},
	external = {},
	-- The harness clears the target's world entry from inside a test.
	test_globals = { "WORLDTARGET" },
})
