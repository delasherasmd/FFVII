"""Pruebas de Mana Druida con una simulación de la interfaz de WoW (Lua 5.1 con lupa).

Uso:
    python3 tools/pruebas/manadruida/run.py ManaDruida
"""
import sys
from pathlib import Path
import lupa.lua51 as lua51

HERE = Path(__file__).resolve().parent
ADDON = Path(sys.argv[1]).resolve() / "ManaDruida.lua"

COMMON = r"""
local fails = {}
function check(cond, msg) if not cond then fails[#fails + 1] = msg end end
function Fails() return table.concat(fails, "\n") end
"""

# Druida: siempre a la vista, formas, muerte, arrastrar, fijar, tamaño, valores secretos.
DRUID = r"""
local flavor = FLAVOR
SetFlavor(flavor)
G.forms = { [1] = 9634, [3] = 768, [4] = 783 }        -- oso temible, gato, viaje
G.costs = { [9634] = { { type = 0, cost = 600 } }, [768] = { { type = 0, cost = 500 } }, [783] = { { type = 0, cost = 300 } } }
if flavor == "era" then T.failEvents.UNIT_POWER_FREQUENT = true end -- un evento que el cliente no conoce no rompe nada
LoadAddon(ADDON)
local B = ManaDruidaBar
check(B ~= nil, "no bar for a druid")
local ev = T.frames[1]
check(ev.events.UPDATE_SHAPESHIFT_FORM and ev.events.UNIT_DISPLAYPOWER and ev.events.SPELLS_CHANGED, "shapeshift events not registered")
check(ChatHas("1.1.5 lista"), "no loaded message")
-- Al principio: en el medio de la pantalla, visible y suelta para arrastrar.
local p = B.points[1]
check(p[1] == "CENTER" and p[2] == UIParent and p[3] == "CENTER" and p[4] == 0 and p[5] == -100, "default position not centered")
-- En forma normal también: cuántos cambios a la forma más barata entre gato (500) y oso (600).
check(B.shown and B.text.text == "2400 / 2400" and B.shifts.text == "4", "caster form: " .. tostring(B.shifts.text))
check(B.mark.shown and math.abs(B.mark.points[1][4] - 130 * 500 / 2400) < 0.01, "caster cost mark")
-- Borde fino dorado apagado, por fuera de la barra; con el maná lleno no hay punta brillante.
check(B.edge and B.edge.template == "BackdropTemplate" and B.edge.parent == B, "no border frame")
check(B.edge.border and B.edge.border[1] == 0.78 and B.edge.border[2] == 0.66, "border color")
check(B.edge.points[1][4] == -3 and B.edge.points[2][4] == 3, "border not just outside the bar")
check(B.text.parent == B.edge and B.shifts.parent == B.edge, "text under the border")
check(not B.spark.shown, "spark shown with full mana")
check(B.mouse == true, "not draggable by default")
B.scripts.OnEnter(B)
check(GameTooltip.lines and GameTooltip.lines[3] == "Arrastrala para moverla." and GameTooltip.lines[2]:find("cambios de forma"), "no drag tooltip")

-- Gato: maná, cuántos cambios y la raya del costo.
G.powerType, G.form, G.mana = 3, 3, 1520
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown and B.text.text == "1520 / 2400" and B.value == 1520 and B.max == 2400, "cat text: " .. tostring(B.text.text))
check(B.shifts.text == "3" and B.shifts.color[1] == 1 and B.shifts.color[2] == 0.82, "cat shifts: " .. tostring(B.shifts.text))
check(B.mark.shown and math.abs(B.mark.points[1][4] - 130 * 500 / 2400) < 0.01, "cost mark position")
check(B.spark.shown and math.abs(B.spark.points[1][4] - 130 * 1520 / 2400) < 0.01, "spark position")

-- El maná baja: lo toma el repaso aunque el juego no avise.
G.mana = 400
Tick(B, 0.05)
check(B.text.text == "1520 / 2400", "polled too early")
Tick(B, 0.06)
check(B.text.text == "400 / 2400", "poll did not update: " .. tostring(B.text.text))
check(B.shifts.text == "0" and B.shifts.color[2] == 0.25, "no mana shown in red")
G.mana = 500
Fire("UNIT_POWER_UPDATE", "player", "MANA")
check(B.shifts.text == "1", "one shift: " .. tostring(B.shifts.text))
G.mana = 10
Fire("UNIT_POWER_UPDATE", "target", "MANA")
check(B.text.text == "500 / 2400", "reacted to another unit")

-- Oso, y sin costo conocido.
G.powerType, G.form, G.mana = 1, 1, 1520
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown and B.shifts.text == "2", "bear shifts: " .. tostring(B.shifts.text))
-- Si el juego deja de dar el costo (por ejemplo, escondido en combate), sigue con el último que leyó.
G.costs[9634] = {}
Fire("SPELLS_CHANGED")
check(B.shown and B.text.text == "1520 / 2400" and B.shifts.text == "2" and B.mark.shown, "last known cost not kept")
G.costs[9634] = { { type = 0, cost = 600 } }

-- Costo en "% del maná base": 2400 de maná, 50 de intelecto (470 de maná) -> base 1930; 35% = 676.
G.costs[768] = { { type = 0, cost = 0, costPercent = 35 } }
G.powerType, G.form, G.mana = 3, 3, 1520
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shifts.text == "2" and math.abs(B.mark.points[1][4] - 130 * 676 / 2400) < 0.01, "percent cost: " .. tostring(B.shifts.text))
G.costs[768] = { { type = 0, cost = 500 } }

-- Una forma sin costo en el juego: lo lee del cartel del hechizo, y no a cada rato.
G.forms[5] = 5487
G.costs[5487] = nil
G.tips[5487] = { "Bear Form", "330 Mana", "Instant" }
G.powerType, G.form, G.mana = 1, 5, 1000
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shifts.text == "3", "tooltip cost: " .. tostring(B.shifts.text))
local scans = T.scans
Tick(B, 0.2) Tick(B, 0.2)
check(T.scans == scans, "tooltip read on every update")
G.now = 10
G.tips[5487] = { "Bear Form", "1,000 Mana" }
Tick(B, 0.2)
check(B.shifts.text == "1", "tooltip with thousands separator: " .. tostring(B.shifts.text))
-- En combate no lee el cartel, pero se queda con lo último que supo.
G.combat, G.now = true, 20
G.tips[5487] = { "Bear Form", "100 Mana" }
Tick(B, 0.2)
check(B.shifts.text == "1" and T.scans == scans + 1, "tooltip read in combat")
G.combat = false
G.tips[5487] = { "Bear Form", "1,000 Mana" }
-- Una forma de la que nunca se supo el costo: usa la más barata entre gato y oso (gato, 500).
G.forms[6] = 99999
G.form = 6
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shifts.text == "2", "unknown form should fall back to the cheapest known one: " .. tostring(B.shifts.text))
G.forms[5], G.forms[6], G.tips[5487] = nil, nil, nil

-- /mana costo: dice cuánto cuesta cada forma.
SlashCmdList.MANADRUIDA("costo")
check(ChatHas("Formas que conozco: 4") and ChatHas("1%. .-%(9634%): juego 600") and ChatHas("cada cambio de forma cuesta"), "/mana costo")

-- Viaje: se ve (siempre); con /mana formas, solo en oso y gato.
G.powerType, G.form = 0, 4
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown, "hidden in travel form")
SlashCmdList.MANADRUIDA("formas")
check(not B.shown and ManaDruidaDB.onlyForms, "only forms: visible in travel form")
G.powerType, G.form = 3, 3
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown, "only forms: hidden in cat")
SlashCmdList.MANADRUIDA("formas")
G.powerType, G.form = 0, 0
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown and not ManaDruidaDB.onlyForms, "always again")

-- Muerto: se esconde; al revivir vuelve.
G.dead = true
Fire("PLAYER_DEAD")
check(not B.shown, "visible while dead")
G.dead = false
Fire("PLAYER_ALIVE")
check(B.shown, "not back after reviving")

-- Arrastrar sin comandos; fija no se mueve ni recibe clics.
Drag(B, "TOPLEFT", 40, -200)
local pos = ManaDruidaDB.position
check(pos and pos[1] == "TOPLEFT" and pos[3] == 40 and pos[4] == -200, "position not saved")
check(B.edge.border[1] == 0.78, "border stayed bright after dragging")
B.scripts.OnDragStart(B)
check(B.edge.border[1] == 1 and B.edge.border[2] == 0.82, "border not bright while dragging")
B.scripts.OnDragStop(B)
B.scripts.OnLeave(B)
check(B.edge.border[1] == 0.78, "border not back after leaving")
Drag(B, "TOPLEFT", 40, -200)
SlashCmdList.MANADRUIDA("fijar")
check(ManaDruidaDB.locked and B.mouse == false and ChatHas("barra fija"), "lock")
Drag(B, "CENTER", 99, 99)
check(ManaDruidaDB.position[3] == 40, "moved while locked")
SlashCmdList.MANADRUIDA("fijar")
check(not ManaDruidaDB.locked and B.mouse == true, "unlock")

-- Tamaño y ayuda.
SlashCmdList.MANADRUIDA("tamaño 1,5")
check(ManaDruidaDB.scale == 1.5 and B.scale == 1.5, "scale")
SlashCmdList.MANADRUIDA("tamaño 9")
check(ManaDruidaDB.scale == 1.5 and ChatHas("poné un tamaño entre"), "bad scale accepted")
SlashCmdList.MANADRUIDA("")
check(ChatHas("arrastrala con el mouse") and ChatHas("/mana fijar") and ChatHas("/mana formas") and ChatHas("/mana costo"), "help")

if flavor == "forever" then
	-- Maná escondido de golpe: el juego hace las cuentas y las muestra.
	G.powerType, G.form = 3, 3
	G.mana = Secret(1520)
	Fire("UPDATE_SHAPESHIFT_FORM")
	check(B.shown and B.value == G.mana and B.text.text == "1520 / 2400" and B.text.secretText, "secret text: " .. tostring(B.text.text))
	check(B.shifts.text == "3" and B.shifts.secretText and B.shifts.alpha == 1 and B.zero.alpha == 0 and B.mark.shown, "secret shifts: " .. tostring(B.shifts.text))
	G.mana = 1800
	Tick(B, 0.2)
	check(B.text.text == "1800 / 2400" and not B.text.secretText and B.shifts.text == "3" and not B.shifts.secretText
		and B.shifts.alpha == 1 and not B.zero.shown and B.spark.alpha == 1, "back after secret values")
	check(B.spark.points[1][2] == B and math.abs(B.spark.points[1][4] - 130 * 1800 / 2400) < 0.01, "spark not back on the bar")
	G.powerType, G.form = 0, 0
	Fire("UPDATE_SHAPESHIFT_FORM")
end
SAVED = ManaDruidaDB
"""

