-- Bag Bouncer: saved settings, messages, item and bag helpers, tooltips and
-- the /bb command. Looting is in Loot.lua, destroying in Destroy.lua.

local ADDON, ns = ...
local Rules = ns.Rules
ns.TITLE = "Bag Bouncer"

-- Messages --------------------------------------------------------------------

local MAX_LOG = 200

local function AddLog(line)
	local db = BagBouncerDB
	if not db then return end
	db.log = db.log or {}
	table.insert(db.log, date("%H:%M:%S ") .. line)
	while #db.log > MAX_LOG do table.remove(db.log, 1) end
end

-- Printed in chat and saved (readable after a /reload)
function ns.Print(msg, ...)
	if select("#", ...) > 0 then msg = msg:format(...) end
	print("|cff66ccffBag Bouncer:|r " .. msg)
	AddLog(msg)
end

-- Saved only, not printed
function ns.Log(msg, ...)
	if select("#", ...) > 0 then msg = msg:format(...) end
	AddLog("(log) " .. msg)
end

-- Settings --------------------------------------------------------------------

local function InitDB()
	BagBouncerDB = BagBouncerDB or {}
	Rules.FillDefaults(BagBouncerDB, ns.DEFAULTS, ns.LIST_KEYS)
	ns.db = BagBouncerDB
	BagBouncerCharDB = BagBouncerCharDB or {}
	Rules.FillDefaults(BagBouncerCharDB, ns.CHAR_DEFAULTS, ns.LIST_KEYS)
	ns.charDB = BagBouncerCharDB
end

-- Items, tolerant of API differences between client versions -----------------

local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- What the rules need to know about an item (a link or an ID). quality is nil
-- while the game hasn't loaded the item yet, which the rules treat as "keep".
local function BaseItemInfo(item)
	local id = Rules.ItemID(item)
	local name, link, quality, _, _, _, _, maxStack, _, icon, sellPrice, classID, subclassID, bindType, _, _, isCraftingReagent = GetInfo(item)
	if not name then
		if id and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
		local _, _, _, _, icon2, class2, sub2
		if GetInfoInstant then _, _, _, _, icon2, class2, sub2 = GetInfoInstant(item) end
		return { id = id, link = type(item) == "string" and item:find("|H") and item or nil,
			icon = icon2, classID = class2, subclassID = sub2 }
	end
	return {
		id = id or Rules.ItemID(link), name = name, link = link, quality = quality,
		maxStack = maxStack, icon = icon, sellPrice = sellPrice,
		classID = classID, subclassID = subclassID, bindType = bindType,
		isCraftingReagent = isCraftingReagent == true, -- (what the reagent bag takes)
	}
end

-- Whether this character marked an item to sell at the next vendor
function ns.IsMarkedToSell(id)
	local marks = ns.charDB and ns.charDB.sellNext
	return id ~= nil and marks ~= nil and marks[id] == true
end

function ns.ItemInfo(item)
	local info = BaseItemInfo(item)
	info.markedToSell = ns.IsMarkedToSell(info.id)
	return info
end

-- An item's name for messages: its link when known
function ns.ItemText(info)
	if not info then return "?" end
	return info.link or info.name or ("item:" .. tostring(info.id))
end

-- Quality colour (r, g, b)
function ns.QualityColor(quality)
	if quality and C_Item and C_Item.GetItemQualityColor then
		local r, g, b = C_Item.GetItemQualityColor(quality)
		if r then return r, g, b end
	end
	local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if c then return c.r, c.g, c.b end
	return 1, 1, 1
end

-- An item from what the player typed: a link (shift-click an item into the
-- box), an item ID, or the name of an item the game has seen this session.
function ns.ParseItemArg(text)
	text = text and strtrim(text) or ""
	if text == "" then return nil end
	local id = Rules.ItemID(text)
	if id then return id end
	local _, link = GetInfo(text)
	return link and Rules.ItemID(link)
end

-- Bags ------------------------------------------------------------------------

