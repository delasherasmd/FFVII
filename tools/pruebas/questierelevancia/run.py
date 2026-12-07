"""Pruebas de Questie Relevancia con las bases reales de Questie (Lua 5.1 con lupa).

Uso:
    python3 tools/pruebas/questierelevancia/run.py QuestieRelevancia <carpeta de questiedb>

La carpeta de questiedb es una copia de github.com/Questie/questiedb con data/Forever,
data/Classic y support.
"""
import sys
from pathlib import Path
import lupa.lua51 as lua51

HERE = Path(__file__).resolve().parent
ADDON = Path(sys.argv[1]).resolve()
QDB = Path(sys.argv[2]).resolve()

FLAVORS = {
    "forever": (QDB / "data/Forever/foreverQuestDB.lua", QDB / "data/Forever/foreverItemDB.lua",
                QDB / "support/Forever/QuestXP/xpDB-classic.lua", QDB / "support/Forever/Zones/dungeons.lua"),
    "era": (QDB / "data/Classic/classicQuestDB.lua", QDB / "data/Classic/classicItemDB.lua",
            QDB / "support/QuestXP/xpDB-classic.lua", QDB / "support/Zones/dungeons.lua"),
}
# nivel, clase, bit de clase, zona, talentos
SCENARIOS = [
    (10, "WARRIOR", 1, 12, (5, 0, 0)),
    (24, "MAGE", 128, 10, (0, 0, 14)),
    (35, "PALADIN", 2, 33, (0, 0, 25)),
    (18, "ROGUE", 8, 40, (0, 9, 0)),
]

total = 0
for flavor, (quest_db, item_db, xp_db, dungeons) in FLAVORS.items():
    for level, cls, bit, zone, talents in SCENARIOS:
        lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        lua.execute((HERE / "mock.lua").read_text())
        if flavor == "era":
            lua.execute("Questie.IsForever = false")
        try:
            lua.execute((HERE / "setup.lua").read_text(), str(quest_db), str(item_db), str(xp_db), str(dungeons),
                        str(ADDON / "StatsData.lua"))
            report, failures = lua.execute((HERE / "scenario.lua").read_text(), str(ADDON), level, cls, bit, zone,
                                           lua.table_from(list(talents)))
            lines, fails = list(report.values()), list(failures.values())
        except Exception as e:  # noqa: BLE001
            lines, fails = [], [f"crash: {e}"]
        print(f"\n===== {flavor}: nivel {level} {cls} zona {zone} =====")
        print("\n".join(lines))
        print(f"-- {'OK' if not fails else str(len(fails)) + ' FALLAS'}")
        for f in fails[:15]:
            print("   FALLA:", f)
        total += len(fails)
sys.exit(1 if total else 0)
