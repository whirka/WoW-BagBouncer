-- Bag Bouncer: the options page (Options > AddOns > Bag Bouncer, or /bb).

local _, ns = ...
local Rules = ns.Rules

local panel = CreateFrame("Frame", "BagBouncerOptionsPanel")
panel.name = "Bag Bouncer"
panel:Hide() -- so showing it always fires OnShow, which fills in the controls

local scroll = CreateFrame("ScrollFrame", "BagBouncerOptionsScroll", panel, "UIPanelScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 4, -8)
scroll:SetPoint("BOTTOMRIGHT", -28, 8)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(600, 1)
scroll:SetScrollChild(content)

local WIDTH = 580
local y = -8
local refreshers = {}

local function Refresh()
	for _, fn in ipairs(refreshers) do fn() end
	if ns.RefreshBagMarks then ns.RefreshBagMarks() end -- (settings change the markers)
end

local function Tooltip(frame, title, text)
	if not text then return end
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 1, 1)
		GameTooltip:AddLine(text, nil, nil, nil, true)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
end

local function Heading(text)
	y = y - 10
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	fs:SetPoint("TOPLEFT", 16, y)
	fs:SetText(text)
	y = y - 26
end

local function Note(text, indent)
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", 20 + (indent or 0), y)
	fs:SetWidth(WIDTH - (indent or 0))
	fs:SetJustifyH("LEFT")
	fs:SetText(text)
	y = y - math.max(12, fs:GetStringHeight()) - 8
	return fs
end

local function Check(label, tip, get, set, indent)
	local cb = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
	cb:SetSize(26, 26)
	cb:SetPoint("TOPLEFT", 16 + (indent or 0), y)
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
	fs:SetText(label)
	cb.label = fs
	cb:SetScript("OnClick", function(self)
		set(self:GetChecked() and true or false)
		Refresh()
	end)
	Tooltip(cb, label, tip)
	table.insert(refreshers, function() cb:SetChecked(get() and true or false) end)
	y = y - 26
	return cb
end

-- Options that only act when Bag Bouncer does the looting: dimmed (still
-- usable) while it doesn't, since they then only apply to a corpse opened
-- with the auto-loot key held
local function LootsAutomatically()
	return ns.db.enabled and ns.db.autoLoot
end

local function NeedsAutoLoot(cb)
	table.insert(refreshers, function()
		if LootsAutomatically() then cb.label:SetTextColor(1, 1, 1) else cb.label:SetTextColor(0.5, 0.5, 0.5) end
	end)
	return cb
end

-- A button showing the current choice; clicking moves to the next one
local function Cycle(label, tip, values, textFor, get, set)
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("TOPLEFT", 22, y - 4)
	fs:SetText(label)
	local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	b:SetSize(240, 22)
	b:SetPoint("TOPLEFT", 260, y)
	b:SetScript("OnClick", function()
		set(Rules.NextIn(values, get()))
		Refresh()
	end)
	Tooltip(b, label, (tip and (tip .. "\n\n") or "") .. "Click to change.")
	table.insert(refreshers, function() b:SetText(textFor(get())) end)
	y = y - 28
end

-- A whole-number slider, with its value shown beside it
local sliderCount = 0
local function Slider(label, tip, minV, maxV, get, set)
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("TOPLEFT", 22, y - 4)
	fs:SetText(label)
	sliderCount = sliderCount + 1
	local name = "BagBouncerSlider" .. sliderCount
	local ok, s = pcall(CreateFrame, "Slider", name, content, "OptionsSliderTemplate")
	if not ok then
		-- No template on this client: a plain bar with the game's slider knob
		s = CreateFrame("Slider", name, content)
		s:SetOrientation("HORIZONTAL")
		s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
		local bar = s:CreateTexture(nil, "BACKGROUND")
		bar:SetColorTexture(0.25, 0.25, 0.3, 0.9)
		bar:SetPoint("LEFT")
		bar:SetPoint("RIGHT")
		bar:SetHeight(6)
	end
	s:SetSize(200, 17)
	s:SetPoint("TOPLEFT", 260, y - 2)
	s:SetMinMaxValues(minV, maxV)
	s:SetValueStep(1)
	if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
	for suffix, text in pairs({ Low = tostring(minV), High = tostring(maxV), Text = "" }) do
		local t = _G[name .. suffix]
		if t then t:SetText(text) end
	end
	local value = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	value:SetPoint("LEFT", s, "RIGHT", 12, 0)
	local updating = false
	s:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v + 0.5)
		value:SetText(v)
		if not updating then set(v) end
	end)
	Tooltip(s, label, tip)
	table.insert(refreshers, function()
		updating = true
		s:SetValue(get())
		value:SetText(get())
		updating = false
	end)
	y = y - 34
