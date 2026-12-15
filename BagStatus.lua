-- Bag Bouncer: bag space. Warns (a toast, or chat with toasts off) when the
-- bags drop to the player's threshold of free slots, and shows a small icon
-- at the lower right of the screen while they're full. Only bags that take
-- any item count (ns.FreeSlots), not profession bags.

local _, ns = ...
local Rules = ns.Rules

local BAG_ICON = "Interface\\Icons\\INV_Misc_Bag_08"

-- The full-bags icon ---------------------------------------------------------

local DEFAULT_POS = { "BOTTOMRIGHT", "BOTTOMRIGHT", -4, 4 }

local icon = CreateFrame("Frame", "BagBouncerFullIcon", UIParent)
icon:SetSize(22, 22)
icon:SetPoint(DEFAULT_POS[1], UIParent, DEFAULT_POS[2], DEFAULT_POS[3], DEFAULT_POS[4])
icon:SetFrameStrata("HIGH")
icon:EnableMouse(true)
icon:SetMovable(true)
icon:SetClampedToScreen(true)
icon:RegisterForDrag("LeftButton")
icon:Hide()

local unlocked = false

-- Where the icon sits: saved as { point, relativePoint, x, y } on UIParent
local function ApplyPosition()
	local pos = ns.db and ns.db.bagSpace.iconPos or DEFAULT_POS
	icon:ClearAllPoints()
	icon:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
end

icon:SetScript("OnDragStart", function(self)
	if unlocked then self:StartMoving() end
end)
icon:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	if self.SetUserPlaced then self:SetUserPlaced(false) end -- (Bag Bouncer saves it, not the game's layout cache)
	if not unlocked then return end
	local point, _, relPoint, x, y = self:GetPoint(1)
	ns.db.bagSpace.iconPos = { point, relPoint, math.floor(x + 0.5), math.floor(y + 0.5) }
	ApplyPosition() -- re-anchored to UIParent, so it stays put at other screen sizes
end)

local border = icon:CreateTexture(nil, "BACKGROUND")
border:SetAllPoints()
border:SetColorTexture(0.85, 0.1, 0.1, 0.9)

local tex = icon:CreateTexture(nil, "ARTWORK")
tex:SetPoint("TOPLEFT", 2, -2)
tex:SetPoint("BOTTOMRIGHT", -2, 2)
tex:SetTexture(BAG_ICON)
tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)

-- A red wash over the bag, and "Full" on top
local wash = icon:CreateTexture(nil, "ARTWORK", nil, 1)
wash:SetAllPoints(tex)
wash:SetColorTexture(1, 0, 0, 0.45)

local label = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
label:SetPoint("CENTER", 0, 0)
do
	local font, _, flags = label:GetFont()
	if font then label:SetFont(font, 9, (flags and flags ~= "" and flags .. ",OUTLINE") or "OUTLINE") end
end
label:SetText("Full")
label:SetTextColor(1, 1, 1)

-- While unlocked: shown whatever the bags hold, with a yellow border
local moveHint = icon:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
moveHint:SetPoint("BOTTOM", icon, "TOP", 0, 3)
moveHint:SetText("Drag me")
moveHint:Hide()

icon:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
	if unlocked then
		GameTooltip:SetText("Bag Bouncer: full-bags icon", 1, 1, 1)
		GameTooltip:AddLine("Drag it where you want it, then press \"Lock icon\" in the options (or close them).", nil, nil, nil, true)
	else
		GameTooltip:SetText("Your bags are full", 1, 0.3, 0.3)
		GameTooltip:AddLine("Bag Bouncer: new loot can't be picked up until you make room.", 1, 1, 1, true)
		GameTooltip:AddLine("Click to open your bags.", 0.5, 0.8, 1, true)
	end
	GameTooltip:Show()
end)
icon:SetScript("OnLeave", GameTooltip_Hide)

-- Click: open the bags (whatever bag addon is in charge of them). Not while
-- it's unlocked for moving, so a drag never opens them.
icon:SetScript("OnMouseUp", function(_, button)
	if unlocked or button ~= "LeftButton" then return end
	if ToggleAllBags then ToggleAllBags() elseif OpenAllBags then OpenAllBags() end
end)

