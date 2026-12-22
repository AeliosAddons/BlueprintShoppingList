-- Blueprint Shopping List: window, rows, tooltips, slash commands
-- Styled with Blizzard's own housing art (the same pieces the Housing Dashboard and
-- the blueprint windows use), so it sits naturally next to the game's housing UI.

local ADDON, ns = ...
local BSL = ns.BSL

local UI = {}
ns.UI = UI

local WIDTH, HEIGHT = 660, 700
local ROW_H, ROW_GAP = 40, 3
local CT = Enum.HousingBlueprintContentType

local GREEN = "|cff5ce65c"
local RED = "|cffff5a5a"
local GREY = "|cffa39e93"   -- warm grey, sits better on wood/parchment than pure grey
local GOLD = "|cffffd100"
local ORANGE = "|cffff9933"
local WHITE = "|cffffffff"
local CYAN = "|cff66ccff"

-- Tints for banners (applied to the wood sign art)
local C = {
	green  = { 0.75, 1.0, 0.75 },
	orange = { 1.0, 0.72, 0.5 },
	muted  = { 0.65, 0.65, 0.65 },
}

local ART = {
	container   = "housing-basic-container",
	header      = "housing-basic-container-woodheader",
	panel       = "housing-basic-panel-innerblackbox",
	signL       = "housing-dashboard-woodsign-left",
	signM       = "housing-dashboard-woodsign-center",
	signR       = "housing-dashboard-woodsign-right",
	listItem    = "house-chest-list-item-default",
	divider     = "housing-dashboard-divider-horz-tile",
	fill        = "housing-dashboard-fillbar-fill",
	fillBg      = "housing-dashboard-fillbar-bar-bg",
	check       = "housing-dashboard-small-checkmark",
	headL       = "Options_ListExpand_Left",
	headM       = "_Options_ListExpand_Middle",
	headR       = "Options_ListExpand_Right",
	pin         = "waypoint-mappin-minimap-untracked",
}

local function AtlasHeight(atlas, fallback)
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
	return (info and info.height and info.height > 0) and info.height or fallback
end

-- A fill bar using the housing progress-bar art.
local function NewFillBar(parent, height)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetHeight(height)
	if not pcall(bar.SetStatusBarTexture, bar, ART.fill) then
		bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		bar:SetStatusBarColor(0.9, 0.7, 0.2)
	end
	bar:SetMinMaxValues(0, 1)
	bar.bg = bar:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAtlas(ART.fillBg)
	bar.bg:SetPoint("TOPLEFT", -4, math.floor(height * 0.25))
	bar.bg:SetPoint("BOTTOMRIGHT", 6, -math.floor(height * 0.2))
	return bar
end

local function Plural(n, word) return ("%d %s%s"):format(n, word, n == 1 and "" or "s") end

-- "Owned (In Bag) / Total", e.g. "2 (1) / 3". Bag count only shows when there is one.
function ns.CountText(row)
	local bag = row.inBag or 0
	if bag > 0 then
		return ("%d %s(%d)|r / %d"):format(row.have or 0, CYAN, bag, row.total or 0)
	end
	return ("%d / %d"):format(row.have or 0, row.total or 0)
end

local function Tooltip(owner, title, text)
	owner:SetScript("OnEnter", function(s)
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		GameTooltip:SetText(title)
		if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	owner:SetScript("OnLeave", GameTooltip_Hide)
end

local function Divider(parent)
	local d = parent:CreateTexture(nil, "ARTWORK")
	d:SetAtlas(ART.divider)
	d:SetHeight(1)
	return d
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local TABS = {
	{ key = "list", label = "Shopping list" },
	{ key = "reqs", label = "Requirements" },
	{ key = "owned", label = "Already have" },
	{ key = "ignored", label = "Ignored" },
}

function UI:Create()
	if self.frame then return end
	local f = CreateFrame("Frame", "BlueprintShoppingListFrame", UIParent)
	self.frame = f
	f:SetSize(WIDTH, HEIGHT)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); ns.SavePosition(s, "mainPos") end)
	f:SetClampedToScreen(true)
	tinsert(UISpecialFrames, f:GetName())
	f:Hide()
	ns.RestorePosition(f, "mainPos", function(frame) frame:SetPoint("CENTER") end)

	-- Housing container art, laid out like Blizzard's blueprint windows.
	f.bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
	f.bg:SetAtlas(ART.container)
	f.bg:SetPoint("TOPLEFT", -10, 10)
	f.bg:SetPoint("BOTTOMRIGHT", 10, -10)
	f.header = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	f.header:SetAtlas(ART.header)
	f.header:SetHeight(32)
	f.header:SetPoint("TOPLEFT", f.bg, "TOPLEFT", 5, -5)
	f.header:SetPoint("TOPRIGHT", f.bg, "TOPRIGHT", -5, -5)
	f.title = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	f.title:SetPoint("TOPLEFT", f.header, "TOPLEFT")
	f.title:SetPoint("BOTTOMRIGHT", f.header, "BOTTOMRIGHT")
	f.title:SetText("Blueprint Shopping List")

	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 12, 8)
	close:SetScript("OnClick", function() f:Hide() end)
	f.CloseButton = close

	-- Blizzard's own minimize/maximize button (the one on the dressing room and world map).
	local maxMin = CreateFrame("Frame", nil, f, "MaximizeMinimizeButtonFrameTemplate")
	maxMin:SetPoint("RIGHT", close, "LEFT", 2, 0)
	maxMin:SetFrameLevel(close:GetFrameLevel() + 1)
	maxMin:SetOnMinimizedCallback(function() UI:Minimize() end)
	-- The full window only ever offers "minimize"; the mini tracker has the expand button.
	f:HookScript("OnShow", function() maxMin:SetMinimizedLook() end)
	Tooltip(maxMin.MinimizeButton, "Minimize", "Switch to a small tracker that shows only what you can buy in your current zone.")
	self.maxMin = maxMin

	-- Options (gear), left of minimize
	local gear = CreateFrame("Button", nil, f)
	gear:SetSize(20, 20)
	gear:SetPoint("RIGHT", maxMin, "LEFT", -2, 0)
	gear:SetFrameLevel(close:GetFrameLevel() + 1)
	gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
	gear:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	gear:SetScript("OnClick", function() ns.OpenSettings() end)
	Tooltip(gear, "Options", "Default neighborhood, raid marker, ping, bags, Auction House prices and more.")

	-- Code input row
	local eb = CreateFrame("EditBox", nil, f, "InputBoxInstructionsTemplate")
	eb:SetSize(230, 22)
	eb:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -46)
	eb:SetAutoFocus(false)
	eb:SetMaxLetters(512)
	if eb.Instructions then eb.Instructions:SetText("Paste a blueprint code or link") end
	eb:SetScript("OnEnterPressed", function(s) s:ClearFocus(); BSL:Load(s:GetText()) end)
	eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
	self.editBox = eb

	local load = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	load:SetSize(72, 24)
	load:SetPoint("LEFT", eb, "RIGHT", 8, 0)
	load:SetText("Load")
	load:SetScript("OnClick", function() eb:ClearFocus(); BSL:Load(eb:GetText()) end)

	local refresh = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	refresh:SetSize(72, 24)
	refresh:SetPoint("LEFT", load, "RIGHT", 4, 0)
	refresh:SetText("Refresh")
	refresh:SetScript("OnClick", function() BSL:Reload() end)
	Tooltip(refresh, "Refresh", "Ask the game again what you own and what's missing. The list also updates on its own.")

	-- Saved blueprints picker
	local dd = CreateFrame("DropdownButton", nil, f, "WowStyle1DropdownTemplate")
	dd:SetPoint("LEFT", refresh, "RIGHT", 10, 0)
	dd:SetPoint("RIGHT", f, "RIGHT", -20, 0)
	dd:SetHeight(24)
	dd:SetDefaultText("Saved blueprints")
	dd:SetupMenu(function(_, root) UI:BlueprintMenu(root) end)
	-- The menu also has checkboxes ("Include in ..."), and by default the button would show
	-- whichever ticked item comes first. Always show the list you're looking at instead.
	if dd.SetSelectionText then
		dd:SetSelectionText(function() return UI:PickerText() end)
	end
	self.picker = dd

	-- Summary panel
	local card = CreateFrame("Frame", nil, f)
	card:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -80)
	card:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -80)
	card:SetHeight(78)
	card.bg = card:CreateTexture(nil, "BACKGROUND")
	card.bg:SetAtlas(ART.panel)
	card.bg:SetAllPoints()

	-- Two fixed columns so nothing can run into anything else:
	-- left  = headline, progress bar, "323 of 2029 pieces"
	-- right = cost label, cost, wallet line (each cut off with "..." if too long)
	local LEFT_W, SPLIT = 270, 300

	card.title = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
	card.title:SetPoint("TOPLEFT", 14, -10)
	card.title:SetWidth(LEFT_W)
	card.title:SetJustifyH("LEFT")
	card.title:SetWordWrap(false)
	card.code = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall") -- code is shown in the input box
	card.code:Hide()

	local bar = NewFillBar(card, 14)
	bar:SetPoint("TOPLEFT", 16, -36)
	bar:SetWidth(LEFT_W - 20)
	bar.text = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	bar.text:SetPoint("TOPLEFT", 14, -58)
	bar.text:SetWidth(LEFT_W)
	bar.text:SetJustifyH("LEFT")
	bar.text:SetWordWrap(false)
	bar.text:SetTextColor(0.85, 0.82, 0.75)
	card.bar = bar

	local function RightLine(font, y)
		local fs = card:CreateFontString(nil, "ARTWORK", font)
		fs:SetPoint("TOPLEFT", SPLIT, y)
		fs:SetPoint("TOPRIGHT", -14, y)
		fs:SetJustifyH("RIGHT")
		fs:SetWordWrap(false)
		return fs
	end
	card.costLabel = RightLine("GameFontNormalSmall", -10)
	card.costLabel:SetText("Cost of what's missing")
	card.cost = RightLine("GameFontHighlight", -30)
	card.wallet = RightLine("GameFontHighlightSmall", -58)
	self.card = card

	-- Hover the cost side for the full breakdown (the line itself only has room for icons).
	local costHover = CreateFrame("Frame", nil, card)
	costHover:SetPoint("TOPLEFT", card, "TOPLEFT", SPLIT, -6)
	costHover:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 6)
	costHover:SetScript("OnEnter", function(s) UI:CostTooltip(s) end)
	costHover:SetScript("OnLeave", GameTooltip_Hide)

	-- List panel
	local panel = CreateFrame("Frame", nil, f)
	panel:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -8)
	panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 40)
	panel.bg = panel:CreateTexture(nil, "BACKGROUND")
	panel.bg:SetAtlas(ART.panel)
	panel.bg:SetAllPoints()
	panel.bg:SetAlpha(0.6)
	self.panel = panel

	local sf = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
	sf:SetPoint("TOPLEFT", 10, -10)
	sf:SetPoint("BOTTOMRIGHT", -26, 10)
	local content = CreateFrame("Frame", nil, sf)
	content:SetSize(WIDTH - 72, 10)
	sf:SetScrollChild(content)
	self.scroll, self.content = sf, content

	-- Footer
	local track = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	track:SetSize(160, 24)
	track:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 10)
	track:SetText("Track missing decor")
	track:SetScript("OnClick", function() UI:TrackAllMissing() end)
	Tooltip(track, "Track missing decor", "Adds missing decor to the objective tracker, which shows where to get it and gives map directions. The game allows up to 15 at once.")

	local chat = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	chat:SetSize(100, 24)
	chat:SetPoint("RIGHT", track, "LEFT", -4, 0)
	chat:SetText("Print list")
	chat:SetScript("OnClick", function() UI:PrintList() end)

	self.hint = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	self.hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 16)
	self.hint:SetTextColor(0.64, 0.62, 0.58)
	self.hint:SetText("Click a vendor bar to target, mark, ping and pin them")

	-- Tabs: Blizzard's tab system, hanging under the window like other game panels.
	local tabs = CreateFrame("Frame", nil, f, "TabSystemTemplate")
	tabs:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 16, -6)
	tabs:SetTabSelectedCallback(function(tabID)
		ns.db.settings.tab = TABS[tabID].key
		UI.scroll:SetVerticalScroll(0)
		UI:Refresh()
		return false
	end)
	self.tabIDs = {}
	for i, t in ipairs(TABS) do self.tabIDs[i] = tabs:AddTab(t.label) end
	self.tabSystem = tabs

	self.pools = {}
