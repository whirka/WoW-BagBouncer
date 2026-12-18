local helper = require("spec.helper")
local Rules = helper.load("Rules.lua").Rules
local C = Rules.CLASS

-- A gray junk item (Miscellaneous > Junk), like most trash
local function junk(id, extra)
	local item = { id = id or 1001, quality = 0, classID = C.MISC, subclassID = 0, sellPrice = 10, count = 1 }
	for k, v in pairs(extra or {}) do item[k] = v end
	return item
end

describe("Rules.ItemID", function()
	it("reads item strings, links and numbers", function()
		assert.equals(6948, Rules.ItemID("item:6948"))
		assert.equals(6948, Rules.ItemID("|cffffffff|Hitem:6948::::::::60:::::|h[Hearthstone]|h|r"))
		assert.equals(6948, Rules.ItemID(" 6948 "))
		assert.equals(6948, Rules.ItemID(6948))
	end)

	it("returns nil for anything else", function()
		assert.is_nil(Rules.ItemID("Hearthstone"))
		assert.is_nil(Rules.ItemID("6948 Hearthstone"))
		assert.is_nil(Rules.ItemID(nil))
	end)
end)

describe("Rules.TypeOf", function()
	it("knows crafting materials and quest items", function()
		assert.equals("crafting", Rules.TypeOf(C.TRADESKILL, 5))
		assert.equals("quest", Rules.TypeOf(C.QUEST, 0))
	end)

	it("treats pets and mounts as protected but junk as nothing", function()
		assert.equals("pets", Rules.TypeOf(C.MISC, 2))
		assert.equals("pets", Rules.TypeOf(C.MISC, 5))
		assert.is_nil(Rules.TypeOf(C.MISC, 0))
	end)

	it("returns nil for an unknown class", function()
		assert.is_nil(Rules.TypeOf(nil))
		assert.is_nil(Rules.TypeOf(99))
	end)
end)

describe("Rules.Classify", function()
	local s = helper.settings()

	it("calls gray junk trash", function()
		assert.equals("trash", Rules.Classify(junk(), s))
	end)

	it("keeps common and better by default", function()
		assert.equals("keep", Rules.Classify(junk(1, { quality = 1 }), s))
		assert.equals("keep", Rules.Classify(junk(1, { quality = 4 }), s))
	end)

	it("keeps gray items of a protected type", function()
		assert.equals("keep", Rules.Classify(junk(1, { classID = C.TRADESKILL }), s))
		assert.equals("keep", Rules.Classify(junk(1, { classID = C.QUEST }), s))
	end)

	it("keeps items it knows nothing about", function()
		assert.equals("keep", Rules.Classify(nil, s))
		assert.equals("keep", Rules.Classify({ id = 5 }, s))
		local unloaded = junk()
		unloaded.quality = nil
		assert.equals("keep", Rules.Classify(unloaded, s))
	end)

	it("keeps the Hearthstone out of the box", function()
		assert.equals("keep", Rules.Classify(junk(6948), s))
	end)

	it("always destroys the always-destroy list, even good items", function()
		local s2 = helper.settings({ blacklist = { [42] = true } })
		assert.equals("destroy", Rules.Classify(junk(42), s2))
		assert.equals("destroy", Rules.Classify(junk(42, { quality = 4 }), s2))
	end)

	it("keeps items on the send-to-bank list", function()
		local s2 = helper.settings()
		s2.bank.items = { [42] = true }
		assert.equals("keep", Rules.Classify(junk(42), s2))
		assert.equals("on your send-to-bank list", select(2, Rules.Classify(junk(42), s2)))
	end)

	it("keeps an item on both send-to-bank and always-destroy (old data)", function()
		local s2 = helper.settings({ blacklist = { [42] = true } })
		s2.bank.items = { [42] = true }
		assert.equals("keep", Rules.Classify(junk(42), s2))
	end)

	it("lets the never-destroy list win over everything", function()
		local s2 = helper.settings({ whitelist = { [42] = true }, blacklist = { [42] = true }, destroyOldQuestItems = true })
		assert.equals("keep", Rules.Classify(junk(42, { isOldQuest = true }), s2))
	end)

	it("destroys old quest items only when asked", function()
		local item = junk(7, { quality = 1, classID = C.QUEST, isOldQuest = true })
		assert.equals("keep", Rules.Classify(item, s))
		assert.equals("destroy", Rules.Classify(item, helper.settings({ destroyOldQuestItems = true })))
	end)

	it("follows a raised quality threshold", function()
		local s2 = helper.settings({ protectQuality = 2 })
		assert.equals("trash", Rules.Classify(junk(1, { quality = 1 }), s2))
		assert.equals("keep", Rules.Classify(junk(1, { quality = 2 }), s2))
	end)

	it("keeps soulbound and account-bound items by default", function()
		assert.equals("keep", Rules.Classify(junk(1, { isBound = true }), s))
		assert.equals("keep", Rules.Classify(junk(1, { bindType = 1 }), s)) -- bind on pickup
		assert.equals("keep", Rules.Classify(junk(1, { bindType = 8 }), s)) -- account-bound
		assert.equals("trash", Rules.Classify(junk(1, { bindType = 2 }), s)) -- bind on equip, not yet bound
		assert.equals("trash", Rules.Classify(junk(1, { isBound = true }), helper.settings({ protectBound = false })))
	end)

	it("still lets the lists and old quest items through bound protection", function()
		local s2 = helper.settings({ blacklist = { [42] = true }, destroyOldQuestItems = true })
		assert.equals("destroy", Rules.Classify(junk(42, { isBound = true }), s2))
		assert.equals("destroy", Rules.Classify(junk(7, { bindType = 4, isOldQuest = true }), s2))
	end)

	it("stops protecting a type the player unticks", function()
		local s2 = helper.settings()
		s2.protectTypes.crafting = false
		assert.equals("trash", Rules.Classify(junk(1, { classID = C.TRADESKILL }), s2))
	end)
end)

