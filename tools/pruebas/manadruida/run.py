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

# Druida: caster, gato, oso, viaje, muerte, mover, tamaño, valores secretos.
DRUID = r"""
local flavor = FLAVOR
SetFlavor(flavor)
local width = flavor == "forever" and 118 or 104
G.forms = { [1] = 9634, [3] = 768, [4] = 783 }        -- oso temible, gato, viaje
G.costs = { [9634] = { { type = 0, cost = 600 } }, [768] = { { type = 0, cost = 500 } }, [783] = { { type = 0, cost = 300 } } }
if flavor == "era" then T.failEvents.UNIT_POWER_FREQUENT = true end -- un evento que el cliente no conoce no rompe nada
LoadAddon(ADDON)
local B = ManaDruidaBar
check(B ~= nil, "no bar for a druid")
local ev = T.frames[1]
check(ev.events.UPDATE_SHAPESHIFT_FORM and ev.events.UNIT_DISPLAYPOWER and ev.events.SPELLS_CHANGED, "shapeshift events not registered")
check(ChatHas("en oso o gato vas a ver tu maná"), "no welcome message")
check(ManaDruidaDB.welcomed, "welcome not remembered")
check(not B.shown, "visible in caster form")
check(B.mouse == false, "locked bar takes clicks")
local p = B.points[1]
if flavor == "forever" then
	check(p[1] == "TOP" and p[2] == PlayerFrame and p[3] == "BOTTOM" and p[4] == 30 and p[5] == -2, "forever default anchor")
else
	check(p[1] == "TOPLEFT" and p[2] == PlayerFrame and p[4] == 100 and p[5] == -67, "era default anchor")
end

-- Gato: maná a la vista, cuántos cambios y la raya del costo.
G.powerType, G.form, G.mana = 3, 3, 1520
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown, "hidden in cat form")
check(B.text.text == "1520 / 2400", "cat text: " .. tostring(B.text.text))
check(B.value == 1520 and B.max == 2400, "cat bar value")
check(B.shifts.text == "3 cambios" and B.shifts.color[1] == 1 and B.shifts.color[2] == 0.82, "cat shifts: " .. tostring(B.shifts.text))
check(B.mark.shown and math.abs(B.mark.points[1][4] - width * 500 / 2400) < 0.01, "cost mark position")

-- El maná baja: lo toma el repaso aunque el juego no avise.
G.mana = 400
Tick(B, 0.05)
check(B.text.text == "1520 / 2400", "polled too early")
Tick(B, 0.06)
check(B.text.text == "400 / 2400", "poll did not update: " .. tostring(B.text.text))
check(B.shifts.text == "0 cambios" and B.shifts.color[1] == 1 and B.shifts.color[2] == 0.25, "no mana shown in red")
G.mana = 500
Fire("UNIT_POWER_UPDATE", "player", "MANA")
check(B.shifts.text == "1 cambio", "singular: " .. tostring(B.shifts.text))
G.mana = 10
Fire("UNIT_POWER_UPDATE", "target", "MANA")
check(B.text.text == "500 / 2400", "reacted to another unit")

-- Oso: el costo de la forma de oso.
G.powerType, G.form, G.mana = 1, 1, 1520
Fire("UPDATE_SHAPESHIFT_FORM")
check(B.shown and B.shifts.text == "2 cambios", "bear shifts: " .. tostring(B.shifts.text))

-- Sin costo conocido: maná sí, cambios no.
G.costs[9634] = {}
Fire("SPELLS_CHANGED")
check(B.shown and B.text.text == "1520 / 2400" and B.shifts.text == "" and not B.mark.shown, "unknown cost")
G.costs[9634] = { { type = 0, cost = 600 } }

-- Viaje (usa maná): no hace falta la barra.
G.powerType, G.form = 0, 4
Fire("UPDATE_SHAPESHIFT_FORM")
check(not B.shown, "visible in travel form")

-- Muerto en gato: se esconde; al revivir vuelve.
G.powerType, G.form = 3, 3
Fire("UPDATE_SHAPESHIFT_FORM")
G.dead = true
Fire("PLAYER_DEAD")
check(not B.shown, "visible while dead")
G.dead = false
Fire("PLAYER_ALIVE")
check(B.shown, "not back after reviving")

-- Mover: en forma normal se ve para acomodarla, se arrastra y se guarda.
G.powerType, G.form, G.mana = 0, 0, 2400
Fire("UPDATE_SHAPESHIFT_FORM")
check(not B.shown, "visible in caster before unlocking")
SlashCmdList.MANADRUIDA("mover")
check(B.shown and B.mouse and B.hint.shown and B.border[2] == 0.82, "unlock")
check(B.text.text == "2400 / 2400", "unlocked text in caster")
Drag(B, "CENTER", 40, -200)
local pos = ManaDruidaDB.position
check(pos and pos[1] == "CENTER" and pos[3] == 40 and pos[4] == -200, "position not saved")
SlashCmdList.MANADRUIDA("mover")
check(not B.shown and not B.mouse and not B.hint.shown and B.border[1] == 0, "lock")
Drag(B, "CENTER", 99, 99)
check(ManaDruidaDB.position[3] == 40, "moved while locked")

-- Tamaño.
SlashCmdList.MANADRUIDA("tamaño 1,5")
check(ManaDruidaDB.scale == 1.5 and B.scale == 1.5, "scale")
SlashCmdList.MANADRUIDA("tamaño 9")
check(ManaDruidaDB.scale == 1.5 and ChatHas("poné un tamaño entre"), "bad scale accepted")
SlashCmdList.MANADRUIDA("")
check(ChatHas("/mana mover") and ChatHas("/mana reiniciar"), "help")

if flavor == "forever" then
	-- Valores secretos en combate: la barra sigue, sin cuentas.
	G.powerType, G.form = 3, 3
	G.mana = Secret()
	Fire("UPDATE_SHAPESHIFT_FORM")
	check(B.shown and B.value == G.mana and B.text.text == "" and B.shifts.text == "" and not B.mark.shown, "secret values")
	G.mana = 1800
	Tick(B, 0.2)
	check(B.text.text == "1800 / 2400" and B.shifts.text == "3 cambios", "back after secret values")
	G.powerType, G.form = 0, 0
	Fire("UPDATE_SHAPESHIFT_FORM")
end
SAVED = ManaDruidaDB
"""

RELOAD = r"""
SetFlavor(FLAVOR)
ManaDruidaDB = SAVED_DB
G.forms = { [3] = 768 }
G.costs = { [768] = { { type = 0, cost = 500 } } }
LoadAddon(ADDON)
local B = ManaDruidaBar
local p = B.points[1]
check(p[1] == "CENTER" and p[2] == UIParent and p[4] == 40 and p[5] == -200, "position not restored")
check(B.scale == 1.5, "scale not restored")
check(not ChatHas("en oso o gato vas a ver tu maná"), "welcome shown again")
SlashCmdList.MANADRUIDA("reiniciar")
p = B.points[1]
check(ManaDruidaDB.position == nil and ManaDruidaDB.scale == nil and p[2] == PlayerFrame and B.scale == 1, "reset")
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
                fails = "\n".join(x for x in (fails, fails2) if x)
            print(f"== {flavor}: {name} -- {'OK' if not fails else 'FALLAS'}")
            if fails:
                ok = False
                for line in fails.split("\n"):
                    print("   FALLA:", line)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
