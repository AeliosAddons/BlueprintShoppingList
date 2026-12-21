-- Blueprint Shopping List: which expansion a zone belongs to
--
-- Mostly worked out from the game's map tree: a zone's continent says its expansion
-- (Khaz Algar = The War Within, Dragon Isles = Dragonflight, ...). Eastern Kingdoms and
-- Kalimdor hold zones from several expansions, so those are listed by name below.

local ADDON, ns = ...
local BSL = ns.BSL

-- Newest first: this is also the display order.
ns.EXPANSIONS = {
	"Player Housing",
	"Midnight",
	"The War Within",
	"Dragonflight",
	"Shadowlands",
	"Battle for Azeroth",
	"Legion",
	"Warlords of Draenor",
	"Mists of Pandaria",
	"Cataclysm",
	"Wrath of the Lich King",
	"The Burning Crusade",
	"Classic",
	"Other",
}
local ORDER = {}
for i, name in ipairs(ns.EXPANSIONS) do ORDER[name] = i end

local BY_CONTINENT = {
	["khaz algar"] = "The War Within",
	["k'aresh"] = "The War Within",
	["dragon isles"] = "Dragonflight",
	["shadowlands"] = "Shadowlands",
	["the shadowlands"] = "Shadowlands",
	["kul tiras"] = "Battle for Azeroth",
	["zandalar"] = "Battle for Azeroth",
	["broken isles"] = "Legion",
	["argus"] = "Legion",
	["draenor"] = "Warlords of Draenor",
	["pandaria"] = "Mists of Pandaria",
	["the maelstrom"] = "Cataclysm",
	["northrend"] = "Wrath of the Lich King",
	["outland"] = "The Burning Crusade",
	["quel'thalas"] = "Midnight",
	["eastern kingdoms"] = "Classic",
	["kalimdor"] = "Classic",
}

-- Zones (and cities) whose continent doesn't tell the whole story.
local BY_ZONE = {
	-- Player housing neighborhoods
	["founder's point"] = "Player Housing", ["razorwind shores"] = "Player Housing",
	-- Midnight (Quel'Thalas, rebuilt; Voidstorm and Harandar sit apart)
	["eversong woods"] = "Midnight", ["silvermoon city"] = "Midnight", ["zul'aman"] = "Midnight",
	["harandar"] = "Midnight", ["voidstorm"] = "Midnight", ["the voidstorm"] = "Midnight",
	["isle of quel'danas"] = "Midnight", ["ghostlands"] = "Midnight", ["the coiled isle"] = "Midnight",
	-- The War Within extras
	["undermine"] = "The War Within", ["tazavesh"] = "The War Within", ["siren isle"] = "The War Within",
	-- Dragonflight extras
	["zaralek cavern"] = "Dragonflight", ["emerald dream"] = "Dragonflight", ["the emerald dream"] = "Dragonflight",
	-- Battle for Azeroth extras
	["nazjatar"] = "Battle for Azeroth", ["mechagon island"] = "Battle for Azeroth",
	-- Legion extras
	["dalaran"] = "Legion",
	-- The Burning Crusade zones on Kalimdor
	["azuremyst isle"] = "The Burning Crusade", ["bloodmyst isle"] = "The Burning Crusade",
	["the exodar"] = "The Burning Crusade", ["shattrath city"] = "The Burning Crusade",
	-- Cataclysm zones on the old continents
	["mount hyjal"] = "Cataclysm", ["uldum"] = "Cataclysm", ["twilight highlands"] = "Cataclysm",
	["deepholm"] = "Cataclysm", ["vashj'ir"] = "Cataclysm", ["kelp'thar forest"] = "Cataclysm",
	["shimmering expanse"] = "Cataclysm", ["abyssal depths"] = "Cataclysm", ["tol barad"] = "Cataclysm",
	["tol barad peninsula"] = "Cataclysm", ["gilneas"] = "Cataclysm", ["kezan"] = "Cataclysm",
	["the lost isles"] = "Cataclysm",
	-- Warlords
	["ashran"] = "Warlords of Draenor", ["stormshield"] = "Warlords of Draenor", ["warspear"] = "Warlords of Draenor",
	-- Shadowlands
	["oribos"] = "Shadowlands", ["zereth mortis"] = "Shadowlands",
}

local CONTINENT = (Enum.UIMapType and Enum.UIMapType.Continent) or 2
local OLD_CONTINENTS = { ["eastern kingdoms"] = true, ["kalimdor"] = true }
local NEIGHBORHOODS = { ["founder's point"] = true, ["razorwind shores"] = true }

---------------------------------------------------------------------------
-- 1. Blizzard's own expansion tag on each decor piece (the catalog's Expansion filter)
---------------------------------------------------------------------------
local expTagByID, expTagOrder

