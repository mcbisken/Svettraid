-- Svettraid-tester mot tests/wowmock.lua. Körs av run_tests.py.

local ns = SVETTRAID_NS
local reveal, secret = MOCK.reveal, MOCK.secret

---------------------------------------------------------------------------------------------------
-- Hjälpare
---------------------------------------------------------------------------------------------------
local function endsWith(s, tail) return type(s) == "string" and s:sub(-#tail) == tail end

local function played(file)
	for _, path in ipairs(MOCK.sounds) do
		if endsWith(path, file) then return true end
	end
	return false
end

local function countPlayed(file)
	local n = 0
	for _, path in ipairs(MOCK.sounds) do
		if endsWith(path, file) then n = n + 1 end
	end
	return n
end

local function printedHas(text)
	for _, line in ipairs(MOCK.printed) do
		if line:find(text, 1, true) then return true end
	end
	return false
end

-- Senaste raden i varningsloggen av en sort ("banner"/"feed"), ev. med en viss nyckel
local function shown(kind, key)
	for i = #ns.Alert.log, 1, -1 do
		local e = ns.Alert.log[i]
		if e.kind == kind and (key == nil or e.key == key) then return e end
	end
	return nil
end

local function feedHas(title)
	for _, e in ipairs(ns.Alert.log) do
		if e.kind == "feed" and e.title == title then return true end
	end
	return false
end

local function bar(text)
	for _, b in ipairs(ns.Bars:List()) do
		if b.text == text then return b end
	end
	return nil
end

local function near(a, b, slack) return type(a) == "number" and math.abs(a - b) <= (slack or 0.3) end

local function enterRaid(name, map)
	MOCK.instanceType, MOCK.instanceName, MOCK.instanceMap = "raid", name, map or 0
	MOCK.fire("ZONE_CHANGED_NEW_AREA")
end

local function leaveRaid()
	MOCK.instanceType, MOCK.instanceName, MOCK.instanceMap = "none", "Azeroth", 0
	MOCK.fire("ZONE_CHANGED_NEW_AREA")
end

local function startFight(id, name) MOCK.fire("ENCOUNTER_START", id, name, 242, 20) end
local function endFight(id, name, success) MOCK.fire("ENCOUNTER_END", id, name, 242, 20, success and 1 or 0) end

local BOSS = function(name, target)
	return { name = name, hostile = true, level = -1, target = target }
end

-- Samma utgångsläge för varje test
local function reset()
	if ns.Encounter:Current() then ns.Encounter:End(nil) end
	MOCK.combat, MOCK.secretMode, MOCK.secretNames, MOCK.aurasSecret, MOCK.restricted = false, false, false, false, false
	MOCK.group, MOCK.raid, MOCK.leader, MOCK.role = 0, false, false, "NONE"
	MOCK.units = { player = { name = "Tester", player = true } }
	MOCK.durability, MOCK.timeline, MOCK.journal = {}, {}, {}
	if MOCK.instanceType ~= "none" then leaveRaid() end
	ns.db.where = "always"
	ns.db.sound.on, ns.db.sound.speak = true, "off"
	ns.db.warn.on, ns.db.warn.min, ns.db.warn.sound, ns.db.warn.flash, ns.db.warn.emotes = true, 1, true, true, true
	ns.db.casts.on, ns.db.casts.sound, ns.db.casts.speak, ns.db.casts.signals = true, false, false, true
	ns.db.timeline.on, ns.db.timeline.soon = true, true
	local oy = ns.db.onYou
	oy.whisper, oy.target, oy.targetTanks, oy.debuffs, oy.private, oy.sound, oy.debuffFilter = true, true, false, true, true, "voice", "boss"
	oy.size = 56
	MOCK.addonResult = nil
	if ns.char.loggingByUs then ns.char.loggingByUs = nil end
	MOCK.logging = false
	ns.db.reminders.on, ns.db.reminders.builtin = true, true
	wipe(ns.db.reminders.list)
	local t = ns.db.tools
	t.logging, t.durability, t.durabilityPct, t.readyCheck, t.tactics, t.pullSync, t.results, t.pullSeconds = false, true, 30, true, true, true, true, 10
	wipe(ns.db.off)
	wipe(ns.db.history)
	ns.char.role = "auto"
	ns.fire("REMINDERS_CHANGED")
	ns.fire("ONYOU_CHANGED")
	ns.Bars:StopPrefix("")
	MOCK.tick(4)          -- förbi ljudspärrar och fördröjda uppgifter
	ns.Alert:Clear()
	wipe(ns.Alert.log)
	MOCK.printed, MOCK.sounds, MOCK.kits, MOCK.spoken, MOCK.addonMsgs, MOCK.chat, MOCK.countdowns = {}, {}, {}, {}, {}, {}, {}
	MOCK.errors = {}
end

local function T(name, fn)
	TEST(name, function()
		reset()
		fn()
	end)
end

local khalith, chillhowl = ns.Raids:Boss("khalith"), ns.Raids:Boss("chillhowl")

---------------------------------------------------------------------------------------------------
-- Kärnan
---------------------------------------------------------------------------------------------------
T("core: modules and defaults", function()
	for _, name in ipairs({ "Sound", "Alert", "Bars", "Encounter", "Warnings", "Timeline", "Casts", "OnYou", "Reminders", "Tools",
		"Journal", "Report", "Options" }) do
		CHECK(type(ns[name]) == "table", "module " .. name)
	end
	EQ(ns.VERSION, MOCK.version, "version from the TOC")
	CHECK(ns.VERSION:match("^%d+%.%d+%.%d+$"), "version looks like x.y.z")
	EQ(SvettraidDB, ns.db, "saved variables")
	EQ(type(ns.db.frames.alert), "table", "frame defaults")
	EQ(type(SlashCmdList.SVETTRAID), "function", "slash command")
end)

T("core: secret values never leak into logic", function()
	local s = secret("x")
	CHECK(ns.isSecret(s), "isSecret")
	CHECK(not ns.isSecret("x"), "plain is not secret")
	EQ(ns.clean(s), nil, "clean(secret)")
	EQ(ns.clean("a"), "a", "clean(plain)")
	CHECK(ns.has(s), "has(secret)")
	CHECK(not ns.has(""), "has('')")
	CHECK(not ns.has(nil), "has(nil)")
	EQ(ns.get(function() return s end), nil, "get drops a secret")
	CHECK(rawequal(ns.raw(function() return s end), s), "raw keeps it")
	EQ(ns.get(function() error("boom") end), nil, "get survives an error")
	EQ(ns.field({ a = s, b = 2 }, "a"), nil, "field drops a secret")
	EQ(ns.field({ a = s, b = 2 }, "b"), 2, "field keeps plain")
	CHECK(rawequal(ns.rawField({ a = s }, "a"), s), "rawField keeps it")
	EQ(ns.field(s, "a"), nil, "field on a secret table")
end)

T("core: time and text helpers", function()
	EQ(ns.parseTime("1:30"), 90, "1:30")
	EQ(ns.parseTime("90"), 90, "90")
	EQ(ns.parseTime("90s"), 90, "90s")
	EQ(ns.parseTime("2m"), 120, "2m")
	EQ(ns.parseTime("1m30s"), 90, "1m30s")
	EQ(ns.parseTime("abc"), nil, "abc")
	EQ(ns.parseTime("99999"), 3600, "capped")
	EQ(ns.formatTime(95), "1:35", "format")
	EQ(ns.formatTime(-3), "0:00", "format negative")
	EQ(ns.cleanText("  a|cffff0000b|r\n ", 20), "acffff0000br", "no pipes or control characters")
	EQ(#ns.cleanText(string.rep("x", 200), 40), 40, "cut")
	EQ(ns.cleanText(nil), "", "nil")
end)

T("core: unknown events do not break loading", function()
	MOCK.unknownEvents.NOT_AN_EVENT = true
	EQ(ns.on("NOT_AN_EVENT", function() end), false, "ns.on reports failure")
	EQ(ns.events.NOT_AN_EVENT, false, "recorded")
end)

T("core: role and where", function()
	EQ(ns.role(), "dps", "default role")
	MOCK.role = "TANK"
	EQ(ns.role(), "tank", "group role")
	ns.char.role = "healer"
	EQ(ns.role(), "healer", "chosen role wins")
	ns.db.where = "raid"
	CHECK(not ns.allowed(), "raid only: not outside")
	enterRaid("Hyjal Summit", 2981)
	CHECK(ns.allowed(), "raid only: in a raid")
	leaveRaid()
	ns.db.where = "group"
	CHECK(not ns.allowed(), "group: alone outside")
	MOCK.group = 5
	CHECK(ns.allowed(), "group: in a group")
end)

---------------------------------------------------------------------------------------------------
-- Bossdatan
---------------------------------------------------------------------------------------------------
local KINDS = { you = 1, move = 1, spread = 1, tank = 1, dispel = 1, interrupt = 1, adds = 1, fear = 1, frontal = 1, raid = 1,
	phase = 1, burn = 1, info = 1 }
local ROLES = { tank = 1, healer = 1, dps = 1 }
local SIGNALS = { channel = 1, done = 1, long = 1, untargetable = 1, ["return"] = 1 }

T("data: every boss and ability is well formed", function()
	local bossKeys, encounters, bosses = {}, {}, 0
	for _, raid in ipairs(ns.Raids:All()) do
		CHECK(type(raid.key) == "string" and type(raid.name) == "string" and type(raid.size) == "number", "raid fields")
		CHECK(type(raid.map) == "number", raid.key .. " has a map ID")
		CHECK(#raid.zones > 0, raid.key .. " has zone names")
		for _, boss in ipairs(raid.bosses) do
			bosses = bosses + 1
			local id = raid.key .. "/" .. tostring(boss.key)
			CHECK(not bossKeys[boss.key], id .. ": unique key")
			bossKeys[boss.key] = true
			CHECK(type(boss.name) == "string" and boss.name ~= "", id .. ": name")
			CHECK(type(boss.summary) == "string" and boss.summary ~= "", id .. ": summary")
			CHECK(type(boss.names) == "table" and #boss.names > 0, id .. ": names")
			for _, alias in ipairs(boss.names) do
				EQ(alias, alias:lower(), id .. ": alias is lower case")
			end
			EQ(boss.raid, raid, id .. ": raid link")
			if boss.encounter then
				CHECK(not encounters[boss.encounter], id .. ": unique encounter ID")
				encounters[boss.encounter] = true
			else
				CHECK(boss.unverified, id .. ": only unkilled bosses lack an encounter ID")
			end
			CHECK(type(boss.tips) == "table" and type(boss.tips.all) == "table" and #boss.tips.all > 0, id .. ": tips for all")
			local keys = {}
			CHECK(#boss.abilities > 0, id .. ": abilities")
			for _, a in ipairs(boss.abilities) do
				local aid = id .. ":" .. tostring(a.key)
				CHECK(type(a.key) == "string" and not keys[a.key], aid .. ": unique key")
				keys[a.key] = true
				CHECK(type(a.name) == "string" and a.name ~= "", aid .. ": name")
				CHECK(KINDS[a.kind], aid .. ": kind " .. tostring(a.kind))
				CHECK(type(a.level) == "number" and a.level >= 0 and a.level <= 3, aid .. ": level")
				CHECK(type(a.text) == "string" and #a.text > 10, aid .. ": text")
				CHECK(a.roles == nil or ROLES[a.roles], aid .. ": roles")
				for _, sid in ipairs(ns.Raids:IDs(a)) do
					CHECK(type(sid) == "number" and sid > 0 and sid == math.floor(sid), aid .. ": spell ID")
				end
				if a.you then
					CHECK(#ns.Raids:IDs(a) > 0, aid .. ": an 'on you' debuff needs a spell ID for its sound")
					EQ(a.level, 3, aid .. ": 'on you' is level 3")
				end
				if a.voice then CHECK(ns.OnYou.VOICES[a.voice], aid .. ": voice " .. tostring(a.voice)) end
			end
			CHECK(boss.unverified or (type(boss.stats) == "string" and #boss.stats > 10), id .. ": stats from the logs")
			local sigKeys = {}
			for i, s in ipairs(boss.signals or {}) do
				local sid = id .. " signal " .. i
				CHECK(type(s.key) == "string" and not sigKeys[s.key], sid .. ": unique key")
				sigKeys[s.key] = true
				CHECK(SIGNALS[s.on], sid .. ": on " .. tostring(s.on))
				CHECK(type(s.label) == "string" and #s.label > 10, sid .. ": label")
				if s.on == "done" then CHECK(type(s.min) == "number" and type(s.max) == "number" and s.min < s.max, sid .. ": min and max") end
				if s.on == "long" then CHECK(type(s.at) == "number" and s.at > 0, sid .. ": at") end
				if s.on == "channel" or s.on == "done" or s.on == "long" then
					CHECK(type(s.gap) == "number" and s.gap > 0, sid .. ": the same cast arrives several times, so it needs a gap")
				end
				CHECK(s.text == nil or (type(s.text) == "string" and type(s.level) == "number" and s.level >= 0 and s.level <= 2), sid .. ": text needs a level")
				CHECK(s.ability == nil or ns.Raids:Ability(boss, s.ability), sid .. ": ability")
				CHECK(s.feed == nil or s.feed:find("%s", 1, true), sid .. ": feed has a place for the name")
			end
			-- Två signaler av samma sort med överlappande längder går inte att skilja åt
			for i, a in ipairs(boss.signals or {}) do
				for j, b in ipairs(boss.signals) do
					if i < j and a.on == "done" and b.on == "done" then CHECK(a.max < b.min or b.max < a.min, id .. ": cast lengths overlap") end
					if i < j and a.on == b.on and a.on ~= "done" then CHECK(false, id .. ": two signals on " .. a.on) end
				end
			end
			for i, t in ipairs(boss.timers or {}) do
				local tid = id .. " timer " .. i
				CHECK(type(t.text) == "string" and t.text ~= "" and #t.text <= 28, tid .. ": short text")
				CHECK(type(t.level) == "number" and t.level >= 0 and t.level <= 2, tid .. ": level")
				CHECK(t.roles == nil or ROLES[t.roles], tid .. ": roles")
				if type(t.at) == "table" then
					local prev = -1
					for _, at in ipairs(t.at) do
						CHECK(type(at) == "number" and at > prev, tid .. ": list rises")
						prev = at
					end
					CHECK(t.every == nil, tid .. ": a list does not repeat")
				elseif t.at == nil then
					CHECK(t.from ~= nil, tid .. ": a timer without a time needs a signal")
					CHECK(t.every == nil or (type(t.every) == "number" and t.every >= 5), tid .. ": every")
				else
					CHECK(type(t.at) == "number" and t.at >= 0, tid .. ": at")
					CHECK(t.every == nil or (type(t.every) == "number" and t.every >= 5), tid .. ": every")
				end
				-- En timer som räknas från en signal, eller stoppas av en: signalen ska finnas hos bossen
				if t.from ~= nil then
					CHECK(ns.Raids:Signal(boss, t.from), tid .. ": from names a signal of this boss")
					CHECK(type(t.after) == "number" and t.after > 0, tid .. ": from needs after")
				else
					CHECK(t.after == nil, tid .. ": after needs from")
				end
				CHECK(t.halt == nil or ns.Raids:Signal(boss, t.halt), tid .. ": halt names a signal of this boss")
				CHECK(t.stop == nil or type(t.stop) == "number", tid .. ": stop")
			end
		end
	end
	EQ(#ns.Raids:All(), 3, "three raids")
	EQ(bosses, 13 + 9 + 1, "boss count")
end)

T("data: finding a boss", function()
	EQ(ns.Raids:Find(3489, nil), khalith, "by encounter ID")
	EQ(ns.Raids:Find(3491, "whatever the client calls it"), chillhowl, "ID wins over name")
	EQ(ns.Raids:Find(nil, "Khalith the Dreadspinner"), khalith, "by name")
	EQ(ns.Raids:Find(nil, "Broodweaver Arrax"), khalith, "by the second boss' name")
	EQ(ns.Raids:Find(nil, "KHALITH"), khalith, "case")
	EQ(ns.Raids:Find(nil, "The Restoration of Ala\226\128\153ro").key, "minderel", "curly apostrophe")
	EQ(ns.Raids:Find(nil, "Valdrus Blackthorne").key, "wildking", "encounter alias")
	EQ(ns.Raids:Find(nil, "Onyxia").key, "onyxia", "onyxia")
	EQ(ns.Raids:Find(nil, "Anarak the Unrelated"), nil, "whole words only")
	EQ(ns.Raids:Find(nil, "Defias Pillager"), nil, "unknown")
	EQ(ns.Raids:Find(nil, ""), nil, "empty")
	EQ(ns.Raids:Find(999999, nil), nil, "unknown ID")
	ns.db.encounters[4242] = "amethrax"
	EQ(ns.Raids:Find(4242, nil).key, "amethrax", "an ID the game reported earlier")
	ns.db.encounters[4242] = nil
	EQ(ns.Raids:Instance("The Barrow Deeps").key, "barrow", "instance by name")
	EQ(ns.Raids:Instance("Le nom francais", 2981).key, "hyjal", "instance by map ID")
	EQ(ns.Raids:Instance("Deadmines"), nil, "unknown instance")
	EQ(ns.Raids:BySpell(1308207).ability.key, "fixate", "by spell ID")
	EQ(ns.Raids:BySpell(1308207).boss, khalith, "by spell ID: boss")
	EQ(ns.Raids:BySpell(1), nil, "unknown spell")
	EQ(ns.Raids:Match(khalith, "Khalith begins to FIXATE on Tester!").key, "fixate", "ability named in a text")
	EQ(ns.Raids:Match(khalith, "nothing here"), nil, "no ability named")
end)

T("data: tips and roles", function()
	local tank, dps = ns.Raids:Tips(khalith, "tank"), ns.Raids:Tips(khalith, "dps")
	CHECK(#dps > #khalith.tips.all and #tank > #khalith.tips.all, "each role gets its own lines for Khalith")
	CHECK(dps[#dps]:find("Kill Arrax first", 1, true), "the dps line")
	CHECK(tank[#tank]:find("One tank", 1, true), "the tank line")
	local pierce = ns.Raids:Ability(khalith, "pierce")
	CHECK(ns.Raids:ForRole(pierce, "tank"), "tank ability for a tank")
	CHECK(not ns.Raids:ForRole(pierce, "dps"), "tank ability not for dps")
	CHECK(ns.Raids:ForRole(ns.Raids:Ability(khalith, "fixate"), "healer"), "no role = everyone")
	local fixate = ns.Raids:Ability(khalith, "fixate")
	CHECK(ns.Raids:Enabled(khalith, fixate), "on by default")
	ns.Raids:SetEnabled(khalith, fixate, false)
	CHECK(not ns.Raids:Enabled(khalith, fixate), "off")
	EQ(ns.db.off["khalith:fixate"], true, "saved")
	ns.Raids:SetEnabled(khalith, fixate, true)
	EQ(ns.db.off["khalith:fixate"], nil, "on again leaves no entry")
end)

---------------------------------------------------------------------------------------------------
-- Fighten
---------------------------------------------------------------------------------------------------
T("encounter: kill and wipe history", function()
	startFight(3489, "Khalith the Dreadspinner")
	local f = ns.Encounter:Current()
	CHECK(f and f.boss == khalith and f.encounter, "fight with a known boss")
	EQ(ns.db.seen[3489], "Khalith the Dreadspinner", "seen")
	MOCK.tick(30)
	CHECK(near(ns.Encounter:Elapsed(), 30), "elapsed")
	endFight(3489, "Khalith the Dreadspinner", true)
	EQ(ns.Encounter:Current(), nil, "over")
	local h = ns.db.history.khalith
	CHECK(h and h.kills == 1 and h.wipes == 0, "one kill")
	CHECK(near(h.best, 30), "best time")
	CHECK(printedHas("KILL"), "kill line in chat")
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.tick(20)
	endFight(3489, "Khalith the Dreadspinner", false)
	EQ(h.wipes, 1, "one wipe")
	CHECK(near(h.best, 30), "a wipe does not touch the best time")
	EQ(h.lastResult, "wipe", "last result")
	CHECK(printedHas("wipe"), "wipe line in chat")
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.tick(3)
	endFight(3489, "Khalith the Dreadspinner", false)
	EQ(h.wipes, 1, "a reset after 3 s is not a pull")
end)

T("encounter: unknown bosses and names", function()
	startFight(7777, "Broodweaver Arrax")
	EQ(ns.Encounter:Boss(), khalith, "matched by name")
	EQ(ns.db.encounters[7777], "khalith", "the ID is remembered")
	ns.Encounter:End(nil)
	ns.db.encounters[7777] = nil
	startFight(9999, "Some New Boss")
	local f = ns.Encounter:Current()
	CHECK(f and f.boss == nil and f.name == "Some New Boss", "unknown boss still gets a fight")
	MOCK.tick(12)
	endFight(9999, "Some New Boss", true)
	CHECK(ns.db.history.enc9999 and ns.db.history.enc9999.kills == 1, "history by encounter ID")
	startFight(secret(1), secret("x"))
	CHECK(ns.Encounter:Current() ~= nil, "secret arguments do not break it")
end)

T("encounter: without an encounter event", function()
	MOCK.units.target = BOSS("Chillhowl", "player")
	MOCK.combat = true
	MOCK.fire("PLAYER_REGEN_DISABLED")
	MOCK.tick(1)
	local f = ns.Encounter:Current()
	CHECK(f and f.boss == chillhowl and not f.encounter, "started from the target")
	MOCK.tick(20)
	MOCK.combat = false
	MOCK.fire("PLAYER_REGEN_ENABLED")
	EQ(ns.Encounter:Current(), nil, "ends with combat")
	EQ(ns.db.history.chillhowl, nil, "no result known, nothing saved")
	MOCK.units.target = { name = "Defias Pillager", hostile = true, level = 20 }
	MOCK.combat = true
	MOCK.fire("PLAYER_REGEN_DISABLED")
	MOCK.tick(1)
	EQ(ns.Encounter:Current(), nil, "trash is not a fight")
end)

T("encounter: raid detection and combat log", function()
	enterRaid("The Barrow Deeps", 3052)
	EQ(ns.Encounter:Raid().key, "barrow", "raid known")
	CHECK(printedHas("The Barrow Deeps"), "raid line in chat")
	EQ(MOCK.logging, false, "logging stays off by default")
	leaveRaid()
	EQ(ns.Encounter:Raid(), nil, "left")
	ns.db.tools.logging = true
	enterRaid("Hyjal Summit", 2981)
	EQ(MOCK.logging, true, "logging on in a raid")
	leaveRaid()
	EQ(MOCK.logging, false, "and off again outside")
end)

---------------------------------------------------------------------------------------------------
-- Varningsrutan och staplarna
---------------------------------------------------------------------------------------------------
T("alert: levels, priority and sounds", function()
	CHECK(ns.Alert:Banner({ key = "a", title = "HIGH", level = 2 }), "level 2 shows")
	EQ(ns.Alert:Current().level, 2, "current")
	CHECK(played("Warning.ogg"), "level 2 sound")
	CHECK(not SvettraidFlash:IsShown() or SvettraidFlash:GetAlpha() == 0, "no flash for level 2")
	CHECK(not ns.Alert:Banner({ key = "b", title = "medium", level = 1 }), "a lower level goes to the feed")
	EQ(ns.Alert:Current().key, "a", "the higher one stays")
	CHECK(feedHas("medium"), "in the feed")
	CHECK(ns.Alert:Banner({ key = "c", title = "ON YOU", level = 3 }), "level 3 takes over")
	CHECK(played("Alarm.ogg"), "alarm")
	CHECK(SvettraidFlash:IsShown(), "flash")
	EQ(SvettraidAlert.title:GetText(), "ON YOU", "title")
	MOCK.tick(5)
	EQ(ns.Alert:Current(), nil, "expires")
	CHECK(not SvettraidAlert:IsShown(), "hidden")
	CHECK(not ns.Alert:Banner({ key = "d", title = "low", level = 0 }), "level 0 is feed only")
	CHECK(played("Soft.ogg"), "level 0 sound")
end)

T("alert: same warning twice is one sound", function()
	ns.Alert:Banner({ key = "same", title = "X", level = 2 })
	MOCK.tick(0.5)
	ns.Alert:Banner({ key = "same", title = "X", level = 2 })
	EQ(countPlayed("Warning.ogg"), 1, "one sound")
	MOCK.tick(2)
	ns.Alert:Banner({ key = "same", title = "X", level = 2 })
	EQ(countPlayed("Warning.ogg"), 2, "again after the gap")
end)

T("alert: where, sound off, read aloud, secret text", function()
	ns.db.where = "raid"
	CHECK(not ns.Alert:Banner({ key = "w", title = "X", level = 3 }), "not outside a raid")
	EQ(#MOCK.sounds, 0, "silent")
	CHECK(ns.test(function() CHECK(ns.Alert:Banner({ key = "w2", title = "X", level = 3 }), "tests always show") end), "ns.test")
	ns.db.where = "always"
	MOCK.tick(6)
	MOCK.sounds = {}
	ns.db.sound.on = false
	ns.Alert:Banner({ key = "q", title = "X", level = 3 })
	EQ(#MOCK.sounds, 0, "sound off")
	ns.db.sound.on = true
	MOCK.tick(6)
	ns.db.sound.speak = "high"
	ns.Alert:Banner({ key = "s1", title = "Medium thing", level = 1 })
	EQ(#MOCK.spoken, 0, "level 1 is not read with 'high'")
	MOCK.tick(6)
	local s = secret("Secret boss text")
	ns.Alert:Banner({ key = "s2", title = s, level = 2 })
	CHECK(rawequal(MOCK.spoken[1], s), "the secret text goes to the game's voice untouched")
	CHECK(rawequal(SvettraidAlert.title:GetText(), s), "and to the box untouched")
	EQ(shown("banner", "s2").title, nil, "the log does not keep secret text")
end)

T("bars: run, warn, finish", function()
	local soon, done = 0, 0
	ns.Bars:Start("t1", { text = "One", seconds = 8, onSoon = function() soon = soon + 1 end, onDone = function() done = done + 1 end })
	EQ(ns.Bars:Count(), 1, "one bar")
	CHECK(SvettraidBars:IsShown(), "shown")
	MOCK.tick(2)
	CHECK(near(ns.Bars:Remaining("t1"), 6), "remaining")
	EQ(soon, 0, "not soon yet")
	MOCK.tick(1.5)
	EQ(soon, 1, "soon at 5 s")
	MOCK.tick(5)
	EQ(done, 1, "done")
	EQ(ns.Bars:Count(), 0, "gone")
	CHECK(not SvettraidBars:IsShown(), "hidden")
	EQ(ns.Bars:Start("bad", { text = "x", seconds = 0 }), nil, "zero seconds")
	EQ(ns.Bars:Start("bad", { text = "x", seconds = "abc" }), nil, "not a number")
end)

T("bars: pause, resume, prefix, many", function()
	ns.Bars:Start("p", { text = "P", seconds = 10 })
	MOCK.tick(2)
	CHECK(ns.Bars:Pause("p"), "pause")
	MOCK.tick(5)
	CHECK(near(ns.Bars:Remaining("p"), 8), "time stands still")
	CHECK(ns.Bars:Resume("p"), "resume")
	MOCK.tick(3)
	CHECK(near(ns.Bars:Remaining("p"), 5), "runs again")
	CHECK(ns.Bars:Resume("p", 12), "resume with a new time")
	CHECK(near(ns.Bars:Remaining("p"), 12), "new time")
	ns.Bars:Start("x:1", { text = "a", seconds = 5 })
	ns.Bars:Start("x:2", { text = "b", seconds = 6 })
	CHECK(ns.Bars:StopPrefix("x:"), "stop by prefix")
	EQ(ns.Bars:Count(), 1, "only p left")
	for i = 1, 14 do ns.Bars:Start("m" .. i, { text = secret("s" .. i), icon = secret(1), seconds = 10 + i }) end
	EQ(ns.Bars:Count(), 15, "more than fit")
	MOCK.tick(1)
	EQ(ns.Bars:List()[1].id, "m1", "sorted by time left")
end)

---------------------------------------------------------------------------------------------------
-- Spelets egna varningar
---------------------------------------------------------------------------------------------------
T("warnings: the game's boss warning, secret", function()
	local text = secret("%s casts Doom on %s")
	MOCK.fire("ENCOUNTER_WARNING", { text = text, casterName = secret("Boss"), targetName = secret("You"), iconFileID = secret(5),
		severity = 2, duration = 4, shouldShowWarning = true, isDeadly = secret(true) })
	local cur = ns.Alert:Current()
	CHECK(cur and cur.level == 2, "level from severity")
	CHECK(rawequal(SvettraidAlert.title:GetText(), text), "secret text passed on untouched")
	EQ(SvettraidAlert.deadly:GetAlpha(), 1, "deadly ring lit by the game")
	CHECK(played("Warning.ogg"), "sound")
	EQ(ns.Warnings.seen.warning, 1, "counted")
end)

T("warnings: the game's boss warning, readable and filtered", function()
	local before = ns.Warnings.seen.warning
	MOCK.fire("ENCOUNTER_WARNING", { text = "%s casts Doom on %s", casterName = "Boss", targetName = "You", severity = 1, duration = 3,
		shouldShowWarning = true })
	EQ(SvettraidAlert.title:GetText(), "Boss casts Doom on You", "formatted like the game does")
	EQ(ns.Alert:Current().level, 1, "medium")
	MOCK.tick(5)
	MOCK.fire("ENCOUNTER_WARNING", { text = "minor", severity = 0, shouldShowWarning = true })
	EQ(ns.Alert:Current(), nil, "below the chosen level: no box")
	CHECK(feedHas("minor"), "but in the feed")
	ns.db.warn.min = 0
	MOCK.tick(3)
	MOCK.fire("ENCOUNTER_WARNING", { text = "minor two", severity = 0, shouldShowWarning = true })
	EQ(ns.Alert:Current() and ns.Alert:Current().level, 1, "the lowest level chosen: a box, not only the feed")
	EQ(SvettraidAlert.title:GetText(), "minor two", "with its text")
	wipe(ns.Alert.log)
	MOCK.fire("ENCOUNTER_WARNING", { text = "hidden", severity = 2, shouldShowWarning = false })
	EQ(#ns.Alert.log, 0, "the game's own setting hides it")
	ns.db.warn.on = false
	MOCK.fire("ENCOUNTER_WARNING", { text = "off", severity = 2, shouldShowWarning = true })
	EQ(#ns.Alert.log, 0, "turned off")
	EQ(ns.Warnings.seen.warning, before + 5, "all counted")
	ns.db.warn.on, ns.db.warn.sound = true, false
	MOCK.tick(6)
	MOCK.sounds = {}
	MOCK.fire("ENCOUNTER_WARNING", { text = "quiet", severity = 2, shouldShowWarning = true })
	CHECK(shown("banner") ~= nil and shown("banner").title == "quiet", "shown")
	EQ(#MOCK.sounds, 0, "without a sound when sounds per level are off")
	MOCK.fire("ENCOUNTER_WARNING", secret("x"))
	MOCK.fire("ENCOUNTER_WARNING", nil)
end)

T("warnings: boss whisper is an alarm", function()
	local text = secret("%s is the target!")
	MOCK.fire("RAID_BOSS_WHISPER", text, secret("Tester"), 5, true)
	local e = shown("banner", "whisper")
	CHECK(e and e.level == 3, "level 3")
	EQ(SvettraidAlert.title:GetText(), "ON YOU!", "title")
	CHECK(rawequal(SvettraidAlert.sub:GetText(), text), "the whisper itself under it")
	CHECK(played("Alarm.ogg"), "alarm")
	CHECK(SvettraidFlash:IsShown(), "flash")
	MOCK.tick(6)
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.fire("RAID_BOSS_WHISPER", "Khalith begins to Fixate on %s!", "Tester", 5, true)
	EQ(SvettraidAlert.title:GetText(), "FIXATE ON YOU!", "the ability is named when the text can be read")
	EQ(SvettraidAlert.sub:GetText(), "Khalith begins to Fixate on Tester!", "name filled in")
	MOCK.tick(6)
	wipe(ns.Alert.log)
	ns.db.onYou.whisper = false
	MOCK.fire("RAID_BOSS_WHISPER", "again", "Tester", 5, true)
	EQ(#ns.Alert.log, 0, "off")
end)

T("warnings: boss emotes", function()
	MOCK.fire("RAID_BOSS_EMOTE", "%s takes in a deep breath...", "Onyxia", 5, true)
	CHECK(feedHas("Onyxia takes in a deep breath..."), "emote in the feed")
	startFight(1084, "Onyxia")
	MOCK.fire("RAID_BOSS_EMOTE", "Onyxia uses Deep Breath!", "Onyxia", 5, true)
	local e = shown("banner", "emote-deep")
	CHECK(e and e.title == "DEEP BREATH" and e.level == 2, "an emote naming an ability becomes its warning")
	wipe(ns.Alert.log)
	MOCK.fire("RAID_BOSS_EMOTE", secret("secret emote %s"), secret("x"), 5, true)
	EQ(#ns.Alert.log, 1, "a secret emote is still shown")
	ns.db.warn.emotes = false
	MOCK.fire("RAID_BOSS_EMOTE", "quiet", "x", 5, true)
	EQ(#ns.Alert.log, 1, "off")
end)

T("warnings: hiding the game's own text", function()
	ns.db.warn.hideBlizzard = true
	ns.Warnings:ApplyBlizzard()
	EQ(MOCK.warningsShown, false, "hidden")
	ns.db.warn.hideBlizzard = false
	ns.Warnings:ApplyBlizzard()
	EQ(MOCK.warningsShown, true, "shown again")
	CHECK(ns.Warnings:State():find("not available", 1, true), "state says the client does not send them")
end)

T("timeline: the game's timeline becomes bars", function()
	local name = secret("Doom")
	MOCK.timeline[5] = { state = 0, remaining = 18 }
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_ADDED", { id = 5, source = 0, duration = 20, spellName = name, iconFileID = secret(9) })
	CHECK(near(ns.Bars:Remaining("tl:5"), 18), "time left from the game")
	CHECK(rawequal(ns.Bars:Get("tl:5").text, name), "secret name passed on")
	MOCK.timeline[5].state = 1
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", 5)
	MOCK.tick(3)
	CHECK(near(ns.Bars:Remaining("tl:5"), 18), "paused")
	MOCK.timeline[5] = { state = 0, remaining = 12 }
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", 5)
	CHECK(near(ns.Bars:Remaining("tl:5"), 12), "resumed with the game's time")
	MOCK.tick(7.5)
	CHECK(shown("feed") ~= nil, "a line when it is 5 s away")
	CHECK(played("Soft.ogg"), "soft sound")
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_REMOVED", 5)
	EQ(ns.Bars:Get("tl:5"), nil, "removed")
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_ADDED", { id = 6, source = 1, duration = 20 })
	EQ(ns.Bars:Get("tl:6"), nil, "script events are not the boss'")
	ns.db.timeline.on = false
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_ADDED", { id = 7, source = 0, duration = 20 })
	EQ(ns.Bars:Get("tl:7"), nil, "off")
	ns.db.timeline.on = true
	MOCK.fire("ENCOUNTER_TIMELINE_EVENT_ADDED", { id = 8, source = 0, duration = 20, spellName = "x" })
	startFight(3489, "Khalith the Dreadspinner")
	endFight(3489, "Khalith the Dreadspinner", false)
	EQ(ns.Bars:Get("tl:8"), nil, "cleared when the fight ends")
end)

---------------------------------------------------------------------------------------------------
-- Bossens casts
---------------------------------------------------------------------------------------------------
T("casts: a boss cast in a raid (everything secret)", function()
	MOCK.spells[1308207] = { name = "Fixate", icon = 136071 }
	MOCK.units.target = BOSS("Khalith the Dreadspinner", "player")
	MOCK.units.target.cast = { name = "Fixate", icon = 136071 }
	MOCK.units.target.spellTarget = "Tester"
	MOCK.secretMode, MOCK.secretNames = true, true
	local seen = ns.Casts.seen
	MOCK.fire("UNIT_SPELLCAST_START", "target", secret("guid"), secret(1308207), 1)
	local f = SvettraidCasts
	CHECK(f:IsShown(), "cast frame shown")
	CHECK(ns.isSecret(f.name:GetText()) and reveal(f.name:GetText()) == "Fixate", "the game fills in the name")
	EQ(reveal(f.icon.__texture), 136071, "and the icon")
	EQ(reveal(f.target:GetText()), "on Tester", "who it is aimed at")
	EQ(f.you:GetAlpha(), 1, "ON YOU lit")
	CHECK(f.you.__alphaSecret, "...by the game, from a secret answer")
	CHECK(f.bar.__duration ~= nil, "cast bar driven by the game's duration object")
	EQ(shown("banner", "cast-you"), nil, "no alarm: the addon cannot know")
	EQ(ns.Casts.seen, seen + 1, "counted")
	MOCK.fire("UNIT_SPELLCAST_START", "nameplate3", secret("guid"), secret(1308207), 1)
	EQ(ns.Casts.seen, seen + 1, "the same cast on another token is not counted twice")
	MOCK.tick(1)
	MOCK.fire("UNIT_SPELLCAST_STOP", "target", secret("guid"), secret(1308207), 1)
	CHECK(not f:IsShown(), "hidden when the cast stops")
	MOCK.units.target.target = "raid1"
	MOCK.units.raid1 = { name = "Other", player = true }
	MOCK.fire("UNIT_SPELLCAST_START", "target", secret("guid"), secret(1308207), 1)
	EQ(f.you:GetAlpha(), 0, "not lit when it is on someone else")
	MOCK.tick(11)
	CHECK(not f:IsShown(), "hides by itself if no stop comes")
end)

T("casts: readable spell IDs give the ability's own warning", function()
	MOCK.spells[1308207] = { name = "Fixate", icon = 136071 }
	MOCK.spells[1292327] = { name = "Dreadful Pierce", icon = 1 }
	MOCK.units.target = BOSS("Khalith the Dreadspinner", "player")
	MOCK.units.target.cast = { name = "Fixate", icon = 136071 }
	local readable = ns.Casts.readable
	MOCK.fire("UNIT_SPELLCAST_START", "target", "guid", 1308207, 1)
	EQ(ns.Casts.readable, readable + 1, "readable counted")
	local e = shown("banner", "ability-khalith-fixate")
	CHECK(e and e.title == "FIXATE", "ability banner")
	CHECK(shown("banner", "cast-you") ~= nil, "and an alarm when the target can be read")
	EQ(SvettraidCasts.name:GetText(), "Fixate", "name")
	MOCK.tick(6)
	wipe(ns.Alert.log)
	MOCK.units.target.target = nil
	MOCK.fire("UNIT_SPELLCAST_START", "target", "guid", 1292327, 1)
	EQ(shown("banner", "ability-khalith-pierce"), nil, "a tank ability is not announced to dps")
	MOCK.tick(6)
	ns.char.role = "tank"
	MOCK.fire("UNIT_SPELLCAST_START", "target", "guid", 1292327, 1)
	CHECK(shown("banner", "ability-khalith-pierce") ~= nil, "but to a tank")
	MOCK.tick(6)
	wipe(ns.Alert.log)
	ns.char.role = "dps"
	ns.Raids:SetEnabled(khalith, ns.Raids:Ability(khalith, "fixate"), false)
	MOCK.fire("UNIT_SPELLCAST_START", "target", "guid", 1308207, 1)
	EQ(shown("banner", "ability-khalith-fixate"), nil, "a silenced ability stays silent")
end)

T("casts: only bosses", function()
	local seen = ns.Casts.seen
	MOCK.units.target = { name = "Treant", hostile = true, level = 62, cast = { name = "Hit", icon = 1 } }
	MOCK.fire("UNIT_SPELLCAST_START", "target", "g", 5, 1)
	MOCK.units.focus = { name = "Friend", hostile = false, level = -1 }
	MOCK.fire("UNIT_SPELLCAST_START", "focus", "g", 5, 1)
	MOCK.fire("UNIT_SPELLCAST_START", "player", "g", 5, 1)
	MOCK.fire("UNIT_SPELLCAST_START", secret("target"), "g", 5, 1)
	EQ(ns.Casts.seen, seen, "none counted")
	MOCK.units.boss1 = { name = "Old style boss", hostile = true, level = 63 }
	MOCK.fire("UNIT_SPELLCAST_CHANNEL_START", "boss1", "g", 5, 1)
	EQ(ns.Casts.seen, seen + 1, "a boss frame counts whatever its level")
	MOCK.tick(1)
	ns.db.casts.on = false
	MOCK.units.target = BOSS("Chillhowl")
	MOCK.fire("UNIT_SPELLCAST_START", "target", "g", 5, 1)
	EQ(ns.Casts.seen, seen + 1, "off")
	ns.db.casts.on, ns.db.casts.sound, ns.db.casts.speak = true, true, true
	MOCK.spells[5] = { name = "Smash", icon = 2 }
	MOCK.tick(1)
	MOCK.fire("UNIT_SPELLCAST_START", "target", "g", 5, 1)
	CHECK(played("Info.ogg"), "cast sound")
	EQ(MOCK.spoken[1], "Smash", "cast read aloud")
	ns.Casts:Test()
	CHECK(SvettraidCasts:IsShown(), "test shows the frame")
end)

---------------------------------------------------------------------------------------------------
-- På dig
---------------------------------------------------------------------------------------------------
local function youIDs(raidKey)
	local ids, n = {}, 0
	for _, raid in ipairs(ns.Raids:All()) do
		if not raidKey or raid.key == raidKey then
			for _, boss in ipairs(raid.bosses) do
				for _, a in ipairs(boss.abilities) do
					if a.you then
						for _, id in ipairs(ns.Raids:IDs(a)) do
							if not ids[id] then ids[id] = a; n = n + 1 end
						end
					end
				end
			end
		end
	end
	return ids, n
end

T("on you: the game is asked to play a voice when a debuff lands", function()
	local _, total = youIDs()
	EQ(MOCK.auraSoundCount(), total, "one sound per debuff ID, all raids when you are not in one")
	local s = MOCK.auraSoundFor(1308207)
	CHECK(s ~= nil, "Fixate on Khalith is registered")
	EQ(s.trigger, 0, "when it is added")
	EQ(s.info.unitToken, "player", "on you")
	CHECK(endsWith(s.info.soundFileName, "Svettraid\\Media\\V_Fixate.ogg"), "the Fixate voice")
	EQ(s.info.outputChannel, "Master", "channel")
	CHECK(s.info.throttleSeconds >= 0 and s.info.throttleSeconds <= 5, "throttle within the game's limits")
	CHECK(endsWith(MOCK.auraSoundFor(1258971).info.soundFileName, "V_RunOut.ogg"), "Mycosis: run out")
	CHECK(endsWith(MOCK.auraSoundFor(1298627).info.soundFileName, "V_Away.ogg"), "Reeking Miasma: away from others")
	EQ(MOCK.auraSoundFor(1302987), nil, "Stalagmite Upheaval: no source shows a debuff on the targets, so no sound is promised")
	EQ(MOCK.auraSoundFor(1302766), nil, "Snowlder Toss: the game hides the target, the cast display handles it")
	CHECK(endsWith(MOCK.auraSoundFor(1258747).info.soundFileName, "V_RunOut.ogg"), "Mycosis: the debuff ID from the logs too")
	CHECK(MOCK.auraSoundFor(1286298) ~= nil and MOCK.auraSoundFor(1286299) ~= nil, "the later Soul Rips too")
	CHECK(endsWith(MOCK.auraSoundFor(1250387).info.soundFileName, "V_RunOut.ogg"), "Heaven's Wrath: run out")
	CHECK(endsWith(MOCK.auraSoundFor(1327369).info.soundFileName, "V_Fixate.ogg"), "Wild Spirit fixate")
	CHECK(ns.OnYou:SoundState():find(total .. " of " .. total, 1, true), "state: " .. ns.OnYou:SoundState())
end)

T("on you: alarm, off, silenced abilities", function()
	local _, total = youIDs()
	ns.db.onYou.sound = "alarm"
	ns.fire("ONYOU_CHANGED")
	EQ(MOCK.auraSoundCount(), total, "same count, no leftovers")
	CHECK(endsWith(MOCK.auraSoundFor(1308207).info.soundFileName, "Alarm.ogg"), "alarm file")
	ns.db.onYou.sound = "off"
	ns.fire("ONYOU_CHANGED")
	EQ(MOCK.auraSoundCount(), 0, "off removes them")
	ns.db.onYou.sound = "voice"
	ns.fire("ONYOU_CHANGED")
	ns.Raids:SetEnabled(khalith, ns.Raids:Ability(khalith, "fixate"), false)
	EQ(MOCK.auraSoundFor(1308207), nil, "a silenced ability has no sound")
	EQ(MOCK.auraSoundCount(), total - 1, "the rest stay")
	ns.Raids:SetEnabled(khalith, ns.Raids:Ability(khalith, "fixate"), true)
	CHECK(MOCK.auraSoundFor(1308207) ~= nil, "and back")
end)

T("on you: per raid, and never during an encounter", function()
	local _, barrow = youIDs("barrow")
	enterRaid("The Barrow Deeps", 3052)
	EQ(MOCK.auraSoundCount(), barrow, "only this raid's debuffs")
	CHECK(MOCK.auraSoundFor(1308207) ~= nil, "Fixate")
	EQ(MOCK.auraSoundFor(1250387), nil, "not Hyjal's")
	-- En encounter pågår: spelet vägrar, så addonet väntar
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.restricted = true
	ns.db.onYou.sound = "alarm"
	ns.fire("ONYOU_CHANGED")
	CHECK(endsWith(MOCK.auraSoundFor(1308207).info.soundFileName, "V_Fixate.ogg"), "untouched during the fight")
	CHECK(ns.OnYou:SoundState():find("waiting", 1, true), "state says it waits")
	MOCK.restricted = false
	endFight(3489, "Khalith the Dreadspinner", false)
	MOCK.tick(2)
	CHECK(endsWith(MOCK.auraSoundFor(1308207).info.soundFileName, "Alarm.ogg"), "applied after the fight")
	EQ(MOCK.auraSoundCount(), barrow, "no leftovers")
	-- Spelets egen signal räcker också
	MOCK.restricted = true
	ns.db.onYou.sound = "voice"
	ns.fire("ONYOU_CHANGED")
	MOCK.restricted = false
	MOCK.fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
	MOCK.tick(1)
	CHECK(endsWith(MOCK.auraSoundFor(1308207).info.soundFileName, "V_Fixate.ogg"), "applied on the game's signal")
end)

T("on you: a client without debuff sounds", function()
	local real = C_UnitAuras.AddAuraSound
	C_UnitAuras.AddAuraSound = nil
	ns.fire("ONYOU_CHANGED")
	CHECK(ns.OnYou:SoundState():find("cannot", 1, true), "state explains")
	C_UnitAuras.AddAuraSound = real
	ns.fire("ONYOU_CHANGED")
	CHECK(MOCK.auraSoundFor(1308207) ~= nil, "back")
	CHECK(ns.OnYou:PlayVoice("fixate"), "preview")
	CHECK(played("V_Fixate.ogg"), "preview plays the file")
	for _, key in ipairs(ns.OnYou.VOICE_ORDER) do CHECK(ns.OnYou.VOICES[key], "voice " .. key) end
end)

T("on you: private auras", function()
	EQ(MOCK.privateCount(), 2, "two anchors")
	for _, args in pairs(MOCK.privateAnchors) do
		EQ(args.unitToken, "player", "on you")
		EQ(args.parent, SvettraidOnYou, "in Svettraid's frame")
		EQ(args.iconInfo.iconWidth, ns.db.onYou.size, "size")
	end
	CHECK(MOCK.warningAnchor and MOCK.warningAnchor.parent == SvettraidOnYou, "the game's private warning text is anchored too")
	ns.db.onYou.private = false
	ns.fire("ONYOU_CHANGED")
	EQ(MOCK.privateCount(), 0, "off removes them")
	ns.db.onYou.private = true
	ns.db.onYou.size = 64
	ns.fire("ONYOU_CHANGED")
	EQ(MOCK.privateCount(), 2, "on again, no leftovers")
end)

local function liveContainers()
	local out = {}
	for _, c in ipairs(MOCK.containers) do
		if c.__enabled then table.insert(out, c) end
	end
	return out
end

T("on you: boss debuff row drawn by the game", function()
	local OY = ns.OnYou
	local c = SvettraidDebuffs
	CHECK(c ~= nil, "built before you ever enter a raid")
	EQ(#liveContainers(), 0, "but off outside a raid")
	CHECK(OY:DebuffState():find("shown in raid instances", 1, true), "state outside: " .. OY:DebuffState())
	local built = #MOCK.containers
	enterRaid("The Barrow Deeps", 3052)
	local live = liveContainers()
	EQ(#live, 1, "on in a raid")
	EQ(live[1], c, "the same frame")
	EQ(c.__unit, "player", "on you")
	local g = c.__groups.boss
	EQ(g.filter, "HARMFUL", "debuffs")
	EQ(g.opts.candidateFilters.isBossAura, true, "boss debuffs only")
	local b = c.__buttons.boss
	CHECK(b.__set.SetIcon and b.__set.SetSpellName and b.__set.SetDurationText, "the game fills in icon, name and time")
	CHECK(OY:DebuffState():find("active", 1, true), "state")
	-- Filter och storlek ställs om på samma container: en som slängs går inte att återvinna
	ns.db.onYou.debuffFilter = "all"
	ns.fire("ONYOU_CHANGED")
	local f = c.__groups.boss.opts.candidateFilters
	EQ(f.isFromPlayerOrPlayerPet, false, "everything not from a player")
	EQ(f.isBossAura, nil, "not only boss auras")
	CHECK(f.excludeSpellIDs[57723] and f.excludeSpellIDs[26013], "but not Exhaustion or Deserter")
	ns.db.onYou.size = 64
	ns.fire("ONYOU_CHANGED")
	EQ(c.__groups.boss.opts.layout.elementWidth, 64 + 80, "a new size on the same container")
	EQ(#MOCK.containers, built, "never a second container")
	EQ(#liveContainers(), 1, "still on")
	ns.db.onYou.debuffs = false
	ns.fire("ONYOU_CHANGED")
	EQ(#liveContainers(), 0, "off")
	EQ(OY:DebuffState(), "off", "state off")
	-- På igen mitt i strid: den finns redan, så den slås bara på
	MOCK.combat = true
	ns.db.onYou.debuffs = true
	ns.fire("ONYOU_CHANGED")
	EQ(#liveContainers(), 1, "switched on in combat")
	EQ(#MOCK.containers, built, "without building anything")
	MOCK.combat = false
	leaveRaid()
	MOCK.fire("PLAYER_ENTERING_WORLD")
	MOCK.tick(3)
	EQ(#liveContainers(), 0, "off when you leave the raid")
end)

T("on you: the boss targets you (secret: lit by the game, silent)", function()
	enterRaid("The Barrow Deeps", 3052)
	MOCK.tick(4)
	wipe(ns.Alert.log)
	MOCK.sounds = {}
	local label = ns.OnYou.labels[1]
	MOCK.units.target = BOSS("Khalith the Dreadspinner", "player")
	MOCK.secretMode, MOCK.secretNames = true, true
	MOCK.tick(0.5)
	EQ(label:GetAlpha(), 0, "nothing outside a fight")
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.tick(0.5)
	EQ(label:GetAlpha(), 1, "lit")
	CHECK(label.__alphaSecret, "by the game")
	EQ(label.text:GetText(), "FIXATE ON YOU \226\128\148 RUN, STAY OFF THE WEBS", "the boss' own text")
	EQ(shown("banner", "target-you"), nil, "no banner: the addon does not know")
	CHECK(not played("Alarm.ogg"), "and no sound")
	MOCK.units.raid1 = { name = "Other", player = true }
	MOCK.units.target.target = "raid1"
	MOCK.tick(0.5)
	EQ(label:GetAlpha(), 0, "off when she turns to someone else")
	MOCK.units.target.target = "player"
	ns.char.role = "tank"
	MOCK.tick(0.5)
	EQ(label:GetAlpha(), 0, "not for tanks")
	ns.db.onYou.targetTanks = true
	MOCK.tick(0.5)
	EQ(label:GetAlpha(), 1, "unless asked for")
	ns.db.onYou.target = false
	MOCK.tick(0.5)
	EQ(label:GetAlpha(), 0, "off")
	EQ(ns.OnYou:Watched(), 1, "one boss unit watched")
end)

T("on you: the boss targets you (readable: alarm)", function()
	startFight(3491, "Chillhowl")
	MOCK.units.target = BOSS("Chillhowl", "player")
	MOCK.tick(0.5)
	local e = shown("banner", "target-you")
	CHECK(e and e.level == 3 and e.title == "BOSS IS TARGETING YOU", "banner with the standard text")
	CHECK(played("Alarm.ogg"), "alarm")
	EQ(ns.OnYou.labels[1]:GetAlpha(), 1, "label")
	MOCK.tick(3)
	EQ(countPlayed("Alarm.ogg"), 1, "not again within 8 s")
	MOCK.tick(8)
	CHECK(countPlayed("Alarm.ogg") >= 2, "again later if she still is")
end)

T("on you: the test button", function()
	local label = ns.OnYou.labels[1]
	ns.test(function() ns.OnYou:Test() end)
	EQ(label:GetAlpha(), 1, "text shown")
	EQ(label.text:GetText(), "BOSS IS TARGETING YOU", "standard text outside a fight")
	CHECK(played("V_Fixate.ogg"), "the voice")
	MOCK.tick(2)
	EQ(label:GetAlpha(), 1, "stays for a few seconds")
	MOCK.tick(3)
	EQ(label:GetAlpha(), 0, "and goes away")
end)

T("on you: with two bosses only the chasing one counts", function()
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.units.target = BOSS("Broodweaver Arrax", "player")
	MOCK.tick(0.5)
	EQ(ns.OnYou.labels[1]:GetAlpha(), 0, "Arrax looking at you is not a fixate")
	EQ(shown("banner", "target-you"), nil, "no banner")
	MOCK.units.focus = BOSS("Khalith the Dreadspinner", "player")
	MOCK.tick(0.5)
	EQ(ns.OnYou.labels[1]:GetAlpha(), 1, "Khalith is")
	MOCK.units.focus = nil
	MOCK.units.nameplate7 = BOSS("Khalith the Dreadspinner", "player")
	MOCK.fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
	MOCK.tick(0.5)
	EQ(ns.OnYou.labels[1]:GetAlpha(), 1, "a nameplate is enough")
	MOCK.fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
	MOCK.tick(0.5)
	EQ(ns.OnYou.labels[1]:GetAlpha(), 0, "gone with the nameplate")
end)

---------------------------------------------------------------------------------------------------
-- Timers från pull
---------------------------------------------------------------------------------------------------
T("timers: built-in timers for Khalith", function()
	startFight(3489, "Khalith the Dreadspinner")
	EQ(ns.Reminders:Running(), 1, "dps: Ruinous Blight only")
	MOCK.tick(0.5)
	local b = bar("~ Ruinous Blight")
	CHECK(b and near(b.remaining, 19.9, 0.4), "bar counts down to 0:20")
	EQ(bar("~ Dreadful Pierce"), nil, "the tank timer is not shown to dps")
	MOCK.tick(15.2)
	CHECK(feedHas("~ Ruinous Blight"), "a line 5 s before")
	MOCK.tick(6)
	b = bar("~ Ruinous Blight")
	CHECK(b and near(b.remaining, 45.9 - 21.7, 0.5), "the next one, 25.5 s later")
	endFight(3489, "Khalith the Dreadspinner", true)
	EQ(bar("~ Ruinous Blight"), nil, "cleared when the fight ends")
	EQ(ns.Reminders:Running(), 0, "nothing running")
	ns.char.role = "tank"
	startFight(3489, "Khalith the Dreadspinner")
	EQ(ns.Reminders:Running(), 2, "tank: Dreadful Pierce too")
	MOCK.tick(0.5)
	CHECK(bar("~ Dreadful Pierce") ~= nil, "tank bar")
end)

T("timers: big warnings, lists and stop", function()
	ns.char.role = "tank"
	startFight(3348, "Nythus the Dreambound")
	MOCK.tick(0.5)
	CHECK(bar("~ Crushing Brambles") ~= nil, "first of a list")
	MOCK.tick(25.5)
	local e = shown("banner")
	CHECK(e and e.title == "~ Crushing Brambles" and e.level == 2, "level 2 timers get the big box 5 s before")
	EQ(SvettraidAlert.title:GetText(), "~ Crushing Brambles in 5", "with the time")
	EQ(SvettraidAlert.sub:GetText(), "Everyone who is free kills them.", "and what to do")
	MOCK.tick(30)
	local b = bar("~ Crushing Brambles")
	CHECK(b and near(b.remaining, 81.7 - 56, 0.5), "second of the list")
	EQ(bar("~ First Breath of Decay"), nil, "a 'first' timer does not come back")
	ns.Encounter:End(nil)
	-- stop: Lunar Mark var 21,9 s till 1:02 (7,5, 29,4 och 51,3; nästa vore 73,2)
	startFight(3341, "Priestess of the Eclipse")
	MOCK.tick(1)
	CHECK(near(bar("~ Lunar Mark").remaining, 6.5, 0.4), "first Lunar Mark")
	MOCK.tick(47)
	CHECK(near(bar("~ Lunar Mark").remaining, 51.3 - 48, 0.4), "the third")
	MOCK.tick(6)
	EQ(bar("~ Lunar Mark"), nil, "a timer with 'stop' ends (no Lunar Mark after 1:02)")
	CHECK(bar("~ Lunar Cascade (3 hits)") ~= nil, "while the others go on")
	ns.Encounter:End(nil)
	startFight(3349, "The Wild King")
	MOCK.tick(60)
	EQ(bar("~ Dreamfall cast"), nil, "a one-off timer does not repeat")
end)

T("timers: Chillhowl re-times from the boss' channel", function()
	startFight(3491, "Chillhowl")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Frigid Squall").remaining, 38.7, 0.4), "from the pull: the median")
	MOCK.tick(32.5)
	-- Bossen börjar kanalisera Frigid Squall vid 0:33 (sex sekunder tidigare än medianen)
	MOCK.units.target = BOSS("Chillhowl")
	MOCK.units.target.channel = { name = "Frigid Squall", icon = 1 }
	MOCK.fire("UNIT_SPELLCAST_CHANNEL_START", "target", "g", secret(1302882), 1)
	MOCK.tick(0.3)
	CHECK(near(bar("~ Furious Smash").remaining, 10.7, 0.4), "Furious Smash 11 s after the channel")
	CHECK(near(bar("~ Snowlder Toss cast").remaining, 17.8, 0.4), "Snowlder Toss cast 18 s after")
	EQ(bar("~ Frigid Squall"), nil, "the next Squall is 51 s away, not shown yet")
	-- Samma kanalisering syns igen (namnskylt, omstart): räknas inte om
	MOCK.tick(4)
	MOCK.fire("UNIT_SPELLCAST_CHANNEL_START", "nameplate2", "g", secret(1302882), 1)
	MOCK.units.nameplate2 = BOSS("Chillhowl")
	MOCK.fire("UNIT_SPELLCAST_CHANNEL_START", "nameplate2", "g", secret(1302882), 1)
	MOCK.tick(0.3)
	CHECK(near(bar("~ Furious Smash").remaining, 6.4, 0.4), "not re-timed within 20 s")
	MOCK.tick(2)
	local e = shown("banner")
	CHECK(e and e.title == "~ Furious Smash", "big warning 5 s before the Smash")
	MOCK.tick(10)
	CHECK(near(bar("~ Frigid Squall").remaining, 33 + 51 - 49.6, 0.6), "next Squall 51 s after the channel")
	-- Casts av: timers räknas om ändå
	ns.Encounter:End(nil)
	ns.db.casts.on = false
	startFight(3491, "Chillhowl")
	MOCK.tick(30)
	MOCK.fire("UNIT_SPELLCAST_CHANNEL_START", "target", "g", secret(1302882), 1)
	MOCK.tick(0.3)
	CHECK(near(bar("~ Furious Smash").remaining, 10.7, 0.4), "sync does not need the cast display")
end)

T("timers: your own reminders", function()
	local RM = ns.Reminders
	local r = RM:Add({ boss = "khalith", at = 10, text = "Spread out" })
	EQ(r.level, 2, "big box by default")
	RM:Add({ boss = "", at = 8, every = 20, text = "Everywhere", level = 1 })
	RM:Add({ boss = "chillhowl", at = 5, text = "Other boss" })
	RM:Add({ boss = "khalith", at = 5, text = "Off", on = false })
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.tick(0.5)
	CHECK(bar("Spread out") ~= nil, "for this boss")
	CHECK(bar("Everywhere") ~= nil, "for every fight")
	EQ(bar("Other boss"), nil, "not another boss'")
	EQ(bar("Off"), nil, "not one that is off")
	MOCK.tick(5)
	EQ(SvettraidAlert.title:GetText(), "Spread out in 5", "your own text in the big box")
	CHECK(feedHas("Everywhere"), "a feed line for level 1")
	MOCK.tick(6)
	CHECK(near(bar("Everywhere").remaining, 28 - 11.5, 0.5), "repeats")
	-- Ändring mitt i fighten gäller direkt
	RM:Set(r, "at", 30)
	MOCK.tick(0.5)
	CHECK(near(bar("Spread out").remaining, 30 - 12, 0.6), "changed mid-fight")
	CHECK(RM:Remove(r), "remove")
	MOCK.tick(0.5)
	EQ(bar("Spread out"), nil, "gone")
	ns.Encounter:End(nil)
	ns.db.reminders.builtin = false
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.tick(0.5)
	EQ(bar("~ Ruinous Blight"), nil, "built-in off")
	CHECK(bar("Everywhere") ~= nil, "own still on")
	ns.Encounter:End(nil)
	ns.db.reminders.on = false
	startFight(3489, "Khalith the Dreadspinner")
	EQ(RM:Running(), 0, "all off")
end)

T("timers: adding from chat and bad input", function()
	local RM = ns.Reminders
	MOCK.units.target = BOSS("Chillhowl")
	local r = RM:Quick("1:30 Run out now")
	CHECK(r and r.at == 90 and r.text == "Run out now" and r.boss == "Chillhowl", "for your target")
	EQ(RM:When(r), "1:30", "when")
	MOCK.units.target = nil
	r = RM:Quick("45 Hello")
	CHECK(r and r.boss == "" and r.at == 45, "no target: every fight")
	local bad, why = RM:Quick("soon Hello")
	CHECK(bad == nil and type(why) == "string", "bad time")
	bad, why = RM:Quick("1:30")
	CHECK(bad == nil and type(why) == "string", "no text")
	local n = RM.Normalize({ at = -5, every = 2, text = "a|cffb\n", level = 7, boss = 5 })
	EQ(n.at, 0, "at floor")
	EQ(n.every, 5, "every floor")
	EQ(n.text, "acffb", "text cleaned")
	EQ(n.level, 2, "level")
	EQ(n.boss, "5", "boss as text")
	n = RM.Normalize({ at = 0 / 0, every = math.huge })
	EQ(n.at, 0, "NaN")
	EQ(n.every, 0, "inf")
	n = RM.Normalize("junk")
	EQ(n.text, "", "junk")
	EQ(RM:When(RM.Normalize({ at = 20, every = 30 })), "0:20, then every 30 s", "when with repeat")
	EQ(RM:Set({}, "at", 5), nil, "Set on something not in the list")
	EQ(RM:Remove({}), false, "Remove likewise")
end)

---------------------------------------------------------------------------------------------------
-- Raidverktyg
---------------------------------------------------------------------------------------------------
T("tools: pull timer", function()
	ns.Tools:Pull(5)
	CHECK(near(ns.Bars:Remaining("pull"), 5), "local bar")
	EQ(#MOCK.countdowns, 0, "alone: no raid countdown")
	MOCK.tick(5.3)
	EQ(countPlayed("Tick.ogg"), 4, "ticks at 4, 3, 2, 1")
	CHECK(played("Go.ogg"), "go")
	CHECK(shown("banner", "pull") ~= nil, "PULL!")
	EQ(ns.Bars:Get("pull"), nil, "bar gone")
	-- Ledare: spelets nedräkning för hela raiden
	MOCK.group, MOCK.raid, MOCK.leader = 10, true, true
	ns.Tools:Pull()
	EQ(MOCK.countdowns[1], 10, "the game's countdown, default seconds")
	EQ(ns.Bars:Get("pull"), nil, "the bar comes from the game's event")
	MOCK.fire("START_PLAYER_COUNTDOWN", "guid", 10, 10, true, "Tester")
	CHECK(near(ns.Bars:Remaining("pull"), 10), "bar from the event")
	MOCK.fire("CANCEL_PLAYER_COUNTDOWN", "guid", true, "Tester")
	EQ(ns.Bars:Get("pull"), nil, "cancelled")
	ns.Tools:Pull(0)
	EQ(MOCK.countdowns[2], 0, "cancel goes to the raid too")
	ns.db.tools.pullSync = false
	ns.Tools:Pull(7)
	EQ(#MOCK.countdowns, 2, "sync off: local only")
	CHECK(near(ns.Bars:Remaining("pull"), 7), "local bar")
	startFight(3489, "Khalith the Dreadspinner")
	EQ(ns.Bars:Get("pull"), nil, "the pull bar goes when the fight starts")
	ns.Encounter:End(nil)
	MOCK.fire("START_PLAYER_COUNTDOWN", secret("g"), secret(10), secret(10))
	EQ(ns.Bars:Get("pull"), nil, "a secret countdown is ignored, not an error")
end)

T("tools: break timer and messages between users", function()
	MOCK.group, MOCK.raid = 10, true
	ns.Tools:Break(5)
	CHECK(near(ns.Bars:Remaining("break"), 300), "bar")
	local m = MOCK.addonMsgs[1]
	CHECK(m and m.prefix == "Svettraid" and m.msg == "BREAK:300" and m.chan == "RAID", "told the raid")
	ns.Tools:Break(0)
	EQ(ns.Bars:Get("break"), nil, "cancelled")
	EQ(MOCK.addonMsgs[2].msg, "BREAK:0", "told the raid")
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", "BREAK:120", "RAID", "Anna-Realm")
	CHECK(near(ns.Bars:Remaining("break"), 120), "someone else's break")
	CHECK(printedHas("Anna started"), "who")
	MOCK.tick(91)
	CHECK(feedHas("Break ends in 30 seconds"), "30 s notice")
	MOCK.tick(30)
	CHECK(played("Ready.ogg"), "sound when it is over")
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", "BREAK:999999", "RAID", "Anna-Realm")
	EQ(ns.Bars:Get("break"), nil, "absurd values are ignored")
	MOCK.fire("CHAT_MSG_ADDON", "OtherAddon", "BREAK:60", "RAID", "Anna-Realm")
	EQ(ns.Bars:Get("break"), nil, "other addons' messages are ignored")
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", secret("BREAK:60"), "RAID", "Anna-Realm")
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", "garbage", "RAID", nil)
	EQ(ns.Bars:Get("break"), nil, "secret and garbage messages are ignored")
end)

T("tools: version check", function()
	EQ(ns.Tools:VersionCheck(), false, "alone: nobody to ask")
	MOCK.group = 5
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", "VQ", "PARTY", "Anna-Realm")
	EQ(MOCK.addonMsgs[1].msg, "VR:" .. ns.VERSION, "answers a question")
	EQ(MOCK.addonMsgs[1].chan, "PARTY", "in the party")
	CHECK(ns.Tools:VersionCheck(), "asks")
	EQ(MOCK.addonMsgs[2].msg, "VQ", "question sent")
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", "VR:0.1.0", "PARTY", "Anna-Realm")
	MOCK.fire("CHAT_MSG_ADDON", "Svettraid", "VR:0.0.9", "PARTY", "Bo")
	MOCK.tick(3.2)
	CHECK(printedHas("2 of 5"), "count")
	CHECK(printedHas("Anna 0.1.0, Bo 0.0.9"), "names and versions")
end)

T("tools: durability and ready check", function()
	EQ(ns.Tools:Durability(), nil, "nothing with durability")
	MOCK.durability[1], MOCK.durability[5] = { 80, 100 }, { 12, 100 }
	CHECK(near(ns.Tools:Durability(), 12, 0.01), "lowest")
	CHECK(ns.Tools:CheckDurability(true), "warns")
	EQ(shown("banner", "durability").title, "REPAIR: lowest item at 12%", "text")
	MOCK.durability[5] = { 60, 100 }
	CHECK(not ns.Tools:CheckDurability(true), "fine above the limit")
	MOCK.durability[5] = { 12, 100 }
	ns.db.tools.durability = false
	CHECK(not ns.Tools:CheckDurability(true), "off")
	MOCK.durability = {}
	MOCK.group = 3
	MOCK.units.party1, MOCK.units.party2 = { name = "Anna", player = true }, { name = "Bo", player = true }
	MOCK.sounds = {}
	MOCK.fire("READY_CHECK", "Anna", 30)
	CHECK(played("Ready.ogg"), "sound")
	MOCK.fire("READY_CHECK_CONFIRM", "party1", false)
	MOCK.fire("READY_CHECK_FINISHED", false)
	CHECK(printedHas("not ready"), "not ready line")
	CHECK(printedHas("Anna"), "who was not ready")
	CHECK(printedHas("no answer: Bo"), "who did not answer")
	MOCK.printed = {}
	MOCK.fire("READY_CHECK", "Anna", 30)
	MOCK.fire("READY_CHECK_CONFIRM", "party1", true)
	MOCK.fire("READY_CHECK_CONFIRM", "party2", true)
	MOCK.fire("READY_CHECK_FINISHED", false)
	EQ(#MOCK.printed, 0, "everyone ready: nothing to say")
	MOCK.fire("READY_CHECK_FINISHED", false)
end)

T("tools: tactics", function()
	MOCK.units.target = BOSS("Khalith the Dreadspinner")
	MOCK.fire("PLAYER_TARGET_CHANGED")
	CHECK(printedHas("Khalith the Dreadspinner"), "printed when you target a known boss")
	CHECK(printedHas("Kill Arrax first"), "with your role's lines")
	local n = #MOCK.printed
	MOCK.fire("PLAYER_TARGET_CHANGED")
	EQ(#MOCK.printed, n, "not again right away")
	MOCK.units.target = BOSS("Chillhowl")
	MOCK.combat = true
	MOCK.fire("PLAYER_TARGET_CHANGED")
	EQ(#MOCK.printed, n, "not in combat")
	MOCK.combat = false
	ns.db.tools.tactics = false
	MOCK.fire("PLAYER_TARGET_CHANGED")
	EQ(#MOCK.printed, n, "off")
	local ok = ns.Tools:PostTactics(khalith)
	EQ(ok, false, "posting needs a group")
	MOCK.group, MOCK.raid = 10, true
	CHECK(ns.Tools:PostTactics(khalith), "posts in a raid")
	CHECK(#MOCK.chat >= 4, "summary and tips")
	for _, m in ipairs(MOCK.chat) do
		EQ(m.chan, "RAID", "raid chat")
		CHECK(#m.msg <= 255, "fits a chat line")
	end
	CHECK(MOCK.chat[1].msg:find("Khalith", 1, true), "starts with the boss")
	MOCK.combat = true
	EQ((ns.Tools:PostTactics(khalith)), false, "not in combat")
	MOCK.combat = false
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do
			MOCK.chat = {}
			CHECK(ns.Tools:PostTactics(boss), "post " .. boss.key)
			ns.Tools:PrintTactics(boss, true)
		end
	end
end)

T("journal: encounter IDs and descriptions from the game", function()
	MOCK.journal[3052] = { instance = 77, encounters = {
		{ name = "Khalith the Dreadspinner", description = "Two spiders.", encounterID = 3489 },
		{ name = "Froidhurle", description = "Another language.", encounterID = 3491 },
		{ name = "Sonya Darkhallow", description = "A warden.", encounterID = 5555 },
		{ name = "Mystery Boss", encounterID = 6666 },
	} }
	EQ(ns.Journal:Scan(3052), 3, "three known")
	EQ(ns.Journal:Description(khalith), "Two spiders.", "description")
	EQ(ns.Journal:Description(chillhowl), "Another language.", "matched by ID in another language")
	EQ(ns.db.encounters[5555], "sonya", "a new ID is learned from the name")
	EQ(ns.Raids:Find(5555, nil).key, "sonya", "and used")
	EQ(ns.Journal.unknown[#ns.Journal.unknown].name, "Mystery Boss", "unknown bosses are listed")
	EQ(ns.Journal:Scan(1), 0, "a raid the journal does not have")
	EQ(ns.Journal:Scan(nil), 0, "no map")
	ns.db.encounters[5555] = nil
end)

---------------------------------------------------------------------------------------------------
-- Fönster, kommandon, rapport
---------------------------------------------------------------------------------------------------
T("report: debug lines and the copy window", function()
	local lines = ns.Report:Lines()
	CHECK(#lines >= 15, "lines")
	for _, l in ipairs(lines) do CHECK(type(l) == "string", "a line is text") end
	CHECK(lines[1]:find(ns.VERSION, 1, true), "version first")
	ns.Report:Print()
	CHECK(printedHas("debuff sounds"), "printed")
	CHECK(printedHas("cast signals:"), "the signals line")
	local text = ns.Report:Show()
	CHECK(SvettraidReport:IsShown(), "window")
	EQ(SvettraidReport.edit:GetText(), text, "text to copy")
	ns.Report:Show()
end)

T("options: every tab builds and refreshes", function()
	ns.Options:Show()
	CHECK(ns.Options:IsShown(), "shown")
	for _, tab in ipairs(ns.Options.TABS) do
		ns.Options:Select(tab.key)
		local p = ns.Options:Panel(tab.key)
		CHECK(p and p:IsShown(), "panel " .. tab.key)
		ns.Options:Select(tab.key)
	end
	for _, tab in ipairs(ns.Options.TABS) do
		local p = ns.Options:Panel(tab.key)
		for _, w in ipairs(p.widgets) do w:Refresh() end
	end
	ns.Options:Toggle()
	CHECK(not ns.Options:IsShown(), "toggle hides")
	ns.Options:Toggle()
	CHECK(ns.Options:IsShown(), "toggle shows")
end)

T("options: bosses tab silences an ability", function()
	ns.Options:ShowBoss(khalith)
	local p = ns.Options:Panel("bosses")
	local row = p.rows[1]
	EQ(row.ability.key, "fixate", "first row is Fixate")
	CHECK(row.name:GetText():find("Fixate", 1, true), "name")
	CHECK(row.name:GetText():find("sound when it lands on you", 1, true), "marked as having a sound")
	EQ(row.check:GetChecked(), true, "ticked")
	row.check:Click()
	EQ(ns.db.off["khalith:fixate"], true, "silenced")
	EQ(MOCK.auraSoundFor(1308207), nil, "its sound is gone")
	row.check:Click()
	CHECK(MOCK.auraSoundFor(1308207) ~= nil, "and back")
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do p:Select(boss) end
	end
end)

T("options: reminders tab edits the list", function()
	ns.Options:Show("timers")
	local p = ns.Options:Panel("timers")
	p.add:Click()
	local list = ns.Reminders:List()
	EQ(#list, 1, "added")
	local row = p.rows[1]
	CHECK(row:IsShown() and row.rem == list[1], "row")
	row.text:SetText("Hello there")
	row.text:GetScript("OnEnterPressed")(row.text)
	EQ(list[1].text, "Hello there", "text")
	row.at:SetText("2:00")
	row.at:GetScript("OnEnterPressed")(row.at)
	EQ(list[1].at, 120, "time")
	row.at:SetText("nonsense")
	row.at:GetScript("OnEditFocusLost")(row.at)
	EQ(list[1].at, 120, "bad time is ignored")
	EQ(row.at:GetText(), "2:00", "and the box shows the real value again")
	row.every:SetText("3")
	row.every:GetScript("OnEnterPressed")(row.every)
	EQ(list[1].every, 5, "repeat floor")
	row.boss:SetText("khalith")
	row.boss:GetScript("OnEnterPressed")(row.boss)
	EQ(list[1].boss, "khalith", "boss")
	row.level:Click()
	EQ(list[1].level, 1, "level cycles")
	row.on:Click()
	EQ(list[1].on, false, "off")
	row.test:Click()
	CHECK(shown("banner", "rm-test") ~= nil, "test")
	row.del:Click()
	EQ(#list, 0, "deleted")
	CHECK(not row:IsShown(), "row hidden")
end)

T("frames: lock and unlock", function()
	CHECK(ns.setLocked(false), "unlock")
	EQ(ns.char.locked, false, "unlocked")
	CHECK(SvettraidAlert:IsShown() and SvettraidFeed:IsShown() and SvettraidBars:IsShown() and SvettraidCasts:IsShown(), "frames show themselves")
	for _, h in ipairs(ns.movers) do CHECK(h:IsShown(), "handle") end
	MOCK.combat = true
	EQ(ns.setLocked(true), false, "not in combat")
	MOCK.combat = false
	CHECK(ns.setLocked(true), "lock")
	MOCK.tick(1)
	CHECK(not SvettraidAlert:IsShown() and not SvettraidBars:IsShown() and not SvettraidCasts:IsShown(), "hidden again")
	ns.db.frames.alert.scale = 1.5
	ns.fire("FRAMES_CHANGED")
	EQ(SvettraidAlert:GetScale(), 1.5, "scale applied")
	ns.db.frames.alert.scale = 1
	ns.fire("FRAMES_CHANGED")
end)

T("slash: every command runs", function()
	MOCK.units.target = BOSS("Khalith the Dreadspinner")
	for _, cmd in ipairs({ "", "", "help", "pull 5", "pull 0", "break 1", "break 0", "remind 1:30 Spread out", "remind", "tactics",
		"tactics khalith", "tactics nobody", "tactics post khalith", "boss khalith", "boss", "role", "role tank", "role heal",
		"role auto", "test", "test all", "test high", "test medium", "test low", "test bars", "test cast", "unlock", "lock", "version",
		"ver", "debug", "report", "options", "config" }) do
		ns.slash(cmd)
		MOCK.tick(0.5)
	end
	EQ(ns.char.role, "auto", "role set last to auto")
	ns.slash("role tank")
	EQ(ns.char.role, "tank", "role tank")
	ns.slash("gibberish|cff")
	CHECK(printedHas("unknown command"), "unknown command is explained")
	EQ(#ns.Reminders:List(), 1, "the reminder was added")
	Svettraid_OnCompartmentClick()
	Svettraid_OnCompartmentEnter(nil, UIParent)
	Svettraid_OnCompartmentLeave()
	SlashCmdList.SVETTRAID("help")
end)

---------------------------------------------------------------------------------------------------
-- En hel fight med allt secret, som i raiden
---------------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------------
-- Signaler: det som känns igen på bossens castbar (som DBM gör i Forever)
---------------------------------------------------------------------------------------------------
local function cast(event, unit) MOCK.fire("UNIT_SPELLCAST_" .. event, unit or "target", secret("g"), secret(1), 1) end

local function banners(key)
	local n = 0
	for _, e in ipairs(ns.Alert.log) do
		if e.kind == "banner" and e.key == key then n = n + 1 end
	end
	return n
end

local function bars(text)
	local n = 0
	for _, b in ipairs(ns.Bars:List()) do
		if b.text == text then n = n + 1 end
	end
	return n
end

T("data: facts checked against the kill logs", function()
	local function ab(b, k) return ns.Raids:Ability(ns.Raids:Boss(b), k) end
	EQ(ab("decay", "mycosis").voice, "runout", "Mycosis: run out (nothing in the logs about an edge)")
	EQ(ab("gharalis", "miasma").voice, "away", "Reeking Miasma pulses on those near you")
	EQ(ab("chillhowl", "stalagmite").you, nil, "Stalagmite Upheaval: no debuff in any source, so no sound is promised")
	EQ(ab("chillhowl", "snowlder").you, nil, "Snowlder Toss: the game hides the target (DBM), the toss signal shows it instead")
	EQ(ns.Raids:Signal(ns.Raids:Boss("chillhowl"), "toss").ability, "snowlder", "...and that signal belongs to Snowlder Toss")
	EQ(ab("battalion", "brand").voice, "marked", "Chaos Brand: on the tank in the logs, so a neutral voice")
	local ids = {}
	for _, id in ipairs(ns.Raids:IDs(ab("kathris", "rip"))) do ids[id] = true end
	CHECK(ids[1269555] and ids[1286298] and ids[1286299], "all three Soul Rip debuffs (5, 8 and 10 players)")
	local enrage
	for _, t in ipairs(ns.Raids:Boss("well").timers) do
		if t.text == "ENRAGE" then enrage = t end
	end
	CHECK(enrage and enrage.at == 240 and enrage.level == 2, "Well of Sorrow enrages at 4:00")
	CHECK(not ab("kathris", "mind").text:lower():find("missed", 1, true), "Tortured Mind is its own spell")
	local seen = {}
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do
			if boss.unverified then
				EQ(boss.timers, nil, boss.key .. ": no timers for a boss nobody has killed")
				EQ(boss.signals, nil, boss.key .. ": no signals either")
			else
				CHECK(boss.timers and #boss.timers >= 1, boss.key .. ": timers from the logs")
			end
			for _, a in ipairs(boss.abilities) do
				local aid = boss.key .. ":" .. a.key
				CHECK(a.src == "log" or a.src == "dm" or a.src == "guide", aid .. ": source")
				if boss.unverified then EQ(a.src, "dm", aid .. ": game files only") end
				for _, sid in ipairs(ns.Raids:IDs(a)) do
					CHECK(not seen[sid], aid .. ": spell ID " .. sid .. " is also in " .. tostring(seen[sid]))
					seen[sid] = aid
				end
			end
		end
	end
	local function sig(b, k) return ns.Raids:Signal(ns.Raids:Boss(b), k) end
	EQ(sig("kathris", "tether").at, 2.3, "Soul Tether: still casting after 2.3 s")
	EQ(sig("chillhowl", "squall").gap, 20, "the same channel counts once")
	EQ(sig("gharalis", "nothing"), nil, "unknown signal")
	EQ(ns.Raids:Signal(nil, "x"), nil, "no boss")
end)

T("signals: Bandalar's channel re-times the cycle", function()
	startFight(3337, "Bandalar")
	MOCK.tick(1)
	CHECK(near(bar("~ Treants").remaining, 19.6, 0.4), "from the pull: 0:20")
	MOCK.tick(18.5)
	MOCK.units.target = BOSS("Bandalar")
	wipe(ns.Alert.log)
	local n = ns.Casts.signals
	cast("CHANNEL_START")
	cast("CHANNEL_START", "nameplate1")
	EQ(ns.Casts.signals, n + 1, "one signal")
	local e = shown("banner", "signal-treants")
	CHECK(e and e.title == "TREANTS" and e.level == 1, "the channel is announced")
	EQ(SvettraidAlert.sub:GetText(), "AoE them at once.", "with what to do")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Entangling Roots").remaining, 19.5 + 28.4 - 20, 0.4), "Roots 28.4 s after the channel")
	CHECK(near(bar("~ Heaven's Wrath").remaining, 19.5 + 31 - 20, 0.4), "Heaven's Wrath 31 s after")
	EQ(bar("~ Treants"), nil, "the next Treants are a minute away")
	EQ(bars("~ Entangling Roots"), 1, "the old bar is replaced, not doubled")
	-- En inställning ändras mitt i fighten: timers byggs om och följer fortfarande kanaliseringen
	ns.fire("REMINDERS_CHANGED")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Entangling Roots").remaining, 19.5 + 28.4 - 20.5, 0.4), "rebuilt mid-fight: still timed from the channel")
	EQ(bar("~ Treants"), nil, "and not back on the times from the pull")
	-- Syns inte kanaliseringen nästa varv rullar cykeln vidare på tid
	MOCK.tick(60.5)
	CHECK(bar("~ Entangling Roots") ~= nil and bar("~ Heaven's Wrath") ~= nil, "the cycle keeps running without the signal")
	CHECK(ns.Casts:SignalState():find("last: treants", 1, true), "state: " .. ns.Casts:SignalState())
end)

T("signals: Kathris' Soul Tether is the cast that runs long", function()
	startFight(3346, "Kathris the Haunted")
	MOCK.units.target = BOSS("Kathris the Haunted")
	MOCK.units.nameplate1 = BOSS("Kathris the Haunted")
	MOCK.secretMode, MOCK.secretNames = true, true
	MOCK.tick(7.3)
	wipe(ns.Alert.log)
	-- Shriek: 2 s cast som avbryts
	cast("START"); cast("START", "nameplate1")
	MOCK.tick(1)
	cast("INTERRUPTED"); cast("STOP")
	MOCK.tick(3)
	EQ(banners("signal-tether"), 0, "an interrupted Shriek is not Soul Tether")
	-- Shrouding Bolt: 1,5 s cast som blir klar
	cast("START")
	MOCK.tick(1.5)
	cast("SUCCEEDED"); cast("STOP")
	MOCK.tick(2)
	EQ(banners("signal-tether"), 0, "nor is a 1.5 s cast")
	-- Haunt: 1,5 s cast som blir en kanalisering
	cast("START")
	MOCK.tick(1.5)
	cast("CHANNEL_START")
	MOCK.tick(5)
	cast("CHANNEL_STOP")
	EQ(banners("signal-tether"), 0, "nor a cast that turns into a channel before 2.3 s")
	EQ(bar("~ Souls spawn"), nil, "no soul timer yet")
	-- Soul Tether: 3 s cast, sedan kanalisering. Casten syns på två tokens och börjar om en gång.
	MOCK.tick(20)
	cast("START"); cast("START", "nameplate1")
	MOCK.tick(1)
	cast("START")
	MOCK.tick(1.6)
	EQ(banners("signal-tether"), 1, "a cast still running after 2.3 s is Soul Tether")
	local e = shown("banner", "signal-tether")
	CHECK(e.title == "SOUL TETHER" and e.level == 2, "announced")
	CHECK(near(bar("~ Souls spawn").remaining, 5.4, 0.4), "souls 8 s after the cast started")
	CHECK(near(bar("~ Tether ends: Malady").remaining, 30.4, 0.4), "the channel ends 33 s after the cast started: Malady at the latest")
	MOCK.tick(0.4)
	cast("CHANNEL_START")
	-- En lång cast till inom 30 s räknas inte
	MOCK.tick(6)
	cast("CHANNEL_STOP")
	cast("START")
	MOCK.tick(2.6)
	cast("STOP")
	EQ(banners("signal-tether"), 1, "not again within 30 s")
	MOCK.tick(30)
	cast("START")
	MOCK.tick(2.6)
	EQ(banners("signal-tether"), 2, "the next Soul Tether counts")
	CHECK(near(bar("~ Souls spawn").remaining, 5.4, 0.4), "and its souls are timed")
	-- Fighten tar slut mitt i en cast: inget händer efteråt
	cast("STOP")
	MOCK.tick(31)
	cast("START")
	MOCK.tick(1)
	endFight(3346, "Kathris the Haunted", false)
	MOCK.tick(3)
	EQ(banners("signal-tether"), 2, "nothing after the fight has ended")
	EQ(bar("~ Souls spawn"), nil, "and no bars")
end)

T("signals: Gharalis' spit, the ghost and his return", function()
	ns.char.role = "tank"
	startFight(3345, "Gharalis the Abyssal")
	MOCK.units.target = BOSS("Gharalis the Abyssal")
	MOCK.tick(1)
	CHECK(near(bar("~ Rotting Spit").remaining, 10.4, 0.4), "first Spit from the pull")
	CHECK(bar("~ Boiling Scream") ~= nil and bar("~ Vicious Bite") ~= nil and bar("~ First Reeking Miasma") ~= nil, "his other timers")
	MOCK.tick(7.4)
	-- Rotting Spit: 3 s cast
	cast("START")
	MOCK.tick(3)
	cast("SUCCEEDED"); cast("STOP")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Rotting Spit").remaining, 11.4 + 17.6 - 11.9, 0.4), "the next Spit is timed from the end of this one")
	EQ(bars("~ Rotting Spit"), 1, "one bar")
	-- Boiling Scream: 2 s cast, ändrar ingenting
	MOCK.tick(0.1)
	cast("START")
	MOCK.tick(2)
	cast("SUCCEEDED"); cast("STOP")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Rotting Spit").remaining, 29 - 14.5, 0.4), "a 2 s cast is not a Spit")
	-- Spöket kommer ut: han går inte längre att angripa
	MOCK.tick(5.5)
	wipe(ns.Alert.log)
	MOCK.units.target.hostile = false
	MOCK.fire("UNIT_TARGETABLE_CHANGED", "target")
	local e = shown("banner", "signal-out")
	CHECK(e and e.title == "KATHRIS' GHOST IS OUT" and e.level == 2, "the ghost is announced")
	MOCK.fire("UNIT_TARGETABLE_CHANGED", "target")
	EQ(banners("signal-out"), 1, "once")
	MOCK.tick(0.5)
	EQ(bar("~ Rotting Spit"), nil, "his Spit timer stops")
	EQ(bar("~ Vicious Bite"), nil, "and Vicious Bite")
	EQ(bar("~ Boiling Scream"), nil, "and Boiling Scream")
	CHECK(ns.Casts:SignalState():find("untargetable", 1, true), "state: " .. ns.Casts:SignalState())
	MOCK.tick(60)
	EQ(#ns.Bars:List(), 0, "nothing while she is out")
	-- Han är tillbaka: hans första cast (en Rotting Spit)
	MOCK.units.target.hostile = true
	wipe(ns.Alert.log)
	cast("START")
	e = shown("banner", "signal-back")
	CHECK(e and e.title == "GHARALIS IS BACK" and e.level == 1, "his return is announced")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Boiling Scream").remaining, 5.7, 0.4), "Boiling Scream a few seconds after he is back")
	MOCK.tick(2.5)
	cast("SUCCEEDED"); cast("STOP")
	MOCK.tick(0.5)
	CHECK(near(bar("~ Rotting Spit").remaining, 17.1, 0.4), "and his Spit is timed again")
	-- Andra varvet
	MOCK.units.target.hostile = false
	MOCK.fire("UNIT_TARGETABLE_CHANGED", "target")
	EQ(banners("signal-out"), 1, "the ghost a second time")
	MOCK.tick(0.5)
	EQ(bar("~ Rotting Spit"), nil, "stops again")
	endFight(3345, "Gharalis the Abyssal", true)
	local set = MOCK.events.UNIT_TARGETABLE_CHANGED
	EQ(set and next(set), nil, "the extra events are only listened to during the fight")
	set = MOCK.events.UNIT_SPELLCAST_SUCCEEDED
	EQ(set and next(set), nil, "the same for finished casts")
end)

T("signals: Chillhowl's Snowlder Toss lights a text on its target", function()
	enterRaid("The Barrow Deeps", 3052)
	MOCK.tick(3)
	startFight(3491, "Chillhowl")
	MOCK.units.raid1 = { name = "Tank", player = true }
	MOCK.units.raid2 = { name = "Other", player = true }
	MOCK.units.target = BOSS("Chillhowl", "raid1")
	MOCK.secretMode, MOCK.secretNames = true, true
	local hold = ns.OnYou.hold
	local n = ns.Casts.signals
	MOCK.tick(9.3)
	-- Rime Slam: 1 s cast
	cast("START")
	MOCK.tick(1)
	cast("SUCCEEDED"); cast("STOP")
	EQ(ns.Casts.signals, n, "a 1 s cast is not a toss")
	EQ(hold:GetAlpha(), 0, "nothing lit")
	-- Snowlder Toss: 1,5 s cast, han vänder sig mot offret 0,3 s in
	MOCK.tick(6.8)
	wipe(ns.Alert.log)
	MOCK.sounds = {}
	cast("START"); cast("START", "nameplate1")
	MOCK.tick(0.3)
	MOCK.units.target.target = "player"
	MOCK.fire("UNIT_TARGET", "target")
	MOCK.tick(1.2)
	cast("SUCCEEDED"); cast("STOP")
	EQ(ns.Casts.signals, n + 1, "a 1.5 s cast is the toss")
	EQ(hold:GetAlpha(), 1, "lit when it is you")
	CHECK(hold.__alphaSecret, "by the game, from a secret answer")
	EQ(hold.text:GetText(), "SNOWLDER ON YOU \226\128\148 MOVE", "the text")
	EQ(shown("banner", "hold-you"), nil, "no alarm: the addon cannot know")
	CHECK(not played("Alarm.ogg"), "and no sound")
	CHECK(feedHas("Tester"), "the target's name goes to the feed (written by the game)")
	MOCK.units.target.target = "raid1"
	MOCK.tick(2.6)
	EQ(hold:GetAlpha(), 0, "gone after 2.5 s")
	-- På någon annan
	MOCK.tick(2)
	cast("START")
	MOCK.tick(0.3)
	MOCK.units.target.target = "raid2"
	MOCK.fire("UNIT_TARGET", "target")
	MOCK.tick(1.2)
	cast("SUCCEEDED"); cast("STOP")
	EQ(ns.Casts.signals, n + 2, "the next toss")
	EQ(hold:GetAlpha(), 0, "dark when it is someone else")
	CHECK(hold.__alphaSecret, "still the game's decision")
	MOCK.units.target.target = "raid1"
	-- Syns inget byte av target gäller bossens target när casten blev klar
	MOCK.tick(5)
	MOCK.units.target.target = "player"
	cast("START")
	MOCK.tick(1.5)
	cast("SUCCEEDED"); cast("STOP")
	EQ(hold:GetAlpha(), 1, "no turn seen: the boss's target when the cast ended")
	-- ...men det säger inget till en tank, som bossen alltid har som target
	MOCK.tick(5)
	ns.char.role = "tank"
	cast("START")
	MOCK.tick(1.5)
	cast("SUCCEEDED"); cast("STOP")
	EQ(hold:GetAlpha(), 0, "not for a tank who simply has the boss")
	MOCK.tick(5)
	cast("START")
	MOCK.tick(0.3)
	MOCK.fire("UNIT_TARGET", "target")
	MOCK.tick(1.2)
	cast("SUCCEEDED"); cast("STOP")
	EQ(hold:GetAlpha(), 1, "a tank he turns to during the cast does get it")
	ns.char.role = "auto"
	-- Inställningen av: ingen text, men signalen räknas (timers går efter den)
	MOCK.tick(5)
	ns.db.casts.signals = false
	local before = ns.Casts.signals
	cast("START")
	MOCK.tick(1.5)
	cast("SUCCEEDED"); cast("STOP")
	EQ(hold:GetAlpha(), 0, "off: no text")
	EQ(ns.Casts.signals, before + 1, "the signal is still seen")
	CHECK(ns.Casts:SignalState():find("warnings are off", 1, true), "state: " .. ns.Casts:SignalState())
	ns.db.casts.signals = true
	-- Förmågan avstängd på bossfliken: ingen text
	MOCK.tick(5)
	ns.Raids:SetEnabled(chillhowl, ns.Raids:Ability(chillhowl, "snowlder"), false)
	cast("START")
	MOCK.tick(1.5)
	cast("SUCCEEDED"); cast("STOP")
	EQ(hold:GetAlpha(), 0, "silenced ability: no text")
end)

T("signals: a readable toss is a real alarm, and Frigid Squall is announced", function()
	startFight(3491, "Chillhowl")
	MOCK.units.raid1 = { name = "Tank", player = true }
	MOCK.units.target = BOSS("Chillhowl", "raid1")
	MOCK.tick(17)
	wipe(ns.Alert.log)
	MOCK.sounds = {}
	cast("START")
	MOCK.tick(0.3)
	MOCK.units.target.target = "player"
	MOCK.fire("UNIT_TARGET", "target")
	MOCK.tick(1.2)
	cast("SUCCEEDED"); cast("STOP")
	local e = shown("banner", "hold-you")
	CHECK(e and e.level == 3 and e.title == "SNOWLDER ON YOU \226\128\148 MOVE", "alarm when the answer is readable")
	CHECK(played("Alarm.ogg"), "with sound")
	EQ(ns.OnYou.hold:GetAlpha(), 1, "and the text")
	MOCK.units.target.target = "raid1"
	MOCK.tick(14)
	wipe(ns.Alert.log)
	cast("CHANNEL_START")
	e = shown("banner", "signal-squall")
	CHECK(e and e.title == "FRIGID SQUALL" and e.level == 2, "the channel is announced")
	MOCK.tick(5)
	cast("CHANNEL_START")
	EQ(banners("signal-squall"), 1, "once per channel")
	-- Inställningen av: ingen ruta, men timers räknas om
	ns.Encounter:End(nil)
	ns.db.casts.signals = false
	startFight(3491, "Chillhowl")
	MOCK.tick(30)
	wipe(ns.Alert.log)
	cast("CHANNEL_START")
	EQ(banners("signal-squall"), 0, "off: no box")
	MOCK.tick(0.3)
	CHECK(near(bar("~ Furious Smash").remaining, 10.7, 0.4), "but the timers still follow the channel")
end)

T("signals: a boss without signals ignores casts and channels", function()
	startFight(3338, "Old Gloomlurker")
	MOCK.tick(10)
	MOCK.units.target = BOSS("Mist-Forgotten Horror")
	local n = ns.Casts.signals
	cast("CHANNEL_START")
	cast("START")
	MOCK.tick(3)
	cast("SUCCEEDED"); cast("STOP")
	MOCK.fire("UNIT_TARGETABLE_CHANGED", "target")
	MOCK.fire("UNIT_TARGET", "target")
	CHECK(near(bar("~ Horror").remaining, 33.3 - 13, 0.4), "unchanged")
	EQ(ns.Casts.signals, n, "no signals")
	EQ(ns.Reminders:Signal("squall"), false, "nothing to re-time")
	CHECK(ns.Casts:SignalState():find("this boss has 0", 1, true), "state: " .. ns.Casts:SignalState())
	ns.Encounter:End(nil)
	EQ(ns.Reminders:Signal("squall"), false, "nor outside a fight")
end)

T("timers: one bar at a time, enrage, and a boss panel for every boss", function()
	startFight(3486, "Elder Tangleclaw")
	MOCK.tick(1)
	EQ(bars("~ Chain Lightning"), 1, "one bar for a timer faster than the bars' lead")
	CHECK(near(bar("~ Chain Lightning").remaining, 7.3, 0.4), "the first")
	MOCK.tick(7.9)
	EQ(bars("~ Chain Lightning"), 1, "still one")
	CHECK(near(bar("~ Chain Lightning").remaining, 8.3 + 14.5 - 8.9, 0.4), "the next shows as soon as the first has passed")
	MOCK.tick(14.5)
	CHECK(near(bar("~ Chain Lightning").remaining, 8.3 + 29 - 23.4, 0.4), "and the third")
	ns.Encounter:End(nil)
	startFight(3483, "Well of Sorrow")
	MOCK.tick(1)
	EQ(bar("~ Merciless Flood"), nil, "healer timers are not for dps")
	CHECK(near(bar("~ Power Overwhelming").remaining, 12.9, 0.4), "Power Overwhelming lands at 0:14")
	MOCK.tick(200)
	CHECK(near(bar("~ ENRAGE").remaining, 39, 0.5), "the enrage at 4:00")
	wipe(ns.Alert.log)
	MOCK.tick(34.5)
	local e = shown("banner")
	CHECK(e and e.title == "~ ENRAGE" and e.level == 2, "big warning before the enrage")
	EQ(SvettraidAlert.sub:GetText(), "Kill it now.", "what to do")
	ns.Encounter:End(nil)
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do
			ns.Options:ShowBoss(boss)
			ns.Tools:PrintTactics(boss, true)
		end
	end
	CHECK(ns.Options:IsShown(), "the window is open on the last boss")
	ns.Options:Toggle()
end)

---------------------------------------------------------------------------------------------------
-- Rättat efter granskningen mot spelets API
---------------------------------------------------------------------------------------------------
T("review: addon messages report whether they were sent", function()
	MOCK.group = 5
	MOCK.addonResult = 0
	EQ(ns.Tools:Send("x"), true, "sent")
	MOCK.addonResult = 11
	EQ(ns.Tools:Send("x"), false, "refused during an encounter (a result code, not an error)")
	MOCK.addonResult = 3
	EQ(ns.Tools:Send("x"), false, "throttled")
	MOCK.addonResult = nil
end)

T("review: the one who starts a ready check is not listed as silent", function()
	MOCK.group = 3
	MOCK.units.party1, MOCK.units.party2 = { name = "Anna", player = true }, { name = "Bo", player = true }
	MOCK.fire("READY_CHECK", "Bo-Somerealm", 30)
	MOCK.fire("READY_CHECK_CONFIRM", "party1", true)
	MOCK.printed = {}
	MOCK.fire("READY_CHECK_FINISHED", false)
	CHECK(not printedHas("Bo"), "the initiator counts as ready")
	MOCK.fire("READY_CHECK", secret("Bo"), 30)
	MOCK.fire("READY_CHECK_CONFIRM", "party1", true)
	MOCK.fire("READY_CHECK_FINISHED", false)
	CHECK(printedHas("no answer: Bo"), "an unreadable initiator is simply not known")
end)

T("review: combat logging we started is remembered and switched off", function()
	ns.db.tools.logging = true
	enterRaid("Hyjal Summit", 2981)
	EQ(MOCK.logging, true, "on in a raid")
	EQ(ns.char.loggingByUs, true, "remembered per character (survives /reload)")
	ns.db.tools.logging = false
	ns.Encounter:CheckZone()
	EQ(MOCK.logging, false, "off when the setting is unticked inside the raid")
	EQ(ns.char.loggingByUs, nil, "forgotten")
	-- Loggning du själv slog på rörs inte
	MOCK.logging = true
	ns.db.tools.logging = true
	ns.Encounter:CheckZone()
	EQ(ns.char.loggingByUs, nil, "already on: not ours")
	leaveRaid()
	EQ(MOCK.logging, true, "your own logging is left alone")
	MOCK.logging = false
end)

T("review: a targeted boss starts a fight only when it is in combat", function()
	MOCK.units.target = BOSS("Chillhowl", "player")
	MOCK.units.target.combat = false
	MOCK.combat = true
	MOCK.fire("PLAYER_REGEN_DISABLED")
	MOCK.tick(1)
	EQ(ns.Encounter:Current(), nil, "a boss you only have targeted while clearing trash")
	MOCK.units.target.combat = true
	MOCK.combat = false
	MOCK.fire("PLAYER_REGEN_ENABLED")
	MOCK.combat = true
	MOCK.fire("PLAYER_REGEN_DISABLED")
	MOCK.tick(1)
	CHECK(ns.Encounter:Current() and ns.Encounter:Current().boss == chillhowl, "in combat: the fight starts")
	ns.Encounter:End(nil)
	-- En gissad boss sparas inte under ett encounter-ID som datan redan säger emot
	startFight(9999, "Some Other Name")
	EQ(ns.Encounter:Current().boss, chillhowl, "guessed from the target for this fight")
	EQ(ns.db.encounters[9999], nil, "but not remembered: Chillhowl has its own encounter ID")
	ns.Encounter:End(nil)
	MOCK.units.target = BOSS("Umbrinoth", "player")
	startFight(9998, "The Darkened Glaive")
	EQ(ns.Encounter:Current().boss, ns.Raids:Boss("umbrinoth"), "a boss without an ID in the data")
	EQ(ns.db.encounters[9998], "umbrinoth", "is remembered")
	ns.Encounter:End(nil)
	ns.db.encounters[9998], ns.db.seen[9998], ns.db.seen[9999] = nil, nil, nil
end)

T("review: secret values are never compared with nil", function()
	CHECK(ns.isNil(nil), "nil")
	CHECK(not ns.isNil(false), "false is not nil")
	CHECK(not ns.isNil(secret(nil)), "a secret is never nil to the addon")
	-- En varning där allt är secret, också ikonen och "dödlig"
	MOCK.fire("ENCOUNTER_WARNING", { text = secret("w"), casterName = secret("c"), targetName = secret("t"), severity = 2,
		duration = 3, shouldShowWarning = true, isDeadly = secret(true), iconFileID = secret(1) })
	CHECK(SvettraidAlert:IsShown(), "shown")
	EQ(SvettraidAlert.deadly:GetAlpha(), 1, "the deadly frame is lit by the game")
	CHECK(SvettraidAlert.deadly.__alphaSecret, "from the secret value")
end)

T("on you: the debuff row waits when it cannot be built", function()
	local OY = ns.OnYou
	OY:DropContainer()
	local built, tries = #MOCK.containers, MOCK.containerTries
	MOCK.combat = true
	OY:SetupDebuffs()
	EQ(MOCK.containerTries, tries, "not attempted in combat")
	CHECK(OY:DebuffState():find("combat", 1, true), "state says why: " .. OY:DebuffState())
	MOCK.combat = false
	MOCK.aurasSecret = true
	for _ = 1, 5 do OY:SetupDebuffs() end
	EQ(MOCK.containerTries, tries + 2, "two attempts while auras are secret, then it waits")
	CHECK(OY:DebuffState():find("could not be built", 1, true), "state: " .. OY:DebuffState())
	MOCK.aurasSecret = false
	MOCK.fire("PLAYER_REGEN_ENABLED")
	EQ(#MOCK.containers, built + 1, "built once it is allowed")
	enterRaid("The Barrow Deeps", 3052)
	EQ(#liveContainers(), 1, "and on in a raid")
	EQ(liveContainers()[1], SvettraidDebuffs, "the new one")
	-- Efter misslyckade försök medan auror var secret får den fler försök när de går att läsa igen
	OY:DropContainer()
	MOCK.aurasSecret = true
	for _ = 1, 3 do OY:SetupDebuffs() end
	MOCK.aurasSecret = false
	OY:SetupDebuffs()
	EQ(#liveContainers(), 1, "more attempts are allowed once auras are readable again")
end)

T("a whole fight with everything secret", function()
	MOCK.group, MOCK.raid = 10, true
	enterRaid("The Barrow Deeps", 3052)
	MOCK.tick(4)
	MOCK.spells[1308207] = { name = "Fixate", icon = 136071 }
	MOCK.secretMode, MOCK.secretNames = true, true
	MOCK.units.target = BOSS("Khalith the Dreadspinner", "player")
	MOCK.units.focus = BOSS("Broodweaver Arrax", "raid1")
	MOCK.units.raid1 = { name = "Tank", player = true }
	MOCK.combat = true
	MOCK.fire("PLAYER_REGEN_DISABLED")
	startFight(3489, "Khalith the Dreadspinner")
	MOCK.restricted = true
	for i = 1, 12 do
		MOCK.units.target.cast = { name = "Fixate", icon = 136071 }
		MOCK.fire("UNIT_SPELLCAST_START", "target", secret("g" .. i), secret(1308207), i)
		MOCK.fire("UNIT_SPELLCAST_START", "nameplate1", secret("g" .. i), secret(1308207), i)
		MOCK.tick(1)
		MOCK.fire("UNIT_SPELLCAST_SUCCEEDED", "target", secret("g" .. i), secret(1308207), i)
		MOCK.fire("UNIT_SPELLCAST_STOP", "target", secret("g" .. i), secret(1308207), i)
		MOCK.fire("RAID_BOSS_EMOTE", secret("emote %s"), secret("x"), secret(5), true)
		MOCK.fire("RAID_BOSS_WHISPER", secret("whisper %s"), secret("x"), secret(5), true)
		MOCK.fire("ENCOUNTER_WARNING", { text = secret("w"), casterName = secret("c"), targetName = secret("t"), severity = i % 3,
			duration = 3, shouldShowWarning = true, isDeadly = secret(false), iconFileID = secret(1) })
		MOCK.fire("UNIT_SPELLCAST_CHANNEL_START", "focus", secret("g"), secret(5), i)
		MOCK.units.target.target = (i % 2 == 0) and "player" or "raid1"
		MOCK.tick(8)
	end
	ns.Report:Lines()
	ns.Options:Show("bosses")
	ns.Options:Show("onyou")
	EQ(ns.OnYou.labels[1]:GetAlpha(), 1, "the target text still follows the boss")
	CHECK(bar("~ Ruinous Blight") ~= nil, "timers still run")
	MOCK.restricted = false
	MOCK.combat = false
	endFight(3489, "Khalith the Dreadspinner", true)
	MOCK.fire("PLAYER_REGEN_ENABLED")
	MOCK.tick(3)
	EQ(ns.db.history.khalith.kills, 1, "kill recorded")
	CHECK(MOCK.auraSoundFor(1308207) ~= nil, "debuff sounds in place for the next pull")
end)

---------------------------------------------------------------------------------------------------
-- Andra faktagranskningen mot källorna: tider som inte får driva, ljud som inte får lovas, ID:nas ordning
---------------------------------------------------------------------------------------------------
local function timerOf(bossKey, text)
	local found
	for _, t in ipairs(ns.Raids:Boss(bossKey).timers) do
		if t.text == text then
			CHECK(not found, bossKey .. ": one timer called " .. text)
			found = t
		end
	end
	CHECK(found ~= nil, bossKey .. ": has the timer " .. text)
	return found or {}
end

T("fact check: timers that would drift are timed once, and times are when it lands", function()
	-- Sprider mer än 1,5 s per varv i loggarna, eller DBM tidar bara den första: ingen upprepning
	for _, x in ipairs({ { "bandalar", "First Wild Slash" }, { "anara", "First Lunar Fire" }, { "sylvestris", "First Charged Shot" },
		{ "well", "First Merciless Flood" }, { "council", "Baelin: first bear (Maul)" }, { "battalion", "First Boulder Toss" } }) do
		local t = timerOf(x[1], x[2])
		CHECK(type(t.at) == "number" and t.every == nil, x[1] .. ": " .. x[2] .. " is timed once")
	end
	EQ(timerOf("battalion", "First Boulder Toss").at, 60.5, "Boulder Toss lands at 1:00, 2 s after the cast starts")
	EQ(timerOf("gharalis", "Vicious Bite").at[2], 39.9, "the second Vicious Bite comes 18-21 s after the first")
	EQ(timerOf("anara", "Starfall lands").at[1], 21.2, "Starfall: the impact, 3 s after the cast ends at 0:18")
	EQ(timerOf("anara", "Lunar Cascade (3 hits)").at, 69.3, "Lunar Cascade: the first of its three hits")
	local brambles = timerOf("nythus", "Crushing Brambles").at
	EQ(#brambles, 6, "six bramble waves are measured, no seventh")
	EQ(brambles[6], 286, "the sixth at 4:46")
	local toss = timerOf("chillhowl", "Snowlder Toss cast")
	CHECK(toss.every == nil and toss.from == "squall" and toss.after == 18.1, "Snowlder Toss: once from the pull, once after each Squall")
	EQ(timerOf("kathris", "Tether ends: Malady").after, 30.7, "Malady at the latest when the Soul Tether channel ends")
	-- Inga timers för det som följer en form eller fas som inte går att se
	for _, t in ipairs(ns.Raids:Boss("wildking").timers) do
		CHECK(not t.every, "The Wild King: nothing repeats on a clock (" .. t.text .. ")")
	end
	for _, t in ipairs(ns.Raids:Boss("minderel").timers) do
		CHECK(not t.text:find("Moonfire", 1, true) and not t.text:find("Cyclone", 1, true), "Minderel: no phase 2 timers from the pull")
	end
	-- Varje timertext ryms i stapeln
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do
			for _, t in ipairs(boss.timers or {}) do
				CHECK(#t.text <= 28, boss.key .. ": timer text fits the bar: " .. t.text)
			end
		end
	end
end)

T("fact check: Stillwind's frost stance abilities follow the stance clock", function()
	startFight(3343, "Tracker Stillwind")
	MOCK.tick(50)
	EQ(bars("~ Howling Wind"), 1, "one bar for the first wind")
	CHECK(near(bar("~ Howling Wind").remaining, 9.8, 0.4), "Howling Wind 14 s into the frost stance (1:00)")
	CHECK(near(bar("~ Second Howling Wind").remaining, 39.0, 0.4), "and again 43 s into it (1:29)")
	CHECK(near(bar("~ Freezing Arrows start").remaining, 4.4, 0.4), "Freezing Arrows from about 0:54")
	EQ(bar("~ Pierce Armor"), nil, "Pierce Armor is for tanks")
	MOCK.tick(71)
	CHECK(near(bar("~ Howling Wind").remaining, 59.8 + 92.2 - 121, 0.4), "the same in the next frost stance (2:32)")
	CHECK(near(bar("~ Frost stance").remaining, 46.0 + 92.2 - 121, 0.4), "which starts at 2:18")
	ns.Encounter:End(nil)
	ns.char.role = "tank"
	startFight(3343, "Tracker Stillwind")
	MOCK.tick(50)
	CHECK(near(bar("~ Pierce Armor").remaining, 11.7, 0.4), "tank: Pierce Armor 16 s into the frost stance")
	ns.Encounter:End(nil)
	-- Council: Baelins cykel är 70,4 s på tiondelen; björnformen sprider 5 s och visas en gång
	startFight(3347, "Council of Thorns")
	MOCK.tick(1)
	CHECK(near(bar("~ Baelin: cat (bleeds)").remaining, 5.1, 0.4), "Baelin's cat form at 0:06")
	CHECK(near(bar("~ Baelin: first bear (Maul)").remaining, 35.1, 0.4), "the first bear form at 0:36")
	MOCK.tick(29)
	CHECK(near(bar("~ Baelin's roar: stun in 4 s").remaining, 31.7, 0.4), "Empowering Roar at 1:02, the stun 4 s later")
	MOCK.tick(40)
	CHECK(near(bar("~ Baelin: cat (bleeds)").remaining, 6.1 + 70.4 - 70, 0.4), "cat form again 70.4 s later")
	EQ(bar("~ Baelin: first bear (Maul)"), nil, "the bear form is not repeated")
end)

T("fact check: sounds are only promised where a source shows a debuff, and logged IDs come first", function()
	local function ab(b, k) return ns.Raids:Ability(ns.Raids:Boss(b), k) end
	-- Ljud: bara förmågor där loggarna, DBM eller FRA visar en debuff på spelaren (eller spelfilerna för odödade bossar)
	local promised = {}
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do
			for _, a in ipairs(boss.abilities) do
				if a.you then promised[boss.key .. ":" .. a.key] = true end
			end
		end
	end
	for _, k in ipairs({ "bandalar:wrath", "decay:mycosis", "battalion:bloom", "battalion:brand", "sylvestris:ruination", "gharalis:miasma",
		"kathris:rip", "anara:lunar", "anara:umbral", "anara:fire", "stillwind:barb", "nythus:embrace", "wildking:spirit",
		"tangleclaw:bubble", "khalith:fixate", "well:power", "dellynar:tempest", "sayaad:attraction", "umbrinoth:doom", "umbrinoth:chaos" }) do
		CHECK(promised[k], k .. ": a debuff on the player, so a sound")
		promised[k] = nil
	end
	EQ(next(promised), nil, "and no other ability promises one")
	-- Det första ID:t ger ikonen: det ska vara ett som loggarna har
	EQ(ns.Raids:IDs(ab("decay", "mycosis"))[1], 1258747, "Mycosis")
	EQ(ns.Raids:IDs(ab("decay", "putrefaction"))[1], 1258974, "Putrefaction")
	EQ(ns.Raids:IDs(ab("battalion", "bloom"))[1], 1291145, "Arcane Bloom")
	EQ(ns.Raids:IDs(ab("battalion", "aegis"))[1], 1291148, "Prismatic Aegis")
	EQ(ns.Raids:IDs(ab("battalion", "curse"))[1], 1313152, "Curse of the Mountain")
	EQ(ns.Raids:IDs(ab("khalith", "gallows"))[1], 1308194, "Coiled Gallows")
	EQ(ns.Raids:IDs(ab("wildking", "assimilation"))[1], 1269048, "Assimilation")
	EQ(ns.Raids:IDs(ab("wildking", "slam"))[1], 1269868, "Savage Slam")
	EQ(ns.Raids:IDs(ab("onyxia", "roar"))[1], 22686, "Bellowing Roar")
	-- Khalith: Enrage är hennes, Berserk är Arrax' och bara känd från en guide
	EQ(ab("khalith", "enrage").id, 1311115, "Khalith's Enrage has one ID")
	EQ(ab("khalith", "berserk").id, 26662, "Arrax' Berserk is its own entry")
	EQ(ab("khalith", "berserk").src, "guide", "...and not claimed from the logs")
	EQ(ab("khalith", "webs").src, "guide", "Binding Webs is a guide claim")
	EQ(ab("well", "swell").src, "guide", "Violent Swell is not in the kill logs")
	EQ(ab("well", "enrage").id, 1335469, "the spell that fires at 4:00")
	EQ(ab("well", "tears").name, "Summon Tears", "the name the game uses")
	EQ(ab("kathris", "fear").src, "log", "Aura of Fear is in the logs")
	-- Stansernas casts och bladens egna ID:n
	EQ(ns.Raids:IDs(ab("stillwind", "blade"))[1], 1294270, "Fiery Armaments is the cast the logs show")
	EQ(ns.Raids:IDs(ab("stillwind", "chilling"))[1], 1294274, "Frosted Armaments likewise")
	-- Påståenden som granskningen strök
	CHECK(not ab("onyxia", "roar").text:find("cracks", 1, true), "Lava Eruption is one hit, not a floor effect")
	CHECK(not ab("sylvestris", "shoot").text:find("random", 1, true), "Shoot: 40 % of the shots hit tanks")
	CHECK(not ab("council", "starsurge").text:find("far away", 1, true), "Starsurge: no sign that it picks far players")
	CHECK(not ab("khalith", "pierce").text:find("armor", 1, true), "Dreadful Pierce: the number is what the tank took")
	CHECK(not ns.Raids:Boss("khalith").tips.all[1]:find("^Fixated: keep moving, away from the raid, and stay off"), "the web advice is marked as the guides'")
	CHECK(ab("gharalis", "boil").text:find("do to themselves", 1, true), "Boiling Water: logged as self-inflicted, cause unknown")
	CHECK(ab("wildking", "dreamfall").text:find("in one kill at 1:31", 1, true), "Dreamfall came late in one kill, not two")
end)

T("act: the warning box says what to do in one line, the boss panel keeps the facts", function()
	for _, raid in ipairs(ns.Raids:All()) do
		for _, boss in ipairs(raid.bosses) do
			for _, a in ipairs(boss.abilities) do
				local aid = boss.key .. ":" .. a.key
				CHECK(type(a.act) == "string" and #a.act >= 8 and #a.act <= 64, aid .. ": one short line")
				CHECK(a.act:match("[%.!]$"), aid .. ": a whole sentence")
				EQ(ns.Raids:Act(a), a.act, aid .. ": Act gives that line")
				CHECK(#a.text > #a.act or a.text == a.act, aid .. ": the long text says more")
			end
		end
	end
	-- Utan act: textens första mening, kapad om den är lång
	EQ(ns.Raids:Act({ text = "Move out. It does 3,000 a second." }), "Move out.", "no line: the first sentence")
	EQ(ns.Raids:Act({ text = "No full stop" }), "No full stop", "a text without a sentence end")
	EQ(#ns.Raids:Act({ text = string.rep("x", 300) }), 110, "a long one is cut")
	EQ(ns.Raids:Act({}), "", "nothing at all")
	EQ(ns.Raids:Act({ act = "", text = "Stand still. Really." }), "Stand still.", "an empty line counts as none")
	-- Castens varning visar raden, inte hela faktatexten
	MOCK.spells[1308207] = { name = "Fixate", icon = 136071 }
	MOCK.units.target = BOSS("Khalith the Dreadspinner", "player")
	MOCK.units.target.cast = { name = "Fixate", icon = 136071 }
	MOCK.fire("UNIT_SPELLCAST_START", "target", "guid", 1308207, 1)
	CHECK(shown("banner", "ability-khalith-fixate") ~= nil, "the cast is announced")
	-- Bossens emote likaså (när den förra varningen har slocknat)
	MOCK.fire("UNIT_SPELLCAST_STOP", "target", "guid", 1308207, 1)
	MOCK.units.target = nil
	MOCK.tick(12)
	startFight(1084, "Onyxia")
	wipe(ns.Alert.log)
	MOCK.fire("RAID_BOSS_EMOTE", "Onyxia uses Deep Breath!", "Onyxia", 5, true)
	CHECK(shown("banner", "emote-deep") ~= nil, "the emote is announced")
	EQ(SvettraidAlert.sub:GetText(), "Guides: get out of the line she faces.", "with what to do, not the whole description")
	ns.Encounter:End(nil)
	-- Chatten får raden; bossfliken får raden och sedan fakta
	local printed = {}
	local old = print
	print = function(...) table.insert(printed, table.concat({ ... }, " ")) end
	ns.Tools:PrintTactics(ns.Raids:Boss("khalith"), true)
	print = old
	local found
	for _, l in ipairs(printed) do
		if l:find("Fixate", 1, true) and l:find("Run. Away from the raid and the melee.", 1, true) then found = true end
		CHECK(#l < 400, "chat lines stay short")
	end
	CHECK(found, "/sr tactics prints the short line")
end)
