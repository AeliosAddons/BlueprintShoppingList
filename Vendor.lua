-- Blueprint Shopping List: merchants
-- Every time you open a vendor, decor (and dyes on your list) it sells are recorded:
-- exact price, currencies/items it costs, and any requirement lines (red = not met yet).
-- With a list loaded, a button on the merchant window buys what you're missing from that vendor.

local ADDON, ns = ...
local BSL = ns.BSL

local merchantIndex = {}   -- [key] = merchant slot index, for the vendor that's open right now

local function IsRed(c)
	return c and c.r and c.r > 0.9 and c.g < 0.35 and c.b < 0.35
end

local function NpcInfo()
	local name = UnitName("npc") or UnitName("target") or "Unknown vendor"
	local guid = UnitGUID("npc")
	local npcID
	if guid then npcID = select(6, strsplit("-", guid)) end
	return name, npcID and tonumber(npcID)
end

local function PlayerLocation()
	local mapID = C_Map.GetBestMapForUnit("player")
	if not mapID then return nil end
	local pos = C_Map.GetPlayerMapPosition(mapID, "player")
	if not pos then return mapID end
	local x, y = pos:GetXY()
	return mapID, x, y
end

local function WantedItemKeys()
	local keys = {}
	if BSL.list then
		for _, row in ipairs(BSL.list.buyable) do
			if row.key and row.key:sub(1, 2) == "i:" then keys[row.key] = true end
		end
	end
	return keys
end

function ns.ScanMerchant()
	if InCombatLockdown() then return 0 end
	wipe(merchantIndex)
	local n = GetMerchantNumItems() or 0
	if n == 0 then return 0 end

	local vendor, npcID = NpcInfo()
	local zone = GetRealZoneText() or ""
	local subzone = GetSubZoneText() or ""
	local zoneText = (subzone ~= "" and subzone ~= zone) and (subzone .. ", " .. zone) or zone
	local mapID, x, y = PlayerLocation()
	-- Group under the top-level zone; remember the specific area (sanctum, city district) too.
	local _, mainZone = ns.TopZone(mapID)
	mainZone = mainZone or zone
	local mapInfo = mapID and C_Map.GetMapInfo(mapID)
	local areaName = (mapInfo and mapInfo.name ~= mainZone) and mapInfo.name
		or ((subzone ~= "" and subzone ~= mainZone) and subzone or nil)
	local vendorKey = npcID and ("npc:" .. npcID) or ("name:" .. vendor)
	if mapID and x and y then
		ns.db.locations = ns.db.locations or {}
		-- Keyed by vendor AND zone: the same NPC can stand in both neighborhoods.
		local _, savedZone = ns.TopZone(mapID)
		savedZone = savedZone or zone
		ns.db.locations[vendor .. "|" .. savedZone] = { map = mapID, x = x, y = y, source = "visit", zone = savedZone }
	end
	local wantedItems = WantedItemKeys()
	local found = 0
	local decorIDs = {}

	for i = 1, n do
		local itemID = GetMerchantItemID(i)
		if itemID then
			local key
			local ci = C_HousingCatalog.GetCatalogEntryInfoByItem(itemID)
			if ci and ci.entryType == Enum.HousingCatalogEntryType.Decor then
				key = "d:" .. ci.recordID
				table.insert(decorIDs, ci.recordID)
			elseif wantedItems["i:" .. itemID] then
				key = "i:" .. itemID
			end

			if key then
				local info = C_MerchantFrame.GetItemInfo(i)
				if info then
					local rec = {
						vendor = vendor, npcID = npcID, zone = zoneText,
						mainZone = mainZone, subZone = areaName,
						map = mapID, x = x, y = y,
						copper = info.price or 0,
						stack = (info.stackCount and info.stackCount > 0) and info.stackCount or 1,
						usable = info.isUsable,
						purchasable = info.isPurchasable,
						costs = {}, reqs = {},
						itemID = itemID, time = time(),
					}

					if info.hasExtendedCost then
						local numCosts = GetMerchantItemCostInfo(i) or 0
						for j = 1, numCosts do
							local _, value, link = GetMerchantItemCostItem(i, j)
							if value and value > 0 and link then
								local currencyID = C_CurrencyInfo.GetCurrencyIDFromLink(link)
								if currencyID and currencyID > 0 then
									table.insert(rec.costs, { kind = "currency", id = currencyID, amount = value })
								else
									local costItemID = C_Item.GetItemInfoInstant(link)
									if costItemID then
										table.insert(rec.costs, { kind = "item", id = costItemID, amount = value })
									end
								end
							end
						end
					end

					-- Requirement lines from the merchant tooltip. Red text = you don't meet it yet.
					local td = C_TooltipInfo and C_TooltipInfo.GetMerchantItem(i)
					if td and td.lines then
						for _, line in ipairs(td.lines) do
							local text = line.leftText
							if text and text ~= "" then
								local red = IsRed(line.leftColor)
								local isReq = text:find("^Requires") or text:find("^Required")
								if red or isReq then
									table.insert(rec.reqs, { text = ns.StripCodes(text), met = not red })
								end
							end
						end
					end
					if not info.isUsable and #rec.reqs == 0 then
						table.insert(rec.reqs, { text = "You can't buy this yet (" .. vendor .. ")", met = false })
					end

					ns.db.vendors[key] = ns.db.vendors[key] or {}
					ns.db.vendors[key][vendorKey] = rec
					merchantIndex[key] = i
					found = found + 1
				end
			end
		end
	end
	if ns.Avail then ns.Avail:OnMerchantScanned(vendor, decorIDs) end
	return found
