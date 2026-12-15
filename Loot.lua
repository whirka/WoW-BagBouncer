-- Bag Bouncer: looting.
--
-- To decide what's picked up, Bag Bouncer does the auto looting itself: while
-- it's on, the game's Auto Loot setting (CVar autoLootDefault) is kept off and
-- the player's choice lives in Bag Bouncer's settings. At logout the game's
-- setting is put back to the player's choice, so removing the addon leaves
-- Auto Loot as the player had it.
--
-- When the bags have plenty of room every item is looted at once. When they're
-- nearly full, items are handled one at a time, each waiting for the last, so
-- exchanges and skinning mode can make room as they go.

local _, ns = ...
local Rules = ns.Rules

local STEP_TIMEOUT = 1.0 -- seconds to wait for a looted slot to clear
local LOOT_SLOT_ITEM = Enum and Enum.LootSlotType and Enum.LootSlotType.Item or LOOT_SLOT_ITEM or 1

-- The game's Auto Loot setting ---------------------------------------------------

local function ApplyAutoLootCVar()
	local db = ns.db
	if db.autoLoot == nil then db.autoLoot = GetCVar("autoLootDefault") == "1" end
	if db.enabled then
		if GetCVar("autoLootDefault") ~= "0" then SetCVar("autoLootDefault", "0") end
	else
		SetCVar("autoLootDefault", db.autoLoot and "1" or "0")
	end
end
ns.ApplyAutoLootCVar = ApplyAutoLootCVar

-- If the game's Auto Loot gets turned on while Bag Bouncer runs (its checkbox
-- in the game's options, or another addon), the game would loot everything
-- itself and skip the rules. Take it as "turn on auto loot": switch on Bag
-- Bouncer's own, and turn the game's back off.
local loggingOut = false
local AUTO_LOOT_CVARS = { autoLootDefault = true, AUTO_LOOT_DEFAULT_TEXT = true } -- (older clients send the second)

