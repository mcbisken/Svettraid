-- Svettraid: kärna. Laddas först.
-- WoW: Forever kör retail-klienten med Midnights addon-begränsningar: combat-loggen är stängd och i
-- strid är många värden "secret". Ett secret-värde får skickas vidare till spelets egna widgets
-- (SetText, SetTexture, text-till-tal) men inte jämföras, räknas med eller användas som nyckel.
-- Därför: läsning som ska ge ett vanligt värde går via ns.get / ns.clean / ns.field (secret -> nil),
-- och värden som bara ska visas hämtas med ns.raw (kan vara secret, rörs aldrig av addonet).

local ADDON, ns = ...
ns.ADDON = ADDON
ns.NAME = "Svettraid"

local meta = C_AddOns and C_AddOns.GetAddOnMetadata
ns.VERSION = (meta and meta(ADDON, "Version")) or "dev"

local PREFIX = "|cffff7d0aSvettraid|r: "
function ns.print(fmt, ...)
	if select("#", ...) > 0 then fmt = string.format(fmt, ...) end
	print(PREFIX .. tostring(fmt))
end

---------------------------------------------------------------------------------------------------
-- Secret-säker läsning
---------------------------------------------------------------------------------------------------
local issecret = issecretvalue
function ns.isSecret(v)
	if issecret then return issecret(v) == true end
	return false
end
local isSecret = ns.isSecret

-- v om det är ett vanligt värde, annars nil
function ns.clean(v)
	if isSecret(v) then return nil end
	return v
end

-- Första returvärdet från fn(...) om anropet lyckades och värdet inte är secret
function ns.get(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if ok and not isSecret(v) then return v end
	return nil
end

-- Första returvärdet som det är (kan vara secret): bara till spelets widgets
function ns.raw(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, ...)
	if ok then return v end
	return nil
end

-- Fält ur en tabell: vanligt värde eller nil
function ns.field(t, key)
	if type(t) ~= "table" or isSecret(t) then return nil end
	local ok, v = pcall(function() return t[key] end)
	if ok then return ns.clean(v) end
	return nil
end

-- Fält ur en tabell som det är (kan vara secret)
function ns.rawField(t, key)
	if type(t) ~= "table" or isSecret(t) then return nil end
	local ok, v = pcall(function() return t[key] end)
	if ok then return v end
	return nil
end

-- Är värdet nil? Ett secret-värde får inte jämföras, och det är aldrig nil.
function ns.isNil(v)
	if isSecret(v) then return false end
	return v == nil
end

-- Finns det något att visa? Ett secret-värde räknas som ja (det går inte att titta på).
function ns.has(v)
	if isSecret(v) then return true end
	return v ~= nil and v ~= ""
end

function ns.inCombat()
	return InCombatLockdown() and true or false
end

---------------------------------------------------------------------------------------------------
-- Fel: via spelets felhanterare, högst 10 per session (tickers som felar ska inte dränka allt)
---------------------------------------------------------------------------------------------------
local reported, seen = 0, {}
ns.errors = {}
local function report(err)
	err = tostring(err)
	if seen[err] then return end
	seen[err] = true
	if #ns.errors < 50 then table.insert(ns.errors, err) end
	reported = reported + 1
	if reported > 10 then
		if reported == 11 then ns.print("many errors — not showing more. /svettraid debug lists them.") end
		return
	end
	local h = geterrorhandler and geterrorhandler()
	if h then h(err) else ns.print("error: %s", err) end
end
ns.report = report

-- Kör fn skyddat; fel rapporteras. Ger true om det gick.
function ns.try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then report(err) end
	return ok
end

---------------------------------------------------------------------------------------------------
-- Händelser
---------------------------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
ns.events = {}   -- [event] = true/false: gick den att registrera i den här klienten?

-- ns.on(event, fn): fn(event, ...). Okända händelser kastar i Forever, så registreringen skyddas.
function ns.on(event, fn)
	if not handlers[event] then
		local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
		ns.events[event] = ok
		if not ok then return false end
		handlers[event] = {}
	end
	table.insert(handlers[event], fn)
	return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], event, ...)
		if not ok then report(err) end
	end
