-- Raidverktyg runt själva fighten:
--   pull-timer      /svettraid pull 10: stapel och nedräkning. Är du ledare eller assist startas spelets
--                   egen nedräkning för hela raiden (C_PartyInfo.DoCountdown); andras nedräkning visas också.
--   paus            /svettraid break 5: stapel, och andra med Svettraid i gruppen ser samma
--   ready check     ljud, och efteråt vilka som inte var redo
--   hållbarhet      varning när din utrustning är sliten (vid ready check och när du går in i en raid)
--   taktik          en rad om bossen och din rolls taktik när du tar en känd boss som target
--   versioner       /svettraid version: vilka i gruppen har Svettraid, och vilken version

local _, ns = ...
local TL = ns.module("Tools")

local PREFIX = "Svettraid"
local PULL_ICON = "Interface\\Icons\\Ability_Warrior_Charge"
local BREAK_ICON = "Interface\\Icons\\INV_Misc_Food_15"
local TACTICS_GAP = 300    -- samma boss visas högst var femte minut
local MAX_PULL, MAX_BREAK = 60, 60

local pull                 -- { ends, last }: nedräkningen som går
local shownTactics = {}    -- [bosskey] = tid
local ready                -- pågående ready check: { no = {}, yes = n }
local versions             -- pågående versionskoll: { [namn] = version }
local canSend = false

local function cfg() return ns.db.tools end

---------------------------------------------------------------------------------------------------
-- Meddelanden mellan Svettraid-användare
---------------------------------------------------------------------------------------------------
local function groupChannel()
	local inInstance = IsInGroup and LE_PARTY_CATEGORY_INSTANCE and ns.get(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) == true
	if inInstance then return "INSTANCE_CHAT" end
	if ns.get(IsInRaid) == true then return "RAID" end
	if ns.inGroup() then return "PARTY" end
	return nil
end
TL.GroupChannel = groupChannel

function TL:Send(msg)
	local chan = groupChannel()
	if not (canSend and chan and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
	-- Svaret är en resultatkod (0 = skickat; allt annat, t.ex. strypt eller spärrat under en fight, är ett nej)
	local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, chan)
	return ok and (res == 0 or res == true)
end

local function shortName(name)
	if type(name) ~= "string" then return "?" end
	return (name:match("^([^-]+)") or name)
end

function TL:OnMessage(prefix, text, _, sender)
	prefix, text, sender = ns.clean(prefix), ns.clean(text), ns.clean(sender)
	if prefix ~= PREFIX or type(text) ~= "string" then return end
	local cmd, arg = text:match("^(%u+):?(.*)$")
	if cmd == "VQ" then
		self:Send("VR:" .. ns.VERSION)
	elseif cmd == "VR" and versions then
		versions[shortName(sender)] = ns.cleanText(arg, 20)
	elseif cmd == "BREAK" then
		local sec = tonumber(arg)
		if sec and sec >= 0 and sec <= MAX_BREAK * 60 then self:ShowBreak(sec, shortName(sender)) end
	end
end

---------------------------------------------------------------------------------------------------
-- Pull
---------------------------------------------------------------------------------------------------
local function isLeader()
	if not ns.inGroup() then return false end
	return ns.get(UnitIsGroupLeader, "player") == true or ns.get(UnitIsGroupAssistant, "player") == true
end

function TL:ShowPull(seconds)
	ns.Bars:Stop("pull")
	pull = nil
	if not seconds or seconds <= 0 then return end
	pull = { ends = GetTime() + seconds, last = math.ceil(seconds) }
	ns.test(function()
		ns.Bars:Start("pull", { text = "Pull", icon = PULL_ICON, seconds = seconds, color = { 0.3, 0.9, 0.3 }, soon = 0 })
	end)
end

