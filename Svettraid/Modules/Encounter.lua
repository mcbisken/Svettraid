-- Vilken boss slåss vi mot, och hur länge? ENCOUNTER_START/ENCOUNTER_END ger id, namn och resultat
-- (läsbara även i strid). Finns ingen encounter (trash-boss, eller om Forever inte skickar händelsen för
-- en boss) känns bossen igen på bossramarna eller ditt target när striden börjar.
-- Klockan är addonets egen. Resultaten sparas per boss (kills, wipes, bästa tid).

local _, ns = ...
local E = ns.module("Encounter")

local BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }
local MIN_FIGHT = 8        -- kortare än så räknas inte som ett försök
local fight                -- { id, name, start, boss, encounter, size }
local last                 -- { name, seconds, success }
local raidKey              -- raiden vi står i (nyckel ur Data/Raids.lua) eller false

function E:Current() return fight end
function E:Boss() return fight and fight.boss or nil end
function E:Elapsed() return fight and (GetTime() - fight.start) or nil end
function E:Last() return last end
function E:InEncounter() return fight ~= nil and fight.encounter end

-- Namnet på en enhet om det går att läsa
local function unitName(unit)
	if ns.get(UnitExists, unit) ~= true then return nil end
	local n = ns.get(UnitName, unit)
	if type(n) == "string" and n ~= "" then return n end
	return nil
end

-- En känd boss bland bossramarna eller som ditt target (om det är i strid: en boss du bara har valt
-- medan ni rensar trash startar ingen fight). Ger bossen, namnet och true om den kom från bossramarna.
function E:ScanBoss()
	for _, unit in ipairs(BOSS_UNITS) do
		local n = unitName(unit)
		local boss = n and ns.Raids:Find(nil, n)
		if boss then return boss, n, true end
	end
	local n = unitName("target")
	local fighting = UnitAffectingCombat and ns.raw(UnitAffectingCombat, "target")
	if n and (ns.isSecret(fighting) or fighting == true) and ns.get(UnitCanAttack, "player", "target") == true
		and ns.get(UnitIsDeadOrGhost, "target") ~= true then
		local boss = ns.Raids:Find(nil, n)
		if boss then return boss, n end
	end
	return nil
end

function E:Begin(id, name, size, encounter)
	if fight then self:End(nil) end
	id = type(id) == "number" and id or nil
	name = type(name) == "string" and name ~= "" and name or nil
	local boss = ns.Raids:Find(id, name)
	local guessed = false
	if not boss then
		boss = self:ScanBoss()
		guessed = boss ~= nil
	end
	fight = { id = id, name = name or (boss and boss.name) or "Unknown boss", start = GetTime(), boss = boss,
		encounter = encounter and true or false, size = type(size) == "number" and size or nil }
	if id and name then ns.db.seen[id] = name end
	-- Kom ihåg ID:t för en boss som kändes igen på namnet. En gissning (bossram eller target) sparas bara
	-- för en boss som saknar encounter-ID i datan: annars säger datan redan emot.
	if id and boss and (not guessed or boss.encounter == nil) then ns.db.encounters[id] = boss.key end
	ns.fire("ENCOUNTER_BEGIN", fight)
	return fight
end

local function historyKey(f)
	if f.boss then return f.boss.key end
	if f.id then return "enc" .. f.id end
	return nil
end

-- success: true = kill, false = wipe, nil = okänt (ingen encounter)
function E:End(success)
	local f = fight
	if not f then return end
	fight = nil
	local seconds = GetTime() - f.start
	last = { name = f.name, seconds = seconds, success = success }
	local key = historyKey(f)
	local h
	if key and seconds >= MIN_FIGHT and success ~= nil then
		h = ns.db.history[key]
		if type(h) ~= "table" then
			h = { kills = 0, wipes = 0 }
			ns.db.history[key] = h
		end
		h.name = f.name
		h.last = seconds
		h.lastResult = success and "kill" or "wipe"
		if success then
			h.kills = (h.kills or 0) + 1
			if not h.best or seconds < h.best then h.best = seconds end
		else
			h.wipes = (h.wipes or 0) + 1
		end
	end
	if h and ns.db.tools.results then
		local pulls = (h.kills or 0) + (h.wipes or 0)
		if success then
			ns.print("%s: |cff40ff40KILL|r in %s (pull %d, best %s).", f.name, ns.formatTime(seconds), pulls, ns.formatTime(h.best))
		else
			ns.print("%s: |cffff4040wipe|r after %s (pull %d).", f.name, ns.formatTime(seconds), pulls)
		end
	end
	ns.fire("ENCOUNTER_OVER", f, success, seconds)