end)

-- Interna meddelanden mellan moduler
local listeners = {}
function ns.listen(msg, fn)
	listeners[msg] = listeners[msg] or {}
	table.insert(listeners[msg], fn)
end
function ns.fire(msg, ...)
	local list = listeners[msg]
	if not list then return end
	for i = 1, #list do
		local ok, err = pcall(list[i], ...)
		if not ok then report(err) end
	end
end

-- Återkommande uppgifter: en ticker per intervall, varje uppgift skyddad
local buckets = {}
function ns.every(interval, name, fn)
	local b = buckets[interval]
	if not b then
		b = {}
		buckets[interval] = b
		C_Timer.NewTicker(interval, function()
			for i = 1, #b do
				local ok, err = pcall(b[i].fn)
				if not ok then report(err) end
			end
		end)
	end
	table.insert(b, { name = name, fn = fn })
end

function ns.after(seconds, fn)
	C_Timer.After(seconds, function()
		local ok, err = pcall(fn)
		if not ok then report(err) end
	end)
end

-- Efter strid: det som inte får göras i strid väntar tills den är slut
local queue, order = {}, {}
function ns.afterCombat(key, fn)
	if not InCombatLockdown() then
		queue[key] = nil
		ns.try(fn)
		return true
	end
	if not queue[key] then table.insert(order, key) end
	queue[key] = fn
	return false
end

ns.on("PLAYER_REGEN_ENABLED", function()
	local keys = order
	order = {}
	for _, key in ipairs(keys) do
		local fn = queue[key]
		queue[key] = nil
		if fn then ns.try(fn) end
	end
	ns.fire("COMBAT_END")
end)
ns.on("PLAYER_REGEN_DISABLED", function() ns.fire("COMBAT_START") end)

---------------------------------------------------------------------------------------------------
-- Hjälpare
---------------------------------------------------------------------------------------------------
function ns.copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = ns.copy(v) end
	return out
end

-- Fyller i saknade nycklar från defaults (rör aldrig det användaren har satt)
function ns.merge(dst, defaults)
	for k, v in pairs(defaults) do
		if dst[k] == nil then
			dst[k] = ns.copy(v)
		elseif type(v) == "table" and type(dst[k]) == "table" and not v[1] then
			ns.merge(dst[k], v)
		end
	end
	return dst
end

function ns.trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- Text som sparas eller visas: inga styrtecken, inga "|" (färgkoder, länkar), kapad på en teckengräns
function ns.cleanText(s, max)
	if type(s) == "number" then s = tostring(s) end
	if type(s) ~= "string" then return "" end
	s = ns.trim((s:gsub("%c", " "):gsub("|", "")))
	max = max or 80
	if #s > max then
		local cut = max
		while cut > 0 do
			local b = s:byte(cut + 1)
			if not b or b < 128 or b >= 192 then break end
			cut = cut - 1
		end
		s = ns.trim(s:sub(1, cut))
	end
	return s
end

-- "1:30", "90", "90s", "1m30s", "2 min" -> sekunder (nil = går inte att tolka)
local MAX_TIME = 3600
function ns.parseTime(text)
	if type(text) == "number" then
		if text ~= text or text < 0 then return nil end
		return math.min(text, MAX_TIME)
	end
	if type(text) ~= "string" then return nil end
	text = ns.trim(text):lower():gsub(",", ".")
	local m, s = text:match("^(%d+):(%d%d?)$")
	if not m then m, s = text:match("^(%d+)%s*m%a*%s*(%d*)%s*s?%a*$") end
	local sec
	if m then
		sec = tonumber(m) * 60 + (tonumber(s) or 0)
	else
		sec = tonumber(text:match("^(%d+%.?%d*)%s*s?%a*$"))
	end
	if not sec then return nil end
	return math.min(sec, MAX_TIME)
end

function ns.formatTime(sec)
	sec = math.max(0, math.floor((tonumber(sec) or 0) + 0.5))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- Ikon för en spell (ID) eller en färdig ikonfil; frågetecknet om inget går att slå upp
