-- Bag Bouncer: opens containers in the bags (clams, bags of coins) for you.
-- When: a moment after a loot window closes, and when you open your bags.
-- One at a time: each opens a loot window, which Bag Bouncer loots as usual,
-- and the next waits for it to close.
--
-- Opening is the same action as right-clicking the item, so it never happens
-- while that could do something else: at a vendor (it would sell), the bank,
-- the mailbox, a trade, the auction house. Also never in combat, while
-- casting, while looting, with something on the cursor, or with full bags.
-- Locked boxes are never opened.
--
-- If the game only allows opening right after a key press or click (it
-- reports ADDON_ACTION_BLOCKED), Bag Bouncer learns that and from then on
-- opens one container each time you open your bags.

local ADDON, ns = ...
local Rules = ns.Rules

local LOOT_WAIT = 1.5 -- the loot window should open this soon after
local NEXT_DELAY = 0.4 -- between containers
local AFTER_LOOT = 0.6 -- after a loot window closes (the bags need a moment)

local MARKERS = {
	openable = type(ITEM_OPENABLE) == "string" and ITEM_OPENABLE or "<Right Click to Open>",
	locked = type(LOCKED) == "string" and LOCKED or "Locked",
}

local RETRY_AFTER = 120 -- seconds before trying again an item that didn't open
local MAX_FAILS = 3 -- then not again this session

local fails = {} -- [item ID] = { count, at }: tries that didn't open
local notContainer = {} -- [item ID] = true: not something that opens

-- Whether an item that didn't open should be left alone for now
local function Skipped(id)
	local f = fails[id]
	if not f then return false end
	return f.count >= MAX_FAILS or GetTime() - f.at < RETRY_AFTER
end
local dryReported = {} -- [item ID] = true: dry run already said so
local attempt -- the container being opened: { id, text, at, fromClick, opened }
local lootOpen, casting = false, false
local windows = {} -- open interaction windows (vendor, mail, trade...)

local function Enabled()
	local db = ns.db
	return db and db.enabled and db.autoOpen
end

-- Windows where a right-click on an item sells, moves, mails or trades it
local RIGHT_CLICK_FRAMES = {
	"MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "AuctionFrame",
	"BankFrame", "GuildBankFrame", "VoidStorageFrame",
}
local RIGHT_CLICK_NPCS = { "Merchant", "Banker", "MailInfo", "Auctioneer", "GuildBanker", "TradePartner", "AccountBanker" }

-- Asks the game too, not only the events: the game opens your bags as a
-- vendor window opens, possibly before Bag Bouncer hears about the vendor
local function RightClickWindowOpen()
	if next(windows) then return true end
	for _, name in ipairs(RIGHT_CLICK_FRAMES) do
		local frame = _G[name]
		if type(frame) == "table" and frame.IsShown and frame:IsShown() then return true end
	end
	local pim, types = C_PlayerInteractionManager, Enum and Enum.PlayerInteractionType
	if pim and pim.IsInteractingWithNpcOfType and types then
		for _, key in ipairs(RIGHT_CLICK_NPCS) do
			if types[key] then
				local ok, yes = pcall(pim.IsInteractingWithNpcOfType, types[key])
				if ok and yes == true then return true end
			end
		end
	end
	return false
end

