-- Smoke test: every file in the TOC loads, in order, against stand-ins for the
-- game's API, and the settings start up. Catches typos and load-time errors
-- before the game does; it doesn't test game behaviour.

local function readToc()
	local files = {}
	for line in io.lines("BagBouncer.toc") do
		line = line:gsub("%s+$", "")
		if line ~= "" and not line:find("^#") then table.insert(files, line) end
	end
	return files
end

-- A frame (or texture, font string...) that accepts any method call
local function Stub()
	local handlers = {}
	local obj = {}
	return setmetatable(obj, {
		__index = function(_, name)
			if name:find("^Create") then return function() return Stub() end end
			if name:find("Height$") or name:find("Width$") then return function() return 10 end end
			if name == "SetScript" then return function(_, event, fn) handlers[event] = fn end end
			if name == "GetScript" then return function(_, event) return handlers[event] end end
			return function() return nil end
		end,
	})
end

describe("loading the addon", function()
	local env, frames, printed

	before_each(function()
		frames, printed = {}, {}
		env = setmetatable({
			CreateFrame = function()
				local f = Stub()
				table.insert(frames, f)
				return f
			end,
			UIParent = Stub(), GameTooltip = Stub(),
			C_Timer = { After = function() end },
			SlashCmdList = {}, StaticPopupDialogs = {},
			GetCVar = function() return "1" end, SetCVar = function() end,
			GetItemInfo = function(id)
				if tonumber(id) == 6948 or tostring(id):find("item:6948") then
					return "Hearthstone", "|Hitem:6948|h[Hearthstone]|h", 1, 1, 1, "Misc", "Junk", 1, "", 134414, 0, 15, 0
				end
			end,
			GetContainerNumSlots = function() return 0 end, -- empty bags
			GetContainerNumFreeSlots = function() return 0, 0 end,
			GetTime = function() return 0 end,
			InCombatLockdown = function() return false end,
			ClearOverrideBindings = function() end, SetOverrideBindingClick = function() end,
			date = function() return "00:00:00 " end,
			strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
			hooksecurefunc = function() end,
			ChatEdit_InsertLink = function() end,
			print = function(...) table.insert(printed, table.concat({ ... }, " ")) end,
		}, { __index = _G })
	end)

	local function loadAll()
		local ns = {}
		for _, file in ipairs(readToc()) do
			local chunk = assert(loadfile(file))
			setfenv(chunk, env)
			chunk("BagBouncer", ns)
		end
		-- The game sends ADDON_LOADED once every file has run
		for _, f in ipairs(frames) do
			local onEvent = f:GetScript("OnEvent")
			if onEvent then onEvent(f, "ADDON_LOADED", "BagBouncer") end
		end
		return ns
	end

	it("loads every file in the TOC and fills in the settings", function()
		local ns = loadAll()
		assert.is_table(env.BagBouncerDB)
		assert.is_true(env.BagBouncerDB.whitelist[6948])
		assert.is_true(env.BagBouncerDB.autoLoot) -- taken from the game's setting
		assert.is_true(env.BagBouncerDB.dryRun) -- new installs only report what would happen
		assert.is_function(ns.OpenOptions)
	end)

	it("answers /bb why and /bb list", function()
		loadAll()
		env.SlashCmdList.BAGBOUNCER("why 6948")
		assert.truthy(printed[#printed]:find("never%-destroy list"))
		env.SlashCmdList.BAGBOUNCER("list")
		assert.truthy(printed[#printed - 5]:find("never%-destroy list %(1%)"))
		assert.truthy(printed[#printed - 1]:find("always%-sell list %(0%)"))
		assert.truthy(printed[#printed]:find("sell%-next%-visit list %(this character%) %(0%)"))
	end)

	it("marks an item to sell with /bb mark, for this character only", function()
		local ns = loadAll()
		env.SlashCmdList.BAGBOUNCER("mark 6948")
		assert.is_true(env.BagBouncerCharDB.sellNext[6948])
		assert.is_nil(env.BagBouncerDB.vendor[6948])
		assert.is_true(ns.ItemInfo(6948).markedToSell)
		ns.ToggleSellMark(6948)
		assert.is_nil(env.BagBouncerCharDB.sellNext[6948])
		env.SlashCmdList.BAGBOUNCER("mark") -- nothing under the cursor
		assert.truthy(printed[#printed]:find("Point at an item"))
	end)

	it("shows only destroys with /bb destroyed", function()
		loadAll()
		env.BagBouncerDB.log = {
			"08:00:01 (log) Loot [Wolf Pelt]: keep (its type is protected) -> loot",
			"08:00:02 (log) Destroyed [Broken Fang] x1 (trash)",
			"08:00:03 (log) Dry run: would destroy [Rabbit's Foot] (on your always-destroy list)",
		}
		printed = {}
		env.SlashCmdList.BAGBOUNCER("destroyed")
		assert.equals(3, #printed) -- a heading and the two destroys
		assert.truthy(printed[2]:find("Broken Fang", 1, true))
		assert.truthy(printed[3]:find("Rabbit's Foot", 1, true))
		printed = {}
		env.SlashCmdList.BAGBOUNCER("log 1")
		assert.equals(2, #printed)
		assert.truthy(printed[2]:find("Rabbit's Foot", 1, true))
	end)

	it("takes over when the game's Auto Loot is turned on behind its back", function()
		local cvar = "0"
		env.GetCVar = function() return cvar end
		env.SetCVar = function(_, v) cvar = v end
		env.C_Timer = { After = function(_, fn) fn() end }
		loadAll()
		env.BagBouncerDB.autoLoot = false
		cvar = "1" -- the player ticks the game's own Auto Loot
		for _, f in ipairs(frames) do
			local onEvent = f:GetScript("OnEvent")
			if onEvent then onEvent(f, "CVAR_UPDATE", "autoLootDefault", "1") end
		end
		assert.is_true(env.BagBouncerDB.autoLoot)
		assert.equals("0", cvar) -- the game's stays off: Bag Bouncer loots
	end)

	it("asks before a conflicting list change, and moves the item on yes", function()
		local ns = loadAll()
		local asked
		ns.ConfirmYesNo = function(text, onYes) asked = { text = text, onYes = onYes } end
		-- The Hearthstone is on the never-destroy list, and Common quality is protected
		env.SlashCmdList.BAGBOUNCER("junk 6948")
		assert.is_nil(env.BagBouncerDB.blacklist[6948]) -- not yet: it asked
		assert.truthy(asked.text:find("never%-destroy list"))
		assert.truthy(asked.text:find("quality"))
		asked.onYes()
		assert.is_true(env.BagBouncerDB.blacklist[6948])
		assert.is_nil(env.BagBouncerDB.whitelist[6948])
		env.SlashCmdList.BAGBOUNCER("unjunk 6948")
		assert.is_nil(env.BagBouncerDB.blacklist[6948])
	end)

	it("adds without asking when nothing conflicts", function()
		local ns = loadAll()
		ns.ConfirmYesNo = function() error("shouldn't ask") end
		env.SlashCmdList.BAGBOUNCER("bank 6948")
		assert.is_true(env.BagBouncerDB.bank.items[6948])
		assert.truthy(printed[#printed]:find("bank is off")) -- but says what to turn on
	end)
end)
