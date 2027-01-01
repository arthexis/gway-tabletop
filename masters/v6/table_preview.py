"""Offline two-seat visual rehearsal. Four loose cards, never an active user save."""
from copy import deepcopy
import json
from pathlib import Path
import sys

from scene import HERE, PIN, loader, prepare
from compile import compile_rules


def item(name, guid, x, z, label, scale=1, y=1.2, down=False):
    return dict(Name=name, Nickname=label, GUID=guid, Locked=True,
                Transform=dict(posX=x, posY=y, posZ=z, rotX=0, rotY=0,
                               rotZ=180 if down else 0,
                               scaleX=scale, scaleY=scale, scaleZ=scale))


def build(raw, source):
    rules = loader(raw)
    out = prepare(source, rules)
    deck = source['ObjectStates'][0]
    objects = []
    out.update(SaveName='Masters V6 - Ensayo de invocación', Table='Table_Rectangle',
               ObjectStates=objects)
    config = dict(cards={}, slots={}, central='ab0000')
    objects.append(item('Bag', 'ab0000', 0, 0, 'Bolsa · elige una carta'))
    for i, sign in [(1, -1), (2, 1)]:
        color = 'Blanco' if i == 1 else 'Negro · asiento Rojo'
        zone = item('ScriptingTrigger', f'ad000{i}', 0, 8*sign, 'Invocación', 4, 2)
        objects.append(zone)
        label = item('3DText', f'ae000{i}', 0, 10.8*sign, '', 0.6, 1.15)
        label['Transform'].update(rotX=90, rotY=0 if i == 1 else 180)
        label['Text'] = dict(Text=f'INVOCACIÓN · {color}', fontSize=48)
        objects.append(label)
        config[f'bowl{i}'] = f'ab000{i}'
        config[f'tray{i}'] = f'ac000{i}'
        shade = 0.95 if i == 1 else 0.08
        rgb = dict(r=shade, g=shade, b=shade)
        bowl = item('Bag', f'ab000{i}', sign*8, sign*2, color)
        bowl.update(ColorDiffuse=rgb, ContainedObjects=[])
        for n in range(24):
            token = item('BlockSquare', f'b{i}{n:04x}', 0, 0, color, 0.35)
            token.update(Locked=False, ColorDiffuse=rgb)
            bowl['ContainedObjects'].append(token)
        objects.extend([bowl, item('Bag', f'ac000{i}', sign*4, 0, 'Extraídas · '+color, 0.6)])
        for offset, slot in enumerate(([1, 50], [2, 86])[i-1]):
            card = deepcopy(deck['ContainedObjects'][slot-1])
            guid = f'cc{slot:04x}'
            card.update(item('Card', guid, (offset*4-2)+sign*8, sign*8, '', down=True))
            card.update(Locked=False, GMNotes='', Description='', HideWhenFaceDown=True)
            card.setdefault('CustomDeck', deck.get('CustomDeck', {}))
            config['cards'][guid] = i
            config['slots'][str(card['CardID'])] = slot
            objects.append(card)
    def module(name):
        return "(function()\n"+(HERE/name).read_text(encoding='utf8')+"\nend)()"
    def data(value):
        return "JSON.decode([===["+json.dumps(value, ensure_ascii=True)+"]===])"
    rules = rules.replace('No hay botones automáticos de partida habilitados en esta copia.',
        'Ensayo de un Reto. Blanco y Rojo representan blanco y negro. '
        'Arrastra una de tus dos cartas a Invocación. Puedes retirarla antes de confirmar. '
        'Pulsa Confirmar en tu tazón. Azul indica escudo impreso y oro temporal. '
        'No uses otros asientos. Para repetir, carga de nuevo el ensayo original.')
    out['LuaScript'] = '\n'.join([rules, 'local M='+module('engine.lua'),
        'local A='+module('adapter.lua'), 'local C='+data(compile_rules(raw)),
        'C.pin="'+PIN+'"', 'local CONFIG='+data(config),
        (HERE/'visual.lua').read_text(encoding='utf8')])
    return out


if __name__ == '__main__':
    catalog, source, dest = map(Path, sys.argv[1:])
    output = build(catalog.read_bytes(), json.loads(source.read_bytes()))
    with dest.open('x', encoding='utf8') as f:
        json.dump(output, f, ensure_ascii=False)
