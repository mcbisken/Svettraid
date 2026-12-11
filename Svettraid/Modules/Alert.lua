-- Varningsrutan (stor text mitt på skärmen), flödet (små rader under den) och skärmblinkningen.
-- Titel, text och ikon får vara secret: de skickas orörda till SetText/SetTexture och addonet tittar
-- aldrig på dem. Allt som styr logiken (nivå, tid, nyckel) är addonets egna värden.

local _, ns = ...
local AL = ns.module("Alert")

-- Nivåer: 0 låg (bara flödet), 1 mellan, 2 hög, 3 på dig
AL.LEVEL = { low = 0, medium = 1, high = 2, you = 3 }
AL.COLORS = {
	[0] = { 0.9, 0.9, 0.9 },
	[1] = { 1, 0.82, 0.1 },
	[2] = { 1, 0.45, 0.1 },
	[3] = { 1, 0.15, 0.15 },
}
AL.SOUNDS = { [0] = "soft", [1] = "info", [2] = "warning", [3] = "alarm" }

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local FEED_LINES = 5
local FEED_TIME = 6
local SAME_KEY_GAP = 1.5   -- samma varning igen inom så här kort tid: inget nytt ljud

local banner, feed, flash
local current                 -- { key, level, till, start, seconds }
local lastShown = {}          -- [key] = tid
local lines = {}              -- flödet, nyast först: { text, fmt, color, icon, till }
AL.log = {}                   -- det som har visats (tester och /svettraid debug): { kind, key, level, title }

local function remember(kind, key, level, title)
	table.insert(AL.log, { kind = kind, key = key, level = level, title = title, at = GetTime() })
	if #AL.log > 40 then table.remove(AL.log, 1) end
end

-- Sätt text som kan vara secret. fmt: formatsträng med texten som enda argument ("%s soon").
local function setText(fs, text, fmt)
	if fmt and fs.SetFormattedText and pcall(fs.SetFormattedText, fs, fmt, text) then return end
	if not pcall(fs.SetText, fs, text) then fs:SetText("") end
end

local function setIcon(tex, icon)
	if ns.isNil(icon) then icon = ns.QUESTION end
	if not pcall(tex.SetTexture, tex, icon) then tex:SetTexture(ns.QUESTION) end
end

---------------------------------------------------------------------------------------------------
-- Bygget
---------------------------------------------------------------------------------------------------
function AL:Build()
	local fr = ns.db.frames
	banner = CreateFrame("Frame", "SvettraidAlert", UIParent)
	banner:SetSize(560, 74)
	banner:SetFrameStrata("HIGH")
	ns.placeFrame(banner, fr.alert)
	banner.glow = banner:CreateTexture(nil, "BACKGROUND")
	banner.glow:SetPoint("TOPLEFT", -8, 8)
	banner.glow:SetPoint("BOTTOMRIGHT", 8, -8)
	banner.glow:SetColorTexture(0, 0, 0, 0.45)
	banner.stripe = banner:CreateTexture(nil, "BORDER")
	banner.stripe:SetPoint("TOPLEFT", banner.glow, "TOPLEFT", 0, 0)
	banner.stripe:SetPoint("BOTTOMLEFT", banner.glow, "BOTTOMLEFT", 0, 0)
	banner.stripe:SetWidth(4)
	banner.stripe:SetColorTexture(1, 0.82, 0.1, 1)
	banner.icon = banner:CreateTexture(nil, "ARTWORK")
	banner.icon:SetSize(60, 60)
	banner.icon:SetPoint("LEFT", 4, 0)
	banner.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- Dödlig förmåga: röd ram runt ikonen, tänds av spelet (isDeadly är secret)
	banner.deadly = banner:CreateTexture(nil, "OVERLAY")
	banner.deadly:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	banner.deadly:SetBlendMode("ADD")
	banner.deadly:SetVertexColor(1, 0.1, 0.1, 1)
	banner.deadly:SetSize(112, 112)
	banner.deadly:SetPoint("CENTER", banner.icon, "CENTER")
	banner.deadly:SetAlpha(0)
	banner.title = banner:CreateFontString(nil, "OVERLAY")
	banner.title:SetFont(FONT, 30, "OUTLINE")
	banner.title:SetPoint("TOPLEFT", banner.icon, "TOPRIGHT", 12, -4)
	banner.title:SetWidth(480)
	banner.title:SetJustifyH("LEFT")
	if banner.title.SetWordWrap then banner.title:SetWordWrap(false) end
	banner.sub = banner:CreateFontString(nil, "OVERLAY")
	banner.sub:SetFont(FONT, 15, "OUTLINE")
	banner.sub:SetPoint("TOPLEFT", banner.title, "BOTTOMLEFT", 0, -4)
	banner.sub:SetWidth(480)
	banner.sub:SetJustifyH("LEFT")
	banner.sub:SetTextColor(1, 1, 1)
	banner.bar = CreateFrame("StatusBar", nil, banner)
	banner.bar:SetPoint("BOTTOMLEFT", banner.glow, "BOTTOMLEFT", 4, 0)
	banner.bar:SetPoint("BOTTOMRIGHT", banner.glow, "BOTTOMRIGHT", 0, 0)
	banner.bar:SetHeight(4)
	banner.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
	banner.bar:SetMinMaxValues(0, 1)
	banner:SetScript("OnUpdate", function() AL:Update() end)
	ns.makeMovable(banner, fr.alert, "Svettraid: warnings")
	banner:Hide()

	feed = CreateFrame("Frame", "SvettraidFeed", UIParent)
	feed:SetSize(460, FEED_LINES * 20)
	feed:SetFrameStrata("HIGH")
	ns.placeFrame(feed, fr.feed)
	feed.rows = {}
	for i = 1, FEED_LINES do
		local row = { icon = feed:CreateTexture(nil, "ARTWORK"), text = feed:CreateFontString(nil, "OVERLAY") }
		row.icon:SetSize(18, 18)
		row.icon:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
		row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		row.text:SetFont(FONT, 15, "OUTLINE")
		row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
		row.text:SetWidth(430)
		row.text:SetJustifyH("LEFT")
		if row.text.SetWordWrap then row.text:SetWordWrap(false) end
		row.icon:Hide()
		row.text:Hide()
		feed.rows[i] = row
	end
	ns.makeMovable(feed, fr.feed, "Svettraid: feed")
	feed:Hide()

	flash = CreateFrame("Frame", "SvettraidFlash", UIParent)
	flash:SetAllPoints(UIParent)
	flash:SetFrameStrata("BACKGROUND")
	if flash.EnableMouse then flash:EnableMouse(false) end
	flash.tex = flash:CreateTexture(nil, "BACKGROUND")
	flash.tex:SetAllPoints()
	flash.tex:SetTexture("Interface\\FullScreenTextures\\LowHealth")
	flash.tex:SetBlendMode("ADD")
	flash.tex:SetVertexColor(1, 0.1, 0.1, 1)
	flash:SetAlpha(0)
	flash:Hide()
