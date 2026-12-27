-- Profiles and rules: tools/allods-lua (allods-lua-guidelines, see VENDOR.txt).
--   globals   names this repository declares where discovery cannot see them
--   external  names another addon or library defines before this code runs
local config = require("tools.allods-lua.luacheck.allods").config({
	globals = {},
	external = {},
	-- The harness clears the target's world entry from inside a test.
	test_globals = { "WORLDTARGET" },
})

-- Only this fixture runs inside the pinned 3.22.1 addon.
config.files["tests/emulator/cases/export_322.lua"] = {
	globals = { "settings" },
	read_globals = { "muiProfileExportString" },
}
return config
