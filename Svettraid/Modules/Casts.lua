-- Bossens casts: namn, ikon, castbar och vem den siktar på.
-- Forevers raider har inga bossramar och spell-ID:t är secret för fiender, men enhetens token går att
-- läsa: en boss känns igen på att den är dödskalle-level och fientlig (som DBM gör). Namn, ikon, tid och
-- målets namn hämtas från spelet och skickas orörda till rutan. "ON YOU" tänds av spelet självt
-- (SetAlphaFromBoolean på en secret jämförelse): addonet får aldrig veta svaret, så det kan inte låta.
-- Går ID:t att läsa (utanför begränsade zoner) visas förmågans varning ur bossdatan, med ljud.
--
-- Signaler (boss.signals i Data/Raids.lua): det som går att se på castbaren utan att veta vilken spell
-- det är, som DBM gör i Forever. Bossen börjar kanalisera (dess enda kanalisering), en cast blev klar
-- efter en viss längd (Rotting Spit 3,0 s, Snowlder Toss 1,5 s), en cast pågår fortfarande efter en viss
-- tid (Soul Tether), bossen går inte längre att angripa (Gharalis när spöket kommer ut) och dess första
-- cast efter det. En signal skickas som BOSS_SIGNAL: timers räknas om från den (Modules/Reminders.lua).
-- Samma cast kommer för varje token som visar bossen, och en pågående cast kan få en START till: en cast
-- räknas från sin första START tills den stoppas, blir en kanalisering eller blir klar.

local _, ns = ...
local C = ns.module("Casts")

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SAME_CAST = 0.3      -- samma cast kommer för flera tokens (target, namnskylt, focus): en ruta
local MAX_SHOW = 10        -- rutan göms senast efter så här länge om inget stopp kommer
local STALE = 6            -- en cast som aldrig fick sitt slut glöms efter så här länge
local TARGET_WINDOW = 1.4  -- bossen vänder sig mot castens mål inom så här lång tid efter starten
local HOLD = 2.5           -- så länge står "på dig"-texten kvar efter en cast som siktade på någon
local SIGNAL_ICON = "Interface\\Icons\\Spell_Shadow_Possession"
local sig                  -- signalernas tillstånd under en fight: { boss, by = { sort = {signaler} }, last, cast, castID, out, aim... }
local signalFrame
local frame
local showing              -- { unit, at, channel }
C.seen = 0                 -- boss-casts den här sessionen
C.readable = 0             -- ...varav med läsbart spell-ID
C.signals = 0              -- signaler den här sessionen
C.missing = {}             -- händelser som klienten inte har

local function cfg() return ns.db.casts end

-- Dödskalle-level och fientlig, eller en bossram
function ns.isBossUnit(unit)
	if type(unit) ~= "string" then return false end
	if ns.get(UnitCanAttack, "player", unit) ~= true then return false end
	if unit:find("^boss%d$") then return true end
	return ns.get(UnitLevel, unit) == -1
end

