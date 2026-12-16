"""Pruebas de Pendientes con una simulación de la interfaz de WoW (Lua 5.1 con lupa).

Uso:
    python3 tools/pruebas/pendientes/run.py Pendientes
"""
import sys
from pathlib import Path
import lupa.lua51 as lua51

HERE = Path(__file__).resolve().parent
ADDON = Path(sys.argv[1]).resolve() / "Pendientes.lua"

TEST = r"""
local fails = {}
local function check(cond, msg) if not cond then fails[#fails + 1] = msg end end
local function texts()
	local out = {}
	for _, box in ipairs(VisibleRows()) do out[#out + 1] = box:GetText() end
	return table.concat(out, "|")
end

LoadAddon(ADDON)
check(PendientesDB and #PendientesDB.items == 0, "db not ready")
check(not ChatHas("tenés"), "login message with an empty list")

-- Abrir: lista vacía con su aviso.
SlashCmdList.PENDIENTES("")
local F = PendientesFrame
check(F and F:IsShown(), "window did not open")
check(UISpecialFrames[1] == "PendientesFrame", "not closable with Esc")
check(F.empty:IsShown() and F.counter:GetText() == "", "empty state")
check(not F.clear:IsEnabled(), "clear enabled with nothing done")

-- Agregar con Enter: el cuadro queda vacío y con foco para seguir escribiendo.
Type(F.input, "  Comprar pociones  ")
Press(F.input, "Enter")
check(texts() == "Comprar pociones", "add with Enter: " .. texts())
check(F.input:GetText() == "" and F.input:HasFocus(), "input not cleared or lost focus")
Type(F.input, "Entrenar")
Press(F.input, "Enter")
-- Agregar con el botón.
Type(F.input, "Vender cosas grises")
F.add:Click()
check(texts() == "Comprar pociones|Entrenar|Vender cosas grises", "add with button: " .. texts())
check(not F.empty:IsShown() and F.counter:GetText() == "0 de 3 hechas", "counter: " .. F.counter:GetText())
-- Enter con el cuadro vacío no agrega y suelta el foco.
Type(F.input, "   ")
Press(F.input, "Enter")
check(#PendientesDB.items == 3 and not F.input:HasFocus(), "empty item added or focus kept")

-- Tildar.
local rows = VisibleRows()
rows[2].parent.check:Click()
check(PendientesDB.items[2].done == true, "check did not mark done")
check(rows[2].color[1] == 0.5, "done item not gray")
check(F.counter:GetText() == "1 de 3 hechas" and F.clear:IsEnabled(), "counter after check")
rows[2].parent.check:Click()
check(PendientesDB.items[2].done == false and rows[2].color[1] == 1, "uncheck")

-- Editar un renglón ahí mismo.
Type(rows[1], "Comprar pociones de maná")
Press(rows[1], "Enter")
check(PendientesDB.items[1].text == "Comprar pociones de maná" and not rows[1]:HasFocus(), "edit row")
-- Dejarlo vacío lo borra.
Type(rows[3], "")
Press(rows[3], "Enter")
check(texts() == "Comprar pociones de maná|Entrenar", "empty row not removed: " .. texts())

-- Borrar con la cruz.
SlashCmdList.PENDIENTES("Hablar con el maestro")
check(ChatHas("agregado: Hablar con el maestro"), "slash add message")
check(texts() == "Comprar pociones de maná|Entrenar|Hablar con el maestro", "slash add while open: " .. texts())
VisibleRows()[2].parent.delete:Click()
check(texts() == "Comprar pociones de maná|Hablar con el maestro", "delete: " .. texts())

-- Borrar hechas.
VisibleRows()[1].parent.check:Click()
F.clear:Click()
check(texts() == "Hablar con el maestro", "clear done: " .. texts())
check(F.counter:GetText() == "0 de 1 hechas", "counter after clear")

-- Borrar mientras se edita otro renglón vacío no borra de más.
SlashCmdList.PENDIENTES("Uno")
SlashCmdList.PENDIENTES("Dos")
rows = VisibleRows()
Type(rows[2], "")
rows[3].parent.delete:Click()
check(#PendientesDB.items == 1 and PendientesDB.items[1].text == "Hablar con el maestro", "delete during edit: wrong items left")

-- Muchos renglones.
for i = 1, 40 do SlashCmdList.PENDIENTES("Cosa " .. i) end
check(#VisibleRows() == 41, "rows for a long list: " .. #VisibleRows())
check(F.content:GetHeight() == 41 * 24, "content height")

-- Arrastrar la agarradera: la lista se reacomoda mientras se mueve el mouse.
local function order(n)
	local out = {}
	for i = 1, n do out[i] = PendientesDB.items[i].text end
	return table.concat(out, "|")
end
F.content.top, F.scroll.top, F.scroll.bottom, F.scroll.range = 500, 500, 100, 41 * 24 - 400
rows = VisibleRows()
T.mouseDown = true
rows[1].parent.grip.scripts.OnMouseDown(rows[1].parent.grip, "LeftButton")
check(rows[1].parent.moving:IsShown(), "dragged row not highlighted")
T.cursorY = 500 - 2.5 * 24
Tick(F.dragger)
check(order(4) == "Cosa 1|Cosa 2|Hablar con el maestro|Cosa 3", "drag down: " .. order(4))
check(rows[3].parent.moving:IsShown() and not rows[1].parent.moving:IsShown(), "highlight did not follow")
T.cursorY = 500 - 1.5 * 24
Tick(F.dragger)
check(order(3) == "Cosa 1|Hablar con el maestro|Cosa 2", "drag back up: " .. order(3))
T.mouseDown = false
rows[1].parent.grip.scripts.OnMouseUp(rows[1].parent.grip, "LeftButton")
check(not rows[2].parent.moving:IsShown() and not F.dragger:IsShown(), "drag did not end")
T.cursorY = 500 - 10 * 24
Tick(F.dragger)
check(order(3) == "Cosa 1|Hablar con el maestro|Cosa 2", "moved after release")
-- Cerca del borde de abajo se desplaza sola; muy abajo va al final.
T.mouseDown = true
rows[2].parent.grip.scripts.OnMouseDown(rows[2].parent.grip, "LeftButton")
T.cursorY = 90
Tick(F.dragger, 0.5)
check(F.scroll.scrollValue == 120, "no autoscroll: " .. tostring(F.scroll.scrollValue))
T.cursorY = -5000
Tick(F.dragger)
check(PendientesDB.items[41].text == "Hablar con el maestro", "drag to the end")
-- Soltar el botón fuera de la agarradera también termina.
T.mouseDown = false
Tick(F.dragger)
check(not F.dragger:IsShown(), "drag did not end when the button was released elsewhere")
-- Arrastrar mientras se escribe guarda lo escrito.
rows = VisibleRows()
Type(rows[1], "Cosa uno")
T.mouseDown = true
rows[2].parent.grip.scripts.OnMouseDown(rows[2].parent.grip, "LeftButton")
check(PendientesDB.items[1].text == "Cosa uno" and not rows[1]:HasFocus(), "edit lost when dragging")
T.mouseDown = false
Tick(F.dragger)
-- Volver al orden para lo que sigue.
table.sort(PendientesDB.items, function(a, b) return a.text == "Hablar con el maestro" and b.text ~= a.text end)
Pendientes_Toggle(); Pendientes_Toggle()

-- Cerrar y volver a abrir; mover guarda la posición.
F.scripts.OnDragStart(F)
F:ClearAllPoints()
F:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -120)
F.scripts.OnDragStop(F)
check(PendientesDB.position and PendientesDB.position[3] == 100, "position not saved")
Pendientes_Toggle()
check(not F:IsShown(), "toggle did not close")
Pendientes_Toggle()
check(F:IsShown(), "toggle did not reopen")

-- Ayuda y textos de las teclas.
SlashCmdList.PENDIENTES("ayuda")
check(ChatHas("Keybindings"), "help")
check(BINDING_NAME_PENDIENTES_TOGGLE and BINDING_HEADER_PENDIENTES, "binding names")
return fails, PendientesDB
"""

