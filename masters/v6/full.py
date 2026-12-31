"""Build an isolated two-seat local scene. No network or installed saves."""
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import sys
from scene import HERE
from table_preview import build, item


def assemble(raw, source, *, solo=False):
    out = build(raw, source)
    if out.get('XmlUI'):
        raise ValueError('Expected empty Global UI')
    out['XmlUI']=''.join(f"""
<Panel id="inspect{seat}" visibility="{seat}" active="false" rectAlignment="LowerLeft"
       offsetXY="18 320" width="390" height="146" color="#102134F7" raycastTarget="false">
  <Text id="heading{seat}" rectAlignment="UpperLeft" offsetXY="14 -6" width="364"
        height="34" color="#F9D489" fontSize="21" fontStyle="Bold" alignment="MiddleLeft"
        raycastTarget="false" supportRichText="false"/>
  <Text id="effect{seat}" rectAlignment="UpperLeft" offsetXY="14 -41" width="362"
        height="100" fontSize="18" color="#FFFFFF" alignment="UpperLeft"
        raycastTarget="false" supportRichText="false"/>
</Panel>""" for seat in (['White'] if solo else ['White','Red']))
    out['SaveName'] = 'Masters V6 · partida privada · ensayo'
    objects = [o for o in out['ObjectStates'] if o['Name'] != 'Card']
    out['ObjectStates'] = objects
    for o in objects:
        if o['Name']=='3DText':
            o['Transform']['posZ']=10.1 if o['Transform']['posZ']>0 else -10.1
        if o['Name']=='ScriptingTrigger':
            o['Transform'].update(scaleX=10,scaleZ=3)
        if o['GUID'] in ('ab0001','ab0002'):
            seat = int(o['GUID'][-1])
            template=o['ContainedObjects'][0]
            o['ContainedObjects']=[dict(template,GUID=f'b{seat}{n:04x}') for n in range(420)]
    deck=source['ObjectStates'][0]
    for k,c in enumerate(deck['ContainedObjects'],1):
        card=deepcopy(c)
        card.update(item('Card', f'f0{k:04x}', (k%18-9)*0.65, (k//18-3)*0.85,
                         '',0.15,1.3,True))
        card.update(Hands=False, Description='', GMNotes='', HideWhenFaceDown=True, Sticky=False)
        objects.append(card)
    code=out['LuaScript'].split('local CONFIG=')[0]
    start=code.index('CONTROLES')
    end=code.index('V6 · catálogo',start)
    code=code[:start]+"""CONTROLES · DOS ASIENTOS PRIVADOS
Ocupen Blanco y Rojo. Pulsa Iniciar exhibición frente a la bolsa central.
Elige una de las nueve cartas privadas con + o suéltala en una plaza.
Usa − para retirarla. Confirma con Iniciar exhibición en tu lado. Tras elegir ambos, juega desde tu fila de la misma manera.
Las cartas comprometidas se revelan juntas. Azul indica escudos impresos y oro
temporales. Espera a que termine la animación. Las cartas del Archivo están a
la izquierda. Pasa el cursor por una carta propia visible o pública para leer su efecto.
No cambies de asiento. Una discrepancia de inventario pausa el ensayo.
Solo para pruebas privadas locales. El anfitrión puede inspeccionar el guardado.

"""+code[end:]
    legacy=(HERE/'official_v6_1.txt').read_text(encoding='utf8').rstrip('\n')
    if hashlib.sha256(legacy.encode()).hexdigest()!='b05dc8fc762d7628781903a64a79e284ff95d16581462d87cb5ef293a7251579':
        raise ValueError('Unexpected previous rulebook')
    header,rest=code.split('local body=[===[',1)
    body,tail=rest.split(']===]',1)
    digest=hashlib.sha256(body.encode()).hexdigest()
    body+='\nNotebook V6.2 · SHA256 del contenido '+digest
    code=header+'local body=[===['+body+']===]'+tail.replace(
        'local previous=nil','local previous=[===['+legacy+']===]',1)
    if solo:
        out['SaveName']='Masters V6 · Solitario · prueba privada'
        prefix,rest=code.split('local body=[===[',1)
        _,suffix=rest.split(']===]',1)
        body=body.split('CONTROLES')[0]+"""CONTROLES · SOLITARIO LOCAL
Juega en Blanco y deja Rojo libre. Pulsa Iniciar exhibición frente al centro.
Elige una de las nueve cartas de tu fila con + o suéltala en una plaza. Antes de
confirmar puedes retirarla con −. En los turnos siguientes selecciona de tu mano.
La computadora juega las fichas rojas. Antes de tu decisión elige por Poder,
después por Escudos y finalmente por ID ascendente. Usa las ranuras disponibles.
Las cartas se revelan juntas. Espera los retornos antes de jugar de nuevo.
Azul indica escudos impresos y oro temporales. Guarda en una ranura nueva.
Pasa el cursor por tus cartas visibles o las públicas para leer el efecto.
La partida es local y el guardado contiene ambas manos. No lo compartas.

V6 · catálogo"""+body.split('V6 · catálogo',1)[1].split('\nNotebook V6.2')[0]
        body+='\nNotebook V6.2 · Solitario · '+hashlib.sha256(body.encode()).hexdigest()
        code=prefix+'local body=[===['+body+']===]'+suffix
    rules=json.loads(raw)['cards']
    text={str(int(c['id'])):c['name']+' · '+c['effect_text'] for c in rules}
    encoded=json.dumps(text,ensure_ascii=False)
    if ']===]' in encoded:
        raise ValueError('unsafe text')
    code+='local CARD_IDS=JSON.decode([===['+json.dumps(deck['DeckIDs'])+']===])\n'
    code+='local labels=JSON.decode([===['+encoded+']===])\n'
    code+='local buildHost=(function()\n'+(HERE/'host.lua').read_text()+'\nend)()\n'
    if solo:
        code+='local solo=(function()\n'+(HERE/'solo.lua').read_text()+'\nend)()\n'
    else:
        code+='local solo=nil\n'
    out['LuaScript']=code+(HERE/'full.lua').read_text(encoding='utf8')
    return out


if __name__=='__main__':
    solo=sys.argv[1:2]==['--solo']
    catalog,source,dest=map(Path,sys.argv[2:] if solo else sys.argv[1:])
    with dest.open('x',encoding='utf8') as f:
        json.dump(assemble(catalog.read_bytes(),json.loads(source.read_bytes()),solo=solo),f,ensure_ascii=False)