function TL:PullTick()
	if not pull then return end
	local left = pull.ends - GetTime()
	if left <= 0 then
		pull = nil
		ns.Sound:Play("go")
		ns.test(function() ns.Alert:Banner({ key = "pull", title = "PULL!", level = 1, seconds = 2, icon = PULL_ICON, sound = "none" }) end)
		return
	end
	local n = math.ceil(left)
	if n < pull.last then
		pull.last = n
		if n <= 5 then ns.Sound:Play("tick") end
	end
end

-- /svettraid pull [sekunder]   (0 = avbryt)
function TL:Pull(seconds)
	seconds = tonumber(seconds) or cfg().pullSeconds or 10
	seconds = math.max(0, math.min(MAX_PULL, math.floor(seconds)))
	if cfg().pullSync and isLeader() and C_PartyInfo and C_PartyInfo.DoCountdown then
		-- Spelets nedräkning: alla i raiden ser den, och START_PLAYER_COUNTDOWN ritar vår stapel
		local ok, sent = pcall(C_PartyInfo.DoCountdown, seconds)
		if ok and sent ~= false then
			if seconds == 0 then self:ShowPull(0) end
			return true
		end
	end
	self:ShowPull(seconds)
	if seconds == 0 then ns.print("pull timer cancelled.") end
	return true
end

---------------------------------------------------------------------------------------------------
-- Paus
---------------------------------------------------------------------------------------------------
function TL:ShowBreak(seconds, by)
	ns.Bars:Stop("break")
	if not seconds or seconds <= 0 then
		if by then ns.print("%s cancelled the break.", by) end
		return
	end
	ns.test(function()
		ns.Bars:Start("break", { text = "Break", icon = BREAK_ICON, seconds = seconds, color = { 0.4, 0.7, 1 }, soon = 30,
			onSoon = function() ns.test(function() ns.Alert:Feed("Break ends in 30 seconds", ns.Alert.COLORS[1], BREAK_ICON) end) end,
			onDone = function()
				ns.Sound:Play("ready")
				ns.test(function() ns.Alert:Banner({ key = "break", title = "BREAK IS OVER", level = 1, icon = BREAK_ICON, sound = "none" }) end)
			end })
	end)
	if by then ns.print("%s started a %d minute break.", by, math.floor(seconds / 60 + 0.5)) end
end

-- /svettraid break [minuter]   (0 = avbryt)
function TL:Break(minutes)
	minutes = tonumber(minutes) or 5
	minutes = math.max(0, math.min(MAX_BREAK, minutes))
	local seconds = math.floor(minutes * 60)
	self:ShowBreak(seconds)
	local sent = self:Send("BREAK:" .. seconds)
	if seconds > 0 then
		ns.print("break: %s%s.", ns.formatTime(seconds), sent and " (sent to others with Svettraid)" or "")
	else
		ns.print("break cancelled.")
	end
	return true
end

---------------------------------------------------------------------------------------------------
-- Hållbarhet
---------------------------------------------------------------------------------------------------
-- Lägsta hållbarheten i procent bland det du har på dig (nil = inget med hållbarhet)
function TL:Durability()
	if not GetInventoryItemDurability then return nil end
	local low
	for slot = 1, 18 do
		local ok, cur, max = pcall(GetInventoryItemDurability, slot)
		cur, max = ok and ns.clean(cur) or nil, ok and ns.clean(max) or nil
		if type(cur) == "number" and type(max) == "number" and max > 0 then
			local pct = cur / max * 100
			if not low or pct < low then low = pct end
		end
	end
	return low
end

function TL:CheckDurability(loud)
	if not cfg().durability then return false end
	local low = self:Durability()
	if not low or low > (cfg().durabilityPct or 30) then return false end
	local text = string.format("REPAIR: lowest item at %d%%", math.floor(low + 0.5))
	ns.test(function()
		ns.Alert:Banner({ key = "durability", title = text, level = loud and 2 or 1, icon = "Interface\\Icons\\Trade_BlackSmithing",
			seconds = 5 })
	end)
	return true
end

