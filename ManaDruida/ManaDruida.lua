-- Mana Druida: tu maná siempre a la vista con el druida, también en oso y gato,
-- y cuántos cambios de forma te alcanzan.
local ADDON_NAME = ...

local PREFIX = "|cffff7d0aMana Druida:|r "
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local POLL = 0.1 -- cada cuánto se relee el maná mientras se ve la barra (segundos)
local MIN_SCALE, MAX_SCALE = 0.5, 2.5
local START_X, START_Y = 0, -100 -- al principio: en el medio, un poco abajo de tu personaje
local WIDTH, HEIGHT = 130, 14
local EDGE = { 0.78, 0.66, 0.42, 1 }     -- borde dorado apagado, como los marcos clásicos
local EDGE_HOVER = { 0.95, 0.85, 0.6, 1 } -- con el mouse encima
local EDGE_DRAG = { 1, 0.82, 0, 1 }      -- mientras la arrastrás

local db, bar
local elapsedSincePoll = 0

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

local function Version()
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
	return get and get(ADDON_NAME, "Version") or ""
end

-- En el cliente moderno algunos valores vienen "secretos": se pueden mostrar, pero el addon no los puede
-- sumar ni comparar. En Forever tu maná actual viene así siempre, también fuera de combate.
local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value) and true or false
end

-- Costo en maná de un cambio de forma (lo que cuesta un powershift) ---------------------------------

local GetPowerCost = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
local ANIMAL_FORMS = { [768] = true, [5487] = true, [9634] = true } -- gato, oso, oso temible
local TOOLTIP_EVERY = 5 -- segundos entre lecturas del cartel de una misma forma
local knownCost = {}    -- último costo que se pudo leer de cada forma: sirve en combate si el juego lo esconde
local tooltipTime = {}
local scanner

local function Readable(value)
	return value ~= nil and not IsSecret(value)
end

-- Maná sin el que da el intelecto (para los costos en "% del maná base").
local function BaseMana()
	local maximum = UnitPowerMax("player", MANA)
	local intellect = UnitStat and select(2, UnitStat("player", 4))
	if not Readable(maximum) or not Readable(intellect) or maximum <= 0 then return nil end
	local fromIntellect = math.min(20, intellect) + 15 * math.max(0, intellect - 20)
	return math.max(1, maximum - fromIntellect)
end

local function FromPercent(percent)
	local base = BaseMana()
	if base and Readable(percent) and percent > 0 then return math.floor(base * percent / 100 + 0.5) end
	return nil
end

-- 1) Lo que dice el juego del hechizo.
local function ApiCost(spellID)
	if not GetPowerCost or not spellID then return nil end
	local ok, costs = pcall(GetPowerCost, spellID)
	if not ok or type(costs) ~= "table" then return nil end
	for _, entry in ipairs(costs) do
		if Readable(entry.type) and entry.type == MANA then
			if Readable(entry.cost) and entry.cost > 0 then return entry.cost end
			local cost = FromPercent(entry.costPercent)
			if cost then return cost end
		end
	end
	return nil
end

-- 2) Lo que dice el cartel del hechizo ("330 Mana" o "35% of base mana"). Solo fuera de combate.
local function TooltipCost(spellID, force)
	if not spellID or (InCombatLockdown and InCombatLockdown()) then return nil end
	local now = GetTime and GetTime() or 0
	if not force and tooltipTime[spellID] and now - tooltipTime[spellID] < TOOLTIP_EVERY then return nil end
	tooltipTime[spellID] = now
	if not scanner then
		scanner = CreateFrame("GameTooltip", "ManaDruidaScanTooltip", nil, "GameTooltipTemplate")
	end
	scanner:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
	scanner:ClearLines()
	scanner:SetSpellByID(spellID)
	local found
	for i = 1, scanner:NumLines() or 0 do
		for _, side in ipairs({ "Left", "Right" }) do
			local line = _G["ManaDruidaScanTooltipText" .. side .. i]
			local text = line and line:GetText()
			if not found and type(text) == "string" and Readable(text) then
				local amount = text:match("^([%d%.,]+) [Mm]ana") or text:match("^([%d%.,]+) de [Mm]an")
				amount = amount and tonumber((amount:gsub("[%.,]", "")))
				if amount and amount > 0 then
					found = amount
				else
					local percent = text:match("([%d%.]+)%% of base mana") or text:match("([%d%.]+)%% del man")
					found = percent and FromPercent(tonumber(percent))
				end
			end
		end
	end
	scanner:Hide()
	return found
