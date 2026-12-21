-- Blueprint Shopping List: core data
-- Loads a Housing Blueprint share code, works out what you own and what's missing,
-- where each missing piece comes from, what it costs, and what's still locked.

local ADDON, ns = ...

local BSL = CreateFrame("Frame")
ns.BSL = BSL
BSL.list = nil          -- the current, computed shopping list
BSL.pendingCode = nil   -- share code we're waiting on the server for

local CT = Enum.HousingBlueprintContentType
local DECOR_ENTRY = Enum.HousingCatalogEntryType.Decor

ns.PREFIX = "|cff66ccffBlueprint Shopping List|r: "
function ns.Print(msg) print(ns.PREFIX .. tostring(msg)) end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local function InitDB()
	BlueprintShoppingListDB = BlueprintShoppingListDB or {}
	local db = BlueprintShoppingListDB
	db.vendors = db.vendors or {}     -- [key] = { [vendorKey] = record }  (learned at merchants)
	db.recent = db.recent or {}       -- recent share codes, newest first
	db.settings = db.settings or { showOwned = false, useAuctionPrices = true }
	db.ignored = db.ignored or {}     -- [key] = true: items you've chosen not to buy (all blueprints)
	ns.db = db                        -- must be set before anything below reads ns.db
	if ns.ApplyDefaults then ns.ApplyDefaults() end
end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function StripCodes(s)
	if not s then return s end
	s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	s = s:gsub("|H.-|h(.-)|h", "%1")
	return s
end
ns.StripCodes = StripCodes

local function StripIcons(s)
	if not s then return s end
	return (s:gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

function ns.FormatMoney(copper)
	copper = math.floor((copper or 0) + 0.5)
	if GetMoneyString then return GetMoneyString(copper, true) end
	return C_CurrencyInfo.GetCoinTextureString(copper)
end

function ns.CurrencyString(id, amount)
	local info = C_CurrencyInfo.GetCurrencyInfo(id)
	if not info then return BreakUpLargeNumbers(amount) .. " currency #" .. id end
	return ("%s |T%d:0|t %s"):format(BreakUpLargeNumbers(amount), info.iconFileID or 0, info.name or "")
end

-- Short form for tight spots: "200 [icon]" (the name goes in a tooltip).
function ns.CurrencyShort(id, amount)
	local info = C_CurrencyInfo.GetCurrencyInfo(id)
	return ("%s |T%d:0|t"):format(BreakUpLargeNumbers(amount), info and info.iconFileID or 134400)
end

-- Gold only, rounded up (no silver/copper), for summaries.
function ns.FormatGold(copper)
	local g = math.ceil((copper or 0) / 10000)
	return ns.FormatMoney(g * 10000)
end

function ns.ItemCostString(itemID, amount)
	local name = C_Item.GetItemNameByID(itemID) or ("item:" .. itemID)
	local icon = C_Item.GetItemIconByID(itemID) or 134400
	return ("%d |T%d:0|t %s"):format(amount, icon, name)
end

function ns.ItemCount(itemID)
	-- bags + bank + reagent bank + warband bank
	return C_Item.GetItemCount(itemID, true, false, true, true) or 0
end

local function CurrencyQuantity(id)
	local info = C_CurrencyInfo.GetCurrencyInfo(id)
	return info and info.quantity or 0
end
ns.CurrencyQuantity = CurrencyQuantity

local function EnumName(enumTable, value)
	if not enumTable then return tostring(value) end
	for k, v in pairs(enumTable) do
		if v == value then return k end
	end
	return tostring(value)
end

-- Pulls a share code out of whatever the user pasted: a raw code, a chat link, or junk around it.
function ns.ExtractCode(input)
	if not input then return nil end
	input = strtrim(input)
	if input == "" then return nil end
	local H = C_HousingBlueprint
	if H.UpdateBlueprintStringFromInput then
		local ok, updated = pcall(H.UpdateBlueprintStringFromInput, input)
		if ok and updated and updated ~= "" and H.IsShareCodeValid(updated) then return updated end
	end
	if H.IsShareCodeValid(input) then return input end
	-- Look inside a hyperlink: |Htype:arg1:arg2|h[...]|h
	local linkData = input:match("|H(.-)|h")
	if linkData then
		for part in linkData:gmatch("[^:]+") do
			if H.IsShareCodeValid(part) then return part end
		end
	end
	for token in input:gmatch("[%w%+/=]+") do
		if #token >= 16 and H.IsShareCodeValid(token) then return token end
	end
	return nil
end

---------------------------------------------------------------------------
-- Parsing the catalog's "where to get it" text
---------------------------------------------------------------------------
-- Money in source text shows as a number followed by a coin icon (|T...|t or |A...|a).
local function ParseMoney(s)
	if not s then return nil end
	local total, found = 0, false
	for num, kind, tex in s:gmatch("([%d%.,]+)%s*|([TA])([^|]+)|[ta]") do
		local n = tonumber((num:gsub("[%.,]", "")))
		local t = tex:lower()
		if n then
			if t:find("gold") then total = total + n * 10000; found = true
			elseif t:find("silver") then total = total + n * 100; found = true
			elseif t:find("copper") then total = total + n; found = true
			end
		end
	end
	if found then return total end
	-- Plain text fallback: "500 Gold" / "500g"
	local g = s:match("([%d%.,]+)%s*[Gg]old") or s:match("([%d%.,]+)%s*g%f[%A]")
	if g then return (tonumber((g:gsub("[%.,]", ""))) or 0) * 10000 end
	return nil
end

-- Currencies in source text: "1200 |T<icon>|t", a |Hcurrency:ID|h link, or "1200 Resonance Crystals".
-- The icon/name -> currency index is built once, the first time it's needed.
local currencyByIcon, currencyByName
local function BuildCurrencyIndex()
	currencyByIcon, currencyByName = {}, {}
	if not (C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return end
	for id = 1, 5000 do
		local info = C_CurrencyInfo.GetCurrencyInfo(id)
		if info and info.name and info.name ~= "" then
			local known = info.discovered or (info.quantity or 0) > 0
			local icon = info.iconFileID
			-- Several currencies can share an icon: prefer one you've seen.
			if icon and (not currencyByIcon[icon] or (known and not currencyByIcon[icon].known)) then
				currencyByIcon[icon] = { id = id, known = known }
			end
			local n = info.name:lower()
			if not currencyByName[n] or (known and not currencyByName[n].known) then
				currencyByName[n] = { id = id, known = known }
			end
		end
	end
end

local function IconToFileID(tex)
	tex = tex:match("^([^:]+)") or tex
	local n = tonumber(tex)
	if n then return n end
	if GetFileIDFromPath then return GetFileIDFromPath(tex) end
	return nil
end

local COIN_WORDS = { "gold", "silver", "copper", "coin" }
function ns.ParseCurrencyCosts(raw)
	local out = {}
	if not raw or raw == "" then return out end
	local seen = {}
	local function Add(id, num)
		local n = tonumber((tostring(num):gsub("[%.,]", "")))
		if id and n and n > 0 and not seen[id] then
			seen[id] = true
			table.insert(out, { kind = "currency", id = id, amount = n })
		end
	end
	-- 1) Currency links.
	for num, id in raw:gmatch("([%d%.,]+)%s*|c?%x*|Hcurrency:(%d+)") do Add(tonumber(id), num) end
	for id, num in raw:gmatch("|Hcurrency:(%d+)[^|]*|h.-|h%s*x?%s*([%d%.,]+)") do Add(tonumber(id), num) end
	-- 2) A number followed by a (non-coin) icon.
	for num, tex in raw:gmatch("([%d%.,]+)%s*|T([^|]+)|t") do
		local low = tex:lower()
		local coin = false
		for _, w in ipairs(COIN_WORDS) do if low:find(w, 1, true) then coin = true break end end
		if not coin then
			if not currencyByIcon then BuildCurrencyIndex() end
			local fid = IconToFileID(tex)
			local hit = fid and currencyByIcon[fid]
			if hit then Add(hit.id, num) end
		end
	end
	-- 3) A number followed by a currency name.
	if #out == 0 then
		local plain = StripIcons(StripCodes(raw))
		for num, words in plain:gmatch("([%d%.,]+)%s+([%a][%a%s'%-]+)") do
			if not currencyByName then BuildCurrencyIndex() end
			local hit = currencyByName[strtrim(words):lower()]
			if hit then Add(hit.id, num) end
		end
	end
	return out
