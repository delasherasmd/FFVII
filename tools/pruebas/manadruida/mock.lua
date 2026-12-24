-- Simulación mínima de WoW para probar Mana Druida fuera del juego (Lua 5.1).
T = { chat = {}, frames = {}, failEvents = {} }
G = { class = "DRUID", powerType = 0, mana = 2400, maxMana = 2400, form = 0, dead = false,
	forms = {}, costs = {}, tips = {}, intellect = 50, combat = false, now = 0 }

function noop() end
format = string.format
tinsert = table.insert
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

local Widget = {}
Widget.__index = function(self, key)
	local v = rawget(Widget, key)
	if v ~= nil then return v end
	if type(key) == "string" and key:match("^%u") then return noop end
end
local function Run(self, script, ...)
	local f = self.scripts[script]
	if f then return f(self, ...) end
end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:SetShown(v) self.shown = v and true or false end
function Widget:IsShown() return self.shown end
function Widget:SetScript(k, f) self.scripts[k] = f end
function Widget:RegisterEvent(e)
	if T.failEvents[e] then error("Attempt to register unknown event \"" .. e .. "\"") end
	self.events[e] = true
end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:SetTextColor(r, g, b) self.color = { r, g, b } end
function Widget:CreateFontString(_, _, font) local w = NewWidget("FontString", nil, self) w.font = font return w end
function Widget:CreateTexture() return NewWidget("Texture", nil, self) end
function Widget:SetPoint(...) table.insert(self.points, { ... }) end
function Widget:ClearAllPoints() self.points = {} end
function Widget:GetPoint() local p = self.points[1] or { "CENTER", nil, "CENTER", 0, 0 } return unpack(p) end
function Widget:SetSize(w, h) self.w, self.h = w, h end
function Widget:GetWidth() return self.w or 0 end
function Widget:SetScale(s) self.scale = s end
function Widget:EnableMouse(v) self.mouse = v and true or false end
function Widget:SetMinMaxValues(a, b) self.min, self.max = a, b end
function Widget:SetValue(v) self.value = v end
function Widget:SetBackdropBorderColor(r, g, b, a) self.border = { r, g, b, a } end
function Widget:StartMoving() self.moving = true end
function Widget:StopMovingOrSizing() self.moving = false end

function NewWidget(kind, name, parent)
	return setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, events = {}, points = {} }, Widget)
end
function CreateFrame(kind, name, parent, template)
	local frame = kind == "GameTooltip" and NewScanTooltip(name) or NewWidget(kind, name, parent)
	frame.template = template
	table.insert(T.frames, frame)
	if name then _G[name] = frame end
	return frame
end
function Fire(event, ...)
	for _, frame in ipairs(T.frames) do
		if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
	end
end
function Tick(frame, dt)
	if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, dt or 0.1) end
end
function Drag(frame, point, x, y)
	frame.scripts.OnDragStart(frame)
	if frame.moving then
		frame:ClearAllPoints()
		frame:SetPoint(point, nil, point, x, y)
	end
	frame.scripts.OnDragStop(frame)
end

UIParent = NewWidget("Frame", "UIParent")
PlayerFrame = NewWidget("Button", "PlayerFrame")
GameTooltip = NewWidget("GameTooltip", "GameTooltip")
function GameTooltip:SetOwner() self.lines = {} end
function GameTooltip:AddLine(text) table.insert(self.lines, text) end
C_AddOns = { GetAddOnMetadata = function(_, field) if field == "Version" then return "1.1.4" end end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) table.insert(T.chat, m) end }
SlashCmdList = {}
Enum = { PowerType = { Mana = 0, Rage = 1, Energy = 3 } }
PowerBarColor = { MANA = { r = 0, g = 0, b = 1 } }

function UnitClass() return G.class:sub(1, 1) .. G.class:sub(2):lower(), G.class end
function UnitPowerType() return G.powerType end
function UnitPower(_, kind) assert(kind == 0, "mana must be asked explicitly") return G.mana end
function UnitPowerMax(_, kind) assert(kind == 0, "mana must be asked explicitly") return G.maxMana end
function UnitIsDeadOrGhost() return G.dead end
function GetShapeshiftForm() return G.form end
function GetShapeshiftFormInfo(i) local f = G.forms[i] return "icon", true, true, f end
function GetNumShapeshiftForms() local n = 0 for i in pairs(G.forms) do n = math.max(n, i) end return n end
function UnitStat(_, i) assert(i == 4, "intellect is stat 4") return 40, G.intellect end
function InCombatLockdown() return G.combat end
function GetTime() return G.now end
function GetSpellInfo(id) return "Hechizo " .. tostring(id) end
-- El cartel oculto que lee el addon: líneas de texto por hechizo.
function NewScanTooltip(name)
	local tip = NewWidget("GameTooltip", name)
	function tip:SetSpellByID(id)
		T.scans = (T.scans or 0) + 1
		self.lines = G.tips[id] or {}
		for i = 1, 30 do _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i] = nil, nil end
		for i, text in ipairs(self.lines) do
			_G[name .. "TextLeft" .. i] = { GetText = function() return text end }
		end
	end
	function tip:NumLines() return #(self.lines or {}) end
	return tip
end
local function Costs(spellID) return G.costs[spellID] or {} end

-- Valores "secretos" del cliente moderno: se pueden mostrar, pero no operar.
local secretMeta = {}
local function boom() error("operación con un valor secreto") end
for _, k in ipairs({ "__add", "__sub", "__mul", "__div", "__lt", "__le", "__concat", "__unm", "__mod", "__pow" }) do secretMeta[k] = boom end
function Secret() return setmetatable({ secret = true }, secretMeta) end

function SetFlavor(flavor)
	WOW_PROJECT_MAINLINE, WOW_PROJECT_CLASSIC = 1, 2
	if flavor == "forever" then
		WOW_PROJECT_ID = 1
		C_Spell = { GetSpellPowerCost = Costs, GetSpellName = function(id) return "Spell " .. tostring(id) end }
		GetSpellPowerCost = nil
		issecretvalue = function(v) return type(v) == "table" and v.secret == true end
	else
		WOW_PROJECT_ID = 2
		C_Spell = nil
		GetSpellPowerCost = Costs
		issecretvalue = nil
	end
end

function ChatHas(pattern)
	for _, line in ipairs(T.chat) do
		if line:find(pattern) then return true end
	end
	return false
end
function LoadAddon(path)
	assert(loadfile(path))("ManaDruida")
	Fire("ADDON_LOADED", "ManaDruida")
	Fire("PLAYER_LOGIN")
end
