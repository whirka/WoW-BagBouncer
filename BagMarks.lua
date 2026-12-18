-- Bag Bouncer: markers on the game's bag slots (Rules.BagMarks): a gold coin
-- and/or a gray veil on items auto sell will sell, and a check mark on quest
-- items for quests the player no longer has. Also Alt-click on a bag slot:
-- marks the item to sell at the next vendor (this character), or unmarks it.
-- `/bb mark` with no item does the same for the item under the cursor, or the
-- bag item whose tooltip shows (a controller's selection). And for
-- controllers: while the bags are open, one chosen pad button (db.markButton)
-- is borrowed through a priority override binding (the Gamepad UI holds every
-- pad key with its own; plain bindings never fire); held HOLD seconds, it
-- marks the selected item. Never in combat: cleared when combat starts.
--
-- The game's bag frames are only read and hooked (hooksecurefunc, HookScript),
-- never written to: each marker is Bag Bouncer's own frame, kept in a table
-- here, not as a field on the game's button. Other bag addons (Baganator,
-- Bagnon) aren't marked.

local _, ns = ...
local Rules = ns.Rules

local COIN = "Interface\\MoneyFrame\\UI-GoldIcon"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"

local overlays = setmetatable({}, { __mode = "k" }) -- [button] = our frame

local function Overlay(button)
	local o = overlays[button]
	if o then return o end
	o = CreateFrame("Frame", nil, button)
	o:SetAllPoints(button)
	o:SetFrameLevel(button:GetFrameLevel() + 2)
	o:EnableMouse(false)
	o.gray = o:CreateTexture(nil, "OVERLAY")
	o.gray:SetAllPoints(o)
	o.gray:SetColorTexture(0.1, 0.1, 0.1, 0.6)
	o.coin = o:CreateTexture(nil, "OVERLAY", nil, 2)
	o.coin:SetSize(14, 14)
	o.coin:SetPoint("TOPLEFT", 2, -2)
	o.coin:SetTexture(COIN)
	o.check = o:CreateTexture(nil, "OVERLAY", nil, 2)
	o.check:SetSize(16, 16)
	o.check:SetPoint("TOPRIGHT", -1, -1)
	o.check:SetTexture(CHECK)
	overlays[button] = o
	return o
end

local function Mark(button, bag, slot)
	local item = bag and slot and ns.BagItem(bag, slot)
	local info = item and ns.DescribeBagItem(bag, slot, item)
	local m = Rules.BagMarks(info, ns.db)
	if not (m.coin or m.gray or m.oldQuest) then
		if overlays[button] then overlays[button]:Hide() end
		return
	end
	local o = Overlay(button)
	o.coin:SetShown(m.coin)
	o.gray:SetShown(m.gray)
	o.check:SetShown(m.oldQuest)
	o:Show()
end

-- The game's bag windows that are open
local function OpenFrames()
	local frames = {}
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local f = _G["ContainerFrame" .. i]
		if f and f:IsShown() then table.insert(frames, f) end
	end
	if ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() then
		table.insert(frames, ContainerFrameCombinedBags)
	end
	return frames
end

-- Alt-click (left button, no other modifier) on a bag slot: toggle the item's
-- mark. Runs after the game's own click (a hook), which does nothing for Alt.
local clickHooked = setmetatable({}, { __mode = "k" })
local function OnBagClick(button, mouse)
	if mouse ~= "LeftButton" or not IsAltKeyDown() or IsShiftKeyDown() or IsControlKeyDown() then return end
	if not (ns.db and ns.db.enabled) or GetCursorInfo() then return end
	local bag = (button.GetBagID and button:GetBagID()) or (button:GetParent() and button:GetParent():GetID())
	local item = bag and ns.BagItem(bag, button:GetID())
	if item and item.id then ns.ToggleSellMark(item.id) end
end
local function HookClick(button)
	if clickHooked[button] then return end
	clickHooked[button] = true
	button:HookScript("OnClick", OnBagClick)
end

-- The bag item under the cursor, or else the bag item whose tooltip shows
local function FocusFrame()
	if GetMouseFoci then
		local foci = GetMouseFoci()
		return foci and foci[1]
	end
	return GetMouseFocus and GetMouseFocus()
end

local function HoveredBagItemID()
	local frame = FocusFrame()
	if frame and clickHooked[frame] then -- one of the bag slots
		local bag = (frame.GetBagID and frame:GetBagID()) or (frame:GetParent() and frame:GetParent():GetID())
		local item = bag and ns.BagItem(bag, frame:GetID())
		if item and item.id then return item.id end
	end
	if GameTooltip and GameTooltip:IsShown() then
		local _, link = GameTooltip:GetItem()
		local id = link and Rules.ItemID(link)
		if id and ns.FindBagItem(id) then return id end -- (only items in the bags)
	end
	return nil
