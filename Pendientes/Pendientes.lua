-- Pendientes: una lista de cosas para hacer. Escribís, tildás y borrás. Nada más.
local ADDON_NAME = ...

BINDING_HEADER_PENDIENTES = "Pendientes"
BINDING_NAME_PENDIENTES_TOGGLE = "Abrir o cerrar la lista"

local PREFIX = "|cffffd100Pendientes:|r "
local WIDTH, HEIGHT = 340, 400
local ROW_HEIGHT = 24
local MAX_LETTERS = 200

local db
local frame
local rows = {}
local Refresh
local dragging -- número de la cosa que se está arrastrando

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

local function Trim(text)
	return strtrim(text or "")
end

-- Lista --------------------------------------------------------------------------------------

local function AddItem(text)
	text = Trim(text)
	if text == "" then return false end
	table.insert(db.items, { text = text, done = false })
	if frame then Refresh(true) end
	return true
end

-- Sacar el foco de los renglones antes de borrar, sin que eso borre otro renglón vacío.
local quiet = false
local function ReleaseRows()
	quiet = true
	for _, row in ipairs(rows) do
		if row.text:HasFocus() then row.text:ClearFocus() end
	end
	quiet = false
end

-- Dejar de escribir (al tocar fuera de un texto o al cerrar la ventana).
local function StopTyping()
	local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
	if focus and (focus.isPendientes) then focus:ClearFocus() end
end

-- Lo que quedó vacío al soltar el foco sin borrar se va también.
local function PurgeEmpty()
	for i = #db.items, 1, -1 do
		if Trim(db.items[i].text) == "" then table.remove(db.items, i) end
	end
end

local function RemoveItem(index)
	if not db.items[index] then return end
	ReleaseRows()
	table.remove(db.items, index)
	PurgeEmpty()
	Refresh()
end

local function ClearDone()
	ReleaseRows()
	local removed = 0
	for i = #db.items, 1, -1 do
		if db.items[i].done then
			table.remove(db.items, i)
			removed = removed + 1
		end
	end
	PurgeEmpty()
	Refresh()
	return removed
end

-- Arrastrar para cambiar el orden: la lista se reacomoda mientras movés el mouse.
local AUTOSCROLL_SPEED = 240 -- píxeles por segundo cerca de los bordes

local function MoveItem(from, to)
	local item = table.remove(db.items, from)
	table.insert(db.items, to, item)
end

local function StopDrag()
	if not dragging then return end
	dragging = nil
	frame.dragger:Hide()
	Refresh()
end

local function StartDrag(row)
	StopTyping() -- puede borrar un renglón vacío y correr los demás
	if not row.index then return end
	dragging = row.index
	frame.dragger:Show()
	Refresh()
end

