-- Simulación de WoW Forever para probar Gráficos al Máximo fuera del juego (Lua 5.1).
-- Los FPS salen de un modelo simple: cada opción suma milisegundos por cuadro según su nivel.
T = { now = 0, chat = {}, timers = {}, frames = {}, combat = false, background = false, sets = 0 }

CVARS = {
	graphicsQuality = "6", raidGraphicsQuality = "4", RAIDsettingsEnabled = "1",
	graphicsShadowQuality = "3", graphicsLiquidDetail = "2", graphicsPBRLiquidDetail = "1", graphicsParticleDensity = "3",
	graphicsSSAO = "2", graphicsDepthEffects = "2", graphicsComputeEffects = "2", graphicsOutlineMode = "1",
	graphicsTextureResolution = "1", graphicsSpellDensity = "1", graphicsProjectedTextures = "1", graphicsLightMode = "1",
	graphicsViewDistance = "6", graphicsEnvironmentDetail = "6", graphicsGroundClutter = "6",
	shadowrt = "0", textureFilteringMode = "3", ffxAntiAliasingMode = "2", MSAAQuality = "0", msaaAlphaTest = "0",
	vrsValar = "1", physicsLevel = "1", RenderScale = "1", useHighResTextures = "0",
	useMaxFPS = "0", maxFPS = "144", useMaxFPSBk = "1", maxFPSBk = "30", gxAdapter = "",
}
for _, key in ipairs({ "ShadowQuality", "LiquidDetail", "PBRLiquidDetail", "ParticleDensity", "SSAO", "DepthEffects",
	"ComputeEffects", "OutlineMode", "TextureResolution", "SpellDensity", "ProjectedTextures", "LightMode", "ViewDistance",
	"EnvironmentDetail", "GroundClutter" }) do
	CVARS["raidGraphics" .. key] = tostring(math.max(0, (tonumber(CVARS["graphics" .. key]) or 1) - 1))
end
ORIGINAL = {}
for k, v in pairs(CVARS) do ORIGINAL[k] = v end

-- Lo que acepta la placa simulada.
GPU = { name = "NVIDIA GeForce RTX 3070", cost = 1.0, cpuFps = 400, rt = true }
FEATURES = { IsPBRWaterSupported = true, IsSecondaryLightingSupported = true, IsOutlineModeSupported = true,
	IsSpellVisualDensitySystemSupported = true, AreHighResTexturesAvailable = true }
QUALITY_LIMIT = {} -- cvar -> valor más alto aceptado
CVAR_LIMIT = { textureFilteringMode = 5 }
MSAA = { "1", 2, 0, "2", 4, 0, "3", 8, 0 }
CMAA2 = true
HD_INSTALLED = false

function noop() end
format = string.format
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(delimiter, str)
	local out, start = {}, 1
	while true do
		local i = str:find(delimiter, start, true)
		if not i then table.insert(out, str:sub(start)) break end
		table.insert(out, str:sub(start, i - 1))
		start = i + #delimiter
	end
	return unpack(out)
end

C_CVar = {
	GetCVar = function(name) return CVARS[name] end,
	SetCVar = function(name, value)
		if CVARS[name] == nil then return false end
		CVARS[name] = tostring(value)
		T.sets = T.sets + 1
		return true
	end,
}
function IsGraphicsSettingValueSupported(cvar, value, raid)
	assert(type(raid) == "boolean", "raid must be boolean")
	local base = cvar:gsub("^raidGraphics", "graphics")
	local limit = QUALITY_LIMIT[base]
	if limit and value > limit then return 2 end
	return 0
end
function IsGraphicsCVarValueSupported(cvar, value)
	if cvar == "shadowrt" and value > 0 and not GPU.rt then return 11 end
	local limit = CVAR_LIMIT[cvar]
	if limit and value > limit then return 2 end
	return 0
end
function AntiAliasingSupported() return true, true, CMAA2 end
function MultiSampleAntiAliasingSupported() return unpack(MSAA) end
function GetMaxRenderScale() return 2 end
function GetPhysicalScreenSize() return 1920, 1080 end
C_VideoOptions = {
	GetGxAdapterInfo = function()
		return { { name = "Intel(R) UHD Graphics 770", isLowPower = true }, { name = GPU.name, isLowPower = false } }
	end,
}
for name in pairs(FEATURES) do
	C_VideoOptions[name] = function() return FEATURES[name] end
end
C_BattleNet = {
	AreHighResTexturesInstalled = function() return HD_INSTALLED end,
	CanToggleHighResTexturesWithoutClientReload = function() return false end,
}
function InCombatLockdown() return T.combat end
function UnitAffectingCombat() return T.combat end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) table.insert(T.chat, m) end }
SlashCmdList = {}
C_Timer = { After = function(seconds, fn) table.insert(T.timers, { at = T.now + seconds, f = fn }) end }

local Widget = {}
Widget.__index = Widget
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:IsShown() return self.shown end
function Widget:SetScript(k, f) self.scripts[k] = f end
function Widget:RegisterEvent(e) self.events[e] = true end
function CreateFrame()
	local frame = setmetatable({ shown = true, scripts = {}, events = {} }, Widget)
	table.insert(T.frames, frame)
	return frame
end
function Fire(event, ...)
	for _, frame in ipairs(T.frames) do
		if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
	end
end

local function N(cvar) return tonumber(CVARS[cvar]) or 0 end
local SAMPLES = { [0] = 0, [1] = 2, [2] = 4, [3] = 8 }
function ModelFPS()
	local ms = 4 + N("shadowrt") * 2.5 + N("graphicsLightMode") * 2 + SAMPLES[N("MSAAQuality")] * 0.5
		+ N("graphicsShadowQuality") * 0.5 + N("graphicsSSAO") * 0.4 + N("graphicsComputeEffects") * 0.3
		+ N("graphicsViewDistance") * 0.15 + N("graphicsDepthEffects") * 0.2 + N("graphicsEnvironmentDetail") * 0.1
		+ N("graphicsGroundClutter") * 0.1 + N("graphicsParticleDensity") * 0.1 + N("graphicsPBRLiquidDetail") * 0.2
	ms = ms * GPU.cost * N("RenderScale") ^ 2
	local fps = math.min(1000 / ms, GPU.cpuFps)
	if CVARS.useMaxFPS == "1" then fps = math.min(fps, N("maxFPS")) end
	if T.background and CVARS.useMaxFPSBk == "1" then fps = math.min(fps, N("maxFPSBk")) end
	return fps
end

-- Corre cuadros a los FPS del modelo; para cuando se cumple la condición o pasa el tiempo.
function RunFrames(seconds, stop)
	local limit = T.now + seconds
	while T.now < limit do
		if stop and stop() then return true end
		local dt = 1 / ModelFPS()
		T.now = T.now + dt
		for i = #T.timers, 1, -1 do
			local timer = T.timers[i]
			if timer.at <= T.now then
				table.remove(T.timers, i)
				timer.f()
			end
		end
		for _, frame in ipairs(T.frames) do
			if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, dt) end
		end
	end
	return stop and stop() or false
end

function ChatHas(pattern)
	for _, line in ipairs(T.chat) do
		if line:find(pattern) then return true end
	end
	return false
end

function Finished()
	return ChatHas("Listo:") or ChatHas("Corté el ajuste")
end

function LoadAddon(path)
	assert(loadfile(path))("GraficosMax")
	Fire("ADDON_LOADED", "GraficosMax")
	Fire("PLAYER_LOGIN")
end