end

-- Words that mean "you have to do something first", not "go buy it".
local REQUIREMENT_KEYS = { "reputation", "renown", "achievement", "quest", "profession", "faction", "requires", "standing", "rank" }
local NONVENDOR_KEYS = { "drop", "quest", "achievement", "profession", "crafted", "treasure", "promotion", "shop", "trading post", "world event", "pvp" }

function ns.ParseSource(text)
	local out = { lines = {}, reqs = {}, methods = {} }
	if not text or text == "" then return out end
	text = text:gsub("|n", "\n")
	for rawLine in text:gmatch("[^\n]+") do
		local clean = StripCodes(rawLine)
		if clean:match("%S") then
			table.insert(out.lines, clean)
			local key, val = clean:match("^%s*([^:]+):%s*(.-)%s*$")
			if key then
				local k = key:lower()
				local plain = strtrim(StripIcons(val))
				-- Some decor lists several vendors (one per neighborhood, say). Each "Vendor:" line
				-- starts a new block; the zone and cost lines after it belong to that vendor.
				out.vendors = out.vendors or {}
				local block = out.vendors[#out.vendors]
				if k:find("vendor") then
					block = { vendor = plain }
					table.insert(out.vendors, block)
					if not out.vendor then out.vendor = plain end
				elseif k:find("zone") or k:find("location") then
					if not block then block = {}; table.insert(out.vendors, block) end
					block.zone = block.zone or plain
					if not out.zone then out.zone = plain end
				elseif k:find("cost") or k:find("price") then
					if not block then block = {}; table.insert(out.vendors, block) end
					if not block.costText then
						block.costText = val
						block.copper = ParseMoney(val)
						-- Use the raw line: currency links are stripped from "val".
						block.currencyCosts = ns.ParseCurrencyCosts(rawLine:match(":%s*(.*)$") or rawLine)
					end
					if not out.costText then
						out.costText = val
						out.copper = ParseMoney(val)
						out.currencyCosts = block.currencyCosts
					end
				else
					for _, word in ipairs(REQUIREMENT_KEYS) do
						if k:find(word, 1, true) then
							table.insert(out.reqs, { text = clean })
							break
						end
					end
					for _, word in ipairs(NONVENDOR_KEYS) do
						if k:find(word, 1, true) then
							table.insert(out.methods, clean)
							break
						end
					end
				end
			end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Optional auction house prices (Auctionator or TSM)
---------------------------------------------------------------------------
function ns.AuctionPrice(itemID)
	if not itemID or not ns.db.settings.useAuctionPrices then return nil end
	if Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID then
		local ok, price = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, ADDON, itemID)
		if ok and price and price > 0 then return price, "Auctionator" end
	end
	if TSM_API and TSM_API.GetCustomPriceValue then
		local ok, price = pcall(TSM_API.GetCustomPriceValue, "DBMinBuyout", "i:" .. itemID)
		if ok and price and price > 0 then return price, "TSM" end
	end
	-- Lowest price seen in your own Auction House searches.
	local seen = ns.SeenAuctionPrice and ns.SeenAuctionPrice(itemID)
	if seen then return seen, "your Auction House searches" end
	return nil
