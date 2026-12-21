-- Blueprint Shopping List: live updates and bag counts
--
-- The blueprint's "missing" numbers come from the server when the list loads. After that,
-- this file keeps them current on its own:
--   * House chest changes (bought, looted, crafted, placed, destroyed) come in through the
--     housing storage events. Each piece's owned count is compared with what it was at load time.
--   * Decor items and dyes sitting in your bags are counted too, shown as Owned (In Bag) / Total.
-- A few seconds after things settle, the list is quietly re-checked with the server.

local ADDON, ns = ...
local BSL = ns.BSL
local CT = Enum.HousingBlueprintContentType
local DECOR_ENTRY = Enum.HousingCatalogEntryType.Decor

local Live = {}
ns.Live = Live

local NUM_BAGS = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) -- backpack is 0, reagent bag is the last

local decorForItem = {}  -- [itemID] = decorID or false (cache: is this item a decor item?)

local function DecorIDForItem(itemID)
	local cached = decorForItem[itemID]
	if cached ~= nil then return cached or nil end
	local ci = C_HousingCatalog.GetCatalogEntryInfoByItem(itemID)
	local id = (ci and ci.entryType == DECOR_ENTRY) and ci.recordID or false
	decorForItem[itemID] = id
	return id or nil
end
ns.DecorIDForItem = DecorIDForItem

-- Counts decor items in your bags: { [decorID] = count }
function Live:ScanBags()
	local counts = {}
	for bag = 0, NUM_BAGS do
		local slots = C_Container.GetContainerNumSlots(bag) or 0
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID then
				local decorID = DecorIDForItem(info.itemID)
				if decorID then counts[decorID] = (counts[decorID] or 0) + (info.stackCount or 1) end
			end
		end
	end
	return counts
end

local function BagOnlyCount(itemID)
	return C_Item.GetItemCount(itemID, false, false, false, false) or 0
end

-- Updates every row's missing/have/inBag from current storage and bags.
function Live:Apply(list)
	list = list or BSL.list
	if not list then return end
	local bags = self:ScanBags()
	for _, row in ipairs(list.buyable) do
		if row.type == CT.Decor then
			local serverMissing = row.serverMissing or row.missing
			local ci = C_HousingCatalog.GetCatalogEntryInfoByRecordID(DECOR_ENTRY, row.id)
			-- During a loading screen the catalog can answer with nothing (or zeros). Then keep
			-- what we had, instead of snapping back to the old count and "re-gaining" it after.
			if not ci or ((ci.totalNumStored or 0) + (ci.remainingRedeemable or 0) + (ci.totalNumPlaced or 0)) == 0 and (row.baseOwned or 0) > 0 then
				serverMissing = nil
			elseif row.baseOwned then
				row.stored = (ci.totalNumStored or 0) + (ci.remainingRedeemable or 0)
				row.placed = ci.totalNumPlaced or 0
				local gained = (row.stored + row.placed) - row.baseOwned
				serverMissing = math.max(0, math.min(row.total, (row.serverMissing or 0) - gained))
			end
			if serverMissing then
				row.inBag = (ns.db.settings.countBags ~= false) and (bags[row.id] or 0) or 0
				-- Pieces in your bags count as owned: you don't need to buy them.
				row.missing = math.max(0, serverMissing - row.inBag)
				row.have = row.total - row.missing
			end
		elseif row.type == CT.Dye then
			-- Dyes are normal items, so the server already counted the ones you had.
			local now = ns.ItemCount(row.id)
			local gained = now - (row.baseCount or now)
			row.missing = math.max(0, math.min(row.total, (row.serverMissing or row.missing) - gained))
			row.have = row.total - row.missing
			row.inBag = math.min(row.have, BagOnlyCount(row.id))
		end
	end
end

---------------------------------------------------------------------------
-- Event handling
---------------------------------------------------------------------------
local applyPending = false
local resyncTimer
local quietUntil = 0          -- no chat messages until then (after a loading screen)
local peak, peakList = {}, nil -- the most of each piece we've already told you about

-- True only the first time you reach a new count of a piece, so counts that dip and
-- come back (loading screens, moving decor around) don't get announced again.
local function IsNewHigh(row)
	local code = BSL.list and BSL.list.code
	if peakList ~= code then peak, peakList = {}, code end
	local key = row.key or row.name
	if not key then return false end
	local best = peak[key]
	if best == nil or row.have > best then
		peak[key] = row.have
		return best ~= nil
	end
	return false
end
Live.IsNewHigh = IsNewHigh

local function BlizzardBlueprintWindowOpen()
	-- Asking the server for contents would cancel a request Blizzard's own blueprint window made.
	for _, name in ipairs({ "HousingBlueprintImportFrame", "HousingBlueprintContentListFrame", "HousingBlueprintExportFrame" }) do
		local f = _G[name]
		if f and f:IsShown() then return true end
	end
	return false
end

local function ScheduleResync()
	if resyncTimer then resyncTimer:Cancel() end
	resyncTimer = C_Timer.NewTimer(4, function()
		resyncTimer = nil
		if not BSL.list or BSL.pendingCode then return end
		if InCombatLockdown() or BlizzardBlueprintWindowOpen() then
			ScheduleResync() -- try again later
			return
		end
		BSL:Reload(true)
	end)
end

local function QueueApply(resync)
	if not BSL.list then return end
	if resync then ScheduleResync() end
	if applyPending then return end
	applyPending = true
	C_Timer.After(0.3, function()
		applyPending = false
		if not BSL.list then return end
		for _, row in ipairs(BSL.list.buyable) do IsNewHigh(row) end -- remember where we start
		local before = {}
		for i, row in ipairs(BSL.list.buyable) do before[i] = row.missing end
		Live:Apply()
		-- Say when something on the list gets ticked off (only real progress, never after a loading screen).
		local quiet = GetTime() < quietUntil or ns.db.settings.liveMessages == false
		for i, row in ipairs(BSL.list.buyable) do
			local isNew = IsNewHigh(row)
			if not quiet and isNew and (before[i] or 0) > 0 and row.missing < before[i] and not row.ignored then
				local done = row.missing == 0
				ns.Print(("%s %s(%d / %d)|r%s"):format(row.name or "?", done and "|cff5ce65c" or "|cffffd100", row.have, row.total, done and " - done!" or ""))
			end
		end
		BSL:Recompute()
	end)
end

local HOUSING_EVENTS = {
	"HOUSING_STORAGE_UPDATED",
	"HOUSING_STORAGE_ENTRY_UPDATED",
	"HOUSE_DECOR_ADDED_TO_CHEST",
	"NEW_HOUSING_ITEM_ACQUIRED",
	"HOUSING_DECOR_REMOVED",
	"HOUSING_DECOR_PLACE_SUCCESS",
	"HOUSING_NUM_DECOR_PLACED_CHANGED",
}

local f = CreateFrame("Frame")
for _, e in ipairs(HOUSING_EVENTS) do
	pcall(f.RegisterEvent, f, e) -- pcall in case Blizzard renames one
end
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("LOADING_SCREEN_ENABLED")
f:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
		-- Teleports and zoning reshuffle bags and storage; update quietly for a bit.
		quietUntil = GetTime() + 10
		return
	elseif event == "BAG_UPDATE_DELAYED" then
		QueueApply(false)
	else
		QueueApply(true)
	end
end)