local C = C_Container
local NUM_BAGS = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
ns.NUM_BAGS = NUM_BAGS

local function NumSlots(bag)
	if C and C.GetContainerNumSlots then return C.GetContainerNumSlots(bag) or 0 end
	return GetContainerNumSlots(bag) or 0
end
ns.NumSlots = NumSlots

-- { id, link, count, locked, isBound } for the item in a bag slot, or nil.
-- isBound is nil on clients that don't say; Rules.IsBound then goes by how
-- the item binds.
function ns.BagItem(bag, slot)
	if C and C.GetContainerItemInfo then
		local t = C.GetContainerItemInfo(bag, slot)
		if not t then return nil end
		return { id = t.itemID, link = t.hyperlink, count = t.stackCount, locked = t.isLocked, isBound = t.isBound,
			hasLoot = t.hasLoot }
	end
	local _, count, locked, _, _, lootable, link, _, _, id = GetContainerItemInfo(bag, slot)
	if not link then return nil end
	return { id = id or Rules.ItemID(link), link = link, count = count, locked = locked, hasLoot = lootable }
end

-- Calls fn(bag, slot, item) for every item in the bags
function ns.EachBagItem(fn)
	for bag = 0, NUM_BAGS do
		for slot = 1, NumSlots(bag) do
			local item = ns.BagItem(bag, slot)
			if item then fn(bag, slot, item) end
		end
	end
end

-- The reagent bag (the fifth bag slot), on clients that have one
local REAGENT_BAG = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
ns.REAGENT_BAG = REAGENT_BAG

local function NumFree(bag)
	if C and C.GetContainerNumFreeSlots then return C.GetContainerNumFreeSlots(bag) end
	return GetContainerNumFreeSlots(bag)
end

-- Free slots in bags that take any item (not profession bags, not the
-- reagent bag)
function ns.FreeSlots()
	local free = 0
	for bag = 0, NUM_BAGS do
		if ns.IsGeneralBag(bag) then free = free + (NumFree(bag) or 0) end
	end
	return free
end

-- Whether a bag takes any item: not a profession bag, not the reagent bag
function ns.IsGeneralBag(bag)
	if bag == REAGENT_BAG then return false end
	local _, family = NumFree(bag)
	return family == 0 or family == nil
end

-- Whether a reagent bag is equipped
function ns.HasReagentBag()
	return REAGENT_BAG ~= nil and NumSlots(REAGENT_BAG) > 0
end

-- The first empty slot in the reagent bag, or nil
function ns.ReagentBagFreeSlot()
	if not REAGENT_BAG then return nil end
	for slot = 1, NumSlots(REAGENT_BAG) do
		if not ns.BagItem(REAGENT_BAG, slot) then return slot end
	end
	return nil
end

-- Whether `count` of an item fits on stacks already in the bags
function ns.StackRoom(id, count, maxStack)
	if not (id and maxStack) or maxStack <= 1 then return false end
	local room = 0
	ns.EachBagItem(function(_, _, item)
		if item.id == id then room = room + math.max(0, maxStack - (item.count or 0)) end
	end)
	return room >= (count or 1)
end

-- Where an item is in the bags (the first stack), or nil
function ns.FindBagItem(id)
	local foundBag, foundSlot
	ns.EachBagItem(function(bag, slot, item)
		if not foundBag and item.id == id then foundBag, foundSlot = bag, slot end
	end)
	return foundBag, foundSlot
end

function ns.PickupBagItem(bag, slot)
	if C and C.PickupContainerItem then C.PickupContainerItem(bag, slot) else PickupContainerItem(bag, slot) end
end

function ns.UseBagItem(bag, slot)
	if C and C.UseContainerItem then C.UseContainerItem(bag, slot) else UseContainerItem(bag, slot) end
end

-- isQuestItem, questID, isActive for an item in the bags
local function BagQuestInfo(bag, slot)
	local fn = (C and C.GetContainerItemQuestInfo) or GetContainerItemQuestInfo
	if not fn then return nil end
	local a, b, c = fn(bag, slot)
	if type(a) == "table" then return a.isQuestItem, a.questID, a.isActive end
	return a, b, c