end

-- Where the Target button sits on this window (used by Navigate.lua).
function UI:TargetAnchor()
	return "TOPRIGHT", self.frame, "TOPRIGHT", -14, -45
end

function UI:Show()
	if ns.db.settings.minimized then return self:ShowMini() end
	self:Create()
	if self.mini then self.mini:Hide() end
	if BSL.list and not BSL.list.combined and self.editBox:GetText() == "" then self.editBox:SetText(BSL.list.code) end
	self.frame:Show()
	if ns.Nav then
		ns.Nav:CreateTargetButton()
		ns.Nav:AutoSelect()
		ns.Nav:ApplyTarget()
	end
	self:Refresh()
end

function UI:Toggle()
	self:Create()
	if self.frame:IsShown() or (self.mini and self.mini:IsShown()) then
		self.frame:Hide()
		if self.mini then self.mini:Hide() end
	else
		self:Show()
	end
end

---------------------------------------------------------------------------
-- Pools: one per kind of element in the scroll list
---------------------------------------------------------------------------
function UI:Acquire(kind, factory)
	local pool = self.pools[kind]
	if not pool then pool = { used = 0 }; self.pools[kind] = pool end
	pool.used = pool.used + 1
	local obj = pool[pool.used]
	if not obj then
		obj = factory(self.content)
		pool[pool.used] = obj
	end
	obj:Show()
	return obj
end

function UI:ReleaseAll()
	if ns.Nav then ns.Nav:DetachOverlay() end
	for _, pool in pairs(self.pools) do
		for i = 1, #pool do pool[i]:Hide(); pool[i].data = nil; pool[i].group = nil end
		pool.used = 0
	end
end

-- Places a pooled element at the cursor and moves the cursor down.
function UI:Place(obj, height, indent, gapBefore)
	self.y = self.y - (gapBefore or 0)
	obj:ClearAllPoints()
	obj:SetPoint("TOPLEFT", self.content, "TOPLEFT", indent or 0, self.y)
	obj:SetPoint("RIGHT", self.content, "RIGHT", 0, 0)
	obj:SetHeight(height)
	self.y = self.y - height
end

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
local function NewText(parent)
	local fs = parent:CreateFontString(nil, "ARTWORK")
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	return fs
end