local function OnCVarChanged(name, value)
	local db = ns.db
	if loggingOut or not (db and db.enabled) or not AUTO_LOOT_CVARS[name] then return end
	if tostring(value) ~= "1" then return end -- (turning it off includes Bag Bouncer's own change)
	-- After this frame: not inside the game's own settings code
	C_Timer.After(0, function()
		if loggingOut or not db.enabled or GetCVar("autoLootDefault") ~= "1" then return end
		local wasOn = db.autoLoot
		db.autoLoot = true
		SetCVar("autoLootDefault", "0")
		if not wasOn then
			ns.Print("Auto loot is now on in Bag Bouncer. While Bag Bouncer runs it does the auto looting, so the game's own Auto Loot option stays off.")
		end
		if ns.RefreshOptions then ns.RefreshOptions() end
	end)
end

-- A loot session (one loot window) ------------------------------------------------

local session -- { closed, todo = { slot indices }, left = { [slot] = true } }

local function Describe(slot)
	local link = GetLootSlotLink(slot)
	if not link then return nil end
	local _, _, count, _, quality, locked = GetLootSlotInfo(slot)
	local info = ns.ItemInfo(link)
	info.quality = info.quality or quality
	info.count = count or 1
	info.value = Rules.Value(info)
	return info, locked
end

local LOOT_SLOT_NONE = Enum and Enum.LootSlotType and Enum.LootSlotType.None or LOOT_SLOT_NONE or 0

local function IsItemSlot(slot)
	if GetLootSlotType then return GetLootSlotType(slot) == LOOT_SLOT_ITEM end
	return GetLootSlotLink(slot) ~= nil
end

-- Whether a loot slot still holds something
local function Filled(slot)
	if GetLootSlotType then return GetLootSlotType(slot) ~= LOOT_SLOT_NONE end
	return GetLootSlotLink(slot) ~= nil
end

-- For Sparkles.lua: the open loot window's slots
ns.LootSlots = {
	Filled = Filled,
	IsItem = IsItemSlot,
	Describe = Describe,
	-- Whether Bag Bouncer left this slot on purpose in this window
	LeftOnPurpose = function(slot) return session ~= nil and session.left[slot] == true end,
}

local function NoteLootState()
	if ns.NoteLootState then ns.NoteLootState() end
end

-- Skinnable corpses -------------------------------------------------------------
-- A corpse that can be skinned (or gathered with herbalism, mining or
-- engineering) says so in its tooltip. Its tooltip can only be read while it's
-- the target, mouseover or gamepad interact target, so creatures seen with
-- that line are remembered (db.skinnableNPCs) for the times it can't be read.

-- Only corpses for skinning: ones gathered with herbalism, mining or
-- engineering need those professions instead
local SKIN_LINES = { "UNIT_SKINNABLE_LEATHER" }
local CORPSE_UNITS = { "target", "mouseover", "softinteract", "softenemy" }
local markers, unitTip

local function Markers()
	if markers then return markers end
	markers = {}
	for _, name in ipairs(SKIN_LINES) do
		if type(_G[name]) == "string" then table.insert(markers, _G[name]) end
	end
	if #markers == 0 then markers = { "Skinnable" } end
	return markers
end

-- Some values are secret on this client: testing one errors, so drop them
local function Plain(v)
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end

local function UnitLines(unit)
	local lines = {}
	if C_TooltipInfo and C_TooltipInfo.GetUnit then
		local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
		if not (ok and data and data.lines) then return nil end
		for _, l in ipairs(data.lines) do
			local text = Plain(l.leftText)
			if type(text) == "string" then table.insert(lines, text) end
		end
		return lines
	end
	unitTip = unitTip or CreateFrame("GameTooltip", "BagBouncerUnitTip", nil, "GameTooltipTemplate")
	unitTip:SetOwner(WorldFrame, "ANCHOR_NONE")
	unitTip:ClearLines()
	unitTip:SetUnit(unit)
	for i = 1, unitTip:NumLines() or 0 do
		local fs = _G["BagBouncerUnitTipTextLeft" .. i]
		local text = fs and Plain(fs:GetText())
		if type(text) == "string" then table.insert(lines, text) end
	end
	return lines
end

-- Looks at a unit: if it's a skinnable corpse, remembers its creature.
-- Returns its GUID and whether it's skinnable (nil if it couldn't tell).
local function Learn(unit)
	local ok, guid = pcall(UnitGUID, unit)
	guid = ok and Plain(guid)
	if type(guid) ~= "string" then return nil end
	local lines = UnitLines(unit)
	if not lines then return guid, nil end
	local skinnable = Rules.HasSkinnableLine(lines, Markers())
	local npc = Rules.NpcID(guid)
	if skinnable and npc then ns.db.skinnableNPCs[npc] = true end
	return guid, skinnable
end

local function CorpseSkinnable(guid)
	guid = Plain(guid)
	if type(guid) ~= "string" then return false end
	for _, unit in ipairs(CORPSE_UNITS) do
		local unitGuid, skinnable = Learn(unit)
		if unitGuid == guid and skinnable then return true end
	end
	local npc = Rules.NpcID(guid)
	return npc ~= nil and ns.db.skinnableNPCs[npc] == true
end

-- Whether a loot slot's item came from a corpse that can be skinned
local function SlotSkinnable(slot)
	if not GetLootSourceInfo then return false end
	local sources = { GetLootSourceInfo(slot) } -- guid, count, guid, count...
	for i = 1, #sources, 2 do
		if CorpseSkinnable(sources[i]) then return true end
	end
	return false
end

-- Whether this character can skin: the profession and a knife in the bags.
-- Says once a session what's missing, when skinning mode would have helped.
local toldMissing = false
local function CanSkin()
	local missing
	if not ns.KnowsSkinning() then missing = "you don't have the Skinning profession"
	elseif not ns.HasSkinningKnife() then missing = "there's no skinning knife in your bags" end
	if missing and not toldMissing then
		toldMissing = true
		ns.Print("Skinning mode is on, but %s, so corpses are looted as usual.", missing)
	end
	return missing == nil
end

