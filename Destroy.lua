-- Bag Bouncer: destroying items, one at a time, with every safeguard.
--
-- Addons can't destroy items on this client: DeleteCursorItem is protected
-- (ADDON_ACTION_BLOCKED, 2026-12-03). So a destroy is a hand-off: Bag
-- Bouncer puts the item on the cursor, the player clicks the ground, and the
-- game asks its own "Destroy?" question. Bag Bouncer never calls
-- DeleteCursorItem.
--
-- A destroy is a request (bag, slot, item, reason). Before the item is picked
-- up it must still be in that slot and nothing else may be on the cursor.
-- Bag Bouncer asks first when the settings say so (and always for quest items
-- and items of a protected quality); otherwise it picks the item up straight
-- away, but never in combat. In dry run nothing is picked up: it's only
-- reported.

local _, ns = ...
local Rules = ns.Rules

local HANDOFF_TIMEOUT = 20 -- seconds the item waits on the cursor before going back
local PROMPT_TIMEOUT = 60 -- longer once the game's "Destroy?" question is up
local POLL = 0.25

local queue = {}
local current -- the request being handled
local declined = {} -- [item id] = true: the player said no (or put it back) this session
local reported = {} -- [item id] = true: a dry-run bag scan already said so
local autoTimes = {} -- when recent hand-offs that didn't ask happened (GetTime)
local capWarned = false -- the player has been told the cap was reached
local promptShown = false -- the game's "Destroy?" question is up

local function Same(req)
	local item = ns.BagItem(req.bag, req.slot)
	return item and item.id == req.info.id and not item.locked
end

local function Queued(bag, slot)
	if current and current.bag == bag and current.slot == slot then return true end
	for _, r in ipairs(queue) do
		if r.bag == bag and r.slot == slot then return true end
	end
	return false
end

-- How many of an item the bags hold
local function CountInBags(id)
	local n = 0
	ns.EachBagItem(function(_, _, item)
		if item.id == id then n = n + (item.count or 1) end
	end)
	return n
end

local function OnCursor(id)
	local kind, cursorID = GetCursorInfo()
	return kind == "item" and cursorID == id
end

