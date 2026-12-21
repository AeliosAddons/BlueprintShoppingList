-- Load-order test: simulates WoW loading every file in TOC order, then ADDON_LOADED.
-- Run from the repo root with Lua 5.1+:  lua tests/load_test.lua
local handlers = {}
local function frame()
  local f = {}
  local mt = {__index=function(t,k) return function(self, ...) 
    if k=="SetScript" then local name, fn = ...; rawset(self, "_"..name, fn) end
    if k=="RegisterEvent" then local ev=...; if ev=="ADDON_LOADED" then handlers[#handlers+1]=self end end
    if k=="HookScript" then end
    return nil end end}
  return setmetatable(f, mt)
end
CreateFrame=function() return frame() end
strtrim=function(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end
C_Timer={NewTicker=function() end, After=function() end, NewTimer=function() return {Cancel=function() end} end}
SlashCmdList={}; StaticPopupDialogs={}; hooksecurefunc=function() end; tinsert=table.insert
Enum=setmetatable({}, {__index=function(t,k) local e=setmetatable({}, {__index=function() return 1 end}); rawset(t,k,e); return e end})
C_Map={GetBestMapForUnit=function() return nil end, GetMapInfo=function() return nil end}
UnitFactionGroup=function() return "Alliance" end
Settings=nil  -- Settings panel needs the real game; skip
local ns={}
for line in io.lines("BlueprintShoppingList.toc") do
  if line:match("%.lua$") then assert(load(io.open(line):read("a"), line))("BlueprintShoppingList", ns) end
end
-- fire ADDON_LOADED to everyone listening
for _, f in ipairs(handlers) do local fn=rawget(f,"_OnEvent"); if fn then fn(f, "ADDON_LOADED", "BlueprintShoppingList") end end
print("after ADDON_LOADED: ns.db =", ns.db ~= nil, " raidMarker =", ns.db and ns.db.settings.raidMarker, " neighborhood =", ns.db and ns.db.settings.neighborhood)
assert(ns.db, "ns.db was not set up on ADDON_LOADED")
assert(ns.db.settings.raidMarker ~= nil, "settings defaults were not applied")
print("OK")
