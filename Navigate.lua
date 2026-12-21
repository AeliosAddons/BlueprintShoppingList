-- Blueprint Shopping List: map pins and vendor targeting
--
-- Map pins: puts Blizzard's own map pin (the user waypoint) on a vendor and turns on
-- its navigation arrow. The location comes from, in order:
--   1. where you stood when you last opened that vendor (exact)
--   2. the game's content tracking for a decor piece that vendor sells
--      (works without ever visiting the vendor)
--
-- Targeting: addons can't target from code, so this is a secure button running
-- /targetexact <vendor>. Pick a vendor by clicking its heading in the list, then click
-- the Target button or press its keybind (Key Bindings > AddOns).

local ADDON, ns = ...
local BSL = ns.BSL
local UI = ns.UI

local Nav = {}
ns.Nav = Nav
Nav.selected = nil   -- { name = vendor name, zone = ..., group = group }

local CTT = Enum.ContentTrackingType.Decor
local CT = Enum.HousingBlueprintContentType

BINDING_HEADER_BLUEPRINTSHOPPINGLIST = "Blueprint Shopping List"
_G["BINDING_NAME_CLICK BlueprintShoppingListTargetButton:LeftButton"] = "Target, mark and ping the chosen vendor"
_G["BINDING_NAME_CLICK BlueprintShoppingListLearnButton:LeftButton"] = "Learn the next blueprint decor in your bags"

---------------------------------------------------------------------------
-- Finding a vendor's location
---------------------------------------------------------------------------
local function Loose(s)
	return (tostring(s or ""):lower():gsub("[%s%p]", ""))
end

local function SameName(a, b)
	local la, lb = Loose(a), Loose(b)
	if la == "" or lb == "" then return false end
	return la == lb or la:find(lb, 1, true) ~= nil or lb:find(la, 1, true) ~= nil
end

-- Pins on small maps (a building, a cave, a city floor) often don't show on the zone map.
-- Convert such points to the zone they're in.
local UMT = Enum.UIMapType or {}
local SMALL_MAP = { [UMT.Dungeon or 4] = true, [UMT.Micro or 5] = true, [UMT.Orphan or 6] = true }
local function ToZoneMap(mapID, x, y)
	local info = C_Map.GetMapInfo(mapID)
	local guard = 0
	while info and SMALL_MAP[info.mapType] and info.parentMapID and info.parentMapID > 0 and guard < 5 do
		guard = guard + 1
		local ok, continentID, worldPos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
		if not (ok and continentID and worldPos) then break end
		local ok2, _, parentPos = pcall(C_Map.GetMapPosFromWorldPos, continentID, worldPos, info.parentMapID)
		if not (ok2 and parentPos) then break end
		mapID = info.parentMapID
		x, y = parentPos:GetXY()
		info = C_Map.GetMapInfo(mapID)
	end
	return mapID, x, y
end

-- Asks Blizzard's decor tracking where a piece is sold. callback(mapID, x, y, vendorName).
-- Tracking picks one seller (often the nearest), which isn't always the vendor we want,
-- so the vendor's name is passed back for checking.
local function LocationFromTracking(decorID, callback)
	if not (C_ContentTracking and C_ContentTracking.IsTrackable(CTT, decorID)) then
		callback(nil)
		return
	end
	local startedTracking = false
	if not C_ContentTracking.IsTracking(CTT, decorID) then
		if C_ContentTracking.StartTracking(CTT, decorID) then
			callback(nil) -- error, usually the 15 tracked limit
			return
		end
		startedTracking = true
	end

	local tries = 0
	local function Finish(mapID, x, y, vendorName)
		if startedTracking then
			C_ContentTracking.StopTracking(CTT, decorID, Enum.ContentTrackingStopType.Manual)
		end
		callback(mapID, x, y, vendorName)
	end
	local function Try()
		tries = tries + 1
		local result, mapID = C_ContentTracking.GetBestMapForTrackable(CTT, decorID, true)
		if result == Enum.ContentTrackingResult.Success and mapID then
			local _, infos = C_ContentTracking.GetTrackablesOnMap(CTT, mapID)
			for _, info in ipairs(infos or {}) do
				if info.trackableID == decorID and info.targetType == Enum.ContentTrackingTargetType.Vendor then
					local vendorName
					local ok, vi = pcall(C_ContentTracking.GetVendorTrackingInfo, info.targetID)
					if ok and vi then vendorName = vi.creatureName end
					Finish(mapID, info.x, info.y, vendorName)
					return
				end
			end
		elseif result == Enum.ContentTrackingResult.Failure then
			Finish(nil)
			return
		end
		-- Data still loading from the server: try again shortly.
		if tries < 12 then C_Timer.After(0.25, Try) else Finish(nil) end
	end
	Try()
