-- Spelets encounter-tidslinje (retail-klientens system) som timers i Svettraids staplar.
-- Enligt DBM skickar Forevers raider inga sådana händelser än; då gör den här modulen ingenting och
-- timers kommer från bossdatan i stället (Modules/Reminders.lua). Kommer de, visas de: namn och ikon är
-- secret och skickas orörda till stapeln, längden är alltid läsbar.

local _, ns = ...
local TL = ns.module("Timeline")

TL.seen = 0
local SOURCE_ENCOUNTER = 0

local function cfg() return ns.db.timeline end
local function barID(id) return "tl:" .. tostring(id) end

function TL:OnAdded(info)
	self.seen = self.seen + 1
	if not cfg().on or type(info) ~= "table" then return end
	local id, source, duration = ns.field(info, "id"), ns.field(info, "source"), ns.field(info, "duration")
	if id == nil or type(duration) ~= "number" or duration <= 0 then return end
	if source ~= nil and source ~= SOURCE_ENCOUNTER then return end   -- egna och Edit Mode-händelser hoppas över
	local left = duration
	local C = C_EncounterTimeline
	if C and C.GetEventTimeRemaining then
		local r = ns.get(C.GetEventTimeRemaining, id)
		if type(r) == "number" and r > 0 then left = r end
	end
	local name, icon = ns.rawField(info, "spellName"), ns.rawField(info, "iconFileID")
	ns.Bars:Start(barID(id), { text = name, icon = icon, seconds = left, color = { 0.95, 0.55, 0.1 },
		onSoon = function()
			if not cfg().soon then return end
			ns.Alert:Feed(name, ns.Alert.COLORS[1], icon, "%s soon")
			ns.Sound:Play("soft")
		end })
end

function TL:OnState(id)
	id = ns.clean(id)
	local C = C_EncounterTimeline
	if id == nil or not (C and C.GetEventState) then return end
	local state = ns.get(C.GetEventState, id)
	local S = Enum and Enum.EncounterTimelineEventState
	if not S or state == nil then return end
	if state == S.Paused then
		ns.Bars:Pause(barID(id))
	elseif state == S.Active then
		ns.Bars:Resume(barID(id), C.GetEventTimeRemaining and ns.get(C.GetEventTimeRemaining, id) or nil)
	else
		ns.Bars:Stop(barID(id))   -- Finished / Canceled
	end
end

function TL:OnRemoved(id)
	id = ns.clean(id)
	if id ~= nil then ns.Bars:Stop(barID(id)) end
end

function TL:Available()
	local C = C_EncounterTimeline
	return C ~= nil and C.IsFeatureAvailable ~= nil and ns.get(C.IsFeatureAvailable) == true
end

function TL:State()
	return string.format("%s in this client; %d timeline event(s) seen this session",
		self:Available() and "the game's encounter timeline is available" or "the game's encounter timeline is not available", self.seen)
end

function TL:OnLogin()
	ns.on("ENCOUNTER_TIMELINE_EVENT_ADDED", function(_, info) TL:OnAdded(info) end)
	ns.on("ENCOUNTER_TIMELINE_EVENT_STATE_CHANGED", function(_, id) TL:OnState(id) end)
	ns.on("ENCOUNTER_TIMELINE_EVENT_REMOVED", function(_, id) TL:OnRemoved(id) end)
	ns.listen("ENCOUNTER_OVER", function() ns.Bars:StopPrefix("tl:") end)
end
