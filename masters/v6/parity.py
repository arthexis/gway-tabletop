"""Private V6 reference playback. No extracted scripts, no private output."""
import gzip
import hashlib
import json
import random
import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from compile import compile_rules, CSV_PIN
from test import lua

ZIP_PIN = '176544ac80954af69fe4c90d8c7c27fa66f33a32b0ff801d3d0a712430b8cc6f'
TRACE_PIN = '841aa1e81c75ee529a1fa3a2448b42105735b5aaab7d9709768e33239d630fae'
PACKAGE_PIN = 'c4aee0a459659051d57b70d4826495878ed0f7930df6b5fdf9a32f34179e1950'


def fixture(r):
    deck = list(range(1,109))
    random.Random(f"{r['seed']}:deal").shuffle(deck)
    tape = dict(untilTurn=r["events"][-1]["round"], tokens=[], discard=[], kill=[], recover=[])
    expected, commits = [], []
    for e in r['events']:
        kind = e['event']
        i = e.get('seat',0)+1
        if kind == 'commit':
            commits.append([i,e['selection']])
        elif kind == 'token':
            tape['tokens'].append(i)
            expected.append(['extract',i,e['circle'] or 0])
        elif kind == 'discarded':
            tape['discard'].append(e['card'])
        elif kind == 'recover':
            tape['recover'].append(e['card'])
        elif kind == 'destroy_batch':
            parent = r['events'][e['parent_id']-1]
            if parent['event']=='destroy_intent' and r['events'][parent['parent_id']-1].get('source')==57:
                continue  # all highest Power targets are deterministic
            if parent['event']=='destroy_intent' or parent.get('action')=='destroy_both':
                for _,card in e['targets']:
                    if parent['event']=='destroy_intent' and len(parent['eligible'])==1:
                        card=parent['eligible'][0][1]
                    tape['kill'].append(card)
        elif kind in ('entry_power','power'):
            expected.append(['deposit',i,e['amount']])
        elif kind == 'wound':
            expected.append(['wound',i,e['amount']])
        elif kind == 'challenge_ready':
            for j,n in enumerate(e['defense'],1):
                expected.append(['defense',j,n])
        elif kind == 'return_to_bowls':
            for j,n in enumerate(e['amount'],1):
                expected.append(['return',j,n])
        elif kind == 'replacement':
            expected.append(['replace',i,e['source']])
        elif kind == 'effect':
            expected.append(['trigger',i,e['source']])
    last=r['events'][-1]['state']
    terminal=0
    if r['example']=='v6_max':
        by_id={e['id']:e for e in r['events']}
        assert by_id[744]['event']=='terminal' and by_id[744]['winner']==0
        assert by_id[746]['result']=='terminal_before_draw'
        assert by_id[747]['amount']==[0,0] and last['bag']==[7,2]
        assert not any(e['event']=='token' and e['challenge_id']==729 for e in r['events'])
        terminal=last['challenges']
    return dict(deck=deck,tape=tape,expected=expected,commits=commits,
                terminal=terminal,last=last,winner=0 if r['winner'] is None else r['winner']+1)


def checked(filename, digest):
    data=Path(filename).read_bytes()
    if hashlib.sha256(data).hexdigest()!=digest:
        raise ValueError('Unexpected private artifact')
    return data


if __name__=='__main__':
    import io
    binary,filename,tracefile,package=sys.argv[1:]
    if not __debug__:
        raise RuntimeError('Assertions required')
    with zipfile.ZipFile(io.BytesIO(checked(filename, ZIP_PIN))) as z:
        assert hashlib.sha256(z.read('tetrada-v6/Tetrada-V6-lab.csv')).hexdigest()==CSV_PIN
        catalog=z.read('tetrada-v6/Tetrada-V6-lab.json')
        cards=compile_rules(catalog)
        raw=checked(tracefile,TRACE_PIN)
        assert raw==z.read('tetrada-v6/Tetrada-V6-Paridad-cierre.jsonl.gz')
    with zipfile.ZipFile(io.BytesIO(checked(package,PACKAGE_PIN))) as p:
        scene=json.loads(p.read('Full.json'))
        from full import assemble
        rebuilt=assemble(catalog,json.loads(p.read('Galeria.json')))
    script=scene['LuaScript']
    assert Path('engine.lua').read_text(encoding='utf8').strip() in rebuilt['LuaScript']
    embedded,ids,labels=[json.loads(m) for m in re.findall(
        r'JSON.decode\(\[===\[(.*?)\]===\]\)',script)]
    assert embedded==cards and len(ids)==len(labels)==108
    assert ids==[o['CardID'] for o in scene['ObjectStates'] if o['Name']=='Card']
    rows=list(map(json.loads,gzip.decompress(raw).splitlines()))
    assert len(rows)==11
    refs=[r for r in rows if r['scenario']=='v6']
    assert len(refs)==5 and len(set(r['example'] for r in refs))==5
    with tempfile.TemporaryDirectory() as folder:
        path=Path(folder)/'fixture.lua'
        glob=Path(folder)/'global.lua'
        # Test-only access to local tables. The packaged chunk is untouched.
        glob.write_text(script+'\nreturn M,C\n',encoding='utf8')
        current=Path(folder)/'current.lua'
        current.write_text(rebuilt['LuaScript']+'\nreturn M,C\n',encoding='utf8')
        for r in refs:
            print(r['example'],flush=True)
            path.write_text('return '+','.join(map(lua,[cards,fixture(r),ids,labels])),encoding='utf8')
            subprocess.run([binary,'parity.lua',str(path)],check=True)
            subprocess.run([binary,'full_test.lua',str(glob),str(path)],check=True)
            subprocess.run([binary,'full_test.lua',str(current),str(path)],check=True)
