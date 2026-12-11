-- /svettraid och /sr, och knappen i addon-menyn vid minikartan.

local _, ns = ...

local HELP = {
	"/sr                     open the settings",
	"/sr pull [seconds]      pull timer (0 cancels). Leader or assistant: the whole raid sees it",
	"/sr break [minutes]     break timer (0 cancels)",
	"/sr remind 1:30 text    your own reminder, for your target's fight or every fight",
	"/sr tactics [boss]      tactics for your role (your target, the current raid's boss, or a name)",
	"/sr tactics post [boss] the same, written in your group's chat",
	"/sr boss [name]         open the boss in the settings window",
	"/sr role tank|healer|dps|auto",
	"/sr test [you|high|medium|low|bars|cast|all]",
	"/sr unlock, /sr lock    move the frames",
	"/sr version             who in the group has Svettraid",
	"/sr debug, /sr report   what the addon sees in this client",
}

-- Bossen som menas: namnet, annars ditt target, annars den pågående fighten
local function bossFor(text)
	text = ns.trim(text)
	if text ~= "" then return ns.Raids:Find(nil, text) end
	local fight = ns.Encounter:Current()
	if fight and fight.boss then return fight.boss end
	local name = ns.get(UnitName, "target")
	if type(name) == "string" then return ns.Raids:Find(nil, name) end
	return nil
end

local function listBosses()
	local raid = ns.Encounter:Raid()
	for _, r in ipairs(ns.Raids:All()) do
		if not raid or raid == r then
			local names = {}
			for _, b in ipairs(r.bosses) do table.insert(names, b.name) end
			ns.print("%s: %s", r.name, table.concat(names, ", "))
		end
	end
end

local commands = {}

commands.pull = function(rest) ns.Tools:Pull(tonumber(rest)) end
commands["break"] = function(rest) ns.Tools:Break(tonumber(rest)) end

commands.remind = function(rest)
	local r, why = ns.Reminders:Quick(rest)
	if not r then
		ns.print(why)
		return
	end
	ns.print("reminder added: \"%s\" at %s, %s.", r.text, ns.Reminders:When(r), r.boss ~= "" and ("on " .. r.boss) or "in every fight")
end

commands.tactics = function(rest)
	local post = false
	local first, more = rest:match("^(%S+)%s*(.*)$")
	if first and (first:lower() == "post" or first:lower() == "raid") then post, rest = true, more end
	local boss = bossFor(rest)
	if not boss then
		ns.print("which boss? Target it, or say a name: /sr tactics khalith")
		listBosses()
		return
	end
	if post then
		local ok, why = ns.Tools:PostTactics(boss)
		if not ok then ns.print("could not post: %s", why) end
	else
		ns.Tools:PrintTactics(boss, true)
	end
end

commands.boss = function(rest)
	local boss = bossFor(rest)
	if boss then ns.Options:ShowBoss(boss) else ns.Options:Show("bosses") end
end

commands.role = function(rest)
	local r = ns.trim(rest):lower()
	if r == "heal" or r == "heals" then r = "healer" end
	if r == "damage" or r == "dd" then r = "dps" end
	if r ~= "tank" and r ~= "healer" and r ~= "dps" and r ~= "auto" then
		ns.print("your role is %s (%s). Change it with /sr role tank, healer, dps or auto.", ns.role(), ns.char.role)
		return
	end
	ns.char.role = r
	ns.fire("ROLE_CHANGED")
	ns.print("role: %s.", r == "auto" and ("automatic (now " .. ns.role() .. ")") or r)
end

commands.test = function(rest)
	local what = ns.trim(rest):lower()
	if what == "" or what == "you" or what == "all" then
		ns.Alert:Test(3)
		ns.test(function() ns.OnYou:Test() end)
	end
	if what == "high" then ns.Alert:Test(2) end
	if what == "medium" then ns.Alert:Test(1) end
	if what == "low" then ns.Alert:Test(0) end
	if what == "bars" or what == "timers" or what == "all" then ns.Bars:Test() end
	if what == "cast" or what == "all" then ns.Casts:Test() end
end

commands.unlock = function() if ns.setLocked(false) then ns.print("frames unlocked: drag the orange handles. /sr lock when done.") end end
commands.lock = function() if ns.setLocked(true) then ns.print("frames locked.") end end
commands.version = function() ns.Tools:VersionCheck() end
commands.ver = commands.version
commands.debug = function() ns.Report:Print() end
commands.report = function() ns.Report:Show() end
commands.help = function()
	for _, line in ipairs(HELP) do print("  " .. line) end
end
commands.options = function() ns.Options:Toggle() end
commands.config = commands.options

function ns.slash(msg)
	msg = ns.trim(msg)
	if msg == "" then
		ns.Options:Toggle()
		return
	end
	local cmd, rest = msg:match("^(%S+)%s*(.*)$")
	local fn = commands[cmd:lower()]
	if not fn then
		ns.print("unknown command \"%s\". /sr help lists them.", ns.cleanText(cmd, 20))
		return
	end
	ns.try(fn, rest or "")
end

SLASH_SVETTRAID1 = "/svettraid"
SLASH_SVETTRAID2 = "/sr"
SlashCmdList["SVETTRAID"] = ns.slash

-- Addon-menyn vid minikartan (TOC: AddonCompartmentFunc)
function Svettraid_OnCompartmentClick() ns.Options:Toggle() end

function Svettraid_OnCompartmentEnter(_, button)
	if not GameTooltip then return end
	GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
	GameTooltip:AddLine("Svettraid " .. ns.VERSION)
	GameTooltip:AddLine("Click for settings. /sr help lists the commands.", 1, 1, 1)
	GameTooltip:Show()
end

function Svettraid_OnCompartmentLeave()
	if GameTooltip then GameTooltip:Hide() end
end