describe("Rules.MustConfirm", function()
	it("asks for everything when set to always", function()
		assert.is_true(Rules.MustConfirm(junk(), helper.settings()))
	end)

	it("skips asking for trash when set to never", function()
		assert.is_false(Rules.MustConfirm(junk(), helper.settings({ confirm = "never" })))
	end)

	it("still asks for protected qualities and quest items", function()
		local s = helper.settings({ confirm = "never" })
		assert.is_true(Rules.MustConfirm(junk(1, { quality = 3 }), s))
		assert.is_true(Rules.MustConfirm(junk(1, { isOldQuest = true }), s))
		assert.is_true(Rules.MustConfirm(junk(1, { classID = C.QUEST }), s))
		assert.is_true(Rules.MustConfirm(junk(1, { isBound = true }), s))
	end)
end)

describe("Rules.Value, Cheapest and ShouldExchange", function()
	it("values a stack", function()
		assert.equals(50, Rules.Value({ sellPrice = 10, count = 5 }))
		assert.is_nil(Rules.Value({ count = 5 }))
	end)

	it("finds the cheapest known value", function()
		local c = Rules.Cheapest({ { value = 30 }, { value = nil }, { value = 5 }, { value = 12 } })
		assert.equals(5, c.value)
		assert.is_nil(Rules.Cheapest({}))
	end)

	it("exchanges only for something worth more", function()
		assert.is_true(Rules.ShouldExchange(20, { value = 5 }))
		assert.is_false(Rules.ShouldExchange(5, { value = 5 }))
		assert.is_false(Rules.ShouldExchange(nil, { value = 5 }))
		assert.is_false(Rules.ShouldExchange(20, nil))
	end)
end)