ns.QUESTION = 134400
function ns.icon(what)
	if type(what) == "string" and what:find("^Interface\\") then return what end
	if type(what) == "number" and C_Spell and C_Spell.GetSpellTexture then
		local tex = ns.get(C_Spell.GetSpellTexture, what)
		if tex then return tex end
	end
	return ns.QUESTION
end

function ns.spellName(id)
	if type(id) ~= "number" or not (C_Spell and C_Spell.GetSpellName) then return nil end
	local name = ns.get(C_Spell.GetSpellName, id)
	if type(name) == "string" and name ~= "" then return name end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Flyttbara ramar. Upplåsta visar de ett handtag som man drar i.
---------------------------------------------------------------------------------------------------
ns.movers = {}

function ns.placeFrame(frame, cfg)
	if frame.srDragging then return end
	frame:ClearAllPoints()
	local p = cfg.point or "CENTER"
	frame:SetPoint(p, UIParent, cfg.relPoint or p, cfg.x or 0, cfg.y or 0)
	frame:SetScale(cfg.scale or 1)
end

function ns.makeMovable(frame, cfg, label)
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	local h = CreateFrame("Frame", nil, frame)
	h:SetAllPoints()
	h:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
	local bg = h:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 0.49, 0.04, 0.28)
	local t = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	t:SetPoint("CENTER")
	t:SetText(label or "")
	h:EnableMouse(true)
	h:RegisterForDrag("LeftButton")
	h:SetScript("OnDragStart", function()
		if InCombatLockdown() then return end
		frame.srDragging = true
		frame:StartMoving()
	end)
	h:SetScript("OnDragStop", function()
		if not frame.srDragging then return end
		frame:StopMovingOrSizing()
		frame.srDragging = nil
		local p, _, rp, x, y = frame:GetPoint()
		cfg.point, cfg.relPoint, cfg.x, cfg.y = p, rp, x, y
	end)
	h:Hide()
	h.owner = frame
	table.insert(ns.movers, h)
	return h
end

function ns.setLocked(locked)
	if InCombatLockdown() then
		ns.print("can't unlock or lock in combat.")
		return false
	end
	ns.char.locked = locked and true or false
	for _, h in ipairs(ns.movers) do h:SetShown(not ns.char.locked) end
	ns.fire("LOCK_CHANGED", ns.char.locked)
	return true
end

---------------------------------------------------------------------------------------------------
-- Moduler
---------------------------------------------------------------------------------------------------
ns.modules = {}
function ns.module(name)
	local m = { name = name }
	table.insert(ns.modules, m)
	ns[name] = m
	return m
end

local function runAll(method)
	for _, m in ipairs(ns.modules) do
		if m[method] then
			local ok, err = pcall(m[method], m)
			if not ok then report(err) end
		end
	end
end

