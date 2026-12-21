-- Blueprints.lua — saved, named blueprints, and one combined list of all of them.
--
-- ns.db.blueprints = { { code = "...", name = "My cottage", inAll = true }, ... }
-- ns.db.view       = the code you're looking at, or "*" for the combined list.
local ADDON, ns = ...
local BSL = ns.BSL
local CT = Enum.HousingBlueprintContentType

local BP = {}
ns.Blueprints = BP
local ALL = "*"
BP.ALL = ALL

local function List()
	ns.db.blueprints = ns.db.blueprints or {}
	return ns.db.blueprints
end

function BP:All() return List() end

function BP:Find(code)
	for i, bp in ipairs(List()) do
		if bp.code == code then return bp, i end
	end
end

function BP:NameFor(code)
	if code == ALL then return "All saved blueprints" end
	local bp = self:Find(code)
	return bp and bp.name or nil
end

function BP:Save(code, name)
	if not code or code == ALL then return end
	name = name and strtrim(name) or ""
	if name == "" then name = "Blueprint " .. (#List() + 1) end
	local bp = self:Find(code)
	if bp then bp.name = name
	else table.insert(List(), { code = code, name = name, inAll = true }) end
	ns.Print(("Saved \"%s\"."):format(name))
	if ns.UI then ns.UI:Refresh() end
end

function BP:Rename(code, name)
	local bp = self:Find(code)
	name = name and strtrim(name) or ""
	if bp and name ~= "" then bp.name = name end
	if BSL.list and BSL.list.code == code then BSL.list.name = bp and bp.name end
	if ns.UI then ns.UI:Refresh() end
end

function BP:Delete(code)
	local bp, i = self:Find(code)
	if not bp then return end
	table.remove(List(), i)
	ns.Print(("Removed \"%s\" from your saved blueprints."):format(bp.name))
	if BSL.list and BSL.list.combined then BSL:LoadCombined(true)
	elseif BSL.list and BSL.list.code == code then BSL.list.name = nil end
	if ns.UI then ns.UI:Refresh() end
end

function BP:SetInAll(code, on)
	local bp = self:Find(code)
	if not bp then return end
	bp.inAll = on and true or false
	if BSL.list and BSL.list.combined then BSL:LoadCombined(true) end
	if ns.UI then ns.UI:Refresh() end
end

function BP:IncludedCodes()
	local out = {}
	for _, bp in ipairs(List()) do
		if bp.inAll ~= false then table.insert(out, bp.code) end
	end
	return out
end

---------------------------------------------------------------------------
-- The combined list: ask the game for each blueprint in turn, then merge.
---------------------------------------------------------------------------
function BSL:LoadCombined(silent)
	local codes = BP:IncludedCodes()
	if #codes == 0 then
		if not silent then ns.Print("No saved blueprints to combine yet. Load a blueprint and save it first.") end
		return false
	end
	ns.db.view = ALL
	self.combine = { codes = codes, index = 0, parts = {}, silent = silent }
	if not silent then
		self.status = ("Loading %d blueprints ..."):format(#codes)
		if ns.UI then ns.UI:Refresh() end
	end
	self:CombineNext()
	return true
end

function BSL:CombineNext()
	local c = self.combine
	if not c then return end
	c.index = c.index + 1
	local code = c.codes[c.index]
	if not code then
		self.combine = nil
		self.pendingCode, self.silent = nil, nil
		self.status = nil
		if #c.parts == 0 then
			if not c.silent then ns.Print("None of your saved blueprints could be loaded.") end
			if ns.UI then ns.UI:Refresh() end
			return
		end
		self:Build(BP:Merge(c.parts))
		if ns.UI then
			if not c.silent then ns.UI:Show() end
			ns.UI:Refresh()
		end
		return
	end
	self.pendingCode = code
	self.silent = true
	C_HousingBlueprint.RequestBlueprintContents(code)
	-- If the game never answers, move on rather than waiting forever.
	local index = c.index
	C_Timer.After(10, function()
		if self.combine == c and c.index == index then
			self.pendingCode = nil
			self:CombinePart(nil, code)
		end
	end)
end

-- Called from Core's event handler while a combined load is running.
function BSL:CombinePart(info, failedCode)
	local c = self.combine
	if not c then return end
	if info then
		table.insert(c.parts, { info = info, name = BP:NameFor(info.shareCode) or info.shareCode })
	elseif failedCode and not c.silent then
		ns.Print(("Couldn't load \"%s\"; it's left out of the combined list."):format(BP:NameFor(failedCode) or failedCode))
	end
	self:CombineNext()
end

-- What you have of a piece, as far as one blueprint's answer can tell.
-- exact = true when that blueprint is short of it (then have = total - missing exactly).
local function HaveFrom(e)
	local total, missing = e.total or 0, e.numMissing or 0
	return math.max(0, total - missing), missing > 0
end

-- Merges several blueprints' contents into one, as if they were a single blueprint:
-- decor and dyes add up (you need enough for every house), unlocks count once.
function BP:Merge(parts)
	local merged = {
		shareCode = ALL, combined = true,
		unmetRequirementFlags = 0, blockingRequirementFlags = 0,
		contentGroups = {}, names = {},
	}
	local groups, entries = {}, {}
	for _, part in ipairs(parts) do
		local info = part.info
		table.insert(merged.names, part.name)
		merged.unmetRequirementFlags = bit.bor(merged.unmetRequirementFlags, info.unmetRequirementFlags or 0)
		merged.blockingRequirementFlags = bit.bor(merged.blockingRequirementFlags, info.blockingRequirementFlags or 0)
		merged.targetHouseGUID = merged.targetHouseGUID or info.targetHouseGUID
		for _, group in ipairs(info.contentGroups or {}) do
			for _, e in ipairs(group.entries or {}) do
				local ct = e.contentType or group.contentType
				local key = tostring(ct) .. ":" .. tostring(e.recordID)
				local m = entries[key]
				if not m then
					local g = groups[ct]
					if not g then
						g = { contentType = ct, entries = {} }
						groups[ct] = g
						table.insert(merged.contentGroups, g)
					end
					m = { contentType = ct, recordID = e.recordID, name = e.name, tooltip = e.tooltip,
						total = 0, numMissing = 0, usedBy = {}, haveExact = nil, haveAtLeast = 0, maxTotal = 0 }
					entries[key] = m
					table.insert(g.entries, m)
				end
				local total = e.total or 0
				table.insert(m.usedBy, { name = part.name, count = total })
				m.invalid = m.invalid or e.invalid
				local have, exact = HaveFrom(e)
				if ct == CT.Decor or ct == CT.Dye then
					m.total = m.total + total
					if exact then m.haveExact = have end
					m.haveAtLeast = math.max(m.haveAtLeast, have)
				else
					-- A room or house style is unlocked once for every blueprint.
					m.total = math.max(m.total, total)
					m.numMissing = math.max(m.numMissing, e.numMissing or 0)
				end
			end
		end
	end
	-- Missing = everything all blueprints need, less what you have.
	for _, m in pairs(entries) do
		if m.contentType == CT.Decor or m.contentType == CT.Dye then
			local have = m.haveExact
			if not have then
				-- Every blueprint was already covered: you have at least that much,
				-- and the catalog/bag count may show more.
				have = m.haveAtLeast
				if m.contentType == CT.Decor then
					local ci = C_HousingCatalog.GetCatalogEntryInfoByRecordID(Enum.HousingCatalogEntryType.Decor, m.recordID)
					if ci then have = math.max(have, (ci.totalNumStored or 0) + (ci.remainingRedeemable or 0) + (ci.totalNumPlaced or 0)) end
				else
					have = math.max(have, ns.ItemCount(m.recordID))
				end
			end
			m.numMissing = math.max(0, m.total - have)
		end
	end
	return merged
end
