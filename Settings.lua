-- Blueprint Shopping List: options panel (Options > AddOns > Blueprint Shopping List)
-- Uses Blizzard's Settings API. Every change applies straight away.

local ADDON, ns = ...
local BSL = ns.BSL

local category

-- Defaults for every option. Older saved settings are filled in from here.
local DEFAULTS = {
	neighborhood = "auto",      -- "auto" (by faction), "founders", "razorwind"
	raidMarker = 6,             -- 0 = none, 1-8 = star ... skull (6 = blue square)
	pingTarget = true,
	pinOnClick = true,          -- clicking a vendor bar also places the map pin
	autoSelect = true,          -- choose a vendor for the keybind automatically
	countBags = true,           -- decor/dyes in your bags count as owned
	useAuctionPrices = true,
	liveMessages = true,        -- chat line when something gets ticked off
	showMinimap = true,
	ahWindow = true,            -- Auction House list beside the Auction House
	closeAfterBuying = true,    -- close the vendor when "Buy blueprint list" finishes
	learnAfterBuying = true,    -- show the "Learn decor" button after buying
	learnAllDecor = true,       -- Learn decor uses any housing decor in your bags, not just the blueprint's
	learnKey = "F",             -- key that clicks the Learn decor button while it's showing ("" = none)
}

local MARKERS = {
	{ 0, "None" }, { 1, "Star" }, { 2, "Circle" }, { 3, "Diamond" }, { 4, "Triangle" },
	{ 5, "Moon" }, { 6, "Square" }, { 7, "Cross" }, { 8, "Skull" },
}

function ns.ApplyDefaults()
	if not (ns.db and ns.db.settings) then return end
	local s = ns.db.settings
	-- Carry over the older on/off switches.
	if s.markTarget == false and s.raidMarker == nil then s.raidMarker = 0 end
	if s.hideMinimap ~= nil and s.showMinimap == nil then s.showMinimap = not s.hideMinimap end
	for k, v in pairs(DEFAULTS) do
		if s[k] == nil then s[k] = v end
	end
end

local function Changed(what)
	if what == "sources" then
		if BSL.list then BSL:Recompute() end
	elseif what == "bags" then
		if BSL.list and ns.Live then ns.Live:Apply(); BSL:Recompute() end
	elseif what == "target" then
		if ns.Nav then ns.Nav:ApplyTarget() end
	elseif what == "minimap" then
		if ns.SetMinimapShown then ns.SetMinimapShown(ns.db.settings.showMinimap) end
	end
	if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end
end

local function Proxy(key, varType, label, default, onChange)
	local setting = Settings.RegisterProxySetting(category, "BSL_" .. key:upper(), varType, label, default,
		function() return ns.db.settings[key] end,
		function(value)
			ns.db.settings[key] = value
			Changed(onChange)
		end)
	return setting
end

