-- Bag Bouncer: default settings. Saved settings (BagBouncerDB, shared by all
-- your characters) start from these; change them in game with /bb.

local _, ns = ...

ns.DEFAULTS = {
	-- Master switch: Bag Bouncer loots for you and applies its rules.
	enabled = true,
	-- Loot automatically (replaces the game's Auto Loot option while the addon
	-- runs; holding the game's auto-loot key does the opposite, as usual).
	-- Filled from the game's own setting the first time the addon loads.
	autoLoot = nil,
	-- Only say what would happen: nothing is left behind or destroyed.
	-- On for new installs, so players see what their rules do first.
	dryRun = true,

	-- Looting
	neverPickUpTrash = false,
	exchangeTrash = false,
	skinningMode = false,
	-- Creatures seen with a skinnable corpse ([npc ID] = true), learned as you
	-- play, so skinning mode knows a corpse it can't read the tooltip of
	skinnableNPCs = {},
	-- Don't show the game's loot window while Bag Bouncer auto loots (it
	-- shows again if something's left that the player might want)
	hideLootWindow = false,
	-- Open containers in the bags (clams, bags of coins) after looting and
	-- when you open your bags. Never locked boxes.
	autoOpen = false,
	-- Learned: the game only allows opening right after a key press or
	-- click, so Bag Bouncer opens one each time you open your bags
	openNeedsClick = false,
	-- At a vendor, sell gray items and the always-sell list (one at a time,
	-- stopping when the vendor closes)
	autoSell = false,
	-- Take money and items from the mailbox when it opens (never cash on
	-- delivery; Shift held while opening skips it once)
	autoMail = false,
	-- Markers on bag slots: items auto sell will sell ("coin", "gray",
	-- "both" or "off"), and quest items for quests you no longer have
	bagMarks = {
		sell = "coin",
		oldQuest = true,
	},
	-- A controller button (game key name, or "off") that, held while the bags
	-- are open, marks the selected item to sell. Only borrowed while they're open.
	markButton = "off",

	-- Safety
	confirm = "always", -- "always" or "never" (some destroys always ask)
	-- Safety cap: after this many destroys without asking in one minute, the
	-- rest of that minute's destroys ask first (in case a rule runs away)
	maxAutoDestroysPerMinute = 10,
	protectQuality = 1, -- never destroy this quality and better (1 = Common)
	protectTypes = {
		crafting = true, quest = true, recipe = true, gems = true,
		pets = true, bags = true, keys = true, glyphs = true,
	},
	protectBound = true, -- never destroy soulbound or account-bound items
	destroyOldQuestItems = false,
	tooltip = true, -- say in item tooltips what Bag Bouncer will do with them

	toasts = {
		enabled = true,
		position = "lowerright",
		duration = 4,
		looted = true,
		exchanged = true,
		destroyed = true,
		banked = true,
		sold = true,
	},

	-- Corpses you've opened: a coloured sparkle while you point at or face
	-- one, and a line in its tooltip, saying what's left on it
	sparkles = {
		enabled = true,
		tooltip = true,
		position = "above",
	},

	bagSpace = {
		warn = true, -- warn when the bags are almost full
		threshold = 3, -- ...at this many free slots or fewer (1-10)
		fullIcon = true, -- small icon at the lower right while the bags are full
		-- With the main bags full, move crafting reagents to the reagent bag
		reagentBag = true,
	},

	bank = {
		enabled = false,
		types = { crafting = true },
		items = {},
		neverDestroyList = false, -- also send items on the never-destroy list
	},

	whitelist = { [6948] = true }, -- Hearthstone
	blacklist = {},
	neverLoot = {}, -- always left on the corpse
	vendor = {}, -- always sold at vendors (with autoSell on)
}

-- This character's own settings (BagBouncerCharDB)
ns.CHAR_DEFAULTS = {
	-- Items marked in the bags (Alt-click) to sell at the next vendor; each
	-- mark goes once the item is sold
	sellNext = {},
}

-- Item lists: filled from the defaults only when missing, never merged
ns.LIST_KEYS = { whitelist = true, blacklist = true, neverLoot = true, vendor = true, items = true, sellNext = true }