end

---------------------------------------------------------------------------------------------------
-- Flödet
---------------------------------------------------------------------------------------------------
local function drawFeed()
	if not feed then return end
	local now = GetTime()
	for i = #lines, 1, -1 do
		if lines[i].till <= now then table.remove(lines, i) end
	end
	for i = 1, FEED_LINES do
		local row, l = feed.rows[i], lines[i]
		if l then
			setText(row.text, l.text, l.fmt)
			row.text:SetTextColor(l.color[1], l.color[2], l.color[3])
			setIcon(row.icon, l.icon)
			row.icon:Show()
			row.text:Show()
		else
			row.icon:Hide()
			row.text:Hide()
		end
	end
	if #lines > 0 or not ns.char.locked then feed:Show() else feed:Hide() end
end

-- En rad i flödet. text får vara secret.
function AL:Feed(text, color, icon, fmt)
	if not feed or not ns.allowed() or not ns.has(text) then return false end
	table.insert(lines, 1, { text = text, fmt = fmt, color = color or AL.COLORS[0], icon = icon, till = GetTime() + FEED_TIME })
	for i = #lines, FEED_LINES + 1, -1 do table.remove(lines, i) end
	remember("feed", nil, 0, ns.clean(text))
	drawFeed()
	return true
end

function AL:FeedCount() return #lines end

---------------------------------------------------------------------------------------------------
-- Rutan
---------------------------------------------------------------------------------------------------
function AL:Flash()
	if not flash then return end
	flash.till = GetTime() + 0.9
	flash.from = GetTime()
	flash:Show()
end

