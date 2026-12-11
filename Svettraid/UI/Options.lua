-- Inställningsfönstret (/svettraid). Flikar till vänster, innehållet byggs första gången fliken visas.

local _, ns = ...
local O = ns.module("Options")

local ACCENT = { 1, 0.49, 0.04 }
local TEXT = { 0.9, 0.9, 0.9 }
local DIM = { 0.62, 0.62, 0.66 }
local WIDTH, HEIGHT, SIDE = 820, 560, 140
local PANEL_W = WIDTH - SIDE - 36
local WHITE = "Interface\\Buttons\\WHITE8x8"
local LEVEL_HEX = { [0] = "c0c0c0", [1] = "ffd11a", [2] = "ff731a", [3] = "ff2626" }
local KIND = { you = "on you", move = "move", spread = "spread", tank = "tank", dispel = "dispel", interrupt = "interrupt",
	adds = "adds", fear = "fear", frontal = "frontal", raid = "raid damage", phase = "phase", burn = "burn", info = "info" }

local win, tabs, current

---------------------------------------------------------------------------------------------------
-- Byggstenar
---------------------------------------------------------------------------------------------------
local UI = {}
O.UI = UI

local function skin(f, bg, edge)
	if not f.SetBackdrop then
		if BackdropTemplateMixin and Mixin then Mixin(f, BackdropTemplateMixin) else return end
	end
	f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
	f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
end

function UI.Label(parent, text, font, width)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH("LEFT")
	if fs.SetJustifyV then fs:SetJustifyV("TOP") end
	if width then
		fs:SetWidth(width)
		if fs.SetWordWrap then fs:SetWordWrap(true) end
	end
	fs:SetText(text or "")
	return fs
end

local function height(fs, min)
	local h = fs.GetStringHeight and tonumber(fs:GetStringHeight()) or 0
	return math.max(min or 12, h)
end

function UI.Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(width or 120, 22)
	skin(b, { 0.16, 0.16, 0.18 }, { 0.35, 0.35, 0.4 })
	local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("CENTER")
	fs:SetText(text)
	b.label = fs
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.22)
	b.SetLabel = function(self, t) fs:SetText(t) end
	if onClick then
		b:SetScript("OnClick", function(self)
			if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115) end
			ns.try(onClick, self)
		end)
	end
	return b
end