end

local function Button(text, width, x, onClick)
	local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
	b:SetSize(width, 22)
	b:SetPoint("TOPLEFT", x, y)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function db() return ns.db end

-- Changes that let more items be destroyed ask first, so a stray click
-- can't lower a protection
local function ConfirmLower(text, apply)
	ns.ConfirmYesNo(text .. "\n\nAre you sure?",
		function()
			apply()
			ns.RefreshOptions()
		end,
		ns.RefreshOptions) -- (no: put the control back as it was)
end

-- Page ---------------------------------------------------------------------------

do
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	fs:SetPoint("TOPLEFT", 16, y)
	fs:SetText("Bag Bouncer")
	y = y - 34
end
Note("Loots for you, leaves the trash you choose on the corpse, hands you items to destroy, and never touches what you protect. "
	.. "Bag Bouncer can't destroy anything itself: you click the ground and say yes to the game's question. "
	.. "Hover an option for details. Try your rules with Dry run first: it only shows what would happen.")

Heading("General")
Check("Manage looting", "Bag Bouncer does your auto looting and applies the rules below. Off: the game loots as usual and nothing is handed to you to destroy.",
	function() return db().enabled end,
	function(v) db().enabled = v; ns.ApplyAutoLootCVar() end)
Check("Auto loot", "Loot everything (that the rules allow) when you open a corpse. Holding the game's auto-loot key does the opposite. "
	.. "This replaces the game's own Auto Loot option while Bag Bouncer is on.",
	function() return db().autoLoot end,
	function(v) db().autoLoot = v end, 20)
Check("Dry run", "Nothing is left behind or put on your cursor: toasts and chat only say what would have happened. "
	.. "Use it to test your rules.",
	function() return db().dryRun end,
	function(v) db().dryRun = v end)
Check("Show what Bag Bouncer does with an item in its tooltip", nil,
	function() return db().tooltip end,
	function(v) db().tooltip = v end)

Heading("Looting")
do
	-- Says whether these apply right now
	local fs = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	fs:SetPoint("TOPLEFT", 20, y)
	fs:SetWidth(WIDTH)
	fs:SetJustifyH("LEFT")
	table.insert(refreshers, function()
		if not db().enabled then
			fs:SetText("|cffff9933Manage looting is off, so these don't apply.|r")
		elseif not db().autoLoot then
			fs:SetText("|cffff9933Auto loot is off, so these only apply when you hold the auto-loot key (Shift by default) "
				.. "while opening a corpse. Turn on Auto loot above to use them all the time.|r")
		else
			fs:SetText("These apply whenever Bag Bouncer loots for you.")
		end
	end)
	y = y - 30
end
NeedsAutoLoot(Check("Never pick up trash", "Trash stays on the corpse. Trash is anything not protected below (by default, gray items).",
	function() return db().neverPickUpTrash end,
	function(v) db().neverPickUpTrash = v end))
NeedsAutoLoot(Check("Make room when your bags are full", "When your bags are full, the cheapest trash in your bags is handed to you for destroying "
	.. "to make room for something you keep (like leather you skinned), or for trash worth more (vendor price) than it.",
	function() return db().exchangeTrash end,
	function(v) db().exchangeTrash = v end))