local function DragUpdate(self, elapsed)
	if not dragging or not IsMouseButtonDown("LeftButton") then
		StopDrag()
		return
	end
	local scroll, content = frame.scroll, frame.content
	local _, y = GetCursorPosition()
	y = y / content:GetEffectiveScale()
	-- Cerca del borde de arriba o de abajo, la lista se desplaza sola.
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if top and bottom then
		local current, range = scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()
		if y > top - 12 and current > 0 then
			scroll:SetVerticalScroll(math.max(0, current - AUTOSCROLL_SPEED * elapsed))
		elseif y < bottom + 12 and current < range then
			scroll:SetVerticalScroll(math.min(range, current + AUTOSCROLL_SPEED * elapsed))
		end
	end
	local contentTop = content:GetTop()
	if not contentTop then return end
	local target = math.floor((contentTop - y) / ROW_HEIGHT) + 1
	target = math.max(1, math.min(#db.items, target))
	if target ~= dragging then
		MoveItem(dragging, target)
		dragging = target
		Refresh()
	end
end

local function Pending()
	local count = 0
	for _, item in ipairs(db.items) do
		if not item.done then count = count + 1 end
	end
	return count
end

-- Ventana ----------------------------------------------------------------------------------------

local function CreateRow()
	local row = CreateFrame("Frame", nil, frame.content)
	row:SetHeight(ROW_HEIGHT)

	-- Resaltado mientras se arrastra.
	local moving = row:CreateTexture(nil, "BACKGROUND")
	moving:SetAllPoints()
	moving:SetColorTexture(1, 0.82, 0, 0.18)
	moving:Hide()
	row.moving = moving

	-- Agarradera: tres rayitas para arrastrar.
	local grip = CreateFrame("Button", nil, row)
	grip:SetSize(16, ROW_HEIGHT)
	grip:SetPoint("LEFT", 0, 0)
	grip.bars = {}
	for i = 1, 3 do
		local bar = grip:CreateTexture(nil, "ARTWORK")
		bar:SetSize(10, 2)
		bar:SetPoint("CENTER", 0, (2 - i) * 4)
		bar:SetColorTexture(0.6, 0.6, 0.6, 1)
		grip.bars[i] = bar
	end
	local function TintGrip(r, g, b)
		for _, bar in ipairs(grip.bars) do bar:SetColorTexture(r, g, b, 1) end
	end
	grip:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then StartDrag(row) end
	end)
	grip:SetScript("OnMouseUp", StopDrag)
	grip:SetScript("OnEnter", function(self)
		TintGrip(1, 0.82, 0)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Arrastrá para cambiar el orden")
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", function()
		TintGrip(0.6, 0.6, 0.6)
		GameTooltip:Hide()
	end)
	row.grip = grip

	local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
	check:SetSize(24, 24)
	check:SetPoint("LEFT", grip, "RIGHT", 0, 0)
	check:SetScript("OnClick", function(self)
		local item = db.items[row.index]
		if not item then return end
		item.done = self:GetChecked() and true or false
		Refresh()
	end)
	row.check = check

	local delete = CreateFrame("Button", nil, row)
	delete:SetSize(18, 18)
	delete:SetPoint("RIGHT", -2, 0)
	delete:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
	delete:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Down")
	delete:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
	delete:SetScript("OnClick", function() RemoveItem(row.index) end)
	delete:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Borrar")
		GameTooltip:Show()
	end)
	delete:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row.delete = delete

	-- El texto se puede tocar y editar ahí mismo.
	local text = CreateFrame("EditBox", nil, row)
	text.isPendientes = true
	text:SetFontObject(ChatFontNormal)
	text:SetAutoFocus(false)
	text:SetMaxLetters(MAX_LETTERS)
	text:SetHeight(ROW_HEIGHT)
	text:SetTextInsets(4, 4, 0, 0)
	text:SetPoint("LEFT", check, "RIGHT", 2, 0)
	text:SetPoint("RIGHT", delete, "LEFT", -4, 0)
	local editing = text:CreateTexture(nil, "BACKGROUND")
	editing:SetAllPoints()
	editing:SetColorTexture(1, 1, 1, 0.08)
	editing:Hide()
	text:SetScript("OnTextChanged", function(self, userInput)
		local item = db.items[row.index]
		if userInput and item then item.text = self:GetText() end
	end)
	text:SetScript("OnEnterPressed", text.ClearFocus)
	text:SetScript("OnEscapePressed", text.ClearFocus)
	text:SetScript("OnEditFocusGained", function() editing:Show() end)
	text:SetScript("OnEditFocusLost", function(self)
		editing:Hide()
		local item = db.items[row.index]
		if not item then return end
		item.text = Trim(self:GetText())
		if item.text == "" and not quiet then
			RemoveItem(row.index)
		else
			self:SetText(item.text)
			self:SetCursorPosition(0)
		end
	end)
	row.text = text
	return row
end