local function Context(info, slot, free)
	local db = ns.db
	free = free or ns.FreeSlots()
	local skinning, skinnable = false, false
	if db.skinningMode and free <= 1 then
		skinnable = SlotSkinnable(slot)
		if skinnable then skinning = Rules.SkinningActive(true, free, CanSkin()) end
	end
	local mayMakeRoom = Rules.MayMakeRoom(db.skinningMode, skinnable, session and session.declined)
	return {
		neverLoot = Rules.NeverLoot(info.id, db),
		onSellList = Rules.OnSellList(info.id, db),
		neverPickUpTrash = db.neverPickUpTrash,
		exchange = db.exchangeTrash and mayMakeRoom,
		skinning = skinning and mayMakeRoom,
		room = free > 0 or ns.StackRoom(info.id, info.count, info.maxStack)
			or (info.isCraftingReagent and ns.ReagentBagFreeSlot() ~= nil), -- (the game puts reagents there itself)
	}
end

-- What to do with a corpse's item: verdict, why, ctx, action
local function Decide(info, slot, free)
	local verdict, why = Rules.Classify(info, ns.db)
	local ctx = Context(info, slot, free)
	if ctx.neverLoot then why = "on your never-loot list" end
	return verdict, why, ctx, Rules.LootAction(verdict, ctx)
end

-- Calls done() once the loot slot is empty, or after a timeout
local waiters = {}
local function WaitCleared(slot, done)
	local finished = false
	local function finish()
		if finished then return end
		finished = true
		waiters[slot] = nil
		done()
	end
	waiters[slot] = finish
	C_Timer.After(STEP_TIMEOUT, finish)
end

-- Calls fn(bag, slot) once the item is in the bags (or fn() if it never shows)
local function WhenInBags(id, fn, tries)
	tries = tries or 10
	local bag, slot = ns.FindBagItem(id)
	if bag or tries <= 0 then return fn(bag, slot) end
	C_Timer.After(0.1, function() WhenInBags(id, fn, tries - 1) end)
end

-- After a destroy that didn't happen (the player said no, or put it back),
-- this loot window asks no more
local function NoteRefused(ok)
	if not ok and session then session.declined = true end
end

-- Loots a slot, then destroys what it looted
local function LootAndDestroy(slot, info, reason, done)
	ns.QuietNextLoot(info.id)
	LootSlot(slot)
	WaitCleared(slot, function()
		WhenInBags(info.id, function(bag, bagSlot)
			if not bag then return done() end
			local bagInfo = ns.DescribeBagItem(bag, bagSlot)
			-- Only destroy what the rules still allow (a stack may hold more of it)
			if Rules.Classify(bagInfo, ns.db) == "keep" then return done() end
			local function onDone(ok)
				NoteRefused(ok)
				done()
			end
			if not ns.RequestDestroy({ bag = bag, slot = bagSlot, info = bagInfo, reason = reason, onDone = onDone }) then
				done()
			end
		end)
	end)
end

-- Destroys the cheapest trash in the bags, then calls then_(ok)
local function DestroyCheapest(reason, opts, then_)
	local cheapest = ns.BagTrash()[1]
	if not cheapest then return then_(false) end
	local queued = ns.RequestDestroy({
		bag = cheapest.bag, slot = cheapest.slot, info = cheapest.info, reason = reason,
		quiet = opts.quiet, forItem = opts.forItem,
		onDone = function(ok)
			NoteRefused(ok)
			then_(ok)
		end,
	})
	if not queued then then_(false) end
end

