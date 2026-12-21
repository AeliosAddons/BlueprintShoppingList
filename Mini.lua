-- Blueprint Shopping List: minimized tracker
-- A small window showing only what you can buy in the zone you're standing in.
-- Expand brings the full window back where it was.

local ADDON, ns = ...
local BSL = ns.BSL
local UI = ns.UI

local MINI_W = 320
local MAX_H = 460
local GREEN, GREY, GOLD, WHITE, RED = "|cff5ce65c", "|cff8f8f8f", "|cffffd100", "|cffffffff", "|cffff5a5a"

---------------------------------------------------------------------------
-- Window positions (shared helpers, also used by the main window)
---------------------------------------------------------------------------
function ns.SavePosition(frame, key)
	local point, _, relPoint, x, y = frame:GetPoint(1)
	if point then ns.db.settings[key] = { point, relPoint, x, y } end
end

function ns.RestorePosition(frame, key, default)
	local p = ns.db.settings[key]
	frame:ClearAllPoints()
	if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else default(frame) end
end

---------------------------------------------------------------------------
-- Frame
---------------------------------------------------------------------------
local function Fill(tex, r, g, b, a) tex:SetColorTexture(r, g, b, a) end

function UI:CreateMini()
	if self.mini then return end
	local m = CreateFrame("Frame", "BlueprintShoppingListMini", UIParent)
	self.mini = m
	m:SetSize(MINI_W, 140)
	m:SetFrameStrata("MEDIUM")
	m:SetClampedToScreen(true)
	m:SetMovable(true)
	m:EnableMouse(true)
	m:RegisterForDrag("LeftButton")
	m:SetScript("OnDragStart", function(s) if not InCombatLockdown() then s:StartMoving() end end)
	m:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); ns.SavePosition(s, "miniPos") end)
	m:Hide()

	-- Same housing container art as the main window and Blizzard's blueprint windows.
	m.bg = m:CreateTexture(nil, "BACKGROUND", nil, 0)
	m.bg:SetAtlas("housing-basic-container")
	m.bg:SetPoint("TOPLEFT", -10, 10)
	m.bg:SetPoint("BOTTOMRIGHT", 10, -10)
	m.top = m:CreateTexture(nil, "BACKGROUND", nil, 1)
	m.top:SetAtlas("housing-basic-container-woodheader")
	m.top:SetHeight(32)
	m.top:SetPoint("TOPLEFT", m.bg, "TOPLEFT", 5, -5)
	m.top:SetPoint("TOPRIGHT", m.bg, "TOPRIGHT", -5, -5)

	m.close = CreateFrame("Button", nil, m, "UIPanelCloseButton")
	m.close:SetPoint("TOPRIGHT", 12, 8)
	m.close:SetScript("OnClick", function() m:Hide() end)

	-- Blizzard's minimize/maximize button, showing "maximize" here.
	local maxMin = CreateFrame("Frame", nil, m, "MaximizeMinimizeButtonFrameTemplate")
	maxMin:SetPoint("RIGHT", m.close, "LEFT", 2, 0)
	maxMin:SetFrameLevel(m.close:GetFrameLevel() + 1)
	maxMin:SetOnMaximizedCallback(function() UI:Maximize() end)
	m:HookScript("OnShow", function() maxMin:SetMaximizedLook() end)
	maxMin:SetMaximizedLook()
	m.expand = maxMin.MaximizeButton
	m.maxMin = maxMin
	m.expand:SetScript("OnEnter", function(s)
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		GameTooltip:SetText("Maximize")
		GameTooltip:AddLine("Back to the full shopping list.", 1, 1, 1)
		GameTooltip:Show()
	end)
	m.expand:SetScript("OnLeave", GameTooltip_Hide)

	m.title = m:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	m.title:SetPoint("TOP", m.top, "TOP", 0, -9)
	m.title:SetWidth(MINI_W - 90)
	m.title:SetJustifyH("LEFT")
	m.title:SetWordWrap(false)
	m.info = m:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	m.info:SetPoint("TOPLEFT", 12, -36)
	m.info:SetPoint("RIGHT", -12, 0)
	m.info:SetJustifyH("LEFT")
	m.info:SetTextColor(0.85, 0.82, 0.75)
	m.info:SetWordWrap(false)

	local sf = CreateFrame("ScrollFrame", nil, m, "ScrollFrameTemplate")
	sf:SetPoint("TOPLEFT", 6, -54)
	sf:SetPoint("BOTTOMRIGHT", -26, 36)
	local content = CreateFrame("Frame", nil, sf)
	content:SetSize(MINI_W - 34, 10)
	sf:SetScrollChild(content)
	m.scroll, m.content = sf, content
	m.pools = {}

	ns.RestorePosition(m, "miniPos", function(frame)
		-- First time: put it where the main window's top-right corner is.
		if UI.frame and UI.frame:GetRight() then
			frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", UI.frame:GetRight(), UI.frame:GetTop())
		else
			frame:SetPoint("RIGHT", UIParent, "RIGHT", -60, 60)
		end
	end)

	if ns.Nav then ns.Nav:HookHost(m) end
