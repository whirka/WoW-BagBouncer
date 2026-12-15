-- Bag Bouncer: markers on the game's bag slots (Rules.BagMarks): a gold coin
-- and/or a gray veil on items auto sell will sell, and a check mark on quest
-- items for quests the player no longer has.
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
