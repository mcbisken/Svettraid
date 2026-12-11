-- Ljud och uppläsning.
-- Egna ljudfiler (Media/, räknas fram av tools/make_svettraid_sounds.py) så varje sorts varning låter
-- olika. Uppläsning går via spelets text-till-tal, som också får läsa upp secret-text (bossvarningens
-- text i strid): addonet ser aldrig texten, det skickar den bara vidare.

local _, ns = ...
local SO = ns.module("Sound")

local MEDIA = "Interface\\AddOns\\Svettraid\\Media\\"

-- namn -> fil. "none" = tyst.
SO.FILES = {
	alarm = "Alarm.ogg",      -- på dig / det farligaste: tre snabba höga toner
	warning = "Warning.ogg",  -- hög nivå: två toner
	info = "Info.ogg",        -- mellannivå: en ton
	soft = "Soft.ogg",        -- låg nivå, "snart": mjukt tick
	tick = "Tick.ogg",        -- nedräkning
	go = "Go.ogg",            -- pull / start
	ready = "Ready.ogg",      -- ready check
}
SO.ORDER = { "alarm", "warning", "info", "soft", "tick", "go", "ready" }

SO.played = {}            -- senaste ljuden (tester och /svettraid debug): { name, at }
local lastPlay = {}       -- [name] = tid: samma ljud högst var 0,3:e sekund
local lastSpeak = -100
local SPEAK_GAP = 1.2

function SO:Path(name)
	local file = self.FILES[name]
	return file and (MEDIA .. file) or nil
end

local function cfg() return ns.db.sound end

function SO:Play(name, force)
	if not name or name == "none" then return false end
	local c = cfg()
	if not c.on and not force then return false end
	local path = self:Path(name)
	if not path then return false end
	local now = GetTime()
	if lastPlay[name] and now - lastPlay[name] < 0.3 then return false end
	lastPlay[name] = now
	table.insert(self.played, { name = name, at = now })
	if #self.played > 20 then table.remove(self.played, 1) end
	local ok, will = false, nil
	if PlaySoundFile then ok, will = pcall(PlaySoundFile, path, c.channel or "Master") end
	if not ok or will == false then
		-- Filen saknas eller gick inte att spela: spelets raid warning-ljud
		local kit = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
		if PlaySound then pcall(PlaySound, kit, c.channel or "Master") end
	end
	return true
end

-- Rösten: spelets valda text-till-tal-röst, annars den första
local function voiceID()
	local T = C_TTSSettings
	if T and T.GetVoiceOptionID then
		local kind = Enum and Enum.TtsVoiceType and Enum.TtsVoiceType.Standard or 0
		local id = ns.get(T.GetVoiceOptionID, kind)
		if type(id) == "number" then return id end
	end
	local V = C_VoiceChat
	if V and V.GetTtsVoices then
		local voices = ns.get(V.GetTtsVoices)
		local first = type(voices) == "table" and voices[1]
		if type(first) == "table" and type(first.voiceID) == "number" then return first.voiceID end
	end
	return 0
end

-- Läs upp. text får vara secret (skickas orörd till spelet). Ger true om spelet tog emot den.
function SO:Speak(text, force)
	if not force and (cfg().speak or "off") == "off" then return false end
	if not ns.has(text) then return false end
	local now = GetTime()
	if now - lastSpeak < SPEAK_GAP then return false end
	if not ns.isSecret(text) then
		if type(text) ~= "string" then return false end
		-- Färgkoder och texturer läses inte upp
		text = text:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	end
	local V = C_VoiceChat
	if not (V and V.SpeakText) then return false end
	lastSpeak = now
	-- Forever: SpeakText(voiceID, text, rate, volume, overlap)
	local ok = pcall(V.SpeakText, voiceID(), text, 0, 100, true)
	return ok
end

-- Ska en varning på den här nivån (0 låg, 1 mellan, 2 hög, 3 på dig) läsas upp?
function SO:SpeakFor(level)
	local mode = cfg().speak or "off"
	if mode == "all" then return true end
	if mode == "high" then return (level or 0) >= 2 end
	return false
end

function SO:CanSpeak()
	return C_VoiceChat ~= nil and C_VoiceChat.SpeakText ~= nil
end
