-- Carga las bases reales de Questie (misiones, objetos, XP y mazmorras) y arma los módulos
-- de Questie que usa Questie Relevancia sobre esos datos.
local QUEST_DB, ITEM_DB, XP_DB, DUNGEONS, STATS = ...

local function deepcopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepcopy(x) end
	return out
end

assert(loadfile(QUEST_DB))()
assert(loadfile(ITEM_DB))()
assert(loadfile(XP_DB))()
assert(loadfile(DUNGEONS))()
local QDB = QM.QuestieDB
local questData = assert(loadstring(QDB.questData))()
local itemData = assert(loadstring(QDB.itemData))()

-- Ranura, clase, subclase y calidad de los objetos equipables (de StatsData).
local statsHolder = {}
assert(loadfile(STATS))("QuestieRelevancia", statsHolder)
for id, raw in pairs(statsHolder.StatsData.items) do
	local inv, class, sub, quality = raw:match("^(%d+),(%d+),(%d+),(%d+)")
	STATS_HEAD[id] = { tonumber(inv), tonumber(class), tonumber(sub), tonumber(quality) }
end

local function Entity(data, keys)
	local ids = {}
	for id in pairs(data) do ids[#ids + 1] = id end
	table.sort(ids)
	local e = {}
	function e.Get(id, key)
		local row = data[id]
		local i = keys[key]
		if not row or not i then return nil end
		local v = row[i]
		if type(v) == "table" then
			if next(v) == nil then return nil end
			return deepcopy(v)
		end
		return v
	end
	function e.GetAllIds() return ids end
	function e.Exists(id) return data[id] ~= nil end
	return e
end

LibQuestieDB = {
	Quest = Entity(questData, QDB.questKeys),
	Item = Entity(itemData, QDB.itemKeys),
	Npc = { Get = function() return nil end },
	Enum = { classKeys = { ALL_CLASSES = 1503 } },
}

-- QuestieDB
QDB.sortKeys = { WARRIOR = -81, PALADIN = -141, HUNTER = -261, ROGUE = -162, PRIEST = -262,
	SHAMAN = -82, MAGE = -161, WARLOCK = -61, DRUID = -263 }
function QDB.IsComplete(id) return T.complete[id] or 0 end
local function GrayLevel(level)
	if level <= 5 then return 0 end
	if level <= 39 then return level - 5 - math.floor(level / 10) end
	return level - 1 - math.floor(level / 5)
end
function QDB.IsTrivial(questLevel) return questLevel <= GrayLevel(P.level) end
function QDB.IsDungeonQuest() return false end
function QDB.IsRaidQuest() return false end
function QDB.IsGroupQuest(id) return T.groupQuests[id] == true end
function QDB.GetQuest(id) return { Id = id } end

-- XP
local QuestXP = QM.QuestXP
function QuestXP:GetQuestLogRewardXP(questId)
	local entry = self.db[questId]
	if not entry then return 0 end
	local qLevel, xp = entry[1], entry[2]
	if qLevel <= 0 or xp <= 0 or P.level == 60 then return 0 end
	local mult = math.max(1, math.min(10, 2 * (qLevel - P.level) + 20))
	return math.floor(xp * mult / 10)
end
function QuestXP.GetQuestRewardMoney(id) return T.money[id] or 0 end

-- Zonas
local ZoneDB = QM.ZoneDB
function ZoneDB.IsDungeonZone(areaId) return ZoneDB.private.dungeons[areaId] ~= nil end
function ZoneDB:GetParentZoneId() return nil end
function ZoneDB:GetUiMapIdByAreaId(id) return 1400 + id end
function ZoneDB:GetDungeons() return ZoneDB.private.dungeons end
function ZoneDB:GetLocalizedDungeonName(id) local d = ZoneDB.private.dungeons[id] return d and d[1] end

-- Jugador según Questie
local QP = QuestieLoader:ImportModule("QuestiePlayer")
local function HasBit(mask, bit) return (not mask) or mask == 0 or (mask % (2 * bit)) >= bit end
function QP.HasRequiredRace(mask) return HasBit(mask, P.raceBit) end
function QP.HasRequiredClass(mask) return HasBit(mask, P.classBit) end
function QP.IsMaxLevel() return P.level == 60 end
function QP:GetCurrentZoneId() return P.zone end
QuestieLoader:ImportModule("ActiveQuests").GetAll = function() return T.log end

-- Seguimiento de Questie: agrupa por zona (como Questie) y anota lo que se dibuja.
local LineBuilder = QuestieLoader:ImportModule("LineBuilder")
T.titles = {}
function LineBuilder.AddTitle(options) table.insert(T.titles, options.text); return {}, false end
local TrackerUtils = QuestieLoader:ImportModule("TrackerUtils")
function TrackerUtils:GetSortedQuestIds()
	local ids, details = {}, {}
	for questId in pairs(T.log) do
		ids[#ids + 1] = questId
		details[questId] = { zoneName = "Zona " .. tostring(LibQuestieDB.Quest.Get(questId, "zoneOrSort")) }
	end
	-- Por nivel, pero con las zonas juntas: así arma Questie los grupos.
	table.sort(ids, function(a, b)
		local za, zb = details[a].zoneName, details[b].zoneName
		if za ~= zb then return za < zb end
		return (LibQuestieDB.Quest.Get(a, "questLevel") or 0) < (LibQuestieDB.Quest.Get(b, "questLevel") or 0)
	end)
	return ids, details, "extra"
end
TrackerUtils.ShowQuestLog = function(_, quest) T.shown = { "log", quest.Id } end
QuestieLoader:ImportModule("QuestieCompat").OpenWorldMap = function(id) T.shown = { "map", id } end
local QuestieTracker = QuestieLoader:ImportModule("QuestieTracker")
QuestieTracker.started = true
T.trackerUpdates = 0
function QuestieTracker:Update() T.trackerUpdates = T.trackerUpdates + 1 end

-- Lo que Questie calcula como disponible (aproximado).
function ComputeAvailable()
	local available = {}
	local Q = LibQuestieDB.Quest
	for _, id in ipairs(Q.GetAllIds()) do
		local ok = not T.completed[id] and not T.log[id]
			and QP.HasRequiredRace(Q.Get(id, "requiredRaces")) and QP.HasRequiredClass(Q.Get(id, "requiredClasses"))
			and (Q.Get(id, "requiredLevel") or 0) <= P.level
			and ((Q.Get(id, "specialFlags") or 0) % 2 == 0)
		local level = Q.Get(id, "questLevel") or 0
		ok = ok and level >= P.level - 8 and level <= P.level + 6
		if ok then
			local single = Q.Get(id, "preQuestSingle")
			if single then
				local any = false
				for _, p in ipairs(single) do if T.completed[p] then any = true end end
				ok = any
			end
			local group = Q.Get(id, "preQuestGroup")
			if ok and group then
				for _, p in ipairs(group) do if not T.completed[math.abs(p)] then ok = false end end
			end
		end
		if ok then available[id] = true end
	end
	QuestieLoader:ImportModule("AvailableQuests").__availableQuests = available
	return available
end

FILES = { "Core.lua", "Data.lua", "Index.lua", "Scoring.lua", "Views.lua", "StatsData.lua", "Stats.lua", "UI.lua",
	"Catalog.lua", "Tracker.lua", "Minimap.lua" }
function LoadAddon(dir)
	local QR = {}
	for _, file in ipairs(FILES) do
		assert(loadfile(dir .. "/" .. file))("QuestieRelevancia", QR)
	end
	return QR
end
