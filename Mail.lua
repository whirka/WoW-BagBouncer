-- Bag Bouncer: takes money and items from the mailbox when it opens (with the
-- option on). One thing at a time, waiting a moment between each, and stops
-- when the mailbox closes or the bags are full. Never touches mail with cash
-- on delivery (that would pay for it). Hold Shift while opening the mailbox to
-- skip it once.

local _, ns = ...
local Rules = ns.Rules

local STEP = 0.45
local MAX_STEPS = 400 -- (a safety stop, in case something keeps coming back)
local MAX_ATTACHMENTS = ATTACHMENTS_MAX_RECEIVE or 16

local MAILBOX = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo

local atMailbox = false
local running = false
local doneThisVisit = false
local blocked = false

-- Whether an item with these details fits in the bags
local function Fits(info, count)
	if ns.FreeSlots() > 0 then return true end
	if ns.StackRoom(info.id, count, info.maxStack) then return true end
	return info.isCraftingReagent and ns.ReagentBagFreeSlot() ~= nil
end

-- The next thing to take, scanning from the last mail (taking can remove a
-- mail, which moves the ones after it): "money", i or "item", i, a, or nil.
-- skip: [i .. ":" .. a] = true for things that wouldn't come out.
local function NextThing(skip)
	for i = GetInboxNumItems(), 1, -1 do
		local _, _, _, _, money, cod, _, hasItem = GetInboxHeaderInfo(i)
		if not (cod and cod > 0) then
			if money and money > 0 and not skip[i .. ":money"] then return "money", i end
			if hasItem then
				for a = 1, MAX_ATTACHMENTS do
					if GetInboxItem(i, a) and not skip[i .. ":" .. a] then return "item", i, a end
				end
			end
		end
	end
	return nil
end

local function TakeAll()
	if running or doneThisVisit then return end
	local db = ns.db
	if not (db and db.enabled and db.autoMail and atMailbox) then return end
	doneThisVisit = true
	if IsShiftKeyDown() then return ns.Log("Mailbox: Shift held, not taking anything") end
	if db.dryRun then
		local items, money = 0, 0
		for i = 1, GetInboxNumItems() do
			local _, _, _, _, m, cod, _, hasItem = GetInboxHeaderInfo(i)
			if not (cod and cod > 0) then
				money = money + (m or 0)
				if hasItem then
					for a = 1, MAX_ATTACHMENTS do if GetInboxItem(i, a) then items = items + 1 end end
				end
			end
		end
		if items > 0 or money > 0 then
			ns.Print("Dry run: would take %d item(s) and %s from the mailbox.", items, Rules.MoneyText(money))
		end
		return
	end

	running, blocked = true, false
	local took, money, steps = 0, 0, 0
	local skip, last, same = {}, nil, 0
	local function Stop(why)
		running = false
		if why then ns.Log("Mailbox: stopped: %s", why) end
		if took > 0 or money > 0 then
			ns.Print("Took %d item(s)%s from the mailbox.", took, money > 0 and (" and " .. Rules.MoneyText(money)) or "")
		end
		if blocked then ns.Print("The game didn't let Bag Bouncer take mail. Take the rest by hand.") end
		local shown, total = GetInboxNumItems()
		if total and shown and total > shown then
			ns.Print("%d more mail(s) are waiting: close the mailbox and open it again in a minute.", total - shown)
		end
	end
	local function Step()
		if not atMailbox then return Stop("the mailbox closed") end
		if blocked then return Stop("blocked by the game") end
		steps = steps + 1
		if steps > MAX_STEPS then return Stop("too many steps") end
		local kind, i, a = NextThing(skip)
		if not kind then return Stop() end
		-- The same thing three times in a row: it won't come out; move on
		local key = i .. ":" .. (a or "money")
		if key == last then same = same + 1 else last, same = key, 0 end
		if same >= 3 then
			skip[key] = true
			return Step()
		end
		if kind == "money" then
			local _, _, _, _, m = GetInboxHeaderInfo(i)
			TakeInboxMoney(i)
			if same == 0 then money = money + (m or 0) end
		else
			local _, itemID, _, count = GetInboxItem(i, a)
			local link = GetInboxItemLink and GetInboxItemLink(i, a)
			local info = ns.ItemInfo(link or itemID)
			info.id = info.id or itemID
			if not Fits(info, count or 1) then
				ns.Print("Your bags are full: the rest stays in the mailbox.")
				return Stop("bags full")
			end
			ns.QuietNextLoot(info.id) -- (in case the game also says "you receive", which would toast it twice)
			TakeInboxItem(i, a)
			if same == 0 then
				took = took + 1
				ns.Toast("looted", info, count or 1, "from the mailbox")
			end
		end
		C_Timer.After(STEP, Step)
	end
	Step()
end

local function Opened()
	if atMailbox then return end
	atMailbox, doneThisVisit = true, false
end

local function Closed()
	atMailbox = false
end

local f = CreateFrame("Frame")
f:RegisterEvent("MAIL_SHOW")
f:RegisterEvent("MAIL_CLOSED")
f:RegisterEvent("MAIL_INBOX_UPDATE")
f:RegisterEvent("ADDON_ACTION_BLOCKED")
pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_SHOW")
pcall(f.RegisterEvent, f, "PLAYER_INTERACTION_MANAGER_FRAME_HIDE")
f:SetScript("OnEvent", function(_, event, arg)
	if event == "MAIL_SHOW" then
		Opened()
	elseif event == "MAIL_CLOSED" then
		Closed()
	elseif event == "MAIL_INBOX_UPDATE" then
		-- The inbox has arrived: start a moment later (once a visit)
		if atMailbox and not running and not doneThisVisit then C_Timer.After(0.3, TakeAll) end
	elseif event == "ADDON_ACTION_BLOCKED" then
		if running and arg == "BagBouncer" then blocked = true end
	elseif MAILBOX and arg == MAILBOX then
		if event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then Opened() else Closed() end
	end
end)
