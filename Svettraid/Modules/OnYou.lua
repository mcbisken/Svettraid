-- "På dig": det som siktar på just dig under en fight. Fyra vägar, alla sådana att spelet gör jobbet,
-- eftersom addons inte får läsa debuffar eller bossens target i en raid:
--
--   1. Ljud när en viss debuff landar på dig (C_UnitAuras.AddAuraSound, som DBM och BigWigs gör i
--      Forever). Spelet spelar filen självt, även i strid; addonet får aldrig veta att det hände.
--      En röst säger vad det är ("Fixate on you. Run.") eller ett larm, efter inställningen.
--      Registreras per raid, utanför en encounter (spelet vägrar annars).
--   2. Privata auror (Khalith's Fixate är en sådan): spelet ritar ikonen i Svettraids ruta.
--   3. Boss-debuffar på dig: spelets aura-container ritar ikon, namn och tid bredvid karaktären.
--   4. Bossen har dig som target: texten tänds av spelet (SetAlphaFromBoolean), utan ljud. Bossen måste
--      vara ditt target/focus eller ha en namnskylt. På samma sätt tänds en text när en cast som känns
--      igen på sin längd siktade på dig (Snowlder Toss, se Modules/Casts.lua).

local _, ns = ...
local OY = ns.module("OnYou")

local MEDIA = "Interface\\AddOns\\Svettraid\\Media\\"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SLOTS = 6            -- så många bossenheter bevakas samtidigt
local PRIVATE = 2          -- privata auror som ritas

-- Röster (filerna görs av tools/make_svettraid_sounds.py): nyckel -> fil och vad som sägs
OY.VOICES = {
	fixate = { file = "V_Fixate.ogg", say = "Fixate on you. Run." },
	runout = { file = "V_RunOut.ogg", say = "On you. Run out." },
	bomb = { file = "V_Bomb.ogg", say = "Bomb on you. Run out." },
	edge = { file = "V_Edge.ogg", say = "On you. Go to the edge." },
	water = { file = "V_Water.ogg", say = "On you. Into the water." },
	curse = { file = "V_Curse.ogg", say = "Curse on you." },
	marked = { file = "V_Marked.ogg", say = "You are marked." },
	away = { file = "V_Away.ogg", say = "On you. Keep away from others." },
	trapped = { file = "V_Trapped.ogg", say = "You are trapped." },
	move = { file = "V_Move.ogg", say = "Move." },
}
OY.VOICE_ORDER = { "fixate", "runout", "bomb", "edge", "water", "curse", "marked", "away", "trapped", "move" }

local anchor               -- ramen bredvid karaktären (privata auror, boss-debuffar, target-texten)
local labels = {}          -- target-texten, en per bevakad enhet (alla på samma plats)
local hold                 -- texten för en cast som siktade på någon, ovanför rutan
OY.labels = labels
local plates = {}          -- namnskyltar som finns just nu
local regs = {}            -- registrerade ljud hos spelet
local soundsPending = true
local soundState = "not set up"
local soundsFor            -- raiden ljuden gäller ("all" = alla)
local privateIDs = {}
local privateState = "not set up"
local container, containerState, buildTries = nil, "not set up", 0
local lastTargetAlarm = -100

local function cfg() return ns.db.onYou end

---------------------------------------------------------------------------------------------------
-- 1. Ljud när en debuff landar på dig
---------------------------------------------------------------------------------------------------
-- Är en encounter igång så att spelet vägrar nya registreringar?
local function restricted()
	local R = C_RestrictedActions
	if R and R.IsAddOnRestrictionActive then
		local kind = Enum and Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Encounter or 1
		local v = ns.raw(R.IsAddOnRestrictionActive, kind)
		if ns.isSecret(v) or v == true then return true end
	end
	return ns.Encounter:InEncounter() == true
end

-- Ljudfilen för en förmåga efter inställningen (nil = inget ljud)
function OY:SoundFile(ability)
	local mode = cfg().sound or "voice"
	if mode == "off" then return nil end
	local v = mode == "voice" and OY.VOICES[ability.voice or "runout"]
	if v then return MEDIA .. v.file end
	return ns.Sound:Path("alarm")
end

-- Förmågorna som ska ha ljud nu: de i raiden du står i, eller alla om raiden är okänd
function OY:Wanted()
	local out = {}
	local here = ns.Encounter:Raid()
	for _, raid in ipairs(ns.Raids:All()) do
		if not here or here == raid then
			for _, boss in ipairs(raid.bosses) do
				for _, a in ipairs(boss.abilities) do
					if a.you and ns.Raids:Enabled(boss, a) then table.insert(out, { boss = boss, ability = a }) end
				end
			end
		end
	end
	return out, here
end

function OY:SetupSounds()
	if restricted() then
		soundsPending = true
		return false
	end
	soundsPending = false
	local U = C_UnitAuras
	if U and U.RemoveAuraSound then
		for _, reg in ipairs(regs) do pcall(U.RemoveAuraSound, reg) end
	end
	regs = {}
	local trigger = Enum and Enum.UnitAuraSoundTrigger and Enum.UnitAuraSoundTrigger.Added
	if not (U and U.AddAuraSound) or trigger == nil then
		soundState = "this client cannot play a sound for a debuff (no AddAuraSound)"
		return true
	end
	local wanted, here = self:Wanted()
	soundsFor = here and here.key or "all"
	local asked, seen = 0, {}
	for _, w in ipairs(wanted) do
		local file = self:SoundFile(w.ability)
		if file then
			for _, id in ipairs(ns.Raids:IDs(w.ability)) do
				if not seen[id] then
					seen[id] = true
					asked = asked + 1
					local ok, reg = pcall(U.AddAuraSound, trigger,
						{ unitToken = "player", spellID = id, soundFileName = file, outputChannel = "Master", throttleSeconds = 3 })
					if ok and reg then table.insert(regs, reg) end
				end
			end
		end
	end
	soundState = string.format("%d of %d debuff sound(s) registered with the game (%s)", #regs, asked,
		here and here.name or "all raids")
	return true
end

function OY:SoundsChanged()
	soundsPending = true
	self:SetupSounds()
end

function OY:SoundCount() return #regs end
function OY:SoundState() return soundsPending and (soundState .. ", waiting for the encounter to end") or soundState end

-- Provlyssna en röst eller larmet
function OY:PlayVoice(key)
	local v = OY.VOICES[key]
	if v and PlaySoundFile then
		local ok, will = pcall(PlaySoundFile, MEDIA .. v.file, "Master")
		if ok and will ~= false then return true end
	end
	return ns.Sound:Play("alarm", true)
end

---------------------------------------------------------------------------------------------------
-- 2. Privata auror
---------------------------------------------------------------------------------------------------
function OY:SetupPrivate()
	local U = C_UnitAuras
	if U and U.RemovePrivateAuraAnchor then
		for _, id in ipairs(privateIDs) do pcall(U.RemovePrivateAuraAnchor, id) end
	end
	privateIDs = {}
	if not cfg().private then privateState = "off" return end
	if not (U and U.AddPrivateAuraAnchor) then privateState = "this client has no private aura anchors" return end
	local size = cfg().size or 56
	for i = 1, PRIVATE do
		local ok, id = pcall(U.AddPrivateAuraAnchor, {
			unitToken = "player", auraIndex = i, parent = anchor,
			showCooldownFrame = true, showCountdownNumbers = true,
			iconInfo = { iconWidth = size, iconHeight = size,
				iconAnchor = { point = "TOP", relativeTo = anchor, relativePoint = "TOP", offsetX = (i - 1.5) * (size + 8), offsetY = -34 } },
		})
		if ok and id then table.insert(privateIDs, id) end
	end
	-- Spelets egen varningstext för privata auror hamnar under ikonerna
	if U.SetPrivateWarningTextAnchor then
		pcall(U.SetPrivateWarningTextAnchor, anchor,
			{ point = "TOP", relativeTo = anchor, relativePoint = "TOP", offsetX = 0, offsetY = -(34 + size + 6) })
	end
	privateState = #privateIDs .. " private aura icon(s) drawn by the game"
end

function OY:PrivateState() return privateState end

---------------------------------------------------------------------------------------------------
-- 3. Boss-debuffar på dig (spelets aura-container)
---------------------------------------------------------------------------------------------------
-- Debuffar som inte hör till en fight (samma lista som BigWigs använder i Forever)
local NOT_BOSS = {
	[26013] = true, [71041] = true, [206151] = true, [1313593] = true,                             -- Deserter m.fl.
	[57723] = true, [57724] = true, [80354] = true, [95809] = true, [160455] = true, [264689] = true, -- Exhaustion/Sated
	[124255] = true,                                                                                -- Stagger
}

-- "all" = allt som inte kommer från en spelare (som BigWigs); "boss" = bara det spelet märker som boss-aura
local function debuffFilters()
	if cfg().debuffFilter == "boss" then return { isBossAura = true } end
	return { isFromPlayerOrPlayerPet = false, excludeSpellIDs = NOT_BOSS }
end

-- Är auror secret just nu (i strid i en raid)?
local function aurasSecret()
	if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
	local v = ns.raw(C_Secrets.ShouldAurasBeSecret)
	return ns.isSecret(v) or v == true
end

local function debuffLayout(size)
	return { elementWidth = size + 80, elementHeight = size + 34, elementSpacing = 10 }
end

local function sizeButton(button, size)
	button:SetSize(size, size + 34)
	if button.srIcon then button.srIcon:SetSize(size, size) end
	if button.srName then button.srName:SetWidth(size + 80) end
end

local function initButton(button, size)
	pcall(button.EnableMouse, button, false)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOP")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	pcall(button.SetIcon, button, icon)
	button.srIcon = icon
	local name = button:CreateFontString(nil, "OVERLAY")
	name:SetFont(FONT, 15, "OUTLINE")
	name:SetPoint("TOP", icon, "BOTTOM", 0, -2)
	name:SetTextColor(1, 0.25, 0.2)
	if name.SetWordWrap then name:SetWordWrap(false) end
	pcall(button.SetSpellName, button, name)
	button.srName = name
	-- Tiden ritas ovanpå nedräkningens svep: texten hör till cooldown-ramen (som BigWigs gör)
	local holder = button
	local ok, cd = pcall(CreateFrame, "Cooldown", nil, button, "CooldownFrameTemplate")
	if ok and cd then
		cd:SetAllPoints(icon)
		pcall(cd.SetHideCountdownNumbers, cd, true)
		pcall(cd.SetDrawEdge, cd, false)
		if pcall(button.SetDurationCooldown, button, cd) then holder = cd else cd:Hide() end
	end
	local time = holder:CreateFontString(nil, "OVERLAY")
	time:SetFont(FONT, 18, "OUTLINE")
	time:SetPoint("CENTER", icon, "CENTER")
	pcall(button.SetDurationText, button, time)
	sizeButton(button, size)
end

-- Stäng av raden och glöm den, så att nästa SetupDebuffs bygger en ny (ramen blir kvar i spelet: bara
-- för felsökning och testerna).
function OY:DropContainer()
	if container then
		pcall(container.SetEnabled, container, false)
		pcall(container.Hide, container)
	end
	container, buildTries = nil, 0
end

-- Raden byggs en gång och ställs sedan om på plats: en container som slängs går inte att återvinna
-- (Blizzard_CustomAuraContainer). Den är bara påslagen i raid-instanser.
function OY:SetupDebuffs()
	local want = cfg().debuffs and ns.inRaidInstance() and true or false
	local size = cfg().size or 56
	local filter = cfg().debuffFilter == "boss" and "boss" or "all"
	if not container then
		if not cfg().debuffs then
			containerState = "off"
			return true
		end
		-- Byggs så tidigt som möjligt (redan vid inloggningen, som BigWigs gör), och inte i strid. Där auror
		-- är secret görs bara ett par försök: varje misslyckat försök lämnar en ram efter sig.
		if ns.inCombat() then
			containerState = "built when combat ends"
			return true
		end
		if buildTries >= (aurasSecret() and 2 or 5) then return true end
		-- Vågrät rad (0 = vågrätt, som BigWigs anger det i Forever)
		local axis = (AnchorUtil and AnchorUtil.FlowLayoutAxis and AnchorUtil.FlowLayoutAxis.Horizontal) or 0
		if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn and not ns.get(C_AddOns.IsAddOnLoaded, "Blizzard_AuraContainer") then
			pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
		end
		local built
		local ok, err = pcall(function()
			local c = CreateFrame("AuraContainer", "SvettraidDebuffs", UIParent, "CustomAuraContainerTemplate")
			built = c
			c.srSize, c.srFilter = size, filter
			c:SetSize(3 * (size + 90), size + 34)
			c:SetPoint("TOP", anchor, "BOTTOM", 0, -6)
			pcall(c.SetFrameStrata, c, "HIGH")
			pcall(c.EnableMouse, c, false)
			-- Layouten är inte livsviktig: var för sig, så att raden byggs även om en av dem saknas
			pcall(c.SetFlowLayoutAxis, c, axis)
			pcall(c.SetFlowLayoutAnchorPoint, c, "TOPLEFT")
			pcall(c.SetFlowLayoutGrowthDirection, c, 1, -1)
			pcall(c.SetFlowLayoutMaximumLineSize, c, 3 * (size + 90))
			c:AddAuraGroup("boss", "HARMFUL", {
				maxFrameCount = 3,
				candidateFilters = debuffFilters(),
				layout = debuffLayout(size),
				initializeFrame = function(button)
					local ok2, e2 = pcall(initButton, button, cfg().size or 56)
					if not ok2 then ns.report("boss debuff button: " .. tostring(e2)) end
				end,
			})
			c:SetUnit("player")
		end)
		if not ok then
			buildTries = buildTries + 1
			if built then pcall(built.SetEnabled, built, false); pcall(built.Hide, built) end
			containerState = "could not be built (try " .. buildTries .. "): " .. tostring(err)
			return true
		end
		container = built
	end
	local c = container
	if c.srFilter ~= filter then
		if c.SetAuraGroupCandidateFilters and pcall(c.SetAuraGroupCandidateFilters, c, "boss", debuffFilters()) then c.srFilter = filter end
	end
	if c.srSize ~= size then
		local all = true
		pcall(c.SetSize, c, 3 * (size + 90), size + 34)
		pcall(c.SetFlowLayoutMaximumLineSize, c, 3 * (size + 90))
		-- Knapparna som redan finns. De kan vara låsta av spelet under en fight: då görs det om efter striden.
		local okCount, count = pcall(c.GetAuraGroupFrameCount, c, "boss")
		if okCount and type(count) == "number" then
			for i = 1, count do
				local okB, button = pcall(c.GetAuraGroupFrame, c, "boss", i)
				if not (okB and button and pcall(sizeButton, button, size)) then all = false end
			end
		end
		c.srSize = all and size or nil
		if c.SetAuraGroupLayout then pcall(c.SetAuraGroupLayout, c, "boss", debuffLayout(size)) end
	end
	pcall(c.SetEnabled, c, want)
	if want then
		pcall(c.Show, c)
		pcall(c.UpdateAllAuras, c)
		containerState = "active (drawn by the game), " .. (filter == "boss" and "boss debuffs only" or "everything not cast by a player")
	else
		pcall(c.Hide, c)
		containerState = cfg().debuffs and "ready, shown in raid instances" or "off"
	end
	return true
end

function OY:DebuffState() return containerState end

---------------------------------------------------------------------------------------------------
-- 4. Bossen har dig som target
---------------------------------------------------------------------------------------------------
local CANDIDATES = { "boss1", "boss2", "boss3", "boss4", "boss5", "target", "focus" }

-- Bossenheter som går att bevaka just nu (samma boss kan komma flera gånger: det gör inget)
function OY:BossUnits()
	local out = {}
	local boss = ns.Encounter:Boss()
	local from = boss and boss.targetFrom
	local function ok(unit)
		if not ns.isBossUnit(unit) then return false end
		if from then
			-- Flera bossar i fighten: bara den som jagar (när namnet går att läsa)
			local name = ns.get(UnitName, unit)
			if type(name) == "string" and not name:lower():find(from, 1, true) then return false end
		end
		return true
	end
	for _, unit in ipairs(CANDIDATES) do
		if #out < SLOTS and ns.get(UnitExists, unit) == true and ok(unit) then table.insert(out, unit) end
	end
	for unit in pairs(plates) do
		if #out >= SLOTS then break end
		if ok(unit) then table.insert(out, unit) end
	end
	return out
end

function OY:TargetText()
	local boss = ns.Encounter:Boss()
	return boss and boss.target or "BOSS IS TARGETING YOU"
end

local watching = false
function OY:UpdateTarget()
	local fight = ns.Encounter:Current()
	local on = cfg().target and fight ~= nil and ns.allowed()
		and (ns.role() ~= "tank" or cfg().targetTanks)
	if not on then
		if watching then
			watching = false
			for i = 1, SLOTS do labels[i]:SetAlpha(0) end
		end
		return
	end
	if not watching then
		watching = true
		local text = self:TargetText()
		for i = 1, SLOTS do labels[i].text:SetText(text) end
	end
	local units = self:BossUnits()
	local readableYes = false
	for i = 1, SLOTS do
		local unit = units[i]
		if unit then
			if ns.Casts.AimAtYou(labels[i], unit) then readableYes = true end
		else
			labels[i]:SetAlpha(0)
		end
	end
	-- Läsbart svar (utanför begränsade zoner): larma på riktigt, högst var 8:e sekund
	if readableYes and GetTime() - lastTargetAlarm > 8 then
		lastTargetAlarm = GetTime()
		ns.Alert:Banner({ key = "target-you", title = self:TargetText(), level = 3, seconds = 3,
			icon = "Interface\\Icons\\Ability_Hunter_SniperShot" })
	end
end

function OY:Watched() return #self:BossUnits() end

-- En cast siktade på en spelare: texten tänds om det var du och står kvar i seconds sekunder.
-- isMe får vara secret: då avgör spelet (SetAlphaFromBoolean) och addonet får aldrig veta svaret,
-- så det kan inte låta. Är svaret läsbart och ja larmas det på riktigt.
function OY:Hold(text, isMe, seconds)
	if not hold or not ns.allowed() or ns.isNil(isMe) then return false end
	hold.text:SetText(text)
	local mine = false
	if ns.isSecret(isMe) then
		if not (hold.SetAlphaFromBoolean and pcall(hold.SetAlphaFromBoolean, hold, isMe)) then hold:SetAlpha(0) end
	else
		mine = isMe == true
		hold:SetAlpha(mine and 1 or 0)
	end
	local at = GetTime()
	hold.at = at
	ns.after(seconds or 2.5, function() if hold.at == at then hold:SetAlpha(0) end end)
	if mine then
		ns.Alert:Banner({ key = "hold-you", title = text, level = 3, seconds = 3, icon = "Interface\\Icons\\Ability_Hunter_SniperShot" })
	end
	return true
end

---------------------------------------------------------------------------------------------------
function OY:Build()
	anchor = CreateFrame("Frame", "SvettraidOnYou", UIParent)
	anchor:SetSize(360, 34 + (cfg().size or 56))
	anchor:SetFrameStrata("HIGH")
	ns.placeFrame(anchor, ns.db.frames.onyou)
	for i = 1, SLOTS do
		local l = CreateFrame("Frame", nil, anchor)
		l:SetSize(360, 30)
		l:SetPoint("TOP")
		l.text = l:CreateFontString(nil, "OVERLAY")
		l.text:SetFont(FONT, 22, "OUTLINE")
		l.text:SetPoint("CENTER")
		l.text:SetTextColor(1, 0.15, 0.15)
		l:SetAlpha(0)
		labels[i] = l
	end
	hold = CreateFrame("Frame", nil, anchor)
	hold:SetSize(460, 34)
	hold:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
	hold.text = hold:CreateFontString(nil, "OVERLAY")
	hold.text:SetFont(FONT, 26, "OUTLINE")
	hold.text:SetPoint("CENTER")
	hold.text:SetTextColor(1, 0.15, 0.15)
	hold:SetAlpha(0)
	OY.hold = hold
	ns.makeMovable(anchor, ns.db.frames.onyou, "Svettraid: on you (boss target, private auras, boss debuffs)")
end

function OY:Test()
	local l = labels[1]
	l.text:SetText(self:TargetText())
	l:SetAlpha(1)
	self:PlayVoice("fixate")
	ns.after(4, function() if not ns.Encounter:Current() then l:SetAlpha(0) end end)
	-- Gick debuff-raden inte att bygga förut: ge den ett nytt försök
	if not container and cfg().debuffs then
		buildTries = 0
		self:SetupDebuffs()
	end
end

function OY:State()
	return string.format("%d boss unit(s) watched for targeting you (needs the boss as target, focus or a nameplate)", self:Watched())
end

function OY:OnLogin()
	self:Build()
	self:SetupPrivate()
	ns.after(2, function() OY:SetupSounds(); OY:SetupDebuffs() end)
	ns.every(0.2, "target-watch", function() OY:UpdateTarget() end)
	ns.on("NAME_PLATE_UNIT_ADDED", function(_, unit)
		unit = ns.clean(unit)
		if type(unit) == "string" then plates[unit] = true end
	end)
	ns.on("NAME_PLATE_UNIT_REMOVED", function(_, unit)
		unit = ns.clean(unit)
		if type(unit) == "string" then plates[unit] = nil end
	end)
	-- Ljuden: ny raid, avstängda förmågor, eller när en encounter är slut
	ns.listen("RAID_ENTERED", function() OY:SoundsChanged(); OY:SetupDebuffs() end)
	ns.listen("ABILITIES_CHANGED", function() OY:SoundsChanged() end)
	ns.listen("ENCOUNTER_OVER", function() ns.after(1, function() if soundsPending then OY:SetupSounds() end end) end)
	ns.on("ADDON_RESTRICTION_STATE_CHANGED", function()
		-- Under själva händelsen svarar spelet alltid "inte aktiv": vänta ett ögonblick
		ns.after(0.5, function() if soundsPending then OY:SetupSounds() end end)
	end)
	ns.listen("COMBAT_END", function()
		if soundsPending then OY:SetupSounds() end
		OY:SetupDebuffs()
	end)
	ns.on("PLAYER_ENTERING_WORLD", function() ns.after(2, function() OY:SetupDebuffs() end) end)
	ns.listen("FRAMES_CHANGED", function() ns.placeFrame(anchor, ns.db.frames.onyou) end)
	ns.listen("ONYOU_CHANGED", function()
		OY:SoundsChanged()
		OY:SetupPrivate()
		OY:SetupDebuffs()
	end)
end
