"""Add only the native Notebook loader to a fresh private art scene."""
import hashlib
import json
import sys
from pathlib import Path

from compile import compile_rules, PIN as SOURCE

HERE = Path(__file__).parent
PIN = "0bfc3516aeae6a2fd58d6c3938a0e6de68c6cb050397f93bd00305a30f0ee8c2"


def loader(raw):
    projection = json.dumps(compile_rules(raw), sort_keys=True, separators=(',', ':')).encode()
    if hashlib.sha256(projection).hexdigest() != PIN:
        raise ValueError("projection mismatch")
    engine = hashlib.sha256((HERE / "engine.lua").read_bytes()).hexdigest()
    rules = (HERE / "reglas.txt").read_text(encoding="utf8")
    body = f"{rules}\nV6 · catálogo {SOURCE}\nproyección {PIN}\nmotor de referencia {engine}"
    if ']===]' in body:
        raise ValueError("unexpected literal boundary")
    return """local title="Masters V6 · Reglas"
local body=[===[""" + body + """]===]
function onLoad()
    for _,tab in ipairs(Notes.getNotebookTabs()) do
        if tab.title==title then
            if tab.color~='Grey' or tab.body~=body then
                print('Masters V6: conflicto de Notebook. Se conserva la nota existente.')
            end
            return
        end
    end
    Notes.addNotebookTab({title=title,body=body,color='Grey'})
end
"""


def prepare(scene, script):
    objects = scene["ObjectStates"]
    if scene.get("LuaScript") or scene.get("LuaScriptState") or len(objects) != 1:
        raise ValueError("expected pristine art-only scene")
    deck = objects[0]
    ids = deck["DeckIDs"]
    if len(ids) != 108 or len(set(ids)) != 108:
        raise ValueError("expected 108 distinct card IDs")
    if [card["CardID"] for card in deck["ContainedObjects"]] != ids:
        raise ValueError("deck order mismatch")
    if any(obj.get("LuaScript") for obj in [deck, *deck["ContainedObjects"]]):
        raise ValueError("scripted object")
    return dict(scene, SaveName="Masters V6 - Reglamento privado", LuaScript=script)


if __name__ == "__main__":
    catalog, source, dest = map(Path, sys.argv[1:])
    output = prepare(json.loads(source.read_bytes()), loader(catalog.read_bytes()))
    with dest.open("x", encoding="utf8") as f:
        json.dump(output, f, ensure_ascii=False)