end

---------------------------------------------------------------------------
-- What from the current list this vendor can sell you
---------------------------------------------------------------------------
-- The non-gold price of one purchase: { {kind="currency"|"item", id, amount}, ... }
local function MerchantCosts(index, info)
	local out = {}
	if not (info and info.hasExtendedCost) then return out end
	for j = 1, (GetMerchantItemCostInfo(index) or 0) do
		local _, value, link = GetMerchantItemCostItem(index, j)
		if value and value > 0 and link then
			local currencyID = C_CurrencyInfo.GetCurrencyIDFromLink(link)
			if currencyID and currencyID > 0 then
				table.insert(out, { kind = "currency", id = currencyID, amount = value })
			else
				local itemID = C_Item.GetItemInfoInstant(link)
				if itemID then table.insert(out, { kind = "item", id = itemID, amount = value }) end
			end
		end
	end
	return out
end

-- How much of a cost you have right now (gold in copper, currencies, items in your bags).
local function Have(kind, id)
	if kind == "gold" then return GetMoney() end
	if kind == "currency" then return ns.CurrencyQuantity(id) end
	return C_Item.GetItemCount(id, false, false, true) or 0
end

local function CostString(kind, id, amount)
	if kind == "gold" then return ns.FormatMoney(amount) end
	if kind == "currency" then return ns.CurrencyString(id, amount) end
	return ns.ItemCostString(id, amount)
end

-- One purchase's whole price as text: "450g + 200 Resonance Crystals".
local function PriceString(m, times)
	times = times or 1
	local parts = {}
	if m.price > 0 then table.insert(parts, CostString("gold", nil, m.price * times)) end
	for _, c in ipairs(m.costs) do table.insert(parts, CostString(c.kind, c.id, c.amount * times)) end
	return #parts > 0 and table.concat(parts, " + ") or "Free"
end

-- Returns the matches, their gold total, and every other cost added up:
-- totals = { {kind, id, amount}, ... } (gold first).
function ns.MerchantMatches()
	local out, copper, totals, byKey = {}, 0, {}, {}
	if not BSL.list then return out, copper, totals end
	for _, row in ipairs(BSL.list.buyable) do
		local idx = row.key and merchantIndex[row.key]
		if idx and row.missing > 0 and not row.invalid and not row.ignored then
			local info = C_MerchantFrame.GetItemInfo(idx)
			if info and info.isPurchasable ~= false then
				local stack = (info.stackCount and info.stackCount > 0) and info.stackCount or 1
				local buys = math.ceil(row.missing / stack)
				local m = { row = row, index = idx, buys = buys, usable = info.isUsable,
					price = info.price or 0, costs = MerchantCosts(idx, info) }
				table.insert(out, m)
				if m.usable then
					copper = copper + m.price * buys
					for _, c in ipairs(m.costs) do
						local k = c.kind .. ":" .. c.id
						local t = byKey[k]
						if not t then t = { kind = c.kind, id = c.id, amount = 0 }; byKey[k] = t; table.insert(totals, t) end
						t.amount = t.amount + c.amount * buys
					end
				end
			end
		end
	end
	if copper > 0 then table.insert(totals, 1, { kind = "gold", amount = copper }) end
	return out, copper, totals