-- Why opening has to wait right now, or nil
local function Busy()
	if attempt then return "opening" end
	if InCombatLockdown and InCombatLockdown() then return "combat" end
	if lootOpen or ns.looting then return "looting" end
	if casting then return "casting" end
	if ns.DestroyBusy and ns.DestroyBusy() then return "destroying" end
	if ns.BankIsOpen and ns.BankIsOpen() then return "bank" end
	if RightClickWindowOpen() then return "window" end
	if GetCursorInfo and GetCursorInfo() then return "cursor" end
	-- (what's inside clams, meat and pearls, goes to the reagent bag)
	if ns.FreeSlots() < 1 and not ns.ReagentBagFreeSlot() then return "full" end
	return nil
end

local BUSY_TEXT = {
	opening = "it's opening one right now",
	combat = "you're in combat",
	looting = "a loot window is open",
	casting = "you're casting",
	destroying = "an item is waiting for you to destroy it",
	bank = "the bank is open",
	window = "a vendor, mailbox, trade or auction window is open (a right-click there would sell or move the item)",
	cursor = "something is on your cursor",
	full = "your bags are full",
}

-- The containers in the bags that should be opened: { bag, slot, item }
local function Containers()
	local list = {}
	ns.EachBagItem(function(bag, slot, item)
		local id = item.id
		if item.locked or not id or Skipped(id) or notContainer[id] then return end
		local c = { id = id, hasLoot = item.hasLoot, lines = ns.BagTooltipLines(bag, slot) }
		if Rules.ShouldOpen(c, ns.db, MARKERS) then
			table.insert(list, { bag = bag, slot = slot, item = item })
		elseif c.lines and c.hasLoot ~= true and ns.ItemInfo(id).name then
			-- (only once the item is loaded: before that its tooltip may lack the line)
			-- Not a container at all (no lock line either): don't read it again
			local lockedBox = false
			for _, line in ipairs(c.lines) do
				if line == MARKERS.locked or line == MARKERS.openable then lockedBox = true end
			end
			if not lockedBox then notContainer[id] = true end
		end
	end)
	return list
end

local function ItemText(item)
	return ns.ItemText(ns.ItemInfo(item.link or item.id))
end

local function DryRun(list)
	for _, c in ipairs(list) do
		if not dryReported[c.item.id] then
			dryReported[c.item.id] = true
			ns.Print("Dry run: would open %s.", ItemText(c.item))
		end
	end
end

-- Opens the next container, if any and if nothing's in the way. Returns
-- whether it started opening one.
local function OpenOne(fromClick, manual)
	if not (Enabled() or manual) or Busy() then return false end
	local list = Containers()
	if #list == 0 then return false end
	if ns.db.dryRun then
		DryRun(list)
		return false
	end
	local c = list[1]
	local now = ns.BagItem(c.bag, c.slot)
	if not (now and now.id == c.item.id and not now.locked) then return false end
	attempt = { id = c.item.id, text = ItemText(c.item), at = GetTime(), fromClick = fromClick }
	ns.Log("Opening %s", attempt.text)
	local mine = attempt
	ns.UseBagItem(c.bag, c.slot)
	local function Check()
		if attempt ~= mine or mine.opened then return end
		if casting then return C_Timer.After(0.5, Check) end -- (some take a cast to open)
		-- No loot window: it didn't open (can't be opened yet, or something else)
		attempt = nil
		local f = fails[mine.id] or { count = 0 }
		f.count, f.at = f.count + 1, GetTime()
		fails[mine.id] = f
		if f.count >= MAX_FAILS then
			ns.Log("Didn't open %s (no loot window): not trying it again this session", mine.text)
		else
			ns.Log("Didn't open %s (no loot window): trying again in %d seconds", mine.text, RETRY_AFTER)
		end
	end
	C_Timer.After(LOOT_WAIT, Check)
	return true
end

local function OpenSoon(delay)
	if not Enabled() or ns.db.openNeedsClick then return end
	C_Timer.After(delay, function()
		if not ns.db.openNeedsClick then OpenOne(false) end
	end)
end

-- /bb open: opens one now (typing a command counts as a key press), or says
-- why not. Tries again items that didn't open earlier.
function ns.OpenNow()
	local db = ns.db
	if not db.enabled then return ns.Print("Bag Bouncer is turned off.") end
	local why = Busy()
	if why then return ns.Print("Can't open containers right now: %s.", BUSY_TEXT[why] or why) end
	wipe(fails)
	wipe(notContainer)
	local list = Containers()
	if #list == 0 then
		return ns.Print("Nothing in your bags to open. (Locked boxes, and items on your always-destroy or send-to-bank list, are never opened.)")
	end
	if db.dryRun then
		wipe(dryReported)
		return DryRun(list)
	end
	OpenOne(true, true)
	if not db.autoOpen then
		ns.Print("Opening containers by itself is off: turn it on in the options (/bb) to have them opened after looting.")
	elseif db.openNeedsClick then
		ns.Print("The game only lets Bag Bouncer open containers right after a key press, so it opens one each time you open your bags.")
	end
