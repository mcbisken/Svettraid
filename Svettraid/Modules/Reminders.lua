-- Timers räknade från pull. Så gör DBM i Forever: utan combat-logg och bossramar går bossens förmågor
-- inte att se, men de flesta kommer på fasta tider efter ENCOUNTER_START.
--   inbyggda  tiderna i bossdatan (Data/Raids.lua), från de första kill-loggarna: ungefärliga, märkta "~"
--   egna      din lista (ns.db.reminders.list): en text vid en tid, valfritt upprepad, per boss eller alltid
-- En timer visas som stapel när den har LEAD sekunder kvar, och varnar SOON sekunder innan.

local _, ns = ...
local RM = ns.module("Reminders")

local LEAD = 40            -- stapeln visas när så här mycket återstår
local SOON = 5             -- förvarning
local LATE = 1.5           -- en tid som upptäcks så här sent visas ändå
local MIN_EVERY = 5
local MAX_TIME = 3600
local CLOCK = "Interface\\Icons\\INV_Misc_PocketWatch_01"

-- Timers i den pågående fighten: { id, own, text, tip, level, list eller first/every, stop, from, after, halt,
-- next, shown, warned }. En timer utan "at" sover tills dess signal kommer (from).
local running
local counter = 0
local seen, seenFor = {}, nil   -- signalerna i den här fighten ({ key, t }), så att timers kan byggas om mitt i den

local function cfg() return ns.db.reminders end

---------------------------------------------------------------------------------------------------
-- Egna påminnelser
---------------------------------------------------------------------------------------------------
local function finite(v, default)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return default end
	return v
end

-- En påminnelse med alla fält, rätt typer och rimliga gränser (ny tabell)
function RM.Normalize(r)
	if type(r) ~= "table" then r = {} end
	local every = finite(r.every, 0)
	if every <= 0 then every = 0 else every = math.max(MIN_EVERY, math.min(MAX_TIME, math.floor(every + 0.5))) end
	local level = finite(r.level, 2)
	return {
		on = r.on ~= false,
		boss = ns.cleanText(r.boss, 60),                 -- "" = varje fight
		at = math.max(0, math.min(MAX_TIME, finite(r.at, 0))),
		every = every,
		text = ns.cleanText(r.text, 40),
		level = (level >= 2) and 2 or 1,                 -- 2 = stor ruta, 1 = rad i flödet
	}
end

function RM:List() return cfg().list end

function RM:Index(r)
	for i, x in ipairs(cfg().list) do
		if x == r then return i end
	end
	return nil
end

function RM:Add(r)
	local n = RM.Normalize(r)
	table.insert(cfg().list, n)
	ns.fire("REMINDERS_CHANGED")
	return n
end

function RM:Remove(r)
	local i = self:Index(r)
	if not i then return false end
	table.remove(cfg().list, i)
	ns.fire("REMINDERS_CHANGED")
	return true
end

function RM:Set(r, key, value)
	if not self:Index(r) then return nil end
	local draft = ns.copy(r)
	draft[key] = value
	local n = RM.Normalize(draft)
	for k in pairs(r) do r[k] = nil end
	for k, v in pairs(n) do r[k] = v end
	ns.fire("REMINDERS_CHANGED")
	return r
end

function RM:When(r)
	local s = ns.formatTime(r.at)
	if r.every > 0 then s = s .. ", then every " .. r.every .. " s" end
	return s
end

-- /svettraid remind 1:30 Spread out   (för ditt target om det är en känd boss, annars varje fight)
function RM:Quick(rest)
	local when, what = ns.trim(rest):match("^(%S+)%s*(.-)$")
	local at = when and ns.parseTime(when)
	if not at then return nil, "say when, like: /svettraid remind 1:30 Spread out" end
	if ns.trim(what) == "" then return nil, "say what to remind you of, like: /svettraid remind 1:30 Spread out" end
	local bossName = ""
	local target = ns.get(UnitName, "target")
	if type(target) == "string" and ns.get(UnitIsPlayer, "target") ~= true then
		local boss = ns.Raids:Find(nil, target)
		bossName = boss and boss.name or target
	end
	return self:Add({ boss = bossName, at = at, text = what })