end

-- Quests ----------------------------------------------------------------------

-- The quest log isn't loaded right after login; until it is, no quest item
-- counts as old (Destroy.lua sets this a few seconds after login).
ns.questLogReady = false

-- Questie's database (the QuestieDB addon): which quests use an item, and
-- which quest it starts. Returns related (a list, or nil when Questie isn't
-- there or doesn't know the item) and startQuestID.
local function QuestieItem(id)
	local db = LibQuestieDB
	if not (id and type(db) == "table" and db.Item and db.Item.Get) then return nil end
	local ok1, related = pcall(db.Item.Get, id, "relatedQuests")
	local ok2, start = pcall(db.Item.Get, id, "startQuest")
	return ok1 and type(related) == "table" and related or nil, ok2 and tonumber(start) or nil
end

function ns.HasQuestie()
	return type(LibQuestieDB) == "table" and LibQuestieDB.Item ~= nil
end

local function InQuestLog(questID)
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
		return C_QuestLog.GetLogIndexForQuestID(questID) ~= nil
	end
	if C_QuestLog and C_QuestLog.IsOnQuest then return C_QuestLog.IsOnQuest(questID) end
	return true -- can't tell: treat it as still needed
end

local function QuestCompleted(questID)
	if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(questID) == true end
	return false -- can't tell: treat it as still needed
end

-- The left-hand lines of a bag item's tooltip (plain strings only), or nil
-- when the tooltip can't be read
local scanTip
function ns.BagTooltipLines(bag, slot)
	local lines = {}
	local function Add(text)
		if type(text) == "string" and (not issecretvalue or not issecretvalue(text)) then table.insert(lines, text) end
	end
	if C_TooltipInfo and C_TooltipInfo.GetBagItem then
		local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
		if not (ok and data and data.lines) then return nil end
		for _, line in ipairs(data.lines) do Add(line.leftText) end
		return lines
	end
	if not scanTip then
		scanTip = CreateFrame("GameTooltip", "BagBouncerScanTip", nil, "GameTooltipTemplate")
	end
	scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
	scanTip:ClearLines()
	scanTip:SetBagItem(bag, slot)
	local n = scanTip:NumLines() or 0
	if n == 0 then return nil end
	for i = 1, n do
		local fs = _G["BagBouncerScanTipTextLeft" .. i]
		if fs then Add(fs:GetText()) end
	end
	return lines
end

-- Whether a bag item's tooltip says "This Item Begins a Quest": true / false,
-- or nil when the tooltip can't be read (the rules then keep the item)
local function StartsQuest(bag, slot)
	local marker = ITEM_STARTS_QUEST
	if type(marker) ~= "string" then return nil end
	local lines = ns.BagTooltipLines(bag, slot)
	if not lines then return nil end
	for _, line in ipairs(lines) do
		if line == marker then return true end
	end
	return false
end

-- An item in the bags, described for the rules
function ns.DescribeBagItem(bag, slot, bagItem)
	bagItem = bagItem or ns.BagItem(bag, slot)
	if not bagItem then return nil end
	local info = ns.ItemInfo(bagItem.link or bagItem.id)
	info.id = info.id or bagItem.id
	info.link = info.link or bagItem.link
	info.count = bagItem.count or 1
	info.isBound = bagItem.isBound
	info.value = Rules.Value(info)
	if info.classID == Rules.CLASS.QUEST and ns.questLogReady then
		local related, questieStart = QuestieItem(info.id)
		if related then -- without Questie nothing is old, so don't bother
			local _, questID = BagQuestInfo(bag, slot)
			local q = { related = related, startQuestID = questID or questieStart }
			if not q.startQuestID then q.startsQuest = StartsQuest(bag, slot) end
			info.isOldQuest = Rules.IsOldQuestItem(q, InQuestLog, QuestCompleted)
		end
	end
	return info
end

-- Bag items that count as trash, cheapest first: { bag, slot, info, value }.
-- Leaves out items the player wouldn't destroy earlier this session.
function ns.BagTrash()
	local list = {}
	ns.EachBagItem(function(bag, slot, item)
		if item.locked or (ns.WasDeclined and ns.WasDeclined(item.id)) then return end
		local info = ns.DescribeBagItem(bag, slot, item)
		if info and Rules.Classify(info, ns.db) == "trash" and info.value then
			table.insert(list, { bag = bag, slot = slot, info = info, value = info.value })
		end
	end)
	table.sort(list, function(a, b) return a.value < b.value end)
	return list
end

-- Skinning ----------------------------------------------------------------------

local SKINNING_SKILL_LINE = 393
local SKINNING_SPELL = 8613 -- (its name is the profession's name, in the game's language)

-- Whether the character has the Skinning profession. False when the game
-- can't say, so skinning mode stays off rather than guessing.
function ns.KnowsSkinning()
	if GetProfessions and GetProfessionInfo then
		local profs = { GetProfessions() }
		for i = 1, 2 do -- the two main professions
			if profs[i] then
				local skillLine = select(7, GetProfessionInfo(profs[i]))
				if skillLine == SKINNING_SKILL_LINE then return true end
			end
		end
		return false
	end
	if GetNumSkillLines and GetSkillLineInfo then
		local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(SKINNING_SPELL))
			or (GetSpellInfo and GetSpellInfo(SKINNING_SPELL)) or "Skinning"
		for i = 1, GetNumSkillLines() do
			if GetSkillLineInfo(i) == name then return true end
		end
	end
	return false