RELOAD = r"""
local saved = ...
local fails = {}
local function check(cond, msg) if not cond then fails[#fails + 1] = msg end end
PendientesDB = saved
LoadAddon(ADDON)
check(ChatHas("tenés 41 pendientes"), "login reminder")
Pendientes_Toggle()
check(#VisibleRows() == 41 and VisibleRows()[1]:GetText() == "Hablar con el maestro", "items not restored")
check(PendientesFrame.points[1][4] == 100, "position not restored")
return fails
"""

lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.execute((HERE / "mock.lua").read_text())
lua.globals().ADDON = str(ADDON)
fails, saved = lua.execute(TEST)
fails = list(fails.values())

# Guardar la base como texto y cargarla en otro Lua, como hace el juego al volver a entrar.
saved_source = lua.eval("""function(v)
    local function s(x)
        if type(x) == "table" then
            local parts = {}
            for k, y in pairs(x) do parts[#parts + 1] = "[" .. s(k) .. "]=" .. s(y) end
            return "{" .. table.concat(parts, ",") .. "}"
        elseif type(x) == "string" then return string.format("%q", x) end
        return tostring(x)
    end
    return "return " .. s(v)
end""")(saved)
lua2 = lua51.LuaRuntime(unpack_returned_tuples=True)
lua2.execute((HERE / "mock.lua").read_text())
lua2.globals().ADDON = str(ADDON)
fails2 = list(lua2.execute(RELOAD, lua2.execute(saved_source)).values())

for label, items in (("uso", fails), ("volver a entrar", fails2)):
    print(f"===== {label}: {'OK' if not items else str(len(items)) + ' FALLAS'}")
    for f in items:
        print("   FALLA:", f)
chat = lua.eval("table.concat(T.chat, '\\n')")
if "-v" in sys.argv:
    print(chat)
sys.exit(1 if fails or fails2 else 0)