end

-- Finds where a vendor is. callback(mapID, x, y, how) where how is:
--   "visit"    - where you stood when you last opened this vendor (exact)
--   "tracking" - Blizzard's tracking, checked to be this vendor
--   "nearest"  - Blizzard's tracking, but it pointed at a different seller of the same piece
function Nav:FindLocation(group, callback)
	if group.map and group.x and group.y then
		callback(group.map, group.x, group.y, "visit")
		return
	end
	ns.db.locations = ns.db.locations or {}
	-- Saved spots are per vendor and zone (the same NPC can be in both neighborhoods).
	local saved = group.title and ns.db.locations[group.title .. "|" .. (group.zone or "")]
	if saved and saved.source == "visit" then
		callback(saved.map, saved.x, saved.y, "visit")
		return
	end

	-- Does a map belong to this vendor's zone? (Unknown zone: accept anything.)
	local function InGroupZone(mapID)
		if not group.zone or group.zone == "Unknown zone" then return true end
		local _, top = ns.TopZone(mapID)
		local info = C_Map.GetMapInfo(mapID)
		for _, n in ipairs({ top, info and info.name }) do
			if n and (SameName(n, group.zone) or (group.sub and SameName(n, group.sub))) then return true end
		end
		return false
	end
	local candidates = {}
	for _, row in ipairs(group.rows or {}) do
		if row.type == CT.Decor then table.insert(candidates, row.id) end
	end
	local i, fallback, elsewhere = 0, nil, nil
	local function Next()
		i = i + 1
		local decorID = candidates[i]
		if not decorID or i > 6 then
			if fallback then callback(fallback[1], fallback[2], fallback[3], "nearest", fallback[4])
			elseif elsewhere then callback(nil, nil, nil, "elsewhere", elsewhere)
			else callback(nil) end
			return
		end
		LocationFromTracking(decorID, function(mapID, x, y, vendorName)
			local nameOK = mapID and (not vendorName or SameName(vendorName, group.title))
			if nameOK and InGroupZone(mapID) then
				callback(mapID, x, y, "tracking")
			elseif nameOK then
				-- Right vendor, wrong place (e.g. their twin in the other neighborhood).
				local _, top = ns.TopZone(mapID)
				elsewhere = elsewhere or top
				Next()
			else
				if mapID and InGroupZone(mapID) and not fallback then fallback = { mapID, x, y, vendorName } end
				Next()
			end
		end)
	end
	Next()
end

local function PlacePin(mapID, x, y, label, how, otherVendor)
	mapID, x, y = ToZoneMap(mapID, x, y)
	if not C_Map.CanSetUserWaypointOnMap(mapID) then
		ns.Print("The game won't allow a map pin on that map.")
		return false
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
	C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	local mapInfo = C_Map.GetMapInfo(mapID)
	local where = ("%s (%.1f, %.1f)"):format(mapInfo and mapInfo.name or "?", x * 100, y * 100)
	local placedMap = mapID
	if how == "nearest" then
		ns.Print(("Couldn't find %s yet, so the pin is on %s, who also sells it: %s. Open %s once and the pin will be exact."):format(label or "that vendor", otherVendor or "another vendor", where, label or "the vendor"))
	else
		ns.Print(("Map pin set on %s: %s"):format(label or "vendor", where))
	end
	return placedMap
