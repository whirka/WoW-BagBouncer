-- Bag Bouncer: loot toasts. A short stack of cards (icon, name in its quality
-- colour, what happened) that slide in, stay a few seconds and fade out.
-- Looted items come from the loot chat messages, so items looted by hand show
-- too; exchanges and destroys come from Loot.lua and Destroy.lua.

local _, ns = ...
local Rules = ns.Rules

local WIDTH, HEIGHT, GAP, MAX_SHOWN = 280, 42, 4, 6
local FADE_IN, FADE_OUT, SLIDE = 0.2, 0.6, 24

local KINDS = {
	looted = { tag = nil, color = { 0.6, 0.9, 0.6 } },
	exchanged = { tag = "Exchanged", color = { 1, 0.82, 0.2 } },
	destroyed = { tag = "Destroyed", color = { 1, 0.3, 0.3 } },
	dryrun = { tag = "Dry run", color = { 0.4, 0.75, 1 } },
	warning = { tag = "Warning", color = { 1, 0.55, 0.1 } },
	-- dest: an arrow and this icon at the right (where the item went)
	banked = { tag = "Moved to the bank", color = { 0.4, 0.75, 1 }, dest = "Interface\\Icons\\INV_Box_02" },
	sold = { tag = "Sold", color = { 1, 0.82, 0 }, dest = "Interface\\Icons\\INV_Misc_Coin_01" },
}

local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"

local holder = CreateFrame("Frame", "BagBouncerToasts", UIParent)
holder:SetSize(WIDTH, 1)
holder:SetFrameStrata("HIGH")

local shown, pool = {}, {}

local function Place()
	local pos = Rules.TOAST_POSITIONS[ns.db and ns.db.toasts.position] or Rules.TOAST_POSITIONS.lowerright
	holder:ClearAllPoints()
	holder:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
	return pos
end
ns.PlaceToasts = Place

-- Newest first: growing up, the newest is lowest; growing down, it's highest
local function Layout()
	local pos = Place()
	for i, t in ipairs(shown) do
		local offset = (i - 1) * (HEIGHT + GAP)
		t.anchor = pos.grow == "up" and "BOTTOM" or "TOP"
		t.offsetY = pos.grow == "up" and offset or -offset
	end
end

local function Release(t)
	t:Hide()
	for i, s in ipairs(shown) do
		if s == t then table.remove(shown, i) break end
	end
	table.insert(pool, t)
	Layout()
end

local function OnUpdate(t, elapsed)
	t.age = t.age + elapsed
	local duration = (ns.db and ns.db.toasts.duration) or 4
	local alpha, slide = 1, 0
	if t.age < FADE_IN then
		local p = t.age / FADE_IN
		alpha, slide = p, (1 - p) * SLIDE
	elseif t.age > duration + FADE_OUT then
		return Release(t)
	elseif t.age > duration then
		alpha = 1 - (t.age - duration) / FADE_OUT
	end
	t:SetAlpha(alpha)
	t:ClearAllPoints()
	t:SetPoint(t.anchor, holder, t.anchor, slide, t.offsetY)
end

local function NewToast()
	local t = CreateFrame("Frame", nil, holder)
	t:SetSize(WIDTH, HEIGHT)

	t.bg = t:CreateTexture(nil, "BACKGROUND")
	t.bg:SetAllPoints()
	t.bg:SetColorTexture(0.04, 0.04, 0.06, 0.82)

	t.bar = t:CreateTexture(nil, "BORDER")
	t.bar:SetPoint("TOPLEFT")
	t.bar:SetPoint("BOTTOMLEFT")
	t.bar:SetWidth(3)

	t.icon = t:CreateTexture(nil, "ARTWORK")
	t.icon:SetSize(32, 32)
	t.icon:SetPoint("LEFT", 9, 0)
	t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	t.count = t:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	t.count:SetPoint("BOTTOMRIGHT", t.icon, "BOTTOMRIGHT", 2, -1)

	t.name = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	t.name:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 8, -1)
	t.name:SetPoint("RIGHT", t, "RIGHT", -8, 0)
	t.name:SetJustifyH("LEFT")
	t.name:SetWordWrap(false)

	t.tag = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.tag:SetPoint("BOTTOMLEFT", t.icon, "BOTTOMRIGHT", 8, 1)
	t.tag:SetJustifyH("LEFT")
	t.tag:SetWordWrap(false)

	-- Where the item went (only some kinds): arrow, then an icon at the right
	t.dest = t:CreateTexture(nil, "ARTWORK")
	t.dest:SetSize(26, 26)
	t.dest:SetPoint("RIGHT", -8, 0)
	t.dest:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	t.arrow = t:CreateTexture(nil, "ARTWORK")
	t.arrow:SetSize(16, 16)
	t.arrow:SetPoint("RIGHT", t.dest, "LEFT", -4, 0)
	t.arrow:SetTexture(ARROW)

	t:SetScript("OnUpdate", OnUpdate)
	return t