end

---------------------------------------------------------------------------
-- Resolving where a missing piece comes from
---------------------------------------------------------------------------
-- Best vendor we've personally visited that sells this key.
---------------------------------------------------------------------------
-- Default neighborhood: when something is sold in both Founder's Point and
-- Razorwind Shores, suggest the vendor in yours.
---------------------------------------------------------------------------
ns.NEIGHBORHOODS = { founders = "Founder's Point", razorwind = "Razorwind Shores" }

function ns.PreferredNeighborhood()
	local choice = ns.db and ns.db.settings.neighborhood or "auto"
	if ns.NEIGHBORHOODS[choice] then return ns.NEIGHBORHOODS[choice] end
	return UnitFactionGroup("player") == "Horde" and ns.NEIGHBORHOODS.razorwind or ns.NEIGHBORHOODS.founders
end

local function ZoneIs(text, name)
	if not text or not name then return false end
	return text:lower():find(name:lower(), 1, true) ~= nil
end
ns.ZoneIs = ZoneIs

local function IsNeighborhood(text)
	return ZoneIs(text, ns.NEIGHBORHOODS.founders) or ZoneIs(text, ns.NEIGHBORHOODS.razorwind)
end

function ns.BestScannedVendor(key)
	local byVendor = ns.db.vendors[key]
	if not byVendor then return nil end
	local pref = ns.PreferredNeighborhood()
	local function Score(rec)
		-- Your neighborhood first, then vendors you can buy from.
		local where = rec.mainZone or rec.zone
		return (ZoneIs(where, pref) and 2 or 0) + (rec.usable and 1 or 0)
	end
	local best
	for _, rec in pairs(byVendor) do
		if not best then
			best = rec
		else
			-- Then cheaper gold price, then most recent.
			local a, b = Score(rec), Score(best)
			if a > b or (a == b and (rec.copper or 0) < (best.copper or 0))
				or (a == b and (rec.copper or 0) == (best.copper or 0) and (rec.time or 0) > (best.time or 0)) then
				best = rec
			end
		end
	end
	return best
end

local function TrackingVendor(decorID)
	if not (C_ContentTracking and C_ContentTracking.GetCurrentTrackingTarget) then return nil end
	local ok, targetType, targetID = pcall(C_ContentTracking.GetCurrentTrackingTarget, Enum.ContentTrackingType.Decor, decorID)
	if not ok or targetType ~= Enum.ContentTrackingTargetType.Vendor or not targetID then return nil end
	local ok2, info = pcall(C_ContentTracking.GetVendorTrackingInfo, targetID)
	if ok2 and info and info.creatureName and info.creatureName ~= "" then return info end
	return nil
end

-- "Subzone, Zone" -> "Zone"
local function MainZone(z)
	if not z or z == "" then return nil end
	return strtrim(z:match(".*,%s*(.+)$") or z)
end
ns.MainZone = MainZone

-- Zones: group by the top-level zone (Ardenweald), not the specific area inside it
-- (Heart of the Forest). Uses the game's map tree: walk up from a map until the next
-- level up would be a continent.
local UMT = Enum.UIMapType or {}
local CONTINENT = UMT.Continent or 2
local ZONE = UMT.Zone or 3
local mapByName

local zoneNameCount = {}  -- how many separate zone maps share a name (Shadowmoon Valley = 2)
local function BuildMapIndex()
	mapByName = {}
	local ok, all = pcall(C_Map.GetMapChildrenInfo, 946, nil, true) -- 946 = the whole cosmos
	if not ok or not all then return end
	for _, m in ipairs(all) do
		local k = m.name and m.name:lower()
		if k and k ~= "" then
			local cur = mapByName[k]
			-- Prefer proper zone maps when several maps share a name.
			if not cur or (m.mapType == ZONE and cur.mapType ~= ZONE) then mapByName[k] = m end
			if m.mapType == ZONE then zoneNameCount[k] = (zoneNameCount[k] or 0) + 1 end
		end
	end
