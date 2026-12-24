-- Mana Druida: tu maná siempre a la vista con el druida, también en oso y gato,
-- y cuántos cambios de forma te alcanzan.
local ADDON_NAME = ...

local PREFIX = "|cffff7d0aMana Druida:|r "
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local POLL = 0.1 -- cada cuánto se relee el maná mientras se ve la barra (segundos)
local MIN_SCALE, MAX_SCALE = 0.5, 2.5
local START_X, START_Y = 0, -100 -- al principio: en el medio, un poco abajo de tu personaje

local db, bar
local elapsedSincePoll = 0

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

local function Version()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	return get and get(ADDON_NAME, "Version") or ""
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

-- Oso y gato usan furia y energía; las demás formas siguen con maná.
local function InAnimalForm()
	local powerType = UnitPowerType("player")
	return powerType ~= nil and not IsSecret(powerType) and powerType ~= MANA
end

local function ShouldShow()
	if UnitIsDeadOrGhost("player") then return false end
	if db.onlyForms then return InAnimalForm() end
	return true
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
	else
		bar:SetPoint("CENTER", UIParent, "CENTER", START_X, START_Y)
	end
	bar:SetScale(db.scale or 1)
end

local function SavePosition()
	local point, _, relativePoint, x, y = bar:GetPoint()
	db.position = { point, relativePoint, x, y }
end

-- Suelta se arrastra con el mouse; fija no recibe clics, así no estorba.
local function ApplyLock()
	bar:EnableMouse(not db.locked)
	if db.locked then bar:StopMovingOrSizing() end
end

-- Barra ---------------------------------------------------------------------------------------------

local function CreateBar()
	bar = CreateFrame("StatusBar", "ManaDruidaBar", UIParent, "BackdropTemplate")
	bar:SetSize(130, 14)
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
	mark:SetSize(2, 14)
	mark:Hide()
	bar.mark = mark

	local text = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	text:SetPoint("CENTER", 0, 0)
	bar.text = text

	local shifts = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	shifts:SetPoint("LEFT", bar, "RIGHT", 4, 0)
	bar.shifts = shifts

	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function(self)
		if db.locked then return end
		self:SetBackdropBorderColor(1, 0.82, 0, 1)
		self:StartMoving()
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false) -- la posición la guarda el addon, no el juego
		self:SetBackdropBorderColor(0, 0, 0, 1)
		SavePosition()
	end)
	bar:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Mana Druida")
		GameTooltip:AddLine("Arrastrala para moverla.", 1, 1, 1)
		GameTooltip:AddLine("/mana fijar: dejarla quieta. /mana: más opciones.", 1, 1, 1)
		GameTooltip:Show()
	end)
	bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
	bar:SetScript("OnUpdate", function(_, elapsed)
		elapsedSincePoll = elapsedSincePoll + elapsed
		if elapsedSincePoll >= POLL then
			elapsedSincePoll = 0
			Update()
		end
	end)
	bar:Hide()
	PlaceBar()
	ApplyLock()
end

-- Comandos y arranque -------------------------------------------------------------------------------

local function Help()
	Print("tu maná siempre a la vista. A la derecha, cuántos cambios de forma te alcanzan; la raya dorada marca lo que cuesta uno.")
	Print("Para moverla, arrastrala con el mouse.")
	Print("/mana fijar: dejarla quieta y que no reciba clics (otra vez para soltarla).")
	Print("/mana formas: mostrarla solo en oso y gato, o siempre.")
	Print("/mana tamaño 1.3: más grande o más chica (de 0.5 a 2.5).")
	Print("/mana reiniciar: volver al medio de la pantalla y al tamaño de siempre.")
end

SLASH_MANADRUIDA1 = "/mana"
SLASH_MANADRUIDA2 = "/manadruida"
SlashCmdList.MANADRUIDA = function(input)
	if not bar then
		Print("solo funciona con un druida.")
		return
	end
	local command, rest = strtrim(input or ""):lower():match("^(%S*)%s*(.-)$")
	if command == "fijar" or command == "mover" then
		db.locked = not db.locked
		ApplyLock()
		Print(db.locked and "barra fija: ya no se mueve ni recibe clics. /mana fijar para soltarla."
			or "barra suelta: arrastrala adonde quieras.")
	elseif command == "formas" then
		db.onlyForms = not db.onlyForms
		Update()
		Print(db.onlyForms and "la barra aparece solo en forma de oso o gato." or "la barra se ve siempre.")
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
		db.position, db.scale, db.locked = nil, nil, nil
		PlaceBar()
		ApplyLock()
		Update()
		Print("barra en el medio de la pantalla, con el tamaño de siempre.")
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
		-- La 1.0 guardaba un lugar junto al retrato; la 1.1 arranca en el medio de la pantalla.
		if not db.v11 then
			db.v11, db.position, db.welcomed = true, nil, nil
		end
		CreateBar()
		-- Cualquier cambio de forma, maná, muerte o talentos actualiza al instante; el resto lo cubre el repaso.
		for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORM", "UNIT_DISPLAYPOWER",
			"UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "PLAYER_DEAD", "PLAYER_ALIVE",
			"PLAYER_UNGHOST", "SPELLS_CHANGED" }) do
			pcall(self.RegisterEvent, self, name)
		end
		Print(format("%s lista. Arrastrá la barra para moverla; /mana para opciones.", Version()))
		Update()
		return
	end
	if (event == "UNIT_DISPLAYPOWER" or event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
		or event == "UNIT_MAXPOWER") and arg1 ~= "player" then
		return
	end
	Update()
end)