-- Checking ---------------------------------------------------------------------

local lastFree

local function Warn(text, detail)
	local db = ns.db
	if db.toasts.enabled then
		ns.Toast("warning", { icon = BAG_ICON, name = text }, nil, detail)
	else
		ns.Print("%s: %s.", text, detail)
	end
end

function ns.CheckBagSpace()
	local db = ns.db
	if not db then return end
	local free = ns.FreeSlots()
	local s = db.bagSpace
	icon:SetShown(unlocked or (s.fullIcon and free == 0))
	if s.warn then
		local warning = Rules.BagWarning(lastFree, free, s.threshold)
		if warning == "full" then
			Warn("Bags full", "loot can't be picked up")
		elseif warning == "low" then
			Warn("Bags almost full", free == 1 and "1 free slot left" or (free .. " free slots left"))
		end
	end
	lastFree = free
end

-- The options' "Move icon" / "Lock icon" button, and closing the options
function ns.SetFullIconUnlocked(on)
	unlocked = on and true or false
	moveHint:SetShown(unlocked)
	border:SetColorTexture(unlocked and 1 or 0.85, unlocked and 0.82 or 0.1, 0.1, 0.9)
	ns.CheckBagSpace()
end

function ns.FullIconUnlocked()
	return unlocked
end

function ns.ResetFullIconPosition()
	ns.db.bagSpace.iconPos = nil
	ApplyPosition()
end

ns.OnLoad(ApplyPosition)

-- The reagent bag ---------------------------------------------------------------
-- When the main bags are full, crafting reagents in them move to the reagent
-- bag (if it has room), so loot fits. Moved by picking up and putting down,
-- never by right-click (which would sell or bank the item at a vendor / bank).

local MOVE_WAIT = 1.0 -- seconds to wait for a moved item to land

-- A crafting reagent in the main bags (not profession bags: moving out of one
-- frees no room for loot): bag, slot, info (or nil)
local function ReagentInMainBags()
	for bag = 0, ns.NUM_BAGS do
		if ns.IsGeneralBag(bag) then
			for slot = 1, ns.NumSlots(bag) do
				local item = ns.BagItem(bag, slot)
				if item and not item.locked then
					local info = ns.ItemInfo(item.link or item.id)
					if info.isCraftingReagent then return bag, slot, info end
				end
			end
		end
	end
	return nil
end

-- Moves one crafting reagent from the main bags to the reagent bag. Calls
-- done(true) once it has landed, or done(false) when nothing was moved.
function ns.MoveOneReagent(done)
	done = done or function() end
	local db = ns.db
	if not (db and db.enabled and db.bagSpace.reagentBag and ns.HasReagentBag()) then return done(false) end
	if GetCursorInfo() or ns.DestroyBusy() or (ns.BankIsOpen and ns.BankIsOpen()) then return done(false) end
	local target = ns.ReagentBagFreeSlot()
	if not target then return done(false) end
	local bag, slot, info = ReagentInMainBags()
	if not bag then return done(false) end
	ns.PickupBagItem(bag, slot)
	if not GetCursorInfo() then return done(false) end
	ns.PickupBagItem(ns.REAGENT_BAG, target)
	if GetCursorInfo() then
		ClearCursor() -- (the reagent bag wouldn't take it: back where it was)
		return done(false)
	end
	ns.Log("Moved %s to the reagent bag to make room", ns.ItemText(info))
	local waited = 0
	local function Landed()
		if not ns.BagItem(bag, slot) then return done(true) end
		waited = waited + 0.1
		if waited >= MOVE_WAIT then return done(false) end
		C_Timer.After(0.1, Landed)
	end
	Landed()
end

-- With the main bags full: move every reagent that fits
local moving = false
local function MoveReagentsIfFull()
	if moving or ns.looting or ns.FreeSlots() > 0 then return end
	moving = true
	local function step()
		ns.MoveOneReagent(function(ok)
			if ok then return C_Timer.After(0.1, step) end
			moving = false
		end)
	end
	step()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:SetScript("OnEvent", function()
	MoveReagentsIfFull()
	ns.CheckBagSpace()
end)
