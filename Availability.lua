-- Blueprint Shopping List: is this obtainable right now?
--
-- Endeavor decor: only sold while your neighborhood's active endeavor is the one it belongs to.
--   The active endeavor comes from C_NeighborhoodInitiative. Its milestone rewards list the
--   decor IDs it unlocks, and the addon remembers which decor and vendors belong to which
--   endeavor, so it can recognise them later when a different endeavor is running.
-- Event decor: only obtainable while its holiday is on. Today's holidays come from the
--   in-game calendar and are matched against the catalog's "World Event:" / "Holiday:" source line.

local ADDON, ns = ...
local BSL = ns.BSL
local CT = Enum.HousingBlueprintContentType

local A = {}
ns.Avail = A
A.endeavor = nil        -- { id, title, decor = { [decorID] = milestone info } } once loaded; id 0 = none chosen
A.todayEvents = nil     -- list of lowercased holiday titles running right now, once the calendar loads

-- Endeavor vendors known at the time of writing (patch 12.1). The addon also learns new ones.
-- keywords are matched against the active endeavor's title/description to work out its vendor.
local KNOWN_ENDEAVOR_VENDORS = {
	["Timicky"]          = { theme = "Kobolds and Candles", keywords = { "kobold", "candle" } },
	["Griftah"]          = { theme = "Amani Trolls", keywords = { "amani", "troll" } },
	["Roshai Lightstep"] = { theme = "Ohn'ahran Centaurs", keywords = { "centaur", "ohn'ahra" } },
	["Taifa"]            = { theme = "Tortollans", keywords = { "tortollan" } },
	["Harlowe Marl"]     = { theme = "Loamm", keywords = { "loamm", "niffen" } },
	-- Artistic Aid (blood elf artists). Her stall is in Silvermoon, so she counts anywhere.
	["Hesta Forlath"]    = { theme = "Artistic Aid", keywords = { "artistic", "painter", "blood elf art" }, anywhere = true },
	-- Moderate Mechanization (the Rustbolt robot; spelled with and without the hyphen)
	["Pascal-K1N6"]      = { theme = "Moderate Mechanization", keywords = { "mechaniz", "mechagnome", "rustbolt" } },
	-- The neighborhood dive bar; stocks up from the Knock-off Amani endeavor.
	["Throska"]          = { theme = "Knock-off Amani", keywords = { "amani" } },
}
KNOWN_ENDEAVOR_VENDORS["Pascal K1N6"] = KNOWN_ENDEAVOR_VENDORS["Pascal-K1N6"]
KNOWN_ENDEAVOR_VENDORS["Thoska"] = KNOWN_ENDEAVOR_VENDORS["Throska"]

-- Vendor names are matched loosely ("Pascal-K1N6" = "pascal k1n6").
local function Loose(s) return s and s:lower():gsub("[^%w]", "") end
local KNOWN_LOOSE = {}
for name, v in pairs(KNOWN_ENDEAVOR_VENDORS) do KNOWN_LOOSE[Loose(name)] = v end
local function KnownVendor(name) return name and KNOWN_LOOSE[Loose(name)] end
local function LearnedVendor(name)
	if not name then return nil end
	local vendors = ns.db.endeavorVendors or {}
	if vendors[name] then return vendors[name] end
	local key = Loose(name)
	for n, v in pairs(vendors) do if Loose(n) == key then return v end end
end

-- Paid for with Community Coupons (the endeavor currency)?
local function PaidWithCoupons(src)
	if src.costText and src.costText:lower():find("coupon") then return true end
	for _, c in ipairs(src.costs or {}) do
		if c.kind == "currency" then
			local info = C_CurrencyInfo.GetCurrencyInfo(c.id)
			if info and info.name and info.name:lower():find("coupon") then return true end
		end
	end
	return false
end
local NEIGHBORHOOD_ZONES = { ["Founder's Point"] = true, ["Razorwind Shores"] = true }

