-- Gráficos al Máximo: pone WoW Forever al máximo que acepta tu placa de video, mide los FPS
-- y, si no llegan al objetivo, baja de a una las opciones más pesadas. Solo se queda con los
-- cambios que de verdad suben los FPS; si sobra placa, sube la escala de render.
local ADDON_NAME = ...

local PREFIX = "|cff33ccffGráficos al Máximo:|r "
local GetCVarValue = (C_CVar and C_CVar.GetCVar) or GetCVar
local SetCVarValue = (C_CVar and C_CVar.SetCVar) or SetCVar

local SETTLE_FIRST = 5   -- segundos de espera tras poner todo al máximo (el juego prepara sombreadores)
local SETTLE = 3         -- segundos de espera tras cada cambio
local MEASURE = 6        -- segundos que dura cada medición
local GAIN = 1.04        -- un cambio se queda solo si sube los FPS al menos un 4 %
local MARGIN = 0.95      -- alcanza con el 95 % del objetivo (los topes de FPS rondan el número justo)
local UPSCALE_ROOM = 1.3 -- sobra placa si pasa el objetivo por un 30 %
local MAX_MISSES = 4     -- tras 4 bajadas seguidas que no sirven, deja de probar
local UPSCALES = { 1.25, 1.5 }
local DEFAULT_TARGET = 60

local db
local desired = {} -- lo que puso el addon; se repite por si el juego lo pisa al cambiar la calidad general
local run          -- ajuste en curso

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

local function Round(x)
	return math.floor((x or 0) + 0.5)
end

local function Pack(...)
	return { n = select("#", ...), ... }
end

-- Variables del juego -------------------------------------------------------------------------

local function Get(cvar)
	local ok, value = pcall(GetCVarValue, cvar)
	if ok then return value end
end

local function Exists(cvar)
	return Get(cvar) ~= nil
end

local function Num(cvar)
	return tonumber(Get(cvar))
end

local function Same(a, b)
	local x, y = tonumber(a), tonumber(b)
	if x and y then return math.abs(x - y) < 0.0001 end
	return tostring(a) == tostring(b)
end

local function Set(cvar, value)
	if not Exists(cvar) then return false end
	value = tostring(value)
	if not Same(Get(cvar), value) then pcall(SetCVarValue, cvar, value) end
	desired[cvar] = value
	return true
end

local function ReapplyDesired()
	for cvar, value in pairs(desired) do
		if not Same(Get(cvar), value) then pcall(SetCVarValue, cvar, value) end
	end
end

-- Lo que acepta la placa, según el propio juego ------------------------------------------------

local function Feature(name)
	local f = C_VideoOptions and C_VideoOptions[name]
	if not f then return false end
	local ok, value = pcall(f)
	return ok and value and true or false
end

local function Allowed(err)
	return err == nil or err == 0 or err == false
end

-- Opciones de calidad (las que también tienen versión para bandas).
local function QualityOK(cvar, value, raid)
	if not IsGraphicsSettingValueSupported then return true end
	local ok, err = pcall(IsGraphicsSettingValueSupported, cvar, value, raid and true or false)
	return not ok or Allowed(err)
end

-- El resto de las opciones gráficas.
local function CVarOK(cvar, value)
	if not IsGraphicsCVarValueSupported then return true end
	local ok, err = pcall(IsGraphicsCVarValueSupported, cvar, value)
	return not ok or Allowed(err)
end

local function Best(top, ok)
	for value = top, 0, -1 do
		if ok(value) then return value end
	end
end

local function GpuName()
	if C_VideoOptions and C_VideoOptions.GetGxAdapterInfo then
		local ok, list = pcall(C_VideoOptions.GetGxAdapterInfo)
		if ok and type(list) == "table" then
			local chosen = Get("gxAdapter")
			for _, adapter in ipairs(list) do
				if chosen and chosen ~= "" and adapter.name == chosen then return adapter.name end
			end
			for _, adapter in ipairs(list) do
				if adapter.name and not adapter.isLowPower then return adapter.name end
			end
			if list[1] and list[1].name then return list[1].name end
		end
	end
	return "tu placa de video"
end