# Forever de verdad: tu maná actual viene escondido siempre; el máximo se lee.
HIDDEN = r"""
SetFlavor("forever")
G.forms = { [1] = 9634, [3] = 768 }
G.costs = { [9634] = { { type = 0, cost = 600 } }, [768] = { { type = 0, cost = 500 } } }
G.mana = Secret(2400)
LoadAddon(ADDON)
local B = ManaDruidaBar
check(B.shown and B.value == G.mana, "bar with hidden mana")
check(B.text.text == "2400 / 2400" and B.text.secretText, "hidden text: " .. tostring(B.text.text))
-- Forma normal: la más barata entre gato (500) y oso (600) -> 4.
check(B.shifts.text == "4" and B.shifts.secretText and B.shifts.alpha == 1 and B.zero.shown and B.zero.alpha == 0, "caster: " .. tostring(B.shifts.text))
check(B.mark.shown and math.abs(B.mark.points[1][4] - 130 * 500 / 2400) < 0.01, "mark with hidden mana")
check(B.spark.points[1][2] == B.fill and B.spark.points[1][3] == "RIGHT" and B.spark.alpha == 0, "spark on the fill, off when full")
B.scripts.OnEnter(B)
for _, line in ipairs(GameTooltip.lines) do check(not line:find("Sin número"), "note shown while the number is there") end

-- Gato: justo en cada borde de la escalera.
G.powerType, G.form = 3, 3
for _, case in ipairs({ { 1520, 3 }, { 1500, 3 }, { 1499, 2 }, { 1000, 2 }, { 999, 1 }, { 500, 1 }, { 499, 0 }, { 1, 0 }, { 0, 0 } }) do
	G.mana = Secret(case[1])
	Fire("UNIT_POWER_FREQUENT", "player", "MANA")
	check(B.shifts.text == tostring(case[2]), case[1] .. " mana -> " .. tostring(B.shifts.text) .. ", wanted " .. case[2])
	local enough = case[2] > 0
	check(B.shifts.alpha == (enough and 1 or 0) and B.zero.alpha == (enough and 0 or 1), case[1] .. " mana: wrong color")
	local sparkOn = case[1] > 0 and case[1] < 2400
	check(B.spark.alpha == (sparkOn and 1 or 0), case[1] .. " mana: spark alpha " .. tostring(B.spark.alpha))
end

-- Oso (600): 1800 -> 3, 1799 -> 2. Las curvas se arman una vez por costo, no a cada rato.
G.powerType, G.form, G.mana = 1, 1, Secret(1800)
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shifts.text == "3", "bear 1800: " .. tostring(B.shifts.text))
local built = T.curves
G.mana = Secret(1799)
Tick(B, 0.2) Tick(B, 0.2)
check(B.shifts.text == "2" and T.curves == built, "bear 1799 or curves rebuilt: " .. tostring(B.shifts.text))
-- Subís de nivel: más maná máximo, la escalera se rehace.
G.maxMana = 3000
Fire("UNIT_MAXPOWER", "player")
check(B.text.text == "1799 / 3000" and B.shifts.text == "2" and T.curves > built, "max change")
check(math.abs(B.mark.points[1][4] - 130 * 600 / 3000) < 0.01, "mark after max change")

-- Si el juego no deja usar la cuenta para el color: el número igual se ve, en dorado.
T.noSecretAlpha = true
G.mana = Secret(100)
Tick(B, 0.2)
check(B.shifts.text == "0" and B.shifts.alpha == 1 and not B.zero.shown, "no secret alpha: " .. tostring(B.shifts.text))
T.noSecretAlpha = nil

-- Si el juego no deja escribir el número con formato: lo escribe abreviado (como otros addons de Forever).
T.noSecretFormat = true
G.mana = Secret(1250)
Tick(B, 0.2)
check(B.shifts.text == "2" and B.shifts.secretText and B.text.text == "1250" and B.text.secretText, "no secret format: " .. tostring(B.shifts.text) .. " " .. tostring(B.text.text))
T.noSecretFormat = nil
G.mana = Secret(100)
Tick(B, 0.2)

-- /mana costo cuenta que el maná viene escondido y que el número se ve.
SlashCmdList.MANADRUIDA("costo")
check(ChatHas("escondido por el juego") and ChatHas("curvas%): sí") and ChatHas("el número de cambios se está mostrando"), "/mana costo with hidden mana")

-- Sin curvas en el juego: "?" y el porqué en el cartel.
local keep = UnitPowerPercent
UnitPowerPercent = nil
Tick(B, 0.2)
check(B.shifts.text == "?" and not B.mark.shown and B.text.text == "100 / 3000", "no curves: " .. tostring(B.shifts.text))
B.scripts.OnEnter(B)
check(GameTooltip.lines[5] and GameTooltip.lines[5]:find("Sin número de cambios: el juego esconde tu maná"), "no reason in tooltip")
UnitPowerPercent = keep

-- Máximo escondido también: la barra y el número, sin cuentas.
G.maxMana = Secret(3000)
Tick(B, 0.2)
check(B.text.text == "100 / 3000" and B.shifts.text == "" and not B.mark.shown and not B.spark.shown, "hidden max")
G.maxMana = 3000
Tick(B, 0.2)
check(B.shifts.text == "0", "back from hidden max")
"""