local function DB()
	local db = ns.db
	db.endeavorDecor = db.endeavorDecor or {}     -- [decorID] = { id = initiativeID, title = ... }
	db.endeavorVendors = db.endeavorVendors or {} -- [vendor name] = { id = initiativeID, title = ... }
	return db
end

---------------------------------------------------------------------------
-- Active endeavor
---------------------------------------------------------------------------
function A:RefreshEndeavor()
	local NI = C_NeighborhoodInitiative
	if not NI or not NI.GetNeighborhoodInitiativeInfo then return end
	local info = NI.GetNeighborhoodInitiativeInfo()
	if not info or not info.isLoaded then
		if NI.RequestNeighborhoodInitiativeInfo then NI.RequestNeighborhoodInitiativeInfo() end
		return
	end
	local db = DB()
	local e = {
		id = info.initiativeID or 0,
		title = (info.title and info.title ~= "") and info.title or nil,
		description = info.description,
		progress = info.currentProgress or 0,
		decor = {},
	}
	for _, m in ipairs(info.milestones or {}) do
		for _, r in ipairs(m.rewards or {}) do
			if r.decorID and r.decorID > 0 then
				e.decor[r.decorID] = {
					milestone = m.milestoneOrderIndex,
					required = m.requiredContributionAmount or 0,
					reached = e.progress >= (m.requiredContributionAmount or 0),
				}
				db.endeavorDecor[r.decorID] = { id = e.id, title = e.title }
			end
		end
	end
	-- Work out the active endeavor's vendor from its theme.
	if e.id ~= 0 then
		local text = ((e.title or "") .. " " .. (e.description or "")):lower()
		for vendor, known in pairs(KNOWN_ENDEAVOR_VENDORS) do
			for _, word in ipairs(known.keywords) do
				if text:find(word, 1, true) then
					db.endeavorVendors[vendor] = { id = e.id, title = e.title }
					break
				end
			end
		end
	end
	self.endeavor = e
end

-- Called after a merchant scan. A vendor selling the active endeavor's reward decor is its vendor.
function A:OnMerchantScanned(vendor, decorIDs)
	local e = self.endeavor
	if not (e and e.id ~= 0 and vendor) then return end
	for _, id in ipairs(decorIDs) do
		if e.decor[id] then
			DB().endeavorVendors[vendor] = { id = e.id, title = e.title }
			return
		end
	end
end

-- Returns a label if this row is endeavor decor, otherwise nil.
local function EndeavorLabel(row)
	local db = DB()
	local src = row.source or {}
	local known = db.endeavorDecor[row.id]
	if known then return known.title or "an endeavor" end
	if src.vendor then
		local learned = LearnedVendor(src.vendor)
		local builtin = KnownVendor(src.vendor)
		local inNeighborhood = (src.mainZone and NEIGHBORHOOD_ZONES[src.mainZone])
			or (src.subZone and NEIGHBORHOOD_ZONES[src.subZone])
			or (src.zone and NEIGHBORHOOD_ZONES[ns.MainZone(src.zone) or ""])
		if learned and inNeighborhood ~= false then return learned.title or (builtin and builtin.theme) or "an endeavor" end
		if builtin and (builtin.anywhere or inNeighborhood or PaidWithCoupons(src)) then return builtin.theme end
	end
	for _, line in ipairs(src.parsed and src.parsed.lines or {}) do
		local val = line:match("^[Ee]ndeavor:%s*(.+)$")
		if val then return val end
	end
	return nil
end

local function IsActiveEndeavorItem(row, e)
	if e.decor[row.id] then return true end
	local src = row.source or {}
	DB()
	local v = LearnedVendor(src.vendor)
	return v and v.id == e.id
end

---------------------------------------------------------------------------
-- Holidays
---------------------------------------------------------------------------
local function TimeValue(t)
	return ((((t.year or 0) * 13 + (t.month or 0)) * 32 + (t.monthDay or 0)) * 24 + (t.hour or 0)) * 60 + (t.minute or 0)
