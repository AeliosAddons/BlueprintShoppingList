-- Overrides.lua — fixes for decor whose source Blizzard's API gets wrong.
--
-- Keyed by the decor's name (lower case). Each entry gives the real vendor, the
-- zone, and the vendor's spot (map ID + coordinates, 0-1). Prices still come from
-- the catalog. Use "alliance"/"horde" sub-entries when each faction has its own vendor.
-- A vendor you've actually opened always wins over these.
local ADDON, ns = ...

local MUMPLES = { vendor = "Mumples", zone = "Revendreth", map = 1525, x = 0.7306, y = 0.5256 }

-- The catalog lists these under "Decor Z. Tauren" in Hillsbrad Foothills.
-- Mumples near the Halls of Atonement sells them (patch 12.1.5).
local mumplesItems = {
	"Brightburned Nathrian Clawbush", "Brightburned Nathrian Root", "Endmire Anima Blossom",
	"Endmire Sinsticker Bush", "Large Nathrian Bladebush", "Large Nathrian Briar Root",
	"Nathrian Forked Briar", "Nathrian Fungal Rotcap", "Nathrian Leafy Briar",
	"Nathrian Reaching Briar", "Nathrian Rubyroot Growth", "Nathrian Sinstain Bush",
	"Nathrian Sinstain Ivy Cluster", "Nathrian Thicket Hedge", "Pale Nathrian Rose",
	"Small Nathrian Briar Root", "Lonely Banewood Pine", "Nathrian Sinstain Oak",
	"Spherical Nathrian Topiary",
}

ns.SOURCE_OVERRIDES = {
	-- Warlords garrison botanists (also listed under "Decor Z. Tauren").
	["overgrown valuun shrub"] = {
		alliance = { vendor = "Botanist Taania", zone = "Shadowmoon Valley", map = 539, x = 0.5805, y = 0.2663 },
		horde    = { vendor = "Botanist Gril'ka", zone = "Nagrand", map = 550, x = 0.8211, y = 0.4479 },
	},
}
for _, name in ipairs(mumplesItems) do ns.SOURCE_OVERRIDES[name:lower()] = MUMPLES end

-- The override for a decor row, picked for your faction when needed.
function ns.SourceOverride(row)
	local o = row and row.name and ns.SOURCE_OVERRIDES[row.name:lower()]
	if not o then return nil end
	if o.vendor then return o end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	return faction == "Horde" and o.horde or o.alliance
end
