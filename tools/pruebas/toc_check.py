"""Revisa los .toc de un addon: uno para Forever, uno para Classic Era y el de respaldo.

Forever lee <Addon>_Forever.toc y Classic Era <Addon>_Vanilla.toc (igual que Questie).
Uso: python3 tools/pruebas/toc_check.py ManaDruida Pendientes
"""
import re
import sys
from pathlib import Path

ESPERADO = {"_Forever": {"16001"}, "_Vanilla": {"11508", "11509"}, "": {"16001", "11508", "11509"}}
SOLO_FOREVER = {"_Forever": {"16001"}, "": {"16001"}}  # addons que son solo para Forever


def campos(path):
    texto = path.read_bytes()
    assert not texto.startswith(b"\xef\xbb\xbf"), f"{path}: tiene BOM"
    assert b"\r" not in texto, f"{path}: tiene CRLF"
    texto = texto.decode("utf-8")
    meta = dict(re.findall(r"^## ([^:]+):\s*(.*)$", texto, re.M))
    archivos = [l.strip() for l in texto.splitlines() if l.strip() and not l.startswith("#")]
    return meta, archivos


def revisar(carpeta):
    carpeta = Path(carpeta)
    nombre = carpeta.name
    vistos = {}
    esperado = SOLO_FOREVER if not (carpeta / f"{nombre}_Vanilla.toc").exists() and "11508" not in (carpeta / f"{nombre}.toc").read_text(encoding="utf-8") else ESPERADO
    for sufijo, interfaces in esperado.items():
        toc = carpeta / f"{nombre}{sufijo}.toc"
        assert toc.exists(), f"falta {toc}"
        meta, archivos = campos(toc)
        got = {x.strip() for x in meta.get("Interface", "").split(",")}
        assert got == interfaces, f"{toc}: Interface {got} en vez de {interfaces}"
        for a in archivos:
            assert (carpeta / a.replace("\\", "/")).exists(), f"{toc}: lista {a}, que no existe"
        vistos[sufijo] = ({k: v for k, v in meta.items() if k != "Interface"}, archivos)
    base = vistos[""]
    for sufijo, datos in vistos.items():
        assert datos == base, f"{nombre}{sufijo}.toc no coincide con {nombre}.toc"
    sobrantes = sorted(p.name for p in carpeta.glob("*.toc") if p.stem[len(nombre):] not in esperado)
    assert not sobrantes, f"{nombre}: .toc de más {sobrantes}"
    print(f"== {nombre}: OK ({base[0].get('Version')})")


for c in sys.argv[1:]:
    revisar(c)