describe("Rules.LootAction", function()
	local function ctx(t)
		local c = { neverPickUpTrash = false, exchange = false, skinning = false, room = true }
		for k, v in pairs(t or {}) do c[k] = v end
		return c
	end

	it("always loots kept items", function()
		assert.equals("loot", Rules.LootAction("keep", ctx({ neverPickUpTrash = true, skinning = true })))
	end)

	it("makes room for a kept item when the bags are full", function()
		assert.equals("makeRoom", Rules.LootAction("keep", ctx({ room = false, exchange = true })))
		assert.equals("makeRoom", Rules.LootAction("keep", ctx({ room = false, skinning = true })))
		assert.equals("loot", Rules.LootAction("keep", ctx({ room = false }))) -- (both off: as the game would)
	end)

	it("loots trash by default", function()
		assert.equals("loot", Rules.LootAction("trash", ctx()))
	end)

	it("leaves trash when asked to", function()
		assert.equals("leave", Rules.LootAction("trash", ctx({ neverPickUpTrash = true })))
	end)

	it("leaves always-destroy items on the corpse", function()
		assert.equals("leave", Rules.LootAction("destroy", ctx()))
	end)

	it("exchanges trash only when the bags are full", function()
		assert.equals("loot", Rules.LootAction("trash", ctx({ exchange = true })))
		assert.equals("exchange", Rules.LootAction("trash", ctx({ exchange = true, room = false })))
		assert.equals("loot", Rules.LootAction("trash", ctx({ room = false })))
	end)

	it("clears the corpse in skinning mode", function()
		assert.equals("lootAndDestroy", Rules.LootAction("trash", ctx({ skinning = true })))
		assert.equals("lootAndDestroy", Rules.LootAction("destroy", ctx({ skinning = true, neverPickUpTrash = true })))
		assert.equals("lootAndDestroy", Rules.LootAction("trash", ctx({ skinning = true, room = false })))
	end)

	it("picks up always-sell items even when trash is left", function()
		assert.equals("loot", Rules.LootAction("trash", ctx({ neverPickUpTrash = true, onSellList = true })))
	end)

	it("always leaves never-loot items, even kept ones and in skinning mode", function()
		assert.equals("leave", Rules.LootAction("keep", ctx({ neverLoot = true })))
		assert.equals("leave", Rules.LootAction("trash", ctx({ neverLoot = true, skinning = true, room = false, exchange = true })))
	end)

	it("prefers an exchange in skinning mode when the bags are full", function()
		assert.equals("exchange", Rules.LootAction("trash", ctx({ skinning = true, room = false, exchange = true })))
	end)
end)

describe("Rules.SkinningActive", function()
	it("starts at one free slot, for a skinnable corpse", function()
		assert.is_true(Rules.SkinningActive(true, 1, true))
		assert.is_true(Rules.SkinningActive(true, 0, true))
		assert.is_false(Rules.SkinningActive(true, 2, true))
		assert.is_false(Rules.SkinningActive(false, 0, true))
		assert.is_false(Rules.SkinningActive(true, nil, true))
	end)

	it("stays off for corpses that can't be skinned, or when it can't tell", function()
		assert.is_false(Rules.SkinningActive(true, 0, false))
		assert.is_false(Rules.SkinningActive(true, 0, nil))
	end)
end)

describe("Rules.MayMakeRoom", function()
	it("makes room when skinning mode is off", function()
		assert.is_true(Rules.MayMakeRoom(false, false, nil))
		assert.is_true(Rules.MayMakeRoom(nil, nil, nil))
	end)

	it("with skinning mode on, only for corpses that can be skinned", function()
		assert.is_true(Rules.MayMakeRoom(true, true, nil))
		assert.is_false(Rules.MayMakeRoom(true, false, nil))
		assert.is_false(Rules.MayMakeRoom(true, nil, nil))
	end)

	it("not after the player said no in this loot window", function()
		assert.is_false(Rules.MayMakeRoom(false, false, true))
		assert.is_false(Rules.MayMakeRoom(true, true, true))
	end)
end)

describe("Rules.WouldLoot", function()
	it("loots what's kept, never what's always destroyed", function()
		assert.is_true(Rules.WouldLoot("keep", {}))
		assert.is_false(Rules.WouldLoot("destroy", {}))
	end)

	it("loots trash unless trash is never picked up", function()
		assert.is_true(Rules.WouldLoot("trash", {}))
		assert.is_false(Rules.WouldLoot("trash", { neverPickUpTrash = true }))
	end)

	it("never loots what's on the never-loot list, even kept items", function()
		local s = { neverLoot = { [42] = true } }
		assert.is_false(Rules.WouldLoot("keep", s, 42))
		assert.is_true(Rules.WouldLoot("keep", s, 43))
	end)
end)