do
	local cb = NeedsAutoLoot(Check("Skinning mode", "Needs the Skinning profession and a skinning knife in your bags. "
		.. "When your bags have one free slot or none and the corpse can be skinned, trash and always-destroy items are looted and then "
		.. "handed to you to destroy, so the corpse empties. With no free slot, the cheapest trash in your bags is handed to you first to make room. "
		.. "Other corpses are looted as usual, and nothing is handed to you to destroy for them, not even to make room. Bag Bouncer learns which creatures can be skinned from their tooltips as you target or "
		.. "point at their corpses. Also: /bb skin",
		function() return db().skinningMode end,
		function(v) db().skinningMode = v end))
	-- What's missing, under the checkbox; no profession: can't be turned on
	local status = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	status:SetPoint("TOPLEFT", 48, y + 2)
	table.insert(refreshers, function()
		if not ns.KnowsSkinning() then
			cb:Disable()
			status:SetText("|cffff9933Needs the Skinning profession.|r")
		else
			cb:Enable()
			status:SetText(ns.HasSkinningKnife() and "" or "|cffff9933Needs a skinning knife in your bags to work.|r")
		end
	end)
	y = y - 14
end
NeedsAutoLoot(Check("Hide the loot window", "Don't show the game's loot window while Bag Bouncer loots for you. It shows again when something you "
	.. "might want is left on the corpse (for example when your bags are full). When you loot by hand, it shows as usual.",
	function() return db().hideLootWindow end,
	function(v) db().hideLootWindow = v end))
do
	Check("Open clams and other containers", "Opens containers in your bags (clams, bags of coins and the like) a moment after you "
		.. "loot, and when you open your bags. Their contents are looted by your rules. Locked boxes, and items on your always-destroy "
		.. "or send-to-bank lists, are never opened. Nothing is opened in combat, with full bags, or while a vendor, the bank, the "
		.. "mailbox, a trade or the auction house is open (right-clicking would sell, move, mail or trade it).",
		function() return db().autoOpen end,
		function(v) db().autoOpen = v end)
	local status = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	status:SetPoint("TOPLEFT", 48, y + 2)
	status:SetWidth(WIDTH - 30)
	status:SetJustifyH("LEFT")
	table.insert(refreshers, function()
		status:SetText(db().openNeedsClick and "|cffff9933The game only allows this right after a key press, so one opens each time "
			.. "you open your bags.|r" or "")
	end)
	y = y - 14
end

Heading("Safety")
Cycle("Never destroy items of quality", "Items of this quality and better are never trash. Items on your always-destroy list of this quality "
	.. "are still handed to you to destroy, but Bag Bouncer always asks first.",
	Rules.QUALITY_ORDER,
	function(q) return (Rules.QUALITY_NAMES[q] or "?") .. " and better" end,
	function() return db().protectQuality end,
	function(v)
		if v <= db().protectQuality then db().protectQuality = v; return end
		ConfirmLower(("%s items will no longer be protected: they can be left behind, or handed to you to destroy, as trash.")
			:format(Rules.QUALITY_NAMES[v - 1] or "Lower quality"),
			function() db().protectQuality = v end)
	end)
Cycle("Destroy confirmation", "The game only lets you destroy items yourself, so Bag Bouncer puts the item on your cursor: "
	.. "click the ground, then say yes to the game's question. \"Always ask\" asks first whether to pick it up; \"Don't ask\" picks "
	.. "trash up straight away (never in combat). Quest items, bound items and items of a protected quality always ask.",
	{ "always", "never" },
	function(v) return v == "never" and "Don't ask (trash only)" or "Always ask" end,
	function() return db().confirm end,
	function(v)
		if v ~= "never" then db().confirm = v; return end
		ConfirmLower("Trash will be put on your cursor for destroying without asking you first.", function() db().confirm = v end)
	end)
Check("Never destroy soulbound or account-bound items", "Includes items that bind when picked up. Items on your always-destroy list "
	.. "and old quest items (if you turn that on below) are still handed to you to destroy, but Bag Bouncer always asks first.",
	function() return db().protectBound end,
	function(v)
		if v then db().protectBound = v; return end
		ConfirmLower("Soulbound and account-bound items will no longer be protected.", function() db().protectBound = false end)
	end)
