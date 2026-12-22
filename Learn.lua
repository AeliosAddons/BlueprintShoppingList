-- Learn.lua — "Learn decor" button: uses housing decor sitting in your bags,
-- one item per click, so it goes into your house chest.
--
-- Blizzard only allows using a bag item from a real click or key press, one item
-- each time, so this can't run on its own. It also stays hidden while a vendor
-- is open, because "using" a bag item at a vendor SELLS it.
local ADDON, ns = ...
local BSL = ns.BSL

local Learn = {}
ns.Learn = Learn

local NUM_BAGS = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
local button, pending

-- Decor in your bags to learn: { {bag, slot, itemID, count}, ... }
-- Any housing decor by default; with "learnAllDecor" off, only pieces on the current list.
function Learn:Find()
	local found, total = {}, 0
	if not ns.DecorIDForItem then return found, 0 end
	local anyDecor = ns.db.settings.learnAllDecor ~= false
	local list = BSL.list
	if not anyDecor and not list then return found, 0 end
	local wanted = {}
	for _, row in ipairs(list and list.buyable or {}) do
		if row.key and row.key:sub(1, 2) == "d:" then wanted[row.id] = true end
	end
	for bag = 0, NUM_BAGS do
		for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local decorID = info and info.itemID and ns.DecorIDForItem(info.itemID)
			if decorID and (anyDecor or wanted[decorID]) then
				local n = info.stackCount or 1
				table.insert(found, { bag = bag, slot = slot, itemID = info.itemID, count = n, icon = info.iconFileID })
				total = total + n
			end
		end
	end
	return found, total
end

local function Create()
	if button then return end
	button = CreateFrame("Button", "BlueprintShoppingListLearnButton", UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
	button:SetSize(210, 34)
	button:SetFrameStrata("HIGH")
	button:SetMovable(true)
	button:SetClampedToScreen(true)
	button:RegisterForDrag("LeftButton")
	button:RegisterForClicks("AnyUp", "AnyDown")
	button:SetAttribute("type1", "macro")
	button:SetScript("OnDragStart", function(self) if IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end end)
	button:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		ns.db.learnPos = { p, rp, x, y }
	end)
	local pos = ns.db.learnPos
	if pos then button:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else button:SetPoint("CENTER", UIParent, "CENTER", 0, -200) end

	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetSize(24, 24)
	button.icon:SetPoint("LEFT", 6, 0)
	button:GetFontString():ClearAllPoints()
	button:GetFontString():SetPoint("LEFT", button.icon, "RIGHT", 6, 0)
	button:GetFontString():SetPoint("RIGHT", -24, 0)

	local close = CreateFrame("Button", nil, button, "UIPanelCloseButtonNoScripts")
	close:SetSize(20, 20)
	close:SetPoint("RIGHT", -2, 0)
	close:SetScript("OnClick", function() Learn:Hide() end)

	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Learn decor")
		GameTooltip:AddLine(ns.db.settings.learnAllDecor ~= false
			and "Each click uses the next housing decor in your bags, adding it to your house chest."
			or "Each click uses the next decor from your blueprint in your bags, adding it to your house chest.", 1, 1, 1, true)
		local k = ns.db.settings.learnKey
		if k == nil then k = "F" end
		if k ~= "" then GameTooltip:AddLine(("Or press %s while this button is showing."):format(GetBindingText and GetBindingText(k) or k), 0.4, 1, 0.4, true) end
		GameTooltip:AddLine("Shift-drag to move.", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("PostClick", function() C_Timer.After(0.4, function() Learn:Update() end) end)
	button:HookScript("OnShow", function() Learn:ApplyKey() end)
	button:HookScript("OnHide", function() Learn:ApplyKey() end)
	-- The key, big and gold over the icon's corner so it reads at a glance.
	button.keyText = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	button.keyText:SetFont(button.keyText:GetFont(), 14, "OUTLINE")
	button.keyText:SetTextColor(1, 0.82, 0)
	button.keyText:SetPoint("TOPLEFT", button.icon, "TOPLEFT", -3, 3)
	button.UpdateKeyText = function(self)
		local k = ns.db.settings.learnKey
		if k == nil then k = "F" end
		self.keyText:SetText(k ~= "" and (GetBindingText and GetBindingText(k, true) or k) or "")
	end
	button:Hide()
end

-- The Learn key (default F) only belongs to the button while it's on screen, so it doesn't
-- take over your key the rest of the time. Bindings can't change in combat.
local keyOwner = CreateFrame("Frame")
local keyBound
function Learn:ApplyKey()
	if InCombatLockdown() then pending = true return end
	local key = ns.db.settings.learnKey
	if key == nil then key = "F" end
	local want = (button and button:IsShown() and key ~= "") and key or nil
	if want == keyBound then return end
	ClearOverrideBindings(keyOwner)
	keyBound = nil
	if want then
		SetOverrideBindingClick(keyOwner, true, want, "BlueprintShoppingListLearnButton", "LeftButton")
		keyBound = want
	end
	if button and button.UpdateKeyText then button:UpdateKeyText() end
end

-- Points the button at the next item. Secure attributes can't change in combat,
-- so in combat this waits until it ends.
function Learn:Update()
	if not button or not button.wanted then return end
	if InCombatLockdown() then pending = true return end
	if MerchantFrame and MerchantFrame:IsShown() then button:Hide() return end
	local found, total = self:Find()
	if total == 0 then
		if button:IsShown() then ns.Print("All the decor in your bags has been learned.") end
		self:Hide()
		return
	end
	local nextItem = found[1]
	button:SetAttribute("macrotext1", ("/use %d %d"):format(nextItem.bag, nextItem.slot))
	button.icon:SetTexture(nextItem.icon or C_Item.GetItemIconByID(nextItem.itemID))
	button:SetText(("Learn decor (%d)"):format(total))
	button:Show()
end

-- Shows the button if there's anything to learn (wanted stays on until closed).
function Learn:Show(quiet)
	if InCombatLockdown() then ns.Print("Can't show the Learn decor button in combat.") return end
	Create()
	local _, total = self:Find()
	if total == 0 then
		if not quiet then ns.Print("No decor in your bags to learn.") end
		return
	end
	button.wanted = true
	self:Update()
end

function Learn:Hide()
	if not button then return end
	button.wanted = nil
	if InCombatLockdown() then pending = true return end
	button:Hide()
end

-- Called by the vendor's buy run once it's done.
function Learn:AfterBuying()
	if ns.db.settings.learnAfterBuying == false then return end
	self.afterMerchant = true
	if not (MerchantFrame and MerchantFrame:IsShown()) then
		self.afterMerchant = nil
		C_Timer.After(0.5, function() Learn:Show(true) end)
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("MERCHANT_CLOSED")
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
	if event == "MERCHANT_SHOW" then
		if button and button:IsShown() and not InCombatLockdown() then button:Hide() end
	elseif event == "MERCHANT_CLOSED" then
		if Learn.afterMerchant then
			Learn.afterMerchant = nil
			C_Timer.After(0.5, function() Learn:Show(true) end)
		elseif ns.db.settings.learnAfterBuying ~= false and not (button and button.wanted) then
			-- Bought decor from any vendor? Offer to learn it once the vendor closes.
			C_Timer.After(0.5, function() Learn:Show(true) end)
		elseif button and button.wanted then
			C_Timer.After(0.3, function() Learn:Update() end)
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if pending then
			pending = nil
			if button and not button.wanted then button:Hide() else Learn:Update() end
			Learn:ApplyKey()
		end
	elseif button and button.wanted then
		Learn:Update()
	end
end)
