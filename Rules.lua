-- Bag Bouncer: the rules, as pure functions with no game API, so they can be
-- unit tested outside the game (spec/). Loaded before Core.lua.
--
-- Every item gets a verdict from Rules.Classify:
--   "keep"    never destroyed and always looted
--   "trash"   may be left on a corpse, swapped for better trash, or destroyed
--             to make room (only when an option asks for it)
--   "destroy" always destroyed (the always-destroy list, old quest items)
-- The never-destroy list beats everything else.

local _, ns = ...
local Rules = {}
ns.Rules = Rules

Rules.POOR, Rules.COMMON, Rules.UNCOMMON, Rules.RARE, Rules.EPIC = 0, 1, 2, 3, 4

-- Choices for "protect this quality and better"
Rules.QUALITY_NAMES = {
	[1] = "Common (white)",
	[2] = "Uncommon (green)",
	[3] = "Rare (blue)",
	[4] = "Epic (purple)",
}
Rules.QUALITY_ORDER = { 1, 2, 3, 4 }

-- Item classes (the game's Enum.ItemClass)
local CLASS = {
	CONSUMABLE = 0, CONTAINER = 1, WEAPON = 2, GEM = 3, ARMOR = 4, REAGENT = 5,
	TRADESKILL = 7, ITEM_ENHANCEMENT = 8, RECIPE = 9, QUIVER = 11, QUEST = 12,
	KEY = 13, MISC = 15, GLYPH = 16, BATTLEPET = 17,
}
Rules.CLASS = CLASS
-- Miscellaneous subclasses worth protecting. Subclass 0 ("Junk") is most gray
-- trash, so Miscellaneous as a whole must never be protected.
local MISC_COMPANION, MISC_MOUNT = 2, 5

-- Item types a player can protect (and send to the bank), in the order shown.
-- match: { classID } or { classID, subclassID }
Rules.TYPES = {
	{ key = "crafting", label = "Crafting materials", match = { { CLASS.TRADESKILL }, { CLASS.REAGENT } } },
	{ key = "quest", label = "Quest items", match = { { CLASS.QUEST } } },
	{ key = "recipe", label = "Recipes and patterns", match = { { CLASS.RECIPE } } },
	{ key = "gems", label = "Gems and enchanting items", match = { { CLASS.GEM }, { CLASS.ITEM_ENHANCEMENT } } },
	{ key = "pets", label = "Pets and mounts", match = { { CLASS.MISC, MISC_COMPANION }, { CLASS.MISC, MISC_MOUNT }, { CLASS.BATTLEPET } } },
	{ key = "bags", label = "Bags", match = { { CLASS.CONTAINER }, { CLASS.QUIVER } } },
	{ key = "keys", label = "Keys", match = { { CLASS.KEY } } },
	{ key = "glyphs", label = "Glyphs", match = { { CLASS.GLYPH } } },
	{ key = "consumables", label = "Food, potions and other consumables", match = { { CLASS.CONSUMABLE } } },
	{ key = "gear", label = "Weapons and armor", match = { { CLASS.WEAPON }, { CLASS.ARMOR } } },
}

-- Where toasts appear. grow: which way newer toasts push older ones.
Rules.TOAST_POSITIONS = {
	above = { label = "Above your character", point = "BOTTOM", relPoint = "CENTER", x = 0, y = 110, grow = "up" },
	below = { label = "Below your character", point = "TOP", relPoint = "CENTER", x = 0, y = -130, grow = "down" },
	lowerright = { label = "Lower right of the screen", point = "BOTTOMRIGHT", relPoint = "BOTTOMRIGHT", x = -240, y = 230, grow = "up" },
	top = { label = "Top center of the screen", point = "TOP", relPoint = "TOP", x = 0, y = -120, grow = "down" },
}
Rules.TOAST_POSITION_ORDER = { "above", "below", "lowerright", "top" }

-- "item:6948", an item link, "6948" or 6948 -> 6948; anything else -> nil
function Rules.ItemID(v)
	if v == nil then return nil end
	local s = tostring(v)
	return tonumber(s:match("item:(%d+)") or s:match("^%s*(%d+)%s*$"))
end

-- The key of the type (Rules.TYPES) an item class belongs to, or nil
function Rules.TypeOf(classID, subclassID)
	if classID == nil then return nil end
	for _, t in ipairs(Rules.TYPES) do
		for _, m in ipairs(t.match) do
			if m[1] == classID and (m[2] == nil or m[2] == subclassID) then return t.key end
		end
	end
	return nil
end

-- How items bind (the game's Enum.ItemBind): ones that are bound as soon as
-- the player has them. (Bind on equip / use isn't bound until then; an item in
-- the bags that has been bound says so with isBound.)
local BOUND_ON_ACQUIRE = { [1] = true, [4] = true, [7] = true, [8] = true }

-- Whether an item is (or becomes, once looted) soulbound or account-bound.
-- item: { isBound (from the bags), bindType }
function Rules.IsBound(item)
	return item ~= nil and (item.isBound == true or BOUND_ON_ACQUIRE[item.bindType] == true)
end

-- item: { id, quality, classID, subclassID, isOldQuest, isBound, bindType }
-- s (the saved settings): whitelist, blacklist ([id] = true), protectQuality,
--   protectTypes ([key] = true), protectBound, destroyOldQuestItems
-- Returns the verdict ("keep", "trash" or "destroy") and why, for messages.
-- The never-destroy and send-to-bank lists beat everything (an item can't be
-- on one of them and the always-destroy list: see ListConflicts, which keeps
-- them apart; if old data has both, keeping wins).
-- The always-destroy list and the old-quest option beat the protections below them
-- (quest items are usually soulbound), but those destroys always ask first.
function Rules.Classify(item, s)
	if not (item and item.id) then return "keep", "unknown item" end
	if s.whitelist and s.whitelist[item.id] then return "keep", "on your never-destroy list" end
	if s.bank and s.bank.items and s.bank.items[item.id] then return "keep", "on your send-to-bank list" end
	if s.blacklist and s.blacklist[item.id] then return "destroy", "on your always-destroy list" end
	if item.isOldQuest and s.destroyOldQuestItems then return "destroy", "for a quest you no longer have" end
	if s.protectBound and Rules.IsBound(item) then return "keep", "it's soulbound or account-bound" end
	if item.quality == nil then return "keep", "item details not loaded yet" end
	if item.quality >= (s.protectQuality or Rules.COMMON) then return "keep", "its quality is protected" end
	local t = Rules.TypeOf(item.classID, item.subclassID)
	if t and s.protectTypes and s.protectTypes[t] then return "keep", "its type is protected" end
	return "trash", "trash"
end

-- Whether destroying this item must be confirmed by the player, whatever the
-- confirmation setting: items of a protected quality, bound items while bound
-- items are protected (both only reachable through the always-destroy list),
-- and quest items.
function Rules.MustConfirm(item, s)
	if s.confirm ~= "never" then return true end
	if item.quality and item.quality >= (s.protectQuality or Rules.COMMON) then return true end
	if s.protectBound and Rules.IsBound(item) then return true end
	if item.isOldQuest or item.classID == CLASS.QUEST then return true end
	return false
end

-- The safety cap on destroys that happen without asking: drops times older
-- than `window` seconds from `times` (in place) and returns whether `limit`
-- or more remain, i.e. whether the next destroy must ask.
function Rules.OverLimit(times, now, limit, window)
	local i = 1
	while times[i] do
		if now - times[i] >= window then table.remove(times, i) else i = i + 1 end
	end
	return limit ~= nil and #times >= limit
end

-- What clashes with adding an item to a list ("whitelist", "blacklist",
-- "bank", "neverLoot", "vendor" or "sellNext").
-- item: { id, quality, classID, subclassID, isBound, bindType, sellPrice }
-- s: the settings; lists: { whitelist, blacklist, bank, vendor = set }
-- Returns three lists:
--   moves: lists it must come off ("whitelist" / "blacklist" / "bank" / "vendor")
--   overrides: protections the always-destroy list will beat
--     ({ kind = "quality" | "type" | "bound", detail = quality or type key })
--   notes: settings the player may want to change ("enabled", "dryRun",
--     "bankOff", "lootOff", "dryRunLoot", "skinning", "noSellPrice",
--     "sellAddonOff", "sellOff", "dryRunSell")
-- Moves and overrides need the player's OK; notes are only said.
function Rules.ListConflicts(which, item, s, lists)
	local moves, overrides, notes = {}, {}, {}
	local id = item.id
	if which == "blacklist" then
		if lists.whitelist[id] then table.insert(moves, "whitelist") end
		if lists.bank[id] then table.insert(moves, "bank") end
		if lists.vendor and lists.vendor[id] then table.insert(moves, "vendor") end
		if item.quality and item.quality >= (s.protectQuality or Rules.COMMON) then
			table.insert(overrides, { kind = "quality", detail = item.quality })
		end
		local t = Rules.TypeOf(item.classID, item.subclassID)
		if t and s.protectTypes and s.protectTypes[t] then table.insert(overrides, { kind = "type", detail = t }) end
		if s.protectBound and Rules.IsBound(item) then table.insert(overrides, { kind = "bound" }) end
		if not s.enabled then table.insert(notes, "enabled")
		elseif s.dryRun then table.insert(notes, "dryRun") end
	elseif which == "whitelist" then
		if lists.blacklist[id] then table.insert(moves, "blacklist") end
	elseif which == "bank" then
		if lists.blacklist[id] then table.insert(moves, "blacklist") end
		if lists.vendor and lists.vendor[id] then table.insert(moves, "vendor") end
		if not (s.bank and s.bank.enabled) then table.insert(notes, "bankOff") end
	elseif which == "vendor" then
		-- Sold, so not destroyed and not banked; never-destroy fits (selling isn't destroying)
		if lists.blacklist[id] then table.insert(moves, "blacklist") end
		if lists.bank[id] then table.insert(moves, "bank") end
		if item.sellPrice == 0 then table.insert(notes, "noSellPrice") end
		if not s.enabled then table.insert(notes, "sellAddonOff")
		elseif not s.autoSell then table.insert(notes, "sellOff")
		elseif s.dryRun then table.insert(notes, "dryRunSell") end
	elseif which == "sellNext" then
		-- A one-off for this character: no list clashes, only what stops the sale
		if item.sellPrice == 0 then table.insert(notes, "noSellPrice") end
		if not s.enabled then table.insert(notes, "sellAddonOff")
		elseif not s.autoSell then table.insert(notes, "sellOff")
		elseif s.dryRun then table.insert(notes, "dryRunSell") end
	elseif which == "neverLoot" then
		-- No list clashes: never looting fits with any of them
		if not s.enabled then table.insert(notes, "lootOff")
		elseif s.dryRun then table.insert(notes, "dryRunLoot") end
		if s.skinningMode then table.insert(notes, "skinning") end
	end
	return moves, overrides, notes
end

-- The label of a type key (Rules.TYPES)
function Rules.TypeLabel(key)
	for _, t in ipairs(Rules.TYPES) do
		if t.key == key then return t.label end
	end
	return key
end

-- Vendor value of a stack, or nil when the price isn't known
function Rules.Value(item)
	if not (item and item.sellPrice) then return nil end
	return item.sellPrice * (item.count or 1)
end

-- The candidate with the lowest known value ({ value = ... } each), or nil
function Rules.Cheapest(candidates)
	local best
	for _, c in ipairs(candidates) do
		if c.value and (not best or c.value < best.value) then best = c end
	end
	return best
end

-- Whether trash worth lootValue is worth destroying `cheapest` for
function Rules.ShouldExchange(lootValue, cheapest)
	return lootValue ~= nil and cheapest ~= nil and cheapest.value ~= nil and cheapest.value < lootValue
end

-- What to do with one item on a corpse.
-- ctx: neverLoot (on the never-loot list), onSellList (on the always-sell
-- list: picked up even when trash isn't), neverPickUpTrash, exchange (option
-- on), skinning (mode on AND bags nearly full), room (the item fits in the bags)
-- Returns "loot", "leave", "exchange" (destroy cheaper bag trash, then loot),
-- "makeRoom" (an item to keep that doesn't fit: destroy the cheapest bag
-- trash, then loot) or "lootAndDestroy" (loot it, then destroy it, to clear
-- the corpse).
function Rules.LootAction(verdict, ctx)
	if ctx.neverLoot then return "leave" end -- (even in skinning mode: the player said never)
	if verdict == "keep" then
		if not ctx.room and (ctx.exchange or ctx.skinning) then return "makeRoom" end
		return "loot"
	end
	if ctx.skinning then
		if verdict == "trash" and not ctx.room and ctx.exchange then return "exchange" end
		return "lootAndDestroy"
	end
	if verdict == "destroy" then return "leave" end
	if ctx.neverPickUpTrash and not ctx.onSellList then return "leave" end
	if ctx.room then return "loot" end
	if ctx.exchange then return "exchange" end
	return "loot" -- the game says the bags are full, as it would without the addon
end

-- Whether an item is on the never-loot list (always left on the corpse)
function Rules.NeverLoot(id, s)
	return id ~= nil and s ~= nil and s.neverLoot ~= nil and s.neverLoot[id] == true
end

-- Whether an item is on the always-sell list
function Rules.OnSellList(id, s)
	return id ~= nil and s ~= nil and s.vendor ~= nil and s.vendor[id] == true
end

-- Whether an item moves to the bank when it opens (whether moving is on aside)
function Rules.ShouldBank(item, s)
	local bank = s and s.bank
	if not (item and item.id and bank) then return false end
	if bank.items and bank.items[item.id] then return true end
	if bank.neverDestroyList and s.whitelist and s.whitelist[item.id] then return true end
	local t = Rules.TypeOf(item.classID, item.subclassID)
	return t ~= nil and bank.types ~= nil and bank.types[t] == true
end

-- Why auto sell would sell an item at a vendor, or nil (whether auto sell is
-- on aside). Only items with a vendor price. Items marked to sell
-- (item.markedToSell: this character's sell-next-visit list) and the
-- always-sell list; else gray items, unless they're on the never-destroy or
-- send-to-bank list or of a protected type (gray quest items and the like).
function Rules.SellReason(item, s)
	if not (item and item.id and s) then return nil end
	if not item.sellPrice or item.sellPrice <= 0 then return nil end
	if item.markedToSell then return "marked to sell" end
	if Rules.OnSellList(item.id, s) then return "on your always-sell list" end
	if item.quality ~= Rules.POOR then return nil end
	if s.whitelist and s.whitelist[item.id] then return nil end
	if s.bank and s.bank.items and s.bank.items[item.id] then return nil end
	local t = Rules.TypeOf(item.classID, item.subclassID)
	if t and s.protectTypes and s.protectTypes[t] then return nil end
	return "gray item"
end

-- How bag slots show items auto sell will sell
Rules.SELL_MARKS = {
	coin = { label = "Gold coin" },
	gray = { label = "Grayed out" },
	both = { label = "Gold coin and grayed out" },
	off = { label = "Don't mark" },
}
Rules.SELL_MARK_ORDER = { "coin", "gray", "both", "off" }

-- The controller button borrowed while the bags are open: held, it marks the
-- selected item to sell (game key names)
Rules.MARK_BUTTONS = {
	off = { label = "Off" },
	PADRSTICK = { label = "R3 (press the right stick)" },
	PADLSTICK = { label = "L3 (press the left stick)" },
	PADRSHOULDER = { label = "R1 / RB" },
	PADLSHOULDER = { label = "L1 / LB" },
}
-- (Not offered, tried 2026-12-18: Square and Triangle, which the Gamepad UI
-- keeps while the bags are open, and L2 / R2, which don't work reliably. R3 works.)
Rules.MARK_BUTTON_ORDER = { "off", "PADRSTICK", "PADLSTICK", "PADRSHOULDER", "PADLSHOULDER" }

-- Which markers a bag slot's item gets: { coin, gray, oldQuest }.
-- item: as for SellReason, plus isOldQuest. Nothing while Bag Bouncer is off.
-- Items marked to sell show even with auto sell off (the player just marked them).
function Rules.BagMarks(item, s)
	local m = { coin = false, gray = false, oldQuest = false }
	if not (item and item.id and s and s.enabled) then return m end
	local marks = s.bagMarks or {}
	local style = marks.sell or "coin"
	if style ~= "off" and (item.markedToSell or (s.autoSell and Rules.SellReason(item, s))) then
		m.coin = style == "coin" or style == "both"
		m.gray = style == "gray" or style == "both"
	end
	m.oldQuest = marks.oldQuest ~= false and item.isOldQuest == true
	return m
end

-- "1g 2s 3c" for an amount of copper
function Rules.MoneyText(copper)
	copper = math.floor(copper or 0)
	local g, sv, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local parts = {}
	if g > 0 then table.insert(parts, g .. "g") end
	if sv > 0 then table.insert(parts, sv .. "s") end
	if c > 0 or #parts == 0 then table.insert(parts, c .. "c") end
	return table.concat(parts, " ")
end

-- What Bag Bouncer does with an item, for its tooltip and /bb why: a list of
-- short phrases (with color codes), in the order loot, destroy, sell, bank.
local GREEN, YELLOW, RED, GRAY, GOLD = "|cff40c040", "|cffc0c040", "|cffff4040", "|cffa0a0a0", "|cffffd100"
local function Colored(color, text, why)
	return color .. text .. "|r" .. (why and (" (" .. why .. ")") or "")
end
function Rules.ItemFate(item, s)
	if not (item and item.id and s) then return {} end
	if not s.enabled then return { Colored(GRAY, "off: the game loots as usual") } end
	local out = {}
	local verdict, why = Rules.Classify(item, s)
	local onSellList = Rules.OnSellList(item.id, s)
	-- On a corpse
	if Rules.NeverLoot(item.id, s) then
		table.insert(out, Colored(GRAY, "left on corpses", "on your never-loot list"))
	elseif verdict == "destroy" then
		table.insert(out, Colored(GRAY, "left on corpses"))
	elseif verdict == "trash" and s.neverPickUpTrash and not onSellList then
		table.insert(out, Colored(GRAY, "left on corpses", "you never pick up trash"))
	else
		table.insert(out, Colored(GREEN, "looted"))
	end
	-- A quest item for quests the player is done with
	if item.isOldQuest and verdict ~= "destroy" then
		table.insert(out, Colored(YELLOW, "for a quest you no longer have"))
	end
	-- Destroying
	if verdict == "keep" then
		table.insert(out, Colored(GREEN, "never destroyed", why))
	elseif verdict == "destroy" then
		table.insert(out, Colored(RED, "handed to you to destroy", why))
	else
		table.insert(out, Colored(YELLOW, "trash", "may be handed to you to destroy to make room"))
	end
	-- Selling
	local sell = Rules.SellReason(item, s)
	if sell and s.autoSell then
		table.insert(out, Colored(GOLD, "sold at vendors", sell))
	elseif item.markedToSell then
		table.insert(out, Colored(GRAY, "marked to sell", (item.sellPrice == 0) and "vendors won't buy it" or "auto sell is off"))
	elseif onSellList then
		table.insert(out, Colored(GRAY, "on your always-sell list", (item.sellPrice == 0) and "vendors won't buy it" or "auto sell is off"))
	end
	-- Bank
	if Rules.ShouldBank(item, s) then
		if s.bank.enabled then table.insert(out, Colored(GREEN, "moved to the bank"))
		elseif s.bank.items and s.bank.items[item.id] then
			table.insert(out, Colored(GRAY, "on your send-to-bank list", "moving to the bank is off"))
		end
	end
	if s.dryRun then table.insert(out, Colored(GRAY, "dry run: only said, not done")) end
	return out
end

-- Whether a loot window may destroy bag items to make room (exchanges, room
-- for kept items, skinning mode). Not after the player said no in this
-- window, and, while skinning mode is on, only on corpses that can be skinned:
-- skinning mode means "make room only where it matters".
function Rules.MayMakeRoom(skinningMode, skinnable, declinedHere)
	if declinedHere then return false end
	if skinningMode and skinnable ~= true then return false end
	return true
end

-- Whether the player's rules would pick up an item with this verdict (left
-- aside: room in the bags). id: the item, for the never-loot list.
function Rules.WouldLoot(verdict, s, id)
	if Rules.NeverLoot(id, s) then return false end
	if verdict == "keep" then return true end
	if verdict == "destroy" then return false end
	return not (s and s.neverPickUpTrash) or Rules.OnSellList(id, s)
end

-- The mark for a corpse that has been opened, from what's still on it.
-- items: { quality (nil for money and the like), wouldLoot } each.
-- Returns "quality" and the best item, when something Uncommon or better is
-- left (the best quality shows); else "loot" when something the rules would
-- loot is left; else "left" (only what the rules leave); "empty" when nothing is.
function Rules.CorpseMark(items)
	if not items or #items == 0 then return "empty" end
	local best, wouldLoot = nil, false
	for _, it in ipairs(items) do
		if it.quality and it.quality >= Rules.UNCOMMON and (not best or it.quality > best.quality) then best = it end
		if it.wouldLoot then wouldLoot = true end
	end
	if best then return "quality", best end
	if wouldLoot then return "loot" end
	return "left"
end

-- Where the corpse sparkle shows
Rules.SPARKLE_POSITIONS = {
	above = { label = "Above your character", x = 0, y = 90 },
	below = { label = "Below your character", x = 0, y = -110 },
}
Rules.SPARKLE_POSITION_ORDER = { "above", "below" }

-- Skinning mode kicks in when the bags have one free slot or none, and only
-- for items from a corpse that can be skinned
function Rules.SkinningActive(enabled, freeSlots, skinnable)
	return enabled and skinnable == true and freeSlots ~= nil and freeSlots <= 1 or false
end

-- What to say when the free bag slots change from `before` (nil: unknown,
-- e.g. just logged in) to `now`: "full" on becoming full, "low" on dropping
-- to `threshold` or fewer, otherwise nil. Only on crossing, so it doesn't nag.
function Rules.BagWarning(before, now, threshold)
	if now == nil then return nil end
	if now == 0 then
		if before ~= 0 then return "full" end
		return nil
	end
	if now <= threshold and (before == nil or before > threshold) then return "low" end
	return nil
end

-- Items that count as a skinning knife
Rules.SKINNING_TOOLS = {
	[7005] = true, -- Skinning Knife
	[12709] = true, -- Finkle's Skinner
	[19901] = true, -- Zulian Slicer
	[40772] = true, -- Gnomish Army Knife
}

-- Whether any of the items ({ id, name } each) is a skinning knife: a known
-- one, or one named like it (this client may have its own)
function Rules.HasSkinningTool(items, knifeName)
	knifeName = (knifeName or "Skinning Knife"):lower()
	for _, item in ipairs(items or {}) do
		if Rules.SKINNING_TOOLS[item.id] then return true end
		if type(item.name) == "string" and item.name:lower():find(knifeName, 1, true) then return true end
	end
	return false
end

-- The creature (NPC) ID in a unit's GUID
-- ("Creature-0-1465-0-2105-448-000043F59F" -> 448), or nil
function Rules.NpcID(guid)
	if type(guid) ~= "string" then return nil end
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(id)
end

-- Whether tooltip lines include one of the "can be skinned / gathered" lines
function Rules.HasSkinnableLine(lines, markers)
	for _, line in ipairs(lines or {}) do
		for _, m in ipairs(markers) do
			if line == m then return true end
		end
	end
	return false
end

-- Whether Bag Bouncer should open a container in the bags (a clam, a bag of
-- coins). c: { id, hasLoot (the game says it holds loot), lines (its tooltip's
-- left texts, or nil), skipped (failed to open earlier this session) }.
-- markers: { openable = "<Right Click to Open>", locked = "Locked" }.
-- Never: locked boxes, items on the always-destroy, send-to-bank or
-- always-sell lists.
function Rules.ShouldOpen(c, s, markers)
	if not (c and c.id and s) or c.skipped then return false end
	if s.blacklist[c.id] or (s.bank and s.bank.items[c.id]) or Rules.OnSellList(c.id, s) then return false end
	local openable = c.hasLoot == true
	for _, line in ipairs(c.lines or {}) do
		if markers.locked and line == markers.locked then return false end
		if markers.openable and line == markers.openable then openable = true end
	end
	return openable
end

-- Whether a quest item is for quests the player is done with.
-- q: { startsQuest (true / false from the tooltip; nil when it couldn't be
--   read), startQuestID (from the game or Questie), related (quest IDs that use
--   the item, from Questie's database; nil without Questie) }
-- inLog(questID), isCompleted(questID): the player's quest state
-- Old only when the item starts no quest, Questie knows the quests that use
-- it, none is in the log and every one is completed. Anything unsure: kept.
function Rules.IsOldQuestItem(q, inLog, isCompleted)
	if not (q and inLog and isCompleted) then return false end
	if q.startQuestID or q.startsQuest ~= false then return false end
	if type(q.related) ~= "table" or #q.related == 0 then return false end
	for _, questID in ipairs(q.related) do
		if inLog(questID) or not isCompleted(questID) then return false end
	end
	return true
end

-- A chat format string ("You receive loot: %s.") as a Lua pattern that
-- captures its %s / %d parts
function Rules.FormatToPattern(fmt)
	local p = fmt:gsub("%%%d%$", "%%") -- positional "%1$s" -> "%s"
	p = p:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
	p = p:gsub("%%s", "(.-)")
	p = p:gsub("%%d", "(%%d+)")
	return "^" .. p .. "$"
end

-- The item link and count in a loot chat message, or nil.
-- patterns: Lua patterns from FormatToPattern; ones with a count first.
function Rules.ParseLootMessage(msg, patterns)
	if not msg then return nil end
	for _, p in ipairs(patterns) do
		local link, count = msg:match(p)
		if link then return link, tonumber(count) or 1 end
	end
	return nil
end

-- Fills in settings missing from db with copies of the defaults. Tables named
-- in `asWhole` (item lists) are only copied when missing, never merged, so an
-- entry the player removed doesn't come back.
function Rules.FillDefaults(db, defaults, asWhole)
	asWhole = asWhole or {}
	local function copy(v)
		if type(v) ~= "table" then return v end
		local t = {}
		for k, x in pairs(v) do t[k] = copy(x) end
		return t
	end
	for k, v in pairs(defaults) do
		if db[k] == nil then
			db[k] = copy(v)
		elseif type(v) == "table" and type(db[k]) == "table" and not asWhole[k] then
			Rules.FillDefaults(db[k], v, asWhole)
		end
	end
	return db
end

-- The next value in a list, wrapping around (for click-to-cycle buttons)
function Rules.NextIn(list, current)
	for i, v in ipairs(list) do
		if v == current then return list[i % #list + 1] end
	end
	return list[1]
end

return Rules
