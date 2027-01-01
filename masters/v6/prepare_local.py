"""Verify local assets and create a fresh TTS save. Never starts TTS."""
import hashlib
import json
from pathlib import Path
import sys


def prepare(folder, mode, destination):
    manifest=json.loads((folder/'SHA256.json').read_bytes())
    files={'Mesa-1.jpg','Mesa-2.jpg','Dorso.png'}
    template={'solo':'Solo.json','mesa':'Full.json','galeria':'Galeria.json'}[mode]
    for name in sorted(files | {template}):
        if hashlib.sha256((folder/name).read_bytes()).hexdigest()!=manifest[name]:
            raise ValueError('Checksum mismatch: '+name)
    scene=json.loads((folder/template).read_bytes())
    def visit(o):
        for spec in o.get('CustomDeck',{}).values():
            for key in ('FaceURL','BackURL'):
                if spec[key] not in files:
                    raise ValueError('Unexpected local path')
                spec[key]=(folder/spec[key]).as_uri()
        for child in o.get('ContainedObjects',[]):
            visit(child)
    for obj in scene['ObjectStates']:
        visit(obj)
    payload=json.dumps(scene,ensure_ascii=False).encode()
    with destination.open('xb') as f:
        f.write(payload)
    return hashlib.sha256(payload).hexdigest()


if __name__=='__main__':
    if len(sys.argv)!=3:
        raise SystemExit('py -3 prepare_local.py solo|mesa|galeria PATH_TO_NEW_SAVE.json')
    print(prepare(Path(__file__).resolve().parent,sys.argv[1],Path(sys.argv[2])))