-- Visa en varning. opts:
--   key       addonets namn på varningen (mot dubbla ljud)
--   title     stor text (får vara secret), fmt = formatsträng för den ("%s!")
--   sub       liten text under (får vara secret), subFmt
--   icon      ikon (fil-ID eller sökväg, får vara secret)
--   level     0-3 (se AL.LEVEL). 0 hamnar bara i flödet.
--   seconds   hur länge den står kvar (standard 4)
--   sound     ljudets namn, "none" = tyst, nil = nivåns ljud
--   speak     text att läsa upp (får vara secret), nil = titeln
--   flash     true = skärmen blinkar (standard: nivå 3)
--   deadly    true/false eller secret boolean: röd ram runt ikonen
-- Ger true om den visades i rutan.
function AL:Banner(opts)
	if not banner or not ns.allowed() then return false end
	local level = opts.level or 1
	local now = GetTime()
	local color = opts.color or AL.COLORS[level] or AL.COLORS[1]
	if level <= 0 then
		self:Feed(opts.title, color, opts.icon, opts.fmt)
		self:Noise(opts, level, now)
		return false
	end
	-- En viktigare varning som fortfarande visas står kvar: den nya hamnar i flödet
	if current and now < current.till and level < current.level and current.key ~= opts.key then
		self:Feed(opts.title, color, opts.icon, opts.fmt)
		self:Noise(opts, level, now)
		return false
	end
	local seconds = tonumber(opts.seconds) or 4
	if seconds <= 0 then seconds = 4 end
	current = { key = opts.key, level = level, start = now, till = now + seconds, seconds = seconds }
	setText(banner.title, opts.title, opts.fmt)
	banner.title:SetTextColor(color[1], color[2], color[3])
	if ns.has(opts.sub) then setText(banner.sub, opts.sub, opts.subFmt) else banner.sub:SetText("") end
	setIcon(banner.icon, opts.icon)
	banner.stripe:SetColorTexture(color[1], color[2], color[3], 1)
	banner.bar:SetStatusBarColor(color[1], color[2], color[3])
	banner.bar:SetValue(1)
	-- Röd ram: spelet avgör (värdet kan vara secret). Utan egna alpha-värden: spelets standard är fullt
	-- synlig om sant, dold om falskt (dokumentationen anger standarden i en annan skala än SetAlpha).
	local deadly = opts.deadly
	if ns.isNil(deadly) or not (banner.deadly.SetAlphaFromBoolean and pcall(banner.deadly.SetAlphaFromBoolean, banner.deadly, deadly)) then
		banner.deadly:SetAlpha((not ns.isSecret(deadly) and deadly == true) and 1 or 0)
	end
	banner:Show()
	remember("banner", opts.key, level, ns.clean(opts.title))
	local doFlash = opts.flash
	if doFlash == nil then doFlash = level >= 3 end
	if doFlash and ns.db.warn.flash ~= false then self:Flash() end
	self:Noise(opts, level, now)
	return true
end

-- Ljud och uppläsning för en varning (samma nyckel tätt inpå: tyst)
function AL:Noise(opts, level, now)
	local key = opts.key
	if key and lastShown[key] and now - lastShown[key] < SAME_KEY_GAP then return end
	if key then lastShown[key] = now end
	local sound = opts.sound
	if sound == nil then sound = AL.SOUNDS[level] end
	ns.Sound:Play(sound)
	if ns.Sound:SpeakFor(level) then
		local say = opts.speak
		if ns.isNil(say) then say = opts.title end
		ns.Sound:Speak(say)
	end
end

function AL:Update()
	local now = GetTime()
	if flash and flash:IsShown() then
		if now >= (flash.till or 0) then
			flash:SetAlpha(0)
			flash:Hide()
		else
			-- Två pulser på 0,9 s
			local p = (now - flash.from) / 0.45
			flash:SetAlpha(0.75 * math.abs(math.sin(p * math.pi)))
		end
	end
	if not current then return end
	if now >= current.till then
		current = nil
		if ns.char.locked then banner:Hide() else self:Placeholder() end
		return
	end
	banner.bar:SetValue((current.till - now) / current.seconds)
end

function AL:Current() return current end

function AL:Clear()
	current = nil
	wipe(lines)
	if banner and ns.char.locked then banner:Hide() end
	drawFeed()
end

-- Upplåst utan varning: visa var rutan står
function AL:Placeholder()
	banner.title:SetText("Svettraid warnings")
	banner.title:SetTextColor(1, 0.82, 0.1)
	banner.sub:SetText("Drag to move")
	banner.icon:SetTexture("Interface\\Icons\\Ability_Warrior_BattleShout")
	banner.bar:SetValue(0)
	banner.deadly:SetAlpha(0)
	banner:Show()
end

function AL:Test(level)
	level = level or 3
	local titles = { [0] = "Low: something minor", [1] = "MEDIUM: ADDS SOON", [2] = "HIGH: MOVE OUT", [3] = "FIXATE ON YOU — RUN!" }
	ns.test(function()
		AL:Banner({ key = "test" .. level, title = titles[level], sub = "Test: this is what a level " .. level .. " warning looks like.",
			icon = "Interface\\Icons\\Ability_Hunter_SniperShot", level = level, seconds = 5 })
	end)
end

function AL:OnLogin()
	self:Build()
	ns.every(0.5, "feed", drawFeed)
	ns.listen("LOCK_CHANGED", function(locked)
		if not locked then
			if not current then AL:Placeholder() end
			feed:Show()
		else
			if not current then banner:Hide() end
			drawFeed()
		end
	end)
	ns.listen("FRAMES_CHANGED", function()
		ns.placeFrame(banner, ns.db.frames.alert)
		ns.placeFrame(feed, ns.db.frames.feed)
	end)
end