end

local function FormCost(spellID)
	if not spellID then return nil end
	local cost = ApiCost(spellID) or TooltipCost(spellID)
	if cost then knownCost[spellID] = cost end
	return knownCost[spellID]
end

local function FormSpell(index)
	if not GetShapeshiftFormInfo or not index or index <= 0 then return nil end
	return (select(4, GetShapeshiftFormInfo(index)))
end

-- Transformado: lo que cuesta volver a entrar en esa forma. En forma normal: la más barata entre gato y oso.
local function ShiftCost()
	local form = GetShapeshiftForm and GetShapeshiftForm() or 0
	local cost = Readable(form) and FormCost(FormSpell(form))
	if cost then return cost end
	local animal, any
	for i = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms()) or 0 do
		local spellID = FormSpell(i)
		local formCost = FormCost(spellID)
		if formCost then
			if ANIMAL_FORMS[spellID] then animal = math.min(animal or formCost, formCost) end
			any = math.min(any or formCost, formCost)
		end
	end
	return animal or any
end

local function SpellName(spellID)
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
	if not name and GetSpellInfo then name = GetSpellInfo(spellID) end
	return name or tostring(spellID)
end

-- Cuentas con el maná escondido ----------------------------------------------------------------------
-- El addon no puede leer el maná, pero el juego sí puede pasarlo por una "curva" armada por el addon
-- (UnitPowerPercent) y mostrar el resultado. La curva va de la fracción de maná (0 a 1) a lo que queremos ver.

local CreateCurve = C_CurveUtil and C_CurveUtil.CreateCurve
local LINEAR = (Enum and Enum.LuaCurveType and Enum.LuaCurveType.Linear) or 0
local GAP = 0.00001 -- ancho de cada salto de la curva: mucho menos que 1 punto de maná
local curves, curvesKey, sparkCurve

local function NewCurve(points)
	local curve = CreateCurve()
	curve:SetType(LINEAR)
	for _, point in ipairs(points) do curve:AddPoint(point[1], point[2]) end
	return curve
end

-- Escalera: cuántos cambios entran en cada fracción del maná, y dos llaves de luz (alcanza / no alcanza).
local function CurvesFor(cost, maximum)
	local key = cost .. ":" .. maximum
	if curvesKey == key then return curves end
	local step = cost / maximum
	local gap = math.min(GAP, step / 4)
	local count = { { 0, 0 } }
	local k = 1
	while k * step <= 1 and k <= 99 do
		tinsert(count, { k * step - 2 * gap, k - 1 })
		tinsert(count, { k * step - gap, k })
		k = k + 1
	end
	tinsert(count, { 1, k - 1 })
	local enough, short
	if step <= 1 then
		enough = { { 0, 0 }, { step - 2 * gap, 0 }, { step - gap, 1 }, { 1, 1 } }
		short = { { 0, 1 }, { step - 2 * gap, 1 }, { step - gap, 0 }, { 1, 0 } }
	else
		enough, short = { { 0, 0 }, { 1, 0 } }, { { 0, 1 }, { 1, 1 } }
	end
	curves = { count = NewCurve(count), enough = NewCurve(enough), short = NewCurve(short) }
	curvesKey = key
	return curves
end

local function ManaThrough(curve)
	return UnitPowerPercent("player", MANA, false, curve)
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

local shiftsNote -- por qué no se ve el número de cambios (nil si se ve)