end

-- Gäller en egen påminnelse den här fighten?
local function matches(r, fight)
	if r.boss == "" then return true end
	local want = r.boss:lower()
	if fight.name and fight.name:lower():find(want, 1, true) then return true end
	if fight.boss then
		if fight.boss.name:lower():find(want, 1, true) then return true end
		for _, alias in ipairs(fight.boss.names) do
			if alias:find(want, 1, true) or want:find(alias, 1, true) then return true end
		end
	end
	return false
end

---------------------------------------------------------------------------------------------------
-- Fighten
---------------------------------------------------------------------------------------------------
-- Nästa tillfälle efter tiden t (nil = inga fler)
local function nextAfter(x, t)
	local at
	if x.list then
		for _, v in ipairs(x.list) do
			if v > t then at = v break end
		end
	elseif not x.first then
		return nil
	elseif t < x.first then
		at = x.first
	elseif x.every > 0 then
		-- En liten marginal: (t - first) / every hamnar annars ibland strax under ett heltal och ger
		-- samma tillfälle en gång till
		at = x.first + (math.floor((t - x.first) / x.every + 1e-6) + 1) * x.every
	end
	if at and x.stop and at > x.stop then return nil end
	return at
end

local function add(def, own)
	counter = counter + 1
	local x = { id = "rm:" .. counter, own = own, text = def.text, tip = def.tip, level = def.level or 1,
		stop = tonumber(def.stop), from = def.from, after = tonumber(def.after), halt = def.halt }
	if type(def.at) == "table" then
		x.list = def.at
		x.next = def.at[1]
	elseif def.at ~= nil or own then
		x.first = tonumber(def.at) or 0
		x.every = tonumber(def.every) or 0
		x.next = x.first
	else
		-- Bara från en signal: sover tills den kommer
		x.every = tonumber(def.every) or 0
	end
	table.insert(running, x)
end

-- Något syntes på bossens castbar (Modules/Casts.lua): timers som räknas från signalen (from) börjar
-- om från nu, och timers som signalen stoppar (halt) tystnar. Så gör DBM för de bossar där tiden från
-- pull varierar. Ger true om någon timer berördes.
local function apply(key, t)
	local hit = false
	for _, x in ipairs(running) do
		if x.halt == key then
			ns.Bars:StopPrefix(x.id .. ":")
			x.list, x.first, x.next, x.shown, x.busy = nil, nil, nil, nil, nil
			hit = true
		end
		if x.from == key and x.after then
			ns.Bars:StopPrefix(x.id .. ":")
			x.list = nil
			x.first = t + x.after
			x.every = x.every or 0
			x.next = x.first
			x.shown, x.busy = nil, nil
			-- Den gamla stapeln hade redan förvarnat om samma tillfälle: varna inte en gång till
			if x.warned and math.abs(x.warned - x.first) <= SOON + 2 then x.warned = x.first else x.warned = nil end
			hit = true
		end
	end
	return hit
end

function RM:Signal(key)
	if not running or key == nil then return false end
	local t = ns.Encounter:Elapsed()
	if not t then return false end
	table.insert(seen, { key = key, t = t })
	return apply(key, t)
end

function RM:Begin(fight)
	self:End()
	running = {}
	if fight ~= seenFor then seen, seenFor = {}, fight end
	local c = cfg()
	if not c.on then return end
	local boss = fight.boss
	if boss and c.builtin and boss.timers then
		local role = ns.role()
		for _, t in ipairs(boss.timers) do
			if ns.Raids:ForRole(t, role) then add(t, false) end
		end
	end
	for _, r in ipairs(c.list) do
		if r.on ~= false and r.text ~= "" and matches(r, fight) then add(r, true) end
	end
	-- Byggs listan om mitt i fighten (en inställning ändrades): signalerna som redan har synts gäller fortfarande
	for _, s in ipairs(seen) do apply(s.key, s.t) end