end

---------------------------------------------------------------------------
-- Pooled lines
---------------------------------------------------------------------------
local function Acquire(m, kind, factory)
	local pool = m.pools[kind]
	if not pool then pool = { used = 0 }; m.pools[kind] = pool end
	pool.used = pool.used + 1
	local obj = pool[pool.used]
	if not obj then obj = factory(m.content); pool[pool.used] = obj end
	obj:Show()
	return obj
end

local function NewVendorLine(parent)
	local b = CreateFrame("Button", nil, parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.L = b:CreateTexture(nil, "BACKGROUND"); b.L:SetAtlas("Options_ListExpand_Left", true); b.L:SetPoint("TOPLEFT"); b.L:SetHeight(22)
	b.R = b:CreateTexture(nil, "BACKGROUND"); b.R:SetAtlas("Options_ListExpand_Right", true); b.R:SetPoint("TOPRIGHT"); b.R:SetHeight(22)
	b.M = b:CreateTexture(nil, "BACKGROUND"); b.M:SetAtlas("_Options_ListExpand_Middle")
	b.M:SetPoint("TOPLEFT", b.L, "TOPRIGHT"); b.M:SetPoint("BOTTOMRIGHT", b.R, "BOTTOMLEFT")
	b.sel = b:CreateTexture(nil, "BORDER")
	b.sel:SetPoint("TOPLEFT"); b.sel:SetPoint("BOTTOMLEFT"); b.sel:SetWidth(3)
	Fill(b.sel, 0.36, 0.9, 0.36, 1)
	b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints()
	Fill(b.hl, 1, 0.82, 0, 0.10)
	b.pin = ns.CreateVendorMapButton(b, 15, -2)
	b.total = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.total:SetPoint("RIGHT", b.pin, "LEFT", -4, 0)
	b.name = b:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	b.name:SetPoint("LEFT", 8, 0)
	b.name:SetPoint("RIGHT", b.total, "LEFT", -6, 0)
	b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
	b:SetScript("OnClick", function(s, button)
		if not s.group then return end
		if button == "RightButton" then ns.Nav:PinGroup(s.group)
		else ns.Nav:Select(s.group); if ns.db.settings.pinOnClick ~= false then ns.Nav:PinGroup(s.group) end end
	end)
	b.ShowTooltip = function(s, owner)
		if not s.group then return end
		GameTooltip:SetOwner(owner or s, "ANCHOR_LEFT")
		GameTooltip:SetText(s.group.title)
		if s.group.sub then GameTooltip:AddLine(s.group.sub, 0.8, 0.8, 0.8) end
		if InCombatLockdown() then
			GameTooltip:AddLine("Click: map pin (targeting is off during combat)", 0, 1, 0, true)
		else
			GameTooltip:AddLine("Click: target, mark, ping and map pin", 0, 1, 0, true)
		end
		GameTooltip:AddLine("Right-click: map pin only", 0, 1, 0, true)
		GameTooltip:Show()
	end
	b:SetScript("OnEnter", function(s)
		if not (ns.Nav and ns.Nav:AttachOverlay(s, s.group)) then s:ShowTooltip() end
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

local function NewItemLine(parent)
	local b = CreateFrame("Button", nil, parent)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
	b.bg:SetAtlas("house-chest-list-item-default")
	b.hl = b:CreateTexture(nil, "HIGHLIGHT"); b.hl:SetAllPoints()
	b.hl:SetAtlas("house-chest-list-item-default"); b.hl:SetBlendMode("ADD"); b.hl:SetAlpha(0.5)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(20, 20); b.icon:SetPoint("LEFT", 10, 0)
	b.count = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.count:SetPoint("RIGHT", -4, 0)
	b.name = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.name:SetPoint("RIGHT", b.count, "LEFT", -6, 0)
	b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
	b:SetScript("OnEnter", function(s) UI:RowTooltip(s) end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:SetScript("OnClick", function(s, button) UI:RowClick(s, button) end)
	return b
end

local function NewText(parent)
	local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT"); fs:SetWordWrap(true)
	return fs
end

---------------------------------------------------------------------------
-- Render
---------------------------------------------------------------------------
function UI:RefreshMini()
	local m = self.mini
	if not m or not m:IsShown() then return end
	if ns.Nav then ns.Nav:DetachOverlay() end
	for _, pool in pairs(m.pools) do
		for i = 1, #pool do pool[i]:Hide(); pool[i].data = nil; pool[i].group = nil end
		pool.used = 0
	end
	m.content:SetWidth(m.scroll:GetWidth())
	local y = 0
	local function Place(obj, h, indent, gap)
		y = y - (gap or 0)
		obj:ClearAllPoints()
		obj:SetPoint("TOPLEFT", m.content, "TOPLEFT", indent or 0, y)
		obj:SetPoint("RIGHT", m.content, "RIGHT", 0, 0)
		obj:SetHeight(h)
		y = y - h
	end
	local function Text(s)
		local fs = Acquire(m, "text", NewText)
		fs:ClearAllPoints()
		y = y - 4
		fs:SetPoint("TOPLEFT", m.content, "TOPLEFT", 4, y)
		fs:SetWidth(m.content:GetWidth() - 8)
		fs:SetText(s)
		y = y - fs:GetStringHeight()
	end

	local here = ns.CurrentZone() or "?"
	m.title:SetText(WHITE .. here .. "|r")

	if not BSL.list then
		m.info:SetText("No blueprint loaded")
		Text(GREY .. "Maximize to paste a blueprint code.|r")
	else
		-- Match on expansion as well as name: Shadowmoon Valley exists in Outland and Draenor.
		local expansions, _, _, hereExp = BSL:GroupedByExpansion()
		-- Every zone with your zone's name; the expansion only breaks a tie.
		local matches = {}
		for _, e in ipairs(expansions) do
			for _, z in ipairs(e.zones) do
				if z.name == here then table.insert(matches, { z = z, exp = e.name }) end
			end
		end
		local zone
		if #matches == 1 then zone = matches[1].z
		else
			for _, mt in ipairs(matches) do if mt.exp == hereExp then zone = mt.z end end
		end
		local elsewhere, elsewhereZones = 0, 0
		for _, e in ipairs(expansions) do
			for _, z in ipairs(e.zones) do
				if z ~= zone then
					elsewhere = elsewhere + z.pieces
					elsewhereZones = elsewhereZones + 1
				end
			end
		end
		if zone then
			local info = ("%d piece%s here"):format(zone.pieces, zone.pieces == 1 and "" or "s")
			if zone.copper > 0 then info = info .. "  -  " .. ns.FormatMoney(zone.copper) end
			m.info:SetText(info)
			for gi, g in ipairs(zone.groups) do
				local v = Acquire(m, "vendor", NewVendorLine)
				v.group = g
				Place(v, 22, 0, gi == 1 and 0 or 6)
				local selected = ns.Nav and ns.Nav:IsSelected(g)
				v.sel:SetShown(selected and true or false)
				v.name:SetText(g.title .. (g.sub and (GREY .. "  " .. g.sub .. "|r") or ""))
				v.total:SetText(g.copper > 0 and ns.FormatMoney(g.copper) or "")
				if ns.Nav then ns.Nav:ReattachIfHovered(v, g) end
				for _, row in ipairs(g.rows) do
					local b = Acquire(m, "item", NewItemLine)
					b.data = row
					Place(b, 24, 0, 1)
					if row.iconAtlas then b.icon:SetAtlas(row.iconAtlas)
					else b.icon:SetTexture(row.iconTexture or (row.itemID and C_Item.GetItemIconByID(row.itemID)) or 134400) end
					b.name:SetText(row.name or "?")
					local locked = row.lockedReq or (row.source and row.source.usable == false)
					b.count:SetText((locked and (RED .. "locked|r  ") or "") .. ns.CountText(row))
				end
			end
		else
			m.info:SetText(GREEN .. "Nothing to buy in this zone|r")
			Text(GREY .. "Nothing from your blueprint is sold here.|r")
		end
		if elsewhere > 0 then
			Text(GREY .. ("%d more piece%s in %d other zone%s"):format(elsewhere, elsewhere == 1 and "" or "s", elsewhereZones, elsewhereZones == 1 and "" or "s") .. "|r")
		end
	end

	local contentH = -y + 6
	m.content:SetHeight(contentH)
	local footer = 10
	m.scroll:SetPoint("BOTTOMRIGHT", -26, footer)
	m:SetHeight(math.max(110, math.min(MAX_H, 56 + contentH + footer)))
end

---------------------------------------------------------------------------
-- Minimize / maximize
---------------------------------------------------------------------------
function UI:ShowMini()
	self:Create()       -- the main window must exist (the target button lives with it)
	self:CreateMini()
	self.frame:Hide()
	self.mini:Show()
	if ns.Nav then
		ns.Nav:CreateTargetButton()
		ns.Nav:AutoSelect()
		ns.Nav:ApplyTarget()
	end
	self:RefreshMini()
end

function UI:Minimize()
	ns.db.settings.minimized = true
	self:ShowMini()
end

function UI:Maximize()
	ns.db.settings.minimized = false
	if self.mini then self.mini:Hide() end
	self:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("ZONE_CHANGED")
ev:SetScript("OnEvent", function()
	if UI.mini and UI.mini:IsShown() then
		C_Timer.After(0.2, function() UI:RefreshMini() end)
	end
end)