end

-- Big cities keep their own group (Dornogal stays Dornogal, not Isle of Dorn).
-- Blizzard flags city maps; the names below are a backup in case one isn't flagged.
local IS_CITY_FLAG = (Enum.UIMapFlag and Enum.UIMapFlag.IsCityMap) or 1048576
local KNOWN_CITIES = {
	["dornogal"] = true, ["valdrakken"] = true, ["oribos"] = true, ["silvermoon city"] = true,
	["dalaran"] = true, ["boralus"] = true, ["dazar'alor"] = true, ["shattrath city"] = true,
	["stormwind city"] = true, ["orgrimmar"] = true, ["ironforge"] = true, ["thunder bluff"] = true,
	["undercity"] = true, ["the exodar"] = true, ["darnassus"] = true, ["founder's point"] = true,
	["razorwind shores"] = true,
	-- Not cities, but zones of their own that Blizzard's map tree files under
	-- another zone (Undermine sits under The Ringing Deeps). Keep them separate.
	["undermine"] = true, ["siren isle"] = true, ["k'aresh"] = true, ["korthia"] = true,
	["zereth mortis"] = true, ["mechagon island"] = true, ["nazjatar"] = true,
}
local function IsCity(info)
	if not info then return false end
	if info.flags and bit.band(info.flags, IS_CITY_FLAG) ~= 0 then return true end
	return info.name and KNOWN_CITIES[info.name:lower()] or false
end
ns.IsCityMap = IsCity

-- Looks up a map by its name (e.g. "Ardenweald"). The second value is true when more than
-- one zone has that name (Shadowmoon Valley in Outland and in Draenor), so the name alone
-- can't say which one is meant.
function ns.MapByName(name)
	if not name then return nil end
	if not mapByName then BuildMapIndex() end
	local k = name:lower()
	return mapByName and mapByName[k], (zoneNameCount[k] or 0) > 1
end

-- Returns mapID, name of the top-level zone a map belongs to, or the city it's in.
function ns.TopZone(mapID)
	local info = mapID and C_Map.GetMapInfo(mapID)
	local guard = 0
	while info and guard < 8 do
		guard = guard + 1
		if IsCity(info) then break end
		local parent = info.parentMapID and info.parentMapID > 0 and C_Map.GetMapInfo(info.parentMapID)
		if not parent or (parent.mapType or 0) <= CONTINENT then break end
		info = parent
	end
	return info and info.mapID, info and info.name
end

-- "Heart of the Forest" -> "Ardenweald", "Heart of the Forest". Unknown names are kept as they are.
function ns.ResolveZone(text)
	local z = MainZone(text)
	if not z then return nil end
	if not mapByName then BuildMapIndex() end
	local m = mapByName and mapByName[z:lower()]
	if m then
		local _, top = ns.TopZone(m.mapID)
		if top and top ~= z then return top, z end
		return top or z, nil
	end
	return z, nil
end

-- The top-level zone you're standing in.
function ns.CurrentZone()
	local _, name = ns.TopZone(C_Map.GetBestMapForUnit("player"))
	return name or GetRealZoneText()
end