# Formas sin costo a la vista: "?" y el porqué en el cartel.
NO_COST = r"""
SetFlavor(FLAVOR)
G.forms = { [1] = 5487, [2] = 768 }
LoadAddon(ADDON)
local B = ManaDruidaBar
check(B.shifts.text == "?" and not B.mark.shown, "unknown cost: " .. tostring(B.shifts.text))
B.scripts.OnEnter(B)
check(GameTooltip.lines[5] and GameTooltip.lines[5]:find("no encontré cuánto cuesta"), "no reason in tooltip")
SlashCmdList.MANADRUIDA("costo")
check(ChatHas("no pude leer el costo") and ChatHas("sin número de cambios: no encontré"), "/mana costo without costs")
"""

# Druida de nivel bajo, sin formas: la barra se ve, sin número ni raya.
NO_FORMS = r"""
SetFlavor(FLAVOR)
LoadAddon(ADDON)
local B = ManaDruidaBar
check(B.shown and B.text.text == "2400 / 2400" and B.shifts.text == "" and not B.mark.shown, "no forms yet")
SlashCmdList.MANADRUIDA("costo")
check(ChatHas("Formas que conozco: 0") and ChatHas("no pude leer el costo"), "/mana costo without forms")
"""

RELOAD = r"""
SetFlavor(FLAVOR)
ManaDruidaDB = SAVED_DB
G.forms = { [3] = 768 }
G.costs = { [768] = { { type = 0, cost = 500 } } }
LoadAddon(ADDON)
local B = ManaDruidaBar
local p = B.points[1]
check(p[1] == "TOPLEFT" and p[2] == UIParent and p[4] == 40 and p[5] == -200, "position not restored")
check(B.scale == 1.5, "scale not restored")
check(ChatHas("1.1.5 lista"), "no loaded message after reload")
SlashCmdList.MANADRUIDA("fijar")
SlashCmdList.MANADRUIDA("reiniciar")
p = B.points[1]
check(ManaDruidaDB.position == nil and ManaDruidaDB.scale == nil and not ManaDruidaDB.locked and B.mouse == true
	and p[1] == "CENTER" and p[2] == UIParent and p[5] == -100 and B.scale == 1, "reset")
"""