end

function RM:End()
	running = nil
	ns.Bars:StopPrefix("rm:")
end

function RM:Running() return running and #running or 0 end

-- Förvarningen när en timer har SOON sekunder kvar (en gång per tillfälle: at)
function RM:Warn(x, at)
	if at then
		if x.warned == at then return end
		x.warned = at
	end
	local title = x.own and x.text or ("~ " .. x.text)
	if x.level >= 2 then
		ns.Alert:Banner({ key = x.id, title = title, fmt = "%s in " .. SOON, sub = x.tip, level = 2, icon = CLOCK, seconds = SOON })
	elseif x.level >= 1 then
		ns.Alert:Banner({ key = x.id, title = title, fmt = "%s in " .. SOON, level = 0, icon = CLOCK })
	end
end

function RM:Update()
	if not running then return end
	local t = ns.Encounter:Elapsed()
	if not t then return end
	for _, x in ipairs(running) do
		-- En stapel i taget per timer: nästa tillfälle visas först när det förra har passerat
		if x.next and not (x.busy and t < x.busy) then
			local left = x.next - t
			if left <= -LATE then
				-- Passerad (t.ex. /reload mitt i fighten): hoppa till nästa
				x.next = nextAfter(x, t)
				x.shown = nil
			elseif left <= LEAD and x.shown ~= x.next then
				x.shown = x.next
				local barID = x.id .. ":" .. tostring(x.next)
				local at = x.next
				x.busy = at
				if left > 0.2 then
					ns.Bars:Start(barID, { text = x.own and x.text or ("~ " .. x.text), icon = CLOCK, seconds = left, soon = SOON,
						color = x.own and { 0.3, 0.75, 1 } or { 0.95, 0.6, 0.15 },
						onSoon = function() RM:Warn(x, at) end })
					-- Kommer den så nära inpå att stapeln aldrig hinner förvarna: varna direkt
					if left <= SOON then self:Warn(x, at) end
				else
					self:Warn(x, at)
				end
				x.next = nextAfter(x, at)
			end
		end
	end
end

function RM:Test(r)
	ns.test(function()
		ns.Alert:Banner({ key = "rm-test", title = r.text ~= "" and r.text or "REMINDER", level = r.level or 2, icon = CLOCK,
			sub = "Test: " .. (r.boss ~= "" and r.boss or "every fight") .. ", " .. RM:When(r) })
	end)
end

function RM:State()
	local c = cfg()
	if not c.on then return "off" end
	local own = 0
	for _, r in ipairs(c.list) do
		if r.on ~= false then own = own + 1 end
	end
	return string.format("%d of your own on, built-in timers %s, %d running", own, c.builtin and "on" or "off", self:Running())
end

function RM:OnLoad()
	local c = cfg()
	if type(c.list) ~= "table" then c.list = {} end
	local good = {}
	for _, r in ipairs(c.list) do
		if type(r) == "table" then table.insert(good, RM.Normalize(r)) end
	end
	wipe(c.list)
	for i, r in ipairs(good) do c.list[i] = r end
end

function RM:OnLogin()
	ns.listen("ENCOUNTER_BEGIN", function(fight) RM:Begin(fight) end)
	ns.listen("ENCOUNTER_OVER", function() RM:End() end)
	ns.listen("BOSS_SIGNAL", function(key) RM:Signal(key) end)
	ns.listen("REMINDERS_CHANGED", function()
		local fight = ns.Encounter:Current()
		if fight then RM:Begin(fight) end
	end)
	ns.every(0.25, "reminders", function() RM:Update() end)
end