Refresh = function(scrollToEnd)
	if not frame then return end
	local items = db.items
	local done = 0
	for i, item in ipairs(items) do
		local row = rows[i]
		if not row then
			row = CreateRow()
			rows[i] = row
		end
		row.index = i
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, -(i - 1) * ROW_HEIGHT)
		row:SetPoint("RIGHT", frame.content, "RIGHT", 0, 0)
		if row.text:GetText() ~= item.text then
			row.text:SetText(item.text)
			row.text:SetCursorPosition(0)
		end
		row.check:SetChecked(item.done)
		row.moving:SetShown(dragging == i)
		if item.done then
			done = done + 1
			row.text:SetTextColor(0.5, 0.5, 0.5)
		else
			row.text:SetTextColor(1, 1, 1)
		end
		row:Show()
	end
	for i = #items + 1, #rows do
		rows[i].index = nil
		rows[i]:Hide()
	end
	frame.content:SetHeight(math.max(1, #items * ROW_HEIGHT))
	frame.empty:SetShown(#items == 0)
	frame.counter:SetText(#items > 0 and format("%d de %d hechas", done, #items) or "")
	frame.clear:SetEnabled(done > 0)
	if scrollToEnd then
		frame.scroll:UpdateScrollChildRect()
		frame.scroll:SetVerticalScroll(frame.scroll:GetVerticalScrollRange())
	end
end

local function SavePosition()
	local point, _, relativePoint, x, y = frame:GetPoint()
	db.position = { point, relativePoint, x, y }
end

local function CreateWindow()
	frame = CreateFrame("Frame", "PendientesFrame", UIParent, "BackdropTemplate")
	frame:Hide()
	frame:SetSize(WIDTH, HEIGHT)
	local position = db.position
	if position then
		frame:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	else
		frame:SetPoint("CENTER")
	end
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition()
	end)
	-- Tocar fuera de un texto deja de escribir.
	frame:SetScript("OnMouseDown", StopTyping)
	frame:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		edgeSize = 32,
		insets = { left = 11, right = 12, top = 12, bottom = 11 },
	})
	frame:SetBackdropColor(0.06, 0.06, 0.08, 1)
	tinsert(UISpecialFrames, "PendientesFrame") -- se cierra con Esc

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	title:SetPoint("TOP", 0, -18)
	title:SetText("Pendientes")

	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -6, -6)

	-- Para agregar: escribir y Enter (o el botón).
	local add = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	add:SetSize(80, 22)
	add:SetPoint("TOPRIGHT", -18, -46)
	add:SetText("Agregar")
	frame.add = add

	local input = CreateFrame("EditBox", "PendientesInput", frame, "InputBoxTemplate")
	input.isPendientes = true
	input:SetAutoFocus(false)
	input:SetMaxLetters(MAX_LETTERS)
	input:SetHeight(22)
	input:SetPoint("TOPLEFT", 26, -46)
	input:SetPoint("RIGHT", add, "LEFT", -8, 0)
	local hint = input:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	hint:SetPoint("LEFT", 2, 0)
	hint:SetText("Escribí algo y apretá Enter")
	local function UpdateHint()
		hint:SetShown(input:GetText() == "" and not input:HasFocus())
	end
	input:SetScript("OnEnterPressed", function(self)
		if AddItem(self:GetText()) then
			self:SetText("") -- sigue el foco para escribir otro
		else
			self:ClearFocus()
		end
	end)
	input:SetScript("OnEscapePressed", input.ClearFocus)
	input:SetScript("OnTextChanged", UpdateHint)
	input:SetScript("OnEditFocusGained", UpdateHint)
	input:SetScript("OnEditFocusLost", UpdateHint)
	add:SetScript("OnClick", function()
		if AddItem(input:GetText()) then input:SetText("") end
	end)
	frame.input = input

	local scroll = CreateFrame("ScrollFrame", "PendientesScroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 18, -78)
	scroll:SetPoint("BOTTOMRIGHT", -38, 46)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 56, 1)
	scroll:SetScrollChild(content)
	frame.scroll, frame.content = scroll, content

	local empty = frame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	empty:SetPoint("CENTER", scroll, "CENTER", 0, 0)
	empty:SetWidth(WIDTH - 80)
	empty:SetText("No hay nada pendiente.\nEscribí arriba y apretá Enter.")
	frame.empty = empty

	local counter = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	counter:SetPoint("BOTTOMLEFT", 22, 22)
	frame.counter = counter

	local clear = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	clear:SetSize(120, 22)
	clear:SetPoint("BOTTOMRIGHT", -18, 16)
	clear:SetText("Borrar hechas")
	clear:SetScript("OnClick", ClearDone)
	frame.clear = clear

	local dragger = CreateFrame("Frame", nil, frame)
	dragger:Hide()
	dragger:SetScript("OnUpdate", DragUpdate)
	frame.dragger = dragger

	frame:SetScript("OnHide", function()
		StopTyping()
		StopDrag()
	end)
	Refresh()
end

function Pendientes_Toggle()
	if not db then return end
	if not frame then CreateWindow() end
	if frame:IsShown() then
		frame:Hide()
	else
		Refresh()
		frame:Show()
	end
end

-- Comandos y arranque ------------------------------------------------------------------------------

SLASH_PENDIENTES1 = "/pendientes"
SLASH_PENDIENTES2 = "/lista"
SlashCmdList.PENDIENTES = function(text)
	text = Trim(text)
	if text == "" then
		Pendientes_Toggle()
	elseif text:lower() == "ayuda" then
		Print("/lista abre o cierra la lista. /lista <texto> agrega algo sin abrirla.")
		Print("También le podés poner una tecla: Options > Keybindings > AddOns > Pendientes.")
	elseif AddItem(text) then
		Print("agregado: " .. text)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
		PendientesDB = PendientesDB or {}
		db = PendientesDB
		db.items = db.items or {}
	elseif event == "PLAYER_LOGIN" then
		if not db then
			PendientesDB = PendientesDB or {}
			db = PendientesDB
			db.items = db.items or {}
		end
		local pending = Pending()
		if pending > 0 then
			Print(format("tenés %d %s. /lista para verlos.", pending, pending == 1 and "pendiente" or "pendientes"))
		end
	end
end)