end

-- You opened your bags (a key press or click: the game allows opening then)
local function OnBagsOpened()
	if not Enabled() or attempt then return end
	OpenOne(true)
end

-- The game blocked the open: it only allows it right after a key press or
-- click (or not at all)
local function OnBlocked(addon, func)
	if addon ~= ADDON or not attempt then return end
	if type(func) == "string" and not func:find("UseContainerItem", 1, true) then return end
	local was = attempt
	attempt = nil
	ns.Log("Opening %s was blocked by the game (%s)", was.text, tostring(func))
	if was.fromClick then
		ns.db.autoOpen = false
		ns.Print("The game doesn't let addons open containers, so opening them is turned off.")
	elseif not ns.db.openNeedsClick then
		ns.db.openNeedsClick = true
		ns.Print("The game only lets Bag Bouncer open containers right after you press a key or click: "
			.. "from now on it opens one each time you open your bags.")
	end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Hooks the game's bag-opening functions (also catches bag addons that
-- replace them, since this runs once every addon has loaded)
local function HookBags()
	local seen = {}
	for _, name in ipairs({ "ToggleAllBags", "OpenAllBags", "ToggleBackpack", "OpenBackpack", "ToggleBag", "OpenBag" }) do
		local fn = _G[name]
		if type(fn) == "function" and not seen[fn] then
			seen[fn] = true
			hooksecurefunc(name, OnBagsOpened)
		end
	end
end

-- Interaction windows where a right-click does something else
local WINDOW_EVENTS = {
	MERCHANT_SHOW = "merchant", MERCHANT_CLOSED = "merchant",
	MAIL_SHOW = "mail", MAIL_CLOSED = "mail",
	TRADE_SHOW = "trade", TRADE_CLOSED = "trade",
	AUCTION_HOUSE_SHOW = "auction", AUCTION_HOUSE_CLOSED = "auction",
	GUILDBANKFRAME_OPENED = "guildbank", GUILDBANKFRAME_CLOSED = "guildbank",
}
local OPENS = {
	MERCHANT_SHOW = true, MAIL_SHOW = true, TRADE_SHOW = true, AUCTION_HOUSE_SHOW = true, GUILDBANKFRAME_OPENED = true,
}
local CAST_START = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }
local CAST_END = {
	UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_INTERRUPTED = true,
	UNIT_SPELLCAST_CHANNEL_STOP = true,
}

local f = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED", "ADDON_ACTION_BLOCKED",
	"PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
	pcall(f.RegisterEvent, f, event)
end
for event in pairs(WINDOW_EVENTS) do pcall(f.RegisterEvent, f, event) end
for event in pairs(CAST_START) do pcall(f.RegisterUnitEvent, f, event, "player") end
for event in pairs(CAST_END) do pcall(f.RegisterUnitEvent, f, event, "player") end

f:SetScript("OnEvent", function(_, event, arg, arg2)
	if event == "LOOT_READY" or event == "LOOT_OPENED" then
		lootOpen = true
		if attempt then attempt.opened = true end
	elseif event == "LOOT_CLOSED" then
		lootOpen = false
		local mine = attempt and attempt.opened
		if mine then fails[attempt.id] = nil end
		attempt = nil
		OpenSoon(mine and NEXT_DELAY or AFTER_LOOT)
	elseif event == "PLAYER_LOGIN" then
		HookBags()
	elseif event == "PLAYER_ENTERING_WORLD" then
		wipe(windows)
		casting = false
	elseif event == "ADDON_ACTION_BLOCKED" then
		OnBlocked(arg, arg2)
	elseif WINDOW_EVENTS[event] then
		windows[WINDOW_EVENTS[event]] = OPENS[event] or nil
	elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
		windows["npc" .. tostring(arg)] = true
	elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
		windows["npc" .. tostring(arg)] = nil
	elseif CAST_START[event] then
		casting = true
	elseif CAST_END[event] then
		casting = false
	end
end)