local function ShowText(current, maximum)
	if not IsSecret(current) and not IsSecret(maximum) then
		bar.text:SetText(format("%d / %d", current, maximum))
	elseif not pcall(bar.text.SetFormattedText, bar.text, "%d / %d", current, maximum)
		and not (AbbreviateNumbers and pcall(function() bar.text:SetText(AbbreviateNumbers(current)) end)) then
		bar.text:SetText("")
	end
end

local function HideShifts(note, mark)
	shiftsNote = note
	bar.shifts:SetText(mark or "")
	bar.shifts:SetTextColor(0.6, 0.6, 0.6)
	bar.shifts:SetAlpha(1)
	bar.zero:Hide()
	bar.mark:Hide()
end

local function PlaceMark(cost, maximum)
	bar.mark:ClearAllPoints()
	bar.mark:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * math.min(1, cost / maximum), 0)
	bar.mark:Show()
end

-- Maná a la vista: cuentas normales.
local function ReadableShifts(current, maximum, cost)
	local shifts = math.floor(current / cost)
	bar.shifts:SetText(tostring(shifts)) -- solo el número: cuántos cambios de forma te alcanzan
	if shifts > 0 then
		bar.shifts:SetTextColor(1, 0.82, 0)
	else
		bar.shifts:SetTextColor(1, 0.25, 0.25)
	end
	bar.shifts:SetAlpha(1)
	bar.zero:Hide()
end

-- Maná escondido (Forever): el juego hace la cuenta con las curvas y la muestra.
local function HiddenShifts(maximum, cost)
	if not CreateCurve or not UnitPowerPercent then
		return false, "el juego esconde tu maná y no deja hacer cuentas con él"
	end
	local ok, set = pcall(CurvesFor, cost, maximum)
	if not ok then return false, "no pude armar la cuenta: " .. tostring(set) end
	local okCount, count = pcall(ManaThrough, set.count)
	if not okCount then return false, "el juego no deja hacer la cuenta: " .. tostring(count) end
	if not pcall(bar.shifts.SetFormattedText, bar.shifts, "%d", count)
		and not (AbbreviateNumbers and pcall(function() bar.shifts:SetText(AbbreviateNumbers(count)) end)) then
		return false, "el juego no deja mostrar la cuenta"
	end
	bar.shifts:SetTextColor(1, 0.82, 0)
	-- Dorado si alcanza; si no alcanza, un 0 rojo encima.
	if pcall(function()
		bar.shifts:SetAlpha(ManaThrough(set.enough))
		bar.zero:SetAlpha(ManaThrough(set.short))
	end) then
		bar.zero:Show()
	else
		bar.shifts:SetAlpha(1)
		bar.zero:Hide()
	end
	return true
end

local function PlaceSpark(current, maximum)
	if not IsSecret(current) then
		local fill = maximum > 0 and current / maximum or 0
		bar.spark:SetAlpha(1)
		if fill > 0 and fill < 1 then
			bar.spark:ClearAllPoints()
			bar.spark:SetPoint("CENTER", bar, "LEFT", bar:GetWidth() * fill, 0)
			bar.spark:Show()
		else
			bar.spark:Hide()
		end
		return
	end
	-- Escondido: la punta va pegada al final del relleno, y se apaga con la barra llena o vacía.
	local ok = CreateCurve and UnitPowerPercent and pcall(function()
		sparkCurve = sparkCurve or NewCurve({ { 0, 0 }, { GAP, 1 }, { 1 - GAP, 1 }, { 1, 0 } })
		bar.spark:ClearAllPoints()
		bar.spark:SetPoint("CENTER", bar:GetStatusBarTexture(), "RIGHT", 0, 0)
		bar.spark:SetAlpha(ManaThrough(sparkCurve))
	end)
	if ok then bar.spark:Show() else bar.spark:Hide() end
end

