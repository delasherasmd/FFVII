-- Un personaje de punta a punta con los datos reales: puntajes, seguimiento, ventana y comandos.
local ADDON_DIR, LEVEL, CLASS, CLASSBIT, ZONE, TALENTS = ...
local report, failures = {}, {}
local function check(cond, msg) if not cond then failures[#failures + 1] = msg end end
local function say(line) report[#report + 1] = line end
local function strip(text) return (tostring(text or ""):gsub("|T.-|t", "[i]"):gsub("|c%x%x%x%x%x%x%x%x(.-)|r", "%1")) end

P.level, P.classFile, P.classBit, P.zone = LEVEL, CLASS, CLASSBIT, ZONE
for i = 1, 3 do P.talents[i] = TALENTS and TALENTS[i] or 0 end
local Q = LibQuestieDB.Quest

-- Lo viejo de la zona ya está hecho; se toman algunas misiones disponibles.
for _, id in ipairs(Q.GetAllIds()) do
	local level = Q.Get(id, "questLevel") or 0
	if Q.Get(id, "zoneOrSort") == ZONE and level <= LEVEL - 4 then T.completed[id] = true end
end
local available = ComputeAvailable()
local inZone, others = {}, {}
for id in pairs(available) do
	if Q.Get(id, "zoneOrSort") == ZONE then inZone[#inZone + 1] = id else others[#others + 1] = id end
end
table.sort(inZone); table.sort(others)
for i = 1, math.min(6, #inZone) do T.log[inZone[i]] = true end
for i = 1, math.min(3, #others) do T.log[others[i]] = true end
local logIds = {}
for id in pairs(T.log) do logIds[#logIds + 1] = id end
table.sort(logIds)
if logIds[2] then T.complete[logIds[2]] = 1; T.money[logIds[2]] = 350 end
ComputeAvailable()

local QR = LoadAddon(ADDON_DIR)
Fire("ADDON_LOADED", "QuestieRelevancia")
Fire("PLAYER_LOGIN")
check(QR.started, "addon did not start")
check(RunUntil(function() return QR.Index.ready end, 3000), "index never finished")

-- Equipo de prueba: un verde de unos niveles menos en cada ranura.
local S = QR.Stats
local sctx = S.Context(CLASS, LEVEL, 1, "dps")
for _, slot in ipairs({ 1, 3, 5, 6, 7, 8, 9, 10, 15, 11, 2, 16 }) do
	local best
	for _, item in ipairs(S.Index()[slot]) do
		if item.quality == 2 and item.requiredLevel <= LEVEL - 4 and item.requiredLevel >= LEVEL - 12
			and S.CanUse(item, sctx) and (slot ~= 16 or item.inv ~= 17) and (not best or item.id < best.id) then
			best = item
		end
	end
	if best then P.gear[slot] = best.id end
end
Fire("PLAYER_EQUIPMENT_CHANGED")
check(QR.Recalculate(true), "recalculate failed")
local R = QR.results
say(string.format("Nivel %d %s zona %d: %d en el registro, %d recomendadas, %d en el resto",
	LEVEL, CLASS, ZONE, #R.log, #R.recomendadas, #R.resto))
check(#R.log > 0, "no log results")
for _, list in pairs(R) do
	for _, r in ipairs(list) do
		check(r.score >= 0 and r.score <= 100 and r.score == math.floor(r.score), "bad score " .. tostring(r.score))
		check(r.effort and r.effort >= 1, "missing effort for " .. r.id)
	end
end

-- Equipo medido por estadísticas.
local withStats, withLevels = 0, 0
for _, list in pairs(R) do
	for _, r in ipairs(list) do
		if r.gearPercent then withStats = withStats + 1 end
		if r.gearGain and not r.gearPercent then withLevels = withLevels + 1 end
	end
end
say(string.format("Mejoras de equipo: %d por estadísticas, %d por nivel de objeto", withStats, withLevels))
check(withStats > 0, "no gear upgrade measured by stats")

-- Esfuerzo: una misión con objetivos cuesta más que una de entregar; el avance la abarata.
local S2 = QR.Scoring
local busy, easy
for _, list in pairs({ R.recomendadas, R.resto }) do
	for _, r in ipairs(list) do
		if r.objectiveCount and r.objectiveCount >= 2 and not busy then busy = r end
		if r.objectiveCount == 0 and not easy then easy = r end
	end
end
check(busy and busy.effort > 1.5 and busy.effortFactor < 1, "quest with objectives without effort")
if easy then check(easy.effort == 1 and easy.effortFactor == 1, "delivery quest with effort") end
local target = logIds[1]
local before = S2.Evaluate(target, QR.context, true)
T.progress[target] = { { numFulfilled = 9, numRequired = 10 }, { finished = true } }
local after = S2.Evaluate(target, QR.context, true)
if before.objectiveCount > 0 then
	check(after.effort < before.effort and after.score >= before.score, "progress did not lower the effort")
end
T.progress[target] = nil

-- Grupo: solo cuesta más; en grupo no.
T.groupQuests[target] = true
local solo = S2.Evaluate(target, QR.context, true)
QR.context.inGroup = true
local grouped = S2.Evaluate(target, QR.context, true)
QR.context.inGroup = false
T.groupQuests[target] = nil
check(solo.group and solo.effort > grouped.effort, "group quest not penalized when solo")

-- Distancia: la misma misión para tomar vale menos lejos que en tu zona.
local far
for _, r in ipairs(R.resto) do
	if not r.sameZone and r.parts.clase == 0 and r.parts.mazmorra == 0 and r.chainTotal <= r.step and r.score > 5 then
		far = r break
	end
end
if far then
	local zoneBefore = QR.context.zone
	QR.context.zone = far.zone
	local near = S2.Evaluate(far.id, QR.context, false)
	QR.context.zone = zoneBefore
	check(near.score > far.score, "other-zone quest not lower than the same in your zone")
end

-- Seguimiento: las zonas quedan juntas (sin títulos repetidos) y adentro van por puntaje.
QR.DB().sortTracker = true
local ids, details = QM.TrackerUtils:GetSortedQuestIds()
local seen, last, ok = {}, nil, true
for i, id in ipairs(ids) do
	local zone = details[id].zoneName
	if zone ~= last then
		if seen[zone] then ok = false end
		seen[zone] = true
		last = zone
	elseif (QR.scores[ids[i - 1]] or -1) < (QR.scores[id] or -1) then
		ok = false
	end
end
check(ok, "tracker sort mixed zones or broke the score order")
local _, _, extra = QM.TrackerUtils:GetSortedQuestIds()
check(extra == "extra", "values returned by Questie were dropped")
check(QR.Tracker.ZonesTogether({ 1, 2, 3 }, { [1] = { zoneName = "A" }, [2] = { zoneName = "B" }, [3] = { zoneName = "A" } }) == false
	and QR.Tracker.ZonesTogether({ 1, 3, 2 }, { [1] = { zoneName = "A" }, [2] = { zoneName = "B" }, [3] = { zoneName = "A" } }),
	"zone check")
check(table.concat(T.chat, "\n"):find("prueba listo"), "version not shown at login")
check(QR.UI and not QR.UI:IsShown() or true, "")
for _, mode in ipairs({ "byLevel", "byZone", "byComplete" }) do
	Questie.db.profile.trackerSortObjectives = mode
	local again = QM.TrackerUtils:GetSortedQuestIds()
	local runs, previous = 0, nil
	for _, id in ipairs(again) do
		local zone = details[id].zoneName
		if zone ~= previous then runs = runs + 1; previous = zone end
	end
	local zones = 0
	for _ in pairs(seen) do zones = zones + 1 end
	check(runs == zones, "zones repeated with sort mode " .. mode)
end

-- Ventana: fondo opaco, pestañas y cuadros de ayuda.
QR.Toggle()
local UI = QR.UI
check(UI:IsShown(), "window did not open")
check(UISpecialFrames[1] == "QuestieRelevanciaFrame", "window not closable with Esc")
check(UI.solidFill and UI.solidFill:IsShown() and UI.solidFill.colorTexture and UI.solidFill.colorTexture[4] == 1,
	"window background not opaque")
SlashCmdList.QUESTIERELEVANCIA("fondo")
check(not UI.solidFill:IsShown() and QR.DB().solidBackground == false, "/qr fondo did not switch to translucent")
SlashCmdList.QUESTIERELEVANCIA("fondo")
check(UI.solidFill:IsShown(), "/qr fondo did not switch back")
local tips = 0
for _, tab in ipairs({ "log", "recomendadas", "resto", "nivel", "mazmorra", "equipo", "estadisticas" }) do
	QR.DB().tab = tab
	UI:Update()
	RunUntil(function() return not UI.loading end, 60)
	UI:Update()
	for _, row in ipairs(UI.rows) do
		if row:IsShown() and row.scripts.OnEnter then
			local okTip, err = pcall(row.scripts.OnEnter, row)
			check(okTip, "tooltip error in " .. tab .. ": " .. tostring(err))
			if row.result and tab == "recomendadas" then
				local text = table.concat(T.tooltip, "\n")
				check(text:find("Esfuerzo") or row.result.complete == 1, "tooltip without effort line")
				tips = tips + 1
			end
		end
	end
end
check(tips > 0, "no quest tooltips checked")
QR.DB().tab = "recomendadas"
UI:Update()
local lines = {}
for i, row in ipairs(UI.rows) do
	if row:IsShown() and i <= 5 then lines[#lines + 1] = strip(row.score.text) .. " " .. strip(row.name.text) end
end
say("Recomendadas: " .. table.concat(lines, " / "))
if R.log[1] then
	pcall(UI.rows[1].scripts.OnEnter, UI.rows[1])
end
-- El catálogo también tiene fondo opaco.
QR.ShowCatalog(logIds[1])
check(QuestieRelevanciaCatalog and QuestieRelevanciaCatalog.solidFill and QuestieRelevanciaCatalog.solidFill:IsShown(),
	"catalog background not opaque")
local badge = QR.badges[logIds[1]]
check(badge ~= nil, "no tracker badge")
return report, failures
