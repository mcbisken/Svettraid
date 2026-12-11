-- Det spelet självt säger under en fight:
--   ENCOUNTER_WARNING       Blizzards bossvarningar (retail-klientens system). Enligt DBM skickas de inte i
--                           Forevers raider än; kommer de visas de här med nivåns ljud. /svettraid debug
--                           visar om någon har setts.
--   RAID_BOSS_WHISPER       bossen viskar till dig = något siktar på dig: larm och blinkning
--   RAID_BOSS_EMOTE         bossens emote: en rad i flödet (eller förmågans varning om texten går att läsa)
-- I raider är texterna secret: de visas och läses upp av spelet, men addonet kan inte tolka dem.

local _, ns = ...
local W = ns.module("Warnings")

W.seen = { warning = 0, whisper = 0, emote = 0 }   -- hur många som har kommit den här sessionen

local function cfg() return ns.db.warn end

-- Varningens text med bossens och målets namn insatta (alla tre kan vara secret)
local function formatted(info)
	local text = ns.rawField(info, "text")
	local caster, target = ns.rawField(info, "casterName"), ns.rawField(info, "targetName")
	local ok, s = pcall(string.format, text, caster, target)
	if ok and ns.has(s) then return s end
	return text
end

function W:OnWarning(info)
	self.seen.warning = self.seen.warning + 1
	local c = cfg()
	if not c.on or type(info) ~= "table" then return end
	if ns.field(info, "shouldShowWarning") == false then return end   -- dold i spelets egna inställningar
	local sev = ns.field(info, "severity")
	if type(sev) ~= "number" then sev = 1 end
	sev = math.max(0, math.min(2, sev))
	-- Under din gräns: bara en rad i flödet. Annars en ruta (även den lägsta nivån, om du har valt den).
	local level = sev < (c.min or 1) and 0 or math.max(1, sev)
	local text = formatted(info)
	ns.Alert:Banner({ key = "blizz" .. self.seen.warning, title = text, icon = ns.rawField(info, "iconFileID"),
		level = level, seconds = ns.field(info, "duration"), deadly = ns.rawField(info, "isDeadly"),
		sound = (not c.sound) and "none" or nil, flash = sev >= 2 })
end

-- Bossens text med ditt namn insatt, som spelets egen ruta gör
local function emoteText(text, name)
	local ok, s = pcall(string.format, text, name, name)
	if ok and ns.has(s) then return s end
	return text
end

function W:OnWhisper(text, name, displayTime)
	self.seen.whisper = self.seen.whisper + 1
	if not ns.db.onYou.whisper then return end
	local boss = ns.Encounter:Boss()
	local plain = ns.clean(text)
	local ability = plain and ns.Raids:Match(boss, plain) or nil
	local title, sub = "ON YOU!", emoteText(text, name)
	if ability and ns.Raids:Enabled(boss, ability) then title = ability.name:upper() .. " ON YOU!" end
	ns.Alert:Banner({ key = "whisper", title = title, sub = sub, level = 3,
		icon = ability and ns.icon(ns.Raids:IDs(ability)[1]) or "Interface\\Icons\\Ability_Hunter_SniperShot",
		seconds = math.max(4, tonumber(ns.clean(displayTime)) or 4) })
end

function W:OnEmote(text, name)
	self.seen.emote = self.seen.emote + 1
	if not cfg().emotes then return end
	local boss = ns.Encounter:Boss()
	local plain = ns.clean(text)
	local ability = plain and ns.Raids:Match(boss, plain) or nil
	if ability and ns.Raids:Enabled(boss, ability) and ns.Raids:ForRole(ability) then
		ns.Alert:Banner({ key = "emote-" .. ability.key, title = ability.name:upper(), sub = ns.Raids:Act(ability),
			level = math.min(2, ability.level or 1), icon = ns.icon(ns.Raids:IDs(ability)[1]) })
		return
	end
	ns.Alert:Feed(emoteText(text, name), ns.Alert.COLORS[1], "Interface\\Icons\\Ability_Warrior_BattleShout")
end

-- Spelets egen varningstext: dölj den om du har valt det (Svettraid visar samma text)
function W:ApplyBlizzard()
	local C = C_EncounterWarnings
	if not (C and C.SetWarningsShown and C.GetWarningsShown) then return end
	local want = not cfg().hideBlizzard
	if ns.get(C.GetWarningsShown) ~= want then pcall(C.SetWarningsShown, want) end
end

function W:Available()
	local C = C_EncounterWarnings
	if not (C and C.IsFeatureAvailable) then return false end
	return ns.get(C.IsFeatureAvailable) == true
end

function W:State()
	return string.format("%s in this client; this session: %d game warning(s), %d boss whisper(s), %d boss emote(s)",
		self:Available() and "game boss warnings are available" or "game boss warnings are not available",
		self.seen.warning, self.seen.whisper, self.seen.emote)
end

function W:OnLogin()
	ns.on("ENCOUNTER_WARNING", function(_, info) W:OnWarning(info) end)
	ns.on("RAID_BOSS_WHISPER", function(_, text, name, displayTime) W:OnWhisper(text, name, displayTime) end)
	ns.on("RAID_BOSS_EMOTE", function(_, text, name) W:OnEmote(text, name) end)
	if cfg().hideBlizzard then self:ApplyBlizzard() end
end