local function Update()
	if not bar then return end
	if not ShouldShow() then
		bar:Hide()
		return
	end
	bar:Show()

	local current, maximum = UnitPower("player", MANA), UnitPowerMax("player", MANA)
	if IsSecret(maximum) then
		-- Sin el máximo no hay dónde marcar nada: solo la barra y el número.
		bar:SetMinMaxValues(0, maximum)
		bar:SetValue(current)
		ShowText(current, maximum)
		bar.spark:Hide()
		HideShifts("el juego esconde tu maná máximo")
		return
	end
	maximum = maximum or 0
	if not IsSecret(current) then current = current or 0 end
	bar:SetMinMaxValues(0, math.max(1, maximum))
	bar:SetValue(current)
	ShowText(current, maximum)
	PlaceSpark(current, maximum)

	local ok, cost = pcall(ShiftCost)
	if not ok then
		HideShifts("error: " .. tostring(cost), "?")
	elseif not cost then
		local forms = (GetNumShapeshiftForms and GetNumShapeshiftForms()) or 0
		if forms > 0 then
			HideShifts("no encontré cuánto cuesta cambiar de forma", "?")
		else
			HideShifts("todavía no tenés formas")
		end
	elseif maximum <= 0 then
		HideShifts("tu maná máximo es 0")
	elseif IsSecret(current) then
		local shown, why = HiddenShifts(maximum, cost)
		if shown then
			shiftsNote = nil
			PlaceMark(cost, maximum)
		else
			HideShifts(why, "?")
		end
	else
		shiftsNote = nil
		ReadableShifts(current, maximum, cost)
		PlaceMark(cost, maximum)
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

local function SetEdge(color)
	bar.edge:SetBackdropBorderColor(color[1], color[2], color[3], color[4])
end

