-- Bag Bouncer: sparkles for corpses you've opened.
--
-- Addons can't draw on a corpse in the world, so the sparkle shows in a fixed
-- spot near your character while the corpse is under the mouse, your target or
-- the gamepad's soft target, and the corpse's tooltip says the same. A
-- corpse's state is taken when its loot window closes (what's on a corpse
-- can't be known before it's opened):
--   the best quality left, from Uncommon up (green, blue, purple, orange)
--   gold: something your rules would loot is still there (e.g. bags were full)
--   gray: only loot your rules leave is still there
-- An emptied corpse shows nothing.

local _, ns = ...
local Rules = ns.Rules

local SIZE = 56
local KEEP_FOR = 15 * 60 -- seconds a corpse is remembered (corpses despawn sooner)
local CHECK_EVERY = 0.15
local MAX_LISTED = 6 -- items listed in a corpse's tooltip
local UNITS = { "mouseover", "softinteract", "target" }
local STAR = "Interface\\Cooldown\\star4"
local GOLD = { 1, 0.82, 0 }
local GRAY = { 0.62, 0.62, 0.62 }

local corpses = {} -- [guid] = { kind, best, time }
local seen = {} -- GUIDs in the open loot window
local current = {} -- [guid] = { items still on it } in the open loot window

-- Some values are secret on this client: testing one errors, so drop them
local function Plain(v)
	if issecretvalue and issecretvalue(v) then return nil end
	return v
end

local function Enabled()
	local db = ns.db
	return db and db.enabled and db.sparkles and (db.sparkles.enabled or db.sparkles.tooltip)
end

local function ColorOf(rec)
	if rec.kind == "quality" then return { ns.QualityColor(rec.best.quality) } end
	if rec.kind == "loot" then return GOLD end
	return GRAY
end

-- The loot window -----------------------------------------------------------------

-- A dead unit the window is probably for, when the game doesn't say per slot
local function WindowCorpse()
	for i = #UNITS, 1, -1 do
		local ok, dead = pcall(UnitIsDead, UNITS[i])
		if ok and Plain(dead) == true then
			local ok2, guid = pcall(UnitGUID, UNITS[i])
			guid = ok2 and Plain(guid)
			if type(guid) == "string" then return guid end
		end
	end
	return nil
end

local function SlotSources(slot, fallback)
	local list = {}
	if GetLootSourceInfo then
		local sources = { pcall(GetLootSourceInfo, slot) } -- ok, guid, count, guid, count...
		if sources[1] then
			for i = 2, #sources, 2 do
				local guid = Plain(sources[i])
				if type(guid) == "string" then table.insert(list, guid) end
			end
		end
	end
	if #list == 0 and fallback then table.insert(list, fallback) end
	return list
end

-- What's on each corpse in the open loot window, right now
function ns.NoteLootState()
	if not Enabled() then return end
	local slots = ns.LootSlots
	local db = ns.db
	local fallback = WindowCorpse()
	local now = {}
	for slot = 1, GetNumLootItems() do
		local sources = SlotSources(slot, fallback)
		for _, guid in ipairs(sources) do seen[guid] = true end
		if slots.Filled(slot) then
			local entry
			if slots.IsItem(slot) then
				local info = slots.Describe(slot)
				entry = info and {
					quality = info.quality, name = info.name, link = info.link, count = info.count,
					wouldLoot = Rules.WouldLoot(Rules.Classify(info, db), db, info.id),
				} or { wouldLoot = true }
			else
				-- Money, currency: the game names it ("12 Copper")
				local _, name, count = GetLootSlotInfo(slot)
				name = Plain(name)
				entry = { wouldLoot = true, name = type(name) == "string" and name:gsub("\n", " ") or nil, count = Plain(count) }
			end
			if slots.LeftOnPurpose(slot) then entry.wouldLoot = false end
			for _, guid in ipairs(sources) do
				now[guid] = now[guid] or {}
				table.insert(now[guid], entry)
			end
		end
	end
	current = now
end

local function Forget(time)
	for guid, rec in pairs(corpses) do
		if time - rec.time > KEEP_FOR then corpses[guid] = nil end
	end
end

local function Commit()
	local time = GetTime()
	for guid in pairs(seen) do
		local kind, best = Rules.CorpseMark(current[guid])
		if kind == "empty" then
			corpses[guid] = nil
		else
			local pickUp = {}
			for _, it in ipairs(current[guid]) do
				if it.wouldLoot then table.insert(pickUp, it) end
			end
			corpses[guid] = { kind = kind, best = best, pickUp = pickUp, time = time }
		end
	end
	seen, current = {}, {}
	Forget(time)
end

-- The sparkle ----------------------------------------------------------------------

local sparkle = CreateFrame("Frame", "BagBouncerSparkle", UIParent)
sparkle:SetSize(SIZE, SIZE)
sparkle:SetFrameStrata("MEDIUM")
sparkle:EnableMouse(false)
sparkle:Hide()

local big = sparkle:CreateTexture(nil, "ARTWORK")
big:SetTexture(STAR)
big:SetBlendMode("ADD")
big:SetAllPoints()
local small = sparkle:CreateTexture(nil, "OVERLAY")
small:SetTexture(STAR)
small:SetBlendMode("ADD")
small:SetPoint("CENTER")
small:SetSize(SIZE * 0.55, SIZE * 0.55)

