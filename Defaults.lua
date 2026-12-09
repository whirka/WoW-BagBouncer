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
	},

	bagSpace = {
		warn = true, -- warn when the bags are almost full
		threshold = 3, -- ...at this many free slots or fewer (1-10)
		fullIcon = true, -- small icon at the lower right while the bags are full
	},

	bank = {
		enabled = false,
		types = { crafting = true },
		items = {},
		neverDestroyList = false, -- also send items on the never-destroy list
	},

	whitelist = { [6948] = true }, -- Hearthstone
	blacklist = {},
}

-- Item lists: filled from the defaults only when missing, never merged
ns.LIST_KEYS = { whitelist = true, blacklist = true, items = true }
