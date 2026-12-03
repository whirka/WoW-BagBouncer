-- Bag Bouncer: moves chosen items to the bank when the bank opens.
-- What moves: items on the send-to-bank list, items of the chosen types, and
-- (if asked) items on the never-destroy list. One item at a time, so the bags
-- keep up; it stops if the bank closes.
--
-- Moving is the same action as right-clicking the item: with the bank closed
-- it would use or equip it instead. So before each item the bank must still
-- be open, asked of the game itself when it can say; when it can't, items
-- that can be used or equipped (recipes, potions, gear) are skipped.

local _, ns = ...
local Rules = ns.Rules

local STEP = 0.15
local bankOpen = false

local function ShouldBank(info)
	local bank = ns.db.bank
	if not info.id then return false end
	if bank.items[info.id] then return true end
	if bank.neverDestroyList and ns.db.whitelist[info.id] then return true end
	local t = Rules.TypeOf(info.classID, info.subclassID)
	return t ~= nil and bank.types[t] == true
end

local function ToMove()
	local list = {}
	ns.EachBagItem(function(bag, slot, item)
		if item.locked then return end
		local info = ns.ItemInfo(item.link or item.id)
		info.id = info.id or item.id
		info.count = item.count
		if ShouldBank(info) then table.insert(list, { bag = bag, slot = slot, info = info }) end
	end)
	return list
end

-- Whether the bank is open, and whether the game itself confirmed it
local function BankOpenNow()
	if not bankOpen then return false, true end
	local pim = C_PlayerInteractionManager
	local banker = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker
	if pim and pim.IsInteractingWithNpcOfType and banker then
		local ok, open = pcall(pim.IsInteractingWithNpcOfType, banker)
		if ok and type(open) == "boolean" then return open, true end
	end
	return true, false
end

-- Whether right-clicking the item could do something other than move it
local function Usable(id)
	local usable = (C_Item and C_Item.IsUsableItem) or IsUsableItem
	local equippable = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
	return (usable and usable(id)) or (equippable and equippable(id)) or false
end

local function MoveAll()
	if not (ns.db.enabled and ns.db.bank.enabled and bankOpen) then return end
	local list = ToMove()
	if #list == 0 then return end
	if ns.db.dryRun then
		local names = {}
		for _, m in ipairs(list) do table.insert(names, ns.ItemText(m.info)) end
		return ns.Print("Dry run: would move %d item(s) to the bank: %s", #list, table.concat(names, ", "))
	end
	local moved, skipped = 0, 0
	local function Step(i)
		local m = list[i]
		local open, sure = BankOpenNow()
		if not m or not open then
			if moved > 0 then ns.Print("Moved %d item(s) to the bank.", moved) end
			if skipped > 0 then
				ns.Print("Left %d item(s) that can be used or equipped in your bags, to be safe: move them yourself.", skipped)
			end
			return
		end
		local now = ns.BagItem(m.bag, m.slot)
		if now and now.id == m.info.id and not now.locked then
			if not sure and Usable(m.info.id) then
				skipped = skipped + 1
			else
				ns.UseBagItem(m.bag, m.slot) -- with the bank open, this moves it there
				moved = moved + 1
			end
		end
		C_Timer.After(STEP, function() Step(i + 1) end)
	end
	Step(1)
end

local f = CreateFrame("Frame")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
f:SetScript("OnEvent", function(_, event)
	bankOpen = event == "BANKFRAME_OPENED"
	if bankOpen then C_Timer.After(0.3, MoveAll) end
end)
