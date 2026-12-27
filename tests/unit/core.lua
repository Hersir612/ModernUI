local ok = ...

------------------------------------------------------- Utils -> AceCore delegates
do
	local src = { a = 1, nested = { b = 2 } }
	local cp = E.Formatting.DeepCopy(src)
	cp.nested.b = 99
	ok(src.nested.b == 2 and cp.a == 1, "deepCopy is deep and independent")

	E.Formatting.ChatSay(nil, "hello")
	local m = CHAT_TAIL()
	ok(m and m.msg == "[MUI] hello" and m.level == "message", "chatSay keeps [MUI] prefix + default level")
	ok(E.Formatting.IsWs(userMods.ToWString("x")) and not E.Formatting.IsWs("x"), "IsWs delegates to AceCore.IsWS")

	-- rawWidget feeds native container/3d APIs the RawWidget they demand. Both
	-- worlds have to work: WidgetCore hands out TWidget wrappers with GetRaw(),
	-- a client without the core scripts hands out the raw widget itself.
	local raw     = { _raw = true }
	local wrapped = { GetRaw = function() return raw end }
	ok(E.Formatting.RawWidget(wrapped) == raw, "rawWidget unwraps a TWidget through GetRaw")
	ok(E.Formatting.RawWidget(raw) == raw, "rawWidget passes a raw widget through untouched")
	ok(E.Formatting.RawWidget(nil) == nil, "rawWidget tolerates nil")
end

------------------------------------------------------- Locales -> AceLocale
do
	ok(type(Locales.rus) == "table" and type(Locales.eng) == "table", "language files keep their format")
	local title = L.CFG_TITLE
	ok(type(title) == "string" and title == Locales.rus.CFG_TITLE, "L resolves the engine language (rus)")
	ok(L.TOTALLY_MISSING_KEY == "?TOTALLY_MISSING_KEY?", "missing key keeps the ?KEY? marker")
	-- a key present only in eng must fall back through AceLocale's default locale
	local engOnly
	for k in pairs(Locales.eng) do
		if Locales.rus[k] == nil then engOnly = k; break end
	end
	if engOnly then
		ok(L[engOnly] == Locales.eng[engOnly], "rus falls back to eng for untranslated keys (" .. engOnly .. ")")
	end
end