describe("Rules.SellReason", function()
	local s = helper.settings()

	it("sells gray items with a vendor price", function()
		assert.equals("gray item", Rules.SellReason(junk(5), s))
		assert.is_nil(Rules.SellReason(junk(5, { sellPrice = 0 }), s))
		assert.is_nil(Rules.SellReason(junk(5, { quality = 1 }), s))
	end)

	it("keeps grays on the never-destroy or send-to-bank list, or of a protected type", function()
		assert.is_nil(Rules.SellReason(junk(5), helper.settings({ whitelist = { [5] = true } })))
		local s2 = helper.settings()
		s2.bank.items = { [5] = true }
		assert.is_nil(Rules.SellReason(junk(5), s2))
		assert.is_nil(Rules.SellReason(junk(5, { classID = C.QUEST }), s))
	end)

	it("sells anything on the always-sell list", function()
		local s2 = helper.settings({ vendor = { [5] = true } })
		assert.equals("on your always-sell list", Rules.SellReason(junk(5, { quality = 4 }), s2))
		assert.is_nil(Rules.SellReason(junk(5, { quality = 4, sellPrice = 0 }), s2))
	end)

	it("sells items marked to sell, whatever else protects them", function()
		local s2 = helper.settings({ whitelist = { [5] = true } })
		assert.equals("marked to sell", Rules.SellReason(junk(5, { quality = 4, markedToSell = true }), s2))
		assert.is_nil(Rules.SellReason(junk(5, { markedToSell = true, sellPrice = 0 }), s2))
	end)
end)

describe("Rules.BagMarks", function()
	it("marks what auto sell will sell, in the chosen style", function()
		local on = helper.settings({ autoSell = true })
		assert.same({ coin = true, gray = false, oldQuest = false }, Rules.BagMarks(junk(5), on))
		on.bagMarks.sell = "both"
		assert.same({ coin = true, gray = true, oldQuest = false }, Rules.BagMarks(junk(5), on))
		on.bagMarks.sell = "off"
		assert.same({ coin = false, gray = false, oldQuest = false }, Rules.BagMarks(junk(5), on))
	end)

	it("marks items marked to sell, even with auto sell off", function()
		assert.is_true(Rules.BagMarks(junk(5, { quality = 3, markedToSell = true }), helper.settings()).coin)
		local s = helper.settings()
		s.bagMarks.sell = "off"
		assert.is_false(Rules.BagMarks(junk(5, { markedToSell = true }), s).coin)
	end)

	it("marks nothing to sell with auto sell off, or for items it keeps", function()
		assert.is_false(Rules.BagMarks(junk(5), helper.settings()).coin)
		assert.is_false(Rules.BagMarks(junk(5, { quality = 1 }), helper.settings({ autoSell = true })).coin)
	end)

	it("marks quest items for quests you no longer have, unless turned off", function()
		local item = junk(7, { classID = C.QUEST, isOldQuest = true })
		assert.is_true(Rules.BagMarks(item, helper.settings()).oldQuest)
		local s = helper.settings()
		s.bagMarks.oldQuest = false
		assert.is_false(Rules.BagMarks(item, s).oldQuest)
		assert.is_false(Rules.BagMarks(item, helper.settings({ enabled = false })).oldQuest)
	end)
end)

describe("Rules.MARK_BUTTONS", function()
	it("has a label for every choice, starting with off", function()
		assert.equals("off", Rules.MARK_BUTTON_ORDER[1])
		for _, key in ipairs(Rules.MARK_BUTTON_ORDER) do assert.is_string(Rules.MARK_BUTTONS[key].label) end
	end)
end)

describe("Rules.MoneyText", function()
	it("writes gold, silver and copper", function()
		assert.equals("1g 2s 3c", Rules.MoneyText(10203))
		assert.equals("5s", Rules.MoneyText(500))
		assert.equals("0c", Rules.MoneyText(0))
	end)
end)