end

local function ElsewhereMessage(group, where)
	ns.Print(("Blizzard only knows where %s is in %s, not in %s. Open them once in %s and the pin will be exact."):format(
		group.title or "that vendor", where or "another zone", group.zone or "this zone", group.zone or "this zone"))
end

-- Opens the world map on a zone by name (when there's no exact spot to pin).
local function OpenZoneMap(zoneName)
	if InCombatLockdown() or not zoneName then return end
	local m = ns.MapByName and ns.MapByName(zoneName)
	-- If you're standing in that zone, your own map is the right one.
	local here = C_Map.GetBestMapForUnit("player")
	local _, hereTop = ns.TopZone(here)
	local mapID = (hereTop and SameName(hereTop, zoneName)) and select(1, ns.TopZone(here)) or (m and m.mapID)
	if not mapID then return end
	if OpenWorldMap then OpenWorldMap(mapID)
	elseif WorldMapFrame then
		if not WorldMapFrame:IsShown() and ToggleWorldMap then ToggleWorldMap() end
		WorldMapFrame:SetMapID(mapID)
	end
end

function Nav:PinGroup(group)
	if not group then return end
	self:FindLocation(group, function(mapID, x, y, how, otherVendor)
		if mapID then
			PlacePin(mapID, x, y, group.title, how, otherVendor)
		elseif how == "elsewhere" then
			ElsewhereMessage(group, otherVendor)
		else
			ns.Print(("Couldn't find where %s is. Open that vendor once and the addon will remember the spot."):format(group.title or "that vendor"))
		end
	end)
end

-- The map icon on a vendor bar: pin the vendor and open the world map on that zone.
function Nav:ShowOnMap(group)
	if not group then return end
	self:FindLocation(group, function(mapID, x, y, how, otherVendor)
		if not mapID then
			if how == "elsewhere" then
				ElsewhereMessage(group, otherVendor)
				OpenZoneMap(group.zone)   -- at least show the right zone
			else
				ns.Print(("Couldn't find where %s is. Open that vendor once and the addon will remember the spot."):format(group.title or "that vendor"))
			end
			return
		end
		local shownMap = PlacePin(mapID, x, y, group.title, how, otherVendor)
		if not shownMap then return end
		if InCombatLockdown() then
			ns.Print("The map pin is set; open the map after combat to see it.")
			return
		end
		if OpenWorldMap then
			OpenWorldMap(shownMap)
		elseif WorldMapFrame then
			if not WorldMapFrame:IsShown() and ToggleWorldMap then ToggleWorldMap() end
			WorldMapFrame:SetMapID(shownMap)
		end
	end)
end

-- Pin for a single row: uses the row's own vendor.
function Nav:PinRow(row)
	local src = row.source or {}
	self:PinGroup({ title = src.vendor or row.name, zone = src.mainZone, sub = src.subZone,
		map = src.map, x = src.x, y = src.y, rows = { row } })
end

---------------------------------------------------------------------------
-- Secure target button
---------------------------------------------------------------------------
local targetButton
local pendingUpdate = false

local function CleanName(name)
	if not name then return nil end
	name = ns.StripCodes(name)
	name = name:gsub("|T.-|t", ""):gsub("|A.-|a", "")   -- icons
	name = name:gsub("%s*%b()", ""):gsub("%s*%b<>", ""):gsub("%s*%b[]", "")  -- "(Alliance)", "<Title>", "[...]"
	-- Source text can list more than one vendor or add a note: keep the first name only.
	name = name:match("^(.-)%s+%-%s") or name                  -- "Name - note"
	name = name:match("^(.-)%s*\226\128[\147\148]%s") or name  -- "Name – note" / "Name — note"
	name = name:match("^([^,;/]+)") or name
	name = name:gsub("%s+", " ")
	return strtrim(name)
end


-- Finds a visible nameplate whose NPC name matches. Returns a unit token like "nameplate4".
local function FindNameplate(name)
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return nil end
	local want = Loose(name)
	if want == "" then return nil end
	local ok, plates = pcall(C_NamePlate.GetNamePlates)
	if not ok or not plates then return nil end
	local best, bestScore
	for _, plate in ipairs(plates) do
		local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
		if unit and not UnitIsPlayer(unit) then
			local n = UnitName(unit)
			if n and not (issecretvalue and issecretvalue(n)) then
				local have = Loose(n)
				local score
				if have == want then score = 3
				elseif have:find(want, 1, true) or want:find(have, 1, true) then score = 2 end
				if score and (not bestScore or score > bestScore) then best, bestScore = unit, score end
			end
		end
	end
	return best
end
Nav.lastPlate = nil

-- The macro run when you click a vendor bar (or press the keybind):
-- target the vendor, then mark them with the blue square and ping them.
function Nav:BuildMacro(name)
	-- Try in order: the exact name, a nameplate whose name matches loosely,
	-- then the game's partial-name match. [noexists] skips a step once one works.
	local lines = { "/cleartarget", "/targetexact " .. name }
	local plate = FindNameplate(name)
	if plate then table.insert(lines, "/target [noexists] " .. plate) end
	table.insert(lines, "/target [noexists] " .. name)
	-- Once targeted: blue square ("!" = don't toggle it off if it's already there) and a ping.
	-- Both only run if a target was found.
	local settings = ns.db.settings
	local extra = {}
	local marker = tonumber(settings.raidMarker) or 6
	if marker > 0 then table.insert(extra, "/tm [exists] !" .. marker) end
	if settings.pingTarget ~= false then table.insert(extra, "/ping [@target,exists]") end
	for _, l in ipairs(extra) do table.insert(lines, l) end
	local macro = table.concat(lines, "\n")
	if #macro > 255 then
		macro = table.concat({ "/cleartarget", "/targetexact " .. name, unpack(extra) }, "\n")
	end
	if #macro > 255 then macro = "/cleartarget\n/targetexact " .. name end
	return macro, plate
end

-- Keybind button (Key Bindings > AddOns): never shown, targets the chosen vendor.
function Nav:ApplyTarget()
	if not targetButton then return end
	if InCombatLockdown() then pendingUpdate = true; return end
	local name = self.selected and CleanName(self.selected.name)
	if name and name ~= "" then
		local macro, plate = self:BuildMacro(name)
		self.macro, self.lastPlate, self.cleanName = macro, plate, name
		targetButton:SetAttribute("type", "macro")
		targetButton:SetAttribute("macrotext", macro)
	else
		targetButton:SetAttribute("type", nil)
		targetButton:SetAttribute("macrotext", nil)
	end
	targetButton:Hide()
end

---------------------------------------------------------------------------
-- Vendor bars: hovering one slides an invisible secure button over it, so a click
-- runs the target / mark / ping macro (addons can't target from plain code).
-- It's parented to UIParent rather than the window, so the window can still open,
-- close and scroll in combat. In combat the bar just pins and chooses the vendor.
---------------------------------------------------------------------------
local overlay

local function CreateOverlay()
	overlay = CreateFrame("Button", "BlueprintShoppingListVendorOverlay", UIParent, "SecureActionButtonTemplate")
	overlay:RegisterForClicks("AnyUp", "AnyDown")
	overlay:SetAttribute("type1", "macro")
	overlay:Hide()
	overlay:SetScript("PostClick", function(self, button, down)
		if down then return end           -- runs once per click, on release
		local g = self.group
		if not g then return end
		if button == "RightButton" then
			Nav:PinGroup(g)
		else
			-- The macro has run by now: say whether it found the vendor.
			local want = CleanName(g.title)
			local got = UnitExists("target") and UnitName("target")
			if issecretvalue and got and issecretvalue(got) then got = nil end
			if ns.debug then
				ns.Print("|cff888888debug|r macro ran:\n" .. tostring(self:GetAttribute("macrotext1")))
				ns.Print("|cff888888debug|r target now: " .. tostring(got))
			end
			if got and SameName(got, want) then
				if ns.debug then ns.Print("|cff888888debug|r targeted " .. got) end
			else
				ns.Print(("Couldn't target %s. They need to be on screen and fairly close. Friendly NPC nameplates (Options > Nameplates) help."):format(want or "the vendor"))
			end
			Nav:Select(g)
			if ns.db.settings.pinOnClick ~= false then Nav:PinGroup(g) end
		end
	end)
	overlay:SetScript("OnEnter", function(self)
		local h = self.header
		if h then
			if h.LockHighlight then h:LockHighlight() end
			if h.ShowTooltip then h:ShowTooltip(self) end
		end
	end)
	overlay:SetScript("OnLeave", function(self)
		GameTooltip:Hide()
		if self.header and self.header.UnlockHighlight then self.header:UnlockHighlight() end
		Nav:DetachOverlay()
	end)
end

function Nav:AttachOverlay(header, group)
	if InCombatLockdown() or not header or not group then return false end
	if not overlay then CreateOverlay() end
	local name = CleanName(group.title)
	if not name or name == "" then return false end
	overlay.header, overlay.group = header, group
	self.overlayTitle = group.title
	overlay:SetAttribute("macrotext1", (self:BuildMacro(name)))
	overlay:SetAttribute("type2", nil)        -- right-click: map pin only (PostClick)
	overlay:ClearAllPoints()
	overlay:SetPoint("TOPLEFT", header, "TOPLEFT")
	-- Leave the map icon on the right of the bar uncovered: it opens the map instead.
	overlay:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -(header.overlayInsetRight or 0), 0)
	-- Always on top of the window, whatever the window's own level is.
	overlay:SetFrameStrata("DIALOG")
	overlay:SetFrameLevel(50)
	overlay:Show()
	return true
end

function Nav:DetachOverlay()
	if not overlay or InCombatLockdown() then return end
	if overlay.header and overlay.header.UnlockHighlight then overlay.header:UnlockHighlight() end
	overlay:Hide()
	overlay:ClearAllPoints()
	overlay.header, overlay.group = nil, nil
end

-- After the list redraws, put the overlay back if the mouse is still on that vendor.
function Nav:ReattachIfHovered(header, group)
	if self.overlayTitle == group.title and header:IsMouseOver() and not (overlay and overlay:IsShown()) then
		self:AttachOverlay(header, group)
	end
end

-- Keeps the target button in sync when a window opens or closes.
function Nav:HookHost(frame)
	frame:HookScript("OnShow", function() Nav:ApplyTarget() end)
	frame:HookScript("OnHide", function()
		if InCombatLockdown() then pendingUpdate = true else Nav:ApplyTarget() end
	end)
end

function Nav:Select(group)
	self.selected = group and { name = group.title, zone = group.zone, group = group } or nil
	self:ApplyTarget()
	if UI.Refresh then UI:Refresh() end
end

function Nav:IsSelected(group)
	return self.selected and group and self.selected.name == group.title
end

local function VendorGroups()
	local out = {}
	if not BSL.list then return out end
	for _, g in ipairs(BSL:GroupedMissing()) do
		if g.zone then table.insert(out, g) end
	end
	return out
end

-- Names of the place you're in: subzone, zone, and the maps above it (city, zone, ...).
local function HereNames()
	local names = {}
	local function add(n) if n and n ~= "" then names[Loose(n)] = true end end
	add(GetSubZoneText()); add(GetRealZoneText()); add(GetZoneText())
	local mapID = C_Map.GetBestMapForUnit("player")
	local guard = 0
	while mapID and mapID > 0 and guard < 4 do
		guard = guard + 1
		local info = C_Map.GetMapInfo(mapID)
		if not info then break end
		add(info.name)
		if info.mapType and info.mapType <= (UMT.Continent or 2) then break end
		mapID = info.parentMapID
	end
	return names
end

local function Choose(g)
	Nav.selected = { name = g.title, zone = g.zone, group = g }
	Nav:ApplyTarget()
	if UI.Refresh then UI:Refresh() end
end

-- Picks a vendor to target when you haven't chosen one, or when you've moved on:
-- a vendor in the zone you're in, otherwise the first vendor on the list.
function Nav:AutoSelect(zoneChanged)
	if not BSL.list or ns.db.settings.autoSelect == false then return end
	local groups = VendorGroups()
	if #groups == 0 then return end
	local here = HereNames()
	local hereExp = ns.ExpansionOfMap and ns.ExpansionOfMap(C_Map.GetBestMapForUnit("player"))
	local function IsHere(g)
		local nameMatch = (g.zone and here[Loose(g.zone)]) or (g.sub and here[Loose(g.sub)])
		if not nameMatch then return false end
		-- Same name, different expansion (Outland vs Draenor Shadowmoon Valley) isn't here.
		if hereExp and ns.ExpansionForGroup then
			local e = ns.ExpansionForGroup(g)
			if e ~= "Other" and e ~= "Player Housing" and e ~= hereExp then return false end
		end
		return true
	end
	if self.selected then
		-- Keep your choice unless you've changed zone and it isn't here.
		if not zoneChanged then return end
		for _, g in ipairs(groups) do
			if g.title == self.selected.name and IsHere(g) then return end
		end
	end
	for _, g in ipairs(groups) do
		if IsHere(g) then Choose(g); return end
	end
	if not self.selected then Choose(groups[1]) end
end

-- When a vendor from the list shows up nearby (nameplate) or you target one, choose it.
function Nav:SelectFromName(unitName)
	if ns.db.settings.autoSelect == false then return false end
	if not unitName or (issecretvalue and issecretvalue(unitName)) then return false end
	for _, g in ipairs(VendorGroups()) do
		if SameName(CleanName(g.title), unitName) then
			if not (self.selected and self.selected.name == g.title) then Choose(g) end
			return true
		end
	end
	return false
end

function Nav:SelectFromNameplates()
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
	-- If the chosen vendor is already visible, leave it.
	if self.selected and FindNameplate(CleanName(self.selected.name)) then return end
	local ok, plates = pcall(C_NamePlate.GetNamePlates)
	if not ok or not plates then return end
	for _, plate in ipairs(plates) do
		local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
		if unit and not UnitIsPlayer(unit) and self:SelectFromName(UnitName(unit)) then return end
	end
end

function Nav:CreateTargetButton()
	if targetButton then return end
	-- Hidden secure button for the "Target chosen vendor" keybind.
	targetButton = CreateFrame("Button", "BlueprintShoppingListTargetButton", UIParent, "SecureActionButtonTemplate")
	targetButton:RegisterForClicks("AnyUp", "AnyDown")
	targetButton:SetSize(1, 1)
	targetButton:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
	targetButton:Hide()
	self:ApplyTarget()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("NAME_PLATE_UNIT_ADDED")
ev:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("ZONE_CHANGED")
ev:RegisterEvent("ZONE_CHANGED_INDOORS")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if pendingUpdate then pendingUpdate = false; Nav:ApplyTarget() end
	elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
		-- Nameplate tokens change as NPCs come and go: rebuild the macro (outside combat only).
		if BSL.list and not InCombatLockdown() and not Nav.platePending then
			Nav.platePending = true
			C_Timer.After(0.2, function()
				Nav.platePending = false
				if InCombatLockdown() then return end
				Nav:SelectFromNameplates()
				Nav:ApplyTarget()
			end)
		end
	elseif event == "PLAYER_TARGET_CHANGED" then
		if BSL.list and not InCombatLockdown() and UnitExists("target") and not UnitIsPlayer("target") then
			Nav:SelectFromName(UnitName("target"))
		end
	else
		if not InCombatLockdown() then Nav:AutoSelect(true) end
	end
end)