Check("Destroy quest items for quests you've finished (needs Questie)", "Uses Questie's database to find the quests an item is for. "
	.. "An item is only handed to you to destroy when every one of those quests is completed and none is in your log. Items that start a "
	.. "quest are never offered, and neither is anything Questie doesn't know. Without Questie this does nothing. Bag Bouncer always asks first.",
	function() return db().destroyOldQuestItems end,
	function(v)
		if not v then db().destroyOldQuestItems = false; return end
		ConfirmLower("Quest items for quests you've finished will be handed to you to destroy (you'll be asked for each one).", function()
			db().destroyOldQuestItems = true
			if not ns.HasQuestie() then ns.Print("Questie isn't loaded, so no quest item will count as finished until it is.") end
			ns.ScanBags()
		end)
	end)
Note("Never destroy these types of items:")
for _, t in ipairs(Rules.TYPES) do
	Check(t.label, nil,
		function() return db().protectTypes[t.key] end,
		function(v)
			if v then db().protectTypes[t.key] = true; return end
			ConfirmLower(("%s will no longer be protected: gray ones can be left behind, or handed to you to destroy, as trash."):format(t.label),
				function() db().protectTypes[t.key] = false end)
		end, 20)
end

Heading("Toasts")
Check("Show loot toasts", nil,
	function() return db().toasts.enabled end,
	function(v) db().toasts.enabled = v end)
Cycle("Position", nil, Rules.TOAST_POSITION_ORDER,
	function(v) return Rules.TOAST_POSITIONS[v] and Rules.TOAST_POSITIONS[v].label or "?" end,
	function() return db().toasts.position end,
	function(v) db().toasts.position = v; ns.PlaceToasts(); ns.TestToasts() end)
Check("Items looted", nil, function() return db().toasts.looted end, function(v) db().toasts.looted = v end, 20)
Check("Items exchanged", nil, function() return db().toasts.exchanged end, function(v) db().toasts.exchanged = v end, 20)
Check("Items destroyed", nil, function() return db().toasts.destroyed end, function(v) db().toasts.destroyed = v end, 20)
Check("Items moved to the bank", nil, function() return db().toasts.banked end, function(v) db().toasts.banked = v end, 20)
Check("Items sold", nil, function() return db().toasts.sold end, function(v) db().toasts.sold = v end, 20)
Button("Show test toasts", 160, 22, function() ns.TestToasts() end)
y = y - 30

Heading("Corpses you've opened")
Note("Bag Bouncer can't draw on corpses, so this shows while you point at a corpse, target it, or face it with a gamepad. "
	.. "Purple, blue or green: an item of that quality is still on it (the best one shows). Gold: something you'd pick up is still there. "
	.. "Gray: only loot you wouldn't pick up is left. An emptied corpse shows nothing.")
Check("Show a sparkle", nil,
	function() return db().sparkles.enabled end,
	function(v) db().sparkles.enabled = v end)
Cycle("Sparkle position", nil, Rules.SPARKLE_POSITION_ORDER,
	function(v) return Rules.SPARKLE_POSITIONS[v] and Rules.SPARKLE_POSITIONS[v].label or "?" end,
	function() return db().sparkles.position end,
	function(v) db().sparkles.position = v; ns.TestSparkle() end)
Check("Say what's left in the corpse's tooltip", nil,
	function() return db().sparkles.tooltip end,
	function(v) db().sparkles.tooltip = v end)
Button("Show test sparkle", 160, 22, function() ns.TestSparkle() end)
y = y - 30

Heading("Bag space")
Check("Warn when my bags are almost full", "A toast (or a chat message, with toasts off) when your free bag slots drop to the number below. "
	.. "Profession bags don't count.",
	function() return db().bagSpace.warn end,
	function(v) db().bagSpace.warn = v end)
Slider("Warn at this many free slots", nil, 1, 10,
	function() return db().bagSpace.threshold end,
	function(v) db().bagSpace.threshold = v end)