# Quien venía de la 1.0 con la barra junto al retrato: arranca en el medio una vez.
UPGRADE = r"""
SetFlavor(FLAVOR)
ManaDruidaDB = { position = { "TOPLEFT", "TOPLEFT", 300, -80 }, welcomed = true }
LoadAddon(ADDON)
local p = ManaDruidaBar.points[1]
check(p[1] == "CENTER" and p[5] == -100 and ManaDruidaDB.v11, "1.0 position kept after upgrade")
"""

NOT_DRUID = r"""
SetFlavor(FLAVOR)
G.class = "WARRIOR"
LoadAddon(ADDON)
check(ManaDruidaBar == nil, "bar created for a warrior")
check(not ChatHas("en oso o gato"), "welcome for a warrior")
SlashCmdList.MANADRUIDA("mover")
check(ChatHas("solo funciona con un druida"), "no message for a warrior")
"""


def serialize(value, depth=0):
    if lua51.lua_type(value) == "table":
        parts = []
        for k, v in value.items():
            key = f"[{k}]" if isinstance(k, (int, float)) else f"[{k!r}]"
            parts.append(f"{key} = {serialize(v, depth + 1)}")
        return "{ " + ", ".join(parts) + " }"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return repr(value)
    if value is None:
        return "nil"
    return repr(str(value))


def run(flavor, body, saved=None):
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((HERE / "mock.lua").read_text(encoding="utf-8"))
    lua.execute(COMMON)
    g = lua.globals()
    g.ADDON = str(ADDON)
    g.FLAVOR = flavor
    if saved is not None:
        lua.execute("SAVED_DB = " + saved)
    lua.execute(body)
    out = g.SAVED
    return g.Fails(), (serialize(out) if out is not None else None)


def main():
    ok = True
    for flavor in ("era", "forever"):
        for name, body in (("druida", DRUID), ("otra clase", NOT_DRUID)):
            fails, saved = run(flavor, body)
            if name == "druida":
                fails2, _ = run(flavor, RELOAD, saved)
                fails3, _ = run(flavor, UPGRADE)
                fails4, _ = run(flavor, NO_FORMS)
                fails5, _ = run(flavor, NO_COST)
                fails6 = run(flavor, HIDDEN)[0] if flavor == "forever" else ""
                fails = "\n".join(x for x in (fails, fails2, fails3, fails4, fails5, fails6) if x)
            print(f"== {flavor}: {name} -- {'OK' if not fails else 'FALLAS'}")
            if fails:
                ok = False
                for line in fails.split("\n"):
                    print("   FALLA:", line)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