function C:Build()
	frame = CreateFrame("Frame", "SvettraidCasts", UIParent)
	frame:SetSize(300, 44)
	frame:SetFrameStrata("HIGH")
	ns.placeFrame(frame, ns.db.frames.casts)
	frame.bg = frame:CreateTexture(nil, "BACKGROUND")
	frame.bg:SetAllPoints()
	frame.bg:SetColorTexture(0, 0, 0, 0.5)
	frame.icon = frame:CreateTexture(nil, "ARTWORK")
	frame.icon:SetSize(40, 40)
	frame.icon:SetPoint("LEFT", 2, 0)
	frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	frame.name = frame:CreateFontString(nil, "OVERLAY")
	frame.name:SetFont(FONT, 16, "OUTLINE")
	frame.name:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 6, -2)
	frame.name:SetWidth(246)
	frame.name:SetJustifyH("LEFT")
	if frame.name.SetWordWrap then frame.name:SetWordWrap(false) end
	frame.target = frame:CreateFontString(nil, "OVERLAY")
	frame.target:SetFont(FONT, 12, "OUTLINE")
	frame.target:SetPoint("TOPLEFT", frame.name, "BOTTOMLEFT", 0, -2)
	frame.target:SetWidth(246)
	frame.target:SetJustifyH("LEFT")
	frame.target:SetTextColor(0.9, 0.9, 0.9)
	frame.bar = CreateFrame("StatusBar", nil, frame)
	frame.bar:SetPoint("BOTTOMLEFT", frame.icon, "BOTTOMRIGHT", 4, 0)
	frame.bar:SetPoint("BOTTOMRIGHT", -2, 2)
	frame.bar:SetHeight(5)
	frame.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
	frame.bar:SetStatusBarColor(1, 0.7, 0.1)
	frame.bar:SetMinMaxValues(0, 1)
	-- "ON YOU": en egen ram vars synlighet spelet sätter
	frame.you = CreateFrame("Frame", nil, frame)
	frame.you:SetSize(300, 30)
	frame.you:SetPoint("TOP", frame, "BOTTOM", 0, -4)
	frame.you.text = frame.you:CreateFontString(nil, "OVERLAY")
	frame.you.text:SetFont(FONT, 26, "OUTLINE")
	frame.you.text:SetPoint("CENTER")
	frame.you.text:SetTextColor(1, 0.15, 0.15)
	frame.you.text:SetText("ON YOU!")
	frame.you:SetAlpha(0)
	ns.makeMovable(frame, ns.db.frames.casts, "Svettraid: boss casts")
	frame:Hide()
end

-- Siktar enhetens cast (eller enheten själv) på dig? Svaret kan vara secret: det lämnas till spelet.
-- Ger true bara när svaret är läsbart och ja.
local function aimAtYou(region, unit)
	local ok, isMe = pcall(UnitIsUnit, unit .. "target", "player")
	if not ok or ns.isNil(isMe) then
		region:SetAlpha(0)
		return false
	end
	if ns.isSecret(isMe) then
		-- Spelets standardvärden (fullt synlig om sant, dold om falskt), som DBM gör i Forever
		if not (region.SetAlphaFromBoolean and pcall(region.SetAlphaFromBoolean, region, isMe)) then region:SetAlpha(0) end
		return false
	end
	region:SetAlpha(isMe and 1 or 0)
	return isMe == true
end
C.AimAtYou = aimAtYou

function C:Hide()
	showing = nil
	if frame and ns.char.locked then frame:Hide() end
	if frame then frame.you:SetAlpha(0) end
end

local function setSecret(fs, value, fmt)
	if ns.isNil(value) then fs:SetText("") return end
	if fmt and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, fmt, value) then return end
	if not pcall(fs.SetText, fs, value) then fs:SetText("") end
end

function C:Show(unit, spellID, channel)
	local now = GetTime()
	local name, icon
	if C_Spell then
		name = ns.raw(C_Spell.GetSpellName, spellID)
		icon = ns.raw(C_Spell.GetSpellTexture, spellID)
	end
	if ns.isNil(name) then
		-- Reserv: castens namn och ikon från enheten
		local info = channel and UnitChannelInfo or UnitCastingInfo
		if info then
			local ok, n, _, tex = pcall(info, unit)
			if ok then
				name = n
				if ns.isNil(icon) then icon = tex end
			end
		end
	end
	showing = { unit = unit, at = now, channel = channel }
	setSecret(frame.name, name)
	if not ns.has(name) then frame.name:SetText("Boss is casting") end
	if ns.isNil(icon) or not pcall(frame.icon.SetTexture, frame.icon, icon) then frame.icon:SetTexture(ns.QUESTION) end
	-- Castbaren: spelets duration-objekt driver den
	local fn = channel and UnitChannelDuration or UnitCastingDuration
	local set = false
	if fn and frame.bar.SetTimerDuration then
		local ok, d = pcall(fn, unit)
		if ok and not ns.isNil(d) then set = pcall(frame.bar.SetTimerDuration, frame.bar, d) end
	end
	if not set then frame.bar:SetValue(1) end
	self:Aim()
	frame:Show()
	-- Målet sätts ibland strax efter att casten börjat
	ns.after(0.25, function() if showing and showing.at == now then C:Aim() end end)
	ns.after(MAX_SHOW, function() if showing and showing.at == now then C:Hide() end end)
