-- Mana Druida: tu maná a la vista cuando sos oso o gato, y cuántos cambios de forma te alcanzan.
local ADDON_NAME = ...

local PREFIX = "|cffff7d0aMana Druida:|r "
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local POLL = 0.1 -- cada cuánto se relee el maná mientras se ve la barra (segundos)
local MIN_SCALE, MAX_SCALE = 0.5, 2.5
local FOREVER = WOW_PROJECT_ID ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE -- Forever usa el cliente moderno

local db, bar
local unlocked = false
local elapsedSincePoll = 0

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- En el cliente moderno algunos valores pueden venir "secretos" en combate: se pueden mostrar en la barra,
-- pero no sumar ni comparar.
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- Costo en maná de volver a entrar en la forma actual (lo que cuesta un powershift).
local GetPowerCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
local function ShiftCost()
	local form = GetShapeshiftForm and GetShapeshiftForm() or 0
	if not form or form == 0 or not GetShapeshiftFormInfo or not GetPowerCost then return nil end
	local spellID = select(4, GetShapeshiftFormInfo(form))
	if not spellID then return nil end
	local costs = GetPowerCost(spellID)
	if type(costs) ~= "table" then return nil end
	for _, cost in ipairs(costs) do
		if cost.type == MANA and not IsSecret(cost.cost) and (cost.cost or 0) > 0 then
			return cost.cost
		end
	end
	return nil
end

-- Oso y gato usan furia y energía; viaje, acuática y lechúcico siguen con maná y ya se ve en el retrato.
local function InAnimalForm()
	local powerType = UnitPowerType("player")
	return powerType ~= nil and not IsSecret(powerType) and powerType ~= MANA
end

local function ShouldShow()
	if unlocked then return true end
	if UnitIsDeadOrGhost("player") then return false end
	return InAnimalForm()
end

local function Update()
	if not bar then return end
	if not ShouldShow() then
		bar:Hide()
		return
	end
	bar:Show()

	local current, maximum = UnitPower("player", MANA), UnitPowerMax("player", MANA)
	if IsSecret(current) or IsSecret(maximum) then
		-- Solo la barra; el número y los cambios vuelven cuando el juego los deja leer.
		bar:SetMinMaxValues(0, maximum)
		bar:SetValue(current)
		bar.text:SetText("")
		bar.shifts:SetText("")
		bar.mark:Hide()
		return
	end
	maximum = maximum or 0
	current = current or 0
	bar:SetMinMaxValues(0, math.max(1, maximum))
	bar:SetValue(current)
	bar.text:SetText(format("%d / %d", current, maximum))

	local cost = ShiftCost()
	if cost and maximum > 0 then
		local shifts = math.floor(current / cost)
		bar.shifts:SetText(format("%d %s", shifts, shifts == 1 and "cambio" or "cambios"))
		if shifts > 0 then
			bar.shifts:SetTextColor(1, 0.82, 0)
		else
			bar.shifts:SetTextColor(1, 0.25, 0.25)
		end
		bar.mark:ClearAllPoints()
		bar.mark:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * math.min(1, cost / maximum), 0)
		bar.mark:Show()
	else
		bar.shifts:SetText("")
		bar.mark:Hide()
	end
end

-- Posición -----------------------------------------------------------------------------------------

local function PlaceBar()
	bar:ClearAllPoints()
	local position = db.position
	if position then
		bar:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	elseif PlayerFrame and FOREVER then
		-- Debajo del retrato, para no tapar los puntos de combo que el juego pone ahí abajo.
		bar:SetPoint("TOP", PlayerFrame, "BOTTOM", 30, -2)
	elseif PlayerFrame then
		-- Justo debajo de la barra de furia o energía del retrato.
		bar:SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", 100, -67)
	else
		bar:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
	end
	bar:SetScale(db.scale or 1)
end

local function SavePosition()
	local point, _, relativePoint, x, y = bar:GetPoint()
	db.position = { point, relativePoint, x, y }
end

local function SetUnlocked(value)
	unlocked = value
	bar:EnableMouse(value)
	bar.hint:SetShown(value)
	if value then
		bar:SetBackdropBorderColor(1, 0.82, 0, 1)
	else
		bar:SetBackdropBorderColor(0, 0, 0, 1)
		bar:StopMovingOrSizing()
	end
	Update()
end

-- Barra ---------------------------------------------------------------------------------------------