Check("Move crafting reagents to my reagent bag when my bags are full",
	"When your main bags fill up and your reagent bag has room, crafting reagents in your main bags move to the reagent bag. "
	.. "While looting, this is tried before anything is handed to you to destroy to make room.",
	function() return db().bagSpace.reagentBag end,
	function(v) db().bagSpace.reagentBag = v end)
Check("Show a small icon at the lower right while my bags are full", nil,
	function() return db().bagSpace.fullIcon end,
	function(v) db().bagSpace.fullIcon = v; ns.CheckBagSpace() end)
do
	local move = Button("Move icon", 120, 46, nil)
	move:SetScript("OnClick", function()
		ns.SetFullIconUnlocked(not ns.FullIconUnlocked())
		Refresh()
	end)
	Tooltip(move, "Move icon", "Shows the icon so you can drag it where you want it. Press again (or close the options) to lock it.")
	table.insert(refreshers, function() move:SetText(ns.FullIconUnlocked() and "Lock icon" or "Move icon") end)
	Button("Reset position", 120, 172, function() ns.ResetFullIconPosition() end)
	y = y - 30
end

Heading("Vendor")
Check("Sell gray items and the always-sell list at vendors", "When you talk to a vendor, sells them one at a time and stops as soon "
	.. "as the vendor closes. Also sells items you marked by Alt-clicking them in your bags (each character marks its own). Gray items on the never-destroy or send-to-bank lists, and gray items of a protected type (like quest items), "
	.. "are kept. Changed your mind? Buy them back from the vendor's Buyback tab.",
	function() return db().autoSell end,
	function(v) db().autoSell = v end)
Cycle("Mark items it will sell in your bags", "How the slots of items auto sell will sell look in your bags (the game's own bag windows).",
	Rules.SELL_MARK_ORDER,
	function(v) return Rules.SELL_MARKS[v] and Rules.SELL_MARKS[v].label or "?" end,
	function() return db().bagMarks.sell end,
	function(v) db().bagMarks.sell = v end)
Note("To sell an item at the next vendor (this character only), Alt-click it in your bags; Alt-click again to unmark it.", 6)
Cycle("Controller button to mark items", "With your bags open, select an item and hold this button for half a second to mark it to sell "
	.. "(or unmark it). The button is only borrowed while your bags are open, and never in combat: the rest of the time it does what it "
	.. "always does. Pick one your bags don't use.",
	Rules.MARK_BUTTON_ORDER,
	function(v) return Rules.MARK_BUTTONS[v] and Rules.MARK_BUTTONS[v].label or "?" end,
	function() return db().markButton end,
	function(v)
		db().markButton = v
		if ns.UpdateMarkButton then ns.UpdateMarkButton() end
	end)
Check("Mark quest items for quests you no longer have", "A check mark on their bag slot, and a line in their tooltip. Needs Questie.",
	function() return db().bagMarks.oldQuest end,
	function(v) db().bagMarks.oldQuest = v end)

Heading("Mailbox")
Check("Take money and items from the mailbox when you open it", "One at a time, stopping when your bags are full or the mailbox closes. "
	.. "Mail with cash on delivery is never touched (that would pay for it). Hold Shift while opening the mailbox to skip it once.",
	function() return db().autoMail end,
	function(v) db().autoMail = v end)

Heading("Bank")
Check("Move items to the bank when you open it", "Moves them one at a time, and stops as soon as the bank closes. "
	.. "Items that could be used or equipped by mistake (like recipes) are only moved while Bag Bouncer can confirm the bank is open.",
	function() return db().bank.enabled end,
	function(v) db().bank.enabled = v end)
Note("Items on the send-to-bank list (below) always move. Also move:", 20)
Check("Items on the never-destroy list", nil,
	function() return db().bank.neverDestroyList end,
	function(v) db().bank.neverDestroyList = v end, 20)
for _, t in ipairs(Rules.TYPES) do
	Check(t.label, nil,
		function() return db().bank.types[t.key] end,
		function(v) db().bank.types[t.key] = v end, 20)
end