end

-- Vem siktar casten på? Namnet visas av spelet; "ON YOU" tänds av spelet.
function C:Aim()
	if not showing then return end
	local unit = showing.unit
	local target = UnitSpellTargetName and ns.raw(UnitSpellTargetName, unit) or nil
	if ns.isNil(target) then target = ns.raw(UnitName, unit .. "target") end
	setSecret(frame.target, target, "on %s")
	local tank = ns.role() == "tank" and not ns.db.onYou.targetTanks
	if tank then
		frame.you:SetAlpha(0)
	elseif aimAtYou(frame.you, unit) and not showing.alerted then
		-- Läsbart svar (utanför begränsade zoner): då går det att larma på riktigt
		showing.alerted = true
		ns.Alert:Banner({ key = "cast-you", title = "CAST ON YOU!", level = 3, icon = "Interface\\Icons\\Ability_Hunter_SniperShot",
			seconds = 3 })
	end
end

function C:OnCast(unit, spellID, channel)
	unit = ns.clean(unit)
	if not ns.isBossUnit(unit) then return end
	-- Signalerna först: de beror inte på om rutan visas
	if sig then
		if channel then self:TrackChannel(unit) else self:TrackStart(unit) end
	end
	if not cfg().on or not ns.allowed() then return end
	local now = GetTime()
	if showing and now - showing.at < SAME_CAST then return end
	self.seen = self.seen + 1
	-- Läsbart ID och en känd förmåga: förmågans egen varning
	local id = ns.clean(spellID)
	if type(id) == "number" then
		self.readable = self.readable + 1
		local hit = ns.Raids:BySpell(id)
		if hit and ns.Raids:Enabled(hit.boss, hit.ability) and ns.Raids:ForRole(hit.ability) then
			ns.Alert:Banner({ key = "ability-" .. hit.boss.key .. "-" .. hit.ability.key, title = hit.ability.name:upper(),
				sub = ns.Raids:Act(hit.ability), icon = ns.icon(id), level = math.min(2, hit.ability.level or 1), seconds = 5 })
		end
	end
	self:Show(unit, spellID, channel)
	if cfg().sound then ns.Sound:Play("info") end
	if cfg().speak then ns.Sound:Speak(ns.raw(C_Spell and C_Spell.GetSpellName, spellID), true) end
end

function C:OnStop(unit)
	unit = ns.clean(unit)
	if sig and sig.cast and ns.isBossUnit(unit) then sig.cast = nil end
	if showing and unit == showing.unit and GetTime() - showing.at > SAME_CAST then self:Hide() end
end

function C:State()
	return string.format("%d boss cast(s) seen this session, %d with a readable spell ID", self.seen, self.readable)
end

---------------------------------------------------------------------------------------------------
-- Signaler: det som syns på bossens castbar utan att spellen går att läsa
---------------------------------------------------------------------------------------------------
-- En signal syntes. Räknas högst en gång per s.gap sekunder (samma cast kommer för flera tokens och
-- börjar ibland om). Skickas vidare till timers, och visas om signalen har en text.
function C:Signal(s, unit)
	if not sig then return false end
	local now = GetTime()
	local last = sig.last[s.key]
	if s.gap and last and now - last < s.gap then return false end
	sig.last[s.key] = now
	self.signals = self.signals + 1
	self.lastSignal = s.key
	ns.fire("BOSS_SIGNAL", s.key, s, unit)
	if s.text and self:SignalShown(s) then
		ns.Alert:Banner({ key = "signal-" .. s.key, title = s.text, sub = s.tip, level = s.level or 1, icon = SIGNAL_ICON, seconds = 4 })
	end
	return true
end

-- Ska signalens varning visas? Inställningen, din roll, och förmågan den hör till (om du har stängt av den).
function C:SignalShown(s)
	if cfg().signals == false or not sig then return false end
	if not ns.Raids:ForRole(s) then return false end
	local a = ns.Raids:Ability(sig.boss, s.ability or s.key)
	if a and not ns.Raids:Enabled(sig.boss, a) then return false end
	return true