---------------------------------------------------------------------------------------------------
-- Sparad data
---------------------------------------------------------------------------------------------------
ns.DEFAULTS = {
	account = {
		-- Ramarna: plats och skala
		frames = {
			alert = { point = "CENTER", x = 0, y = 190, scale = 1 },
			feed = { point = "CENTER", x = 0, y = 110, scale = 1 },
			bars = { point = "CENTER", x = -360, y = 60, scale = 1 },
			onyou = { point = "CENTER", x = 0, y = -120, scale = 1 },
			casts = { point = "CENTER", x = 0, y = 260, scale = 1 },
		},
		sound = {
			on = true,
			channel = "Master",
			speak = "off",            -- läs upp: off / high (bara det viktigaste) / all
		},
		-- Var varningar visas: always / group (grupp eller instans) / raid (bara i raid-instanser)
		where = "group",
		warn = {
			on = true,                -- spelets bossvarningar (ENCOUNTER_WARNING) i Svettraids ruta
			min = 1,                  -- lägsta nivå som får stor ruta: 0 låg, 1 mellan, 2 hög (lägre hamnar i flödet)
			sound = true,             -- eget ljud per nivå
			flash = true,             -- skärmen blinkar rött för det farligaste
			hideBlizzard = false,     -- dölj spelets egen varningstext (Svettraid visar den)
			emotes = true,            -- bossens emotes i flödet
		},
		timeline = {
			on = true,                -- spelets tidslinje som egna timers
			soon = true,              -- ljud när en förmåga är nära
		},
		-- Bossens casts: namn, ikon, castbar. signals = varningar för det som känns igen på castbaren.
		casts = { on = true, sound = false, speak = false, signals = true },
		onYou = {
			whisper = true,           -- bossen viskar till dig
			target = true,            -- bossen har dig som target
			targetTanks = false,      -- ...även när du är tank
			debuffs = true,           -- boss-debuffar på dig (spelet ritar ikon, namn och tid)
			sound = "voice",          -- voice / alarm / off
			debuffFilter = "boss",    -- boss / all
			private = true,           -- privata auror på dig
			size = 56,
		},
		reminders = {
			on = true,
			builtin = true,           -- påminnelser som följer med bossdatan
			list = {},                -- egna: { on, boss, at, every, text, level }
		},
		tools = {
			logging = false,          -- slå på combat-loggen (fil) i raid-instanser
			durability = true,        -- varna för låg hållbarhet vid ready check och i raiden
			durabilityPct = 30,
			readyCheck = true,        -- ljud vid ready check, och vilka som inte var redo
			tactics = true,           -- en rad taktik i chatten när du tar en känd boss som target
			pullSync = true,          -- din pull-timer startar spelets nedräkning för hela raiden
			pullSeconds = 10,
			results = true,           -- kill/wipe och tid i chatten efter en boss
		},
		off = {},                     -- avstängda förmågor: [bosskey .. ":" .. förmågans key] = true
		history = {},                 -- [bosskey] = { kills, wipes, best, last, lastResult, pulls }
		encounters = {},              -- [encounter-ID] = bosskey
		seen = {},                    -- encounters spelet har rapporterat: [id] = namn
		window = { scale = 1 },
	},
	char = {
		role = "auto",                -- auto / tank / healer / dps
		locked = true,
	},
}

ns.on("ADDON_LOADED", function(_, name)
	if name ~= ADDON then return end
	SvettraidDB = ns.merge(type(SvettraidDB) == "table" and SvettraidDB or {}, ns.DEFAULTS.account)
	SvettraidCharDB = ns.merge(type(SvettraidCharDB) == "table" and SvettraidCharDB or {}, ns.DEFAULTS.char)
	ns.db = SvettraidDB
	ns.char = SvettraidCharDB
	runAll("OnLoad")
end)

ns.on("PLAYER_LOGIN", function()
	runAll("OnLogin")
	if not ns.char.locked and not InCombatLockdown() then ns.setLocked(false) end
	ns.print("v%s loaded. Type |cffffd100/svettraid|r (or /sr) for settings.", ns.VERSION)
end)

---------------------------------------------------------------------------------------------------
-- Roll och plats
---------------------------------------------------------------------------------------------------
-- Din roll: den du har valt, annars spelets grupproll, annars dps
function ns.role()
	local r = ns.char and ns.char.role or "auto"
	if r == "tank" or r == "healer" or r == "dps" then return r end
	local g = ns.get(UnitGroupRolesAssigned, "player")
	if g == "TANK" then return "tank" end
	if g == "HEALER" then return "healer" end
	return "dps"
end

function ns.inRaidInstance()
	local inst, kind = nil, nil
	if IsInInstance then
		local ok, a, b = pcall(IsInInstance)
		if ok then inst, kind = ns.clean(a), ns.clean(b) end
	end
	return inst == true and kind == "raid"
end

function ns.inGroup()
	local n = ns.get(GetNumGroupMembers) or 0
	return type(n) == "number" and n > 0
end

-- Får varningar visas här? testing = testknappar visas alltid.
ns.testing = false
function ns.allowed()
	if ns.testing then return true end
	local where = ns.db.where or "group"
	if where == "always" then return true end
	if where == "raid" then return ns.inRaidInstance() end
	local inst = ns.get(IsInInstance)
	return inst == true or ns.inGroup()
end

-- Kör fn med varningar tillåtna oavsett inställningen (testknappar)
function ns.test(fn, ...)
	ns.testing = true
	local ok, err = pcall(fn, ...)
	ns.testing = false
	if not ok then report(err) end
	return ok
end