-- One item on the corpse, handled with up-to-date room in the bags
local function HandleSlot(slot, done)
	if not Filled(slot) then return done() end
	if not IsItemSlot(slot) then
		LootSlot(slot)
		return WaitCleared(slot, done)
	end
	local info, locked = Describe(slot)
	if not info or locked then return done() end
	local verdict, why, ctx, action = Decide(info, slot)

	-- No room: first try moving a reagent to the reagent bag, then look again
	if not ctx.room and action ~= "leave" and session and not session.noReagentMove then
		return ns.MoveOneReagent(function(ok)
			if not ok and session then session.noReagentMove = true end
			HandleSlot(slot, done)
		end)
	end
	ns.Log("Loot %s: %s (%s) -> %s", ns.ItemText(info), verdict, why, action)

	if action == "loot" then
		LootSlot(slot)
		return WaitCleared(slot, done)
	elseif action == "leave" then
		session.left[slot] = true
		return done()
	elseif action == "makeRoom" then
		-- Something to keep, but the bags are full: the cheapest trash goes
		return DestroyCheapest("making room for " .. ns.ItemText(info), { forItem = info }, function(ok)
			if not ok then
				if not (session and session.declined) and not ns.BagTrash()[1] then ns.Print("Your bags are full and there's no trash in them to make room for %s.", ns.ItemText(info)) end
				return done()
			end
			LootSlot(slot)
			WaitCleared(slot, done)
		end)
	elseif action == "lootAndDestroy" then
		local reason = verdict == "destroy" and why or "skinning mode: clearing the corpse"
		if ctx.room then return LootAndDestroy(slot, info, reason, done) end
		-- No room at all: open one slot by destroying the cheapest trash in the bags
		return DestroyCheapest("skinning mode: making room to clear the corpse", { forItem = info }, function(ok)
			if ok then return LootAndDestroy(slot, info, reason, done) end
			ns.Print("Your bags are full and there's no trash in them to make room.")
			done()
		end)
	elseif action == "exchange" then
		local cheapest = ns.BagTrash()[1]
		if Rules.ShouldExchange(info.value, cheapest) then
			return DestroyCheapest("exchanged for " .. ns.ItemText(info), { quiet = true, forItem = info }, function(ok)
				if not ok then return done() end
				ns.QuietNextLoot(info.id)
				LootSlot(slot)
				ns.Toast("exchanged", info, info.count, "replaced " .. (cheapest.info.name or ns.ItemText(cheapest.info)))
				ns.Print("Exchanged %s for %s.", ns.ItemText(cheapest.info), ns.ItemText(info))
				WaitCleared(slot, done)
			end)
		end
		if ctx.skinning then
			-- Not worth keeping over the bag's trash, but the corpse still has to be cleared
			return DestroyCheapest("skinning mode: making room to clear the corpse", { forItem = info }, function(ok)
				if ok then return LootAndDestroy(slot, info, "skinning mode: clearing the corpse", done) end
				done()
			end)
		end
		session.left[slot] = true
		return done()
	end
	done()
end

-- Dry run: say what would happen, then loot as the game would
local function DryRun(numItems)
	for slot = 1, numItems do
		if IsItemSlot(slot) then
			local info, locked = Describe(slot)
			if info and not locked then
				local verdict, why, _, action = Decide(info, slot)
				local text
				if action == "leave" then text = "would leave on the corpse (" .. why .. ")"
				elseif action == "lootAndDestroy" then text = "would loot, then destroy (" .. (verdict == "destroy" and why or "skinning mode") .. ")"
				elseif action == "exchange" then
					text = Rules.ShouldExchange(info.value, ns.BagTrash()[1]) and "would exchange for cheaper trash in your bags"
						or "would leave: not worth more than the trash in your bags"
				end
				if text then
					ns.Toast("dryrun", info, info.count, text)
					ns.Log("Dry run: %s %s", ns.ItemText(info), text)
				end
			end
		end
		LootSlot(slot)
	end
end

-- Closes the loot window if only what was left on purpose remains (what's
-- still there for other reasons, such as full bags, stays for the player)
-- "Hide the loot window": the game's loot window is made see-through, not
-- hidden. Calling Hide on the game's frames from addon code taints them, and
-- with the Gamepad UI on that ends in blocked protected calls.
local function SetLootWindowHidden(hidden)
	if LootFrame and LootFrame.SetAlpha then LootFrame:SetAlpha(hidden and 0 or 1) end
end

-- Closes the loot window if only what was left on purpose remains. What's
-- still there for other reasons (full bags, a roll) stays for the player, and
-- the window shows again if it was hidden.
local function CloseIfOnlyLeft()
	if not session or session.closed then return end
	NoteLootState()
	for slot = 1, GetNumLootItems() do
		if Filled(slot) and not session.left[slot] then
			SetLootWindowHidden(false)
			return
		end
	end
	CloseLoot()