end

-- En cast börjar (inte en kanalisering)
function C:TrackStart(unit)
	local now = GetTime()
	if sig.out then
		-- Bossens första cast efter att den var omålbar: den är tillbaka
		sig.out = false
		for _, s in ipairs(sig.by["return"] or {}) do self:Signal(s, unit) end
	end
	-- Samma cast för en annan token, eller en START till för en cast som pågår
	if sig.cast and now - sig.cast <= STALE then return end
	sig.cast = now
	sig.castID = (sig.castID or 0) + 1
	sig.aimHas, sig.aimIsMe, sig.aimName = false, nil, nil
	-- Pågår den fortfarande om s.at sekunder är det den långa casten
	local id, state = sig.castID, sig
	for _, s in ipairs(sig.by.long or {}) do
		ns.after(s.at, function()
			if sig == state and sig.cast and sig.castID == id then C:Signal(s, unit) end
		end)
	end
end

-- Bossen börjar kanalisera
function C:TrackChannel(unit)
	sig.cast = nil
	for _, s in ipairs(sig.by.channel or {}) do self:Signal(s, unit) end
end

-- En cast blev klar (UNIT_SPELLCAST_SUCCEEDED kommer före UNIT_SPELLCAST_STOP): längden avgör vilken det var
function C:TrackDone(unit)
	if not (sig and sig.cast and sig.by.done) then return end
	unit = ns.clean(unit)
	if not ns.isBossUnit(unit) then return end
	local length = GetTime() - sig.cast
	sig.cast = nil
	for _, s in ipairs(sig.by.done) do
		if length >= s.min and length <= s.max and self:Signal(s, unit) and (s.dodge or s.feed) then self:Aimed(s, unit) end
	end
end

-- Bossen byter target under en cast: castens mål (visas bara, jämförs aldrig av addonet)
function C:TrackTarget(unit)
	if not (sig and sig.cast and sig.aims) then return end
	unit = ns.clean(unit)
	if not ns.isBossUnit(unit) then return end
	if GetTime() - sig.cast >= TARGET_WINDOW then return end
	local exists = ns.raw(UnitExists, unit .. "target")
	if not (ns.isSecret(exists) or exists == true) then return end
	local ok, isMe = pcall(UnitIsUnit, unit .. "target", "player")
	sig.aimHas = ok and not ns.isNil(isMe)
	sig.aimIsMe = isMe
	sig.aimName = ns.raw(UnitName, unit .. "target")
end

-- Bossen går inte längre att angripa (Gharalis när spöket kommer ut)
function C:TrackTargetable(unit)
	if not (sig and sig.by.untargetable) or sig.out then return end
	unit = ns.clean(unit)
	if type(unit) ~= "string" or ns.get(UnitLevel, unit) ~= -1 then return end
	local ok, can = pcall(UnitCanAttack, "player", unit)
	if not ok or ns.isSecret(can) or can then return end
	sig.out = true
	sig.cast = nil
	for _, s in ipairs(sig.by.untargetable) do self:Signal(s, unit) end
end

-- En cast som siktade på en spelare blev klar: texten tänds av spelet om målet var du, och namnet
-- skrivs i flödet. Målet är det bossen vände sig mot under casten; annars dess target nu.
function C:Aimed(s, unit)
	if not self:SignalShown(s) then return end
	local captured, has, isMe, name = sig.aimHas, sig.aimHas, sig.aimIsMe, sig.aimName
	if not captured then
		local ok, v = pcall(UnitIsUnit, unit .. "target", "player")
		has, isMe = ok and not ns.isNil(v), v
		name = ns.raw(UnitName, unit .. "target")
	end
	-- Syntes inget byte av target är "målet" bossens vanliga target: det säger inget till en tank
	local tank = ns.role() == "tank" and not ns.db.onYou.targetTanks
	if s.dodge and has and (captured or not tank) then ns.OnYou:Hold(s.dodge, isMe, HOLD) end
	if s.feed and ns.has(name) then
		ns.Alert:Banner({ key = "signal-" .. s.key .. "-on", title = name, fmt = s.feed, level = 0, icon = SIGNAL_ICON, sound = "none" })
	end
