-- /svettraid debug (rader i chatten) och /svettraid report (ett fönster med text att kopiera).
-- Här syns vad klienten faktiskt gör: vilka händelser som gick att registrera, om spelet tog emot
-- debuff-ljuden, hur många boss-casts som har setts. Det är så man ser vad som fungerar i Forever.

local _, ns = ...
local RP = ns.module("Report")

local EVENTS = { "ENCOUNTER_START", "ENCOUNTER_END", "ENCOUNTER_WARNING", "ENCOUNTER_TIMELINE_EVENT_ADDED",
	"RAID_BOSS_WHISPER", "RAID_BOSS_EMOTE", "START_PLAYER_COUNTDOWN", "READY_CHECK", "ADDON_RESTRICTION_STATE_CHANGED",
	"NAME_PLATE_UNIT_ADDED", "CHAT_MSG_ADDON" }

local function build()
	if not GetBuildInfo then return "?" end
	local ok, version, number, _, toc = pcall(GetBuildInfo)
	if not ok then return "?" end
	return string.format("%s (%s), interface %s", tostring(version), tostring(number), tostring(toc))
end

function RP:Lines()
	local L = {}
	local function add(fmt, ...) table.insert(L, select("#", ...) > 0 and string.format(fmt, ...) or fmt) end
	add("Svettraid %s, client %s", ns.VERSION, build())
	local raid = ns.Encounter:Raid()
	add("role: %s (%s), where: %s, raid: %s, in a raid instance: %s", ns.role(), ns.char.role, ns.db.where,
		raid and raid.name or "none known", ns.inRaidInstance() and "yes" or "no")
	add("encounter: %s", ns.Encounter:State())
	add("on you, debuff sounds: %s (%s)", ns.OnYou:SoundState(), ns.db.onYou.sound)
	add("on you, private auras: %s", ns.OnYou:PrivateState())
	add("on you, boss debuff row: %s", ns.OnYou:DebuffState())
	add("on you, boss target: %s", ns.OnYou:State())
	add("casts: %s", ns.Casts:State())
	add("cast signals: %s", ns.Casts:SignalState())
	add("warnings: %s", ns.Warnings:State())
	add("timeline: %s", ns.Timeline:State())
	add("timers: %s, %d bar(s) showing", ns.Reminders:State(), ns.Bars:Count())
	add("tools: %s", ns.Tools:State())
	add("journal: %s", ns.Journal:State())
	add("sound: %s, read aloud: %s (%s)", ns.db.sound.on and "on" or "off", ns.db.sound.speak,
		ns.Sound:CanSpeak() and "text-to-speech available" or "no text-to-speech")
	local ev = {}
	for _, e in ipairs(EVENTS) do
		if ns.events[e] == false then table.insert(ev, e) end
	end
	add("events this client does not have: %s", #ev > 0 and table.concat(ev, ", ") or "none")
	local seen = {}
	for id, name in pairs(ns.db.seen) do table.insert(seen, tostring(id) .. " " .. tostring(name)) end
	table.sort(seen)
	add("encounters seen: %s", #seen > 0 and table.concat(seen, "; ") or "none yet")
	local recent = ns.Alert.log
	for i = math.max(1, #recent - 5), #recent do
		local r = recent[i]
		add("shown: %s level %d %s", r.kind, r.level or 0, r.title or "(text only the game can read)")
	end
	add("errors: %d", #ns.errors)
	for i = 1, math.min(#ns.errors, 10) do add("  %s", ns.errors[i]) end
	return L
end

function RP:Print()
	for _, line in ipairs(self:Lines()) do print("|cffff7d0a[sr]|r " .. line) end
end

local window
function RP:Show()
	local text = table.concat(self:Lines(), "\n")
	if not window then
		local f = CreateFrame("Frame", "SvettraidReport", UIParent, "BackdropTemplate")
		f:SetSize(620, 380)
		f:SetPoint("CENTER")
		f:SetFrameStrata("DIALOG")
		if f.SetBackdrop then
			f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
			f:SetBackdropColor(0.06, 0.06, 0.07, 0.96)
			f:SetBackdropBorderColor(1, 0.49, 0.04, 1)
		end
		f:EnableMouse(true)
		f:SetMovable(true)
		f:RegisterForDrag("LeftButton")
		f:SetScript("OnDragStart", f.StartMoving)
		f:SetScript("OnDragStop", f.StopMovingOrSizing)
		local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOPLEFT", 12, -10)
		title:SetText("Svettraid report: Ctrl+A, Ctrl+C to copy")
		local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", 2, 2)
		local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
		sf:SetPoint("TOPLEFT", 12, -34)
		sf:SetPoint("BOTTOMRIGHT", -32, 12)
		local e = CreateFrame("EditBox", nil, sf)
		e:SetMultiLine(true)
		e:SetAutoFocus(false)
		e:SetFontObject(ChatFontNormal)
		e:SetWidth(570)
		e:SetScript("OnEscapePressed", function() f:Hide() end)
		sf:SetScrollChild(e)
		f.edit = e
		if UISpecialFrames then table.insert(UISpecialFrames, "SvettraidReport") end
		window = f
	end
	window.edit:SetText(text)
	window:Show()
	window.edit:SetFocus()
	pcall(window.edit.HighlightText, window.edit)
	return text
end