function UI:AddText(text, font, indent, gap)
	local fs = self:Acquire("text", NewText)
	fs:SetFontObject(font or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	fs:ClearAllPoints()
	self.y = self.y - (gap or 2)
	fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", 6 + (indent or 0), self.y)
	fs:SetWidth(self.content:GetWidth() - 12 - (indent or 0))
	fs:SetText(text)
	self.y = self.y - fs:GetStringHeight()
	return fs
end

---------------------------------------------------------------------------
-- Zone banners: the wooden sign from the Housing Dashboard
---------------------------------------------------------------------------
local SIGN_H = 34

local function NewBanner(parent)
	local b = CreateFrame("Frame", nil, parent)
	b.title = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	b.title:SetPoint("LEFT", 18, 1)
	b.signL = b:CreateTexture(nil, "ARTWORK")
	b.signL:SetAtlas(ART.signL, true)
	b.signL:SetPoint("LEFT", 0, 0)
	b.signM = b:CreateTexture(nil, "ARTWORK")
	b.signM:SetAtlas(ART.signM, true)
	b.signM:SetPoint("LEFT", b.signL, "RIGHT")
	b.signM:SetPoint("RIGHT", b.title, "RIGHT", 4, 0)
	b.signR = b:CreateTexture(nil, "ARTWORK")
	b.signR:SetAtlas(ART.signR, true)
	b.signR:SetPoint("LEFT", b.signM, "RIGHT")
	b.tag = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.tag:SetPoint("LEFT", b.signR, "RIGHT", 6, 0)
	b.info = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	b.info:SetPoint("RIGHT", -6, 0)
	b.info:SetJustifyH("RIGHT")
	b.info:SetTextColor(0.85, 0.82, 0.75)
	return b
end

function UI:AddBanner(title, info, opts)
	opts = opts or {}
	SIGN_H = math.max(30, AtlasHeight(ART.signM, 34))
	local b = self:Acquire("banner", NewBanner)
	self:Place(b, SIGN_H, 0, opts.gap or 16)
	local tint = opts.accent == C.orange and C.orange or (opts.accent == C.green and C.green) or (opts.muted and C.muted) or nil
	for _, tex in ipairs({ b.signL, b.signM, b.signR }) do
		if tint then tex:SetVertexColor(tint[1], tint[2], tint[3]) else tex:SetVertexColor(1, 1, 1) end
	end
	b.title:SetText(title)
	local w = b.title.GetUnboundedStringWidth and b.title:GetUnboundedStringWidth() or b.title:GetStringWidth()
	b.title:SetWidth(w + 2)
	b.tag:SetText(opts.tag or "")
	b.info:SetText(info or "")
	self.y = self.y - 6
	return b
end

-- Section label for groups that aren't vendors.
function UI:AddLabel(title, sub, indent)
	self:AddText(GOLD .. title .. "|r", "GameFontNormal", indent or 4, 10)
	if sub and sub ~= "" then self:AddText(GREY .. sub .. "|r", "GameFontHighlightSmall", indent or 4, 2) end
	self.y = self.y - 4
end

---------------------------------------------------------------------------
-- Expansion headers: the wooden header strip from the blueprint windows; click to fold
---------------------------------------------------------------------------
local function NewExpansion(parent)
	local b = CreateFrame("Button", nil, parent)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAtlas(ART.header)
	b.bg:SetAllPoints()
	b.hl = b:CreateTexture(nil, "HIGHLIGHT")
	b.hl:SetAtlas(ART.header)
	b.hl:SetAllPoints()
	b.hl:SetBlendMode("ADD")
	b.hl:SetAlpha(0.35)
	b.toggle = b:CreateTexture(nil, "ARTWORK")
	b.toggle:SetSize(14, 14)
	b.toggle:SetPoint("LEFT", 12, 0)
	b.title = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
	b.title:SetPoint("LEFT", b.toggle, "RIGHT", 8, 0)
	b.tag = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.tag:SetPoint("LEFT", b.title, "RIGHT", 8, 0)
	b.info = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.info:SetPoint("RIGHT", -14, 0)
	b.info:SetJustifyH("RIGHT")
	b.info:SetTextColor(0.9, 0.86, 0.78)
	b:SetScript("OnClick", function(s)
		local c = ns.db.settings.collapsedExp
		c[s.expName] = not c[s.expName] or nil
		UI:Refresh()
	end)
	b:SetScript("OnEnter", function(s)
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		GameTooltip:SetText(s.expName)
		GameTooltip:AddLine(ns.db.settings.collapsedExp[s.expName] and "Click to show" or "Click to hide", 0, 1, 0)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

function UI:AddExpansion(e, isHere, gap)
	ns.db.settings.collapsedExp = ns.db.settings.collapsedExp or {}
	local b = self:Acquire("expansion", NewExpansion)
	b.expName = e.name
	self:Place(b, 32, 0, gap or 18)
	local collapsed = ns.db.settings.collapsedExp[e.name]
	b.toggle:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
	b.title:SetText(e.name)
	b.tag:SetText(isHere and (GREEN .. "You are here|r") or "")
	local info = ("%s  -  %s"):format(Plural(e.vendors, "vendor"), Plural(e.pieces, "piece"))
	if e.copper > 0 then info = info .. "  -  " .. ns.FormatMoney(e.copper) end
	b.info:SetText(info)
	return collapsed
end

-- The map icon on a vendor bar: its own button (not covered by the click-to-target overlay).
-- Click: put the map pin on the vendor and open the world map there.
function ns.CreateVendorMapButton(bar, size, rightOffset)
	local btn = CreateFrame("Button", nil, bar)
	btn:SetSize(size + 8, size + 6)
	btn:SetPoint("RIGHT", rightOffset, 0)
	btn:SetFrameLevel(bar:GetFrameLevel() + 2)
	btn.icon = btn:CreateTexture(nil, "ARTWORK")
	-- A plain map icon in a thin border (the pin atlases look messy at this size).
	btn.icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
	btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	btn.icon:SetSize(size, size)
	btn.icon:SetPoint("CENTER")
	btn.border = btn:CreateTexture(nil, "OVERLAY")
	btn.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	btn.border:SetVertexColor(0.55, 0.45, 0.3)
	btn.border:SetPoint("TOPLEFT", btn.icon, -1, 1)
	btn.border:SetPoint("BOTTOMRIGHT", btn.icon, 1, -1)
	btn.hl = btn:CreateTexture(nil, "HIGHLIGHT")
	btn.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	btn.hl:SetAllPoints(btn.icon)
	btn.hl:SetBlendMode("ADD")
	-- thin divider so it reads as a separate button
	btn.sep = btn:CreateTexture(nil, "ARTWORK")
	btn.sep:SetColorTexture(1, 0.9, 0.7, 0.18)
	btn.sep:SetSize(1, size + 2)
	btn.sep:SetPoint("RIGHT", btn, "LEFT", -2, 0)
	btn:SetScript("OnMouseDown", function(s) s.icon:SetPoint("CENTER", 1, -1) end)
	btn:SetScript("OnMouseUp", function(s) s.icon:SetPoint("CENTER", 0, 0) end)
	btn:SetScript("OnClick", function() if bar.group then ns.Nav:ShowOnMap(bar.group) end end)
	btn:SetScript("OnEnter", function(s)
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		GameTooltip:SetText("Show on map")
		GameTooltip:AddLine("Puts the map pin on " .. ((bar.group and bar.group.title) or "this vendor") .. " and opens the map there.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", GameTooltip_Hide)
	-- How much of the bar's right side the target overlay must leave free.
	bar.overlayInsetRight = -rightOffset + size + 12
	return btn
end

---------------------------------------------------------------------------
-- Vendor headers: Blizzard's list header (as in the blueprint contents window)
---------------------------------------------------------------------------
local function NewVendor(parent)
	local b = CreateFrame("Button", nil, parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.L = b:CreateTexture(nil, "BACKGROUND"); b.L:SetAtlas(ART.headL, true); b.L:SetPoint("TOPLEFT")
	b.R = b:CreateTexture(nil, "BACKGROUND"); b.R:SetAtlas(ART.headR, true); b.R:SetPoint("TOPRIGHT")
	b.M = b:CreateTexture(nil, "BACKGROUND"); b.M:SetAtlas(ART.headM)
	b.M:SetPoint("TOPLEFT", b.L, "TOPRIGHT"); b.M:SetPoint("BOTTOMRIGHT", b.R, "BOTTOMLEFT")
	for _, key in ipairs({ "L", "M", "R" }) do
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAtlas(key == "L" and ART.headL or key == "R" and ART.headR or ART.headM, key ~= "M")
		hl:SetBlendMode("ADD"); hl:SetAlpha(0.4)
		hl:SetAllPoints(b[key])
	end
	b.pin = ns.CreateVendorMapButton(b, 18, -8)
	b.total = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.total:SetPoint("RIGHT", b.pin, "LEFT", -8, 0)
	b.check = b:CreateTexture(nil, "ARTWORK")
	b.check:SetAtlas(ART.check, true)
	b.check:SetPoint("LEFT", 8, 0)
	b.name = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	b.name:SetPoint("LEFT", 10, 0)
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	b.sub = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.sub:SetPoint("LEFT", b.name, "RIGHT", 8, 0)
	b.sub:SetPoint("RIGHT", b.total, "LEFT", -8, 0)
	b.sub:SetJustifyH("LEFT")
	b.sub:SetWordWrap(false)
	b.sub:SetTextColor(0.64, 0.62, 0.58)
	b:SetScript("OnClick", function(s, button)
		if not s.group then return end
		if button == "RightButton" then
			ns.Nav:PinGroup(s.group)
		else
			-- Normally only reached in combat (otherwise the secure overlay takes the click).
			if not InCombatLockdown() then
				ns.Print("That click didn't reach the targeting button, so nothing was targeted. Move the mouse off the bar and back on, then click again." .. (ns.debug and " |cff888888(debug: bar got the click)|r" or ""))
			end
			ns.Nav:Select(s.group)
			if ns.db.settings.pinOnClick ~= false then ns.Nav:PinGroup(s.group) end
		end
	end)
	b.ShowTooltip = function(s, owner)
		local g = s.group
		if not g then return end
		GameTooltip:SetOwner(owner or s, "ANCHOR_RIGHT")
		GameTooltip:SetText(g.title)
		local where = g.sub and (g.sub .. ", " .. (g.zone or "")) or g.zone
		if where then GameTooltip:AddLine(where, 0.8, 0.8, 0.8, true) end
		GameTooltip:AddLine(" ")
		local st = ns.db.settings
		if InCombatLockdown() then
			GameTooltip:AddLine("Click: map pin (targeting is off during combat)", 0, 1, 0, true)
		else
			local parts = { "target" }
			if (tonumber(st.raidMarker) or 6) > 0 then table.insert(parts, "mark") end
			if st.pingTarget ~= false then table.insert(parts, "ping") end
			if st.pinOnClick ~= false then table.insert(parts, "map pin") end
			GameTooltip:AddLine("Click: " .. table.concat(parts, ", "), 0, 1, 0, true)
			GameTooltip:AddLine("The vendor needs to be close enough to see.", 0.7, 0.7, 0.7, true)
		end
		GameTooltip:AddLine("Right-click: map pin only", 0, 1, 0, true)
		GameTooltip:AddLine("Map icon: show on the world map", 0, 1, 0, true)
		GameTooltip:Show()
	end
	b:SetScript("OnEnter", function(s)
		-- Out of combat, an invisible secure button slides over this bar so the click can target.
		if not (ns.Nav and ns.Nav:AttachOverlay(s, s.group)) then s:ShowTooltip() end
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

function UI:AddVendor(g)
	local b = self:Acquire("vendor", NewVendor)
	b.group = g
	self:Place(b, 26, 4, 8)
	local selected = ns.Nav and ns.Nav:IsSelected(g)
	b.check:SetShown(selected and true or false)
	b.name:ClearAllPoints()
	b.name:SetPoint("LEFT", selected and 30 or 12, 0)
	b.name:SetText(g.title)
	local pieces = 0
	for _, row in ipairs(g.rows) do pieces = pieces + row.missing end
	b.sub:SetText((g.sub and (g.sub .. "  -  ") or "") .. Plural(pieces, "piece") .. (selected and "  -  targeting" or ""))
	b.total:SetText(g.copper > 0 and ns.FormatMoney(g.copper) or "")
	if ns.Nav then ns.Nav:ReattachIfHovered(b, g) end
	self.y = self.y - 2
end

---------------------------------------------------------------------------
-- Item rows: the house chest list item
---------------------------------------------------------------------------
local function SetIcon(tex, row)
	if row.iconAtlas then
		tex:SetAtlas(row.iconAtlas)
	else
		tex:SetTexture(row.iconTexture or (row.itemID and C_Item.GetItemIconByID(row.itemID)) or 134400)
	end
end

local function QualityColor(q)
	if q and ColorManager and ColorManager.GetColorDataForItemQuality then
		local cd = ColorManager.GetColorDataForItemQuality(q)
		return cd and cd.color
	end
end

local function RowCostText(row)
	local src = row.source or {}
	local n = ns.PurchasesNeeded(row)
	local parts = {}
	if src.copper then table.insert(parts, ns.FormatMoney(src.copper * n)) end
	for _, c in ipairs(src.costs or {}) do
		if c.kind == "currency" then table.insert(parts, ns.CurrencyString(c.id, c.amount * n))
		else table.insert(parts, ns.ItemCostString(c.id, c.amount * n)) end
	end
	if #parts == 0 and src.costText then table.insert(parts, src.costText .. (n > 1 and (" x" .. n) or "")) end
	if #parts == 0 then return GREY .. "price unknown|r" end
	return table.concat(parts, "  ")
end

local function NewRow(parent)
	local b = CreateFrame("Button", nil, parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAtlas(ART.listItem)
	b.bg:SetAllPoints()
	b.hl = b:CreateTexture(nil, "HIGHLIGHT")
	b.hl:SetAtlas(ART.listItem)
	b.hl:SetAllPoints()
	b.hl:SetBlendMode("ADD")
	b.hl:SetAlpha(0.5)

	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(30, 30)
	b.icon:SetPoint("LEFT", 8, 0)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetPoint("TOPLEFT", b.icon, -1, 1)
	b.border:SetPoint("BOTTOMRIGHT", b.icon, 1, -1)
	b.border:SetTexture("Interface\\Common\\WhiteIconFrame")

	b.count = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	b.count:SetPoint("TOPRIGHT", -12, -5)
	b.count:SetJustifyH("RIGHT")
	b.cost = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.cost:SetPoint("BOTTOMRIGHT", -12, 5)
	b.cost:SetWidth(210)
	b.cost:SetJustifyH("RIGHT")
	b.cost:SetWordWrap(false)

	-- Ignore / restore button: appears when you hover the row.
	b.ignore = CreateFrame("Button", nil, b)
	b.ignore:SetSize(16, 16)
	b.ignore:SetPoint("RIGHT", b.count, "LEFT", -8, 0)
	b.ignore.tex = b.ignore:CreateTexture(nil, "ARTWORK")
	b.ignore.tex:SetAllPoints()
	b.ignore:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b.ignore:SetScript("OnClick", function()
		local row = b.data
		if row then BSL:SetIgnored(row, not row.ignored) end
		GameTooltip:Hide()
	end)
	b.ignore:SetScript("OnEnter", function(s)
		s:SetAlpha(1)
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		if b.data and b.data.ignored then
			GameTooltip:SetText("Stop ignoring")
			GameTooltip:AddLine("Put this item back on the shopping list.", 1, 1, 1, true)
		else
			GameTooltip:SetText("Ignore this item")
			GameTooltip:AddLine("Take it off the shopping list and out of the totals. You'll find it under the Ignored tab.", 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	b.ignore:SetScript("OnLeave", function(s)
		GameTooltip:Hide()
		if not b.ignoreAlwaysShown and not b:IsMouseOver() then s:SetAlpha(0) end
	end)

	b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, -2)
	b.name:SetPoint("RIGHT", b.ignore, "LEFT", -8, 0)
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	b.sub = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.sub:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 10, 2)
	b.sub:SetPoint("RIGHT", b.cost, "LEFT", -10, 0)
	b.sub:SetJustifyH("LEFT")
	b.sub:SetWordWrap(false)
	b.sub:SetTextColor(0.64, 0.62, 0.58)

	b:SetScript("OnEnter", function(s)
		if s.ignore:IsShown() then s.ignore:SetAlpha(1) end
		UI:RowTooltip(s)
	end)
	b:SetScript("OnLeave", function(s)
		GameTooltip:Hide()
		if not s.ignoreAlwaysShown and not s.ignore:IsMouseOver() then s.ignore:SetAlpha(0) end
	end)
	b:SetScript("OnClick", function(s, button) UI:RowClick(s, button) end)
	return b
end

function UI:AddRow(row, isUnlock, indent)
	local b = self:Acquire("row", NewRow)
	b.data = row
	b.isUnlock = isUnlock
	self:Place(b, ROW_H, indent or 12, ROW_GAP)

	SetIcon(b.icon, row)
	b.icon:SetDesaturated(row.missing > 0 or row.unavailable ~= nil or row.ignored)
	local qc = QualityColor(row.quality)
	if qc then
		b.border:SetVertexColor(qc.r, qc.g, qc.b)
		b.name:SetTextColor(qc.r, qc.g, qc.b)
	else
		b.border:SetVertexColor(0.5, 0.5, 0.5)
		b.name:SetTextColor(1, 1, 1)
	end
	b.name:SetText(row.name or "?")

	-- count: green when complete, red when missing, orange when unavailable, grey when ignored
	local color = row.missing == 0 and GREEN or (row.ignored and GREY or (row.unavailable and ORANGE or RED))
	b.count:SetText(color .. ns.CountText(row) .. "|r")

	local canIgnore = not isUnlock and row.key and (row.missing > 0 or row.ignored)
	b.ignore:SetShown(canIgnore and true or false)
	b.ignoreAlwaysShown = row.ignored and true or false
	b.ignore:SetAlpha(row.ignored and 1 or 0)
	b.ignore.tex:SetTexture(row.ignored and "Interface\\Buttons\\UI-RefreshButton" or "Interface\\Buttons\\UI-GroupLoot-Pass-Up")

	local src = row.source or {}
	if isUnlock then
		b.sub:SetText(row.missing > 0 and (RED .. "Locked|r  " .. (row.kindName or "")) or (GREEN .. "Unlocked|r"))
		b.cost:SetText("")
	elseif row.missing == 0 then
		if (row.inBag or 0) > 0 and row.type == CT.Decor then
			b.sub:SetText(CYAN .. row.inBag .. " still in your bags|r")
		else
			b.sub:SetText("You have enough")
		end
		b.cost:SetText("")
	else
		local sub
		if row.ignored then
			sub = "Ignored"
		elseif row.unavailable then
			sub = ORANGE .. "Temporarily unavailable|r"
		elseif row.lockedReq then
			sub = RED .. row.lockedReq .. "|r"
		elseif src.usable == false then
			sub = RED .. "Requirements not met|r"
		elseif (src.kind == "other" or src.kind == "unknown") and ns.IsDye(row) then
			sub = "Crafted, Auction House or vendors"
		elseif src.kind == "other" or src.kind == "unknown" then
			sub = src.method or "Hover for where to get it"
		elseif src.kind == "auction" then
			sub = "Auction House price"
		elseif src.kind ~= "scanned" then
			sub = "Price not confirmed yet"
		else
			sub = ""
		end
		b.sub:SetText(sub)
		b.cost:SetText(RowCostText(row))
	end
end

---------------------------------------------------------------------------
-- Requirement lines and budget bars
---------------------------------------------------------------------------
local function NewReq(parent)
	local r = CreateFrame("Frame", nil, parent)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAtlas(ART.listItem)
	r.bg:SetAllPoints()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetPoint("LEFT", 10, 0)
	r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
	r.text:SetPoint("RIGHT", -120, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.right = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	r.right:SetPoint("RIGHT", -12, 0)
	r.right:SetJustifyH("RIGHT")
	r.right:SetWidth(110)
	r.right:SetWordWrap(false)
	r.right:SetTextColor(0.64, 0.62, 0.58)
	return r
end

-- state: true = met, false = not met, nil = unknown
function UI:AddReq(text, state, right)
	local r = self:Acquire("req", NewReq)
	self:Place(r, 30, 4, 3)
	if state == true then r.icon:SetAtlas(ART.check)
	elseif state == false then r.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
	else r.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting") end
	r.text:SetText(state == false and (RED .. text .. "|r") or text)
	r.right:SetText(right or "")
end

local function NewBudget(parent)
	local r = CreateFrame("Frame", nil, parent)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAtlas(ART.listItem)
	r.bg:SetAllPoints()
	r.label = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	r.label:SetPoint("TOPLEFT", 12, -7)
	r.value = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	r.value:SetPoint("TOPRIGHT", -12, -8)
	r.bar = NewFillBar(r, 10)
	r.bar:SetPoint("BOTTOMLEFT", 14, 9)
	r.bar:SetPoint("BOTTOMRIGHT", -16, 9)
	return r
end

function UI:AddBudget(b)
	local r = self:Acquire("budget", NewBudget)
	self:Place(r, 46, 4, 3)
	r.label:SetText(b.name)
	if b.max and b.current then
		local free = b.max - b.current
		local ok = b.cost <= free
		r.value:SetText(("needs %d  -  %s%d free|r of %d"):format(b.cost, ok and GREEN or RED, free, b.max))
		r.bar:SetMinMaxValues(0, math.max(1, b.max))
		r.bar:SetValue(math.min(b.max, b.current + b.cost))
		if ok then r.bar:SetStatusBarColor(1, 1, 1) else r.bar:SetStatusBarColor(1, 0.4, 0.4) end
		r.bar:Show()
	else
		r.value:SetText(("needs %d  -  go to your house to check"):format(b.cost))
		r.bar:Hide()
	end
end

---------------------------------------------------------------------------
-- Tooltip and clicks
---------------------------------------------------------------------------
function UI:RowTooltip(b)
	local row = b.data
	if not row then return end
	GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
	if row.type == CT.Dye and row.itemID then
		GameTooltip:SetItemByID(row.itemID)
	else
		GameTooltip:SetText(row.name or "?", 1, 1, 1)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine("Blueprint uses", row.total, 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddDoubleLine("You have", row.have or 0, 1, 0.82, 0, 1, 1, 1)
	if (row.inBag or 0) > 0 then
		GameTooltip:AddDoubleLine("  of which in your bags", row.inBag, 1, 0.82, 0, 0.4, 0.8, 1)
		if row.type == CT.Decor then
			GameTooltip:AddLine("Use them from your bags to add them to your house chest.", 0.4, 0.8, 1, true)
		end
	end
	if row.missing > 0 then GameTooltip:AddDoubleLine("Missing", row.missing, 1, 0.82, 0, 1, 0.25, 0.25) end
	if row.usedBy and #row.usedBy > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Used in", 1, 0.82, 0)
		for _, u in ipairs(row.usedBy) do GameTooltip:AddDoubleLine("  " .. u.name, u.count, 1, 1, 1, 1, 1, 1) end
	end
	if row.placed and row.placed > 0 then GameTooltip:AddDoubleLine("Placed elsewhere", row.placed, 1, 0.82, 0, 0.7, 0.7, 0.7) end
	if row.placementCost and row.placementCost > 0 then GameTooltip:AddDoubleLine("Budget per piece", row.placementCost, 1, 0.82, 0, 1, 1, 1) end
	if row.tooltip and row.tooltip ~= "" then GameTooltip:AddLine(row.tooltip, 1, 0.25, 0.25, true) end
	if row.unavailable then GameTooltip:AddLine("Temporarily unavailable: " .. row.unavailable.reason, 1, 0.6, 0.2, true) end

	local src = row.source
	if src and not b.isUnlock then
		GameTooltip:AddLine(" ")
		if src.vendor then
			GameTooltip:AddDoubleLine("Vendor", src.vendor, 1, 0.82, 0, 1, 1, 1)
			if src.zone then GameTooltip:AddDoubleLine("Location", src.zone, 1, 0.82, 0, 1, 1, 1) end
			-- Other vendors the catalog lists (e.g. the other neighborhood's)
			for _, alt in ipairs(src.alternatives or {}) do
				if alt.vendor and alt.vendor ~= src.vendor then
					GameTooltip:AddDoubleLine("Also sold by", alt.vendor .. (alt.zone and (" (" .. alt.zone .. ")") or ""), 1, 0.82, 0, 0.75, 0.75, 0.75)
				end
			end
		end
		if row.missing > 0 then GameTooltip:AddDoubleLine("Cost for missing", RowCostText(row), 1, 0.82, 0, 1, 1, 1) end
		if src.stack and src.stack > 1 then GameTooltip:AddLine(("Sold in stacks of %d"):format(src.stack), 0.7, 0.7, 0.7) end
		for _, r in ipairs(src.reqs or {}) do
			if r.met == false then GameTooltip:AddLine(r.text, 1, 0.25, 0.25, true)
			elseif r.met == true then GameTooltip:AddLine(r.text, 0.25, 1, 0.25, true)
			else GameTooltip:AddLine(r.text .. " (not checked yet)", 1, 0.82, 0, true) end
		end
		if src.kind == "scanned" then
			GameTooltip:AddLine(("Price checked at the vendor %s"):format(src.time and date("%b %d", src.time) or ""), 0.5, 0.8, 1)
		elseif src.vendor then
			GameTooltip:AddLine("Visit the vendor once to confirm price and requirements.", 0.5, 0.8, 1, true)
		end
		if src.parsed and #src.parsed.lines > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine("Catalog source:", 1, 0.82, 0)
			for _, l in ipairs(src.parsed.lines) do GameTooltip:AddLine(l, 0.8, 0.8, 0.8, true) end
		end
	elseif row.sourceText and row.sourceText ~= "" then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(row.sourceText, 0.8, 0.8, 0.8, true)
	end

	GameTooltip:AddLine(" ")
	if row.ignored then GameTooltip:AddLine("Ignored - not on the shopping list or in the totals.", 0.6, 0.6, 0.6, true) end
	if row.type == CT.Decor then
		GameTooltip:AddLine("Shift-click: link in chat   Ctrl-click: preview", 0, 1, 0)
		GameTooltip:AddLine("Alt-click: track source   Right-click: map pin to vendor", 0, 1, 0)
	elseif row.type == CT.Dye then
		GameTooltip:AddLine("Shift-click: link in chat   Right-click: map pin to vendor", 0, 1, 0)
	end
	GameTooltip:Show()
end

function UI:ToggleTrack(decorID)
	local CTT = Enum.ContentTrackingType.Decor
	if not C_ContentTracking.IsTrackable(CTT, decorID) then
		ns.Print("The game can't track that one (no known source location).")
		return
	end
	if C_ContentTracking.IsTracking(CTT, decorID) then
		C_ContentTracking.StopTracking(CTT, decorID, Enum.ContentTrackingStopType.Manual)
	else
		local err = C_ContentTracking.StartTracking(CTT, decorID)
		if err then ns.Print("Couldn't track it (" .. tostring(err) .. "). You may be at the 15 item limit.") end
	end
end

function UI:RowClick(b, button)
	local row = b.data
	if not row then return end
	local src = row.source or {}
	if button == "RightButton" then
		ns.Nav:PinRow(row)
		return
	end
	if IsShiftKeyDown() then
		local link
		if row.type == CT.Decor and C_HousingDecor and C_HousingDecor.GetDecorHyperlink then
			link = C_HousingDecor.GetDecorHyperlink(row.id)
		elseif row.itemID then
			link = select(2, C_Item.GetItemInfo(row.itemID))
		end
		if link then
			if ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(link)
			elseif ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
		end
	elseif IsControlKeyDown() and row.type == CT.Decor then
		if not HousingFramesUtil then C_AddOns.LoadAddOn("Blizzard_HousingTemplates") end
		if HousingFramesUtil and HousingFramesUtil.PreviewHousingDecorID then
			HousingFramesUtil.PreviewHousingDecorID(row.id)
		end
	elseif IsAltKeyDown() and row.type == CT.Decor then
		self:ToggleTrack(row.id)
	end
end

function UI:TrackAllMissing()
	if not BSL.list then return end
	local CTT = Enum.ContentTrackingType.Decor
	local added, skipped = 0, 0
	for _, row in ipairs(BSL.list.buyable) do
		if row.type == CT.Decor and row.missing > 0 and not row.invalid and not row.ignored then
			if C_ContentTracking.IsTrackable(CTT, row.id) and not C_ContentTracking.IsTracking(CTT, row.id) then
				local err = C_ContentTracking.StartTracking(CTT, row.id)
				if err then skipped = skipped + 1 else added = added + 1 end
			end
		end
	end
	ns.Print(("Tracking %d more decor piece(s).%s"):format(added, skipped > 0 and (" " .. skipped .. " skipped (tracking limit reached).") or ""))
end

function UI:PrintList()
	if not BSL.list then return end
	ns.Print("Missing for " .. BSL.list.code .. ":")
	local expansions, others, unavailable = BSL:GroupedByExpansion()
	local function PrintGroup(g, indent)
		print(("%s%s%s|r %s"):format(indent, GOLD, g.title, g.sub and (GREY .. "(" .. g.sub .. ")|r") or ""))
		for _, row in ipairs(g.rows) do
			print(("%s  %dx %s  %s"):format(indent, row.missing, row.name or "?", RowCostText(row)))
		end
	end
	for _, e in ipairs(expansions) do
		print("  " .. GOLD .. e.name .. "|r" .. (e.copper > 0 and ("  " .. ns.FormatMoney(e.copper)) or ""))
		for _, z in ipairs(e.zones) do
			print("    |cffffffff" .. z.name .. "|r" .. (z.copper > 0 and ("  " .. ns.FormatMoney(z.copper)) or ""))
			for _, g in ipairs(z.groups) do PrintGroup(g, "      ") end
		end
	end
	for _, g in ipairs(others) do PrintGroup(g, "  ") end
	if #unavailable > 0 then
		print("  " .. ORANGE .. "Temporarily Unavailable|r")
		for _, g in ipairs(unavailable) do PrintGroup(g, "    ") end
	end
	local t = BSL.list.totals
	if t then print("  Total gold: " .. ns.FormatMoney(t.copper)) end
end

---------------------------------------------------------------------------
-- Render
---------------------------------------------------------------------------
function UI:UpdateCard()
	local card, list = self.card, BSL.list
	if not list then
		card.title:SetText("No blueprint loaded")
		card.code:SetText("")
		card.bar:SetValue(0)
		card.bar.text:SetText(GREY .. "Paste a code above to get started|r")
		card.cost:SetText("-")
		card.wallet:SetText("")
		return
	end
	local t = list.totals
	local needed, have = 0, 0
	for _, row in ipairs(list.buyable) do
		needed = needed + row.total
		have = have + math.min(row.total, row.have or 0)
	end
	local pct = needed > 0 and have / needed or 1
	card.title:SetText(t.missingCount == 0 and (GREEN .. "Ready to build|r") or ("%d piece%s to go"):format(t.missingCount, t.missingCount == 1 and "" or "s"))
	card.code:SetText(list.code)
	card.bar:SetValue(pct)
	card.bar.text:SetText(("%d of %d pieces  -  %d%%"):format(have, needed, math.floor(pct * 100 + 0.5)))

	-- Compact: amounts with icons only. If that still doesn't fit, the tail becomes "+N more".
	local function FitLine(fs, parts, sep, empty)
		if #parts == 0 then fs:SetText(empty or "") return end
		for n = #parts, 1, -1 do
			local text = table.concat(parts, sep, 1, n)
			if n < #parts then text = text .. GREY .. ("  +%d more|r"):format(#parts - n) end
			fs:SetText(text)
			if not (fs.IsTruncated and fs:IsTruncated()) then return end
		end
	end

	local costParts = {}
	if t.copper > 0 then table.insert(costParts, ns.FormatGold(t.copper)) end
	for _, c in ipairs(t.currencyRows) do table.insert(costParts, ns.CurrencyShort(c.id, c.need)) end
	for _, c in ipairs(t.itemRows or {}) do
		table.insert(costParts, ("%s |T%d:0|t"):format(BreakUpLargeNumbers(c.need), C_Item.GetItemIconByID(c.id) or 134400))
	end
	FitLine(card.cost, costParts, "   ", t.missingCount == 0 and "Nothing" or GREY .. "Unknown|r")

	local shortParts, notes = {}, {}
	if t.copper > 0 and t.shortCopper > 0 then table.insert(shortParts, ns.FormatGold(t.shortCopper)) end
	for _, c in ipairs(t.currencyRows) do
		if c.short > 0 then table.insert(shortParts, ns.CurrencyShort(c.id, c.short)) end
	end
	local wallet = {}
	if #shortParts > 0 then
		table.insert(wallet, RED .. "Short " .. table.concat(shortParts, "  ") .. "|r")
	elseif t.copper > 0 or #t.currencyRows > 0 then
		table.insert(wallet, GREEN .. "You can afford it all|r")
	end
	if t.unavailable > 0 then table.insert(wallet, ORANGE .. t.unavailable .. " unavailable now|r") end
	if t.ignored > 0 then table.insert(wallet, GREY .. t.ignored .. " ignored|r") end
	FitLine(card.wallet, wallet, GREY .. "  -  |r")
end

-- Builds the requirement lines once so the tab can show a count.
function UI:CollectReqs()
	local list = BSL.list
	local out = { unmetCount = 0 }
	if not list then return out end
	local t = list.totals
	for _, f in ipairs(list.blocking) do
		table.insert(out, { text = "Blocks import: " .. f.text, state = false }); out.unmetCount = out.unmetCount + 1
	end
	for _, f in ipairs(list.unmet) do
		local isBlocking = false
		for _, bf in ipairs(list.blocking) do if bf.key == f.key then isBlocking = true end end
		if not isBlocking and f.key ~= "MissingDecor" and f.key ~= "MissingDye" then
			table.insert(out, { text = f.text, state = false }); out.unmetCount = out.unmetCount + 1
		end
	end
	for _, r in ipairs(t.reqs) do
		local who = #r.items == 1 and r.items[1] or Plural(#r.items, "item")
		table.insert(out, { text = r.text, state = r.met, right = who })
		if r.met == false then out.unmetCount = out.unmetCount + 1 end
	end
	out.locked = {}
	for _, row in ipairs(list.unlocks) do
		if row.missing > 0 or row.invalid then table.insert(out.locked, row); out.unmetCount = out.unmetCount + 1 end
	end
	return out
end

function UI:UpdateTabs(reqs)
	local tab = ns.db.settings.tab or "list"
	local list = BSL.list
	local counts = {
		list = list and list.totals.missingKinds or 0,
		reqs = reqs.unmetCount or 0,
		owned = list and list.totals.ownedKinds or 0,
		ignored = list and list.totals.ignoredKinds or 0,
	}
	local ts = self.tabSystem
	local selected = 1
	for i, t in ipairs(TABS) do
		local id = self.tabIDs[i]
		local button = ts:GetTabButton(id)
		if button then
			local n = counts[t.key]
			button.tabText = (n and n > 0) and ("%s (%d)"):format(t.label, n) or t.label
			if button.UpdateTabText then button:UpdateTabText() end
			-- Blizzard sizes the tab from the label's *current* width, which is still the old
			-- (shorter) text's. Clear it so the tab measures the new text, then add padding.
			if button.Text then
				button.Text:SetWidth(0)
				local w = button.Text.GetUnboundedStringWidth and button.Text:GetUnboundedStringWidth() or button.Text:GetStringWidth()
				button.Text:SetWidth(w + 4)
				button.textPadding = 16
			end
			if button.UpdateTabWidth then button:UpdateTabWidth() end
		end
		if t.key == tab then selected = id end
	end
	ts:SetTabNotification(self.tabIDs[2], (reqs.unmetCount or 0) > 0)
	ts:SetTabVisuallySelected(selected)
	if ts.MarkDirty then ts:MarkDirty() end
	return tab
end

function UI:RenderEmpty()
	self.y = self.y - 40
	self:AddText(WHITE .. "Paste a Housing Blueprint code above|r", "GameFontNormalLarge", 0, 0):SetJustifyH("CENTER")
	self:AddText(GREY .. "or Alt-click a blueprint link in chat, or type /bsl <code>|r", "GameFontHighlight", 0, 8):SetJustifyH("CENTER")
	self:AddText(GREY .. "Tip: open each vendor once and the addon remembers its exact prices and requirements.|r", "GameFontHighlightSmall", 0, 24):SetJustifyH("CENTER")
	if #ns.Blueprints:All() > 0 then
		self:AddText(GREY .. "Or pick one of your saved blueprints from the menu at the top right.|r", "GameFontDisableSmall", 0, 12):SetJustifyH("CENTER")
	elseif ns.db.recent[1] then
		self:AddText(GREY .. "Last list: " .. ns.db.recent[1] .. "|r", "GameFontDisableSmall", 0, 12):SetJustifyH("CENTER")
	end
end

function UI:RenderList()
	local list = BSL.list
	local t = list.totals
	local expansions, others, unavailable, hereExp = BSL:GroupedByExpansion()
	local zones = expansions -- only used for "anything to show?" checks below

	if #zones == 0 and #others == 0 and #unavailable == 0 then
		self.y = self.y - 40
		self:AddText(GREEN .. "You have everything this blueprint needs.|r", "GameFontNormalLarge", 0, 0):SetJustifyH("CENTER")
		return
	end

	-- Short notes, only when they matter
	local notes = {}
	if #t.unpriced > 0 then table.insert(notes, GOLD .. Plural(#t.unpriced, "item") .. " without a confirmed price - open those vendors once|r") end
	if t.fromAuction > 0 then table.insert(notes, GREY .. "Includes " .. ns.FormatMoney(t.fromAuction) .. " of Auction House estimates|r") end
	if #t.notVendor > 0 then table.insert(notes, GREY .. Plural(#t.notVendor, "item") .. " not from vendors aren't in the total|r") end
	for _, n in ipairs(notes) do self:AddText(n, "GameFontHighlightSmall", 0, 2) end

	-- Expansion > zone > vendor > items
	local here = ns.CurrentZone()
	for ei, e in ipairs(expansions) do
		local collapsed = self:AddExpansion(e, e.name == hereExp, (ei == 1 and #notes == 0) and 0 or 18)
		if not collapsed then
			for zi, z in ipairs(e.zones) do
				local info = ("%s  -  %s"):format(Plural(#z.groups, "vendor"), Plural(z.pieces, "piece"))
				if z.copper > 0 then info = info .. "  -  " .. ns.FormatMoney(z.copper) end
				self:AddBanner(z.name, info, {
					gap = zi == 1 and 10 or 14,
					tag = (z.name == here and e.name == hereExp) and (GREEN .. "You are here|r") or nil,
				})
				for _, g in ipairs(z.groups) do
					self:AddVendor(g)
					for _, row in ipairs(g.rows) do self:AddRow(row) end
				end
			end
		end
	end

	-- Dyes get their own section; everything else without a vendor goes under "Not from a vendor".
	local dyes, rest = nil, {}
	for _, g in ipairs(others) do
		if g.key == "~dyes" then dyes = g else table.insert(rest, g) end
	end
	if dyes then
		local pieces = 0
		for _, row in ipairs(dyes.rows) do pieces = pieces + row.missing end
		local info = Plural(pieces, "dye")
		if dyes.copper > 0 then info = info .. "  -  " .. ns.FormatMoney(dyes.copper) end
		self:AddBanner("Dyes", info, { gap = #zones == 0 and 0 or 16 })
		self:AddText(GREY .. "Crafted, from the Auction House, or from vendors. Prices come from Auctionator or TSM if you have one, or from a vendor once you've opened one that sells them.|r", "GameFontHighlightSmall", 4, 0)
		for _, row in ipairs(dyes.rows) do self:AddRow(row) end
	end
	if #rest > 0 then
		self:AddBanner("Not from a vendor", "Crafted, dropped, quests, achievements", { muted = true, gap = (#zones == 0 and not dyes) and 0 or 16 })
		for _, g in ipairs(rest) do
			self:AddLabel(g.title, g.sub, 6)
			for _, row in ipairs(g.rows) do self:AddRow(row) end
		end
	end

	if #unavailable > 0 then
		self:AddBanner("Temporarily Unavailable", Plural(t.unavailable, "piece") .. (t.unavailableCopper > 0 and ("  -  " .. ns.FormatMoney(t.unavailableCopper)) or ""),
			{ accent = C.orange })
		self:AddText(GREY .. "Not obtainable right now. These move back up when their endeavor or holiday is active.|r", "GameFontHighlightSmall", 4, 0)
		for _, g in ipairs(unavailable) do
			self:AddLabel(g.title, g.sub, 6)
			for _, row in ipairs(g.rows) do self:AddRow(row) end
		end
	end
end

function UI:RenderReqs(reqs)
	local list = BSL.list
	if not list.hasHouse then
		self:AddText(GREY .. "You're not at your house, so placement budget can't be checked.|r", "GameFontHighlightSmall", 4, 0)
	end
	local budgets = {}
	for _, b in ipairs(list.budgets) do if b.cost > 0 then table.insert(budgets, b) end end
	if #budgets > 0 then
		self:AddBanner("Placement budget", nil, { gap = list.hasHouse and 0 or 10 })
		for _, b in ipairs(budgets) do self:AddBudget(b) end
	end
	if #reqs > 0 then
		self:AddBanner("Requirements", "Red = you don't meet it yet")
		for _, r in ipairs(reqs) do self:AddReq(r.text, r.state, r.right) end
	end
	if #reqs.locked > 0 then
		self:AddBanner("Unlocks needed", "Rooms, fixtures and house styles")
		for _, row in ipairs(reqs.locked) do self:AddRow(row, true, 4) end
	end
	if #budgets == 0 and #reqs == 0 and #reqs.locked == 0 then
		self.y = self.y - 40
		self:AddText(GREEN .. "No requirements - you can import this blueprint.|r", "GameFontNormalLarge", 0, 0):SetJustifyH("CENTER")
	end
end

function UI:RenderOwned()
	local list = BSL.list
	local owned = BSL:OwnedRows()
	local unlocked = {}
	for _, row in ipairs(list.unlocks) do if row.missing == 0 and not row.invalid then table.insert(unlocked, row) end end
	if #owned == 0 and #unlocked == 0 then
		self.y = self.y - 40
		self:AddText(GREY .. "You don't have any of this blueprint's pieces yet.|r", "GameFontNormalLarge", 0, 0):SetJustifyH("CENTER")
		return
	end
	if #owned > 0 then
		self:AddBanner("Decor and dyes", Plural(#owned, "type"), { gap = 0, accent = C.green })
		for _, row in ipairs(owned) do self:AddRow(row, false, 4) end
	end
	if #unlocked > 0 then
		self:AddBanner("Unlocked", Plural(#unlocked, "item"), { accent = C.green })
		for _, row in ipairs(unlocked) do self:AddRow(row, true, 4) end
	end
end

function UI:RenderIgnored()
	local rows = BSL:IgnoredRows()
	if #rows == 0 then
		self.y = self.y - 40
		self:AddText(GREY .. "Nothing ignored.|r", "GameFontNormalLarge", 0, 0):SetJustifyH("CENTER")
		self:AddText(GREY .. "Hover an item on the shopping list and click the X to ignore it.|r", "GameFontHighlightSmall", 0, 8):SetJustifyH("CENTER")
		return
	end
	local t = BSL.list.totals
	local info = Plural(t.ignored, "piece")
	if t.ignoredCopper > 0 then info = info .. "  -  " .. ns.FormatMoney(t.ignoredCopper) .. " not counted" end
	self:AddBanner("Ignored", info, { gap = 0, muted = true })
	self:AddText(GREY .. "Not on the shopping list, not in the totals, and the vendor Buy button skips them. Click the arrow to put one back.|r", "GameFontHighlightSmall", 4, 0)
	for _, row in ipairs(rows) do self:AddRow(row, false, 4) end

	local b = self:Acquire("restoreAll", function(parent)
		local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		btn:SetText("Stop ignoring all")
		btn:SetScript("OnClick", function()
			for _, r in ipairs(BSL:IgnoredRows()) do ns.db.ignored[r.key] = nil end
			BSL:ComputeTotals(); UI:Refresh()
			if ns.UpdateBuyButton then ns.UpdateBuyButton() end
		end)
		return btn
	end)
	self.y = self.y - 12
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", self.content, "TOPLEFT", 4, self.y)
	b:SetSize(150, 24)
	self.y = self.y - 24
end

function UI:Refresh()
	if self.RefreshMini then self:RefreshMini() end
	if ns.AH then ns.AH:Refresh() end
	if not self.frame or not self.frame:IsShown() then return end
	self:ReleaseAll()
	self.y, self.rowCount = 0, 0
	self.content:SetWidth(self.scroll:GetWidth())

	self:UpdateCard()
	self:UpdatePicker()
	local reqs = self:CollectReqs()
	local tab = self:UpdateTabs(reqs)

	if BSL.status then
		self:AddText(GOLD .. BSL.status .. "|r", "GameFontNormal", 4, 4)
		self.y = self.y - 6
	end
	if not BSL.list then
		if not BSL.status then self:RenderEmpty() end
	elseif tab == "reqs" then
		self:RenderReqs(reqs)
	elseif tab == "owned" then
		self:RenderOwned()
	elseif tab == "ignored" then
		self:RenderIgnored()
	else
		self:RenderList()
	end
	self.content:SetHeight(-self.y + 12)
end

---------------------------------------------------------------------------
-- Alt-click blueprint links in chat
---------------------------------------------------------------------------
hooksecurefunc("SetItemRef", function(link, text)
	if not IsAltKeyDown() or type(link) ~= "string" then return end
	local code = link:match("^housingblueprint:([^:]+)")
	if not code then return end
	if not C_HousingBlueprint.IsShareCodeValid(code) then code = ns.ExtractCode(text) end
	if code then
		UI:Show()
		UI.editBox:SetText(code)
		BSL:Load(code)
	end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_BLUEPRINTSHOPPINGLIST1 = "/bsl"
SLASH_BLUEPRINTSHOPPINGLIST2 = "/blueprintshop"
SlashCmdList.BLUEPRINTSHOPPINGLIST = function(msg)
	msg = strtrim(msg or "")
	local cmd = msg:lower()
	if cmd == "" then
		UI:Toggle()
		local open = UI.frame:IsShown() or (UI.mini and UI.mini:IsShown())
		if open and not BSL.list then BSL:Reload() end
	elseif cmd == "mark" then
		ns.db.settings.raidMarker = (tonumber(ns.db.settings.raidMarker) or 6) > 0 and 0 or 6
		ns.Print("Raid marker on targeted vendors: " .. (ns.db.settings.raidMarker > 0 and "on (blue square)" or "off"))
		if ns.Nav then ns.Nav:ApplyTarget() end
	elseif cmd == "ping" then
		ns.db.settings.pingTarget = ns.db.settings.pingTarget == false
		ns.Print("Ping targeted vendors: " .. (ns.db.settings.pingTarget and "on" or "off"))
		if ns.Nav then ns.Nav:ApplyTarget() end
	elseif cmd == "save" or cmd:match("^save%s") then
		local name = strtrim(msg):match("^%S+%s+(.+)$")
		if BSL.list and not BSL.list.combined then
			if name then ns.Blueprints:Save(BSL.list.code, name); BSL.list.name = ns.Blueprints:NameFor(BSL.list.code); UI:Refresh()
			else UI:SaveCurrent() end
		else ns.Print("Load a blueprint first, then /bsl save <name>.") end
	elseif cmd == "all" or cmd == "combined" then
		BSL:LoadCombined()
	elseif cmd:match("^learnkey") then
		local key = strtrim(msg):match("^%S+%s+(%S+)$")
		if not key then
			ns.Print("Usage: /bsl learnkey <key>  (e.g. F, G, CTRL-F, SHIFT-E)   /bsl learnkey none")
		else
			key = key:upper()
			ns.db.settings.learnKey = (key == "NONE") and "" or key
			if ns.Learn then ns.Learn:ApplyKey() end
			ns.Print(key == "NONE" and "Learn decor key turned off." or ("Learn decor key: " .. key .. " (only while the button is showing)."))
		end
	elseif cmd == "learn" then
		if ns.Learn then ns.Learn:Show() end
	elseif cmd == "ah" or cmd == "auction" then
		if ns.AH then ns.AH:Toggle() end
	elseif cmd == "debug" then
		ns.debug = not ns.debug
		ns.Print("Debug messages " .. (ns.debug and "on" or "off") .. ".")
	elseif cmd == "settings" or cmd == "options" or cmd == "config" then
		ns.OpenSettings()
	elseif cmd == "minimap" then
		ns.ToggleMinimapButton()
	elseif cmd == "mini" or cmd == "min" then
		UI:Minimize()
	elseif cmd == "max" then
		UI:Maximize()
	elseif cmd == "refresh" then
		BSL:Reload()
	elseif cmd == "print" then
		UI:PrintList()
	elseif cmd == "pin" then
		if ns.Nav.selected and ns.Nav.selected.group then ns.Nav:PinGroup(ns.Nav.selected.group)
		else ns.Print("Click a vendor heading in the list first.") end
	elseif cmd == "unignore" then
		wipe(ns.db.ignored)
		ns.Print("Nothing is ignored any more.")
		if BSL.list then BSL:ComputeTotals(); UI:Refresh() end
	elseif cmd == "forget" then
		wipe(ns.db.vendors)
		ns.Print("Forgot all saved vendor prices.")
		BSL:Recompute()
	elseif cmd == "help" then
		ns.Print("/bsl - open the window   /bsl <code> - load a blueprint   /bsl settings   /bsl save <name>   /bsl all (all saved blueprints combined)   /bsl ah (Auction House list)   /bsl learn (learn decor in your bags)   /bsl mini / max   /bsl minimap (show/hide the minimap button)   /bsl mark, /bsl ping (turn the marker or ping on/off)   /bsl refresh   /bsl pin (map pin on the selected vendor)   /bsl print   /bsl unignore (clear ignored items)   /bsl forget (clear saved vendor prices)")
	else
		UI:Show()
		UI.editBox:SetText(msg)
		BSL:Load(msg)
	end
end

---------------------------------------------------------------------------
-- Saved blueprints: picker menu and name prompts
---------------------------------------------------------------------------
StaticPopupDialogs["BLUEPRINTSHOPPINGLIST_NAME"] = {
	text = "%s",
	button1 = ACCEPT or "Accept",
	button2 = CANCEL or "Cancel",
	hasEditBox = true,
	maxLetters = 48,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnShow = function(self, data)
		local eb = self.EditBox or self.editBox or (self.GetEditBox and self:GetEditBox())
		if eb then eb:SetText(data and data.default or ""); eb:HighlightText(); eb:SetFocus() end
	end,
	OnAccept = function(self, data)
		local eb = self.EditBox or self.editBox or (self.GetEditBox and self:GetEditBox())
		if data and data.fn and eb then data.fn(eb:GetText()) end
	end,
	EditBoxOnEnterPressed = function(self, data)
		local parent = self:GetParent()
		if data and data.fn then data.fn(self:GetText()) end
		parent:Hide()
	end,
	EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

StaticPopupDialogs["BLUEPRINTSHOPPINGLIST_DELETE"] = {
	text = "Remove \"%s\" from your saved blueprints?",
	button1 = YES or "Yes",
	button2 = NO or "No",
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnAccept = function(self, data) if data then ns.Blueprints:Delete(data) end end,
}

function UI:AskName(prompt, default, fn)
	StaticPopup_Show("BLUEPRINTSHOPPINGLIST_NAME", prompt, nil, { default = default, fn = fn })
end

function UI:SaveCurrent()
	local list = BSL.list
	if not list or list.combined then
		ns.Print("Load a blueprint first, then save it.")
		return
	end
	local BP = ns.Blueprints
	local existing = BP:Find(list.code)
	self:AskName("Name this blueprint:", existing and existing.name or ("Blueprint " .. (#BP:All() + 1)), function(name)
		BP:Save(list.code, name)
		list.name = BP:NameFor(list.code)
		UI:Refresh()
	end)
end

function UI:BlueprintMenu(root)
	local BP = ns.Blueprints
	local list = BSL.list
	local current = list and (list.combined and BP.ALL or list.code)
	local saved = BP:All()

	root:CreateTitle("Saved blueprints")
	if #saved == 0 then
		root:CreateButton(GREY .. "None yet. Load one, then save it below.|r", function() end):SetEnabled(false)
	end
	for _, bp in ipairs(saved) do
		local code = bp.code
		root:CreateRadio(bp.name, function() return current == code end, function() BSL:Load(code) end)
	end
	if #saved >= 2 then
		root:CreateDivider()
		root:CreateRadio("All saved blueprints (combined)", function() return current == BP.ALL end, function() BSL:LoadCombined() end)
	end

	root:CreateDivider()
	if list and not list.combined then
		root:CreateButton(BP:Find(list.code) and "Rename this blueprint..." or "Save this blueprint...", function() UI:SaveCurrent() end)
	end
	if #saved > 0 then
		local manage = root:CreateButton("Manage saved blueprints")
		for _, bp in ipairs(saved) do
			local code = bp.code
			local sub = manage:CreateButton(bp.name)
			sub:CreateButton("Rename...", function()
				UI:AskName("New name for \"" .. bp.name .. "\":", bp.name, function(name) BP:Rename(code, name) end)
			end)
			sub:CreateCheckbox("Include in \"All saved blueprints\"", function() return bp.inAll ~= false end,
				function() BP:SetInAll(code, bp.inAll == false) end)
			sub:CreateButton("Copy code", function()
				if UI.editBox then UI.editBox:SetText(code); UI.editBox:SetFocus(); UI.editBox:HighlightText() end
			end)
			sub:CreateButton(RED .. "Remove|r", function()
				StaticPopup_Show("BLUEPRINTSHOPPINGLIST_DELETE", bp.name, nil, code)
			end)
		end
	end
end

function UI:PickerText()
	local list = BSL.list
	if not list then return "Saved blueprints" end
	if list.combined then return "All saved blueprints" end
	return list.name or (GREY .. "Not saved|r")
end

-- Window title and picker text follow the list you're looking at.
function UI:UpdatePicker()
	local list = BSL.list
	local name = list and list.name
	self.frame.title:SetText(name and ("Blueprint Shopping List  -  " .. name) or "Blueprint Shopping List")
	if self.picker then
		local text = self:PickerText()
		self.picker:SetDefaultText(text)
		if self.picker.GenerateMenu then self.picker:GenerateMenu() end
		if self.picker.OverrideText then self.picker:OverrideText(text) end
	end
	if list and list.combined and self.editBox and not self.editBox:HasFocus() then self.editBox:SetText("") end
end

-- Full cost breakdown: every currency by name, what you have and what you're short.
function UI:CostTooltip(owner)
	local list = BSL.list
	local t = list and list.totals
	if not t then return end
	GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
	GameTooltip:SetText("Cost of what's missing")
	local function Line(label, need, have, fmt)
		local short = math.max(0, need - have)
		local r, g, b = 0.4, 1, 0.4
		if short > 0 then r, g, b = 1, 0.35, 0.35 end
		GameTooltip:AddDoubleLine(label, fmt(need), 1, 0.82, 0, 1, 1, 1)
		GameTooltip:AddDoubleLine("    you have", fmt(have) .. (short > 0 and ("  (short " .. fmt(short) .. ")") or ""), 0.7, 0.7, 0.7, r, g, b)
	end
	if t.copper > 0 then Line("Gold", t.copper, t.haveCopper or GetMoney(), ns.FormatGold) end
	for _, c in ipairs(t.currencyRows) do
		local info = C_CurrencyInfo.GetCurrencyInfo(c.id)
		local icon = info and info.iconFileID or 134400
		Line(("|T%d:0|t %s"):format(icon, info and info.name or ("Currency " .. c.id)), c.need, c.have,
			function(n) return BreakUpLargeNumbers(n) end)
	end
	for _, c in ipairs(t.itemRows or {}) do
		local name = C_Item.GetItemNameByID(c.id) or ("Item " .. c.id)
		Line(("|T%d:0|t %s"):format(C_Item.GetItemIconByID(c.id) or 134400, name), c.need, c.have,
			function(n) return BreakUpLargeNumbers(n) end)
	end
	if t.fromAuction and t.fromAuction > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Includes " .. ns.FormatGold(t.fromAuction) .. " in Auction House prices.", 0.7, 0.7, 0.7, true)
	end
	if t.unavailable > 0 then GameTooltip:AddLine(t.unavailable .. " piece(s) unavailable right now aren't counted.", 1, 0.6, 0.2, true) end
	if t.ignored > 0 then GameTooltip:AddLine(t.ignored .. " ignored piece(s) aren't counted.", 0.7, 0.7, 0.7, true) end
	GameTooltip:Show()
end