local function LoadExpansionTags()
	expTagByID, expTagOrder = {}, {}
	if not (C_HousingCatalog and C_HousingCatalog.GetAllFilterTagGroups) then return end
	local ok, groups = pcall(C_HousingCatalog.GetAllFilterTagGroups)
	if not ok or not groups then return end
	-- Find the expansion group: by its name, or by how many of its tags are expansion names.
	local best, bestScore
	for _, g in ipairs(groups) do
		local score = (g.groupName and g.groupName:lower():find("expansion")) and 100 or 0
		for _, t in ipairs(g.tags or {}) do
			if ORDER[t.tagName] then score = score + 1 end
		end
		if score >= 3 and (not bestScore or score > bestScore) then best, bestScore = g, score end
	end
	if not best then return end
	for _, t in ipairs(best.tags or {}) do
		expTagByID[t.tagID] = t.tagName
		expTagOrder[t.tagName] = t.orderIndex
	end
end

-- The expansion tag of a catalog entry, or nil.
function ns.ExpansionTagFor(entryInfo)
	if not expTagByID then LoadExpansionTags() end
	local tags = entryInfo and entryInfo.dataTagsByID
	if type(tags) ~= "table" then return nil end
	for id, name in pairs(tags) do
		local n = tonumber(id)
		if n and expTagByID[n] then return expTagByID[n] end
		if type(name) == "string" and (expTagOrder[name] or ORDER[name]) then return name end
	end
	return nil
end

---------------------------------------------------------------------------
-- 2. An exact map (where you stood at the vendor): walk up to the continent
---------------------------------------------------------------------------
function ns.ExpansionOfMap(mapID)
	local info = mapID and C_Map.GetMapInfo(mapID)
	local zoneName, continentName
	local guard = 0
	local listed -- the first map on the way up that's in the zone list (Rustbolt -> Mechagon Island)
	while info and guard < 10 do
		guard = guard + 1
		if info.mapType == CONTINENT then continentName = info.name; break end
		-- Some zones hang straight off Azeroth (Mechagon Island, Nazjatar): stop at the world.
		if (info.mapType or 0) < CONTINENT then break end
		zoneName = info.name -- ends as the map just below the continent
		if not listed and BY_ZONE[info.name:lower()] then listed = info.name end
		if not info.parentMapID or info.parentMapID == 0 then break end
		info = C_Map.GetMapInfo(info.parentMapID)
	end
	if listed and not continentName then return BY_ZONE[listed:lower()] end
	local c = continentName and continentName:lower()
	-- The zone list wins: on the old continents (which mix expansions), and anywhere
	-- else a zone sits under another expansion's continent (The Coiled Isle).
	-- Names two zones share (Shadowmoon Valley) only count on the old continents.
	if zoneName and BY_ZONE[zoneName:lower()] then
		local _, ambiguous = nil, false
		if ns.MapByName then _, ambiguous = ns.MapByName(zoneName) end
		if not c or OLD_CONTINENTS[c] or not ambiguous then
			return BY_ZONE[zoneName:lower()]
		end
	end
	return c and BY_CONTINENT[c] or nil
end

