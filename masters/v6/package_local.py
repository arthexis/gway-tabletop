"""Build an offline Masters rehearsal from five pinned private inputs."""
import hashlib
import json
from pathlib import Path
import sys
import zipfile

from full import assemble

INPUTS = {
    "Galeria.json": "5427281536eb4bb57a2eac8d899e11d002405eedd83c7a7438bebf29c1c6ab40",
    "Mesa-1.jpg": "ce0c76e4688c2b2ca14d42a284e10176bafb2c71dc7d81873f1c89242caad0ee",
    "Mesa-2.jpg": "9fb3ab780df41bba1f15825ed306e459e04a9092f9960aa4dae64e92ff081d16",
    "Dorso.png": "c18c3f8187ff6058839c1edc65c867d446bcb3a70521a8a464adfd029cf081cc",
    "Mapa-108.json": "129166e86845ab2d7d9da96e75854e94d7daa86ece5bd0163e802a4ef37544d0",
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def build(catalog, source, destination):
    with zipfile.ZipFile(source) as archive:
        files = {k: archive.read(k) for k in INPUTS}
    if {k: digest(v) for k, v in files.items()} != INPUTS:
        raise ValueError("Private gallery mismatch")
    for mode in ("Solo", "Full"):
        scene = assemble(catalog, json.loads(files["Galeria.json"]), solo=mode == "Solo")
        files[mode + ".json"] = json.dumps(scene, ensure_ascii=False).encode()
    files["prepare_local.py"] = Path(__file__).with_name("prepare_local.py").read_bytes()
    files["LEEME.txt"] = """Masters V6.2 · Solo privado. Extrae en carpeta nueva.
py -3 prepare_local.py solo "RUTA/TS_Save_N.json"
Usa Saves y una ranura N libre. Mantén los archivos en esta carpeta.
Ocupa Blanco y deja Rojo libre. Pulsa Iniciar Reto. Arrastra a la plaza dorada.
Para retirar, vuelve a la fila propia. Confirma con Iniciar Reto.
No compartas guardados. Full es experimental y la recarga puede mostrar caras
antes de que se active Global. No usar con otros jugadores.
""".encode()
    files["SHA256.json"] = json.dumps({k: digest(v) for k, v in files.items()}, indent=2).encode()
    with zipfile.ZipFile(destination, "x") as archive:
        for name, data in sorted(files.items()):
            info = zipfile.ZipInfo(name)
            info.create_system = 3
            archive.writestr(info, data, compress_type=zipfile.ZIP_DEFLATED, compresslevel=6)
    print(digest(destination.read_bytes()))


if __name__ == "__main__":
    catalog, source, destination = map(Path, sys.argv[1:])
    build(catalog.read_bytes(), source, destination)
