-- Simulación de WoW y de Questie para probar Questie Relevancia fuera del juego (Lua 5.1).
T = { now = 0, timers = {}, chat = {}, tooltip = {}, frames = {}, combat = false, progress = {}, groupQuests = {},
	complete = {}, money = {}, log = {}, completed = {} }

function noop() end
format = string.format
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(delimiter, str, pieces)
	local out, start = {}, 1
	while true do
		if pieces and #out == pieces - 1 then table.insert(out, str:sub(start)); break end
		local i = str:find(delimiter, start, true)
		if not i then table.insert(out, str:sub(start)); break end
		table.insert(out, str:sub(start, i - 1))
		start = i + #delimiter
	end
	return unpack(out)
end

-- Tiempo
local fakeMs = 0
function debugprofilestop() fakeMs = fakeMs + 0.02; return fakeMs end
function GetTime() return T.now end
C_Timer = {}
function C_Timer.After(seconds, fn) table.insert(T.timers, { at = T.now + seconds, f = fn }) end
function C_Timer.NewTicker(seconds, fn, iterations)
	local ticker = { cancelled = false, count = 0 }
	function ticker:Cancel() self.cancelled = true end
	local function schedule()
		C_Timer.After(seconds, function()
			if ticker.cancelled then return end
			ticker.count = ticker.count + 1
			fn(ticker)
			if not ticker.cancelled and (not iterations or ticker.count < iterations) then schedule() end
		end)
	end
	schedule()
	return ticker
end
function Advance(seconds)
	local target = T.now + seconds
	while true do
		local best, index
		for i, timer in ipairs(T.timers) do
			if timer.at <= target and (not best or timer.at < best.at) then best, index = timer, i end
		end
		if not best then break end
		table.remove(T.timers, index)
		T.now = math.max(T.now, best.at)
		best.f()
	end
	T.now = target
end
function RunUntil(condition, maxSeconds)
	local waited = 0
	while not condition() and waited < (maxSeconds or 600) do
		Advance(0.01)
		waited = waited + 0.01
	end
	return condition()
end

-- Marcos
local Widget = {}
Widget.__index = function(self, key)
	local v = rawget(Widget, key)
	if v ~= nil then return v end
	if type(key) == "string" and key:match("^%u") then return noop end
end
function NewWidget(kind, name, parent)
	return setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, points = {} }, Widget)
end
function Widget:Show() if not self.shown then self.shown = true; local f = self.scripts.OnShow; if f then f(self) end end end
function Widget:Hide() if self.shown then self.shown = false; local f = self.scripts.OnHide; if f then f(self) end end end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown end
function Widget:SetScript(k, f) self.scripts[k] = f end
function Widget:GetScript(k) return self.scripts[k] end
function Widget:HookScript(k, f) local old = self.scripts[k]; self.scripts[k] = function(...) if old then old(...) end f(...) end end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:SetTextColor(r, g, b) self.color = { r, g, b } end
function Widget:SetColorTexture(r, g, b, a) self.colorTexture = { r, g, b, a } end
function Widget:CreateFontString() return NewWidget("FontString", nil, self) end
function Widget:CreateTexture() return NewWidget("Texture", nil, self) end
function Widget:GetFontString() self.fs = self.fs or NewWidget("FontString", nil, self); return self.fs end
function Widget:LockHighlight() self.locked = true end
function Widget:UnlockHighlight() self.locked = false end
function Widget:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function Widget:UnregisterEvent(e) if self.events then self.events[e] = nil end end
function Widget:Click(button) local f = self.scripts.OnClick; if f then f(self, button or "LeftButton") end end
function Widget:SetPoint(...) table.insert(self.points, { ... }) end
function Widget:ClearAllPoints() self.points = {} end
function Widget:SetSize(w, h) self.w, self.h = w, h end
function Widget:SetWidth(w) self.w = w end
function Widget:SetHeight(h) self.h = h end
function Widget:GetWidth() return self.w or 100 end
function Widget:GetHeight() return self.h or 100 end
function Widget:GetCenter() return 1000, 600 end
function Widget:GetEffectiveScale() return 1 end
function Widget:GetParent() return self.parent end
function Widget:IsMouseOver() return false end
function Widget:GetVerticalScroll() return 0 end

function CreateFrame(kind, name, parent)
	local frame = NewWidget(kind, name, parent)
	table.insert(T.frames, frame)
	if name then _G[name] = frame end
	return frame
end
function Fire(event, ...)
	for _, frame in ipairs(T.frames) do
		if frame.events and frame.events[event] and frame.scripts.OnEvent then
			frame.scripts.OnEvent(frame, event, ...)
		end
	end
end
UIParent = NewWidget("Frame", "UIParent")
WorldFrame = NewWidget("Frame", "WorldFrame")
Minimap = CreateFrame("Frame", "Minimap")
UISpecialFrames = {}
function FauxScrollFrame_Update(frame, numItems) frame.numItems = numItems end
function FauxScrollFrame_GetOffset(frame) return frame.offset or 0 end
function FauxScrollFrame_SetOffset(frame, offset) frame.offset = offset end
function FauxScrollFrame_OnVerticalScroll(frame, value, itemHeight, update) frame.offset = math.floor(value / itemHeight); update() end
GameTooltip = NewWidget("GameTooltip", "GameTooltip")
function GameTooltip:SetOwner() T.tooltip = {} end
function GameTooltip:AddLine(text) table.insert(T.tooltip, tostring(text)) end
function GameTooltip:AddDoubleLine(a, b) table.insert(T.tooltip, tostring(a) .. " | " .. tostring(b)) end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) table.insert(T.chat, m) end }
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
CLASS_ICON_TCOORDS = {}
for _, c in ipairs({ "WARRIOR", "MAGE", "ROGUE", "DRUID", "HUNTER", "SHAMAN", "PRIEST", "WARLOCK", "PALADIN" }) do
	CLASS_ICON_TCOORDS[c] = { 0, 0.25, 0, 0.25 }