---------------------------------------------------------------------------
-- 3. A zone name, only when no other zone shares it
---------------------------------------------------------------------------
local cache = {}
function ns.ExpansionOf(zoneName)
	if not zoneName or zoneName == "" then return nil end
	if cache[zoneName] ~= nil then return cache[zoneName] or nil end
	local exp = BY_ZONE[zoneName:lower()]
	if not exp then
		local m, ambiguous = nil, false
		if ns.MapByName then m, ambiguous = ns.MapByName(zoneName) end
		if m and not ambiguous then exp = ns.ExpansionOfMap(m.mapID) end
	end
	cache[zoneName] = exp or false
	return exp
end

-- Expansion for a vendor group: neighborhood, then the vendor's exact map, then the zone
-- name (known list, or a name only one zone has), then the decor's own expansion tags.
function ns.ExpansionForGroup(g)
	if (g.zone and NEIGHBORHOODS[g.zone:lower()]) or (g.sub and NEIGHBORHOODS[g.sub:lower()]) then
		return "Player Housing"
	end
	if g.map then
		local e = ns.ExpansionOfMap(g.map)
		if e then return e end
	end
	-- Where the vendor stands decides it, not what the decor looks like: a Zandalari
	-- lamp sold on a Midnight island is tagged Battle for Azeroth by Blizzard.
	-- Only a zone name that can't be told apart (Shadowmoon Valley) falls through.
	local byZone = ns.ExpansionOf(g.zone)
	if byZone then return byZone end
	local counts, best, bestN = {}, nil, 0
	for _, row in ipairs(g.rows or {}) do
		local t = row.expansionTag
		if t then
			counts[t] = (counts[t] or 0) + 1
			if counts[t] > bestN then best, bestN = t, counts[t] end
		end
	end
	return best or "Other"
end

local function SortValue(name)
	return ORDER[name] or (expTagOrder and expTagOrder[name] and (50 + expTagOrder[name])) or 98
end

-- Expansion > zone > vendor. Zones are kept apart per expansion, so Outland's and
-- Draenor's Shadowmoon Valley stay separate. Your expansion comes first, then newest to oldest.
function BSL:GroupedByExpansion()
	local _, others, unavailable = self:GroupedByZone()
	local list, byName = {}, {}
	for _, g in ipairs(self:GroupedMissing()) do
		if g.zone and not g.key:find("^~") then
			local expName = ns.ExpansionForGroup(g)
			local e = byName[expName]
			if not e then
				e = { name = expName, zones = {}, zoneByName = {}, copper = 0, pieces = 0, vendors = 0 }
				byName[expName] = e
				table.insert(list, e)
			end
			local z = e.zoneByName[g.zone]
			if not z then
				z = { name = g.zone, groups = {}, copper = 0, pieces = 0 }
				e.zoneByName[g.zone] = z
				table.insert(e.zones, z)
			end
			table.insert(z.groups, g)
			local pieces = 0
			for _, row in ipairs(g.rows) do pieces = pieces + row.missing end
			z.copper, z.pieces = z.copper + g.copper, z.pieces + pieces
			e.copper, e.pieces, e.vendors = e.copper + g.copper, e.pieces + pieces, e.vendors + 1
		end
	end
	-- Where you are: from your exact map, not a name.
	local hereExp = ns.ExpansionOfMap(C_Map.GetBestMapForUnit("player"))
	local hereZone = ns.CurrentZone()
	if hereZone and NEIGHBORHOODS[hereZone:lower()] then hereExp = "Player Housing" end
	for _, e in ipairs(list) do
		table.sort(e.zones, function(a, b)
			local ah, bh = a.name == hereZone, b.name == hereZone
			if ah ~= bh then return ah end
			return a.name < b.name
		end)
	end
	table.sort(list, function(a, b)
		local ah, bh = a.name == hereExp, b.name == hereExp
		if ah ~= bh then return ah end
		return SortValue(a.name) < SortValue(b.name)
	end)
	return list, others, unavailable, hereExp
end
