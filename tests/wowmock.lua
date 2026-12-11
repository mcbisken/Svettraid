-- Minimal WoW-klient-mock för att köra Svettraid i ren Lua 5.1 (lupa). Bara det addonet använder.
-- Inte en emulator. Widgets sparar tillstånd; en metod som inte finns i listan nedan ger fel, så att
-- felstavade metodnamn syns i testerna.
--
-- Secret-värden: MOCK.secret(v) ger ett objekt som addonet inte kan titta i (indexering, jämförelse
-- och sammanfogning ger fel, string.format tar det inte). Widgets och spelets funktioner tar emot det,
-- och testerna läser vad som hamnade där med MOCK.reveal.

MOCK = {
	time = 1000, combat = false, errors = {}, printed = {}, events = {}, timers = {}, tickers = {}, frames = {},
	units = { player = { name = "Tester", player = true } },
	group = 0, raid = false, leader = false, role = "NONE",
	instanceType = "none", instanceName = "Azeroth", instanceMap = 0,
	secretMode = false,        -- sammansatta enhetsjämförelser och bossens casts är secret (som i en raid)
	secretNames = false,       -- enheters namn är secret
	aurasSecret = false,       -- C_Secrets.ShouldAurasBeSecret
	containerTries = 0,        -- försök att skapa en AuraContainer
	addonResult = nil,         -- resultatkoden från SendAddonMessage (nil = 0, skickat)
	restricted = false,        -- en encounter pågår: spelet vägrar nya debuff-ljud
	noAuraSound = false,       -- klienten saknar AddAuraSound
	unknownEvents = {},        -- händelser som inte finns i klienten: RegisterEvent ger fel
	spells = {},               -- [id] = { name, icon }
	durability = {},           -- [slot] = { cur, max }
	logging = false,
	sounds = {},               -- spelade ljudfiler
	kits = {},                 -- spelade SOUNDKIT
	spoken = {},               -- upplästa texter
	auraSounds = {},           -- [id] = { trigger, info }
	auraSoundSeq = 0,
	privateAnchors = {},       -- [id] = args
	privateSeq = 0,
	warningAnchor = nil,
	containers = {},
	addonMsgs = {},            -- skickade addon-meddelanden
	chat = {},                 -- skickade chattmeddelanden
	countdowns = {},           -- DoCountdown-anrop
	prefixes = {},
	warningsShown = true,
	timeline = {},             -- [id] = { state, remaining }
	journal = {},              -- [kartans ID] = { instance = n, encounters = { { name, description, encounterID } } }
	encounterInProgress = true,
}

---------------------------------------------------------------------------------------------------
-- Secret
---------------------------------------------------------------------------------------------------
local hidden = setmetatable({}, { __mode = "k" })
local smeta = {
	__index = function() error("secret value indexed", 2) end,
	__newindex = function() error("secret value written", 2) end,
	__concat = function() error("secret value concatenated", 2) end,
	__lt = function() error("secret value compared", 2) end,
	__le = function() error("secret value compared", 2) end,
	__add = function() error("secret value in arithmetic", 2) end,
	__sub = function() error("secret value in arithmetic", 2) end,
	__len = function() error("secret value measured", 2) end,
	__call = function() error("secret value called", 2) end,
	__tostring = function() return "<secret>" end,
}
function MOCK.secret(v)
	local s = setmetatable({}, smeta)
	hidden[s] = { v }
	return s
end
function issecretvalue(v) return type(v) == "table" and hidden[v] ~= nil end
function MOCK.reveal(v)
	if issecretvalue(v) then return hidden[v][1] end
	return v
end
local reveal = MOCK.reveal

---------------------------------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------------------------------
local Widget = {}
local function noop() end
-- Metoder som finns i spelet och som mocken inte behöver göra något med
for _, name in ipairs({ "SetAllPoints", "SetFrameStrata", "SetFrameLevel", "SetColorTexture", "SetTexCoord", "SetBlendMode",
	"SetVertexColor", "SetFont", "SetFontObject", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetStatusBarTexture",
	"SetMinMaxValues", "SetMovable", "SetClampedToScreen", "EnableMouse", "EnableMouseWheel", "RegisterForDrag",
	"StartMoving", "StopMovingOrSizing", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetCheckedTexture",
	"SetHitRectInsets", "SetTextInsets", "SetAutoFocus", "ClearFocus", "SetFocus", "HighlightText", "SetMultiLine",
	"SetHideCountdownNumbers", "SetDrawEdge", "SetOwner", "AddLine", "SetDesaturated" }) do
	Widget[name] = noop
