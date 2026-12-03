-- Loads addon files the way the game does: each gets (addon name, shared ns).
local helper = {}

function helper.load(file, ns)
	ns = ns or {}
	local chunk = assert(loadfile(file))
	chunk("BagBouncer", ns)
	return ns
end

-- Settings as a fresh install has them
function helper.settings(overrides)
	local ns = helper.load("Defaults.lua")
	local Rules = helper.load("Rules.lua").Rules
	local s = Rules.FillDefaults({}, ns.DEFAULTS, ns.LIST_KEYS)
	for k, v in pairs(overrides or {}) do s[k] = v end
	return s
end

return helper