describe("Rules.ItemFate", function()
	local function text(item, s)
		return (table.concat(Rules.ItemFate(item, s), ", "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
	end

	it("always says something, even for protected items", function()
		local t = text(junk(5, { quality = 2 }), helper.settings({ dryRun = false }))
		assert.equals("looted, never destroyed (its quality is protected)", t)
	end)

	it("says marked items are sold, or why not", function()
		local item = junk(5, { quality = 2, markedToSell = true })
		assert.truthy(text(item, helper.settings({ dryRun = false, autoSell = true })):find("sold at vendors (marked to sell)", 1, true))
		assert.truthy(text(item, helper.settings({ dryRun = false })):find("marked to sell (auto sell is off)", 1, true))
	end)

	it("says gray items are sold with auto sell on", function()
		local t = text(junk(5), helper.settings({ dryRun = false, autoSell = true }))
		assert.truthy(t:find("sold at vendors (gray item)", 1, true))
	end)

	it("says what the lists do", function()
		local s = helper.settings({ dryRun = false, neverLoot = { [5] = true }, vendor = { [6] = true }, neverPickUpTrash = true })
		assert.truthy(text(junk(5), s):find("left on corpses (on your never-loot list)", 1, true))
		local t = text(junk(6), s)
		assert.truthy(t:find("^looted")) -- (picked up although trash isn't)
		assert.truthy(t:find("on your always-sell list (auto sell is off)", 1, true))
	end)

	it("says when a quest item is for a quest you no longer have", function()
		local item = junk(7, { quality = 1, classID = C.QUEST, isOldQuest = true })
		local s = helper.settings({ dryRun = false })
		assert.truthy(text(item, s):find("for a quest you no longer have", 1, true))
		-- With the option on, the destroy line says it instead
		local t = text(item, helper.settings({ dryRun = false, destroyOldQuestItems = true }))
		assert.truthy(t:find("handed to you to destroy (for a quest you no longer have)", 1, true))
	end)

	it("says when Bag Bouncer is off or in dry run", function()
		assert.equals("off: the game loots as usual", text(junk(5), helper.settings({ enabled = false })))
		assert.truthy(text(junk(5), helper.settings({ dryRun = true })):find("dry run", 1, true))
	end)
end)

describe("Rules.CorpseMark", function()
	it("shows the best quality left, from Uncommon up", function()
		local kind, best = Rules.CorpseMark({
			{ quality = 2, wouldLoot = true }, { quality = 4, wouldLoot = false, name = "Epic" }, { quality = 3 },
		})
		assert.equals("quality", kind)
		assert.equals("Epic", best.name)
	end)

	it("falls back to loot left that the rules would take", function()
		assert.equals("loot", Rules.CorpseMark({ { quality = 0, wouldLoot = false }, { quality = 1, wouldLoot = true } }))
		assert.equals("loot", Rules.CorpseMark({ { wouldLoot = true } })) -- money
	end)

	it("is empty when nothing's left", function()
		assert.equals("empty", Rules.CorpseMark({}))
		assert.equals("empty", Rules.CorpseMark(nil))
	end)

	it("is left when only what the rules leave is still there", function()
		assert.equals("left", Rules.CorpseMark({ { quality = 0, wouldLoot = false }, { quality = 1, wouldLoot = false } }))
	end)
end)

describe("Rules.ListConflicts", function()
	local function lists(t)
		local l = { whitelist = {}, blacklist = {}, bank = {} }
		for k, v in pairs(t or {}) do l[k] = v end
		return l
	end
	local s = helper.settings({ dryRun = false })

	it("only notes what stops a sale when marking an item to sell", function()
		local moves, overrides, notes = Rules.ListConflicts("sellNext", junk(5, { quality = 4 }), s,
			lists({ blacklist = { [5] = true }, vendor = { [5] = true } }))
		assert.same({}, moves)
		assert.same({}, overrides)
		assert.same({ "sellOff" }, notes)
	end)

	it("finds nothing for plain trash", function()
		local moves, overrides, notes = Rules.ListConflicts("blacklist", junk(5), s, lists())
		assert.same({}, moves)
		assert.same({}, overrides)
		assert.same({}, notes)
	end)

	it("moves an item between the two destroy lists", function()
		assert.same({ "whitelist" }, (Rules.ListConflicts("blacklist", junk(5), s, lists({ whitelist = { [5] = true } }))))
		assert.same({ "blacklist" }, (Rules.ListConflicts("whitelist", junk(5), s, lists({ blacklist = { [5] = true } }))))
	end)

	it("keeps always-destroy and send-to-bank apart", function()
		assert.same({ "bank" }, (Rules.ListConflicts("blacklist", junk(5), s, lists({ bank = { [5] = true } }))))
		assert.same({ "blacklist" }, (Rules.ListConflicts("bank", junk(5), s, lists({ blacklist = { [5] = true } }))))
	end)

	it("lets never-destroy and send-to-bank go together", function()
		assert.same({}, (Rules.ListConflicts("whitelist", junk(5), s, lists({ bank = { [5] = true } }))))
		assert.same({}, (Rules.ListConflicts("bank", junk(5), s, lists({ whitelist = { [5] = true } }))))
	end)

	it("names every protection the always-destroy list will beat", function()
		local item = junk(5, { quality = 3, classID = C.TRADESKILL, isBound = true })
		local _, overrides = Rules.ListConflicts("blacklist", item, s, lists())
		assert.same({ { kind = "quality", detail = 3 }, { kind = "type", detail = "crafting" }, { kind = "bound" } }, overrides)
	end)

	it("only mentions settings the player may want to change", function()
		local _, _, notes = Rules.ListConflicts("blacklist", junk(5), helper.settings({ dryRun = true }), lists())
		assert.same({ "dryRun" }, notes)
		_, _, notes = Rules.ListConflicts("blacklist", junk(5), helper.settings({ enabled = false }), lists())
		assert.same({ "enabled" }, notes)
		local _, overrides
		_, overrides, notes = Rules.ListConflicts("bank", junk(5), s, lists())
		assert.same({}, overrides)
		assert.same({ "bankOff" }, notes)
	end)

	it("lets the never-loot list go with any other list", function()
		local all = lists({ whitelist = { [5] = true }, blacklist = { [5] = true }, bank = { [5] = true } })
		local moves, overrides, notes = Rules.ListConflicts("neverLoot", junk(5, { quality = 4 }), s, all)
		assert.same({}, moves)
		assert.same({}, overrides)
		assert.same({}, notes)
	end)

	it("keeps the always-sell list apart from always-destroy and send-to-bank", function()
		local all = lists({ whitelist = { [5] = true }, blacklist = { [5] = true }, bank = { [5] = true }, vendor = {} })
		local moves = Rules.ListConflicts("vendor", junk(5), helper.settings({ dryRun = false, autoSell = true }), all)
		assert.same({ "blacklist", "bank" }, moves)
		assert.same({ "vendor" }, (Rules.ListConflicts("blacklist", junk(5), s, lists({ vendor = { [5] = true } }))))
		assert.same({ "vendor" }, (Rules.ListConflicts("bank", junk(5), s, lists({ vendor = { [5] = true } }))))
	end)

	it("says when an always-sell item won't be sold", function()
		local _, _, notes = Rules.ListConflicts("vendor", junk(5, { sellPrice = 0 }), s, lists())
		assert.same({ "noSellPrice", "sellOff" }, notes)
		_, _, notes = Rules.ListConflicts("vendor", junk(5), helper.settings({ autoSell = true, dryRun = true }), lists())
		assert.same({ "dryRunSell" }, notes)
	end)

	it("warns that a never-loot item stops skinning, and about dry run", function()
		local _, _, notes = Rules.ListConflicts("neverLoot", junk(5), helper.settings({ dryRun = true, skinningMode = true }), lists())
		assert.same({ "dryRunLoot", "skinning" }, notes)
		_, _, notes = Rules.ListConflicts("neverLoot", junk(5), helper.settings({ enabled = false }), lists())
		assert.same({ "lootOff" }, notes)
	end)
end)

describe("Rules.BagWarning", function()
	it("warns once on dropping to the threshold", function()
		assert.equals("low", Rules.BagWarning(4, 3, 3))
		assert.equals("low", Rules.BagWarning(10, 1, 3))
		assert.is_nil(Rules.BagWarning(3, 2, 3)) -- already warned
		assert.is_nil(Rules.BagWarning(5, 4, 3))
	end)

	it("warns again after the bags had room", function()
		assert.is_nil(Rules.BagWarning(3, 4, 3))
		assert.equals("low", Rules.BagWarning(4, 3, 3))
	end)

	it("says when the bags become full, once", function()
		assert.equals("full", Rules.BagWarning(1, 0, 3))
		assert.equals("full", Rules.BagWarning(8, 0, 3))
		assert.is_nil(Rules.BagWarning(0, 0, 3))
	end)

	it("warns at login if the bags are already low or full", function()
		assert.equals("low", Rules.BagWarning(nil, 2, 3))
		assert.equals("full", Rules.BagWarning(nil, 0, 3))
		assert.is_nil(Rules.BagWarning(nil, 9, 3))
	end)
end)

describe("Rules.HasSkinningTool", function()
	it("knows the skinning knives", function()
		assert.is_true(Rules.HasSkinningTool({ { id = 2589 }, { id = 7005 } }))
		assert.is_true(Rules.HasSkinningTool({ { id = 40772 } })) -- Gnomish Army Knife
	end)

	it("accepts anything named like one", function()
		assert.is_true(Rules.HasSkinningTool({ { id = 999999, name = "Sturdy Skinning Knife" } }))
	end)

	it("says no without one", function()
		assert.is_false(Rules.HasSkinningTool({ { id = 6948, name = "Hearthstone" } }))
		assert.is_false(Rules.HasSkinningTool({}))
		assert.is_false(Rules.HasSkinningTool(nil))
	end)
end)

describe("Rules.NpcID", function()
	it("reads the creature ID from a GUID", function()
		assert.equals(448, Rules.NpcID("Creature-0-1465-0-2105-448-000043F59F"))
		assert.equals(31125, Rules.NpcID("Vehicle-0-1465-0-2105-31125-000043F59F"))
	end)

	it("returns nil for players, pets and anything else", function()
		assert.is_nil(Rules.NpcID("Player-1465-0A1B2C3D"))
		assert.is_nil(Rules.NpcID("Pet-0-1465-0-2105-165189-0101F59F"))
		assert.is_nil(Rules.NpcID(nil))
		assert.is_nil(Rules.NpcID(42))
	end)
end)

describe("Rules.HasSkinnableLine", function()
	local markers = { "Skinnable", "Requires Herbalism" }

	it("finds a skinning or gathering line", function()
		assert.is_true(Rules.HasSkinnableLine({ "Plainstrider", "Level 8 Beast", "Skinnable" }, markers))
		assert.is_true(Rules.HasSkinnableLine({ "Bog Beast", "Requires Herbalism" }, markers))
	end)

	it("needs the whole line", function()
		assert.is_false(Rules.HasSkinnableLine({ "Kobold Miner", "Level 7" }, markers))
		assert.is_false(Rules.HasSkinnableLine({ "Not Skinnable at all" }, markers))
		assert.is_false(Rules.HasSkinnableLine(nil, markers))
	end)
end)

describe("Rules.IsOldQuestItem", function()
	-- Quest 1 is in the log; 2 and 3 are completed; 4 is neither
	local inLog = function(id) return id == 1 end
	local done = function(id) return id == 2 or id == 3 end
	local function item(related, extra)
		local q = { related = related, startsQuest = false }
		for k, v in pairs(extra or {}) do q[k] = v end
		return q
	end

	it("calls an item old when every quest using it is completed", function()
		assert.is_true(Rules.IsOldQuestItem(item({ 2 }), inLog, done))
		assert.is_true(Rules.IsOldQuestItem(item({ 2, 3 }), inLog, done))
	end)

	it("keeps it while any quest using it is in the log or not done", function()
		assert.is_false(Rules.IsOldQuestItem(item({ 1 }), inLog, done))
		assert.is_false(Rules.IsOldQuestItem(item({ 2, 4 }), inLog, done)) -- e.g. the next quest in a chain
	end)

	it("never calls an item that starts a quest old", function()
		assert.is_false(Rules.IsOldQuestItem(item({ 2 }, { startsQuest = true }), inLog, done))
		assert.is_false(Rules.IsOldQuestItem(item({ 2 }, { startQuestID = 2 }), inLog, done))
	end)

	it("keeps it when it can't tell", function()
		assert.is_false(Rules.IsOldQuestItem(nil, inLog, done))
		assert.is_false(Rules.IsOldQuestItem(item(nil), inLog, done)) -- no Questie, or Questie doesn't know it
		assert.is_false(Rules.IsOldQuestItem(item({}), inLog, done))
		assert.is_false(Rules.IsOldQuestItem({ related = { 2 } }, inLog, done)) -- tooltip couldn't be read
		assert.is_false(Rules.IsOldQuestItem(item({ 2 }), nil, done))
	end)
end)

describe("Rules.FormatToPattern and ParseLootMessage", function()
	local link = "|cff9d9d9d|Hitem:3300::::::::10:::::|h[Rabbit's Foot]|h|r"
	local patterns = {
		Rules.FormatToPattern("You receive loot: %sx%d."),
		Rules.FormatToPattern("You receive item: %sx%d."),
		Rules.FormatToPattern("You receive loot: %s."),
		Rules.FormatToPattern("You receive item: %s."),
	}

	it("reads one item", function()
		local l, n = Rules.ParseLootMessage("You receive loot: " .. link .. ".", patterns)
		assert.equals(link, l)
		assert.equals(1, n)
	end)

	it("reads a stack", function()
		local l, n = Rules.ParseLootMessage("You receive loot: " .. link .. "x4.", patterns)
		assert.equals(link, l)
		assert.equals(4, n)
	end)

	it("reads pushed items", function()
		assert.equals(link, (Rules.ParseLootMessage("You receive item: " .. link .. ".", patterns)))
	end)

	it("handles positional formats", function()
		local p = Rules.FormatToPattern("%1$s erhältst Beute: %2$s.")
		assert.equals("^(.-) erhältst Beute: (.-)%.$", p)
	end)

	it("ignores other messages", function()
		assert.is_nil(Rules.ParseLootMessage("Someone receives loot: " .. link .. ".", patterns))
		assert.is_nil(Rules.ParseLootMessage(nil, patterns))
	end)
end)

describe("Rules.FillDefaults", function()
	local defaults = { a = 1, t = { x = true, y = false }, whitelist = { [6948] = true } }
	local lists = { whitelist = true }

	it("fills a new install", function()
		local db = Rules.FillDefaults({}, defaults, lists)
		assert.same(defaults, db)
	end)

	it("keeps the player's values and adds new settings", function()
		local db = Rules.FillDefaults({ a = 5, t = { x = false } }, defaults, lists)
		assert.equals(5, db.a)
		assert.is_false(db.t.x)
		assert.is_false(db.t.y)
	end)

	it("doesn't bring back list entries the player removed", function()
		local db = Rules.FillDefaults({ whitelist = {} }, defaults, lists)
		assert.is_nil(db.whitelist[6948])
	end)

	it("copies defaults instead of sharing them", function()
		local db = Rules.FillDefaults({}, defaults, lists)
		db.t.x = false
		assert.is_true(defaults.t.x)
	end)
end)

describe("Rules.OverLimit", function()
	it("allows destroys up to the limit within the window", function()
		local times = { 100, 110, 120 }
		assert.is_false(Rules.OverLimit(times, 130, 4, 60))
		table.insert(times, 130)
		assert.is_true(Rules.OverLimit(times, 131, 4, 60))
	end)

	it("forgets destroys older than the window", function()
		local times = { 100, 110, 120, 130 }
		assert.is_false(Rules.OverLimit(times, 165, 4, 60)) -- 100 is a minute old
		assert.same({ 110, 120, 130 }, times)
	end)

	it("never limits without a limit", function()
		assert.is_false(Rules.OverLimit({ 1, 2, 3 }, 3, nil, 60))
	end)
end)

describe("Rules.NextIn", function()
	it("cycles and wraps", function()
		assert.equals("b", Rules.NextIn({ "a", "b" }, "a"))
		assert.equals("a", Rules.NextIn({ "a", "b" }, "b"))
		assert.equals("a", Rules.NextIn({ "a", "b" }, "zzz"))
	end)
end)

describe("Rules.TOAST_POSITIONS", function()
	it("has every position the options offer", function()
		for _, key in ipairs(Rules.TOAST_POSITION_ORDER) do
			local p = Rules.TOAST_POSITIONS[key]
			assert.is_table(p)
			assert.is_string(p.label)
			assert.truthy(p.grow == "up" or p.grow == "down")
		end
	end)
end)

describe("Rules.ShouldOpen", function()
	local s = helper.settings()
	local m = { openable = "<Right Click to Open>", locked = "Locked" }

	it("opens items the game or the tooltip says hold loot", function()
		assert.is_true(Rules.ShouldOpen({ id = 5523, hasLoot = true }, s, m))
		assert.is_true(Rules.ShouldOpen({ id = 5523, lines = { "Small Barnacled Clam", "<Right Click to Open>" } }, s, m))
		assert.is_false(Rules.ShouldOpen({ id = 2589, lines = { "Linen Cloth" } }, s, m))
	end)

	it("never opens locked boxes, listed items or ones that failed", function()
		assert.is_false(Rules.ShouldOpen({ id = 4632, hasLoot = true, lines = { "Ornate Bronze Lockbox", "Locked" } }, s, m))
		assert.is_false(Rules.ShouldOpen({ id = 5523, hasLoot = true, skipped = true }, s, m))
		local listed = helper.settings()
		listed.blacklist[5523] = true
		listed.bank.items[5524] = true
		assert.is_false(Rules.ShouldOpen({ id = 5523, hasLoot = true }, listed, m))
		assert.is_false(Rules.ShouldOpen({ id = 5524, hasLoot = true }, listed, m))
	end)
end)