end

local function Finish()
	ns.looting = false
	NoteLootState()
	C_Timer.After(0.6, CloseIfOnlyLeft)
end

local function Next()
	if not session or session.closed then
		ns.looting = false
		return
	end
	local slot = table.remove(session.todo, 1)
	if not slot then return Finish() end
	HandleSlot(slot, function() C_Timer.After(0.05, Next) end)
end

local function OnLootReady()
	local db = ns.db
	if session or not (db and db.enabled) then return end
	local auto = db.autoLoot
	if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then auto = not auto end
	if not auto then return end -- the player loots by hand; the toasts still show

	local numItems = GetNumLootItems()
	session = { todo = {}, left = {} }
	if db.hideLootWindow then SetLootWindowHidden(true) end
	if db.dryRun then
		DryRun(numItems)
		return Finish()
	end
	ns.looting = true

	local free = ns.FreeSlots()
	if free > numItems + 1 then
		-- Fast path: everything fits (and skinning mode isn't needed), so
		-- each item is only looted or left, all at once
		for slot = 1, numItems do
			local info, locked
			if IsItemSlot(slot) then info, locked = Describe(slot) end
			if not info then
				LootSlot(slot)
			elseif not locked then
				if select(4, Decide(info, slot, free)) == "loot" then LootSlot(slot)
				else session.left[slot] = true end
			end
		end
		return Finish()
	end

	-- Bags nearly full: one at a time, kept items first, so trash never takes
	-- the room a kept item needed
	ns.looting = true
	local rest = {}
	for slot = 1, numItems do
		local info = IsItemSlot(slot) and Describe(slot)
		if not info or Rules.Classify(info, db) == "keep" then table.insert(session.todo, slot)
		else table.insert(rest, slot) end
	end
	for _, slot in ipairs(rest) do table.insert(session.todo, slot) end
	Next()
end

local f = CreateFrame("Frame")
f:RegisterEvent("LOOT_READY")
f:RegisterEvent("LOOT_SLOT_CLEARED")
f:RegisterEvent("LOOT_CLOSED")
f:RegisterEvent("PLAYER_LOGOUT")
f:RegisterEvent("CVAR_UPDATE")
-- Corpses you target, point at or face (gamepad) teach skinning mode which
-- creatures can be skinned
local LEARN_FROM = {
	PLAYER_TARGET_CHANGED = "target",
	UPDATE_MOUSEOVER_UNIT = "mouseover",
	PLAYER_SOFT_INTERACT_CHANGED = "softinteract",
}
for event in pairs(LEARN_FROM) do pcall(f.RegisterEvent, f, event) end -- (not every client has them all)

local function LearnIfCorpse(unit)
	if not (ns.db and ns.db.skinningMode) then return end
	local ok, dead = pcall(UnitIsDead, unit)
	if ok and Plain(dead) == true then Learn(unit) end
end

f:SetScript("OnEvent", function(_, event, arg, arg2)
	if LEARN_FROM[event] then
		LearnIfCorpse(LEARN_FROM[event])
	elseif event == "LOOT_READY" then
		OnLootReady()
	elseif event == "LOOT_SLOT_CLEARED" then
		if waiters[arg] then waiters[arg]() end
	elseif event == "LOOT_CLOSED" then
		SetLootWindowHidden(false)
		if session then session.closed = true end
		session = nil
		ns.looting = false
		for _, finish in pairs(waiters) do finish() end
	elseif event == "CVAR_UPDATE" then
		OnCVarChanged(arg, arg2)
	elseif event == "PLAYER_LOGOUT" then
		-- Leave the game's Auto Loot as the player chose it
		loggingOut = true
		if ns.db and ns.db.autoLoot ~= nil then SetCVar("autoLootDefault", ns.db.autoLoot and "1" or "0") end
	end
end)

ns.OnLoad(ApplyAutoLootCVar)
