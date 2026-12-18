-- luacheck settings: https://luacheck.readthedocs.io
-- Run with .\scripts\check.ps1 (or just `luacheck .` in this folder).
std = "lua51"
max_line_length = false
codes = true

exclude_files = { ".release/", ".luacheckrc" }

ignore = {
	"212/self", -- unused self in methods
	"212/_.*", -- arguments named _ or _x are unused on purpose
	"211/_.*",
}

-- The unit tests run under busted, outside the game
files["spec/"] = { std = "+busted" }

-- Globals this addon defines
globals = {
	"BagBouncerDB", "BagBouncerCharDB", -- saved variables
	"SLASH_BAGBOUNCER1",
	"SLASH_BAGBOUNCER2",
	"SlashCmdList",
}

-- The game's API the addon reads (add new ones here as they're used)
read_globals = {
	-- Lua extras the game adds
	"date", "strtrim", "hooksecurefunc",

	-- Namespaces and tables
	"C_Container", "C_Item", "C_QuestLog", "C_Spell", "C_Timer", "Enum",
	"Settings", "TooltipDataProcessor", "ITEM_QUALITY_COLORS",

	-- Frames and UI
	"CreateFrame", "UIParent", "GameTooltip", "GameTooltip_Hide", "ItemRefTooltip",
	"InterfaceOptions_AddCategory", "InterfaceOptionsFrame_OpenToCategory",
	"ChatEdit_InsertLink", "YES", "NO",

	-- Items, bags, cursor
	"GetItemInfo", "GetItemInfoInstant", "IsUsableItem", "IsEquippableItem", "C_PlayerInteractionManager",
	"GetContainerNumSlots", "GetContainerItemInfo", "GetContainerNumFreeSlots",
	"GetContainerItemQuestInfo", "PickupContainerItem", "UseContainerItem",
	"NUM_BAG_SLOTS", "NUM_TOTAL_EQUIPPED_BAG_SLOTS",
	"GetCursorInfo", "ClearCursor", "InCombatLockdown", "ITEM_OPENABLE", "LOCKED", "MerchantFrame", "wipe",

	-- Loot
	"GetNumLootItems", "GetLootSlotInfo", "GetLootSlotLink", "GetLootSlotType",
	"LootSlot", "CloseLoot", "LootFrame", "GetLootSourceInfo", "ToggleAllBags", "OpenAllBags",
	"NUM_CONTAINER_FRAMES", "ContainerFrameCombinedBags", "ContainerFrame_Update",
	"GetInboxNumItems", "GetInboxHeaderInfo", "GetInboxItem", "GetInboxItemLink", "TakeInboxMoney", "TakeInboxItem",
	"ATTACHMENTS_MAX_RECEIVE", "IsShiftKeyDown", "IsAltKeyDown", "IsControlKeyDown", "GetMouseFoci", "GetMouseFocus", "SetOverrideBindingClick", "ClearOverrideBindings",
	"UnitGUID", "UnitIsDead", "issecretvalue",
	"GetProfessions", "GetProfessionInfo", "GetNumSkillLines", "GetSkillLineInfo", "GetSpellInfo", "LOOT_SLOT_ITEM", "LOOT_SLOT_NONE", "IsModifiedClick",

	-- Quests, settings, time
	"LibQuestieDB", "C_TooltipInfo", "ITEM_STARTS_QUEST", "WorldFrame", "GetCVar", "SetCVar", "GetTime",
}