end

---------------------------------------------------------------------------
-- Buy button on the merchant frame
---------------------------------------------------------------------------
local buyButton
local buyTicker

local function StopBuying()
	if buyTicker then buyTicker:Cancel(); buyTicker = nil end
end

local function DoBuy(matches)
	StopBuying()
	local queue = {}
	for _, m in ipairs(matches) do
		if m.usable then
			for _ = 1, m.buys do table.insert(queue, m) end
		end
	end
	if #queue == 0 then
		ns.Print("Nothing here you can buy yet.")
		return
	end
	-- What you can spend, counted down as we go (the game's numbers lag a little behind).
	local wallet = {}
	local function Left(kind, id)
		local k = kind .. ":" .. (id or "")
		if wallet[k] == nil then wallet[k] = Have(kind, id) end
		return wallet[k], k
	end
	local function CanAfford(m)
		if m.price > 0 and Left("gold") < m.price then return false, "gold" end
		for _, c in ipairs(m.costs) do
			if Left(c.kind, c.id) < c.amount then
				local name = c.kind == "currency" and (C_CurrencyInfo.GetCurrencyInfo(c.id) or {}).name
					or C_Item.GetItemNameByID(c.id)
				return false, name or "currency"
			end
		end
		return true
	end
	local function Spend(m)
		if m.price > 0 then local v, k = Left("gold"); wallet[k] = v - m.price end
		for _, c in ipairs(m.costs) do local v, k = Left(c.kind, c.id); wallet[k] = v - c.amount end
	end
	local bought, skipped, shortOf = 0, 0, {}
	buyTicker = C_Timer.NewTicker(0.35, function()
		local m = table.remove(queue, 1)
		-- Skip what you can't afford and carry on with the rest.
		while m do
			local ok, what = CanAfford(m)
			if ok then break end
			skipped = skipped + 1
			shortOf[what] = true
			m = table.remove(queue, 1)
		end
		if not m or not MerchantFrame:IsShown() then
			local finished = not m and MerchantFrame:IsShown()
			StopBuying()
			ns.Print(("Bought %d item(s)."):format(bought))
			if skipped > 0 then
				local names = {}
				for n in pairs(shortOf) do table.insert(names, n) end
				table.sort(names)
				ns.Print(("Skipped %d: not enough %s."):format(skipped, table.concat(names, ", ")))
			end
			C_Timer.After(1.5, function() BSL:Reload(true) end)
			if bought > 0 and ns.Learn then ns.Learn:AfterBuying() end
			-- Done: close the vendor (after a moment, so the last purchase goes through).
			if finished and bought > 0 and ns.db.settings.closeAfterBuying ~= false then
				C_Timer.After(0.6, function()
					if MerchantFrame:IsShown() and not buyTicker then CloseMerchant() end
				end)
			end
			return
		end
		Spend(m)
		BuyMerchantItem(m.index, 1)
		bought = bought + 1
	end)
end

StaticPopupDialogs["BLUEPRINTSHOPPINGLIST_BUY"] = {
	text = "%s",
	button1 = PURCHASE or "Purchase",
	button2 = CANCEL,
	OnAccept = function(self, data) DoBuy(data) end,
	timeout = 0, whileDead = false, hideOnEscape = true, preferredIndex = 3,
}

local function UpdateBuyButton()
	if not (MerchantFrame and MerchantFrame:IsShown()) then return end
	if not buyButton then return end
	local matches, copper, totals = ns.MerchantMatches()
	local count = 0
	for _, m in ipairs(matches) do count = count + m.row.missing end
	if count == 0 then buyButton:Hide(); return end
	buyButton:SetText(("Buy blueprint list (%d)"):format(count))
	buyButton:SetWidth(math.max(150, buyButton:GetFontString():GetStringWidth() + 32))
	buyButton.matches, buyButton.copper, buyButton.totals = matches, copper, totals
	buyButton:Show()
end

local function CreateBuyButton()
	if buyButton or not MerchantFrame then return end
	buyButton = CreateFrame("Button", "BlueprintShoppingListBuyButton", MerchantFrame, "UIPanelButtonTemplate")
	-- Sits in line with the Merchant / Buyback tabs under the window.
	buyButton:SetSize(170, 24)
	if MerchantFrameTab2 then
		buyButton:SetPoint("LEFT", MerchantFrameTab2, "RIGHT", 6, 0)
	else
		buyButton:SetPoint("TOPRIGHT", MerchantFrame, "BOTTOMRIGHT", 0, -4)
	end
	buyButton:SetScript("OnClick", function(self)
		local lines, locked = {}, 0
		for _, m in ipairs(self.matches or {}) do
			if m.usable then
				table.insert(lines, ("%dx %s"):format(m.row.missing, m.row.name))
			else
				locked = locked + 1
			end
		end
		if #lines == 0 then ns.Print("You don't meet the requirements for anything on your list here yet."); return end
		local text = "Buy these from this vendor?\n\n" .. table.concat(lines, "\n", 1, math.min(#lines, 12))
		if #lines > 12 then text = text .. ("\n...and %d more"):format(#lines - 12) end
		text = text .. "\n\nTotal:"
		for _, t in ipairs(self.totals or {}) do
			local have = Have(t.kind, t.id)
			local line = CostString(t.kind, t.id, t.amount)
			if have < t.amount then
				line = line .. "  |cffff5a5a(short " .. CostString(t.kind, t.id, t.amount - have) .. ")|r"
			end
			text = text .. "\n" .. line
		end
		if #(self.totals or {}) == 0 then text = text .. " free" end
		if locked > 0 then text = text .. ("\n\n%d item(s) skipped: requirements not met."):format(locked) end
		StaticPopup_Show("BLUEPRINTSHOPPINGLIST_BUY", text, nil, self.matches)
	end)
	buyButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Blueprint Shopping List")
		for _, m in ipairs(self.matches or {}) do
			local color = m.usable and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
			GameTooltip:AddDoubleLine(("%dx %s"):format(m.row.missing, m.row.name), PriceString(m, m.buys), color.r, color.g, color.b, 1, 1, 1)
		end
		if self.totals and #self.totals > 0 then
			GameTooltip:AddLine(" ")
			for _, t in ipairs(self.totals) do
				local have = Have(t.kind, t.id)
				local c = have >= t.amount and GREEN_FONT_COLOR or RED_FONT_COLOR
				GameTooltip:AddDoubleLine(t.kind == "gold" and "Total gold" or "Total", CostString(t.kind, t.id, t.amount), 1, 0.82, 0, c.r, c.g, c.b)
			end
		end
		GameTooltip:Show()
	end)
	buyButton:SetScript("OnLeave", GameTooltip_Hide)
	buyButton:Hide()
end

ns.UpdateBuyButton = UpdateBuyButton

local ev = CreateFrame("Frame")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_UPDATE")
ev:RegisterEvent("MERCHANT_CLOSED")
local scanPending = false
ev:SetScript("OnEvent", function(_, event)
	if event == "MERCHANT_CLOSED" then
		StopBuying()
		wipe(merchantIndex)
		if buyButton then buyButton:Hide() end
		return
	end
	CreateBuyButton()
	if scanPending then return end
	scanPending = true
	C_Timer.After(0.3, function()
		scanPending = false
		if not MerchantFrame:IsShown() then return end
		local found = ns.ScanMerchant()
		if found > 0 and BSL.list then
			BSL:Recompute()
			UpdateBuyButton()
		end
	end)
end)
