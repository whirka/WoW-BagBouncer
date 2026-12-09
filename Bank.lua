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
local VERIFY_POLL, VERIFY_TIMEOUT = 0.1, 1.5 -- waiting for a moved item to leave its slot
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

local BANKER = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Banker

-- What the game says about talking to a banker: true, false, or nil (can't say)
local function AtBanker()
	local pim = C_PlayerInteractionManager
	if not (pim and pim.IsInteractingWithNpcOfType and BANKER) then return nil end
	local ok, open = pcall(pim.IsInteractingWithNpcOfType, BANKER)
	if ok and type(open) == "boolean" then return open end
	return nil
end

-- The game's banker check is trusted only once it has said yes during this
-- bank visit (on this client it may never say yes: then the bank events are
-- all there is, and BankOpenNow isn't sure)
local apiConfirmed = false

-- Whether the bank is open, and whether the game itself confirmed it
local function BankOpenNow()
	if not bankOpen then return false, true end
	if apiConfirmed then return AtBanker() == true, true end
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
	apiConfirmed = AtBanker() == true
	local list = ToMove()
	ns.Log("Bank opened: %d item(s) to move (the game %s the bank is open)", #list,
		apiConfirmed and "confirms" or "doesn't confirm")
	if #list == 0 then return end
	if ns.db.dryRun then
		local names = {}
		for _, m in ipairs(list) do table.insert(names, ns.ItemText(m.info)) end
		return ns.Print("Dry run: would move %d item(s) to the bank: %s", #list, table.concat(names, ", "))
	end
	local moved, skipped, stuck = 0, 0, 0
	local function Step(i)
		local m = list[i]
		local open, sure = BankOpenNow()
		if not m or not open then
			if m then ns.Log("Bank: stopped after %d item(s): the bank closed", moved) end
			if moved > 0 then ns.Print("Moved %d item(s) to the bank.", moved) end
			if stuck > 0 then
				ns.Print("%d item(s) stayed in your bags: the bank may be full.", stuck)
			end
			if skipped > 0 then
				ns.Print("Left %d item(s) that can be used or equipped in your bags, to be safe: move them yourself.", skipped)
			end
			return
		end
		local function Next() C_Timer.After(STEP, function() Step(i + 1) end) end
		local now = ns.BagItem(m.bag, m.slot)
		if not (now and now.id == m.info.id and not now.locked) then return Next() end
		if not sure and Usable(m.info.id) then
			skipped = skipped + 1
			return Next()
		end
		local before = now.count or 1
		ns.UseBagItem(m.bag, m.slot) -- with the bank open, this moves it there
		-- Toast only once it has really left the slot (all or part of the stack)
		local waited = 0
		local function Check()
			local item = ns.BagItem(m.bag, m.slot)
			local left = (item and item.id == m.info.id) and (item.count or 1) or 0
			if left < before then
				moved = moved + 1
				ns.Toast("banked", m.info, before - left)
				return Next()
			end
			waited = waited + VERIFY_POLL
			if item and item.locked and waited < VERIFY_TIMEOUT then return C_Timer.After(VERIFY_POLL, Check) end
			if waited < VERIFY_POLL * 2 then return C_Timer.After(VERIFY_POLL, Check) end -- (give the bags a moment to update)
			stuck = stuck + 1
			ns.Log("Bank: %s stayed in the bags", ns.ItemText(m.info))
			Next()
		end
		C_Timer.After(VERIFY_POLL, Check)
	end
	Step(1)
end

-- The bank opening: BANKFRAME_OPENED, or the newer interaction events with
-- the banker type (whichever this client sends; a second one is ignored)
local pending = false
local function Opened()
	local was = bankOpen
	bankOpen = true
	if was or pending then return end
	pending = true
	C_Timer.After(0.3, function()
		pending = false
		MoveAll()
	end)
end

local function Closed()
	bankOpen = false
	apiConfirmed = false
end

function ns.BankIsOpen() return bankOpen end

local f = CreateFrame("Frame")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
f:SetScript("OnEvent", function(_, event, kind)
	if event == "BANKFRAME_OPENED" then
		Opened()
	elseif event == "BANKFRAME_CLOSED" then
		Closed()
	elseif BANKER and kind == BANKER then
		if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then Opened() else Closed() end
	end
end)