local function CreateBar()
	bar = CreateFrame("StatusBar", "ManaDruidaBar", UIParent, "BackdropTemplate")
	bar:SetSize(FOREVER and 118 or 104, 12)
	bar:SetFrameStrata("MEDIUM")
	bar:SetClampedToScreen(true)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	local color = PowerBarColor and PowerBarColor["MANA"]
	if color then
		bar:SetStatusBarColor(color.r, color.g, color.b)
	else
		bar:SetStatusBarColor(0, 0, 1)
	end
	bar:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8x8",
		edgeFile = "Interface\\Buttons\\WHITE8x8",
		edgeSize = 1,
		insets = { left = 0, right = 0, top = 0, bottom = 0 },
	})
	bar:SetBackdropColor(0, 0, 0, 0.65)
	bar:SetBackdropBorderColor(0, 0, 0, 1)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)

	-- Raya dorada: desde ahí te alcanza para un cambio de forma.
	local mark = bar:CreateTexture(nil, "OVERLAY")
	mark:SetColorTexture(1, 0.82, 0, 0.9)
	mark:SetSize(2, 12)
	mark:Hide()
	bar.mark = mark

	local text = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	text:SetPoint("CENTER", 0, 0)
	bar.text = text

	local shifts = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	shifts:SetPoint("LEFT", bar, "RIGHT", 4, 0)
	bar.shifts = shifts

	local hint = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hint:SetPoint("BOTTOM", bar, "TOP", 0, 3)
	hint:SetText("Arrastrame. /mana mover para fijarla.")
	hint:Hide()
	bar.hint = hint

	-- Fija no recibe clics, así no estorba; con /mana mover se puede arrastrar.
	bar:EnableMouse(false)
	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function(self)
		if unlocked then self:StartMoving() end
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false) -- la posición la guarda el addon, no el juego
		SavePosition()
	end)
	bar:SetScript("OnUpdate", function(_, elapsed)
		elapsedSincePoll = elapsedSincePoll + elapsed
		if elapsedSincePoll >= POLL then
			elapsedSincePoll = 0
			Update()
		end
	end)
	bar:Hide()
	PlaceBar()
end

-- Comandos y arranque -------------------------------------------------------------------------------

local function Help()
	Print("tu maná aparece solo en forma de oso o gato. A la derecha, cuántos cambios de forma te alcanzan; la raya dorada marca lo que cuesta uno.")
	Print("/mana mover: desbloquear para arrastrarla (otra vez para fijarla).")
	Print("/mana tamaño 1.3: más grande o más chica (de 0.5 a 2.5).")
	Print("/mana reiniciar: volver al lugar y tamaño de siempre.")
end

SLASH_MANADRUIDA1 = "/mana"
SLASH_MANADRUIDA2 = "/manadruida"
SlashCmdList.MANADRUIDA = function(input)
	if not bar then
		Print("solo funciona con un druida.")
		return
	end
	local command, rest = strtrim(input or ""):lower():match("^(%S*)%s*(.-)$")
	if command == "mover" then
		SetUnlocked(not unlocked)
		Print(unlocked and "barra desbloqueada: arrastrala adonde quieras." or "barra fija.")
	elseif command == "tamaño" or command == "tamano" or command == "escala" then
		local scale = tonumber((rest:gsub(",", ".")))
		if not scale or scale < MIN_SCALE or scale > MAX_SCALE then
			Print(format("poné un tamaño entre %.1f y %.1f, por ejemplo: /mana tamaño 1.3", MIN_SCALE, MAX_SCALE))
			return
		end
		db.scale = scale
		PlaceBar()
		Update()
		Print(format("tamaño %.1f.", scale))
	elseif command == "reiniciar" or command == "reset" then
		db.position, db.scale = nil, nil
		PlaceBar()
		Update()
		Print("barra en su lugar y tamaño de siempre.")
	else
		Help()
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == ADDON_NAME then
			ManaDruidaDB = ManaDruidaDB or {}
			db = ManaDruidaDB
		end
		return
	end
	if event == "PLAYER_LOGIN" then
		local _, class = UnitClass("player")
		if class ~= "DRUID" then return end
		db = db or ManaDruidaDB or {}
		ManaDruidaDB = db
		CreateBar()
		-- Cualquier cambio de forma, maná, muerte o talentos actualiza al instante; el resto lo cubre el repaso.
		for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORM", "UNIT_DISPLAYPOWER",
			"UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "PLAYER_DEAD", "PLAYER_ALIVE",
			"PLAYER_UNGHOST", "SPELLS_CHANGED" }) do
			pcall(self.RegisterEvent, self, name)
		end
		if not db.welcomed then
			db.welcomed = true
			Print("en oso o gato vas a ver tu maná. /mana para moverla o agrandarla.")
		end
		Update()
		return
	end
	if (event == "UNIT_DISPLAYPOWER" or event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
		or event == "UNIT_MAXPOWER") and arg1 ~= "player" then
		return
	end
	Update()
end)