-- Multimuestreo: el juego da ternas (calidad, muestras, cobertura).
local function MSAAOptions()
	local list = {}
	if not MultiSampleAntiAliasingSupported then return list end
	local r = Pack(pcall(MultiSampleAntiAliasingSupported))
	if not r[1] then return list end
	for i = 2, r.n, 3 do
		local value = tonumber((strsplit(",", tostring(r[i]))))
		local samples = tonumber(r[i + 1])
		if value and value > 0 and samples then list[#list + 1] = { value = value, samples = samples } end
	end
	table.sort(list, function(a, b) return a.samples < b.samples end)
	return list
end

local function BestMSAA(maxSamples)
	local best
	for _, option in ipairs(MSAAOptions()) do
		if not maxSamples or option.samples <= maxSamples then best = option end
	end
	return best
end

local function BestImageAA()
	if not AntiAliasingSupported then return 2 end
	local ok, _, cmaa, cmaa2 = pcall(AntiAliasingSupported)
	if ok and cmaa2 then return 4 end
	if ok and cmaa then return 3 end
	return 2
end

-- "instaladas", "descargables" o nada.
local function HDTextures()
	local available = (C_VideoOptions and C_VideoOptions.AreHighResTexturesAvailable) or AreHighResTexturesAvailable
	local installed = C_BattleNet and C_BattleNet.AreHighResTexturesInstalled
	if not available or not installed or not Exists("useHighResTextures") then return nil end
	local okA, isAvailable = pcall(available)
	if not (okA and isAvailable) then return nil end
	local okI, isInstalled = pcall(installed)
	if okI and isInstalled then return "instaladas" end
	return "descargables"
end

-- Opciones ------------------------------------------------------------------------------------

-- Los niveles se llaman como en el menú (Low, Fair, Good, High, Ultra...).
local QUALITY = {
	{ key = "ShadowQuality", max = 5, name = "Sombras", en = "Shadow Quality",
		labels = { "Baja", "Regular", "Buena", "Alta", "Ultra", "Ultra alta" } },
	{ key = "LiquidDetail", max = 3, name = "Detalle del agua", en = "Liquid Detail",
		labels = { "Baja", "Regular", "Buena", "Alta" } },
	{ key = "PBRLiquidDetail", max = 2, feature = "IsPBRWaterSupported", name = "Agua PBR", en = "PBR Liquid Detail",
		labels = { "Baja", "Alta", "Ultra" } },
	{ key = "ParticleDensity", name = "Densidad de partículas", en = "Particle Density" },
	{ key = "SSAO", max = 4, name = "Oclusión ambiental", en = "SSAO",
		labels = { "Apagada", "Baja", "Buena", "Alta", "Ultra" } },
	{ key = "DepthEffects", max = 3, name = "Efectos de profundidad", en = "Depth Effects",
		labels = { "Apagados", "Bajos", "Buenos", "Altos" } },
	{ key = "ComputeEffects", max = 4, name = "Efectos de cómputo", en = "Compute Effects",
		labels = { "Bajos", "Regulares", "Buenos", "Altos", "Ultra" } },
	{ key = "OutlineMode", max = 2, feature = "IsOutlineModeSupported", name = "Contornos", en = "Outline Mode",
		labels = { "Apagados", "Buenos", "Altos" } },
	{ key = "TextureResolution", max = 2, name = "Texturas", en = "Texture Resolution",
		labels = { "Baja", "Regular", "Alta" } },
	{ key = "SpellDensity", max = 2, feature = "IsSpellVisualDensitySystemSupported", name = "Efectos de hechizos",
		en = "Spell Density", labels = { "Mínimos", "Reducidos", "Todos" } },
	{ key = "ProjectedTextures", max = 1, name = "Texturas proyectadas", en = "Projected Textures",
		labels = { "Apagadas", "Encendidas" } },
	{ key = "LightMode", max = 3, feature = "IsSecondaryLightingSupported", name = "Iluminación secundaria",
		en = "Secondary Lighting", labels = { "Regular", "Buena", "Alta", "Ultra" } },
	{ key = "ViewDistance", max = 9, name = "Distancia de visión", en = "View Distance" },
	{ key = "EnvironmentDetail", max = 9, name = "Detalle del entorno", en = "Environment Detail" },
	{ key = "GroundClutter", max = 9, name = "Vegetación del suelo", en = "Ground Clutter" },
}

local EXTRA = {
	{ cvar = "shadowrt", name = "Sombras con trazado de rayos", en = "Ray Traced Shadows",
		labels = { "Apagadas", "Regulares", "Buenas", "Altas" } },
	{ cvar = "textureFilteringMode", name = "Filtrado de texturas", en = "Texture Filtering",
		labels = { "Bilineal", "Trilineal", "2x", "4x", "8x", "16x" } },
	{ cvar = "ffxAntiAliasingMode", name = "Suavizado de imagen", en = "Image-Based Techniques",
		labels = { "Ninguno", "FXAA bajo", "FXAA alto", "CMAA", "CMAA 2" } },
	{ cvar = "MSAAQuality", name = "Multimuestreo (MSAA)", en = "Multisample" },
	{ cvar = "msaaAlphaTest", name = "MSAA en follaje", en = "Multisample Alpha Test", labels = { "No", "Sí" } },
	{ cvar = "vrsValar", name = "Sombreado variable", en = "Variable Rate Shading",
		labels = { "Apagado", "Estándar", "Agresivo" } },
	{ cvar = "physicsLevel", name = "Física del entorno", en = "Physics Interaction",
		labels = { "Nada", "Solo tu personaje", "Personajes y PNJ" } },
	{ cvar = "RenderScale", name = "Escala de render", en = "Render Scale" },
	{ cvar = "useHighResTextures", name = "Texturas HD", en = "HD Textures", labels = { "No", "Sí" } },
}

local INFO, ALL = {}, { "graphicsQuality", "raidGraphicsQuality" }
for _, q in ipairs(QUALITY) do
	q.cvar, q.raid = "graphics" .. q.key, "raidGraphics" .. q.key
	INFO[q.cvar], INFO[q.raid] = q, q
	ALL[#ALL + 1] = q.cvar
	ALL[#ALL + 1] = q.raid
end
for _, e in ipairs(EXTRA) do
	INFO[e.cvar] = e
	ALL[#ALL + 1] = e.cvar
end

-- Densidad de partículas: con iluminación secundaria va de Baja (0) a Ultra (4); sin ella, de Apagada (0) a Ultra (5).
local function QualityMax(q)
	if q.key == "ParticleDensity" then
		if Feature("IsSecondaryLightingSupported") then
			q.labels = { "Baja", "Regular", "Buena", "Alta", "Ultra" }
			return 4
		end
		q.labels = { "Apagada", "Baja", "Regular", "Buena", "Alta", "Ultra" }
		return 5
	end
	return q.max
end

local function Label(cvar, value)
	local v = tonumber(value)
	if cvar == "MSAAQuality" then
		if not v or v == 0 then return "Apagado" end
		for _, option in ipairs(MSAAOptions()) do
			if option.value == v then return option.samples .. "x" end
		end
		return tostring(value)
	elseif cvar == "RenderScale" then
		return format("%d %%", Round((v or 1) * 100))
	end
	local info = INFO[cvar]
	if info and info.labels and v and info.labels[v + 1] then return info.labels[v + 1] end
	if info and info.max == 9 and v then return (v + 1) .. "/10" end
	return tostring(value)
end

local function NameOf(cvar)
	local info = INFO[cvar]
	return info and info.name or cvar
end

-- Poner todo al máximo -------------------------------------------------------------------------

local function SaveBackup()
	if db.backup then return end
	local backup = {}
	for _, cvar in ipairs(ALL) do
		local value = Get(cvar)
		if value ~= nil then backup[cvar] = value end
	end
	db.backup = backup
end

local function ApplyMax()
	wipe(desired)
	SaveBackup()
	local notes = {}
	-- Primero la calidad general y después cada opción, así el preajuste no pisa lo que sigue.
	Set("graphicsQuality", 9)
	for _, q in ipairs(QUALITY) do
		if (not q.feature or Feature(q.feature)) and Exists(q.cvar) then
			local value = Best(QualityMax(q), function(v) return QualityOK(q.cvar, v, false) end)
			if value then Set(q.cvar, value) end
		end
	end
	local filtering = Best(5, function(v) return CVarOK("textureFilteringMode", v) end)
	if filtering then Set("textureFilteringMode", filtering) end
	if Exists("shadowrt") then
		local rt
		if not db.noRT then
			for v = 3, 1, -1 do
				if CVarOK("shadowrt", v) then rt = v break end
			end
		end
		if rt then
			Set("shadowrt", rt)
		else
			Set("shadowrt", 0)
			notes.noRT = not db.noRT
		end
	end
	if Exists("vrsValar") and CVarOK("vrsValar", 0) then Set("vrsValar", 0) end
	if Exists("physicsLevel") then Set("physicsLevel", 2) end
	Set("ffxAntiAliasingMode", BestImageAA())
	local msaa = BestMSAA()
	if msaa then
		Set("MSAAQuality", msaa.value)
		if Exists("msaaAlphaTest") and CVarOK("msaaAlphaTest", 1) then Set("msaaAlphaTest", 1) end
	end
	if (Num("RenderScale") or 1) < 1 then Set("RenderScale", 1) end
	notes.hd = HDTextures()
	if notes.hd == "instaladas" then
		notes.hdRestart = not Same(Get("useHighResTextures"), 1) and C_BattleNet.CanToggleHighResTexturesWithoutClientReload
			and not C_BattleNet.CanToggleHighResTexturesWithoutClientReload()
		Set("useHighResTextures", 1)
	end
	return notes
end

-- Las bandas y campos de batalla usan su propia copia de la calidad: queda igual que la normal.
local function CopyToRaid()
	if Exists("raidGraphicsQuality") and Exists("graphicsQuality") then Set("raidGraphicsQuality", Get("graphicsQuality")) end
	for _, q in ipairs(QUALITY) do
		local value = Exists(q.raid) and Num(q.cvar)
		if value then
			while value > 0 and not QualityOK(q.raid, value, true) do value = value - 1 end
			Set(q.raid, value)
		end
	end
end

-- Medir los FPS ----------------------------------------------------------------------------

local meter = CreateFrame("Frame")
meter:Hide()
local m = {}

local function Measure(settle, callback)
	m.phase, m.t, m.frames, m.settle, m.callback = "settle", 0, 0, settle, callback
	meter:Show()
end

meter:SetScript("OnUpdate", function(self, elapsed)
	m.t = m.t + elapsed
	if m.phase == "settle" then
		if m.t >= m.settle then
			ReapplyDesired()
			m.phase, m.t, m.frames = "measure", 0, 0
		end
	else
		m.frames = m.frames + 1
		if m.t >= MEASURE then
			self:Hide()
			local callback = m.callback
			m.callback = nil
			if callback then callback(m.frames / m.t) end
		end
	end
end)

local function Threshold()
	local target = db.target or DEFAULT_TARGET
	if Get("useMaxFPS") == "1" then
		local cap = Num("maxFPS")
		if cap and cap > 0 and cap < target then target = cap end
	end
	return target * MARGIN, target
end

-- Con la ventana del juego atrás, los FPS quedan clavados en el tope de fondo.
local function LooksBackground(fps)
	if Get("useMaxFPSBk") ~= "1" then return false end
	local cap = Num("maxFPSBk")
	return cap and cap > 0 and math.abs(fps - cap) <= 1.5 and fps < (Threshold())
end

local function MeasureRun(settle, callback)
	local retries = 0
	local function Done(fps)
		if not run then return end
		if LooksBackground(fps) and retries < 3 then
			retries = retries + 1
			Print("Parece que el juego quedó en segundo plano (los FPS están en el tope de fondo). Dejá la ventana del juego al frente; vuelvo a medir.")
			Measure(settle, Done)
			return
		end
		callback(fps)
	end
	Measure(settle, Done)
end

local function InCombat()
	return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))
end

local function Pause(reason)
	if not run or run.paused or not meter:IsShown() then return end
	meter:Hide()
	run.paused = reason
	Print("En pausa por " .. reason .. "; sigo cuando termine.")
end

local function Resume()
	if not run or not run.paused or InCombat() then return end
	run.paused = nil
	Measure(SETTLE, m.callback)
	Print("Retomo la medición.")
end

-- Ajuste ------------------------------------------------------------------------------------------

local Finish, NextStep

-- Bajar una opción hasta un valor, si está más alta.
local function Lower(cvar, to)
	return function()
		local current = Num(cvar)
		if not current or current <= to then return nil end
		return { cvar = cvar, from = current, to = to }
	end
end

local function LowerMSAA(maxSamples)
	return function()
		local current = Num("MSAAQuality")
		if not current or current == 0 then return nil end
		local option = maxSamples > 0 and BestMSAA(maxSamples)
		local to = option and option.value or 0
		if to >= current then return nil end
		return { cvar = "MSAAQuality", from = current, to = to }
	end
end

local function LowerParticles()
	local current = Num("graphicsParticleDensity")
	local top = QualityMax(INFO.graphicsParticleDensity)
	if not current or current < top then return nil end
	return { cvar = "graphicsParticleDensity", from = current, to = top - 1 }
end

-- De lo que más FPS cuesta a lo que menos.
local LADDER = {
	Lower("shadowrt", 1),
	Lower("graphicsLightMode", 2),
	LowerMSAA(4),
	Lower("shadowrt", 0),
	Lower("graphicsLightMode", 1),
	LowerMSAA(0),
	Lower("graphicsShadowQuality", 4),
	Lower("graphicsSSAO", 3),
	Lower("graphicsComputeEffects", 3),
	Lower("graphicsViewDistance", 7),
	Lower("graphicsShadowQuality", 3),
	Lower("graphicsLightMode", 0),
	Lower("graphicsSSAO", 2),
	Lower("graphicsDepthEffects", 2),
	Lower("graphicsEnvironmentDetail", 7),
	Lower("graphicsGroundClutter", 6),
	Lower("graphicsViewDistance", 5),
	LowerParticles,
	Lower("graphicsPBRLiquidDetail", 1),
	Lower("graphicsComputeEffects", 2),
	Lower("graphicsShadowQuality", 2),
}

local function Remember(cvar, from)
	if run.start[cvar] == nil then
		run.start[cvar] = from
		run.order[#run.order + 1] = cvar
	end
end

NextStep = function()
	run.step = run.step + 1
	local prepare = LADDER[run.step]
	if not prepare then return Finish() end
	local change = prepare()
	if not change then return NextStep() end
	Set(change.cvar, change.to)
	local threshold = Threshold()
	MeasureRun(SETTLE, function(fps)
		local what = format("%s %s → %s", NameOf(change.cvar), Label(change.cvar, change.from), Label(change.cvar, change.to))
		if fps < run.fps * GAIN then
			Set(change.cvar, change.from)
			run.misses = run.misses + 1
			Print(format("  %s: %d FPS, no ayuda. Lo dejo como estaba.", what, Round(fps)))
			-- Si lo más pesado no cambia nada, lo liviano tampoco: no vale la pena seguir probando.
			if run.misses >= MAX_MISSES then return Finish() end
		else
			Remember(change.cvar, change.from)
			run.fps, run.misses = fps, 0
			Print(format("  %s: %d FPS.", what, Round(fps)))
		end
		if run.fps >= threshold then Finish() else NextStep() end
	end)
end

local function TryUpscale(i)
	local threshold = Threshold()
	local scale = UPSCALES[i]
	local maxScale
	if GetMaxRenderScale then
		local ok, value = pcall(GetMaxRenderScale)
		maxScale = ok and tonumber(value) or nil
	end
	local height
	if GetPhysicalScreenSize then
		local ok, _, h = pcall(GetPhysicalScreenSize)
		height = ok and tonumber(h) or nil
	end
	if not scale or not Exists("RenderScale") or run.fps < threshold * UPSCALE_ROOM
		or (height and height > 1440) or (maxScale and scale > maxScale + 0.001) then
		return Finish()
	end
	local from = Get("RenderScale")
	Set("RenderScale", scale)
	MeasureRun(SETTLE, function(fps)
		if fps >= threshold then
			Remember("RenderScale", from)
			run.fps = fps
			Print(format("  Te sobra placa: escala de render %s → %d FPS. Queda así.", Label("RenderScale", scale), Round(fps)))
			TryUpscale(i + 1)
		else
			Set("RenderScale", from)
			Print(format("  Escala de render %s: %d FPS, no llega. Vuelve a %s.", Label("RenderScale", scale), Round(fps),
				Label("RenderScale", from)))
			Finish()
		end
	end)
end

Finish = function(stopped)
	meter:Hide()
	if not run then return end
	CopyToRaid()
	local threshold, target = Threshold()
	local changes = {}
	for _, cvar in ipairs(run.order) do
		if not Same(run.start[cvar], Get(cvar)) then
			changes[#changes + 1] = format("%s %s → %s", NameOf(cvar), Label(cvar, run.start[cvar]), Label(cvar, Get(cvar)))
		end
	end
	local fps = run.fps
	db.done = true
	db.last = { fps = fps and Round(fps), target = target, gpu = GpuName(), changes = changes, stopped = stopped and true or nil }
	run = nil
	if stopped then
		Print("Corté el ajuste. Quedan los valores que tenía en este momento.")
	elseif fps and fps >= threshold then
		Print(format("Listo: %d FPS (objetivo %d).", Round(fps), target))
	elseif #changes == 0 then
		Print(format("Listo: %d FPS. Bajar gráficos no subió los FPS: acá manda el procesador o el lugar (ciudades, mucha gente), no la placa. Dejé todo al máximo.", Round(fps)))
	else
		Print(format("Listo: %d FPS. Bajé todo lo que ayudaba y no llega a %d; el resto lo frena el procesador o el lugar.", Round(fps), target))
	end
	if #changes > 0 then
		Print("Cambios: " .. table.concat(changes, "; ") .. ".")
	elseif not stopped and fps and fps >= threshold then
		Print("No hizo falta bajar nada: todo quedó al máximo.")
	end
	Print("/graficos deshacer vuelve a como estaba antes.")
end

local function Start()
	if run then
		Print("Ya estoy ajustando. /graficos parar lo corta.")
		return
	end
	if InCombat() then
		Print("Salí de combate primero.")
		return
	end
	local notes = ApplyMax()
	run = { step = 0, misses = 0, start = {}, order = {} }
	local _, target = Threshold()
	Print(format("Puse todo al máximo que acepta %s. Ahora mido los FPS: quedate quieto, sin mover la cámara ni abrir menús (entre 15 segundos y 4 minutos). Objetivo: %d FPS.", GpuName(), target))
	if notes.noRT then Print("Tu placa no admite sombras con trazado de rayos; lo demás va al máximo.") end
	if notes.hd == "descargables" then
		Print("El juego tiene texturas HD para descargar: Options > Graphics > HD Textures. Después de bajarlas, volvé a usar /graficos.")
	elseif notes.hdRestart then
		Print("Las texturas HD se activan al reiniciar el juego.")
	end
	MeasureRun(SETTLE_FIRST, function(fps)
		run.fps = fps
		Print(format("Con todo al máximo: %d FPS.", Round(fps)))
		if fps >= (Threshold()) then TryUpscale(1) else NextStep() end
	end)
end

-- Comandos -----------------------------------------------------------------------------------------

local function Undo()
	if run then
		meter:Hide()
		run = nil
	end
	if not db.backup then
		Print("No hay nada que deshacer.")
		return
	end
	local backup = db.backup
	wipe(desired)
	local function Restore()
		-- La calidad general primero: si no, pisaría las demás.
		for _, cvar in ipairs({ "graphicsQuality", "raidGraphicsQuality" }) do
			if backup[cvar] then pcall(SetCVarValue, cvar, backup[cvar]) end
		end
		for cvar, value in pairs(backup) do
			if cvar ~= "graphicsQuality" and cvar ~= "raidGraphicsQuality" and not Same(Get(cvar), value) then
				pcall(SetCVarValue, cvar, value)
			end
		end
	end
	Restore()
	C_Timer.After(1, Restore)
	db.backup = nil
	db.done = nil
	Print("Volví a los gráficos que tenías antes de usar el addon.")
end

local function ShowInfo()
	Print(format("Placa: %s. Objetivo: %d FPS. Trazado de rayos: %s.", GpuName(), db.target or DEFAULT_TARGET,
		db.noRT and "no lo uso" or "lo uso si la placa puede"))
	if db.last then
		Print(format("Último ajuste: %s FPS.%s", db.last.fps and tostring(db.last.fps) or "?",
			db.last.changes and #db.last.changes > 0 and (" Cambios: " .. table.concat(db.last.changes, "; ") .. ".") or ""))
	end
	local lines = {}
	for _, cvar in ipairs({ "graphicsLightMode", "shadowrt", "graphicsShadowQuality", "graphicsSSAO", "graphicsComputeEffects",
		"graphicsViewDistance", "graphicsPBRLiquidDetail", "graphicsTextureResolution", "MSAAQuality", "ffxAntiAliasingMode",
		"textureFilteringMode", "RenderScale" }) do
		if Exists(cvar) then lines[#lines + 1] = format("%s (%s): %s", NameOf(cvar), INFO[cvar].en, Label(cvar, Get(cvar))) end
	end
	for _, line in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("  " .. line) end
end

local function Help()
	Print("comandos:")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos  -  todo al máximo, mide los FPS y baja solo lo necesario")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos todo  -  todo al máximo, sin medir ni bajar nada")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos objetivo 60  -  los FPS que querés como mínimo (ahora " .. (db.target or DEFAULT_TARGET) .. ")")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos rayos  -  permitir o no las sombras con trazado de rayos")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos parar  -  corta el ajuste y deja lo que hay")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos info  -  placa, último ajuste y valores actuales")
	DEFAULT_CHAT_FRAME:AddMessage("  /graficos deshacer  -  vuelve a como estaba antes del addon")
end

SLASH_GRAFICOSMAX1 = "/graficos"
SLASH_GRAFICOSMAX2 = "/graficosmax"
SlashCmdList.GRAFICOSMAX = function(text)
	local ok, err = pcall(function()
		local command, rest = strtrim(text or ""):lower():match("^(%S*)%s*(.-)$")
		if command == "" or command == "max" or command == "ajustar" then
			Start()
		elseif command == "todo" then
			if run then Print("Ya estoy ajustando. /graficos parar lo corta.") return end
			local notes = ApplyMax()
			CopyToRaid()
			Print("Todo al máximo que acepta " .. GpuName() .. ", sin medir. /graficos deshacer vuelve atrás.")
			if notes.hd == "descargables" then
				Print("El juego tiene texturas HD para descargar: Options > Graphics > HD Textures.")
			end
		elseif command == "objetivo" or command == "fps" then
			local value = tonumber(rest)
			if not value or value < 20 or value > 360 then
				Print("Poné un número entre 20 y 360, por ejemplo /graficos objetivo 60")
				return
			end
			db.target = math.floor(value)
			Print(format("Objetivo: %d FPS. Usá /graficos para volver a ajustar.", db.target))
		elseif command == "rayos" then
			db.noRT = not db.noRT
			Print(db.noRT and "No voy a usar sombras con trazado de rayos." or "Voy a usar sombras con trazado de rayos si tu placa puede.")
			if db.noRT and Exists("shadowrt") and (Num("shadowrt") or 0) > 0 then
				Set("shadowrt", 0)
				Print("Las apagué.")
			end
		elseif command == "parar" then
			if run then Finish(true) else Print("No hay ningún ajuste en curso.") end
		elseif command == "deshacer" then
			Undo()
		elseif command == "info" then
			ShowInfo()
		else
			Help()
		end
	end)
	if not ok then Print("algo falló: " .. tostring(err)) end
end

-- Eventos ------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("LOADING_SCREEN_ENABLED")
events:RegisterEvent("LOADING_SCREEN_DISABLED")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == ADDON_NAME then
			GraficosMaxDB = GraficosMaxDB or {}
			db = GraficosMaxDB
		end
	elseif event == "PLAYER_LOGIN" then
		db = db or GraficosMaxDB or {}
		GraficosMaxDB = db
		if not db.done then
			Print("escribí /graficos en un lugar tranquilo y quedate quieto un rato: pongo todo al máximo que da tu placa y bajo solo lo necesario para tener " .. (db.target or DEFAULT_TARGET) .. " FPS.")
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		Pause("combate")
	elseif event == "LOADING_SCREEN_ENABLED" then
		Pause("pantalla de carga")
	elseif event == "PLAYER_REGEN_ENABLED" or event == "LOADING_SCREEN_DISABLED" then
		Resume()
	end
end)