function UI.Check(parent, label, get, set)
	local cb = CreateFrame("CheckButton", nil, parent)
	cb:SetSize(22, 22)
	local box = cb:CreateTexture(nil, "BACKGROUND")
	box:SetSize(16, 16)
	box:SetPoint("LEFT", 2, 0)
	box:SetColorTexture(0.08, 0.08, 0.09, 1)
	local edge = cb:CreateTexture(nil, "BORDER")
	edge:SetPoint("TOPLEFT", box, "TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 1, -1)
	edge:SetColorTexture(0.4, 0.4, 0.45, 1)
	local inner = cb:CreateTexture(nil, "ARTWORK")
	inner:SetAllPoints(box)
	inner:SetColorTexture(0.08, 0.08, 0.09, 1)
	local ck = cb:CreateTexture(nil, "OVERLAY")
	ck:SetSize(20, 20)
	ck:SetPoint("CENTER", box, "CENTER")
	ck:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	cb:SetCheckedTexture(ck)
	local fs = UI.Label(cb, label)
	fs:SetPoint("LEFT", box, "RIGHT", 6, 0)
	fs:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
	cb.label = fs
	local w = fs.GetStringWidth and tonumber(fs:GetStringWidth()) or 0
	if w <= 0 then w = 200 end
	if label and label ~= "" then pcall(cb.SetHitRectInsets, cb, 0, -(w + 8), 0, 0) end
	cb:SetScript("OnClick", function(self)
		local on = self:GetChecked() and true or false
		ns.try(set, on)
		if PlaySound then pcall(PlaySound, 856) end
	end)
	cb.Refresh = function(self) self:SetChecked(get() and true or false) end
	cb:Refresh()
	return cb
end

-- Knapp som bläddrar mellan värden: "Etikett: värde". values = { { value, text }, ... }
function UI.Cycle(parent, label, values, get, set, width)
	local b
	local function index()
		local v = get()
		for i, item in ipairs(values) do
			if item[1] == v then return i end
		end
		return 1
	end
	local function show()
		local item = values[index()]
		b:SetLabel((label and label ~= "") and (label .. ": |cffffd100" .. item[2] .. "|r") or item[2])
	end
	b = UI.Button(parent, "", width or 220, function()
		local i = index() % #values + 1
		set(values[i][1])
		show()
	end)
	b.Refresh = show
	show()
	return b
end

-- Etikett  [-] värde [+]
function UI.Stepper(parent, label, min, max, step, get, set, fmt)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(300, 22)
	local l = UI.Label(f, label)
	l:SetPoint("LEFT", 0, 0)
	l:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
	local value
	local function show() value:SetText(string.format(fmt or "%s", get())) end
	local function change(d)
		local n = math.min(max, math.max(min, (tonumber(get()) or min) + d))
		n = math.floor(n / step + 0.5) * step
		set(n)
		show()
	end
	local minus = UI.Button(f, "-", 22, function() change(-step) end)
	minus:SetPoint("LEFT", 170, 0)
	value = UI.Label(f, "")
	value:SetPoint("LEFT", minus, "RIGHT", 0, 0)
	value:SetWidth(56)
	value:SetJustifyH("CENTER")
	local plus = UI.Button(f, "+", 22, function() change(step) end)
	plus:SetPoint("LEFT", minus, "RIGHT", 56, 0)
	f.minus, f.plus, f.value, f.Refresh = minus, plus, value, show
	show()
	return f
end

function UI.Edit(parent, width, onCommit)
	local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	e:SetSize(width or 140, 20)
	skin(e, { 0.05, 0.05, 0.06 }, { 0.35, 0.35, 0.4 })
	e:SetFontObject(ChatFontNormal or "GameFontHighlightSmall")
	pcall(e.SetTextInsets, e, 5, 5, 0, 0)
	e:SetAutoFocus(false)
	local function commit(self)
		if self.busy then return end
		self.busy = true
		ns.try(onCommit, self, self:GetText() or "")
		self.busy = nil
	end
	e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	e:SetScript("OnEnterPressed", function(self) commit(self); self:ClearFocus() end)
	e:SetScript("OnEditFocusLost", commit)
	return e
end

function UI.Scroll(parent, width, h)
	local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
	sf:SetSize(width, h)
	local content = CreateFrame("Frame", nil, sf)
	content:SetSize(width, 10)
	sf:SetScrollChild(content)
	return sf, content
end

-- Staplar widgets uppifrån och ned i en panel och samlar dem för Refresh
local function stack(panel, x, y)
	local s = { x = x or 12, y = y or -10 }
	function s:Put(widget, h, indent)
		widget:SetPoint("TOPLEFT", panel, "TOPLEFT", self.x + (indent or 0), self.y)
		self.y = self.y - (h or 26)
		if widget.Refresh then table.insert(panel.widgets, widget) end
		return widget
	end
	function s:Header(text)
		self.y = self.y - 6
		local fs = UI.Label(panel, text, "GameFontNormal")
		fs:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
		self:Put(fs, 22)
		return fs
	end
	function s:Note(text, width)
		local fs = UI.Label(panel, text, "GameFontHighlightSmall", width or (PANEL_W - 30))
		fs:SetTextColor(DIM[1], DIM[2], DIM[3])
		self:Put(fs, height(fs) + 8)
		return fs
	end
	function s:Gap(n) self.y = self.y - (n or 8) end
	return s
end

local function check(panel, s, label, tbl, key, after)
	return s:Put(UI.Check(panel, label, function() return tbl()[key] end, function(on)
		tbl()[key] = on
		if after then after(on) end
	end))
end

---------------------------------------------------------------------------------------------------
-- Flikar
---------------------------------------------------------------------------------------------------
local function buildOverview(p)
	local s = stack(p)
	s:Header("Svettraid " .. ns.VERSION)
	s:Note("Boss alerts for WoW: Forever's raids: Hyjal Summit, The Barrow Deeps and Onyxia's Lair. "
		.. "Addons cannot read the combat log or your debuffs in a raid, so the game itself is asked to do the work: "
		.. "it plays a voice when a known debuff lands on you (\"Fixate on you. Run.\"), draws boss debuffs and private "
		.. "auras next to your character, and lights a text when the boss targets you. Timers run from the pull, "
		.. "with times measured in the first kill logs.")
	p.status = s:Note("", PANEL_W - 30)
	s:Header("You")
	s:Put(UI.Cycle(p, "Your role", { { "auto", "automatic" }, { "tank", "tank" }, { "healer", "healer" }, { "dps", "damage" } },
		function() return ns.char.role end, function(v) ns.char.role = v; ns.fire("ROLE_CHANGED") end))
	s:Put(UI.Cycle(p, "Show warnings", { { "group", "in a group or instance" }, { "raid", "only in raid instances" }, { "always", "always" } },
		function() return ns.db.where end, function(v) ns.db.where = v end, 300))
	s:Header("Sound")
	check(p, s, "Sounds", function() return ns.db.sound end, "on")
	s:Put(UI.Cycle(p, "Read warnings aloud", { { "off", "off" }, { "high", "the important ones" }, { "all", "all" } },
		function() return ns.db.sound.speak end, function(v) ns.db.sound.speak = v end, 300))
	s:Header("Try it")
	local row = CreateFrame("Frame", nil, p)
	row:SetSize(PANEL_W, 24)
	s:Put(row, 30)
	local x = 0
	local function btn(text, w, fn)
		local b = UI.Button(row, text, w, fn)
		b:SetPoint("LEFT", x, 0)
		x = x + w + 6
		return b
	end
	btn("On you", 90, function() ns.Alert:Test(3); ns.test(function() ns.OnYou:Test() end) end)
	btn("High", 70, function() ns.Alert:Test(2) end)
	btn("Medium", 70, function() ns.Alert:Test(1) end)
	btn("Timers", 70, function() ns.Bars:Test() end)
	btn("Boss cast", 90, function() ns.Casts:Test() end)
	p.lock = btn("", 130, function()
		ns.setLocked(not ns.char.locked)
		p.Refresh(p)
	end)
	s:Note("Slash commands: /sr pull 10, /sr break 5, /sr remind 1:30 Spread out, /sr tactics, /sr version, /sr debug, /sr report.")
	p.OnRefresh = function()
		local raid = ns.Encounter:Raid()
		p.status:SetText(string.format("Role: %s. Raid: %s. %s.", ns.role(), raid and raid.name or "none", ns.OnYou:SoundState()))
		p.lock:SetLabel(ns.char.locked and "Unlock frames" or "Lock frames")
	end
end

local function buildBosses(p)
	local sel = { raid = ns.RAIDS[1] }
	sel.boss = sel.raid.bosses[1]
	local here = ns.Encounter:Raid()
	if here then sel.raid, sel.boss = here, here.bosses[1] end
	local LIST_W = 170
	local INFO_W = PANEL_W - LIST_W - 50
	local raidButtons, bossButtons, rows = {}, {}, {}
	local sf, content = UI.Scroll(p, INFO_W, HEIGHT - 120)
	sf:SetPoint("TOPLEFT", LIST_W + 22, -44)
	local title = UI.Label(content, "", "GameFontNormalLarge", INFO_W)
	local summary = UI.Label(content, "", "GameFontHighlight", INFO_W)
	local tips = UI.Label(content, "", "GameFontHighlightSmall", INFO_W)
	local timers = UI.Label(content, "", "GameFontHighlightSmall", INFO_W)
	timers:SetTextColor(DIM[1], DIM[2], DIM[3])
	local buttons = CreateFrame("Frame", nil, content)
	buttons:SetSize(INFO_W, 24)
	local printB = UI.Button(buttons, "Print tactics", 110, function() ns.Tools:PrintTactics(sel.boss, true) end)
	printB:SetPoint("LEFT", 0, 0)
	local postB = UI.Button(buttons, "Post to group chat", 140, function()
		local ok, why = ns.Tools:PostTactics(sel.boss)
		if not ok then ns.print("could not post: %s", why) end
	end)
	postB:SetPoint("LEFT", printB, "RIGHT", 6, 0)

	local function row(i)
		local r = rows[i]
		if r then return r end
		r = CreateFrame("Frame", nil, content)
		r:SetSize(INFO_W, 40)
		r.check = UI.Check(r, "", function() return r.ability and ns.Raids:Enabled(r.boss, r.ability) end,
			function(on) ns.Raids:SetEnabled(r.boss, r.ability, on) end)
		r.check:SetPoint("TOPLEFT", 0, 0)
		r.name = UI.Label(r, "", "GameFontNormal")
		r.name:SetPoint("TOPLEFT", 26, -4)
		r.text = UI.Label(r, "", "GameFontHighlightSmall", INFO_W - 30)
		r.text:SetPoint("TOPLEFT", 26, -21)
		r.text:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
		rows[i] = r
		return r
	end

	-- Vad en signal är, i ord
	local function signalLabel(boss, key)
		local s = ns.Raids:Signal(boss, key)
		return s and s.label or tostring(key)
	end

	local function seconds(v)
		return (string.format("%.1f", v):gsub("%.0$", "")) .. " s"
	end

	local function timerText(t, boss)
		local when
		local roles = t.roles and (" (" .. t.roles .. ")") or ""
		if t.at == nil then
			-- Bara från en signal
			return seconds(t.after) .. " after " .. signalLabel(boss, t.from) .. ": " .. t.text .. roles
		end
		if type(t.at) == "table" then
			local parts = {}
			for _, at in ipairs(t.at) do table.insert(parts, ns.formatTime(at)) end
			when = table.concat(parts, ", ")
		else
			when = ns.formatTime(t.at)
			if t.every then when = when .. ", then every " .. math.floor(t.every + 0.5) .. " s" end
			if t.stop then when = when .. " until " .. ns.formatTime(t.stop) end
		end
		if t.from then when = when .. "; again " .. seconds(t.after) .. " after " .. signalLabel(boss, t.from) end
		return "~" .. when .. ": " .. t.text .. roles
	end

	local function show()
		local boss = sel.boss
		for i, b in ipairs(raidButtons) do
			local on = ns.RAIDS[i] == sel.raid
			b.label:SetTextColor(on and ACCENT[1] or TEXT[1], on and ACCENT[2] or TEXT[2], on and ACCENT[3] or TEXT[3])
		end
		for i, b in ipairs(bossButtons) do
			local bs = sel.raid.bosses[i]
			if bs then
				local h = ns.Encounter:History(bs.key)
				b:SetLabel(bs.name .. ((h and (h.kills or 0) > 0) and " |cff40ff40+|r" or ""))
				local on = bs == boss
				b.label:SetTextColor(on and ACCENT[1] or TEXT[1], on and ACCENT[2] or TEXT[2], on and ACCENT[3] or TEXT[3])
				b:Show()
			else
				b:Hide()
			end
		end
		local y = 0
		local function place(widget, h)
			widget:ClearAllPoints()
			widget:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
			y = y - h
		end
		title:SetText(boss.name .. (boss.unverified and "  |cffff8040(not killed yet: game files only)|r" or ""))
		place(title, height(title, 16) + 6)
		local h = ns.Encounter:History(boss.key)
		local hist = h and string.format("\n|cff9e9ea8Your history: %d kill(s), %d wipe(s)%s.|r", h.kills or 0, h.wipes or 0,
			h.best and (", best " .. ns.formatTime(h.best)) or "") or ""
		local stats = boss.stats and ("\n|cff9e9ea8Logs: " .. boss.stats .. "|r") or ""
		summary:SetText(boss.summary .. stats .. hist)
		place(summary, height(summary) + 8)
		local role = ns.role()
		local lines = {}
		for _, tip in ipairs(ns.Raids:Tips(boss, role)) do table.insert(lines, "|cffff7d0a-|r " .. tip) end
		local desc = ns.Journal:Description(boss)
		if desc then table.insert(lines, "|cff9e9ea8The game's journal: " .. desc .. "|r") end
		tips:SetText(#lines > 0 and ("|cffffd100As " .. role .. ":|r\n" .. table.concat(lines, "\n")) or "")
		place(tips, height(tips) + 10)
		place(buttons, 32)
		for i, a in ipairs(boss.abilities) do
			local r = row(i)
			r.boss, r.ability = boss, a
			local ids = ns.Raids:IDs(a)
			r.name:SetText(string.format("|cff%s%s|r  |cff9e9ea8%s%s%s|r", LEVEL_HEX[a.level or 1] or LEVEL_HEX[1], a.name,
				KIND[a.kind] or a.kind or "", a.roles and (", " .. a.roles) or "",
				a.you and (#ids > 0 and ", sound when it lands on you" or "") or ""))
			-- Först vad du gör (samma rad som varningsrutan visar), sedan allt som är känt
			r.text:SetText((a.act and ("|cffffd100" .. a.act .. "|r\n") or "") .. a.text)
			r.check:Refresh()
			local rh = 26 + height(r.text)
			r:SetHeight(rh)
			r:Show()
			place(r, rh)
		end
		for i = #boss.abilities + 1, #rows do rows[i]:Hide() end
		local tl = {}
		for _, t in ipairs(boss.timers or {}) do table.insert(tl, timerText(t, boss)) end
		local text = #tl > 0 and ("Timers from the pull (medians from kill logs):\n" .. table.concat(tl, "\n")) or "No timers for this boss."
		if boss.signals then
			local sl = {}
			for _, s in ipairs(boss.signals) do table.insert(sl, "- " .. (s.label or s.key)) end
			text = text .. "\n\nSeen on the boss's cast bar during the fight (needs the boss as your target, focus or a nameplate):\n"
				.. table.concat(sl, "\n")
		end
		timers:SetText(text)
		y = y - 6
		place(timers, height(timers) + 10)
		content:SetHeight(-y + 10)
	end

	for i, raid in ipairs(ns.RAIDS) do
		local b = UI.Button(p, raid.name .. " (" .. raid.size .. ")", 190, function()
			sel.raid, sel.boss = raid, raid.bosses[1]
			show()
		end)
		b:SetPoint("TOPLEFT", 12 + (i - 1) * 196, -10)
		raidButtons[i] = b
	end
	local most = 0
	for _, raid in ipairs(ns.RAIDS) do most = math.max(most, #raid.bosses) end
	for i = 1, most do
		local b = UI.Button(p, "", LIST_W, function()
			sel.boss = sel.raid.bosses[i]
			show()
		end)
		b:SetPoint("TOPLEFT", 12, -44 - (i - 1) * 24)
		bossButtons[i] = b
	end
	local note = UI.Label(p, "Untick an ability to silence it (its sound when it lands on you, and its warnings).", "GameFontHighlightSmall", PANEL_W - 30)
	note:SetPoint("BOTTOMLEFT", 12, 8)
	note:SetTextColor(DIM[1], DIM[2], DIM[3])
	p.rows = rows
	p.OnRefresh = show
	p.Select = function(_, boss)
		sel.raid, sel.boss = boss.raid, boss
		show()
	end
end

local function buildOnYou(p)
	local s = stack(p)
	local c = function() return ns.db.onYou end
	local changed = function() ns.fire("ONYOU_CHANGED") end
	s:Header("When a boss ability lands on you")
	s:Put(UI.Cycle(p, "Sound when a known debuff lands on you",
		{ { "voice", "a voice says what it is" }, { "alarm", "an alarm" }, { "off", "off" } },
		function() return c().sound end, function(v) c().sound = v; changed() end, 420))
	s:Note("The game plays this by itself, also in combat. It works for the debuffs in the boss list that are marked "
		.. "\"sound when it lands on you\": Fixate on Khalith, Mycosis, Heaven's Wrath, Soul Rip, the marks on Anara and more.")
	check(p, s, "Boss debuffs on you next to your character (icon, name and time, drawn by the game)", c, "debuffs", changed)
	s:Put(UI.Cycle(p, "Which debuffs", { { "boss", "those the game marks as boss debuffs" }, { "all", "everything not cast by a player" } },
		function() return c().debuffFilter end, function(v) c().debuffFilter = v; changed() end, 420), nil, 24)
	check(p, s, "Private auras on you (Fixate on Khalith is one), drawn by the game", c, "private", changed)
	s:Put(UI.Stepper(p, "Icon size", 32, 96, 4, function() return c().size end, function(v) c().size = v; changed() end, "%d"))
	s:Header("When the boss looks at you")
	check(p, s, "Text when a boss has you as its target (silent: the game will not let addons know)", c, "target")
	check(p, s, "Also when you are the tank", c, "targetTanks", nil)
	s:Note("The boss has to be your target, your focus or have a nameplate showing.")
	check(p, s, "Alarm when the boss whispers to you", c, "whisper")
	s:Header("Listen")
	local row = CreateFrame("Frame", nil, p)
	row:SetSize(PANEL_W, 50)
	s:Put(row, 56)
	for i, key in ipairs(ns.OnYou.VOICE_ORDER) do
		local b = UI.Button(row, key, 96, function() ns.OnYou:PlayVoice(key) end)
		b:SetPoint("TOPLEFT", ((i - 1) % 6) * 100, -math.floor((i - 1) / 6) * 26)
	end
	s:Put(UI.Button(p, "Test \"on you\"", 130, function() ns.Alert:Test(3); ns.test(function() ns.OnYou:Test() end) end), 30)
	p.status = s:Note("", PANEL_W - 30)
	p.OnRefresh = function()
		p.status:SetText(string.format("Debuff sounds: %s.\nPrivate auras: %s.\nBoss debuff row: %s.", ns.OnYou:SoundState(),
			ns.OnYou:PrivateState(), ns.OnYou:DebuffState()))
	end
end

local function buildWarnings(p)
	local s = stack(p)
	s:Header("Boss casts")
	check(p, s, "Show what a boss is casting (name, icon, cast bar and who it is aimed at)", function() return ns.db.casts end, "on")
	check(p, s, "Sound when a boss starts a cast", function() return ns.db.casts end, "sound")
	check(p, s, "Read the name of the cast aloud", function() return ns.db.casts end, "speak")
	check(p, s, "Warn for what is recognised on the boss's cast bar (Frigid Squall, Soul Tether, the ghost coming out, a Snowlder at you)",
		function() return ns.db.casts end, "signals")
	s:Note("The boss has to be your target, your focus or have a nameplate showing. \"ON YOU!\" under the cast is lit by the game.")
	s:Header("The game's own boss warnings")
	local w = function() return ns.db.warn end
	check(p, s, "Show the game's boss warnings in Svettraid's box", w, "on")
	s:Put(UI.Cycle(p, "Big box from level", { { 0, "low" }, { 1, "medium" }, { 2, "high" } },
		function() return w().min end, function(v) w().min = v end, 260), nil, 24)
	check(p, s, "A sound per level", w, "sound")
	check(p, s, "Flash the screen for \"on you\" and the most dangerous", w, "flash")
	check(p, s, "Hide the game's own warning text", w, "hideBlizzard", function() ns.Warnings:ApplyBlizzard() end)
	check(p, s, "Boss emotes in the feed", w, "emotes")
	check(p, s, "The game's encounter timeline as timer bars", function() return ns.db.timeline end, "on")
	check(p, s, "A line and a soft sound when a timeline ability is 5 seconds away", function() return ns.db.timeline end, "soon")
	p.status = s:Note("", PANEL_W - 30)
	p.OnRefresh = function()
		p.status:SetText(ns.Warnings:State() .. ".\n" .. ns.Timeline:State() .. ".\n"
			.. "Other boss mods report that Forever's raids do not send these yet. If the game starts sending them, they show up here.")
	end
end

local function buildTimers(p)
	local s = stack(p)
	local c = function() return ns.db.reminders end
	local changed = function() ns.fire("REMINDERS_CHANGED") end
	s:Header("Timers from the pull")
	check(p, s, "Timers and reminders during a fight", c, "on", changed)
	check(p, s, "Built-in timers per boss (marked ~: medians from kill logs, so a few seconds off)", c, "builtin", changed)
	s:Header("Your own reminders")
	s:Note("Boss: part of the boss name, empty = every fight. At: 1:30 or 90. Every: seconds, 0 = once.")
	local RM = ns.Reminders
	local head = CreateFrame("Frame", nil, p)
	head:SetSize(PANEL_W, 16)
	s:Put(head, 18)
	local cols = { { "On", 0 }, { "Boss", 28 }, { "At", 162 }, { "Every", 216 }, { "Text", 266 }, { "Shown as", 462 } }
	for _, col in ipairs(cols) do
		local fs = UI.Label(head, col[1], "GameFontHighlightSmall")
		fs:SetPoint("LEFT", col[2], 0)
		fs:SetTextColor(DIM[1], DIM[2], DIM[3])
	end
	local listTop = s.y
	local sf, content = UI.Scroll(p, PANEL_W - 30, HEIGHT - 110 + listTop - 40)
	sf:SetPoint("TOPLEFT", 12, listTop)
	local rows = {}
	local draw
	local function row(i)
		local r = rows[i]
		if r then return r end
		r = CreateFrame("Frame", nil, content)
		r:SetSize(PANEL_W - 30, 24)
		r:SetPoint("TOPLEFT", 0, -(i - 1) * 26)
		local function set(key, value)
			if r.rem then RM:Set(r.rem, key, value) end
		end
		r.on = UI.Check(r, "", function() return r.rem and r.rem.on end, function(on) set("on", on) end)
		r.on:SetPoint("LEFT", 0, 0)
		r.boss = UI.Edit(r, 128, function(_, text) set("boss", text) end)
		r.boss:SetPoint("LEFT", 28, 0)
		r.at = UI.Edit(r, 48, function(e, text)
			local sec = ns.parseTime(text)
			if sec then set("at", sec) end
			if r.rem then e:SetText(ns.formatTime(r.rem.at)) end
		end)
		r.at:SetPoint("LEFT", 162, 0)
		r.every = UI.Edit(r, 44, function(e, text)
			set("every", tonumber(text) or 0)
			if r.rem then e:SetText(tostring(r.rem.every)) end
		end)
		r.every:SetPoint("LEFT", 216, 0)
		r.text = UI.Edit(r, 190, function(_, text) set("text", text) end)
		r.text:SetPoint("LEFT", 266, 0)
		r.level = UI.Cycle(r, "", { { 2, "big box" }, { 1, "feed line" } }, function() return r.rem and r.rem.level or 2 end,
			function(v) set("level", v) end, 70)
		r.level:SetPoint("LEFT", 462, 0)
		r.test = UI.Button(r, "Test", 40, function() if r.rem then RM:Test(r.rem) end end)
		r.test:SetPoint("LEFT", 536, 0)
		r.del = UI.Button(r, "X", 22, function()
			if r.rem then RM:Remove(r.rem) end
			draw()
		end)
		r.del:SetPoint("LEFT", 580, 0)
		rows[i] = r
		return r
	end
	draw = function()
		local list = RM:List()
		for i, rem in ipairs(list) do
			local r = row(i)
			r.rem = rem
			r.on:Refresh()
			r.boss:SetText(rem.boss)
			r.at:SetText(ns.formatTime(rem.at))
			r.every:SetText(tostring(rem.every))
			r.text:SetText(rem.text)
			r.level:Refresh()
			r:Show()
		end
		for i = #list + 1, #rows do
			rows[i].rem = nil
			rows[i]:Hide()
		end
		content:SetHeight(math.max(10, #list * 26))
	end
	local add = UI.Button(p, "Add a reminder", 130, function()
		local fight = ns.Encounter:Current()
		RM:Add({ boss = fight and fight.boss and fight.boss.name or "", at = 60, text = "Reminder" })
		draw()
	end)
	add:SetPoint("BOTTOMLEFT", 12, 10)
	p.rows, p.add = rows, add
	p.OnRefresh = draw
end

local function buildTools(p)
	local s = stack(p)
	local c = function() return ns.db.tools end
	s:Header("Pull and break")
	s:Put(UI.Stepper(p, "Pull timer, seconds", 3, 30, 1, function() return c().pullSeconds end, function(v) c().pullSeconds = v end, "%d"))
	check(p, s, "As leader or assistant, start the game's countdown for the whole raid", c, "pullSync")
	local row = CreateFrame("Frame", nil, p)
	row:SetSize(PANEL_W, 24)
	s:Put(row, 30)
	local b1 = UI.Button(row, "Start pull timer", 120, function() ns.Tools:Pull() end)
	b1:SetPoint("LEFT", 0, 0)
	local b2 = UI.Button(row, "Cancel", 70, function() ns.Tools:Pull(0) end)
	b2:SetPoint("LEFT", b1, "RIGHT", 6, 0)
	local b3 = UI.Button(row, "Break 5 min", 100, function() ns.Tools:Break(5) end)
	b3:SetPoint("LEFT", b2, "RIGHT", 6, 0)
	local b4 = UI.Button(row, "Break 10 min", 100, function() ns.Tools:Break(10) end)
	b4:SetPoint("LEFT", b3, "RIGHT", 6, 0)
	local b5 = UI.Button(row, "Version check", 110, function() ns.Tools:VersionCheck() end)
	b5:SetPoint("LEFT", b4, "RIGHT", 6, 0)
	s:Header("Around the fight")
	check(p, s, "Kill or wipe, time and pull count in chat after a boss", c, "results")
	check(p, s, "Tactics for your role in chat when you target a known boss", c, "tactics")
	check(p, s, "Ready check: a sound, and who was not ready", c, "readyCheck")
	check(p, s, "Warn when your gear is worn (at ready checks and when you enter a raid)", c, "durability")
	s:Put(UI.Stepper(p, "Warn below, percent", 10, 90, 5, function() return c().durabilityPct end, function(v) c().durabilityPct = v end, "%d%%"), nil, 24)
	check(p, s, "Turn on combat logging in raid instances (Logs\\WoWCombatLog.txt, for Warcraft Logs)", c, "logging",
		function() ns.Encounter:CheckZone() end)
	p.status = s:Note("", PANEL_W - 30)
	p.OnRefresh = function() p.status:SetText(ns.Tools:State() .. ".") end
end

local FRAMES = { { "alert", "Warning box" }, { "feed", "Feed" }, { "bars", "Timer bars" }, { "onyou", "On you" }, { "casts", "Boss casts" } }

local function buildFrames(p)
	local s = stack(p)
	s:Header("Frames")
	p.lock = s:Put(UI.Button(p, "", 150, function()
		ns.setLocked(not ns.char.locked)
		p.Refresh(p)
	end), 32)
	s:Note("Unlock, drag the orange handles where you want them, then lock again.")
	for _, f in ipairs(FRAMES) do
		local key, name = f[1], f[2]
		local st = s:Put(UI.Stepper(p, name .. ", scale", 0.5, 2, 0.05, function() return ns.db.frames[key].scale or 1 end,
			function(v) ns.db.frames[key].scale = v; ns.fire("FRAMES_CHANGED") end, "%.2f"), 28)
		local reset = UI.Button(p, "Reset", 60, function()
			-- På plats i samma tabell: ramens handtag sparar sin plats i den
			local t = ns.db.frames[key]
			wipe(t)
			for k, v in pairs(ns.DEFAULTS.account.frames[key]) do t[k] = v end
			ns.fire("FRAMES_CHANGED")
			st:Refresh()
			ns.print("%s is back in its place.", name)
		end)
		reset:SetPoint("LEFT", st, "LEFT", 290, 0)
	end
	s:Gap(8)
	s:Put(UI.Stepper(p, "This window, scale", 0.7, 1.4, 0.05, function() return ns.db.window.scale or 1 end,
		function(v) ns.db.window.scale = v; if win then win:SetScale(v) end end, "%.2f"), 28)
	s:Put(UI.Button(p, "Report (copy for a bug report)", 220, function() ns.Report:Show() end), 30)
	p.OnRefresh = function() p.lock:SetLabel(ns.char.locked and "Unlock frames" or "Lock frames") end
end

local TABS = {
	{ key = "overview", name = "Overview", build = buildOverview },
	{ key = "bosses", name = "Bosses", build = buildBosses },
	{ key = "onyou", name = "On you", build = buildOnYou },
	{ key = "timers", name = "Timers", build = buildTimers },
	{ key = "warnings", name = "Casts & warnings", build = buildWarnings },
	{ key = "tools", name = "Raid tools", build = buildTools },
	{ key = "frames", name = "Frames", build = buildFrames },
}
O.TABS = TABS

---------------------------------------------------------------------------------------------------
-- Fönstret
---------------------------------------------------------------------------------------------------
function O:Select(key)
	if not win then return end
	for _, tab in ipairs(tabs) do
		local on = tab.def.key == key
		if on then
			if not tab.panel then
				local p = CreateFrame("Frame", nil, win)
				p:SetPoint("TOPLEFT", SIDE + 18, -40)
				p:SetSize(PANEL_W, HEIGHT - 52)
				p.widgets = {}
				p.Refresh = function(self)
					for _, w in ipairs(self.widgets) do ns.try(w.Refresh, w) end
					if self.OnRefresh then ns.try(self.OnRefresh, self) end
				end
				tab.panel = p
				ns.try(tab.def.build, p)
			end
			tab.panel:Show()
			tab.panel:Refresh()
			current = key
		elseif tab.panel then
			tab.panel:Hide()
		end
		tab.button.label:SetTextColor(on and ACCENT[1] or TEXT[1], on and ACCENT[2] or TEXT[2], on and ACCENT[3] or TEXT[3])
	end
end

function O:Panel(key)
	for _, tab in ipairs(tabs or {}) do
		if tab.def.key == key then return tab.panel end
	end
	return nil
end

function O:Build()
	win = CreateFrame("Frame", "SvettraidOptions", UIParent, "BackdropTemplate")
	win:SetSize(WIDTH, HEIGHT)
	win:SetPoint("CENTER")
	win:SetFrameStrata("DIALOG")
	win:SetScale(ns.db.window.scale or 1)
	skin(win, { 0.06, 0.06, 0.07, 0.97 }, { ACCENT[1], ACCENT[2], ACCENT[3], 0.9 })
	win:EnableMouse(true)
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	local title = UI.Label(win, "|cffff7d0aSvettraid|r  " .. ns.VERSION, "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 14, -12)
	local close = UI.Button(win, "X", 24, function() win:Hide() end)
	close:SetPoint("TOPRIGHT", -8, -8)
	local side = CreateFrame("Frame", nil, win, "BackdropTemplate")
	side:SetPoint("TOPLEFT", 8, -40)
	side:SetSize(SIDE, HEIGHT - 48)
	skin(side, { 0.09, 0.09, 0.1 }, { 0.2, 0.2, 0.24 })
	tabs = {}
	for i, def in ipairs(TABS) do
		local b = UI.Button(side, def.name, SIDE - 12, function() O:Select(def.key) end)
		b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 26)
		tabs[i] = { def = def, button = b }
	end
	if UISpecialFrames then table.insert(UISpecialFrames, "SvettraidOptions") end
	win:Hide()
end

function O:Show(key)
	if not win then self:Build() end
	win:Show()
	self:Select(key or current or "overview")
end

function O:Toggle()
	if win and win:IsShown() then win:Hide() else self:Show() end
end

function O:IsShown() return win ~= nil and win:IsShown() end

-- Öppna fliken Bosses på en viss boss
function O:ShowBoss(boss)
	self:Show("bosses")
	local p = self:Panel("bosses")
	if p and p.Select then p:Select(boss) end
end
