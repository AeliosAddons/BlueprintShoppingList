-- Blueprint Shopping List: Auction House companion
-- A small list beside the Auction House window with only the missing decor you can buy
-- there: crafted (profession) decor, dyes, and anything with an Auction House price.
-- Click an item to search for it. Prices you see in Auction House searches are remembered.

local ADDON, ns = ...
local BSL = ns.BSL
local UI = ns.UI

local W, MAX_H, ROW_H = 400, 460, 34  -- wide enough for names like "Literature of the Green Dragonflight"
local GREEN, GREY, RED, GOLD = "|cff5ce65c", "|cffa39e93", "|cffff5a5a", "|cffffd100"

local AH = {}
ns.AH = AH

---------------------------------------------------------------------------
-- Prices seen in the Auction House (lowest buyout per item, from browse results)
---------------------------------------------------------------------------
local function PriceDB()
	ns.db.ahPrices = ns.db.ahPrices or {}
	return ns.db.ahPrices
end

function ns.SeenAuctionPrice(itemID)
	local p = itemID and ns.db and ns.db.ahPrices and ns.db.ahPrices[itemID]
	if p and p.price and p.price > 0 then return p.price, p.time end
	return nil
end

local function RecordBrowseResults()
	if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
	local results = C_AuctionHouse.GetBrowseResults()
	if not results then return end
	local db, changed = PriceDB(), false
	for _, r in ipairs(results) do
		local id = r.itemKey and r.itemKey.itemID
		if id and r.minPrice and r.minPrice > 0 then
			db[id] = { price = r.minPrice, time = time() }
			changed = true
		end
	end
	if changed and BSL.list then ns.QueueRecompute() end
end

---------------------------------------------------------------------------
-- Which missing items can be bought on the Auction House
---------------------------------------------------------------------------
local AH_WORDS = { "profession", "crafted", "crafting", "auction" }

local function IsAuctionable(row)
	if row.missing <= 0 or row.ignored or row.invalid or row.unavailable then return false end
	if ns.IsDye(row) then return true end
	local src = row.source or {}
	if src.kind == "auction" then return true end
	if row.itemID and (ns.SeenAuctionPrice(row.itemID) or ns.AuctionPrice(row.itemID)) then return true end
	for _, line in ipairs(src.parsed and src.parsed.lines or {}) do
		local l = line:lower()
		for _, w in ipairs(AH_WORDS) do
			if l:find(w, 1, true) then return true end
		end
	end
	return false
end

-- Best price we know: your own Auction House searches, then Auctionator/TSM.
local function UnitPrice(row)
	local seen = ns.SeenAuctionPrice(row.itemID)
	if seen then return seen, "seen" end
	local p, from = ns.AuctionPrice(row.itemID)
	if p then return p, from end
	return nil
end

function AH:Rows()
	local out = {}
	if not BSL.list then return out end
	for _, row in ipairs(BSL.list.buyable) do
		if IsAuctionable(row) then table.insert(out, row) end
	end
	table.sort(out, function(a, b)
		local ad, bd = ns.IsDye(a) and 1 or 0, ns.IsDye(b) and 1 or 0
		if ad ~= bd then return ad < bd end -- decor first, dyes after
		return (a.name or "") < (b.name or "")
	end)
	return out
end