end

-- Shows a toast.
-- info: from ns.ItemInfo; kind: a key of KINDS ("looted", "exchanged",
-- "destroyed", "banked", "sold", "dryrun", "warning");
-- text: the second line (what happened), optional
function ns.Toast(kind, info, count, text)
	local db = ns.db
	if not (db and db.toasts.enabled and info) then return end
	if kind ~= "dryrun" and db.toasts[kind] == false then return end
	local k = KINDS[kind] or KINDS.looted

	local t = table.remove(pool) or NewToast()
	t.age = 0
	t:SetAlpha(0)
	t.icon:SetTexture(info.icon or 134400) -- (question mark)
	t.count:SetText((count or 1) > 1 and count or "")
	local r, g, b = ns.QualityColor(info.quality)
	t.name:SetText(info.name or ns.ItemText(info))
	t.name:SetTextColor(r, g, b)
	t.bar:SetColorTexture(r, g, b, 1)
	local line = k.tag and ("|cff%02x%02x%02x%s|r"):format(k.color[1] * 255, k.color[2] * 255, k.color[3] * 255, k.tag) or ""
	if text and text ~= "" then line = line ~= "" and (line .. ": " .. text) or text end
	t.tag:SetText(line)
	-- The text stops short of the arrow when there is one
	t.dest:SetShown(k.dest ~= nil)
	t.arrow:SetShown(k.dest ~= nil)
	if k.dest then t.dest:SetTexture(k.dest) end
	local right = k.dest and t.arrow or t
	local rightPoint = k.dest and "LEFT" or "RIGHT"
	t.name:SetPoint("RIGHT", right, rightPoint, -8, 0)
	t.tag:SetPoint("RIGHT", right, rightPoint, -8, 0)

	table.insert(shown, 1, t)
	while #shown > MAX_SHOWN do Release(shown[#shown]) end
	Layout()
	t:Show()
	OnUpdate(t, 0)
end

-- Looted items, from chat ------------------------------------------------------

local patterns
local function LootPatterns()
	if patterns then return patterns end
	patterns = {}
	-- Ones with a count first: they'd also match the plain ones
	for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }) do
		local fmt = _G[name]
		if type(fmt) == "string" then table.insert(patterns, Rules.FormatToPattern(fmt)) end
	end
	return patterns
end

-- Items Bag Bouncer is about to destroy or has toasted itself: their "you
-- receive loot" message shouldn't make a second toast. [id] = expiry time
local quiet = {}
function ns.QuietNextLoot(id)
	if id then quiet[id] = GetTime() + 3 end
end

local chat = CreateFrame("Frame")
chat:RegisterEvent("CHAT_MSG_LOOT")
chat:SetScript("OnEvent", function(_, _, msg)
	if not (ns.db and ns.db.toasts.enabled) then return end
	local link, count = Rules.ParseLootMessage(msg, LootPatterns())
	if not link then return end
	local info = ns.ItemInfo(link)
	if quiet[info.id] then
		local expires = quiet[info.id]
		quiet[info.id] = nil
		if expires > GetTime() then return end
	end
	ns.Toast("looted", info, count)
end)

-- /bb toast ---------------------------------------------------------------------

function ns.TestToasts()
	local samples = {
		{ "looted", 6948, 1 }, -- Hearthstone
		{ "exchanged", 4306, 2, "replaced Broken Fang" }, -- Silk Cloth
		{ "destroyed", 3300, 1, "on your always-destroy list" }, -- Rabbit's Foot
		{ "banked", 2318, 12 }, -- Light Leather
		{ "sold", 4865, 3, "5c" }, -- Ruined Pelt
		{ "dryrun", 2589, 3, "would leave on the corpse" }, -- Linen Cloth
	}
	local wasOn = ns.db.toasts.enabled
	ns.db.toasts.enabled = true
	for _, s in ipairs(samples) do ns.Toast(s[1], ns.ItemInfo(s[2]), s[3], s[4]) end
	ns.db.toasts.enabled = wasOn
end

ns.OnLoad(Place)