-- Item lists ------------------------------------------------------------------

Heading("Item lists")
Note("Add an item: drag it onto \"Drop item here\", or shift-click it (or type its ID) into the box and press Enter. "
	.. "Items on the never-destroy and send-to-bank lists are never destroyed, so neither can share an item with the always-destroy list. "
	.. "Items on the never-loot list are always left on the corpse, whatever the other lists say. "
	.. "Items on the always-sell list are sold at vendors while auto sell is on (Vendor section). "
	.. "Sell next visit is this character's own: Alt-click an item in your bags to add it (or take it off); "
	.. "it's sold at the next vendor while auto sell is on, then comes off the list.")

local TABS = {
	{ key = "whitelist", label = "Never destroy" },
	{ key = "blacklist", label = "Always destroy" },
	{ key = "bank", label = "Send to bank" },
	{ key = "neverLoot", label = "Never loot" },
	{ key = "vendor", label = "Always sell" },
	{ key = "sellNext", label = "Sell next visit" },
}
local currentList = "whitelist"
local tabButtons = {}
local RefreshRows

for i, tab in ipairs(TABS) do
	local col = (i - 1) % 3 -- three tabs a row
	if col == 0 and i > 1 then y = y - 26 end
	local b = Button(tab.label, 140, 22 + col * 146, function()
		currentList = tab.key
		RefreshRows()
	end)
	tabButtons[tab.key] = b
end
y = y - 30

local input = CreateFrame("EditBox", "BagBouncerListInput", content, "InputBoxTemplate")
input:SetSize(220, 22)
input:SetPoint("TOPLEFT", 28, y)
input:SetAutoFocus(false)
local function AddFromInput()
	local id = ns.ParseItemArg(input:GetText())
	if id then
		ns.AddToList(currentList, id)
		input:SetText("")
	else
		ns.Print("Couldn't find that item. Shift-click it into the box, or type its ID.")
	end
	input:ClearFocus()
end
input:SetScript("OnEnterPressed", AddFromInput)
input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
-- Shift-clicking an item while the box has focus puts its link in the box
if ChatEdit_InsertLink then
	hooksecurefunc("ChatEdit_InsertLink", function(link)
		if input:HasFocus() and link then input:Insert(link) end
	end)
end

Button("Add", 60, 256, AddFromInput)
local drop = Button("Drop item here", 140, 322, nil)
local function AddFromCursor()
	local kind, id = GetCursorInfo()
	if kind == "item" and id then
		ns.AddToList(currentList, id)
		ClearCursor()
	end
end
drop:SetScript("OnClick", AddFromCursor)
drop:SetScript("OnReceiveDrag", AddFromCursor)
y = y - 32

local listTop = y
local rows = {}
local empty = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
empty:SetPoint("TOPLEFT", 28, listTop)
empty:SetText("This list is empty.")