end

function E:History(key) return ns.db.history[key] end

---------------------------------------------------------------------------------------------------
-- Raiden vi står i, och combat-loggen
---------------------------------------------------------------------------------------------------
function E:Raid() return raidKey and ns.Raids:ByKey(raidKey) or nil end

local function instanceName()
	if not GetInstanceInfo then return nil end
	local ok, name, _, _, _, _, _, _, map = pcall(GetInstanceInfo)
	name = ok and ns.clean(name) or nil
	map = ok and ns.clean(map) or nil
	if type(name) ~= "string" or name == "" then name = nil end
	return name, type(map) == "number" and map or nil
end

function E:CheckZone()
	local inRaid = ns.inRaidInstance()
	local raid = inRaid and ns.Raids:Instance(instanceName()) or nil
	local key = raid and raid.key or (inRaid and "unknown" or false)
	local entered = key and key ~= raidKey
	raidKey = key
	-- Combat-loggen (filen Logs\WoWCombatLog.txt, för Warcraft Logs): på i raider om du har valt det
	if LoggingCombat then
		if inRaid and ns.db.tools.logging then
			if ns.get(LoggingCombat) ~= true and pcall(LoggingCombat, true) then
				ns.char.loggingByUs = true
				ns.print("combat logging is on for this raid (Logs\\WoWCombatLog.txt).")
			end
		elseif ns.char.loggingByUs and not (inRaid and ns.db.tools.logging) then
			-- Vi slog på den (sparat per karaktär, så att det överlever /reload): av igen när du lämnar
			-- raiden eller stänger av inställningen
			ns.char.loggingByUs = nil
			if pcall(LoggingCombat, false) then ns.print("combat logging is off again.") end
		end
	end
	if entered then ns.fire("RAID_ENTERED", raid, instanceName()) end
end

function E:Logging() return LoggingCombat and ns.get(LoggingCombat) == true or false end

function E:State()
	if fight then
		return string.format("fight: %s %s%s%s", fight.name, ns.formatTime(GetTime() - fight.start),
			fight.encounter and " (encounter " .. tostring(fight.id) .. ")" or " (no encounter event)",
			fight.boss and ", known boss" or ", no data for this boss")
	elseif last then
		return string.format("last fight: %s %s (%s)", last.name, ns.formatTime(last.seconds),
			last.success == true and "kill" or last.success == false and "wipe" or "ended")
	end
	return "no fight yet"
end

function E:OnLogin()
	ns.on("ENCOUNTER_START", function(_, id, name, _, size)
		E:Begin(ns.clean(id), ns.clean(name), ns.clean(size), true)
	end)
	ns.on("ENCOUNTER_END", function(_, id, name, _, _, success)
		success = ns.clean(success)
		if not fight then
			-- /reload mitt i en fight: resultatet går ändå att spara för en känd boss
			return
		end
		E:End(success == 1 or success == true)
	end)
	-- Utan encounter: en känd boss i bossramarna eller som target när striden börjar
	local function tryStart()
		if fight then return end
		local boss, name = E:ScanBoss()
		if boss then E:Begin(nil, name, nil, false) end
	end
	ns.listen("COMBAT_START", function() ns.after(0.5, tryStart) end)
	ns.on("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() if InCombatLockdown() then tryStart() end end)
	ns.listen("COMBAT_END", function()
		if fight and not fight.encounter then E:End(nil) end
	end)
	ns.every(1, "encounter", function()
		if not fight then return end
		-- En encounter som aldrig fick sitt slut (ingen ENCOUNTER_END): stäng den när striden är över
		if fight.encounter and not InCombatLockdown() and GetTime() - fight.start > 15 then
			local inProgress = C_InstanceEncounter and C_InstanceEncounter.IsEncounterInProgress
			if inProgress and ns.get(inProgress) == false then E:End(nil) end
		end
	end)
	ns.on("PLAYER_ENTERING_WORLD", function()
		if fight then E:End(nil) end
		ns.after(1, function() E:CheckZone() end)
	end)
	ns.on("ZONE_CHANGED_NEW_AREA", function() E:CheckZone() end)
end
