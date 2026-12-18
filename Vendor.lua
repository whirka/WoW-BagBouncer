-- Bag Bouncer: auto sell. When a vendor window opens (with the option on),
-- sells gray items, items marked to sell and the always-sell list
-- (Rules.SellReason), one at a time
-- so the bags keep up, and stops the moment the vendor closes: selling is the
-- same action as right-clicking the item, which elsewhere would use or equip it.

local _, ns = ...
local Rules = ns.Rules

local STEP = 0.2
local VERIFY_POLL, VERIFY_TIMEOUT = 0.1, 1.5 -- waiting for a sold item to leave its slot
local atVendor = false
local selling = false
local blocked = false

local MERCHANT = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.Merchant

function ns.VendorIsOpen() return atVendor end

local function ToSell()
	local list = {}
	ns.EachBagItem(function(bag, slot, item)
		if item.locked then return end
		local info = ns.DescribeBagItem(bag, slot, item)
		local why = info and Rules.SellReason(info, ns.db)
		if why then table.insert(list, { bag = bag, slot = slot, info = info, why = why }) end
	end)
	return list
end

local function SellAll()
	local db = ns.db
	if selling or not (db and db.enabled and db.autoSell and atVendor) then return end
	local list = ToSell()
	ns.Log("Vendor opened: %d item(s) to sell", #list)
	if #list == 0 then return end
	if db.dryRun then
		local names, total = {}, 0
		for _, m in ipairs(list) do
			table.insert(names, ns.ItemText(m.info))
			total = total + (Rules.Value(m.info) or 0)
		end
		return ns.Print("Dry run: would sell %d item(s) for %s: %s", #list, Rules.MoneyText(total), table.concat(names, ", "))
	end
	selling, blocked = true, false
	local sold, earned = 0, 0
	local soldIDs = {}
	local function Stop(why)
		selling = false
		-- A mark is for one visit: it goes once none of the item is left
		local marks = ns.charDB and ns.charDB.sellNext
		for id in pairs(soldIDs) do
			if marks and marks[id] and not ns.FindBagItem(id) then marks[id] = nil end
		end
		if next(soldIDs) then
			if ns.RefreshOptions then ns.RefreshOptions() end
			if ns.RefreshBagMarks then ns.RefreshBagMarks() end
		end
		if why then ns.Log("Sell: stopped after %d item(s): %s", sold, why) end
		if sold > 0 then ns.Print("Sold %d item(s) for %s.", sold, Rules.MoneyText(earned)) end
		if blocked then ns.Print("The game didn't let Bag Bouncer sell here. Sell the rest by right-clicking them.") end
	end
	local function Step(i)
		local m = list[i]
		if not m then return Stop() end
		if not atVendor then return Stop("the vendor closed") end
		if blocked then return Stop("blocked by the game") end
		local function Next() C_Timer.After(STEP, function() Step(i + 1) end) end
		-- Never while something is on the cursor or a destroy is waiting on the player
		if GetCursorInfo() or ns.DestroyBusy() then return Stop("busy") end
		local now = ns.BagItem(m.bag, m.slot)
		if not (now and now.id == m.info.id and not now.locked) then return Next() end
		local before = now.count or 1
		ns.UseBagItem(m.bag, m.slot) -- with a vendor open, this sells it
		local waited = 0
		local function Check()
			local item = ns.BagItem(m.bag, m.slot)
			local left = (item and item.id == m.info.id) and (item.count or 1) or 0
			if left < before then
				sold = sold + 1
				soldIDs[m.info.id] = true
				local price = (m.info.sellPrice or 0) * (before - left)
				earned = earned + price
				ns.Toast("sold", m.info, before - left, Rules.MoneyText(price))
				ns.Log("Sold %s x%d (%s)", ns.ItemText(m.info), before - left, m.why)
				return Next()
			end
			waited = waited + VERIFY_POLL
			if waited < VERIFY_TIMEOUT then return C_Timer.After(VERIFY_POLL, Check) end
			ns.Log("Sell: %s stayed in the bags", ns.ItemText(m.info))
			Next()
		end
		C_Timer.After(VERIFY_POLL, Check)
	end
	Step(1)
end

-- MERCHANT_SHOW, or the newer interaction event with the merchant type
-- (whichever this client sends; a second one is ignored)
local pending = false
local function Opened()
	local was = atVendor
	atVendor = true
	if was or pending then return end
	pending = true
	C_Timer.After(0.3, function()
		pending = false
		SellAll()
	end)
end

local function Closed()
	atVendor = false
end

local f = CreateFrame("Frame")
f:RegisterEvent("MERCHANT_SHOW")
f:RegisterEvent("MERCHANT_CLOSED")
f:RegisterEvent("ADDON_ACTION_BLOCKED")
pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
f:SetScript("OnEvent", function(_, event, arg)
	if event == "MERCHANT_SHOW" then
		Opened()
	elseif event == "MERCHANT_CLOSED" then
		Closed()
	elseif event == "ADDON_ACTION_BLOCKED" then
		if selling and arg == "BagBouncer" then blocked = true end
	elseif MERCHANT and arg == MERCHANT then
		if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then Opened() else Closed() end
	end
end)