end
ITEM_QUALITY_COLORS = {}
for q = 0, 7 do ITEM_QUALITY_COLORS[q] = { r = 1, g = 1, b = 1, hex = "|cffffffff" } end
function GetCursorPosition() return 900, 600 end
function IsModifiedClick() return false end
function ChatEdit_InsertLink() end
function InCombatLockdown() return T.combat end
C_AddOns = { GetAddOnMetadata = function(_, field) if field == "Version" then return "prueba" end end }

-- Jugador
P = { level = 10, classFile = "WARRIOR", classBit = 1, raceBit = 1, raceId = 1, zone = 12, gear = {}, talents = {}, inGroup = false }
function UnitLevel() return P.level end
function UnitXPMax() return math.floor(400 + P.level * P.level * 60) end
function UnitClass() return "Clase", P.classFile, 1 end
function UnitRace() return "Raza", "Race", P.raceId end
function UnitFactionGroup() return "Alliance" end
function GetMaxPlayerLevel() return 60 end
function IsInGroup() return P.inGroup end
function GetInventoryItemID(_, slot) return P.gear[slot] end
function GetInventoryItemLink(_, slot) return P.gear[slot] and ("item:" .. P.gear[slot]) or nil end
C_SpecializationInfo = { GetSpecializationInfo = function(i)
	return 100 + i, "Rama " .. i, "", 0, "DAMAGER", 1, P.talents[i] or 0
end }

-- Objetos: lo que el juego sabe de cada uno sale de las bases de Questie y de StatsData.
INV_LOC = { [1] = "INVTYPE_HEAD", [2] = "INVTYPE_NECK", [3] = "INVTYPE_SHOULDER", [5] = "INVTYPE_CHEST",
	[20] = "INVTYPE_ROBE", [6] = "INVTYPE_WAIST", [7] = "INVTYPE_LEGS", [8] = "INVTYPE_FEET", [9] = "INVTYPE_WRIST",
	[10] = "INVTYPE_HAND", [11] = "INVTYPE_FINGER", [12] = "INVTYPE_TRINKET", [16] = "INVTYPE_CLOAK",
	[13] = "INVTYPE_WEAPON", [17] = "INVTYPE_2HWEAPON", [21] = "INVTYPE_WEAPONMAINHAND", [22] = "INVTYPE_WEAPONOFFHAND",
	[14] = "INVTYPE_SHIELD", [23] = "INVTYPE_HOLDABLE", [15] = "INVTYPE_RANGED", [25] = "INVTYPE_THROWN",
	[26] = "INVTYPE_RANGEDRIGHT", [28] = "INVTYPE_RELIC" }
STATS_HEAD = {} -- itemId -> {inv, class, subClass, quality}
local function ItemIdOf(x)
	if type(x) == "number" then return x end
	return tonumber(tostring(x):match("item:(%d+)"))
end
C_Item = {}
function C_Item.GetItemInfoInstant(x)
	local id = ItemIdOf(x)
	if not id then return nil end
	local head = STATS_HEAD[id]
	local class = head and head[2] or LibQuestieDB.Item.Get(id, "class")
	local sub = head and head[3] or LibQuestieDB.Item.Get(id, "subClass")
	local loc = head and INV_LOC[head[1]] or ""
	return id, "", "", loc, 134400 + (id % 50), class, sub
end
function C_Item.GetItemInfo(x)
	local id = ItemIdOf(x)
	if not id or not LibQuestieDB.Item.Get(id, "name") then return nil end
	local head = STATS_HEAD[id]
	return LibQuestieDB.Item.Get(id, "name"), "item:" .. id, head and head[4] or 2,
		LibQuestieDB.Item.Get(id, "itemLevel") or 1, 1, "", "", 1, "", 134400, T.sellPrices and T.sellPrices[id] or nil
end
function C_Item.GetDetailedItemLevelInfo(link) return LibQuestieDB.Item.Get(ItemIdOf(link), "itemLevel") end
function C_Item.GetItemQualityByID(id) local head = STATS_HEAD[id] return head and head[4] or 2 end
function C_Item.GetItemStats() return nil end
function C_Item.GetItemCount() return 0 end
function C_Item.GetItemIconByID(id) return 134400 + (id % 50) end
function C_Item.RequestLoadItemDataByID() end
C_Map = { GetAreaInfo = function(id)
	return ({ [12] = "Elwynn Forest", [40] = "Westfall", [10] = "Duskwood", [33] = "Stranglethorn Vale",
		[17] = "The Barrens", [38] = "Loch Modan", [1581] = "The Deadmines" })[id] or ("Zona " .. id)
end }
C_QuestLog = {
	GetTitleForQuestID = function() return nil end,
	GetQuestObjectives = function(id) return T.progress[id] end,
}
C_Reputation = { GetFactionDataByID = function(id) return { name = "Facción " .. id } end }

-- Questie
local modules = {}
QuestieLoader = {}
function QuestieLoader:ImportModule(name)
	modules[name] = modules[name] or { private = {} }
	return modules[name]
end
QM = modules
modules.Expansions = { Current = 1, Era = 1, Tbc = 2, Wotlk = 3, Cata = 4, MoP = 5 }
Questie = {
	API = { isReady = true, RegisterOnReady = function(cb) cb() end,
		RegisterForQuestUpdates = function(cb) T.questUpdate = cb end },
	db = { char = { complete = T.completed }, profile = { trackerSortObjectives = "byLevel", trackerFontSizeQuest = 10 } },
	IsForever = true,
}