---------------------------------------------------------------------------------------------------
-- Ready check
---------------------------------------------------------------------------------------------------
function TL:OnReadyCheck(initiator)
	ready = { no = {}, answered = {} }
	-- Den som startade får inget eget svar: räknas som redo
	initiator = ns.clean(initiator)
	if type(initiator) == "string" and initiator ~= "" then ready.answered[shortName(initiator)] = true end
	if not cfg().readyCheck then return end
	ns.Sound:Play("ready")
	self:CheckDurability(true)
end

function TL:OnReadyConfirm(unit, isReady)
	if not ready then return end
	unit, isReady = ns.clean(unit), ns.clean(isReady)
	if type(unit) ~= "string" then return end
	local name = ns.get(UnitName, unit)
	if type(name) ~= "string" then return end
	ready.answered[shortName(name)] = true
	if isReady == false then ready.no[name] = true end
end

function TL:OnReadyFinished()
	local r = ready
	ready = nil
	if not r or not cfg().readyCheck then return end
	local no, silent = {}, {}
	for name in pairs(r.no) do table.insert(no, name) end
	-- De som aldrig svarade
	local n = ns.get(GetNumGroupMembers) or 0
	local raid = ns.get(IsInRaid) == true
	for i = 1, n do
		local unit = raid and ("raid" .. i) or (i == n and "player" or ("party" .. i))
		local name = ns.get(UnitName, unit)
		if type(name) == "string" and not r.answered[shortName(name)] and ns.get(UnitIsUnit, unit, "player") ~= true
			and ns.get(UnitIsConnected, unit) ~= false then
			table.insert(silent, name)
		end
	end
	table.sort(no)
	table.sort(silent)
	if #no > 0 then ns.print("|cffff4040not ready|r: %s", table.concat(no, ", ")) end
	if #silent > 0 and #silent <= 15 then ns.print("no answer: %s", table.concat(silent, ", ")) end
end

---------------------------------------------------------------------------------------------------
-- Taktik
---------------------------------------------------------------------------------------------------
local LEVEL_HEX = { [0] = "c0c0c0", [1] = "ffd11a", [2] = "ff731a", [3] = "ff2626" }

function TL:PrintTactics(boss, full)
	local role = ns.role()
	ns.print("|cffffd100%s|r (%s, as %s): %s", boss.name, boss.raid.name, role, boss.summary)
	for _, tip in ipairs(ns.Raids:Tips(boss, role)) do print("   - " .. tip) end
	if full then
		for _, a in ipairs(boss.abilities) do
			if ns.Raids:ForRole(a, role) then
				print(string.format("   |cff%s%s|r: %s", LEVEL_HEX[a.level or 1] or LEVEL_HEX[1], a.name, ns.Raids:Act(a)))
			end
		end
	end
	if boss.unverified then print("   |cffff8040Not killed by anyone yet: this is from the game files only.|r") end
	local h = ns.Encounter:History(boss.key)
	if h then
		print(string.format("   Your history: %d kill(s), %d wipe(s)%s.", h.kills or 0, h.wipes or 0,
			h.best and (", best " .. ns.formatTime(h.best)) or ""))
	end
end

-- Skriv taktiken i gruppens chatt (bara när du ber om det, utanför strid)
function TL:PostTactics(boss)
	local chan = ns.get(IsInRaid) == true and "RAID" or (ns.inGroup() and "PARTY" or nil)
	if not chan then return false, "you are not in a group." end
	if InCombatLockdown() then return false, "not in combat." end
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if not send then return false, "this client cannot send chat messages from addons." end
	local lines = { boss.name .. ": " .. boss.summary }
	for _, tip in ipairs(boss.tips and boss.tips.all or {}) do table.insert(lines, tip) end
	for _, role in ipairs({ "tank", "healer", "dps" }) do
		for _, tip in ipairs(boss.tips and boss.tips[role] or {}) do
			table.insert(lines, "[" .. role .. "] " .. tip)
		end
	end
	for _, line in ipairs(lines) do
		if #line > 250 then line = line:sub(1, 247) .. "..." end
		if not pcall(send, line, chan) then return false, "the game refused the chat message." end
	end
	return true