local function Build()
	if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
	category = Settings.RegisterVerticalLayoutCategory("Blueprint Shopping List")

	-- Neighborhood
	local hood = Proxy("neighborhood", Settings.VarType.String, "Default neighborhood", DEFAULTS.neighborhood, "sources")
	Settings.CreateDropdown(category, hood, function()
		local c = Settings.CreateControlTextContainer()
		c:Add("auto", "Automatic (by faction)")
		c:Add("founders", "Founder's Point")
		c:Add("razorwind", "Razorwind Shores")
		return c:GetData()
	end, "When decor is sold in both Founder's Point and Razorwind Shores, the shopping list suggests the vendor in this neighborhood. Automatic uses Founder's Point for Alliance and Razorwind Shores for Horde.")

	-- Vendor bars
	local marker = Proxy("raidMarker", Settings.VarType.Number, "Raid marker on targeted vendors", DEFAULTS.raidMarker, "target")
	Settings.CreateDropdown(category, marker, function()
		local c = Settings.CreateControlTextContainer()
		for _, m in ipairs(MARKERS) do
			local icon = m[1] > 0 and ("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:14|t "):format(m[1]) or ""
			c:Add(m[1], icon .. m[2])
		end
		return c:GetData()
	end, "Clicking a vendor bar targets that vendor and puts this marker on them. In a raid you need to be leader or assistant to place markers.")

	Settings.CreateCheckbox(category, Proxy("pingTarget", Settings.VarType.Boolean, "Ping targeted vendors", DEFAULTS.pingTarget, "target"),
		"Clicking a vendor bar also pings the vendor with the game's ping.")
	Settings.CreateCheckbox(category, Proxy("pinOnClick", Settings.VarType.Boolean, "Map pin when clicking a vendor bar", DEFAULTS.pinOnClick),
		"Clicking a vendor bar also puts Blizzard's map pin on the vendor. The map icon on the bar always does.")
	Settings.CreateCheckbox(category, Proxy("autoSelect", Settings.VarType.Boolean, "Choose a vendor for the keybind automatically", DEFAULTS.autoSelect, "target"),
		"Picks a vendor in your zone, or one whose nameplate you see or target, for the \"Target, mark and ping\" keybind.")

	-- Shopping list
	Settings.CreateCheckbox(category, Proxy("countBags", Settings.VarType.Boolean, "Count decor in your bags as owned", DEFAULTS.countBags, "bags"),
		"Decor items and dyes in your bags count toward what you have, shown as Owned (In Bag) / Total.")
	Settings.CreateCheckbox(category, Proxy("useAuctionPrices", Settings.VarType.Boolean, "Auction House prices (Auctionator / TSM)", DEFAULTS.useAuctionPrices, "sources"),
		"Prices crafted and dropped decor from Auctionator or TSM if you have one of them.")
	Settings.CreateCheckbox(category, Proxy("liveMessages", Settings.VarType.Boolean, "Chat message when an item is ticked off", DEFAULTS.liveMessages),
		"Prints a line like \"Large Warrens Candle (2 / 3)\" when you get a piece.")
	Settings.CreateCheckbox(category, Proxy("closeAfterBuying", Settings.VarType.Boolean, "Close the vendor after buying the list", DEFAULTS.closeAfterBuying),
		"When \"Buy blueprint list\" has bought everything, close the vendor window.")
	Settings.CreateCheckbox(category, Proxy("learnAfterBuying", Settings.VarType.Boolean, "Show the Learn decor button after shopping", DEFAULTS.learnAfterBuying),
		"When you close a vendor with decor in your bags, show a button that adds it to your house chest, one item per click (Blizzard requires a click for each).")
	Settings.CreateCheckbox(category, Proxy("learnAllDecor", Settings.VarType.Boolean, "Learn decor works on all decor", DEFAULTS.learnAllDecor,
		function() if ns.Learn then ns.Learn:Update() end end),
		"The Learn decor button uses any housing decor in your bags. Untick to only learn pieces on the blueprint you have open.")
	local LEARN_KEYS = { "F", "G", "H", "R", "T", "V", "X", "Z", "E", "Q", "SPACE", "MOUSEWHEELUP", "MOUSEWHEELDOWN", "BUTTON4", "BUTTON5" }
	local learnKey = Proxy("learnKey", Settings.VarType.String, "Learn decor key", DEFAULTS.learnKey,
		function() if ns.Learn then ns.Learn:ApplyKey() end end)
	Settings.CreateDropdown(category, learnKey, function()
		local c = Settings.CreateControlTextContainer()
		c:Add("", "None")
		local current = ns.db.settings.learnKey
		local listed = current == ""
		for _, k in ipairs(LEARN_KEYS) do
			c:Add(k, GetBindingText and GetBindingText(k) or k)
			if k == current then listed = true end
		end
		if not listed then c:Add(current, GetBindingText and GetBindingText(current) or current) end
		return c:GetData()
	end, "While the Learn decor button is showing, this key presses it. It only takes over the key while the button is on screen (and never in combat). For any other key, type /bsl learnkey <key>, e.g. /bsl learnkey CTRL-F.")
	Settings.CreateCheckbox(category, Proxy("ahWindow", Settings.VarType.Boolean, "Auction House list", DEFAULTS.ahWindow),
		"When you open the Auction House, show a small list beside it with only the missing decor you can buy there (crafted decor and dyes). Click an item to search for it. /bsl ah opens it by hand.")
	Settings.CreateCheckbox(category, Proxy("showMinimap", Settings.VarType.Boolean, "Show minimap button", DEFAULTS.showMinimap, "minimap"))

	Settings.RegisterAddOnCategory(category)
end

function ns.OpenSettings()
	Build()
	if category then Settings.OpenToCategory(category:GetID()) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
	ns.ApplyDefaults()
	Build()
end)
