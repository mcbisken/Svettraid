-- Timers: staplar som räknar ned (bossens förmågor från spelets tidslinje, pull, paus, egna påminnelser).
-- Klockan är addonets egen (GetTime), så staplarna går även i strid. Namn och ikon får vara secret.

local _, ns = ...
local B = ns.module("Bars")

local WIDTH, HEIGHT, GAP, MAX = 230, 20, 3, 10
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local SOON_COLOR = { 1, 0.2, 0.15 }

local anchor
local pool = {}       -- lediga staplar
local active = {}     -- [id] = timer: { id, text, fmt, icon, color, ends, seconds, paused, remaining, soon, sooned, onSoon, onDone }
local shown = {}      -- staplar som visas just nu, i ordning

local function newBar()
	local f = CreateFrame("StatusBar", nil, anchor)
	f:SetSize(WIDTH - HEIGHT - 2, HEIGHT)
	f:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
	f:SetMinMaxValues(0, 1)
	f.bg = f:CreateTexture(nil, "BACKGROUND")
	f.bg:SetAllPoints()
	f.bg:SetColorTexture(0, 0, 0, 0.55)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(HEIGHT, HEIGHT)
	f.icon:SetPoint("RIGHT", f, "LEFT", -2, 0)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	f.name = f:CreateFontString(nil, "OVERLAY")
	f.name:SetFont(FONT, 12, "OUTLINE")
	f.name:SetPoint("LEFT", 4, 0)
	f.name:SetWidth(WIDTH - HEIGHT - 50)
	f.name:SetJustifyH("LEFT")
	if f.name.SetWordWrap then f.name:SetWordWrap(false) end
	f.time = f:CreateFontString(nil, "OVERLAY")
	f.time:SetFont(FONT, 12, "OUTLINE")
	f.time:SetPoint("RIGHT", -4, 0)
	return f
end

local function left(t, now)
	if t.paused then return t.remaining or 0 end
	return t.ends - now
end

local function paint(f, t)
	if not (t.fmt and f.name.SetFormattedText and pcall(f.name.SetFormattedText, f.name, t.fmt, t.text)) then
		if not pcall(f.name.SetText, f.name, t.text) then f.name:SetText("") end
	end
	local icon = t.icon
	if ns.isNil(icon) then icon = ns.QUESTION end
	if not pcall(f.icon.SetTexture, f.icon, icon) then f.icon:SetTexture(ns.QUESTION) end
	f.painted = t
end