end

-- Whether a skinning knife is in the bags
function ns.HasSkinningKnife()
	local items = {}
	ns.EachBagItem(function(_, _, item)
		table.insert(items, { id = item.id, name = item.link and item.link:match("%[(.-)%]") })
	end)
	return Rules.HasSkinningTool(items)
end

-- Lists -----------------------------------------------------------------------

ns.LISTS = {
	whitelist = "never-destroy list",
	blacklist = "always-destroy list",
	bank = "send-to-bank list",
	neverLoot = "never-loot list",
	vendor = "always-sell list",
	sellNext = "sell-next-visit list (this character)",
}

local function ListTable(which)
	if which == "bank" then return ns.db.bank.items end
	if which == "sellNext" then return ns.charDB.sellNext end
	return ns.db[which]
end
ns.ListTable = ListTable

-- Conflicting rules ----------------------------------------------------------

local NOTE_TEXT = {
	enabled = "Manage looting is off, so nothing is handed to you to destroy until you turn it on (/bb).",
	dryRun = "Dry run is on, so it won't be handed to you to destroy yet: you'll only see that it would be.",
	bankOff = "Moving items to the bank is off. Turn it on in the Bank section of the options (/bb) for this to happen.",
	lootOff = "Manage looting is off, so it's still looted until you turn it on (/bb).",
	dryRunLoot = "Dry run is on, so it's still looted: you'll only see that it would be left.",
	skinning = "Skinning mode is on: a corpse with this item left on it can't be skinned.",
	noSellPrice = "Vendors don't buy this item, so it won't be sold.",
	sellAddonOff = "Manage looting is off, so nothing is sold until you turn it on (/bb).",
	sellOff = "Auto sell is off. Turn it on in the Vendor section of the options (/bb) for this to happen.",
	dryRunSell = "Dry run is on, so it won't be sold yet: you'll only see that it would be.",
}

local function OverrideText(o)
	if o.kind == "quality" then
		return ("its quality (%s) is protected"):format(Rules.QUALITY_NAMES[o.detail] or "this quality")
	elseif o.kind == "type" then
		return ("its type (%s) is protected"):format(Rules.TypeLabel(o.detail))
	end
	return "it's soulbound or account-bound, which you protect"
end