local function Row(i)
	if rows[i] then return rows[i] end
	local r = CreateFrame("Button", nil, content)
	r:SetSize(460, 22)
	r:SetPoint("TOPLEFT", 28, listTop - (i - 1) * 24)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(20, 20)
	r.icon:SetPoint("LEFT")
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.text:SetPoint("RIGHT", r, "RIGHT", -90, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.remove = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
	r.remove:SetSize(80, 20)
	r.remove:SetPoint("RIGHT")
	r.remove:SetText("Remove")
	r.remove:SetScript("OnClick", function() ns.RemoveFromList(currentList, r.id) end)
	r:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink("item:" .. self.id)
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", GameTooltip_Hide)
	rows[i] = r
	return r
end

RefreshRows = function()
	if not ns.db then return end
	for key, b in pairs(tabButtons) do
		if key == currentList then b:LockHighlight() else b:UnlockHighlight() end
	end
	local ids = {}
	for id in pairs(ns.ListTable(currentList)) do table.insert(ids, id) end
	local names = {}
	for _, id in ipairs(ids) do names[id] = ns.ItemInfo(id) end
	table.sort(ids, function(a, b) return (names[a].name or tostring(a)) < (names[b].name or tostring(b)) end)
	for i, id in ipairs(ids) do
		local r = Row(i)
		local info = names[id]
		r.id = id
		r.icon:SetTexture(info.icon or 134400)
		r.text:SetText(info.name or ("item " .. id .. " (loading...)"))
		r.text:SetTextColor(ns.QualityColor(info.quality))
		r:Show()
	end
	for i = #ids + 1, #rows do rows[i]:Hide() end
	empty:SetShown(#ids == 0)
	content:SetHeight(-listTop + math.max(1, #ids) * 24 + 40)
end

-- Registration --------------------------------------------------------------------

function ns.RefreshOptions()
	if panel:IsVisible() then
		Refresh()
		RefreshRows()
	end
end

-- Closing the options locks the full-bags icon again
panel:SetScript("OnHide", function()
	if ns.FullIconUnlocked and ns.FullIconUnlocked() then ns.SetFullIconUnlocked(false) end
end)

panel:SetScript("OnShow", function()
	content:SetWidth(scroll:GetWidth())
	Refresh()
	RefreshRows()
end)

-- Item names arrive later than their IDs: show them once they do
local pending = false
panel:RegisterEvent("GET_ITEM_INFO_RECEIVED")
panel:SetScript("OnEvent", function()
	if pending or not panel:IsVisible() then return end
	pending = true
	C_Timer.After(0.3, function()
		pending = false
		if panel:IsVisible() then RefreshRows() end
	end)
end)

-- Listed under Options > AddOns. Opening the game's settings window from
-- addon code taints it, and closing it then trips the Gamepad UI's protected
-- calls (ADDON_ACTION_FORBIDDEN), so /bb never opens it: it opens the same
-- page in Bag Bouncer's own window instead. (Don't write fields onto the
-- category object either: that taints it too.)
if Settings and Settings.RegisterCanvasLayoutCategory then
	local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
	Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
	InterfaceOptions_AddCategory(panel)
end

local window
local function MakeWindow()
	local ok, w = pcall(CreateFrame, "Frame", "BagBouncerWindow", UIParent, "BasicFrameTemplateWithInset")
	if not ok then
		w = CreateFrame("Frame", "BagBouncerWindow", UIParent)
		local bg = w:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
		local close = CreateFrame("Button", nil, w, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", 2, 2)
	end
	w:SetSize(680, 620)
	w:SetPoint("CENTER")
	w:SetFrameStrata("DIALOG")
	w:SetToplevel(true)
	w:EnableMouse(true)
	w:SetMovable(true)
	w:SetClampedToScreen(true)
	w:RegisterForDrag("LeftButton")
	w:SetScript("OnDragStart", w.StartMoving)
	w:SetScript("OnDragStop", w.StopMovingOrSizing)
	local title = w:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -5)
	title:SetText("Bag Bouncer")
	w:SetScript("OnShow", function(self)
		panel:SetParent(self)
		panel:ClearAllPoints()
		panel:SetPoint("TOPLEFT", 8, -26)
		panel:SetPoint("BOTTOMRIGHT", -6, 8)
		-- Hide first: Show on a frame already shown doesn't fire OnShow, and
		-- OnShow is what fills in the buttons and checkboxes
		panel:Hide()
		panel:Show()
	end)
	w:SetScript("OnHide", function(self)
		-- Only if it's still here: the settings window may have taken it back
		if panel:GetParent() == self then
			panel:Hide()
			panel:SetParent(nil)
		end
	end)
	-- Not in UISpecialFrames (so Escape doesn't close it): the game's Escape
	-- handling would then run through an addon's table, the kind of taint
	-- that breaks the Gamepad UI. The close button, or /bb again, closes it.
	w:Hide()
	return w
end

-- If the settings window shows the page while Bag Bouncer's window is open,
-- the page moves there: close the now empty window
panel:HookScript("OnShow", function()
	if window and window:IsShown() and panel:GetParent() ~= window then window:Hide() end
end)

function ns.OpenOptions()
	window = window or MakeWindow()
	if window:IsShown() then window:Hide() else window:Show() end
end