local function layout()
	local now = GetTime()
	local list = {}
	for _, t in pairs(active) do table.insert(list, t) end
	table.sort(list, function(a, b)
		local la, lb = left(a, now), left(b, now)
		if la ~= lb then return la < lb end
		return tostring(a.id) < tostring(b.id)
	end)
	for i = #shown, 1, -1 do
		table.insert(pool, shown[i])
		shown[i]:Hide()
		shown[i].painted = nil
		shown[i] = nil
	end
	for i = 1, math.min(#list, MAX) do
		local f = table.remove(pool) or newBar()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", anchor, "TOPLEFT", HEIGHT + 2, -(i - 1) * (HEIGHT + GAP))
		f.timer = list[i]
		paint(f, list[i])
		f:Show()
		shown[i] = f
	end
	if #list > 0 or not ns.char.locked then anchor:Show() else anchor:Hide() end
end

-- Starta (eller starta om) en timer. opts:
--   text, fmt      namn (får vara secret) och ev. formatsträng
--   icon           ikon (får vara secret)
--   seconds        tid kvar
--   color          { r, g, b }
--   soon           sekunder kvar när stapeln blir röd och onSoon anropas (standard 5, 0 = aldrig)
--   onSoon, onDone funktioner (anropas skyddat)
function B:Start(id, opts)
	if not anchor or id == nil then return nil end
	local seconds = tonumber(opts.seconds)
	if not seconds or seconds <= 0 then return nil end
	local now = GetTime()
	local soon = opts.soon
	if soon == nil then soon = 5 end
	local t = { id = id, text = opts.text, fmt = opts.fmt, icon = opts.icon, color = opts.color or { 1, 0.6, 0.1 },
		seconds = seconds, ends = now + seconds, soon = soon, onSoon = opts.onSoon, onDone = opts.onDone,
		-- Startar den redan inom "snart"-tiden finns inget att förvarna om
		sooned = soon <= 0 or seconds <= soon }
	active[id] = t
	layout()
	return t
end

function B:Stop(id)
	if not active[id] then return false end
	active[id] = nil
	layout()
	return true
end

-- Alla timers vars id börjar med prefix
function B:StopPrefix(prefix)
	local any = false
	for id in pairs(active) do
		if type(id) == "string" and id:sub(1, #prefix) == prefix then active[id] = nil; any = true end
	end
	if any then layout() end
	return any
end

function B:Pause(id)
	local t = active[id]
	if not t or t.paused then return false end
	t.remaining = math.max(0, t.ends - GetTime())
	t.paused = true
	return true
end

-- Fortsätt en pausad timer; remaining = ny tid kvar (annars den som var kvar vid pausen)
function B:Resume(id, remaining)
	local t = active[id]
	if not t then return false end
	local r = tonumber(remaining) or t.remaining or (t.ends - GetTime())
	t.paused = false
	t.remaining = nil
	t.ends = GetTime() + math.max(0, r)
	layout()
	return true
end

-- Ny tid kvar på en timer som går
function B:SetRemaining(id, remaining)
	local t = active[id]
	remaining = tonumber(remaining)
	if not t or not remaining then return false end
	if t.paused then t.remaining = math.max(0, remaining) else t.ends = GetTime() + math.max(0, remaining) end
	return true
end

function B:Get(id) return active[id] end
function B:Remaining(id)
	local t = active[id]
	return t and left(t, GetTime()) or nil
end
-- Alla timers som går, kortast tid kvar först: { id, text, remaining, paused }
function B:List()
	local now = GetTime()
	local out = {}
	for _, t in pairs(active) do
		table.insert(out, { id = t.id, text = t.text, remaining = left(t, now), paused = t.paused and true or false })
	end
	table.sort(out, function(a, b)
		if a.remaining ~= b.remaining then return a.remaining < b.remaining end
		return tostring(a.id) < tostring(b.id)
	end)
	return out
end

function B:Count()
	local n = 0
	for _ in pairs(active) do n = n + 1 end
	return n
end

function B:Update()
	local now = GetTime()
	local changed = false
	for id, t in pairs(active) do
		local l = left(t, now)
		if not t.paused and l <= 0 then
			active[id] = nil
			changed = true
			if t.onDone then ns.try(t.onDone, t) end
		elseif not t.paused and not t.sooned and l <= t.soon then
			t.sooned = true
			if t.onSoon then ns.try(t.onSoon, t) end
		end
	end
	if changed then layout() end
	for i = 1, #shown do
		local f = shown[i]
		local t = f.timer
		local l = math.max(0, left(t, now))
		f:SetValue(t.seconds > 0 and math.min(1, l / t.seconds) or 0)
		local c = (t.sooned and t.soon > 0 and l <= t.soon) and SOON_COLOR or t.color
		f:SetStatusBarColor(c[1], c[2], c[3])
		f:SetAlpha(t.paused and 0.5 or 1)
		if l >= 60 then f.time:SetText(ns.formatTime(l)) else f.time:SetText(string.format("%.1f", l)) end
	end
end

function B:Test()
	self:Start("test1", { text = "Test: first ability", icon = "Interface\\Icons\\Spell_Fire_Fireball02", seconds = 8 })
	self:Start("test2", { text = "Test: second ability", icon = "Interface\\Icons\\Spell_Shadow_Possession", seconds = 14,
		color = { 0.4, 0.7, 1 } })
end

function B:OnLogin()
	anchor = CreateFrame("Frame", "SvettraidBars", UIParent)
	anchor:SetSize(WIDTH, HEIGHT * 3)
	anchor:SetFrameStrata("MEDIUM")
	ns.placeFrame(anchor, ns.db.frames.bars)
	ns.makeMovable(anchor, ns.db.frames.bars, "Svettraid: timers")
	anchor:SetScript("OnUpdate", function() B:Update() end)
	anchor:Hide()
	ns.listen("LOCK_CHANGED", function() layout() end)
	ns.listen("FRAMES_CHANGED", function() ns.placeFrame(anchor, ns.db.frames.bars) end)
end
