-- Simulación mínima de la interfaz de WoW para probar Pendientes fuera del juego (Lua 5.1).
T = { chat = {}, frames = {}, focus = nil }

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
function Widget:Show() if not self.shown then self.shown = true; Run(self, "OnShow") end end
function Widget:Hide() if self.shown then self.shown = false; Run(self, "OnHide") end end
function Widget:SetShown(v) if v then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
	local f = self
	while f do
		if not f.shown then return false end
		f = f.parent
	end
	return true
end
function Widget:SetScript(k, f) self.scripts[k] = f end
function Widget:GetScript(k) return self.scripts[k] end
function Widget:RegisterEvent(e) self.events[e] = true end
function Widget:SetText(t)
	self.text = t
	if self.kind == "EditBox" then Run(self, "OnTextChanged", false) end
end
function Widget:GetText() return self.text or "" end
function Widget:SetTextColor(r, g, b) self.color = { r, g, b } end
function Widget:CreateFontString() return NewWidget("FontString", nil, self) end
function Widget:CreateTexture() return NewWidget("Texture", nil, self) end
function Widget:SetPoint(...) table.insert(self.points, { ... }) end
function Widget:ClearAllPoints() self.points = {} end
function Widget:GetPoint() local p = self.points[1] or { "CENTER", nil, "CENTER", 0, 0 } return unpack(p) end
function Widget:SetHeight(h) self.h = h end
function Widget:GetHeight() return self.h or 0 end
function Widget:SetChecked(v) self.checked = v and true or false end
function Widget:GetChecked() return self.checked end
function Widget:SetEnabled(v) self.enabled = v and true or false end
function Widget:IsEnabled() return self.enabled ~= false end
function Widget:Click(button)
	if self.kind == "CheckButton" then self.checked = not self.checked end
	Run(self, "OnClick", button or "LeftButton")
end
function Widget:SetFocus()
	if T.focus == self then return end
	if T.focus then T.focus:ClearFocus() end
	T.focus = self
	Run(self, "OnEditFocusGained")
end
function Widget:ClearFocus()
	if T.focus ~= self then return end
	T.focus = nil
	Run(self, "OnEditFocusLost")
end
function Widget:HasFocus() return T.focus == self end
function Widget:StartMoving() self.moving = true end
function Widget:StopMovingOrSizing() self.moving = false end
function Widget:GetVerticalScrollRange() return self.range or 0 end
function Widget:GetVerticalScroll() return self.scrollValue or 0 end
function Widget:SetVerticalScroll(v) self.scrollValue = v end
function Widget:GetTop() return self.top end
function Widget:GetBottom() return self.bottom end
function Widget:GetEffectiveScale() return 1 end

function NewWidget(kind, name, parent)
	return setmetatable({ kind = kind, name = name, parent = parent, shown = true, scripts = {}, events = {}, points = {} }, Widget)
end
function CreateFrame(kind, name, parent, template)
	local frame = NewWidget(kind, name, parent)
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
function GetCurrentKeyBoardFocus() return T.focus end
T.cursorY, T.mouseDown = 0, false
function GetCursorPosition() return 300, T.cursorY end
function IsMouseButtonDown() return T.mouseDown end
-- Un cuadro de la animación para un marco visible.
function Tick(frame, dt)
	if frame:IsVisible() and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, dt or 0.016) end
end

UIParent = NewWidget("Frame", "UIParent")
UISpecialFrames = {}
GameTooltip = NewWidget("GameTooltip", "GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) table.insert(T.chat, m) end }
SlashCmdList = {}

-- Escribir en un cuadro como lo haría el jugador.
function Type(box, text)
	box:SetFocus()
	box.text = text
	Run(box, "OnTextChanged", true)
end
function Press(box, key)
	Run(box, key == "Enter" and "OnEnterPressed" or "OnEscapePressed")
end
function ChatHas(pattern)
	for _, line in ipairs(T.chat) do
		if line:find(pattern) then return true end
	end
	return false
end
function LoadAddon(path)
	assert(loadfile(path))("Pendientes")
	Fire("ADDON_LOADED", "Pendientes")
	Fire("PLAYER_LOGIN")
end
-- Renglones visibles: {texto, tildado}
function VisibleRows()
	local out = {}
	local frame = PendientesFrame
	for _, f in ipairs(T.frames) do
		if f.kind == "EditBox" and f.isPendientes and f ~= PendientesInput and f:IsVisible() then
			table.insert(out, f)
		end
	end
	return out
end
