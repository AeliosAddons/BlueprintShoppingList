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
	["isle of quel'danas"] = "Midnight", ["ghostlands"] = "Midnight",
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
local cache = {}

local function ContinentName(zoneName)
	local m = ns.MapByName and ns.MapByName(zoneName)
	local info = m and C_Map.GetMapInfo(m.mapID)
	local guard = 0
	while info and guard < 10 do
		guard = guard + 1
		if info.mapType == CONTINENT then return info.name end
		if not info.parentMapID or info.parentMapID == 0 then break end
		info = C_Map.GetMapInfo(info.parentMapID)
	end
	return nil
end

function ns.ExpansionOf(zoneName)
	if not zoneName or zoneName == "" then return "Other" end
	local cached = cache[zoneName]
	if cached then return cached end
	local exp = BY_ZONE[zoneName:lower()]
	if not exp then
		local continent = ContinentName(zoneName)
		exp = continent and BY_CONTINENT[continent:lower()]
	end
	exp = exp or "Other"
	cache[zoneName] = exp
	return exp
end

-- Groups the zone list into expansions. The expansion you're in comes first, then newest to oldest.
function BSL:GroupedByExpansion()
	local zones, others, unavailable = self:GroupedByZone()
	local list, byName = {}, {}
	for _, z in ipairs(zones) do
		local name = ns.ExpansionOf(z.name)
		local e = byName[name]
		if not e then
			e = { name = name, zones = {}, copper = 0, pieces = 0, vendors = 0 }
			byName[name] = e
			table.insert(list, e)
		end
		table.insert(e.zones, z)
		e.copper = e.copper + z.copper
		e.pieces = e.pieces + z.pieces
		e.vendors = e.vendors + #z.groups
	end
	local hereExp = ns.ExpansionOf(ns.CurrentZone())
	table.sort(list, function(a, b)
		local ah, bh = a.name == hereExp, b.name == hereExp
		if ah ~= bh then return ah end
		return (ORDER[a.name] or 99) < (ORDER[b.name] or 99)
	end)
	return list, others, unavailable, hereExp
end
