"""Pruebas de Gráficos al Máximo con una simulación de WoW Forever (Lua 5.1 con lupa).

Uso:
    python3 tools/pruebas/graficosmax/run.py GraficosMax
"""
import sys
from pathlib import Path
import lupa.lua51 as lua51

HERE = Path(__file__).resolve().parent
ADDON = Path(sys.argv[1]).resolve() / "GraficosMax.lua"

COMMON = r"""
local fails = {}
function check(cond, msg) if not cond then fails[#fails + 1] = msg end end
function result() return fails, table.concat(T.chat, "\n") end
"""

SCENARIOS = {
    # Placa sobrada: todo al máximo, nada se baja y sube la escala de render.
    "placa sobrada": r"""
GPU.cost = 0.25
LoadAddon(ADDON)
check(ChatHas("/graficos en un lugar tranquilo"), "no login hint")
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(400, Finished), "did not finish")
check(CVARS.graphicsQuality == "9", "quality not max")
check(CVARS.graphicsShadowQuality == "5" and CVARS.graphicsLightMode == "3" and CVARS.shadowrt == "3", "not max")
check(CVARS.graphicsParticleDensity == "4", "particles should be 4 with secondary lighting, got " .. CVARS.graphicsParticleDensity)
check(CVARS.graphicsTextureResolution == "2" and CVARS.graphicsPBRLiquidDetail == "2", "textures/water not max")
check(CVARS.graphicsViewDistance == "9" and CVARS.graphicsGroundClutter == "9", "distance not max")
check(CVARS.MSAAQuality == "3" and CVARS.ffxAntiAliasingMode == "4" and CVARS.msaaAlphaTest == "1", "AA not max")
check(CVARS.textureFilteringMode == "5" and CVARS.vrsValar == "0" and CVARS.physicsLevel == "2", "extras")
check(CVARS.RenderScale == "1.25", "render scale should stay at 1.25, got " .. CVARS.RenderScale)
check(CVARS.raidGraphicsQuality == "9" and CVARS.raidGraphicsLightMode == "3" and CVARS.raidGraphicsShadowQuality == "5", "raid not copied")
check(ChatHas("Te sobra placa") and ChatHas("no llega"), "upscale messages")
check(ChatHas("RTX 3070") and not ChatHas("Intel%(R%) UHD"), "gpu name")
check(ChatHas("texturas HD para descargar"), "HD download hint")
""",
    # Placa media: baja primero lo más caro hasta pasar 57 FPS.
    "placa media": r"""
GPU.cost = 1.0
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(600, Finished), "did not finish")
local fps = ModelFPS()
check(fps >= 57, "final fps too low: " .. fps)
check(CVARS.shadowrt == "0", "RT should be off")
check(CVARS.graphicsLightMode == "1", "light mode should be 1, got " .. CVARS.graphicsLightMode)
check(CVARS.MSAAQuality == "0" and CVARS.ffxAntiAliasingMode == "4", "MSAA should be off and CMAA2 kept")
check(CVARS.graphicsShadowQuality == "5" and CVARS.graphicsViewDistance == "9", "cheap settings should stay max")
check(ChatHas("Cambios: .*Sombras con trazado de rayos Altas → Apagadas"), "change summary")
check(CVARS.raidGraphicsLightMode == "1", "raid light mode should follow")
""",
    # Procesador al límite: bajar no ayuda, así que todo vuelve al máximo.
    "procesador": r"""
GPU.cost = 0.5
GPU.cpuFps = 45
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(900, Finished), "did not finish")
check(T.now < 70, "took too long when the CPU is the limit: " .. T.now)
check(not ChatHas("No hizo falta bajar nada"), "contradictory message")
check(CVARS.shadowrt == "3" and CVARS.graphicsLightMode == "3" and CVARS.MSAAQuality == "3", "should stay max")
check(CVARS.graphicsShadowQuality == "5" and CVARS.graphicsSSAO == "4", "should stay max 2")
check(ChatHas("procesador"), "no CPU message")
check(ChatHas("no ayuda"), "no revert messages")
""",
    # Placa floja y procesador justo: baja lo que ayuda y corta cuando ya nada cambia.
    "placa y procesador": r"""
GPU.cost = 1.0
GPU.cpuFps = 48
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(900, Finished), "did not finish")
check(CVARS.shadowrt == "0" and CVARS.MSAAQuality == "2", "should keep the helpful changes")
check(CVARS.graphicsShadowQuality == "5" and CVARS.graphicsViewDistance == "9", "lowered things that do not help")
check(ChatHas("el resto lo frena el procesador"), "final message")
""",
    # Placa sin trazado de rayos, MSAA hasta 4x, sin CMAA 2 y sombras hasta Ultra.
    "placa limitada": r"""
GPU.cost = 0.3
GPU.rt = false
GPU.name = "AMD Radeon RX 5700"
MSAA = { "1", 2, 0, "2", 4, 0 }
CMAA2 = false
QUALITY_LIMIT.graphicsShadowQuality = 4
FEATURES.IsSecondaryLightingSupported = false
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("todo")
check(CVARS.shadowrt == "0", "RT set on non-RT gpu")
check(CVARS.MSAAQuality == "2" and CVARS.ffxAntiAliasingMode == "3", "AA limits")
check(CVARS.graphicsShadowQuality == "4", "shadow limit")
check(CVARS.graphicsParticleDensity == "5", "particles 5 without secondary lighting")
check(CVARS.graphicsLightMode == ORIGINAL.graphicsLightMode, "light mode touched without support")
check(ChatHas("sin medir"), "todo message")
""",
    # Combate y pantalla de carga: pausa y sigue después.
    "pausas": r"""
GPU.cost = 1.0
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
RunFrames(2)
T.combat = true
Fire("PLAYER_REGEN_DISABLED")
check(ChatHas("En pausa por combate"), "no pause message")
local before = T.sets
RunFrames(60)
check(T.sets == before and not Finished(), "worked during combat")
Fire("LOADING_SCREEN_ENABLED")
Fire("LOADING_SCREEN_DISABLED")
check(not ChatHas("Retomo la medición"), "resumed in combat")
T.combat = false
Fire("PLAYER_REGEN_ENABLED")
check(ChatHas("Retomo la medición"), "did not resume")
check(RunFrames(600, Finished), "did not finish after pause")
check(ModelFPS() >= 57, "fps after pause")
""",
    # Ventana atrás: los FPS quedan en el tope de fondo y vuelve a medir.
    "segundo plano": r"""
GPU.cost = 0.25
LoadAddon(ADDON)
T.background = true
SlashCmdList.GRAFICOSMAX("")
RunFrames(12)
check(ChatHas("segundo plano"), "background not detected")
T.background = false
check(RunFrames(400, Finished), "did not finish")
check(CVARS.shadowrt == "3" and CVARS.graphicsLightMode == "3", "lowered because of background")
""",
    # Tope de FPS en 60 con objetivo 60: 60 alcanza.
    "tope 60": r"""
GPU.cost = 0.4
CVARS.useMaxFPS = "1"
CVARS.maxFPS = "60"
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(400, Finished), "did not finish")
check(CVARS.shadowrt == "3" and CVARS.graphicsLightMode == "3", "lowered although capped fps reached")
check(CVARS.RenderScale == "1", "upscaled with capped fps")
""",
    # Objetivo más bajo: baja menos.
    "objetivo 40": r"""
GPU.cost = 1.0
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("objetivo 40")
check(GraficosMaxDB.target == 40, "target not saved")
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(600, Finished), "did not finish")
check(ModelFPS() >= 38, "fps below target 40")
check(CVARS.graphicsLightMode ~= "1" or CVARS.MSAAQuality ~= "0", "lowered as much as for 60")
SlashCmdList.GRAFICOSMAX("objetivo 5")
check(ChatHas("entre 20 y 360"), "bad target accepted")
""",
    # Deshacer: todo vuelve a como estaba.
    "deshacer": r"""
GPU.cost = 1.0
HD_INSTALLED = true
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
check(RunFrames(600, Finished), "did not finish")
check(CVARS.useHighResTextures == "1" and ChatHas("reiniciar"), "HD textures")
SlashCmdList.GRAFICOSMAX("info")
check(ChatHas("Iluminación secundaria %(Secondary Lighting%)"), "info lines")
SlashCmdList.GRAFICOSMAX("deshacer")
RunFrames(2)
local same = true
for k, v in pairs(ORIGINAL) do if CVARS[k] ~= v then same = false; check(false, "not restored: " .. k .. " " .. CVARS[k] .. " vs " .. v) end end
check(ChatHas("Volví a los gráficos"), "undo message")
SlashCmdList.GRAFICOSMAX("deshacer")
check(ChatHas("No hay nada que deshacer"), "second undo")
""",
    # Parar a mitad, sin rayos, ayuda y errores.
    "comandos": r"""
GPU.cost = 1.0
LoadAddon(ADDON)
SlashCmdList.GRAFICOSMAX("")
RunFrames(20)
SlashCmdList.GRAFICOSMAX("")
check(ChatHas("Ya estoy ajustando"), "double start")
SlashCmdList.GRAFICOSMAX("parar")
check(ChatHas("Corté el ajuste"), "stop")
check(CVARS.raidGraphicsQuality == "9", "raid copied on stop")
local sets = T.sets
RunFrames(30)
check(T.sets == sets, "kept working after stop")
SlashCmdList.GRAFICOSMAX("rayos")
check(CVARS.shadowrt == "0" and GraficosMaxDB.noRT, "rayos off")
SlashCmdList.GRAFICOSMAX("todo")
check(CVARS.shadowrt == "0", "RT came back with noRT")
SlashCmdList.GRAFICOSMAX("ayuda")
check(ChatHas("/graficos deshacer"), "help")
check(not ChatHas("algo falló"), "error in a command")
T.combat = true
SlashCmdList.GRAFICOSMAX("")
check(ChatHas("Salí de combate primero"), "combat start")
""",
}

total = 0
for name, code in SCENARIOS.items():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute((HERE / "mock.lua").read_text())
    lua.globals().ADDON = str(ADDON)
    try:
        fails, chat = lua.execute(COMMON + code + "\nreturn result()")
        fails = list(fails.values())
    except Exception as e:  # noqa: BLE001
        fails, chat = [f"crash: {e}"], ""
    print(f"\n===== {name}: {'OK' if not fails else str(len(fails)) + ' FALLAS'}")
    for f in fails:
        print("   FALLA:", f)
    if "-v" in sys.argv or fails:
        print("\n".join("   | " + line for line in chat.splitlines()))
    total += len(fails)
sys.exit(1 if total else 0)