-- The confirmation's text for moves and overrides
local function ConflictText(which, info, moves, overrides)
	local parts = {}
	local name = ns.ItemText(info)
	if #moves > 0 then
		local from = {}
		for _, m in ipairs(moves) do table.insert(from, "your " .. ns.LISTS[m]) end
		table.insert(parts, ("%s is on %s. Adding it to your %s takes it off %s."):format(
			name, table.concat(from, " and "), ns.LISTS[which], #moves > 1 and "both" or "that list"))
	end
	if #overrides > 0 then
		local why = {}
		for _, o in ipairs(overrides) do table.insert(why, OverrideText(o)) end
		table.insert(parts, ("%s: %s. Your always-destroy list beats that, so it will be handed to you to destroy anyway (Bag Bouncer always asks first)."):format(
			#moves > 0 and "Also" or name, table.concat(why, "; ")))
	end
	table.insert(parts, ("Add it to your %s?"):format(ns.LISTS[which]))
	return table.concat(parts, "\n\n")
end

-- Adds an item to a list. If that clashes with another list or a protection,
-- asks first (unless `confirmed`); taking it off the other list is part of
-- saying yes. Returns true once added.
function ns.AddToList(which, id, confirmed)
	if not id then return false end
	local info = ns.ItemInfo(id)
	local bag, slot = ns.FindBagItem(id)
	if bag then info = ns.DescribeBagItem(bag, slot) or info end -- (knows if it's bound)
	info.id = info.id or id
	local lists = { whitelist = ns.db.whitelist, blacklist = ns.db.blacklist, bank = ns.db.bank.items,
		neverLoot = ns.db.neverLoot, vendor = ns.db.vendor, sellNext = ns.charDB.sellNext }
	local moves, overrides, notes = Rules.ListConflicts(which, info, ns.db, lists)
	if not confirmed and (#moves > 0 or #overrides > 0) then
		ns.ConfirmYesNo(ConflictText(which, info, moves, overrides), function() ns.AddToList(which, id, true) end)
		return false
	end
	for _, m in ipairs(moves) do
		if lists[m][id] then
			lists[m][id] = nil
			ns.Print("Removed %s from your %s.", ns.ItemText(info), ns.LISTS[m])
		end
	end
	ListTable(which)[id] = true
	ns.Print("Added %s to your %s.", ns.ItemText(info), ns.LISTS[which])
	for _, n in ipairs(notes) do ns.Print(NOTE_TEXT[n]) end
	if ns.RefreshOptions then ns.RefreshOptions() end
	if ns.RefreshBagMarks then ns.RefreshBagMarks() end
	if which == "blacklist" and ns.ScanBags then ns.ScanBags() end
	return true
end

function ns.RemoveFromList(which, id)
	if not (id and ListTable(which)[id]) then return false end
	ListTable(which)[id] = nil
	ns.Print("Removed %s from your %s.", ns.ItemText(ns.ItemInfo(id)), ns.LISTS[which])
	if ns.RefreshOptions then ns.RefreshOptions() end
	if ns.RefreshBagMarks then ns.RefreshBagMarks() end
	return true
end

-- Alt-click in the bags: mark an item to sell at the next vendor, or unmark it
function ns.ToggleSellMark(id)
	if not id then return end
	if ns.IsMarkedToSell(id) then ns.RemoveFromList("sellNext", id) else ns.AddToList("sellNext", id) end
end

-- Tooltips: what Bag Bouncer will do with an item -----------------------------

-- Every item gets one line: looted or left, destroyed or not, sold, banked
local function AddTooltipLine(tooltip, link)
	if not (ns.db and ns.db.tooltip and link) then return end
	local info = ns.ItemInfo(link)
	-- The copy in the bags knows more (bound, for a quest you no longer have)
	local bag, slot = ns.FindBagItem(info.id)
	if bag then info = ns.DescribeBagItem(bag, slot) or info end
	local fate = Rules.ItemFate(info, ns.db)
	if #fate == 0 then return end
	tooltip:AddLine("|cff66ccffBag Bouncer:|r " .. table.concat(fate, ", "), 1, 1, 1, true)
end

local function HookTooltips()
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
			if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
			local _, link = tooltip:GetItem()
			AddTooltipLine(tooltip, link)
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
			local _, link = tooltip:GetItem()
			AddTooltipLine(tooltip, link)
		end)
	end
end

-- /bb -------------------------------------------------------------------------

local function OnOff(arg, current)
	arg = (arg or ""):lower()
	if arg == "on" then return true end
	if arg == "off" then return false end
	return not current
end

local HELP = {
	"|cffffff00/bb|r - open the options",
	"|cffffff00/bb keep <item>|r / |cffffff00/bb unkeep <item>|r - never-destroy list",
	"|cffffff00/bb junk <item>|r / |cffffff00/bb unjunk <item>|r - always-destroy list",
	"|cffffff00/bb bank <item>|r / |cffffff00/bb unbank <item>|r - send-to-bank list",
	"|cffffff00/bb leave <item>|r / |cffffff00/bb unleave <item>|r - never-loot list (always left on the corpse)",
	"|cffffff00/bb sell <item>|r / |cffffff00/bb unsell <item>|r - always-sell list",
	"|cffffff00/bb mark <item>|r / |cffffff00/bb unmark <item>|r - sell at the next vendor (this character; or Alt-click it in your bags)",
	"|cffffff00/bb mark|r - mark or unmark the bag item you point at or have selected (put it in a macro for a controller)",
	"|cffffff00/bb autosell [on|off]|r - sell gray items and your always-sell list at vendors",
	"|cffffff00/bb why <item>|r - what Bag Bouncer would do with an item, and why",
	"|cffffff00/bb list|r - show your lists",
	"|cffffff00/bb log [number]|r - what Bag Bouncer did recently (default: last 20)",
	"|cffffff00/bb destroyed [number]|r - only what was destroyed or exchanged (and dry run's \"would destroy\")",
	"|cffffff00/bb dryrun [on|off]|r - only say what would happen",
	"|cffffff00/bb skin [on|off]|r - skinning mode",
	"|cffffff00/bb scan|r - check your bags for items to destroy now",
	"|cffffff00/bb open|r - open a clam or other container now, or say why it can't",
	"|cffffff00/bb toast|r - show test toasts",
	"|cffffff00/bb sparkle|r - show the corpse sparkle's colors",
	"(<item>: shift-click an item, or type its ID)",
}

local LIST_COMMANDS = {
	keep = { "whitelist", true }, unkeep = { "whitelist", false },
	junk = { "blacklist", true }, unjunk = { "blacklist", false },
	bank = { "bank", true }, unbank = { "bank", false },
	leave = { "neverLoot", true }, unleave = { "neverLoot", false },
	sell = { "vendor", true }, unsell = { "vendor", false },
	mark = { "sellNext", true }, unmark = { "sellNext", false },
}

local function PrintLists()
	for _, which in ipairs({ "whitelist", "blacklist", "bank", "neverLoot", "vendor", "sellNext" }) do
		local names = {}
		for id in pairs(ListTable(which)) do table.insert(names, ns.ItemText(ns.ItemInfo(id))) end
		ns.Print("%s (%d): %s", ns.LISTS[which], #names, #names > 0 and table.concat(names, ", ") or "empty")
	end
end

-- The saved log, in chat: the last `count` lines, or only destroys
local DESTROY_WORDS = { "Destroyed ", "would destroy", "Exchanged " }
local function PrintLog(count, destroysOnly)
	local log = ns.db.log or {}
	local lines = {}
	for i = #log, 1, -1 do
		local line = log[i]
		local keep = not destroysOnly
		if destroysOnly then
			for _, w in ipairs(DESTROY_WORDS) do
				if line:find(w, 1, true) then keep = true break end
			end
		end
		if keep then table.insert(lines, 1, line) end
		if #lines >= count then break end
	end
	if #lines == 0 then
		return print("|cff66ccffBag Bouncer:|r " .. (destroysOnly and "Nothing destroyed yet." or "The log is empty."))
	end
	print(("|cff66ccffBag Bouncer:|r %s (oldest first):"):format(destroysOnly and "destroyed" or "recent activity"))
	for _, line in ipairs(lines) do print("  " .. line) end
end

local function Explain(id)
	local info = ns.ItemInfo(id)
	local bag, slot = ns.FindBagItem(id)
	if bag then info = ns.DescribeBagItem(bag, slot) end
	info = info or { id = id }
	info.id = info.id or id
	ns.Print("%s: %s", ns.ItemText(info), table.concat(Rules.ItemFate(info, ns.db), ", "))
end

SLASH_BAGBOUNCER1 = "/bb"
SLASH_BAGBOUNCER2 = "/bagbouncer"
SlashCmdList.BAGBOUNCER = function(msg)
	local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	local db = ns.db
	if cmd == "" or cmd == "options" or cmd == "config" then
		ns.OpenOptions()
	elseif LIST_COMMANDS[cmd] then
		local which, add = LIST_COMMANDS[cmd][1], LIST_COMMANDS[cmd][2]
		-- /bb mark alone: the bag item under the cursor or selected (for a macro)
		if which == "sellNext" and rest == "" then return ns.MarkHovered() end
		local id = ns.ParseItemArg(rest)
		if not id then return ns.Print("Which item? Shift-click it after the command, or type its ID.") end
		if add then ns.AddToList(which, id)
		elseif not ns.RemoveFromList(which, id) then ns.Print("That item isn't on your %s.", ns.LISTS[which]) end
	elseif cmd == "why" then
		local id = ns.ParseItemArg(rest)
		if not id then return ns.Print("Which item? Shift-click it after the command, or type its ID.") end
		Explain(id)
	elseif cmd == "list" then
		PrintLists()
	elseif cmd == "log" or cmd == "destroyed" or cmd == "history" then
		PrintLog(tonumber(rest) or 20, cmd ~= "log")
	elseif cmd == "dryrun" then
		db.dryRun = OnOff(rest, db.dryRun)
		ns.Print("Dry run is %s.", db.dryRun and "|cff40c040on|r: nothing will be left behind or put on your cursor, you'll only see what would happen" or "off")
		if ns.RefreshOptions then ns.RefreshOptions() end
	elseif cmd == "skin" or cmd == "skinning" then
		local on = OnOff(rest, db.skinningMode)
		if on and not ns.KnowsSkinning() then
			return ns.Print("Skinning mode needs the Skinning profession.")
		end
		db.skinningMode = on
		ns.Print("Skinning mode is %s.", on and "|cff40c040on|r" or "off")
		if on and not ns.HasSkinningKnife() then
			ns.Print("It needs a skinning knife in your bags to work.")
		end
		if ns.RefreshOptions then ns.RefreshOptions() end
	elseif cmd == "autosell" then
		db.autoSell = OnOff(rest, db.autoSell)
		ns.Print("Auto sell is %s.", db.autoSell and "|cff40c040on|r: gray items and your always-sell list are sold when you talk to a vendor" or "off")
		if ns.RefreshOptions then ns.RefreshOptions() end
		if ns.RefreshBagMarks then ns.RefreshBagMarks() end
	elseif cmd == "scan" then
		ns.ScanBags(true)
	elseif cmd == "toast" or cmd == "test" then
		ns.TestToasts()
	elseif cmd == "open" then
		ns.OpenNow()
	elseif cmd == "sparkle" or cmd == "sparkles" then
		ns.TestSparkle()
	else
		for _, line in ipairs(HELP) do print(line) end
	end
end

-- Start -----------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
	if event == "ADDON_LOADED" and name == ADDON then
		self:UnregisterEvent("ADDON_LOADED")
		InitDB()
		HookTooltips()
		for _, fn in ipairs(ns.onLoad or {}) do fn() end
	end
end)

-- Other files register code to run once the settings are loaded
function ns.OnLoad(fn)
	ns.onLoad = ns.onLoad or {}
	table.insert(ns.onLoad, fn)
end