local function CreateBar()
	bar = CreateFrame("StatusBar", "ManaDruidaBar", UIParent)
	bar:SetSize(WIDTH, HEIGHT)
	bar:SetFrameStrata("MEDIUM")
	bar:SetClampedToScreen(true)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	local color = PowerBarColor and PowerBarColor["MANA"]
	local r, g, b = 0, 0.55, 1
	if color then r, g, b = color.r, color.g, color.b end
	bar:SetStatusBarColor(r, g, b)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)

	-- Fondo: el mismo azul, bien oscuro, para que se vea cuánto falta.
	local background = bar:CreateTexture(nil, "BACKGROUND")
	background:SetAllPoints()
	background:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
	background:SetVertexColor(r * 0.18, g * 0.18, b * 0.25, 0.9)
	bar.background = background

	-- Un brillo suave arriba, como vidrio.
	local shine = bar:CreateTexture(nil, "OVERLAY")
	shine:SetColorTexture(1, 1, 1, 0.08)
	shine:SetPoint("TOPLEFT", 0, 0)
	shine:SetPoint("TOPRIGHT", 0, 0)
	shine:SetHeight(HEIGHT / 2)

	-- Borde fino y redondeado, apenas por fuera de la barra.
	local edge = CreateFrame("Frame", nil, bar, "BackdropTemplate")
	edge:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
	edge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -3)
	edge:SetFrameLevel((bar:GetFrameLevel() or 1) + 2)
	edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
	bar.edge = edge
	SetEdge(EDGE)

	-- Punta brillante donde termina el maná.
	local spark = bar:CreateTexture(nil, "OVERLAY")
	spark:SetColorTexture(1, 1, 1, 0.7)
	spark:SetBlendMode("ADD")
	spark:SetSize(2, HEIGHT)
	spark:Hide()
	bar.spark = spark

	-- Raya dorada: desde ahí te alcanza para un cambio de forma.
	local mark = bar:CreateTexture(nil, "OVERLAY")
	mark:SetColorTexture(1, 0.82, 0, 0.9)
	mark:SetSize(2, HEIGHT)
	mark:Hide()
	bar.mark = mark

	-- El texto va en el marco del borde, así nada lo tapa.
	local text = edge:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	text:SetPoint("CENTER", bar, "CENTER", 0, 0)
	bar.text = text

	local shifts = edge:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	shifts:SetPoint("LEFT", bar, "RIGHT", 7, 0)
	bar.shifts = shifts

	-- Con el maná escondido, el 0 rojo va aparte y el juego decide cuál de los dos se ve.
	local zero = edge:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	zero:SetPoint("LEFT", bar, "RIGHT", 7, 0)
	zero:SetText("0")
	zero:SetTextColor(1, 0.25, 0.25)
	zero:Hide()
	bar.zero = zero

	bar:SetMovable(true)
	bar:RegisterForDrag("LeftButton")
	bar:SetScript("OnDragStart", function(self)
		if db.locked then return end
		SetEdge(EDGE_DRAG)
		self:StartMoving()
	end)
	bar:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false) -- la posición la guarda el addon, no el juego
		SetEdge(EDGE)
		SavePosition()
	end)
	bar:SetScript("OnEnter", function(self)
		SetEdge(EDGE_HOVER)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Mana Druida")
		GameTooltip:AddLine("El número de la derecha: cuántos cambios de forma te alcanzan.", 1, 1, 1)
		GameTooltip:AddLine("Arrastrala para moverla.", 1, 1, 1)
		GameTooltip:AddLine("/mana fijar: dejarla quieta. /mana: más opciones.", 1, 1, 1)
		if shiftsNote then
			GameTooltip:AddLine("Sin número de cambios: " .. shiftsNote .. ". Probá /mana costo.", 1, 0.5, 0.5, true)
		end
		GameTooltip:Show()
	end)
	bar:SetScript("OnLeave", function()
		SetEdge(EDGE)
		GameTooltip:Hide()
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
	ApplyLock()
end

-- Comandos y arranque -------------------------------------------------------------------------------

local function Help()
	Print("tu maná siempre a la vista. El número a la derecha dice cuántos cambios de forma te alcanzan (en rojo, ninguno); la raya dorada marca lo que cuesta uno.")
	Print("Para moverla, arrastrala con el mouse.")
	Print("/mana fijar: dejarla quieta y que no reciba clics (otra vez para soltarla).")
	Print("/mana formas: mostrarla solo en oso y gato, o siempre.")
	Print("/mana tamaño 1.3: más grande o más chica (de 0.5 a 2.5).")
	Print("/mana reiniciar: volver al medio de la pantalla y al tamaño de siempre.")
	Print("/mana costo: cuánto cuesta cada forma, por si el número no aparece.")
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
	elseif command == "costo" or command == "costos" then
		local count = (GetNumShapeshiftForms and GetNumShapeshiftForms()) or 0
		Print(format("forma actual: %s. Formas que conozco: %d.", tostring(GetShapeshiftForm and GetShapeshiftForm() or 0), count))
		for i = 1, count do
			local spellID = FormSpell(i)
			local api, tooltip = ApiCost(spellID), TooltipCost(spellID, true)
			if api or tooltip then knownCost[spellID] = api or tooltip end
			Print(format("%d. %s (%s): juego %s, cartel %s.", i, SpellName(spellID), tostring(spellID),
				tostring(api or "-"), tostring(tooltip or "-")))
		end
		local okCost, cost = pcall(ShiftCost)
		if not okCost then
			Print("error al buscar el costo: " .. tostring(cost))
			cost = nil
		end
		Print(cost and format("cada cambio de forma cuesta %d de maná.", cost) or "no pude leer el costo de ninguna forma: pasale esto a quien te armó el addon.")
		local hidden = IsSecret(UnitPower("player", MANA))
		Print(format("tu maná: %s. Cuentas del juego (curvas): %s.",
			hidden and "escondido por el juego (en Forever es normal)" or "a la vista",
			(CreateCurve and UnitPowerPercent) and "sí" or "no"))
		Update()
		Print(shiftsNote and ("sin número de cambios: " .. shiftsNote .. ".") or "el número de cambios se está mostrando.")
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
			"PLAYER_UNGHOST", "SPELLS_CHANGED", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED",
			"PLAYER_TALENT_UPDATE" }) do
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
