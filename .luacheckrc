-- luacheck settings for Toaster. Unused, shadowed and accidental names are still reported; the lists below only say which
-- globals are the game's (read-only here) and which ones the addon itself writes.

std = "lua51"
max_line_length = false

-- Written by the addon: its SavedVariables, the popup table the client reads, and the compartment line's functions.
globals = {
    "ToasterDB",
    "ToastMixDB", -- (the saved variable's old name, moved to ToasterDB at login)
    "StaticPopupDialogs",
    "Toaster_OnAddonCompartmentClick", "Toaster_OnAddonCompartmentEnter", "Toaster_OnAddonCompartmentLeave",
}

read_globals = {
    "TOOLTIP_DEFAULT_BACKGROUND_COLOR",
    -- the addon's own table, which other addons reach through _G (Core.lua writes it)
    "ToastMix",

    -- Swatch (a dependency): the fonts
    "Swatch", "STANDARD_TEXT_FONT",

    -- the game's Settings and the addon compartment
    "Settings", "CreateSettingsCheckboxWithButtonInitializer", "CreateSettingsButtonInitializer",
    "CreateSettingsListSectionHeaderInitializer", "MinimalSliderWithSteppersMixin", "EventRegistry", "C_AddOns",

    -- frames, tooltips and the chat, mail, trainer and talent windows
    "CreateFrame", "CreateFont", "UIParent", "Minimap", "GameTooltip", "MerchantFrame", "StaticPopup_Show",
    "PlayerSpellsUtil",
    "ChatFrame_OpenChat", "ChatFrame_SendBNetTell", "ChatFrame_SendTell", "ChatFrameUtil", "SendMail",
    "GetCursorPosition", "GetMinimapShape",

    -- the player, units and the world
    "UnitName", "UnitLevel", "UnitXP", "UnitXPMax", "UnitIsPVP", "UnitHonor", "UnitHonorLevel", "UnitHonorMax",
    "UnitFactionGroup", "UnitExists", "UnitPowerType", "UnitPower", "UnitPowerMax", "UnitIsDeadOrGhost",
    "UnitFullName", "UnitClass", "UnitCharacterPoints", "UnitIsPlayer", "UnitIsEnemy", "UnitHealth", "UnitHealthMax",
    "GetZoneText", "GetSubZoneText", "GetRealmName", "GetMaxPlayerLevel", "GetXPExhaustion", "GetPetHappiness",
    "GetPVPTimer", "GetWeaponEnchantInfo", "GetPlayerInfoByGUID", "IsLoggedIn", "IsResting", "IsInRaid",
    "IsInGuild", "IsInInstance", "IsPVPTimerRunning", "IsPlayerAtEffectiveMaxLevel", "InCombatLockdown",
    "IsTradeskillTrainer", "GetNumGroupMembers", "GetUnspentTalentPoints", "GetSpellTexture", "GetTime", "date",
    "Ambiguate", "geterrorhandler", "hooksecurefunc", "issecretvalue",

    -- money, bags, items and repairs
    "GetMoney", "GetItemCount", "GetItemInfoInstant", "GetInventoryItemCount", "GetInventoryItemDurability",
    "GetInventoryItemID", "GetInventoryItemLink", "GetInventoryItemTexture", "GetTargetTradeMoney",
    "GetPlayerTradeMoney", "GetSendMailMoney", "GetRepairAllCost", "CanMerchantRepair", "RepairAllItems",
    "HasNewMail", "GetInboxNumItems", "GetInboxHeaderInfo", "GetLatestThreeSenders", "GetQuestDifficultyColor",
    "GetCreatureDifficultyColor", "GetAchievementInfo", "GetBindLocation",

    -- skills, trainers and factions
    "GetSkillLineInfo", "GetNumSkillLines", "GetNumTrainerServices", "GetTrainerServiceCost",
    "GetTrainerServiceInfo", "BuyTrainerService", "GetFactionInfo", "GetNumFactions",

    -- guilds and groups
    "GetGuildInfo", "GetGuildRosterInfo", "GetNumGuildMembers",

    -- the game's own strings and colours
    "CANCEL", "TALENTS", "WHISPER", "INVSLOT_AMMO", "INVSLOT_RANGED", "ITEM_BIND_ON_EQUIP", "ITEM_BIND_ON_PICKUP",
    "ITEM_BIND_ON_USE", "ITEM_BIND_QUEST", "LOCALIZED_CLASS_NAMES_FEMALE", "LOCALIZED_CLASS_NAMES_MALE",
    "MAX_PARTY_MEMBERS", "MAX_QUESTLOG_QUESTS", "MAX_RAID_MEMBERS", "NUM_BAG_SLOTS", "CLASS_ICON_TCOORDS",
    "FACTION_BAR_COLORS", "ITEM_QUALITY_COLORS", "RAID_CLASS_COLORS",

    -- the namespaces
    "C_Container", "C_CurrencyInfo", "C_FriendList", "C_GuildInfo", "C_Item", "C_NamePlate", "C_QuestLog",
    "C_Reputation", "C_Spell", "C_Texture", "C_Timer", "C_Trainer", "C_UnitAuras", "Constants", "Enum",
}

-- The tests' stub objects take `self` whether they use it or not.
files["tools/"] = { ignore = { "212/self" } }
