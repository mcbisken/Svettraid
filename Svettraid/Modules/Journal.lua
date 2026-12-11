-- Spelets Encounter Journal, om den har raiden: bossarnas encounter-ID:n (så att bossen känns igen på
-- ID:t även i en klient på ett annat språk) och spelets egen beskrivning av varje boss.
-- Allt är skyddat: saknas journalen eller raiden i den händer ingenting.

local _, ns = ...
local J = ns.module("Journal")

J.desc = {}        -- [bosskey] = spelets beskrivning
J.unknown = {}     -- bossar i journalen som saknas i bossdatan: { name, id }
local scanned = {} -- [kartans ID] = true
local state = "not read yet"

-- Läs journalen för instansen med kartans ID map. Ger antalet bossar som kändes igen.
function J:Scan(map)
	if type(map) ~= "number" then return 0 end
	scanned[map] = true
	local C = C_EncounterJournal
	if not (C and C.GetInstanceForGameMap and EJ_GetEncounterInfoByIndex) then
		state = "this client has no Encounter Journal for addons"
		return 0
	end
	local instance = ns.get(C.GetInstanceForGameMap, map)
	if type(instance) ~= "number" or instance <= 0 then
		state = "the Encounter Journal does not have this raid"
		return 0
	end
	local known, total = 0, 0
	for i = 1, 30 do
		local ok, name, description, _, _, _, _, encounterID = pcall(EJ_GetEncounterInfoByIndex, i, instance)
		name = ok and ns.clean(name) or nil
		if type(name) ~= "string" or name == "" then break end
		total = total + 1
		encounterID = ns.clean(encounterID)
		description = ns.clean(description)
		local boss = ns.Raids:Find(type(encounterID) == "number" and encounterID or nil, name)
		if boss then
			known = known + 1
			if type(encounterID) == "number" then ns.db.encounters[encounterID] = boss.key end
			if type(description) == "string" and description ~= "" then J.desc[boss.key] = description end
		else
			table.insert(J.unknown, { name = name, id = encounterID })
		end
	end
	state = string.format("%d of %d journal bosses matched", known, total)
	return known
end

function J:Description(boss) return J.desc[boss.key] end
function J:State() return state end

function J:OnLogin()
	ns.listen("RAID_ENTERED", function(_, _, map)
		if type(map) == "number" and not scanned[map] then
			ns.after(2, function() J:Scan(map) end)
		end
	end)
end