end

function C:BeginSignals(fight)
	self:EndSignals()
	local boss = fight and fight.boss
	if not (boss and boss.signals) then return end
	sig = { boss = boss, by = {}, last = {}, out = false }
	for _, s in ipairs(boss.signals) do
		sig.by[s.on] = sig.by[s.on] or {}
		table.insert(sig.by[s.on], s)
		if s.dodge or s.feed then sig.aims = true end
	end
	-- De här händelserna kommer för varje enhet i raiden: bara under fighter som behöver dem
	local function want(event)
		if not pcall(signalFrame.RegisterEvent, signalFrame, event) then C.missing[event] = true end
	end
	if sig.by.done then want("UNIT_SPELLCAST_SUCCEEDED") end
	if sig.aims then want("UNIT_TARGET") end
	if sig.by.untargetable then want("UNIT_TARGETABLE_CHANGED") end
end

function C:EndSignals()
	sig = nil
	if signalFrame then pcall(signalFrame.UnregisterAllEvents, signalFrame) end
end

function C:SignalState()
	local boss = ns.Encounter:Boss()
	local n = boss and boss.signals and #boss.signals or 0
	local missing = {}
	for event in pairs(self.missing) do table.insert(missing, event) end
	table.sort(missing)
	return string.format("%d signal(s) seen this session%s; this boss has %d%s%s%s", self.signals,
		self.lastSignal and (" (last: " .. self.lastSignal .. ")") or "", n, sig and sig.out and ", boss untargetable" or "",
		cfg().signals == false and ", their warnings are off" or "",
		#missing > 0 and (", events this client does not have: " .. table.concat(missing, ", ")) or "")
end

function C:Test()
	if not frame then return end
	showing = { unit = "player", at = GetTime() }
	frame.name:SetText("Test: Fixate")
	frame.icon:SetTexture("Interface\\Icons\\Ability_Hunter_SniperShot")
	frame.target:SetText("on you")
	frame.bar:SetValue(0.6)
	frame.you:SetAlpha(1)
	frame:Show()
	local at = showing.at
	ns.after(4, function() if showing and showing.at == at then C:Hide() end end)
end

function C:OnLogin()
	self:Build()
	-- Utan enhetsfilter: bossen kan synas som target, focus eller namnskylt
	local f = CreateFrame("Frame")
	f:SetScript("OnEvent", function(_, event, unit, _, spellID)
		local ok, err
		if event == "UNIT_SPELLCAST_START" then
			ok, err = pcall(C.OnCast, C, unit, spellID, false)
		elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
			ok, err = pcall(C.OnCast, C, unit, spellID, true)
		else
			ok, err = pcall(C.OnStop, C, unit)
		end
		if not ok then ns.report(err) end
	end)
	for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP",
		"UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED" }) do
		pcall(f.RegisterEvent, f, ev)
	end
	signalFrame = CreateFrame("Frame")
	signalFrame:SetScript("OnEvent", function(_, event, unit)
		local ok, err
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			ok, err = pcall(C.TrackDone, C, unit)
		elseif event == "UNIT_TARGET" then
			ok, err = pcall(C.TrackTarget, C, unit)
		else
			ok, err = pcall(C.TrackTargetable, C, unit)
		end
		if not ok then ns.report(err) end
	end)
	ns.listen("ENCOUNTER_BEGIN", function(fight) C:BeginSignals(fight) end)
	ns.listen("ENCOUNTER_OVER", function() C:EndSignals(); C:Hide() end)
	ns.listen("LOCK_CHANGED", function(locked)
		if not locked then
			frame.name:SetText("Boss casts")
			frame.target:SetText("Drag to move")
			frame.icon:SetTexture("Interface\\Icons\\Spell_Shadow_Possession")
			frame:Show()
		elseif not showing then
			frame:Hide()
		end
	end)
	ns.listen("FRAMES_CHANGED", function() ns.placeFrame(frame, ns.db.frames.casts) end)
end
