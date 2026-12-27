local ok, _chat = ...

------------------------------------------------------- guards: texts and docs
-- What the addon and its docs tell the player has to match the code: a text
-- that names a command, a tag or a file which does not exist fails here.
do
	local function slurp(path)
		local f = io.open(path, "rb")
		if not f then return nil end
		local t = f:read("*a"); f:close(); return t
	end
	local LOC = "src/ModernUI/Scripts/Locales/"
	local rus, eng = slurp(LOC .. "rus.lua"), slurp(LOC .. "eng.lua")
	ok(rus and eng and #rus > 10000 and #eng > 10000, "guard: both locale files were read")
	rus, eng = rus or "", eng or ""

	-- Allods has no /reload or /reloadui: add-ons reload from the Add-ons menu
	ok(not rus:find("/reload", 1, true) and not eng:find("/reload", 1, true),
		"guard: no locale string sends the player to /reload")

	-- the Tags page lists exactly the tags the oUF-Allods tags element knows
	local methods = LibStub("oUF-Allods").Tags.Methods
	local page = E.Config.BuildOptionsFromContent().args.tags.args.tab_tags.args
	local NOT_TAGS = { intro = true, syntax = true, note = true }
	local missing, unknown, unlocalised, rows = {}, {}, {}, 0
	for name in pairs(methods) do
		if not page["tag_t_" .. name] then missing[#missing + 1] = name end
	end
	for k in pairs(page) do
		local name = k:match("^tag_t_(%w+)$")
		if name then
			rows = rows + 1
			if not NOT_TAGS[name] and not methods[name] then unknown[#unknown + 1] = name end
			local key = "CFG_TAG_T_" .. name:upper()
			local pat = "%f[%w_]" .. key .. "%s*="
			if not rus:find(pat) or not eng:find(pat) then unlocalised[#unlocalised + 1] = key end
		end
	end
	ok(#missing == 0 and #unknown == 0 and rows > 3,
		"guard: the Tags page lists every oUF tag and nothing else (missing " .. table.concat(missing, ",")
			.. "; unknown " .. table.concat(unknown, ",") .. ")")
	ok(#unlocalised == 0, "guard: every Tags page row is in rus and eng (" .. table.concat(unlocalised, ",") .. ")")

	-- /mui help lists exactly the subcommands handleMuiCommand dispatches
	local cf = slurp("src/ModernUI/Scripts/Diagnostics/Commands.lua") or ""
	local branches, nBranches = E.Diagnostics.commands, 0
	for _ in pairs( branches ) do nBranches = nBranches + 1 end
	local n0 = #_chat
	FIRE("EVENT_UNKNOWN_SLASH_COMMAND", { text = userMods.ToWString("/mui help") })
	local listed, marker = {}, false
	for i = n0 + 1, #_chat do
		local m = _chat[i].msg
		if m:find("?MUI_HELP", 1, true) then marker = true end
		local rest = m:match("^%[MUI%] /mui (.*)$")
		if rest then
			local toks = {}
			for t in rest:gmatch("%S+") do toks[#toks + 1] = t end
			listed[toks[1]] = true
			local j = 2
			while toks[j] == "|" and toks[j + 1] do listed[toks[j + 1]] = true; j = j + 2 end
		end
	end
	local notListed, notBranch = {}, {}
	for name in pairs(branches) do if not listed[name] then notListed[#notListed + 1] = name end end
	for name in pairs(listed) do if not branches[name] then notBranch[#notBranch + 1] = name end end
	table.sort(notListed); table.sort(notBranch)
	ok(nBranches > 20 and #notListed == 0 and #notBranch == 0,
		"guard: /mui help lists every /mui branch and nothing else (" .. nBranches .. " branches; unlisted "
			.. table.concat(notListed, ",") .. "; no branch " .. table.concat(notBranch, ",") .. ")")
	-- USER_GUIDE: every branch has a row in its command tables, and every
	-- "/mui <word>" it mentions anywhere is a branch. In a row's first cell
	-- the bare words after a bare "/mui x" are its aliases (`/mui lock` /
	-- `unlock`); after "/mui x args" they are argument choices (`off`).
	local ug = slurp("docs/USER_GUIDE.md") or ""
	local ugRows, ugUnknown = {}, {}
	for line in ug:gmatch("[^\n]+") do
		local cell = line:match("^| (`/mui [^|]-) |") or line:match("^| (`/mui .-[^\\]) |")
		if cell then
			local bare = false
			for tok in cell:gmatch("`([^`]+)`") do
				local cmd, rest = tok:match("^/mui (%w+)(.*)$")
				if cmd then
					ugRows[cmd] = true
					bare = rest == ""
				elseif bare and tok:match("^%w+$") then
					ugRows[tok] = true
				end
			end
		end
	end
	-- the other live documents may name only real commands too (CHANGELOG and
	-- docs/history/ describe the past and are left out)
	for _, doc in ipairs({ "docs/USER_GUIDE.md", "README.md", "TRANSFER.md", "docs/DEVELOPER_GUIDE.md",
		"docs/stock-widget-trees.md", "docs/lua-exceptions.md" }) do
		for word in (slurp(doc) or ""):gmatch("/mui (%w+)") do
			if not branches[word] then ugUnknown[word .. " in " .. doc] = true end
		end
	end
	local ugMissing, ugBad = {}, {}
	for name in pairs(branches) do if not ugRows[name] then ugMissing[#ugMissing + 1] = name end end
	for name in pairs(ugUnknown) do ugBad[#ugBad + 1] = name end
	table.sort(ugMissing); table.sort(ugBad)
	ok(#ug > 10000 and #ugMissing == 0 and #ugBad == 0,
		"guard: USER_GUIDE lists every /mui command, no doc names another (missing "
			.. table.concat(ugMissing, ",") .. "; unknown " .. table.concat(ugBad, ",") .. ")")

	local helpKeys = { "MUI_HELP_TITLE", "MUI_HELP_DIAG" }
	for k in cf:gmatch('desc = "(MUI_HELP_[%w_]+)"') do helpKeys[#helpKeys + 1] = k end
	local helpMissing = {}
	for _, k in ipairs(helpKeys) do
		local pat = "%f[%w_]" .. k .. "%s*="
		if not rus:find(pat) or not eng:find(pat) then helpMissing[#helpMissing + 1] = k end
	end
	ok(not marker and #helpKeys > 20 and #helpMissing == 0,
		"guard: every /mui help line is in rus and eng (" .. table.concat(helpMissing, ",") .. ")")

	-- DEVELOPER_GUIDE's project map names every module AddonDesc loads and
	-- every widget folder, and every X.lua it names exists
	local dg = slurp("docs/DEVELOPER_GUIDE.md") or ""
	local map = dg:match("\n## Структура проекта\n(.-)\n## ") or ""
	local addonDesc = slurp("src/ModernUI/AddonDesc.(UIAddon).xdb") or ""
	local SCRIPTS = "src/ModernUI/Scripts/"
	local mapMissing, mapGhost, dirMissing, nScripts = {}, {}, {}, 0
	for href in addonDesc:gmatch('<Item href="Scripts/([^"]+%.lua)"') do
		if not href:match("^Libs/") then
			nScripts = nScripts + 1
			if not map:find(href, 1, true) then mapMissing[#mapMissing + 1] = href end
		end
	end
	for name in map:gmatch("([%w/]+%.lua)") do
		local f = io.open(SCRIPTS .. name, "rb") or io.open(SCRIPTS .. "Libs/" .. name, "rb")
		if f then f:close() else mapGhost[#mapGhost + 1] = name end
	end
	local ls = io.popen("ls -d src/ModernUI/Widgets/*/")
	local nDirs = 0
	for dir in (ls and ls:read("*a") or ""):gmatch("Widgets/([%w_]+)/") do
		nDirs = nDirs + 1
		if not map:find(dir .. "/", 1, true) then dirMissing[#dirMissing + 1] = dir end
	end
	if ls then ls:close() end
	ok(nScripts > 40 and nDirs > 15 and #mapMissing == 0 and #mapGhost == 0 and #dirMissing == 0,
		"guard: DEVELOPER_GUIDE's map matches the tree (" .. nScripts .. " modules, " .. nDirs
			.. " widget folders; unmapped " .. table.concat(mapMissing, ",") .. "; no such file "
			.. table.concat(mapGhost, ",") .. "; folders " .. table.concat(dirMissing, ",") .. ")")

	-- every repo path a document names in backticks, and every relative link,
	-- exists. Historical documents in docs/history/ are excluded.
	local function exists(p) return os.rename(p, p) and true or false end
	local DOCS = { "README.md", "CHANGELOG.md", "TRANSFER.md",
		"docs/USER_GUIDE.md", "docs/DEVELOPER_GUIDE.md", "docs/SETTINGS_MIGRATIONS.md",
		"docs/lua-exceptions.md", "docs/stock-widget-trees.md" }
	local ROOTS = { src = "", scripts = "", docs = "", tools = "", tests = "", windows = "",
		Scripts = "src/ModernUI/", Widgets = "src/ModernUI/" }
	local dead, nPaths = {}, 0
	for _, doc in ipairs(DOCS) do
		local text = slurp(doc) or ""
		if text == "" then dead[#dead + 1] = doc .. " (unread)" end
		local dir = doc:match("^(.*/)") or ""
		for tok in text:gmatch("`([^`\n]+)`") do
			local p = tok:match("^(%S+)")
			local root = p and p:match("^([%w%-]+)/")
			if root and ROOTS[root] and not p:find("[<>*{}]") and not p:find("…", 1, true)
			and not p:find("MyFeature", 1, true) then
				nPaths = nPaths + 1
				if not exists(ROOTS[root] .. p) then dead[#dead + 1] = doc .. ": " .. p end
			end
		end
		for link in text:gmatch("%]%(([^)%s]+)%)") do
			local p = link:gsub("#.*$", "")
			if p ~= "" and not p:match("^%a+:") then
				nPaths = nPaths + 1
				if not exists(dir .. p) then dead[#dead + 1] = doc .. ": (" .. link .. ")" end
			end
		end
	end
	ok(nPaths > 100 and #dead == 0,
		"guard: every path and link in the docs exists (" .. nPaths .. " checked; dead: "
			.. table.concat(dead, "; ") .. ")")

	-- docs/SETTINGS_MIGRATIONS.md has a row for every migration in Settings.lua
	local st = slurp("src/ModernUI/Scripts/Config/Migrations.lua") or ""
	local reg = slurp("docs/SETTINGS_MIGRATIONS.md") or ""
	local inCode, inReg, nCode = {}, {}, 0
	for n in st:gmatch("\n%s*%[(%d+)%] = function") do inCode[tonumber(n)] = true; nCode = nCode + 1 end
	for n in reg:gmatch("\n| %[(%d+)%] |") do inReg[tonumber(n)] = true end
	local noRow, noCode = {}, {}
	for n in pairs(inCode) do if not inReg[n] then noRow[#noRow + 1] = n end end
	for n in pairs(inReg) do if not inCode[n] then noCode[#noCode + 1] = n end end
	table.sort(noRow); table.sort(noCode)
	ok(nCode == E.Config.CURRENT_SETTINGS_VERSION - 1 and #noRow == 0 and #noCode == 0,
		"guard: SETTINGS_MIGRATIONS.md lists every migration (" .. nCode .. " in code; no row "
			.. table.concat(noRow, ",") .. "; not in code " .. table.concat(noCode, ",") .. ")")
end
