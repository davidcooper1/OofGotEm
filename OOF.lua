--[[
	Oof Kill Sound

	Patch 12.0 (Midnight) moved CombatLogGetCurrentEventInfo() into the secure
	environment, so addons can no longer read COMBAT_LOG_EVENT_UNFILTERED.
	This version is built on the replacement frame events instead:

	  PARTY_KILL (attackerGUID, targetGUID) - someone in your group got a killing blow
	  UNIT_DIED  (unitGUID)                 - a unit died
	  PLAYER_DEAD                           - you died

	The GUID payloads may be "secret values" (they can't be compared or read by
	addon code) when restrictions are active, e.g. in combat or in instances.
	UnitTokenFromGUID() still accepts secret GUIDs, and its result only stays
	secret for units outside your group, so it tells us whether the killer was
	you, your pet, or a group member. If the killer can't be identified at all,
	an option decides whether any group kill should play the sound instead.
]]

local addonName = ...;

local SOUND_FILE = "Interface\\AddOns\\" .. addonName .. "\\roblox-death-sound.mp3";
local SOUND_SPACING = 0.1;  -- seconds between queued sounds
local MAX_QUEUED_SOUNDS = 8; -- cap so a big AoE pull doesn't queue 40 oofs

local SOUND_CHANNELS = { "Master", "SFX", "Music", "Ambience", "Dialog" };

local DEFAULTS = {
	SoundChannel = "Master",
	PlayOnMyKills = true,          -- your killing blows and your pet's
	PlayOnMyDeath = true,
	PlayOnGroupKills = false,      -- any killing blow by a party/raid member
	PlayOnGroupDeaths = false,     -- a party/raid member dies
	FallbackToGroupKills = true,   -- when the killer is hidden, treat any group kill as yours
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

-- Returns a readable unit token for a GUID ("player", "pet", "party2", ...),
-- or nil if the unit isn't known to us or its identity is restricted.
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

local function SafeUnitIsUnit(unit1, unit2)
	local ok, result = pcall(UnitIsUnit, unit1, unit2);
	if not ok or IsSecret(result) then
		return false;
	end
	return result and true or false;
end

local function IsMineToken(token)
	if token == "player" or token == "pet" or token == "vehicle" then
		return true;
	end
	return SafeUnitIsUnit(token, "player") or (UnitExists("pet") and SafeUnitIsUnit(token, "pet"));
end

local function IsGroupToken(token)
	return token:find("^party") ~= nil or token:find("^raid") ~= nil;
end

-- Classifies who a GUID belongs to.
-- Returns "mine", "group", "other", or "unknown" (identity hidden).
local function ClassifyGUID(guid)
	if guid == nil then
		return "unknown";
	end

	if not IsSecret(guid) then
		if guid == UnitGUID("player") then
			return "mine";
		end
		local petGUID = UnitGUID("pet");
		if petGUID and not IsSecret(petGUID) and guid == petGUID then
			return "mine";
		end
	end

	local token = ResolveUnitToken(guid);
	if token == nil then
		-- A readable GUID that didn't match us and has no group token is someone else.
		return IsSecret(guid) and "unknown" or "other";
	end
	if IsMineToken(token) then
		return "mine";
	end
	if IsGroupToken(token) then
		return "group";
	end
	return "other";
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

local function OnPartyKill(attackerGUID)
	local s = OofKill_Settings;
	local who = ClassifyGUID(attackerGUID);
	Debug("PARTY_KILL attacker =", who);

	if who == "mine" then
		if s.PlayOnMyKills or s.PlayOnGroupKills then
			QueueOof("my kill");
		end
	elseif who == "group" then
		if s.PlayOnGroupKills then
			QueueOof("group kill");
		end
	elseif who == "unknown" then
		-- PARTY_KILL only fires for kills by you or your group, so this was a
		-- group kill whose killer is hidden from addons.
		if s.PlayOnGroupKills or (s.PlayOnMyKills and s.FallbackToGroupKills) then
			QueueOof("group kill (killer hidden)");
		end
	end
end

local function OnUnitDied(unitGUID)
	if not OofKill_Settings.PlayOnGroupDeaths then
		return;
	end

	-- Mob GUIDs are secret in combat; those can never be group members.
	if IsSecret(unitGUID) then
		return;
	end

	local token = ResolveUnitToken(unitGUID);
	if token and IsGroupToken(token) and not IsMineToken(token) and UnitIsPlayer(token) then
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
	OofKill_Previous_Version = C_AddOns.GetAddOnMetadata(addonName, "Version");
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

	AddCheckbox(category, "PlayOnMyKills", "Play on my kills",
		"Oof when you or your pet land a killing blow.");
	AddCheckbox(category, "PlayOnMyDeath", "Play on my death",
		"Oof when you die.");
	AddCheckbox(category, "FallbackToGroupKills", "Play when killer is hidden",
		"In combat and in dungeons/raids the game can hide who landed a killing blow. "
		.. "When that happens, play the sound for any group kill rather than staying silent.");
	AddCheckbox(category, "PlayOnGroupKills", "Play on all group kills",
		"Oof whenever anyone in your party or raid lands a killing blow.");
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
		OnPartyKill(...);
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