---------------------------------------------------------------------------
-- Searching
---------------------------------------------------------------------------
function AH:Search(row)
	local f = AuctionHouseFrame
	if not (f and f:IsShown() and f.SearchBar) then return end
	if f.SetDisplayMode and AuctionHouseFrameDisplayMode then
		f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
	end
	-- Quotes = exact name match on the Auction House.
	f.SearchBar:SetSearchText('"' .. (row.name or "") .. '"')
	f.SearchBar:StartSearch()
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function NewRow(parent)
	local b = CreateFrame("Button", nil, parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- Flat rows with thin gold-brown edges: square ends line up cleanly in a list.
	b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
	b.bg:SetColorTexture(0.06, 0.05, 0.04, 0.85)
	-- A 1px frame on all four sides.
	local function Edge(p1, p2, w, h)
		local t = b:CreateTexture(nil, "BORDER")
		t:SetColorTexture(0.5, 0.4, 0.24, 0.55)
		t:SetPoint(p1); t:SetPoint(p2)
		if w then t:SetWidth(w) end
		if h then t:SetHeight(h) end
		return t
	end
	b.edgeTop    = Edge("TOPLEFT", "TOPRIGHT", nil, 1)
	b.edgeBottom = Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
	b.edgeLeft   = Edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
	b.edgeRight  = Edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
	b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints()
	b.hl:SetColorTexture(1, 0.85, 0.5, 0.08)
	-- Same look as the main window's item rows: a framed icon inside the row's left end.
	-- A dark square behind the icon, so cut-out decor pictures still fill their frame.
	b.iconBg = b:CreateTexture(nil, "BORDER", nil, 1)
	b.iconBg:SetSize(24, 24); b.iconBg:SetPoint("LEFT", 7, 0)
	b.iconBg:SetColorTexture(0, 0, 0, 0.9)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(24, 24); b.icon:SetPoint("LEFT", 7, 0)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetPoint("TOPLEFT", b.icon, -1, 1)
	b.border:SetPoint("BOTTOMRIGHT", b.icon, 1, -1)
	b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	-- Fixed columns on the right, kept clear of the row art's slanted end.
	b.price = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.price:SetPoint("RIGHT", -10, 0)
	b.price:SetWidth(64)
	b.price:SetJustifyH("RIGHT"); b.price:SetWordWrap(false)
	b.search = b:CreateTexture(nil, "ARTWORK")
	b.search:SetSize(14, 14)
	b.search:SetPoint("RIGHT", -12, 0)
	b.search:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
	b.search:SetVertexColor(0.7, 0.7, 0.7)
	b.count = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.count:SetPoint("RIGHT", b.price, "LEFT", -6, 0)
	b.count:SetWidth(34)
	b.count:SetJustifyH("RIGHT")
	b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.name:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
	b.name:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
	b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
	b:SetScript("OnClick", function(s, button)
		local row = s.data
		if not row then return end
		if IsShiftKeyDown() and row.itemID then
			local link = select(2, C_Item.GetItemInfo(row.itemID))
			if link then
				if ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(link)
				elseif ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
			end
		else
			AH:Search(row)
		end
	end)
	b:SetScript("OnEnter", function(s)
		UI:RowTooltip(s)
		local unit = s.data and UnitPrice(s.data)
		if unit then
			GameTooltip:AddDoubleLine("Auction House price", ns.FormatMoney(unit) .. " each", 1, 0.82, 0, 1, 1, 1)
			GameTooltip:AddDoubleLine("For " .. s.data.missing, ns.FormatMoney(unit * s.data.missing), 1, 0.82, 0, 1, 1, 1)
		else
			GameTooltip:AddLine("No Auction House price seen yet.", 0.7, 0.7, 0.7)
		end
		GameTooltip:AddLine("Click: search the Auction House", 0, 1, 0)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

function AH:Create()
	if self.frame then return end
	local f = CreateFrame("Frame", "BlueprintShoppingListAuctionFrame", UIParent)
	self.frame = f
	f:SetSize(W, 200)
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:Hide()

	f.bg = f:CreateTexture(nil, "BACKGROUND", nil, 0)
	f.bg:SetAtlas("housing-basic-container")
	f.bg:SetPoint("TOPLEFT", -10, 10)
	f.bg:SetPoint("BOTTOMRIGHT", 10, -10)
	f.top = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	f.top:SetAtlas("housing-basic-container-woodheader")
	f.top:SetHeight(32)
	f.top:SetPoint("TOPLEFT", f.bg, "TOPLEFT", 5, -5)
	f.top:SetPoint("TOPRIGHT", f.bg, "TOPRIGHT", -5, -5)

	f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	f.close:SetPoint("TOPRIGHT", 12, 8)
	f.close:SetScript("OnClick", function() f:Hide() end)

	f.title = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	f.title:SetPoint("TOP", f.top, "TOP", 0, -9)
	f.title:SetText("Auction House list")
	f.info = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	f.info:SetPoint("TOPLEFT", 12, -36)
	f.info:SetPoint("RIGHT", -12, 0)
	f.info:SetJustifyH("LEFT")
	f.info:SetTextColor(0.85, 0.82, 0.75)

	local sf = CreateFrame("ScrollFrame", nil, f, "ScrollFrameTemplate")
	sf:SetPoint("TOPLEFT", 6, -54)
	sf:SetPoint("BOTTOMRIGHT", -26, 10)
	local content = CreateFrame("Frame", nil, sf)
	content:SetSize(W - 34, 10)
	sf:SetScrollChild(content)
	f.scroll, f.content = sf, content
	f.rows, f.texts = {}, {}
end

function AH:Place()
	local f = self.frame
	f:ClearAllPoints()
	if AuctionHouseFrame and AuctionHouseFrame:IsShown() then
		f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 14, -2)
	else
		f:SetPoint("CENTER")
	end
end

function AH:Refresh()
	local f = self.frame
	if not f or not f:IsShown() then return end
	for _, r in ipairs(f.rows) do r:Hide(); r.data = nil end
	for _, t in ipairs(f.texts) do t:Hide() end
	f.content:SetWidth(f.scroll:GetWidth())

	local rows = self:Rows()
	local y, total, priced, sectionDyes = 0, 0, 0, false
	local textIndex = 0
	local function Label(text)
		textIndex = textIndex + 1
		local fs = f.texts[textIndex]
		if not fs then
			fs = f.content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
			fs:SetJustifyH("LEFT")
			f.texts[textIndex] = fs
		end
		fs:ClearAllPoints()
		y = y - 6
		fs:SetPoint("TOPLEFT", f.content, "TOPLEFT", 4, y)
		fs:SetText(text)
		fs:Show()
		y = y - fs:GetStringHeight() - 4
	end

	if not BSL.list then
		Label(GREY .. "No blueprint loaded.|r")
	elseif #rows == 0 then
		Label(GREEN .. "Nothing to buy here.|r")
	end
	for i, row in ipairs(rows) do
		if ns.IsDye(row) and not sectionDyes then
			sectionDyes = true
			Label("Dyes")
		elseif i == 1 then
			Label("Decor")
		end
		local b = f.rows[i]
		if not b then b = NewRow(f.content); f.rows[i] = b end
		b.data = row
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f.content, "TOPLEFT", 0, y)
		b:SetPoint("RIGHT", f.content, "RIGHT", -2, 0)
		b:SetHeight(ROW_H)
		y = y - ROW_H - 3
		-- Decor's catalog picture is a cut-out thumbnail that doesn't fill a square frame.
		-- The item's own bag icon does (it's what dyes use), so prefer that.
		local itemIcon = row.itemID and C_Item.GetItemIconByID(row.itemID)
		if itemIcon then
			b.icon:SetTexture(itemIcon)
			-- Trim the built-in edge off regular icons (dyes); decor pictures have none to trim.
			if ns.IsDye(row) then b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) else b.icon:SetTexCoord(0, 1, 0, 1) end
		elseif row.iconAtlas then
			b.icon:SetAtlas(row.iconAtlas); b.icon:SetTexCoord(0, 1, 0, 1)
		else
			b.icon:SetTexture(row.iconTexture or 134400)
			b.icon:SetTexCoord(0, 1, 0, 1)
		end
		local q = row.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[row.quality]
		if q then b.border:SetVertexColor(q.r, q.g, q.b) else b.border:SetVertexColor(0.55, 0.45, 0.3) end
		b.name:SetText(row.name or "?")
		b.count:SetText(RED .. "x" .. row.missing .. "|r")
		local unit = UnitPrice(row)
		if unit then
			-- Whole gold keeps the column narrow; the tooltip has the exact price.
			b.price:SetText(ns.FormatGold(unit * row.missing))
			b.search:Hide()
			total = total + unit * row.missing
			priced = priced + 1
		else
			-- No price seen yet: a magnifier (click the row to search for it).
			b.price:SetText("")
			b.search:Show()
		end
		b:Show()
	end

	local count = 0
	for _, row in ipairs(rows) do count = count + row.missing end
	local info = ("%d item%s"):format(count, count == 1 and "" or "s")
	if total > 0 then
		info = info .. "  -  about " .. ns.FormatGold(total)
		if priced < #rows then info = info .. GREY .. " (" .. (#rows - priced) .. " unpriced)|r" end
	end
	f.info:SetText(info)

	local contentH = -y + 6
	f.content:SetHeight(contentH)
	f:SetHeight(math.max(110, math.min(MAX_H, 64 + contentH)))
end

function AH:Show()
	self:Create()
	self:Place()
	self.frame:Show()
	self:Refresh()
end

function AH:Toggle()
	self:Create()
	if self.frame:IsShown() then self.frame:Hide() else self:Show() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
ev:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
ev:SetScript("OnEvent", function(_, event)
	if not ns.db then return end
	if event == "AUCTION_HOUSE_SHOW" then
		if ns.db.settings.ahWindow ~= false and BSL.list then
			-- The Auction House UI loads on demand; place the list once it's laid out.
			C_Timer.After(0.1, function() AH:Show() end)
		end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		if AH.frame then AH.frame:Hide() end
	else
		RecordBrowseResults()
	end
end)