-- Puts the item on the cursor and waits for the player to destroy it (click
-- the ground, then yes to the game's question) or put it back.
-- Calls done(true), or done(false, why).
local function HandOff(req, done)
	if ns.db.dryRun then return done(false, "dry run is on") end -- (also checked when queued; this is the last line of defence)
	if not Same(req) then return done(false, "it's no longer where it was") end
	if GetCursorInfo() then return done(false, "something else is on the cursor") end
	local id = req.info.id
	local before = CountInBags(id)
	ns.PickupBagItem(req.bag, req.slot)
	if not OnCursor(id) then
		ClearCursor()
		return done(false, "it couldn't be picked up")
	end
	promptShown = false
	ns.Toast("warning", req.info, req.info.count, "click the ground to destroy it")
	ns.Print("To destroy %s, click the ground and say yes to the game's question. To keep it, click an empty bag slot.",
		ns.ItemText(req.info))
	local waited = 0
	local function Poll()
		-- Destroyed once the bags hold fewer of it
		if CountInBags(id) < before then return done(true) end
		-- Still under way: on the cursor, or (while the game's "Destroy?"
		-- question is up, and until the server answers) locked in its slot
		local onCursor = OnCursor(id)
		local item = ns.BagItem(req.bag, req.slot)
		local pending = onCursor or (item and item.id == id and item.locked)
		if not pending then return done(false, "you put it back") end
		waited = waited + POLL
		local limit = (promptShown or not onCursor) and PROMPT_TIMEOUT or HANDOFF_TIMEOUT
		if waited < limit then return C_Timer.After(POLL, Poll) end
		if onCursor then ClearCursor() end -- puts it back
		done(false, "nothing was done with it in time, so it went back in your bags")
	end
	C_Timer.After(POLL, Poll)
end

local Process

local function Finish(req, ok, why)
	current = nil
	if ok then
		ns.Log("Destroyed %s x%d (%s)", ns.ItemText(req.info), req.info.count or 1, req.reason)
		if not req.quiet then ns.Toast("destroyed", req.info, req.info.count, req.reason) end
	elseif why then
		declined[req.info.id] = true -- (so the bag scan doesn't offer it again this session)
		ns.Print("Didn't destroy %s: %s.", ns.ItemText(req.info), why)
	end
	if req.onDone then req.onDone(ok) end
	C_Timer.After(0.05, Process)
end

-- Asks with Bag Bouncer's own dialog (Dialog.lua), not the game's: the
-- game's dialogs break under the Gamepad UI when an addon shows them
local function Ask(req)
	local text = ns.ItemText(req.info)
	if (req.info.count or 1) > 1 then text = text .. " x" .. req.info.count end
	local question
	if req.forItem then
		question = ("Destroy %s to make room for %s?"):format(text, ns.ItemText(req.forItem))
	else
		question = ("Destroy %s?\n\n|cffaaaaaa(%s)|r"):format(text, req.reason or "")
	end
	ns.Confirm({
		text = question .. "\n\n\"Pick up\" puts it on your cursor: click the ground, then say yes to the game's question.",
		data = req,
		buttons = {
			{ label = "Pick up " .. (req.info.name or "item"), fn = function()
				HandOff(req, function(ok, why) Finish(req, ok, why) end)
			end },
			{ label = NO or "No", fn = function()
				declined[req.info.id] = true
				Finish(req, false)
			end },
		},
	})
end

Process = function()
	if current then return end
	if InCombatLockdown and InCombatLockdown() then return end -- (an item on the cursor mid-fight gets in the way; PLAYER_REGEN_ENABLED resumes)
	current = table.remove(queue, 1)
	if not current then return end
	local req = current
	if not Same(req) then return Finish(req, false) end -- moved or gone: nothing to do
	if req.ask or Rules.MustConfirm(req.info, ns.db) then return Ask(req) end
	local limit = ns.db.maxAutoDestroysPerMinute
	if Rules.OverLimit(autoTimes, GetTime(), limit, 60) then
		if not capWarned then
			capWarned = true
			ns.Print("%d items were handed to you for destroying in the last minute without asking. To be safe, Bag Bouncer will ask before each one until a minute has passed.", limit)
		end
		return Ask(req)
	end
	capWarned = false
	table.insert(autoTimes, GetTime())
	HandOff(req, function(ok, why) Finish(req, ok, why) end)
end

-- Asks for an item in the bags to be destroyed.
-- req: bag, slot, info (from ns.DescribeBagItem), reason (shown to the player),
-- quiet (no toast), ask (always confirm), forItem (the item this makes room
-- for, named in the question), onDone(ok) (called once it's done
-- or refused; not called in dry run)
-- Returns false when nothing was queued (dry run, or already queued).
function ns.RequestDestroy(req)
	if ns.db.dryRun then
		ns.Toast("dryrun", req.info, req.info.count, "would destroy (" .. req.reason .. ")")
		ns.Log("Dry run: would destroy %s (%s)", ns.ItemText(req.info), req.reason)
		return false
	end
	if Queued(req.bag, req.slot) then return false end
	table.insert(queue, req)
	Process()
	return true
end

-- Whether the player turned down destroying this item this session
function ns.WasDeclined(id)
	return declined[id] == true
end

function ns.DestroyBusy()
	return current ~= nil or #queue > 0
end

-- Bag scan: always-destroy items and old quest items ---------------------------

function ns.ScanBags(manual)
	local db = ns.db
	if not (db and db.enabled) then return end
	if ns.looting and not manual then return end -- the loot code handles its own
	if current and not manual then return end -- (a hand-off is under way: the bags are in flux)
	local found = 0
	ns.EachBagItem(function(bag, slot, item)
		if item.locked or Queued(bag, slot) then return end
		if declined[item.id] and not manual then return end
		local info = ns.DescribeBagItem(bag, slot, item)
		local verdict, why = Rules.Classify(info, db)
		if verdict ~= "destroy" then return end
		found = found + 1
		if db.dryRun and reported[info.id] and not manual then return end
		reported[info.id] = true
		ns.RequestDestroy({ bag = bag, slot = slot, info = info, reason = why })
	end)
	if manual and found == 0 then ns.Print("Nothing in your bags needs destroying.") end
end

-- Bags change in bursts: scan once things settle
local scanPending = false
local function ScanSoon()
	if scanPending then return end
	scanPending = true
	C_Timer.After(1, function()
		scanPending = false
		ns.ScanBags()
	end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("QUEST_REMOVED")
f:RegisterEvent("QUEST_TURNED_IN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(f.RegisterEvent, f, "DELETE_ITEM_CONFIRM")
f:SetScript("OnEvent", function(_, event, isLogin, isReload)
	if event == "PLAYER_ENTERING_WORLD" then
		if isLogin or isReload then
			if ns.db and ns.db.enabled and ns.db.dryRun then
				ns.Print("Dry run is on: nothing is left behind or put on your cursor, you only see what would happen. "
					.. "When your rules look right, turn it off with /bb dryrun or in the options (/bb).")
			end
			-- Give the quest log time to load before any quest item counts as old
			C_Timer.After(8, function()
				ns.questLogReady = true
				ScanSoon()
			end)
		end
	elseif event == "DELETE_ITEM_CONFIRM" then
		promptShown = true
	elseif event == "PLAYER_REGEN_ENABLED" then
		Process()
	elseif event == "BAG_UPDATE_DELAYED" then
		ScanSoon()
	elseif ns.db and ns.db.destroyOldQuestItems then
		ScanSoon()
	end
end)