end

local wmeta = { __index = Widget }
local function newWidget(kind, name, parent)
	local w = setmetatable({ __kind = kind, __name = name, __parent = parent, __shown = true, __scripts = {}, __w = 0, __h = 0,
		__text = "", __points = {}, __alpha = 1, __scale = 1 }, wmeta)
	if kind ~= "Texture" and kind ~= "FontString" then table.insert(MOCK.frames, w) end
	return w
end

function Widget:SetScript(k, fn) self.__scripts[k] = fn end
function Widget:GetScript(k) return self.__scripts[k] end
function Widget:HookScript(k, fn)
	local old = self.__scripts[k]
	self.__scripts[k] = function(...)
		if old then old(...) end
		fn(...)
	end
end
function Widget:RegisterEvent(e)
	if MOCK.unknownEvents[e] then error("Attempt to register unknown event \"" .. tostring(e) .. "\"", 2) end
	MOCK.events[e] = MOCK.events[e] or {}
	MOCK.events[e][self] = true
end
function Widget:UnregisterEvent(e)
	if MOCK.events[e] then MOCK.events[e][self] = nil end
end
function Widget:UnregisterAllEvents()
	for _, set in pairs(MOCK.events) do set[self] = nil end
end
function Widget:IsEventRegistered(e) return MOCK.events[e] ~= nil and MOCK.events[e][self] == true end
function Widget:Show() self.__shown = true end
function Widget:Hide() self.__shown = false end
function Widget:SetShown(v)
	if issecretvalue(v) then error("SetShown does not take a secret value", 2) end
	self.__shown = v and true or false
end
function Widget:IsShown() return self.__shown end
function Widget:SetSize(w, h) self.__w, self.__h = w, h end
function Widget:SetWidth(w) self.__w = w end
function Widget:SetHeight(h) self.__h = h end
function Widget:GetWidth() return self.__w end
function Widget:GetHeight() return self.__h end
function Widget:SetPoint(...) table.insert(self.__points, { ... }) end
function Widget:ClearAllPoints() self.__points = {} end
function Widget:GetPoint() return "CENTER", UIParent, "CENTER", self.__x or 0, self.__y or 0 end
function Widget:SetScale(s) self.__scale = s end
function Widget:GetScale() return self.__scale end
function Widget:GetFrameLevel() return 1 end
function Widget:GetName() return self.__name end
function Widget:GetParent() return self.__parent end
function Widget:SetAlpha(a)
	if issecretvalue(a) then error("SetAlpha does not take a secret value", 2) end
	self.__alpha = a
end
function Widget:GetAlpha() return self.__alpha end
-- Spelet väljer alpha efter ett (kanske secret) sant/falskt
function Widget:SetAlphaFromBoolean(value, ifTrue, ifFalse)
	self.__alpha = reveal(value) and (ifTrue or 1) or (ifFalse or 0)
	self.__alphaSecret = issecretvalue(value)
end
function Widget:SetText(t)
	if t ~= nil and not issecretvalue(t) and type(t) ~= "string" and type(t) ~= "number" then
		error("SetText: bad argument (" .. type(t) .. ")", 2)
	end
	self.__text = t
end
function Widget:SetFormattedText(fmt, ...)
	local args, anySecret = { ... }, false
	for i = 1, select("#", ...) do
		if issecretvalue(args[i]) then anySecret = true; args[i] = reveal(args[i]) end
	end
	local s = string.format(fmt, unpack(args, 1, select("#", ...)))
	self.__text = anySecret and MOCK.secret(s) or s
