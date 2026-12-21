-- Blueprint Shopping List: minimap button (and the addon compartment entry)
-- Icon: the Icy Cabin Burrow item (289445). Drag the button around the minimap edge;
-- the position is saved. /bsl minimap hides or shows it.

local ADDON, ns = ...
local BSL = ns.BSL
local UI = ns.UI

local ICON_ITEM = 289445
local ICON_FALLBACK = 8262637   -- the item's icon file, in case the item isn't cached yet

local function Icon()
	return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(ICON_ITEM)) or ICON_FALLBACK
end

local button

local function UpdatePosition()
	if not button then return end
	local angle = math.rad(ns.db.settings.minimapAngle or 215)
	local radius = (Minimap:GetWidth() / 2) + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function OnDragUpdate()
	local mx, my = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	cx, cy = cx / scale, cy / scale
	ns.db.settings.minimapAngle = math.deg(math.atan2(cy - my, cx - mx)) % 360
	UpdatePosition()
end

local function Tooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText("Blueprint Shopping List")
	local list = BSL.list
	if list and list.totals then
		local t = list.totals
		if t.missingCount == 0 then
			GameTooltip:AddLine("You have everything for this blueprint.", 0.36, 0.9, 0.36)
		else
			GameTooltip:AddLine(("%d piece%s to go"):format(t.missingCount, t.missingCount == 1 and "" or "s"), 1, 1, 1)
			if t.copper > 0 then GameTooltip:AddLine(ns.FormatMoney(t.copper), 1, 1, 1) end
		end
	else
		GameTooltip:AddLine("No blueprint loaded", 0.7, 0.7, 0.7)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Click: open or close", 0, 1, 0)
	GameTooltip:AddLine("Right-click: switch full / mini", 0, 1, 0)
	GameTooltip:AddLine("Shift-click: options", 0, 1, 0)
	GameTooltip:AddLine("Drag: move this button", 0, 1, 0)
	GameTooltip:Show()
end

local function OnClick(_, mouse)
	if IsShiftKeyDown() and ns.OpenSettings then ns.OpenSettings(); return end
	if mouse == "RightButton" then
		if ns.db.settings.minimized then UI:Maximize() else UI:Minimize() end
		return
	end
	UI:Toggle()
	local open = (UI.frame and UI.frame:IsShown()) or (UI.mini and UI.mini:IsShown())
	if open and not BSL.list and ns.db.recent[1] then BSL:Load(ns.db.recent[1]) end
end

local function Create()
	if button then return end
	button = CreateFrame("Button", "BlueprintShoppingListMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	-- Standard round minimap-button look
	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(24, 24)
	bg:SetPoint("TOPLEFT", 7, -5)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", 7, -6)
	icon:SetTexture(Icon())
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	button.icon = icon
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	button:SetScript("OnClick", OnClick)
	button:SetScript("OnEnter", Tooltip)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("OnDragStart", function(self)
		self:LockHighlight()
		self:SetScript("OnUpdate", OnDragUpdate)
		GameTooltip:Hide()
	end)
	button:SetScript("OnDragStop", function(self)
		self:UnlockHighlight()
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 8, -7) end)
	button:SetScript("OnMouseUp", function() icon:SetPoint("TOPLEFT", 7, -6) end)

	UpdatePosition()
	button:SetShown(ns.db.settings.showMinimap ~= false)
end

function ns.SetMinimapShown(shown)
	ns.db.settings.showMinimap = shown and true or false
	if button then button:SetShown(ns.db.settings.showMinimap) end
end

function ns.ToggleMinimapButton()
	ns.SetMinimapShown(ns.db.settings.showMinimap == false)
	ns.Print(ns.db.settings.showMinimap and "Minimap button shown." or "Minimap button hidden (/bsl minimap or the options panel to show it again).")
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
f:SetScript("OnEvent", function(_, event, itemID)
	if event == "PLAYER_LOGIN" then
		Create()
		-- Also list the addon in the game's addon compartment (the menu by the minimap).
		if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
			pcall(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
				text = "Blueprint Shopping List",
				icon = Icon(),
				notCheckable = true,
				func = function(_, _, _, _, mouse) OnClick(nil, mouse) end,
				funcOnEnter = function(menuButton) Tooltip(menuButton) end,
				funcOnLeave = function() GameTooltip:Hide() end,
			})
		end
	elseif itemID == ICON_ITEM and button then
		button.icon:SetTexture(Icon())
	end
end)