end

function ns.MarkHovered()
	if not (ns.db and ns.db.enabled) then return ns.Print("Bag Bouncer is off.") end
	local ok, id = pcall(HoveredBagItemID)
	if not ok then ns.Log("Mark: %s", tostring(id)) end
	if not (ok and id) then return ns.Print("Point at an item in your bags (or select it with your controller) first.") end
	ns.ToggleSellMark(id)
end

-- The borrowed controller button -------------------------------------------------

local HOLD = 0.5
local markButton = CreateFrame("Button", "BagBouncerMarkButton", UIParent)
markButton:SetSize(1, 1)
markButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10) -- (off screen)
markButton:RegisterForClicks("AnyDown", "AnyUp")
local held, press = false, 0
markButton:SetScript("OnClick", function(_, _, down)
	if not down then
		held, press = false, press + 1
		return
	end
	if held then return end -- (a held button can repeat)
	held, press = true, press + 1
	local mine = press
	C_Timer.After(HOLD, function()
		if held and press == mine then ns.MarkHovered() end
	end)
end)

local boundKey -- the key borrowed right now, or nil

local function BagsOpen()
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local f = _G["ContainerFrame" .. i]
		if f and f:IsShown() then return true end
	end
	return ContainerFrameCombinedBags ~= nil and ContainerFrameCombinedBags:IsShown() == true
end

-- Borrow the button while the bags are open (and not in combat); give it back otherwise
local function UpdateBinding()
	if InCombatLockdown() then return end -- (cleared at combat start; redone after)
	local db = ns.db
	local key = db and db.enabled and db.markButton
	local ok, open = pcall(BagsOpen)
	local want = (key and key ~= "off" and Rules.MARK_BUTTONS[key] and ok and open) and key or nil
	if want == boundKey then return end
	ClearOverrideBindings(markButton)
	held = false
	if want then SetOverrideBindingClick(markButton, true, want, "BagBouncerMarkButton", "LeftButton") end
	boundKey = want
end
-- (a moment after the bags open, so the game's own bag controls are set up first)
function ns.UpdateMarkButton() C_Timer.After(0.1, UpdateBinding) end

local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		if boundKey then ClearOverrideBindings(markButton) end
		boundKey, held = nil, false
	else
		ns.UpdateMarkButton()
	end
end)

-- Calls fn(button, bag, slot) for each item slot in the open bag windows
local function EachButton(fn)
	for _, f in ipairs(OpenFrames()) do
		if f.EnumerateValidItems then
			local ok, iter, state, start = pcall(f.EnumerateValidItems, f)
			if ok and iter then
				for _, b in iter, state, start do
					local bag = (b.GetBagID and b:GetBagID()) or f:GetID()
					fn(b, bag, b:GetID())
				end
			end
		else
			local name = f:GetName()
			for j = 1, 40 do
				local b = name and _G[name .. "Item" .. j]
				if not b then break end
				if b:IsShown() then fn(b, f:GetID(), b:GetID()) end
			end
		end
	end
end

local function Refresh()
	if not ns.db then return end
	local seen = {}
	EachButton(function(button, bag, slot)
		seen[button] = true
		HookClick(button)
		local ok, err = pcall(Mark, button, bag, slot)
		if not ok then ns.Log("Bag marks: %s", tostring(err)) end
	end)
	for button, o in pairs(overlays) do
		if not seen[button] then o:Hide() end
	end
end

-- Many events come in bursts: refresh once, a moment later
local queued = false
function ns.RefreshBagMarks()
	if queued then return end
	queued = true
	C_Timer.After(0.1, function()
		queued = false
		Refresh()
	end)
end

ns.OnLoad(function()
	local hooked = {}
	local function HookFrame(f)
		if not f or hooked[f] then return end
		hooked[f] = true
		f:HookScript("OnShow", ns.RefreshBagMarks)
		f:HookScript("OnShow", ns.UpdateMarkButton)
		f:HookScript("OnHide", ns.UpdateMarkButton)
		if type(f.UpdateItems) == "function" then hooksecurefunc(f, "UpdateItems", ns.RefreshBagMarks) end
	end
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do HookFrame(_G["ContainerFrame" .. i]) end
	HookFrame(ContainerFrameCombinedBags)
	if type(ContainerFrame_Update) == "function" then hooksecurefunc("ContainerFrame_Update", ns.RefreshBagMarks) end
end)

local f = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN",
	"QUEST_REMOVED", "PLAYER_LOGIN" }) do
	pcall(f.RegisterEvent, f, event) -- (not every client has them all)
end
f:SetScript("OnEvent", ns.RefreshBagMarks)
