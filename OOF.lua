--[[
	Oof Kill Sound

	Patch 12.0 (Midnight) moved CombatLogGetCurrentEventInfo() into the secure
	environment, so addons can no longer read COMBAT_LOG_EVENT_UNFILTERED.
	This version is built on the replacement frame events instead:

	  PARTY_KILL (attackerGUID, targetGUID) - someone in your group got a killing blow
	  UNIT_DIED  (unitGUID)                 - a unit died
	  PLAYER_DEAD                           - you died

	The killer in PARTY_KILL is hidden from addons, so every party/raid kill
	plays the sound.
]]

local addonName = ...;

-- If another copy of this addon (e.g. an old folder under a different name)
-- already loaded, stay out of the way: both would register the same settings,
-- which breaks the options panel, and every kill would oof twice.
if OofGotEm_LoadedFrom then
	local loadedFrom = OofGotEm_LoadedFrom;
	local warner = CreateFrame("Frame");
	warner:RegisterEvent("PLAYER_LOGIN");
	warner:SetScript("OnEvent", function()
		print(("|cffff8000OofGotEm:|r another copy is already loaded from AddOns\\%s, so the copy in AddOns\\%s is disabled. Delete the %s folder."):format(loadedFrom, addonName, addonName));
	end);
	return;
end
OofGotEm_LoadedFrom = addonName;

local SOUND_FILE = "Interface\\AddOns\\" .. addonName .. "\\roblox-death-sound.mp3";
local SOUND_SPACING = 0.1;  -- seconds between queued sounds
local MAX_QUEUED_SOUNDS = 8; -- cap so a big AoE pull doesn't queue 40 oofs

local SOUND_CHANNELS = { "Master", "SFX", "Music", "Ambience", "Dialog" };

local DEFAULTS = {
	SoundChannel = "Master",
	PlayOnPartyKills = true,       -- any killing blow by you, your pet, or your group
	PlayOnMyDeath = true,
	PlayOnGroupDeaths = false,     -- a party/raid member dies
	Debug = false,
};

local frame = CreateFrame("Frame");
local queuedSounds = 0;
local settingsCategory;

-- Helpers -------------------------------------------------------------------

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value);
end

local function Debug(...)
	if OofKill_Settings and OofKill_Settings.Debug then
		print("|cffff8000OOF Kill:|r", ...);
	end
end

-- Returns a readable unit token for a GUID ("player", "party2", ...), or nil
-- if the unit isn't known to us or its identity is restricted.
-- UnitTokenFromGUID accepts secret GUIDs, and its result is only secret for
-- units outside the group, so this works for group members in instances too.
local function ResolveUnitToken(guid)
	if guid == nil then
		return nil;
	end

	local ok, token = pcall(UnitTokenFromGUID, guid);
	if not ok or IsSecret(token) or type(token) ~= "string" then
		return nil;
	end
	return token;
end

-- Sound ---------------------------------------------------------------------

local function PlayOof()
	PlaySoundFile(SOUND_FILE, OofKill_Settings.SoundChannel);
	queuedSounds = math.max(queuedSounds - 1, 0);
end

local function QueueOof(reason)
	if queuedSounds >= MAX_QUEUED_SOUNDS then
		return;
	end
	Debug("oof:", reason or "test");
	queuedSounds = queuedSounds + 1;
	C_Timer.After(queuedSounds * SOUND_SPACING, PlayOof);
end

-- Event handlers ------------------------------------------------------------

local function OnUnitDied(unitGUID)
	if not OofKill_Settings.PlayOnGroupDeaths then
		return;
	end

	-- Mobs resolve to a secret token (or nil) and are skipped.
	local token = ResolveUnitToken(unitGUID);
	if token and (token:find("^party") or token:find("^raid"))
			and not UnitIsUnit(token, "player") and UnitIsPlayer(token) then
		QueueOof("group death");
	end
end

-- Settings ------------------------------------------------------------------

local function InitSettings()
	OofKill_Settings = OofKill_Settings or {};
	for key, value in pairs(DEFAULTS) do
		if OofKill_Settings[key] == nil then
			OofKill_Settings[key] = value;
		end
	end
	if not tContains(SOUND_CHANNELS, OofKill_Settings.SoundChannel) then
		OofKill_Settings.SoundChannel = DEFAULTS.SoundChannel;
	end
end

local function AddCheckbox(category, key, label, tooltip)
	local setting = Settings.RegisterAddOnSetting(category, "OOFKILL_" .. key:upper(), key,
		OofKill_Settings, Settings.VarType.Boolean, label, DEFAULTS[key]);
	Settings.CreateCheckbox(category, setting, tooltip);
	return setting;
end

local function RegisterSettings()
	local category = Settings.RegisterVerticalLayoutCategory("OOF Kill");

	local channelSetting = Settings.RegisterAddOnSetting(category, "OOFKILL_SOUNDCHANNEL", "SoundChannel",
		OofKill_Settings, Settings.VarType.String, "Sound Channel", DEFAULTS.SoundChannel);
	local function GetChannelOptions()
		local container = Settings.CreateControlTextContainer();
		for _, channel in ipairs(SOUND_CHANNELS) do
			container:Add(channel, channel);
		end
		return container:GetData();
	end
	Settings.CreateDropdown(category, channelSetting, GetChannelOptions,
		"Which volume slider the oof follows.");

	AddCheckbox(category, "PlayOnPartyKills", "Play on party kills",
		"Oof whenever you, your pet, or anyone in your party or raid lands a killing blow.");
	AddCheckbox(category, "PlayOnMyDeath", "Play on my death",
		"Oof when you die.");
	AddCheckbox(category, "PlayOnGroupDeaths", "Play on group member deaths",
		"Oof whenever a party or raid member dies.");

	Settings.RegisterAddOnCategory(category);
	settingsCategory = category;
end

-- Event wiring --------------------------------------------------------------

local function SafeRegister(event)
	local ok = pcall(frame.RegisterEvent, frame, event);
	if not ok then
		Debug("event not available on this client:", event);
	end
end

frame:SetScript("OnEvent", function(self, event, ...)
	if event == "PARTY_KILL" then
		if OofKill_Settings.PlayOnPartyKills then
			QueueOof("party kill");
		end
	elseif event == "UNIT_DIED" then
		OnUnitDied(...);
	elseif event == "PLAYER_DEAD" then
		if OofKill_Settings.PlayOnMyDeath then
			QueueOof("my death");
		end
	elseif event == "ADDON_LOADED" and ... == addonName then
		self:UnregisterEvent("ADDON_LOADED");
		InitSettings();
		RegisterSettings();
		SafeRegister("PARTY_KILL");
		SafeRegister("UNIT_DIED");
		frame:RegisterEvent("PLAYER_DEAD");
	end
end);
frame:RegisterEvent("ADDON_LOADED");

-- Slash commands ------------------------------------------------------------

SLASH_OOFTEST1 = "/ooftest";
SlashCmdList["OOFTEST"] = function()
	QueueOof("test");
end;

SLASH_OOFKILL1 = "/oof";
SlashCmdList["OOFKILL"] = function(msg)
	msg = strtrim((msg or ""):lower());
	if msg == "test" then
		QueueOof("test");
	elseif msg == "debug" then
		OofKill_Settings.Debug = not OofKill_Settings.Debug;
		print("|cffff8000OOF Kill:|r debug " .. (OofKill_Settings.Debug and "on" or "off"));
	elseif settingsCategory then
		Settings.OpenToCategory(settingsCategory:GetID());
	end
end;