local function Place()
	local pos = Rules.SPARKLE_POSITIONS[ns.db and ns.db.sparkles.position] or Rules.SPARKLE_POSITIONS.above
	sparkle:ClearAllPoints()
	sparkle:SetPoint("CENTER", UIParent, "CENTER", pos.x, pos.y)
end
ns.PlaceSparkle = Place

local spin = 0
sparkle:SetScript("OnUpdate", function(_, elapsed)
	spin = spin + elapsed
	big:SetRotation(spin * 0.8)
	small:SetRotation(-spin * 1.6)
	local pulse = 0.65 + 0.35 * math.sin(spin * 4)
	big:SetAlpha(pulse)
	small:SetAlpha(1.3 - pulse)
end)

local function ShowColor(c)
	big:SetVertexColor(c[1], c[2], c[3])
	small:SetVertexColor(math.min(1, c[1] + 0.3), math.min(1, c[2] + 0.3), math.min(1, c[3] + 0.3))
	sparkle:Show()
end

-- The record for a unit, if it's a corpse you've opened
local function RecordFor(unit)
	local ok, guid = pcall(UnitGUID, unit)
	guid = ok and Plain(guid)
	if type(guid) ~= "string" or not corpses[guid] then return nil end
	local ok2, dead = pcall(UnitIsDead, unit)
	if not (ok2 and Plain(dead) == true) then return nil end -- (a living source: pick pocketing)
	return corpses[guid]
end

local testUntil = 0
local function Update()
	if GetTime() < testUntil then return end
	if not (Enabled() and ns.db.sparkles.enabled) or next(corpses) == nil then return sparkle:Hide() end
	for _, unit in ipairs(UNITS) do
		local rec = RecordFor(unit)
		if rec then return ShowColor(ColorOf(rec)) end
	end
	sparkle:Hide()
end

local ticker = CreateFrame("Frame")
local wait = 0
ticker:SetScript("OnUpdate", function(_, elapsed)
	wait = wait - elapsed
	if wait > 0 then return end
	wait = CHECK_EVERY
	Update()
end)

-- /bb sparkle and the options' test button: each colour in turn
function ns.TestSparkle()
	Place()
	local colors = { { ns.QualityColor(5) }, { ns.QualityColor(4) }, { ns.QualityColor(3) }, { ns.QualityColor(2) }, GOLD, GRAY }
	testUntil = GetTime() + #colors * 0.8
	for i, c in ipairs(colors) do
		C_Timer.After((i - 1) * 0.8, function() ShowColor(c) end)
	end
	C_Timer.After(#colors * 0.8, function() sparkle:Hide() end)
end

-- The corpse's tooltip ---------------------------------------------------------------

local function Hex(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

local function TooltipText(rec)
	local c = ColorOf(rec)
	if rec.kind == "quality" then
		return Hex(c) .. (rec.best.name or "An item") .. "|r is still on this corpse"
	elseif rec.kind == "loot" then
		return Hex(c) .. "Still has loot you'd pick up|r"
	end
	return Hex(c) .. "Only loot you wouldn't pick up is left|r"
end

local function AddTooltipLine(tooltip)
	if not (Enabled() and ns.db.sparkles.tooltip) or next(corpses) == nil then return end
	local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
	unit = ok and Plain(unit)
	if type(unit) ~= "string" then return end
	local rec = RecordFor(unit)
	if not rec then return end
	tooltip:AddLine("|cff66ccffBag Bouncer:|r " .. TooltipText(rec), 1, 1, 1, true)
	-- What you'd pick up, a few at most
	local list = rec.pickUp or {}
	if #list == 0 then return end
	if rec.kind == "quality" then tooltip:AddLine("You'd pick up:", 0.8, 0.8, 0.8) end
	for i, it in ipairs(list) do
		if i > MAX_LISTED and #list > MAX_LISTED + 1 then
			tooltip:AddLine(("  and %d more"):format(#list - MAX_LISTED), 0.8, 0.8, 0.8)
			break
		end
		local text = "  " .. (it.name or "Something")
		if it.quality and (it.count or 1) > 1 then text = text .. " x" .. it.count end
		local r, g, b = 1, 0.82, 0 -- money and the like: gold
		if it.quality then r, g, b = ns.QualityColor(it.quality) end
		tooltip:AddLine(text, r, g, b)
	end
end

local function HookTooltips()
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
			if tooltip == GameTooltip then AddTooltipLine(tooltip) end
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		GameTooltip:HookScript("OnTooltipSetUnit", AddTooltipLine)
	end
end

-- Events ---------------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("LOOT_READY")
f:RegisterEvent("LOOT_SLOT_CLEARED")
f:RegisterEvent("LOOT_CLOSED")
f:SetScript("OnEvent", function(_, event)
	if event == "LOOT_CLOSED" then
		if next(seen) then Commit() end
	elseif event == "LOOT_READY" or event == "LOOT_SLOT_CLEARED" then
		ns.NoteLootState()
	end
end)

ns.OnLoad(function()
	Place()
	HookTooltips()
end)