end

function TL:OnTarget()
	if not cfg().tactics or InCombatLockdown() or ns.Encounter:Current() then return end
	if ns.get(UnitExists, "target") ~= true or ns.get(UnitCanAttack, "player", "target") ~= true then return end
	if ns.get(UnitIsDeadOrGhost, "target") == true then return end
	local name = ns.get(UnitName, "target")
	local boss = type(name) == "string" and ns.Raids:Find(nil, name)
	if not boss then return end
	local now = GetTime()
	if shownTactics[boss.key] and now - shownTactics[boss.key] < TACTICS_GAP then return end
	shownTactics[boss.key] = now
	self:PrintTactics(boss, false)
end

---------------------------------------------------------------------------------------------------
-- Versioner
---------------------------------------------------------------------------------------------------
function TL:VersionCheck()
	if not groupChannel() then
		ns.print("v%s. You are not in a group, so there is nobody to ask.", ns.VERSION)
		return false
	end
	versions = {}
	if not self:Send("VQ") then
		versions = nil
		ns.print("v%s. The game does not let addons talk to each other here right now.", ns.VERSION)
		return false
	end
	ns.print("asking the group for Svettraid versions...")
	ns.after(3, function()
		local v = versions
		versions = nil
		if not v then return end
		local list = {}
		for name, ver in pairs(v) do table.insert(list, name .. " " .. ver) end
		table.sort(list)
		local total = ns.get(GetNumGroupMembers) or 0
		ns.print("%d of %d in the group have Svettraid: %s", #list, total, #list > 0 and table.concat(list, ", ") or "nobody else")
	end)
	return true
end

---------------------------------------------------------------------------------------------------
function TL:State()
	local low = self:Durability()
	return string.format("combat log %s, durability %s, addon messages %s",
		ns.Encounter:Logging() and "on" or "off", low and (math.floor(low + 0.5) .. "%") or "n/a", canSend and "ok" or "not registered")
end

function TL:OnLogin()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
		local ok, res = pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
		-- Resultatkod: 0 = registrerat, 1 = fanns redan
		canSend = ok and (res == 0 or res == 1 or res == true)
	end
	ns.on("CHAT_MSG_ADDON", function(_, ...) TL:OnMessage(...) end)
	ns.on("START_PLAYER_COUNTDOWN", function(_, _, left)
		left = tonumber(ns.clean(left))
		if left then TL:ShowPull(left) end
	end)
	ns.on("CANCEL_PLAYER_COUNTDOWN", function() TL:ShowPull(0) end)
	ns.every(0.1, "pull", function() TL:PullTick() end)
	ns.on("READY_CHECK", function(_, initiator) TL:OnReadyCheck(initiator) end)
	ns.on("READY_CHECK_CONFIRM", function(_, unit, isReady) TL:OnReadyConfirm(unit, isReady) end)
	ns.on("READY_CHECK_FINISHED", function() TL:OnReadyFinished() end)
	ns.on("PLAYER_TARGET_CHANGED", function() TL:OnTarget() end)
	ns.listen("RAID_ENTERED", function(raid)
		if raid then ns.print("%s (%d players). %s", raid.name, raid.size, raid.note or "") end
		ns.after(3, function() TL:CheckDurability(false) end)
	end)
	-- Pull: nedräkningen är över när fighten börjar
	ns.listen("ENCOUNTER_BEGIN", function(fight)
		if pull then TL:ShowPull(0) end
		ns.Bars:Stop("break")
		local h = fight.boss and ns.Encounter:History(fight.boss.key)
		if h and cfg().results then
			ns.Alert:Feed(string.format("%s: pull %d%s", fight.name, (h.kills or 0) + (h.wipes or 0) + 1,
				h.best and (", best kill " .. ns.formatTime(h.best)) or ""), ns.Alert.COLORS[0], PULL_ICON)
		end
	end)
end
