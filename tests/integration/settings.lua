local ok, BASE, load, doubles = ...

------------------------------------------------------- honest config: what the menu shows is read
do
	-- The seven settings [72] retires: on screen, read by no code.
	local RETIRED = { "glowOnHover", "glowOnTarget", "partyAlpha", "raidAlpha",
		"fontSize", "targetOnMouseDown" }

	-- 1) [72] strips them from a v72 profile and leaves everything else alone
	do
		local s = { version = 72, glowOnHover = true, glowOnTarget = false,
			partyAlpha = 0.5, raidAlpha = 0.6, fontSize = 14, targetOnMouseDown = false,
			rangeFadeEnabled = true, rangeFadeAlpha = 0.4, tickMs = 250,
			colors = { buffNegative = { r = 1, g = 0, b = 0, a = 1 },
				hpGeneric = { r = 0.1, g = 0.2, b = 0.3, a = 1 } } }
		E.Config.MigrateSettings(s)
		local left = {}
		for _, k in ipairs(RETIRED) do if s[k] ~= nil then left[#left + 1] = k end end
		ok(#left == 0, "settings: [72] retires the dead keys (left: " .. table.concat(left, ",") .. ")")
		ok(s.colors.buffNegative == nil, "settings: [72] retires colors.buffNegative")
		ok(s.rangeFadeEnabled == nil,
			"settings: [72] drops the stored range-fade switch that never did anything")
		ok(s.rangeFadeAlpha == 0.4 and s.tickMs == 250 and s.colors.hpGeneric.r == 0.1,
			"settings: [72] leaves live keys and colours untouched")
		ok(s.version == E.Config.CURRENT_SETTINGS_VERSION, "settings: the chain from [72] lands on the current version")
	end

	-- 2) the whole chain from before the [9]-era backfills ends clean too
	do
		local s = { version = 8, colors = {} }
		E.Config.MigrateSettings(s)
		local left = {}
		for _, k in ipairs(RETIRED) do if s[k] ~= nil then left[#left + 1] = k end end
		ok(#left == 0 and s.rangeFadeEnabled == nil,
			"settings: the full chain seeds the old keys and [72] takes them back ("
				.. table.concat(left, ",") .. ")")
	end

	-- 3) the defaults no longer carry them (else AceDB would hand them back)
	do
		local left = {}
		for _, k in ipairs(RETIRED) do
			if E.Config.schema.defaults[k] ~= nil then left[#left + 1] = k end
		end
		ok(#left == 0 and E.Config.schema.defaults.colors.buffNegative == nil,
			"settings: DEFAULT_SETTINGS drops the retired keys (" .. table.concat(left, ",") .. ")")
		ok(E.Config.schema.defaults.rangeFadeEnabled == false,
			"settings: the party/raid range fade defaults OFF")
	end

	-- 4) round trip through AceDB: a v72 store comes back without them, and
	-- the range fade reads the default rather than the stale stored `true`
	do
		local savedSettings = E.Config.profile
		E.Config.ApplyAllRefresh = function() end
		E.Config.SETTINGS_SECTION = "MUI_T_Honest"
		E.Config.PROFILES_SECTION = "MUI_T_HonestProf"
		__store["MUI_T_Honest"] = {
			profiles = { Default = { version = 72, partyAlpha = 0.5, fontSize = 14,
				glowOnHover = false, rangeFadeEnabled = true,
				colors = { buffNegative = { r = 1, g = 0, b = 0, a = 1 } } } },
			profileKeys = {},
		}
		local s = E.Config.LoadSettings()
		ok(s.version == E.Config.CURRENT_SETTINGS_VERSION, "settings: AceDB upgrade stamps the current version")
		ok(s.partyAlpha == nil and s.fontSize == nil and s.glowOnHover == nil
			and s.colors.buffNegative == nil,
			"settings: retired keys do not come back through AceDB defaults")
		ok(s.rangeFadeEnabled == false,
			"settings: the range fade reads OFF after the upgrade")
		E.Config.profile = savedSettings
	end

	-- 5) the options tree offers none of them, and the cast toggles live on
	-- a tab named for what it holds
	do
		E.Config.ApplyAllRefresh = function() end
		local opts = E.Config.BuildOptionsFromContent()
		local seen = {}
		local function walk(node)
			for k, child in pairs(node.args or {}) do
				seen[k] = true
				if child.args then walk(child) end
			end
		end
		walk(opts)
		local left = {}
		for _, k in ipairs(RETIRED) do if seen[k] then left[#left + 1] = k end end
		if seen.buffNegative then left[#left + 1] = "buffNegative" end
		ok(#left == 0, "options: retired keys are gone from the menu (" .. table.concat(left, ",") .. ")")
		local uf = opts.args.unitframes.args
		ok(uf.tab_cast and uf.tab_cast.args.showPlayerCast and uf.tab_cast.args.interruptCastOnEsc
			and uf.tab_glow == nil,
			"options: the cast toggles sit on a Cast Bars tab, not on Frame Glow")
	end

	-- 6) guard: every setting the menu shows is read by some script the addon
	-- loads. The PENDING keys are on screen and still unread; each commit that
	-- makes one real takes it off this list, and a key that gains a reader
	-- while still listed fails the suite.
	do
		local PENDING = {}
		local function slurp(path)
			local f = io.open(path, "rb")
			if not f then return nil end
			local t = f:read("*a"); f:close(); return t
		end
		local ROOT = "src/ModernUI/"
		local desc = slurp(ROOT .. "AddonDesc.(UIAddon).xdb") or ""
		local sources = {}
		for href in desc:gmatch('<Item href="(Scripts/[^"]+%.lua)"') do
			if not href:match("^Scripts/Libs/") and not href:match("^Scripts/Locales")
			and not href:match("^Scripts/Config/Options/") and not href:match("^Scripts/Config/Migrations") and href ~= "Scripts/Config/Defaults.lua" then
				local src = slurp(ROOT .. href)
				if src then
					src = src:gsub("%-%-%[%[.-%]%]", "")
					src = src:gsub("%-%-[^\n]*", "")
					sources[#sources + 1] = src
				end
			end
		end
		local corpus = table.concat(sources, "\n")
		ok(#corpus > 100000, "guard: the scripts AddonDesc loads were read (" .. #corpus .. " bytes)")

		local function readWord(w)
			return corpus:find("%f[%w_]" .. w .. "%f[^%w_]") ~= nil
		end
		-- Families read through a builder ("auraBar" .. side .. suffix): the
		-- suffix has to appear as a literal next to the builder.
		local FAMILIES = {
			"^auraBar[PT]%l+(%u%w*)$",
			"^[ers]%l+Bar(%u%w*)$",            -- expBar / repBar / sparkBar
			"^np%u%l+%u%l+(%u%w*)$",           -- np<Relation><Kind><Suffix>
		}
		local function readThroughFamily(k)
			if k:match("^groupClick") then
				local button, suffix = k:match("^groupClick(%u%l+)(.*)$")
				local mod = suffix:gsub("Name$", "")
				return readWord("groupClick") and readWord(button) and (mod == "" or readWord(mod))
			end
			for _, pat in ipairs(FAMILIES) do
				local suffix = k:match(pat)
				if suffix and corpus:find('"' .. suffix .. '"', 1, true) then return true end
			end
			return false
		end


		local unread, stale, rows = {}, {}, 0
		for _, row in ipairs(E.Config.schema.rows) do
			local kind, key = row.kind, row.key
			if kind and key and kind ~= "action" and kind ~= "label" then
				rows = rows + 1
				local read = readWord(key) or readThroughFamily(key)
				if PENDING[key] then
					if read then stale[#stale + 1] = key end
				elseif not read then
					unread[#unread + 1] = key
				end
			end
		end
		ok(rows > 200, "guard: schema fields checked (" .. rows .. ")")
		ok(#unread == 0, "guard: every setting on screen is read by code (unread: "
			.. table.concat(unread, ",") .. ")")
		ok(#stale == 0, "guard: PENDING lists only keys still unread (now read: "
			.. table.concat(stale, ",") .. ")")
	end

	-- Widget-bound modules the suite does not load globally come in one at a
	-- time below, over fakes; every global they touch is saved and restored.
	local swapped = {}
	local function swap(name, value)
		if swapped[name] == nil then swapped[name] = { v = doubles[name] } end
		doubles[name] = value
	end
	local function restoreSwapped()
		for name, rec in pairs(swapped) do doubles[name] = rec.v end
		swapped = {}
	end
	local function fakeWidget()
		local w = { shown = nil, bg = nil }
		function w:Show(v) self.shown = v and true or false end
		function w:IsVisible() return self.shown == true end
		-- a copy: dimColorAlpha hands out one shared buffer
		function w:SetBackgroundColor(c) self.bg = { r = c.r, g = c.g, b = c.b, a = c.a } end
		function w:SetVal() end
		function w:SetClassVal() end
		return w
	end

	-- 7) showPlayer hides the player frame and lets both portraits go
	do
		local noop = function() end
		local portraits = {}
		swap("settings", E.Formatting.DeepCopy(E.Config.schema.defaults))
		swap("uiHidden", false)
		swap("wtPlayerGroup", fakeWidget())
		for _, n in ipairs({ "wtPlayerName", "wtPlayerHPBar", "wtPlayerHPFill",
				"wtPlayerHPText", "wtPlayerHPAbsorb", "wtPlayerBuffs",
				"wtPlayerBuffsFrame", "wtPlayerCombat" }) do
			swap(n, fakeWidget())
		end
		for _, n in ipairs({ "setUnitName", "refreshBar", "setBarText", "setFillPercent",
				"refreshAbsorb", "refreshBuffSlots", "assertReactorLocked",
				"refreshPlayerResolveBar" }) do
			swap(n, noop)
		end
		swap("isDead", function() return false end)
		swap("hpInfo", function() return { value = 100, limit = 100 } end)
		swap("liveBarW", function() return 300 end)
		swap("hpFillColor", function() return { r = 0, g = 1, b = 0, a = 1 } end)
		swap("classColor", function() return nil end)
		swap("combatStatus", { [42] = false })
		swap("clearPortrait",   function(role) portraits[#portraits + 1] = "clear:" .. role end)
		swap("clearPortrait3D", function(role) portraits[#portraits + 1] = "clear3d:" .. role end)
		swap("refreshPortrait", function(role) portraits[#portraits + 1] = "show:" .. role end)
		local savedPlayer = E.UnitEvents.roleUnit.player
		E.UnitEvents.roleUnit.player = 42
		-- what the client itself answers when the 500 ms tick asks it
		local liveCombat = false
		local savedIsInCombat = object.IsInCombat
		object.IsInCombat = function() return liveCombat end
		swap("refreshPlayer", nil)
		load(BASE .. "Modules/Player/Player.lua")

		E.Config.profile.showPlayer = false
		E.Player.RefreshPlayer()
		ok(E.Player.wtPlayerGroup.shown == false, "showPlayer: off hides the player frame")
		ok(table.concat(portraits, ",") == "clear:player,clear3d:player",
			"showPlayer: off lets the 2D and 3D portraits go (" .. table.concat(portraits, ",") .. ")")

		portraits = {}
		E.Config.profile.showPlayer = true
		E.Player.RefreshPlayer()
		ok(E.Player.wtPlayerGroup.shown == true and portraits[#portraits] == "show:player",
			"showPlayer: on brings the frame and its portrait back")

		-- the health path repaints the HP bar only, on top of a full paint
		local strips, bars = 0, 0
		E.Auras.RefreshBuffSlots = function() strips = strips + 1 end
		E.Bars.RefreshBar = function() bars = bars + 1 end
		E.Player.RefreshPlayerHealth()
		ok(strips == 0 and bars == 1, "player health path: the HP bar, no buff strip")
		E.UnitEvents.roleUnit.player = 43
		E.Units.combatStatus[43] = false
		E.Player.RefreshPlayerHealth()
		ok(strips == 1, "player health path: a unit the frame was not painted for -> full refresh")
		E.UnitEvents.roleUnit.player = 42
		E.Player.RefreshPlayer()
		-- the combat icon follows its own event now
		E.Config.profile.combatIndicator = true
		E.Units.combatStatus[42] = true
		E.Player.RefreshPlayerCombat()
		ok(E.Player.wtPlayerCombat.shown == true, "combat icon: shown on the player's combat event")
		E.Units.combatStatus[42] = false
		E.Player.RefreshPlayerCombat()
		ok(E.Player.wtPlayerCombat.shown == false, "combat icon: hidden when combat ends")
		E.Interface.OnCombatStatusChanged({ objectId = 42, inCombat = true })
		ok(E.Player.wtPlayerCombat.shown == true, "combat icon: EVENT_OBJECT_COMBAT_STATUS_CHANGED reaches it")
		E.Interface.OnCombatStatusChanged({ objectId = 9999, inCombat = true })
		ok(E.Units.combatStatus[9999] == nil, "combat status: other objects are not stored (only the player's is read)")
		-- a "combat is over" event that never arrived: the cache says in combat,
		-- the client does not, and the tick (refreshPlayer) believes the client
		liveCombat = false
		E.Units.combatStatus[42] = true
		E.Player.RefreshPlayer()
		ok(E.Player.wtPlayerCombat.shown == false and E.Units.combatStatus[42] == false,
			"combat icon: the tick asks the client, a missed event cannot leave it up")
		liveCombat = true
		E.Player.RefreshPlayerCombat()
		ok(E.Player.wtPlayerCombat.shown == false, "combat icon: the event path trusts the event, it does not ask")
		object.IsInCombat = savedIsInCombat

		E.UnitEvents.roleUnit.player = savedPlayer
		restoreSwapped()
	end

	-- 8) the bard panel: backdrop alpha, timer switch, a frame that fits its grid
	do
		local function placed(w, sx, sy)
			w.p = { posX = 0, posY = 0, highPosX = 0, highPosY = 0, sizeX = sx or 0, sizeY = sy or 0 }
			function w:GetPlacementPlain()
				local c = {}
				for k, v in pairs(self.p) do c[k] = v end
				return c
			end
			function w:SetPlacementPlain(p) self.p = p end
			return w
		end
		local texts = 0
		local function slotClone()
			local kids = {
				BardBuffSlotIcon = placed(fakeWidget()),
				BardBuffSlotFill = placed(fakeWidget()),
				BardBuffSlotTime = placed(fakeWidget()),
			}
			kids.BardBuffSlotIcon.SetBackgroundTexture = function() end
			kids.BardBuffSlotTime.SetVal = function() texts = texts + 1 end
			local c = placed(fakeWidget())
			c.kids = kids
			function c:GetChildChecked(name) return self.kids[name] end
			function c:SetName() end
			function c:IsValid() return true end
			return c
		end
		local template = placed(fakeWidget())
		function template:GetWidgetDesc() return { desc = true } end
		local frame = placed(fakeWidget(), 200, 120)
		function frame:GetChildChecked(name) if name == "BardBuffSlot" then return template end end
		function frame:CreateChildByDesc() return slotClone() end

		swap("settings", E.Formatting.DeepCopy(E.Config.schema.defaults))
		swap("uiHidden", false)
		swap("wtBardBuffsFrame", frame)
		swap("wtBardBuffSlot", {})
		swap("refreshBardBuffs", nil)
		-- BuffSlots.lua (loaded before BardBuffs in the addon) owns the batch
		-- decode; the bard here carries no buffs, so an empty decode will do
		swap("decodeBuffInfos", function(_, out)
			out = out or {}
			for i = #out, 1, -1 do out[i] = nil end
			return out
		end)
		load(BASE .. "Modules/ClassBar/BardBuffs.lua")

		E.Config.profile.classPanels.BARD.tracker.showBardBuffs = true    -- off by default; the tick bails without it
		E.Config.profile.classPanels.BARD.tracker.bardBuffsAlpha = 0.3
		E.ClassBar.BindBardBuffs()
		ok(frame.bg and frame.bg.a == 0.3 and frame.bg.r == E.Config.profile.colors.groupBg.r,
			"bard: the backdrop is painted at the panel alpha (not left engine-white)")
		ok(frame.p.sizeX > 400 and frame.p.sizeY >= 100,
			"bard: the frame grows to its slot grid (" .. frame.p.sizeX .. "x" .. frame.p.sizeY .. ")")
		local rightmost = E.ClassBar.wtBardBuffSlot.attackProxy.slot.p
		ok(rightmost.posX + rightmost.sizeX <= frame.p.sizeX,
			"bard: the third column sits inside the frame, not clipped past it")

		E.Config.profile.classPanels.BARD.tracker.bardBuffsAlpha = 0.6
		E.ClassBar.ApplyBardBuffsLook()
		ok(frame.bg.a == 0.6, "bard: the alpha slider repaints the backdrop")

		E.Config.profile.classPanels.BARD.tracker.bardBuffsShowTimer = false
		E.ClassBar.ApplyBardBuffsLook()
		local shownTimers, compactTouched = 0, false
		for _, rec in pairs(E.ClassBar.wtBardBuffSlot) do
			if rec.kind == "wide" and rec.time.shown ~= false then shownTimers = shownTimers + 1 end
			if rec.kind == "compact" and rec.time.shown == true then compactTouched = true end
		end
		ok(shownTimers == 0 and not compactTouched, "bard: the timer switch hides the digits")

		-- the per-second tick stops writing digits nobody can see
		local savedAvatar = { IsExist = avatar.IsExist, GetClassId = avatar.GetClassId, GetId = avatar.GetId }
		local savedGetBuffs = object.GetBuffs
		avatar.IsExist = function() return true end
		avatar.GetClassId = function() return { GetInfo = function() return { className = "BARD" } end } end
		avatar.GetId = function() return 42 end
		object.GetBuffs = function() return {} end
		E.ClassBar.InitBardBuffs()
		local rec = E.ClassBar.wtBardBuffSlot.attackOwn
		rec.state.buffId, rec.state.expiresAt, rec.state.durationMs = 7, common.GetAbsTimeMs() + 30000, 60000
		texts = 0
		E.ClassBar.TickBardBuffs()
		ok(texts == 0, "bard: with the timer off the tick writes no digits")
		E.Config.profile.classPanels.BARD.tracker.bardBuffsShowTimer = true
		E.ClassBar.ApplyBardBuffsLook()
		E.ClassBar.TickBardBuffs()
		ok(texts == 1 and rec.time.shown == true, "bard: with the timer on it does again")

		for k, v in pairs(savedAvatar) do avatar[k] = v end
		object.GetBuffs = savedGetBuffs
		restoreSwapped()
	end

	-- 9) "Rested/bonus XP in tooltip" governs the two bonus lines of the
	-- experience tooltip
	do
		local body
		swap("settings", E.Formatting.DeepCopy(E.Config.schema.defaults))
		swap("showStatusTooltip", function(_, _, _, text) body = text end)
		swap("hideClassBarTooltip", function() end)
		local savedExp = avatar.GetExperience
		avatar.GetExperience = function()
			return { currentExp = 150, currentLevelExp = 100, nextLevelExp = 300,
				extraExp = 40, extraExpCap = 80, bonus = 2, pvpExp = 0 }
		end
		load(BASE .. "Modules/DataBars/DataBars.lua")

		E.Config.profile.expBarRested = true
		E.DataBars.OnReactionMuiExpHover({ active = true, x = 0, y = 0 })
		local on = body or ""
		E.Config.profile.expBarRested = false
		E.DataBars.OnReactionMuiExpHover({ active = true, x = 0, y = 0 })
		local off = body or ""
		local rested = L.DB_TT_RESTED:match("^[^:]+")
		local mult = L.DB_TT_BONUS:match("^[^:]+")
		ok(on:find(rested, 1, true) and on:find(mult, 1, true),
			"databars: with the switch on the tooltip lists rested XP and the multiplier")
		ok(not off:find(rested, 1, true) and not off:find(mult, 1, true)
			and off ~= "",
			"databars: with it off both lines go, the progress line stays")

		avatar.GetExperience = savedExp
		restoreSwapped()
	end

	-- 10) party/raid range fade: the dim factor, and a poll that repaints only
	-- the slot whose member crossed the line
	do
		local dist = {}
		local savedDist = object.GetDistance
		object.GetDistance = function(id) return dist[id] end
		swap("settings", E.Formatting.DeepCopy(E.Config.schema.defaults))
		swap("uiHidden", false)
		E.Config.profile.rangeFadeDistance = 40
		E.Config.profile.rangeFadeAlpha = 0.55
		E.Config.profile.dimUnavailable = true
		E.Config.profile.dimUnavailableAlpha = 0.5
		dist[7] = 60

		E.Config.profile.rangeFadeEnabled = false
		ok(E.Bars.GroupSlotDimMul(false, 7, false) == 1, "range: off by default, a far member stays bright")
		E.Config.profile.rangeFadeEnabled = true
		ok(E.Bars.GroupSlotDimMul(false, 7, false) == 0.55, "range: on, a member past the threshold dims")
		dist[7] = 30
		ok(E.Bars.GroupSlotDimMul(false, 7, false) == 1, "range: a member inside it does not")
		dist[7] = nil
		ok(E.Bars.GroupSlotDimMul(false, 7, false) == 1, "range: an unknown distance never dims")
		dist[7] = 60
		ok(E.Bars.GroupSlotDimMul(false, 7, true) == 1, "range: the dead are not range-faded")
		ok(E.Bars.GroupSlotDimMul(true, 7, false) == 0.5 and E.Bars.GroupSlotDimMul(true) == 0.5,
			"range: an unreachable member gets the unavailable dim only, never both")
		ok(E.Bars.GroupSlotDimMul(false) == 1, "range: no id, nothing to measure")

		-- the poll
		local repainted = {}
		swap("refreshPartySlot", function(n) repainted[#repainted + 1] = "p" .. n end)
		swap("refreshRaidSlot",  function(n) repainted[#repainted + 1] = "r" .. n end)
		local savedRoles = {}
		for k, v in pairs(E.UnitEvents.roleUnit) do savedRoles[k] = v end
		E.UnitEvents.roleUnit[E.Group.PARTY_ROLE_KEYS[1]] = 501; dist[501] = 60
		E.UnitEvents.roleUnit[E.Group.PARTY_ROLE_KEYS[2]] = 502; dist[502] = 10
		E.UnitEvents.roleUnit[E.Group.RAID_ROLE_KEYS[3]]  = 503; dist[503] = 90

		E.Bars.GroupRangeSweep()
		ok(table.concat(repainted, ",") == "p1,r3",
			"range poll: repaints the slots whose member is out (" .. table.concat(repainted, ",") .. ")")
		repainted = {}
		E.Bars.GroupRangeSweep()
		ok(#repainted == 0, "range poll: nothing moved, nothing repainted")
		dist[502] = 70
		E.Bars.GroupRangeSweep()
		ok(table.concat(repainted, ",") == "p2", "range poll: one member walks off, one slot repaints")
		repainted = {}
		E.Config.profile.rangeFadeEnabled = false
		E.Bars.GroupRangeSweep()
		ok(#repainted == 0, "range poll: switched off, it measures and repaints nothing")
		E.Config.profile.rangeFadeEnabled = true
		E.Bars.GroupRangeSweep()
		ok(table.concat(repainted, ",") == "p1,p2,r3",
			"range poll: switched back on, it starts clean (" .. table.concat(repainted, ",") .. ")")

		for k in pairs(E.UnitEvents.roleUnit) do E.UnitEvents.roleUnit[k] = nil end
		for k, v in pairs(savedRoles) do E.UnitEvents.roleUnit[k] = v end
		object.GetDistance = savedDist
		restoreSwapped()
	end

	-- 11) ...and the party and raid slots actually paint with it: the alpha
	-- of the colour that reaches the HP fill
	do
		local noop = function() end
		local dist = {}
		local savedDist, savedBuffs = object.GetDistance, object.GetBuffs
		object.GetDistance = function(id) return dist[id] end
		object.GetBuffs = function() return {} end
		swap("settings", E.Formatting.DeepCopy(E.Config.schema.defaults))
		swap("uiHidden", false)
		for i, n in ipairs({ "OFFLINE", "FAR", "AFK", "MERC" }) do
			swap("GROUP_MEMBER_STATE_" .. n, i)
			swap("RAID_MEMBER_STATE_" .. n, i)
		end
		-- what the two files define, so the suite's own stubs come back after
		for _, n in ipairs({ "memberStateText", "partyClassCssName", "partyClassColor",
				"refreshPartySlot", "partyHasAnyMember", "partyRosterResolved", "refreshParty",
				"bindPartySlots", "diagParty", "recomputePartyRoles",
				"raidMemberStateText", "setRaidHPFill", "refreshRaidSlot", "raidHasAnyMember",
				"raidRosterResolved", "refreshRaid", "bindRaidSlots", "recomputeRaidRoles",
				"OnRaidChanged", "refreshPartySlotHealth", "refreshRaidSlotHealth" }) do
			swap(n, nil)
		end
		local partyFill
		swap("refreshBar", function(_, _, _, _, fill) partyFill = fill and fill.a end)
		for _, n in ipairs({ "setBarText", "setFillPercent", "refreshAbsorb", "hideAbsorb",
				"refreshGroupAspectSlot" }) do
			swap(n, noop)
		end
		for _, n in ipairs({ "refreshAuraWatchSlot", "refreshDispelSlot", "refreshPartyPortrait",
				"isMemberLeader", "isMemberHelper" }) do
			swap(n, nil)
		end
		swap("decodeBuffInfos", function() return {} end)
		swap("isDead", function() return false end)
		swap("hpInfo", function() return { value = 100, limit = 100 } end)
		swap("hpFillColor", function() return { r = 0, g = 1, b = 0, a = 1 } end)
		swap("liveBarW", function() return 200 end)
		local member = { name = { ws = "Ally" }, level = 10, state = 0, className = "MAGE" }
		swap("partyMembers", { [1] = member })
		swap("raidMembers",  { [1] = member })
		swap("wtPartySlot", { [1] = fakeWidget() })
		swap("wtRaidSlot",  { [1] = fakeWidget() })
		for _, n in ipairs({ "wtPartyName", "wtPartyHPBar", "wtPartyHPFill", "wtPartyHPText",
				"wtPartyHPAbsorb", "wtRaidName", "wtRaidHPAbsorb" }) do
			swap(n, { [1] = fakeWidget() })
		end
		local raidFill = fakeWidget()
		raidFill.GetPlacementPlain = function() return { sizeX = 0 } end
		raidFill.SetPlacementPlain = noop
		swap("wtRaidHPFill", { [1] = raidFill })
		for _, n in ipairs({ "wtPartyBuffs", "wtPartyWatch", "wtPartyDispel",
				"wtRaidBuffs", "wtRaidWatch", "wtRaidDispel" }) do
			swap(n, {})
		end
		local savedRoles = {}
		for k, v in pairs(E.UnitEvents.roleUnit) do savedRoles[k] = v end
		E.UnitEvents.roleUnit[E.Group.PARTY_ROLE_KEYS[1]] = 601
		E.UnitEvents.roleUnit[E.Group.RAID_ROLE_KEYS[1]]  = 601
		load(BASE .. "Modules/Group/GroupSlot.lua")
		load(BASE .. "Modules/Group/Party.lua")
		load(BASE .. "Modules/Group/Raid.lua")

		E.Config.profile.rangeFadeEnabled = true
		E.Config.profile.rangeFadeDistance = 40
		E.Config.profile.rangeFadeAlpha = 0.55
		dist[601] = 70
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		ok(partyFill == 0.55 and raidFill.bg and raidFill.bg.a == 0.55,
			"range: a far member's party and raid fills are dimmed (party "
				.. tostring(partyFill) .. ", raid " .. tostring(raidFill.bg and raidFill.bg.a) .. ")")
		dist[601] = 20
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		ok(partyFill == 1 and raidFill.bg.a == 1, "range: back in range, full colour")
		dist[601] = 70
		E.Config.profile.rangeFadeEnabled = false
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		ok(partyFill == 1 and raidFill.bg.a == 1, "range: switched off, a far member stays bright")

		-- with the fade on, a full repaint measures the distance and the health
		-- path dims from that measurement without asking again
		E.Config.profile.rangeFadeEnabled = true
		local measures = 0
		object.GetDistance = function(id) measures = measures + 1; return dist[id] end
		dist[601] = 70
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		local measured = measures
		partyFill = nil
		E.Group.RefreshPartySlotHealth(1); E.Group.RefreshRaidSlotHealth(1)
		ok(measured >= 2 and measures == measured and partyFill == 0.55,
			"range: the health path dims from the last measurement, no GetDistance ("
				.. (measures - measured) .. ")")
		E.Config.profile.rangeFadeEnabled = false
		object.GetDistance = function(id) return dist[id] end

		-- the health path: a live slot repaints its HP and touches no buff;
		-- a slot not painted for this unit takes the full refresh first
		local fetches, raidPaints = 0, 0
		object.GetBuffs = function() fetches = fetches + 1; return {} end
		local paintRaid = E.Group.SetRaidHPFill
		E.Group.SetRaidHPFill = function(...) raidPaints = raidPaints + 1; return paintRaid(...) end
		partyFill = nil
		E.Group.RefreshPartySlotHealth(1); E.Group.RefreshRaidSlotHealth(1)
		ok(fetches == 0 and partyFill == 1 and raidPaints == 1,
			"health path: a live slot repaints HP only (buff fetches " .. fetches .. ")")
		E.UnitEvents.roleUnit[E.Group.PARTY_ROLE_KEYS[1]] = 602
		E.UnitEvents.roleUnit[E.Group.RAID_ROLE_KEYS[1]]  = 602
		E.Group.RefreshPartySlotHealth(1); E.Group.RefreshRaidSlotHealth(1)
		ok(fetches == 2, "health path: a slot painted for another unit takes the full refresh ("
			.. fetches .. ")")
		fetches = 0
		E.Group.RefreshPartySlotHealth(1); E.Group.RefreshRaidSlotHealth(1)
		ok(fetches == 0, "health path: ...and the HP path from then on")

		-- a slot is shown or hidden only when that changes
		local slotShows = 0
		for _, w in ipairs({ E.Group.wtPartySlot[1], E.Group.wtRaidSlot[1] }) do
			local show = w.Show
			w.Show = function(self, v) slotShows = slotShows + 1; show(self, v) end
		end
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		ok(slotShows == 0 and E.Group.wtRaidSlot[1].shown == true, "slot: a steady live slot is not shown again")
		E.Roster.partyMembers[1], E.Roster.raidMembers[1] = nil, nil
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		ok(slotShows == 2 and E.Group.wtPartySlot[1].shown == false and E.Group.wtRaidSlot[1].shown == false,
			"slot: a member gone hides it")
		E.Roster.partyMembers[1], E.Roster.raidMembers[1] = member, member
		E.Group.RefreshPartySlot(1); E.Group.RefreshRaidSlot(1)
		ok(slotShows == 4 and E.Group.wtPartySlot[1].shown == true and E.Group.wtRaidSlot[1].shown == true,
			"slot: back again, shown again")
		-- the panel-level hides go through the same memory: joining a raid hides
		-- the party slots, leaving it must bring them back (and the raid's)
		swap("wtPartyGroup", fakeWidget())
		swap("wtRaidGroup", fakeWidget())
		local inRaid = false
		local savedRaidExist = raid.IsExist
		raid.IsExist = function() return inRaid end
		inRaid = true
		E.Group.RefreshParty()
		ok(E.Group.wtPartySlot[1].shown == false, "party panel: in a raid, the party slots hide")
		inRaid = false
		E.Group.RefreshParty()
		ok(E.Group.wtPartySlot[1].shown == true, "party panel: out of the raid, the party slots come back")
		E.Group.RefreshRaid()
		ok(E.Group.wtRaidSlot[1].shown == false, "raid panel: no raid, the raid slots hide")
		inRaid = true
		E.Group.RefreshRaid()
		ok(E.Group.wtRaidSlot[1].shown == true, "raid panel: a raid again, the raid slots come back")
		E.Config.profile.useStockRaid = true
		E.Group.RefreshRaid()
		ok(E.Group.wtRaidGroup.shown == false and E.Group.wtRaidSlot[1].shown == false,
			"raid panel: enabling stock raid hides the ModernUI panel and slots")
		E.Group.RefreshRaidSlot(1)
		E.Group.RefreshRaidSlotHealth(1)
		ok(E.Group.wtRaidSlot[1].shown == false, "raid panel: member updates keep stock mode hidden")
		local savedRecompute, savedClock = E.Group.RecomputeRaidRoles, common.GetAbsTimeMs
		local catches = 0
		E.Group.RecomputeRaidRoles = function() catches = catches + 1 end
		common.GetAbsTimeMs = function() return 100000 end
		E.Group.OnRaidMemberPositionUpdated({ id = 987654 })
		ok(catches == 0, "raid panel: stock mode skips position-driven roster catch-up")
		E.Group.RecomputeRaidRoles, common.GetAbsTimeMs = savedRecompute, savedClock
		E.Config.profile.useStockRaid = false
		E.Group.RefreshRaid()
		ok(E.Group.wtRaidGroup.shown == true and E.Group.wtRaidSlot[1].shown == true,
			"raid panel: disabling stock raid shows the ModernUI panel and slots")
		raid.IsExist = savedRaidExist
		E.UnitEvents.roleUnit[E.Group.PARTY_ROLE_KEYS[1]] = 601
		E.UnitEvents.roleUnit[E.Group.RAID_ROLE_KEYS[1]]  = 601

		for k in pairs(E.UnitEvents.roleUnit) do E.UnitEvents.roleUnit[k] = nil end
		for k, v in pairs(savedRoles) do E.UnitEvents.roleUnit[k] = v end
		object.GetDistance, object.GetBuffs = savedDist, savedBuffs
		restoreSwapped()
	end
end