function BSL:ResolveSource(row)
	local src = { costs = {}, reqs = {} }
	row.source = src

	-- Catalog text is always useful for the tooltip.
	local parsed = ns.ParseSource(row.sourceText)
	src.parsed = parsed

	-- If the catalog lists a vendor in your default neighborhood, that's the one to suggest.
	local pref = ns.PreferredNeighborhood()
	local prefBlock
	for _, b in ipairs(parsed.vendors or {}) do
		if b.vendor and ZoneIs(b.zone, pref) then prefBlock = b; break end
	end
	local chosenBlock = prefBlock
	if not chosenBlock then
		for _, b in ipairs(parsed.vendors or {}) do
			if b.vendor then chosenBlock = b; break end
		end
	end

	-- 1) Something we saw with our own eyes at a merchant: exact price + exact requirements.
	local rec = row.key and ns.BestScannedVendor(row.key)
	-- ...unless it's in the other neighborhood and yours sells it too.
	if rec and prefBlock and not ZoneIs(rec.mainZone or rec.zone, pref) then rec = nil end
	if rec then
		src.kind = "scanned"
		src.vendor, src.zone = rec.vendor, rec.zone
		local main, sub = ns.ResolveZone(rec.mainZone or rec.zone)
		src.mainZone = main
		src.subZone = sub or rec.subZone
		src.copper = (rec.copper or 0) > 0 and rec.copper or nil
		src.stack = rec.stack or 1
		src.usable = rec.usable
		src.map, src.x, src.y = rec.map, rec.x, rec.y
		src.time = rec.time
		for _, c in ipairs(rec.costs or {}) do table.insert(src.costs, c) end
		for _, r in ipairs(rec.reqs or {}) do table.insert(src.reqs, r) end
		return src
	end

	-- 1b) A known fix for decor Blizzard's data puts at the wrong vendor (Overrides.lua).
	--     Prices still come from the catalog below.
	local fix = ns.SourceOverride and ns.SourceOverride(row)
	if fix then
		src.kind = "catalog"
		src.override = true
		src.vendor, src.zone = fix.vendor, fix.zone
		src.mainZone, src.subZone = ns.ResolveZone(fix.zone)
		src.map, src.x, src.y = fix.map, fix.x, fix.y
	end

	-- 2) The game's own content tracking (vendor name/zone, currency costs).
	if row.type == CT.Decor and not fix then
		local info = TrackingVendor(row.id)
		-- Tracking picks one seller; don't let it override your neighborhood's vendor.
		if info and prefBlock and not ZoneIs(info.zoneName, pref) then info = nil end
		if info then
			src.kind = "tracking"
			src.vendor, src.zone = info.creatureName, info.zoneName
			src.mainZone, src.subZone = ns.ResolveZone(info.zoneName)
			if info.currencyType and info.currencyType > 0 and info.cost then
				table.insert(src.costs, { kind = "currency", id = info.currencyType, amount = tonumber(info.cost) or 0 })
			end
		end
	end

	-- 3) The catalog source text (your neighborhood's vendor if it lists one, else the first).
	local block = chosenBlock or {}
	local bVendor, bZone = block.vendor or parsed.vendor, block.zone or parsed.zone
	if bVendor then
		src.kind = src.kind or "catalog"
		src.vendor = src.vendor or bVendor
		src.zone = src.zone or bZone
		if not src.mainZone then src.mainZone, src.subZone = ns.ResolveZone(bZone) end
	end
	if not src.copper and #src.costs == 0 then
		local copper, costText, currencies = block.copper, block.costText, block.currencyCosts
		if not costText then copper, costText, currencies = parsed.copper, parsed.costText, parsed.currencyCosts end
		src.copper = copper
		-- Currency prices (Resonance Crystals, etc.) count toward the totals too.
		for _, c in ipairs(currencies or {}) do table.insert(src.costs, c) end
		if not copper and #src.costs == 0 and costText then
			src.costText = costText -- a cost we couldn't recognise; shown as-is
		end
	end
	src.alternatives = (not src.override and parsed.vendors and #parsed.vendors > 1) and parsed.vendors or nil
	for _, r in ipairs(parsed.reqs) do table.insert(src.reqs, r) end

	-- 4) Not a vendor item: crafted, dropped, achievement, quest...
	if not src.vendor then
		src.kind = (#parsed.methods > 0) and "other" or "unknown"
		src.method = parsed.methods[1]
		local ah, ahSource = ns.AuctionPrice(row.itemID)
		if ah then
			src.kind = "auction"
			src.copper = ah
			src.ahSource = ahSource
		end
	end
	return src
end

---------------------------------------------------------------------------
-- Loading a blueprint
---------------------------------------------------------------------------
-- silent = a background refresh: no "Loading..." text, no window popping open.
function BSL:Load(input, silent)
	local code = ns.ExtractCode(input)
	if not code then
		if not silent then ns.Print("That doesn't look like a valid blueprint code.") end
		return false
	end
	if self.combine and silent then return true end -- a combined load is running; it'll refresh everything
	self.combine = nil
	self.pendingCode = code
	self.silent = silent and true or nil
	if not silent then
		ns.db.view = code
		self.status = "Loading blueprint " .. code .. " ..."
		if ns.UI then ns.UI:Refresh() end
	end
	C_HousingBlueprint.RequestBlueprintContents(code)
	if silent then return true end
	-- remember it
	local recent = ns.db.recent
	for i = #recent, 1, -1 do if recent[i] == code then table.remove(recent, i) end end
	table.insert(recent, 1, code)
	while #recent > 10 do table.remove(recent) end
	return true
end

function BSL:Reload(silent)
	if self.combine then return end -- already loading the combined list
	if self.list then
		if self.list.combined then self:LoadCombined(silent) else self:Load(self.list.code, silent) end
	elseif ns.db.view == "*" then self:LoadCombined(silent)
	elseif ns.db.view then self:Load(ns.db.view, silent)
	elseif ns.db.recent[1] then self:Load(ns.db.recent[1], silent) end
end

local REQUIREMENT_FLAG_TEXT = {
	InsufficientBudget = "Not enough placement budget in the target house",
	MissingRoom = "Rooms you haven't unlocked",
	MissingFixture = "Exterior fixtures you haven't unlocked",
	MissingDecor = "Decor you don't have",
	MissingDye = "Dyes you don't have",
	MismatchedExteriorFaction = "Exterior pieces are for the other faction",
	HouseTypeLocked = "House style you haven't unlocked",
	HouseSizeLocked = "House size you haven't unlocked",
}

local function DecodeFlags(flags)
	local out = {}
	if not flags or flags == 0 then return out end
	for name, bitValue in pairs(Enum.HousingBlueprintUnmetRequirementFlags) do
		if bit.band(flags, bitValue) ~= 0 then
			table.insert(out, { key = name, text = REQUIREMENT_FLAG_TEXT[name] or name })
		end
	end
	table.sort(out, function(a, b) return a.text < b.text end)
	return out
end

local BUDGET_NAMES = {
	[Enum.HousingBudgetType.RoomPlacement] = "Room budget",
	[Enum.HousingBudgetType.DecorPlacement] = "Decor budget",
	[Enum.HousingBudgetType.PetDecor] = "Pet decor budget",
}

function BSL:Build(info)
	local list = {
		code = info.shareCode,
		time = time(),
		buyable = {},     -- decor + dyes (things you acquire)
		unlocks = {},     -- rooms, fixtures, house types, other (things you unlock)
		budgets = {},
		unmet = DecodeFlags(info.unmetRequirementFlags),
		blocking = DecodeFlags(info.blockingRequirementFlags),
		hasHouse = info.targetHouseGUID ~= nil,
		combined = info.combined,
		names = info.names,            -- combined: the blueprints in it
	}
	list.name = info.combined and "All saved blueprints" or (ns.Blueprints and ns.Blueprints:NameFor(info.shareCode))

	local function AddBudgets(map, where)
		for budgetType, b in pairs(map or {}) do
			table.insert(list.budgets, {
				name = (BUDGET_NAMES[budgetType] or ("Budget " .. tostring(budgetType))) .. " (" .. where .. ")",
				cost = b.cost or 0, max = b.max, current = b.current,
			})
		end
	end
	if info.budgetInfo then
		AddBudgets(info.budgetInfo.interiorBudgets, "interior")
		AddBudgets(info.budgetInfo.exteriorBudgets, "exterior")
	end

	for _, group in ipairs(info.contentGroups or {}) do
		for _, e in ipairs(group.entries or {}) do
			local ct = e.contentType or group.contentType
			local row = {
				type = ct, id = e.recordID, name = e.name,
				total = e.total or 0, missing = e.numMissing or 0,
				invalid = e.invalid, tooltip = e.tooltip,
				usedBy = e.usedBy,             -- combined: { {name, count}, ... }
			}
			if ct == CT.Decor then
				row.key = "d:" .. e.recordID
				local ci = C_HousingCatalog.GetCatalogEntryInfoByRecordID(DECOR_ENTRY, e.recordID)
				if ci then
					row.itemID = ci.itemID
					row.iconTexture, row.iconAtlas = ci.iconTexture, ci.iconAtlas
					row.quality = ci.quality
					row.sourceText = ci.sourceText
					row.placementCost = ci.placementCost
					row.expansionTag = ns.ExpansionTagFor and ns.ExpansionTagFor(ci)
					row.stored = (ci.totalNumStored or 0) + (ci.remainingRedeemable or 0)
					row.placed = ci.totalNumPlaced or 0
				end
				-- Baseline for live updates: what the server said, and what you owned at that moment.
				row.serverMissing = row.missing
				row.baseOwned = (row.stored or 0) + (row.placed or 0)
				row.have = math.max(0, row.total - row.missing)
				self:ResolveSource(row)
				table.insert(list.buyable, row)
			elseif ct == CT.Dye then
				-- Dye content entries use the dye's item ID as their record ID.
				row.key = "i:" .. e.recordID
				row.itemID = e.recordID
				row.iconTexture = C_Item.GetItemIconByID(e.recordID)
				row.name = row.name ~= "" and row.name or C_Item.GetItemNameByID(e.recordID)
				row.have = math.max(0, row.total - row.missing)
				row.serverMissing = row.missing
				row.baseCount = ns.ItemCount(e.recordID)
				if C_Item.GetItemInfo then
					local _, _, quality = C_Item.GetItemInfo(e.recordID)
					row.quality = quality
				end
				self:ResolveSource(row)
				table.insert(list.buyable, row)
			else
				row.have = math.max(0, row.total - row.missing)
				if ct == CT.Room then
					local ci = C_HousingCatalog.GetCatalogEntryInfoByRecordID(Enum.HousingCatalogEntryType.Room, e.recordID)
					if ci then
						row.sourceText = ci.sourceText
						row.iconTexture, row.iconAtlas = ci.iconTexture, ci.iconAtlas
					end
				end
				row.kindName = EnumName(CT, ct)
				table.insert(list.unlocks, row)
			end
		end
	end

	self.list = list
	if ns.Live then ns.Live:Apply(list) end
	self:ComputeTotals()
	return list
end

-- Number of purchases needed for a row (vendors can sell in stacks).
function ns.PurchasesNeeded(row)
	local stack = (row.source and row.source.stack) or 1
	if stack < 1 then stack = 1 end
	return math.ceil(row.missing / stack)
end

function BSL:ComputeTotals()
	local list = self.list
	if not list then return end
	local t = {
		copper = 0, currencies = {}, items = {},
		missingCount = 0, missingKinds = 0, ownedKinds = 0,
		unpriced = {}, notVendor = {}, lockedRows = {}, reqs = {},
		fromAuction = 0,
		unavailable = 0, unavailableCopper = 0,
		ignored = 0, ignoredKinds = 0, ignoredCopper = 0,
	}
	local seenReq = {}
	for _, row in ipairs(list.buyable) do
		row.lockedReq = nil
		if ns.Avail and row.missing > 0 then ns.Avail:Check(row) end
		row.ignored = (row.key and ns.db.ignored[row.key]) and true or nil
		if row.missing > 0 and row.ignored then
			-- You chose to skip this one: out of the list and the totals.
			t.ignored = t.ignored + row.missing
			t.ignoredKinds = t.ignoredKinds + 1
			local src = row.source or {}
			if src.copper then t.ignoredCopper = t.ignoredCopper + src.copper * ns.PurchasesNeeded(row) end
		elseif row.missing > 0 and not row.invalid and row.unavailable then
			-- Can't be obtained right now: kept out of the totals.
			t.unavailable = t.unavailable + row.missing
			local src = row.source or {}
			if src.copper then t.unavailableCopper = t.unavailableCopper + src.copper * ns.PurchasesNeeded(row) end
		elseif row.missing > 0 and not row.invalid then
			t.missingKinds = t.missingKinds + 1
			t.missingCount = t.missingCount + row.missing
			local src = row.source or {}
			local n = ns.PurchasesNeeded(row)
			local priced = false
			if src.copper then
				t.copper = t.copper + src.copper * n
				priced = true
				if src.kind == "auction" then t.fromAuction = t.fromAuction + src.copper * n end
			end
			for _, c in ipairs(src.costs or {}) do
				local bucket = c.kind == "currency" and t.currencies or t.items
				bucket[c.id] = (bucket[c.id] or 0) + c.amount * n
				priced = true
			end
			if not priced then
				if src.kind == "other" or src.kind == "unknown" then
					table.insert(t.notVendor, row)
				else
					table.insert(t.unpriced, row)
				end
			end
			for _, r in ipairs(src.reqs or {}) do
				if r.met == false then
					row.lockedReq = row.lockedReq or r.text
				end
				local k = r.text
				if not seenReq[k] then
					seenReq[k] = { text = r.text, met = r.met, items = {} }
					table.insert(t.reqs, seenReq[k])
				elseif r.met == false then
					seenReq[k].met = false
				end
				table.insert(seenReq[k].items, row.name)
			end
			if row.lockedReq or src.usable == false then table.insert(t.lockedRows, row) end
		elseif row.missing == 0 then
			t.ownedKinds = t.ownedKinds + 1
		end
	end
	-- Unmet requirements first.
	table.sort(t.reqs, function(a, b)
		local am, bm = a.met == false and 0 or (a.met == nil and 1 or 2), b.met == false and 0 or (b.met == nil and 1 or 2)
		if am ~= bm then return am < bm end
		return a.text < b.text
	end)

	-- What you have vs what you need.
	t.haveCopper = GetMoney()
	t.shortCopper = math.max(0, t.copper - t.haveCopper)
	t.currencyRows = {}
	for id, need in pairs(t.currencies) do
		local have = CurrencyQuantity(id)
		table.insert(t.currencyRows, { id = id, need = need, have = have, short = math.max(0, need - have) })
	end
	t.itemRows = {}
	for id, need in pairs(t.items) do
		local have = ns.ItemCount(id)
		table.insert(t.itemRows, { id = id, need = need, have = have, short = math.max(0, need - have) })
	end
	list.totals = t
end

-- Groups missing buyables by where you get them, for the list view.
function BSL:GroupedMissing()
	local list = self.list
	if not list then return {} end
	local groups, byKey = {}, {}
	for _, row in ipairs(list.buyable) do
		if row.missing > 0 and not row.ignored then
			local src = row.source or {}
			local key, title, sub
			if row.invalid then
				key, title = "~invalid", "Can't be used by you"
				sub = "Wrong faction or otherwise unavailable"
			elseif ns.IsDye(row) then
				-- Dyes come from everywhere (crafted, Auction House, vendors): one section for all of them.
				key, title, sub = "~dyes", "Dyes", "Crafted, Auction House or vendors"
			elseif row.unavailable then
				local u = row.unavailable
				key = "~unavail:" .. u.kind .. ":" .. u.label
				title = (u.kind == "event" and "Event: " or "Endeavor: ") .. u.label
				sub = u.reason
			elseif src.vendor then
				key = "v:" .. src.vendor .. "|" .. (src.mainZone or "")
				title = src.vendor
				sub = src.subZone
			elseif src.kind == "auction" then
				key, title, sub = "~ah", "Auction House", "Prices from " .. (src.ahSource or "addon")
			elseif src.kind == "other" then
				key, title, sub = "~other", "Not sold by a vendor", "Crafted, dropped, quest, achievement..."
			else
				key, title, sub = "~unknown", "Source unknown", "Hover a row for the catalog's source text"
			end
			local g = byKey[key]
			if not g then
				g = { key = key, title = title, sub = sub, rows = {}, copper = 0, map = src.map, x = src.x, y = src.y,
					zone = (key:sub(1, 2) == "v:") and (src.mainZone or "Unknown zone") or nil }
				byKey[key] = g
				table.insert(groups, g)
			end
			if src.copper then g.copper = g.copper + src.copper * ns.PurchasesNeeded(row) end
			g.map, g.x, g.y = g.map or src.map, g.x or src.x, g.y or src.y
			g.sub = g.sub or src.subZone
			table.insert(g.rows, row)
		end
	end
	table.sort(groups, function(a, b)
		local ak, bk = a.key:sub(1, 1) == "~", b.key:sub(1, 1) == "~"
		if ak ~= bk then return not ak end
		return a.title < b.title
	end)
	for _, g in ipairs(groups) do
		table.sort(g.rows, function(a, b) return (a.name or "") < (b.name or "") end)
	end
	return groups
end

-- Vendor groups bucketed by zone. Non-vendor groups come back separately.
-- Your current zone is listed first, then alphabetical.
function BSL:GroupedByZone()
	local zones, byName, others, unavailable = {}, {}, {}, {}
	for _, g in ipairs(self:GroupedMissing()) do
		if g.key:find("^~unavail:") then
			table.insert(unavailable, g)
		elseif g.zone then
			local z = byName[g.zone]
			if not z then
				z = { name = g.zone, groups = {}, copper = 0, pieces = 0 }
				byName[g.zone] = z
				table.insert(zones, z)
			end
			table.insert(z.groups, g)
			z.copper = z.copper + g.copper
			for _, row in ipairs(g.rows) do z.pieces = z.pieces + row.missing end
		else
			table.insert(others, g)
		end
	end
	local here = ns.CurrentZone()
	table.sort(zones, function(a, b)
		local ah, bh = a.name == here, b.name == here
		if ah ~= bh then return ah end
		local au, bu = a.name == "Unknown zone", b.name == "Unknown zone"
		if au ~= bu then return bu end
		return a.name < b.name
	end)
	return zones, others, unavailable
end

-- Ignore / unignore an item everywhere.
function BSL:SetIgnored(row, ignored)
	if not row or not row.key then return end
	ns.db.ignored[row.key] = ignored and true or nil
	self:ComputeTotals()
	if ns.UI then ns.UI:Refresh() end
	if ns.UpdateBuyButton then ns.UpdateBuyButton() end
end

function BSL:IgnoredRows()
	local out = {}
	if not self.list then return out end
	for _, row in ipairs(self.list.buyable) do
		if row.ignored then table.insert(out, row) end
	end
	table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
	return out
end

-- Dyes: anything the blueprint lists as a dye, or named "... Housing Dye".
function ns.IsDye(row)
	if row.type == CT.Dye then return true end
	return row.name and row.name:lower():find("housing dye", 1, true) ~= nil or false
end

function BSL:OwnedRows()
	local out = {}
	if not self.list then return out end
	for _, row in ipairs(self.list.buyable) do
		if row.missing == 0 then table.insert(out, row) end
	end
	table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
	return out
end

-- Re-resolve sources (e.g. after visiting a vendor) without asking the server again.
function BSL:Recompute()
	if not self.list then return end
	for _, row in ipairs(self.list.buyable) do self:ResolveSource(row) end
	self:ComputeTotals()
	if ns.UI then ns.UI:Refresh() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local refreshPending = false
function ns.QueueRecompute()
	if refreshPending then return end
	refreshPending = true
	C_Timer.After(0.5, function()
		refreshPending = false
		BSL:Recompute()
	end)
end

BSL:RegisterEvent("ADDON_LOADED")
BSL:RegisterEvent("HOUSING_BLUEPRINT_CONTENTS_RECEIVED")
BSL:RegisterEvent("HOUSING_BLUEPRINT_CONTENTS_FAILURE")
BSL:RegisterEvent("PLAYER_MONEY")
BSL:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
BSL:RegisterEvent("GET_ITEM_INFO_RECEIVED")

BSL:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		if ... == ADDON then
			InitDB()
			self:UnregisterEvent("ADDON_LOADED")
		end
	elseif event == "HOUSING_BLUEPRINT_CONTENTS_RECEIVED" then
		local info = ...
		if not info then return end
		if self.combine then
			if info.shareCode == self.pendingCode then self.pendingCode = nil; self:CombinePart(info) end
			return
		end
		-- Ignore contents the Blizzard import window asked for, unless it's what we asked for.
		if self.pendingCode and info.shareCode ~= self.pendingCode then return end
		if not self.pendingCode and not (self.list and self.list.code == info.shareCode) then return end
		local asked = self.pendingCode ~= nil and not self.silent
		self.pendingCode, self.silent = nil, nil
		self.status = nil
		self:Build(info)
		if ns.UI then
			if asked then ns.UI:Show() end
			ns.UI:Refresh()
		end
	elseif event == "HOUSING_BLUEPRINT_CONTENTS_FAILURE" then
		local code, result = ...
		if self.combine then
			if code == self.pendingCode then self.pendingCode = nil; self:CombinePart(nil, code) end
			return
		end
		if self.pendingCode and code == self.pendingCode then
			self.pendingCode = nil
			if self.silent then self.silent = nil; return end
			self.status = "Couldn't load that blueprint (" .. EnumName(Enum.HousingResult, result) .. ")."
			ns.Print(self.status .. " The code may be wrong, or its creator deleted the blueprint.")
			if ns.UI then ns.UI:Refresh() end
		end
	else
		-- money, currencies, bags, item names: just recompute totals
		if self.list then ns.QueueRecompute() end
	end
end)