end
function Widget:GetText() return self.__text end
function Widget:SetTextColor(r, g, b) self.__color = { r, g, b } end
function Widget:GetStringWidth() return #tostring(reveal(self.__text) or "") * 6 end
function Widget:GetStringHeight()
	local text = tostring(reveal(self.__text) or "")
	local width = (self.__w and self.__w > 0) and self.__w or 10000
	local lines = 0
	for line in (text .. "\n"):gmatch("(.-)\n") do lines = lines + math.max(1, math.ceil(#line * 6 / width)) end
	return lines * 12
end
function Widget:SetTexture(t)
	if t ~= nil and not issecretvalue(t) and type(t) ~= "string" and type(t) ~= "number" then
		error("SetTexture: bad argument (" .. type(t) .. ")", 2)
	end
	self.__texture = t
end
function Widget:SetStatusBarColor(r, g, b) self.__barColor = { r, g, b } end
function Widget:SetValue(v) self.__value = v end
function Widget:GetValue() return self.__value end
function Widget:SetTimerDuration(d) self.__duration = d end
function Widget:SetChecked(v) self.__checked = v and true or false end
function Widget:GetChecked() return self.__checked end
function Widget:SetScrollChild(c) self.__child = c end
function Widget:CreateTexture(name) return newWidget("Texture", name, self) end
function Widget:CreateFontString(name) return newWidget("FontString", name, self) end
function Widget:Click()
	if self.__kind == "CheckButton" then self.__checked = not self.__checked end
	local fn = self.__scripts.OnClick
	if fn then fn(self, "LeftButton", false) end
end

-- Spelets aura-container: sparar grupperna och bygger en knapp per grupp så att addonets initializeFrame körs
local Container = {}
for _, name in ipairs({ "SetFlowLayoutAxis", "SetFlowLayoutAnchorPoint", "SetFlowLayoutGrowthDirection", "SetFlowLayoutPadding",
	"SetFlowLayoutMaximumLineSize", "UpdateAllAuras" }) do
	Container[name] = noop
end
function Container:AddAuraGroup(key, filter, opts)
	self.__groups[key] = { filter = filter, opts = opts }
	if opts and opts.initializeFrame then
		local button = newWidget("AuraButton", nil, self)
		button.__set = {}
		for _, m in ipairs({ "SetIcon", "SetSpellName", "SetDurationText", "SetDurationCooldown" }) do
			button[m] = function(b, region) b.__set[m] = region end
		end
		self.__buttons[key] = button
		opts.initializeFrame(button)
	end
end
function Container:SetUnit(unit) self.__unit = unit end
function Container:SetAuraGroupCandidateFilters(key, filters)
	if not self.__groups[key] then error("no aura group '" .. tostring(key) .. "'", 2) end
	self.__groups[key].opts.candidateFilters = filters
end
function Container:SetAuraGroupLayout(key, layout)
	if not self.__groups[key] then error("no aura group '" .. tostring(key) .. "'", 2) end
	self.__groups[key].opts.layout = layout
end
function Container:GetAuraGroupFrameCount(key) return self.__buttons[key] and 1 or 0 end
function Container:GetAuraGroupFrame(key, index) return index == 1 and self.__buttons[key] or nil end
function Container:SetEnabled(on) self.__enabled = on and true or false end

function CreateFrame(kind, name, parent, template)
	if kind == "AuraContainer" then
		MOCK.containerTries = MOCK.containerTries + 1
		if MOCK.aurasSecret then error("Auras cannot be accessed when secret while tainted", 2) end
	end
	local w = newWidget(kind, name, parent)
	w.__template = template
	if kind == "AuraContainer" then
		w.__groups, w.__buttons = {}, {}
		for k, v in pairs(Container) do w[k] = v end
		table.insert(MOCK.containers, w)
	end
	if name then _G[name] = w end
	return w
end

UIParent = newWidget("Frame", "UIParent")
GameTooltip = newWidget("GameTooltip", "GameTooltip")
UISpecialFrames = {}
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
ChatFontNormal = "ChatFontNormal"
BackdropTemplateMixin = {}
AnchorUtil = { FlowLayoutAxis = { Horizontal = 1, Vertical = 2 } }
LE_PARTY_CATEGORY_INSTANCE = 2
SOUNDKIT = { RAID_WARNING = 8959, U_CHAT_SCROLL_BUTTON = 1115 }
Enum = {
	UnitAuraSoundTrigger = { Added = 0, ApplicationsIncreased = 1, Removed = 2 },
	AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
	EncounterTimelineEventState = { Active = 0, Paused = 1, Finished = 2, Canceled = 3 },
	TtsVoiceType = { Standard = 0, Alternate = 1 },
}

---------------------------------------------------------------------------------------------------
-- Grundfunktioner
---------------------------------------------------------------------------------------------------
function Mixin(t, m) for k, v in pairs(m) do t[k] = v end return t end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
local realPrint = print
function print(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
	table.insert(MOCK.printed, table.concat(parts, " "))
end
MOCK.realPrint = realPrint
function geterrorhandler() return function(err) table.insert(MOCK.errors, tostring(err)) end end
function GetTime() return MOCK.time end
function InCombatLockdown() return MOCK.combat end
function GetBuildInfo() return "1.60.1", "71346", "Dec 9 2026", 16001 end
function PlaySound(kit) table.insert(MOCK.kits, kit) return true end
function PlaySoundFile(path, channel)
	table.insert(MOCK.sounds, path)
	return true
end
function LoggingCombat(on)
	if on == nil then return MOCK.logging end
	MOCK.logging = on and true or false
	return MOCK.logging
end

-- Timers
C_Timer = {}
function C_Timer.After(seconds, fn) table.insert(MOCK.timers, { at = MOCK.time + seconds, fn = fn }) end
function C_Timer.NewTicker(interval, fn)
	local t = { interval = interval, next = MOCK.time + interval, fn = fn }
	table.insert(MOCK.tickers, t)
	return t
end

local function step(dt)
	MOCK.time = MOCK.time + dt
	-- Engångstimers som har förfallit (nya som läggs till under tiden körs i nästa steg)
	local due, keep = {}, {}
	for _, t in ipairs(MOCK.timers) do
		if t.at <= MOCK.time + 1e-9 then table.insert(due, t) else table.insert(keep, t) end
	end
	MOCK.timers = keep
	table.sort(due, function(a, b) return a.at < b.at end)
	for _, t in ipairs(due) do t.fn() end
	for _, t in ipairs(MOCK.tickers) do
		while t.next <= MOCK.time + 1e-9 do
			t.next = t.next + t.interval
			t.fn()
		end
	end
	for _, f in ipairs(MOCK.frames) do
		local fn = f.__scripts.OnUpdate
		if fn and f.__shown then fn(f, dt) end
	end
end

-- Låt tiden gå: timers, tickers och OnUpdate körs i steg om 0,05 s
function MOCK.tick(seconds)
	local n = math.floor(seconds / 0.05 + 0.5)
	for _ = 1, math.max(1, n) do step(0.05) end
end

function MOCK.fire(event, ...)
	local set = MOCK.events[event]
	if not set then return end
	local list = {}
	for frame in pairs(set) do table.insert(list, frame) end
	for _, frame in ipairs(list) do
		local fn = frame.__scripts.OnEvent
		if fn then fn(frame, event, ...) end
	end
end

---------------------------------------------------------------------------------------------------
-- Enheter
---------------------------------------------------------------------------------------------------
-- MOCK.units[token] = { name, hostile, level, dead, player, target = token, cast = { name, icon }, channel = {...},
--                       spellTarget = namn }
local function U(token)
	if type(token) ~= "string" then return nil end
	local u = MOCK.units[token]
	if u then return u end
	local base = token:match("^(.+)target$")
	if base then
		local b = U(base)
		if b and b.target then return U(b.target) end
	end
	return nil
end
local function compound(token) return token ~= "target" and token:find("target$") ~= nil end

function UnitExists(unit) return U(unit) ~= nil end
function UnitName(unit)
	local u = U(unit)
	if not u then return nil end
	if MOCK.secretNames and not u.player then return MOCK.secret(u.name) end
	return u.name
end
function UnitCanAttack(_, unit) local u = U(unit); return u and u.hostile or false end
function UnitLevel(unit) local u = U(unit); return u and u.level or 0 end
function UnitIsDeadOrGhost(unit) local u = U(unit); return u and u.dead or false end
-- I strid: enhetens eget fält (combat) om det är satt, annars som spelaren
function UnitAffectingCombat(unit)
	local u = U(unit)
	if not u then return false end
	if u.combat ~= nil then return u.combat end
	return MOCK.combat
end
function UnitIsDead(unit) return UnitIsDeadOrGhost(unit) end
function UnitIsPlayer(unit) local u = U(unit); return u and u.player or false end
function UnitIsConnected(unit) local u = U(unit); return u ~= nil and u.offline ~= true end
function UnitIsUnit(a, b)
	local ua, ub = U(a), U(b)
	local same = ua ~= nil and ua == ub
	if MOCK.secretMode and (compound(a) or compound(b)) then return MOCK.secret(same) end
	return same
end
function UnitGroupRolesAssigned() return MOCK.role end
function UnitIsGroupLeader() return MOCK.leader end
function UnitIsGroupAssistant() return false end
function UnitCastingInfo(unit)
	local u = U(unit)
	if not (u and u.cast) then return nil end
	if MOCK.secretMode then return MOCK.secret(u.cast.name), nil, MOCK.secret(u.cast.icon) end
	return u.cast.name, nil, u.cast.icon
end
function UnitChannelInfo(unit)
	local u = U(unit)
	if not (u and u.channel) then return nil end
	if MOCK.secretMode then return MOCK.secret(u.channel.name), nil, MOCK.secret(u.channel.icon) end
	return u.channel.name, nil, u.channel.icon
end
function UnitCastingDuration(unit) local u = U(unit); return u and u.cast and { cast = true } or nil end
function UnitChannelDuration(unit) local u = U(unit); return u and u.channel and { channel = true } or nil end
function UnitSpellTargetName(unit)
	local u = U(unit)
	if not (u and u.spellTarget) then return nil end
	return MOCK.secretMode and MOCK.secret(u.spellTarget) or u.spellTarget
end
function GetNumGroupMembers() return MOCK.group end
function IsInRaid() return MOCK.raid end
function IsInGroup(category)
	if category == LE_PARTY_CATEGORY_INSTANCE then return MOCK.instanceGroup == true end
	return MOCK.group > 0
end
function IsInInstance() return MOCK.instanceType ~= "none", MOCK.instanceType end
function GetInstanceInfo()
	return MOCK.instanceName, MOCK.instanceType, 242, "Normal", 20, 0, false, MOCK.instanceMap, 20
end
function GetInventoryItemDurability(slot)
	local d = MOCK.durability[slot]
	if d then return d[1], d[2] end
	return nil
end

---------------------------------------------------------------------------------------------------
-- C_-namnrymder
---------------------------------------------------------------------------------------------------
C_AddOns = {}
function C_AddOns.GetAddOnMetadata(_, field) if field == "Version" then return MOCK.version or "0.0.0" end end
function C_AddOns.IsAddOnLoaded() return true end
function C_AddOns.LoadAddOn() return true end

C_Spell = {}
function C_Spell.GetSpellName(id)
	local s = MOCK.spells[reveal(id)]
	if not s then return nil end
	return issecretvalue(id) and MOCK.secret(s.name) or s.name
end
function C_Spell.GetSpellTexture(id)
	local s = MOCK.spells[reveal(id)]
	if not s then return nil end
	return issecretvalue(id) and MOCK.secret(s.icon) or s.icon
end

C_VoiceChat = {}
function C_VoiceChat.GetTtsVoices() return { { voiceID = 0, name = "Test voice" } } end
function C_VoiceChat.SpeakText(voiceID, text, rate, volume, overlap)
	if type(voiceID) ~= "number" then error("SpeakText: voiceID", 2) end
	table.insert(MOCK.spoken, text)
end
C_TTSSettings = {}
function C_TTSSettings.GetVoiceOptionID() return 0 end

C_UnitAuras = {}
function C_UnitAuras.AddAuraSound(trigger, info)
	if MOCK.restricted then return nil end
	if type(info) ~= "table" or type(info.spellID) ~= "number" or type(info.unitToken) ~= "string" then
		error("AddAuraSound: bad sound info", 2)
	end
	if info.throttleSeconds and (info.throttleSeconds < 0 or info.throttleSeconds > 5) then return nil end
	MOCK.auraSoundSeq = MOCK.auraSoundSeq + 1
	MOCK.auraSounds[MOCK.auraSoundSeq] = { trigger = trigger, info = info }
	return MOCK.auraSoundSeq
end
function C_UnitAuras.RemoveAuraSound(id) MOCK.auraSounds[id] = nil end
function C_UnitAuras.AddPrivateAuraAnchor(args)
	if type(args) ~= "table" or type(args.unitToken) ~= "string" or type(args.auraIndex) ~= "number" or not args.parent then
		error("AddPrivateAuraAnchor: bad args", 2)
	end
	MOCK.privateSeq = MOCK.privateSeq + 1
	MOCK.privateAnchors[MOCK.privateSeq] = args
	return MOCK.privateSeq
end
function C_UnitAuras.RemovePrivateAuraAnchor(id) MOCK.privateAnchors[id] = nil end
function C_UnitAuras.SetPrivateWarningTextAnchor(parent, anchor) MOCK.warningAnchor = { parent = parent, anchor = anchor } end

-- Antal registrerade debuff-ljud, och det för ett visst spell-ID
function MOCK.auraSoundCount()
	local n = 0
	for _ in pairs(MOCK.auraSounds) do n = n + 1 end
	return n
end
function MOCK.auraSoundFor(spellID)
	for _, s in pairs(MOCK.auraSounds) do
		if s.info.spellID == spellID then return s end
	end
	return nil
end
function MOCK.privateCount()
	local n = 0
	for _ in pairs(MOCK.privateAnchors) do n = n + 1 end
	return n
end

C_RestrictedActions = {}
function C_RestrictedActions.IsAddOnRestrictionActive(kind) return kind == 1 and MOCK.restricted or false end

C_Secrets = {}
function C_Secrets.ShouldAurasBeSecret() return MOCK.aurasSecret end

C_ChatInfo = {}
function C_ChatInfo.RegisterAddonMessagePrefix(prefix) MOCK.prefixes[prefix] = true return 0 end
function C_ChatInfo.SendAddonMessage(prefix, msg, chan)
	if not MOCK.prefixes[prefix] then error("prefix not registered", 2) end
	if (MOCK.addonResult or 0) ~= 0 then return MOCK.addonResult end
	table.insert(MOCK.addonMsgs, { prefix = prefix, msg = msg, chan = chan })
	return 0
end
function C_ChatInfo.SendChatMessage(msg, chan)
	if #msg > 255 then error("chat message too long", 2) end
	table.insert(MOCK.chat, { msg = msg, chan = chan })
end

C_PartyInfo = {}
function C_PartyInfo.DoCountdown(seconds)
	table.insert(MOCK.countdowns, seconds)
	return true
end

C_EncounterWarnings = {}
function C_EncounterWarnings.IsFeatureAvailable() return false end
function C_EncounterWarnings.GetWarningsShown() return MOCK.warningsShown end
function C_EncounterWarnings.SetWarningsShown(v) MOCK.warningsShown = v end

C_EncounterTimeline = {}
function C_EncounterTimeline.IsFeatureAvailable() return false end
function C_EncounterTimeline.GetEventTimeRemaining(id) local e = MOCK.timeline[id]; return e and e.remaining or nil end
function C_EncounterTimeline.GetEventState(id) local e = MOCK.timeline[id]; return e and e.state or nil end

C_InstanceEncounter = {}
function C_InstanceEncounter.IsEncounterInProgress() return MOCK.encounterInProgress end

C_EncounterJournal = {}
function C_EncounterJournal.GetInstanceForGameMap(map) local j = MOCK.journal[map]; return j and j.instance or nil end
function EJ_GetEncounterInfoByIndex(i, instance)
	for _, j in pairs(MOCK.journal) do
		if j.instance == instance then
			local e = j.encounters[i]
			if not e then return nil end
			return e.name, e.description, 1000 + i, 2000 + i, "link", instance, e.encounterID, 1
		end
	end
	return nil
end

---------------------------------------------------------------------------------------------------
-- Testhjälp
---------------------------------------------------------------------------------------------------
local results = { pass = 0, fail = 0, lines = {} }
local current
function CHECK(cond, msg)
	if cond then results.pass = results.pass + 1 return true end
	results.fail = results.fail + 1
	table.insert(results.lines, "  FAIL [" .. tostring(current) .. "] " .. tostring(msg))
	return false
end
function EQ(got, want, msg)
	return CHECK(got == want, tostring(msg) .. ": got " .. tostring(got) .. ", want " .. tostring(want))
end
function TEST(name, fn)
	current = name
	local before = #MOCK.errors
	local ok, err = pcall(fn)
	if not ok then
		results.fail = results.fail + 1
		table.insert(results.lines, "  ERROR [" .. name .. "] " .. tostring(err))
	end
	for i = before + 1, #MOCK.errors do
		results.fail = results.fail + 1
		table.insert(results.lines, "  ADDON ERROR [" .. name .. "] " .. MOCK.errors[i])
	end
	MOCK.errors = {}
	table.insert(results.lines, (ok and "ok   " or "FAIL ") .. name)
end
function FINISH()
	table.insert(results.lines, string.format("%d checks passed, %d failed", results.pass, results.fail))
	RESULTS = results
end