end

function A:RefreshEvents()
	if not (C_Calendar and C_DateAndTime) then return end
	local now = C_DateAndTime.GetCurrentCalendarTime()
	local shown = C_Calendar.GetMonthInfo(0)
	if not (now and shown) then return end
	-- The calendar may be showing another month if you browsed it.
	local offset = (now.year - shown.year) * 12 + (now.month - shown.month)
	local nowValue = TimeValue(now)
	local events = {}
	for i = 1, C_Calendar.GetNumDayEvents(offset, now.monthDay) do
		local ev = C_Calendar.GetDayEvent(offset, now.monthDay, i)
		if ev and ev.calendarType == "HOLIDAY" and ev.title then
			local started = not ev.startTime or TimeValue(ev.startTime) <= nowValue
			local ended = ev.endTime and TimeValue(ev.endTime) < nowValue
			if started and not ended then table.insert(events, ev.title:lower()) end
		end
	end
	self.todayEvents = events
end

local function EventName(row)
	local src = row.source or {}
	for _, line in ipairs(src.parsed and src.parsed.lines or {}) do
		local key, val = line:match("^%s*([^:]+):%s*(.-)%s*$")
		if key then
			local k = key:lower()
			if k:find("event") or k:find("holiday") then
				val = ns.StripCodes(val):gsub("|T.-|t", "")
				val = strtrim(val)
				if val ~= "" then return val end
			end
		end
	end
	return nil
end

function A:IsEventActive(name)
	local n = name:lower()
	for _, title in ipairs(self.todayEvents or {}) do
		if title:find(n, 1, true) or n:find(title, 1, true) then return true end
	end
	return false
end

---------------------------------------------------------------------------
-- Per-row check, run when totals are computed
---------------------------------------------------------------------------
function A:Check(row)
	row.unavailable = nil
	if row.type ~= CT.Decor then return end
	local src = row.source or {}

	-- Endeavors
	local e = self.endeavor
	local label = EndeavorLabel(row)
	if label and e then
		if e.id == 0 then
			row.unavailable = { kind = "endeavor", label = label,
				reason = "Your neighborhood has no active endeavor. Visit a neighborhood running " .. label .. "." }
			return
		end
		if IsActiveEndeavorItem(row, e) then
			local m = e.decor[row.id]
			if m and not m.reached and not src.addedMilestoneReq then
				src.reqs = src.reqs or {}
				table.insert(src.reqs, { text = ("Endeavor milestone %d (%d / %d progress)"):format(m.milestone or 0, e.progress, m.required), met = false })
				src.addedMilestoneReq = true
			end
			return
		end
		row.unavailable = { kind = "endeavor", label = label,
			reason = "Not your neighborhood's current endeavor" .. (e.title and (" (" .. e.title .. ")") or "") .. ". You can visit a neighborhood that's running it." }
		return
	end

	-- Holidays
	local ev = EventName(row)
	if ev and self.todayEvents and not self:IsEventActive(ev) then
		row.unavailable = { kind = "event", label = ev, reason = ev .. " isn't running today." }
	end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("NEIGHBORHOOD_INITIATIVE_UPDATED")
f:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
f:SetScript("OnEvent", function(_, event)
	if not ns.db then return end
	if event == "PLAYER_ENTERING_WORLD" then
		if C_Calendar and C_Calendar.OpenCalendar then C_Calendar.OpenCalendar() end
		A:RefreshEndeavor()
		A:RefreshEvents()
	elseif event == "NEIGHBORHOOD_INITIATIVE_UPDATED" then
		A:RefreshEndeavor()
	else
		A:RefreshEvents()
	end
	if BSL.list then ns.QueueRecompute() end
end)
-- Holidays start and end at set times: re-check every 10 minutes.
C_Timer.NewTicker(600, function()
	if not ns.db then return end
	A:RefreshEvents()
	if BSL.list then ns.QueueRecompute() end
end)
