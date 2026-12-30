"""Private V6 reference playback. No extracted scripts, no private output."""
import gzip
import hashlib
import json
import random
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

from compile import compile_rules, CSV_PIN
from test import lua

ZIP_PIN = '64e47c383dc7ae35f2187983f2852672f46db2b69c86e0adf35bffbae6bd6bc2'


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
    return dict(deck=deck,tape=tape,expected=expected,commits=commits)


if __name__=='__main__':
    binary,filename=sys.argv[1:]
    assert hashlib.sha256(Path(filename).read_bytes()).hexdigest()==ZIP_PIN
    with zipfile.ZipFile(filename) as z, tempfile.TemporaryDirectory() as folder:
        assert hashlib.sha256(z.read('tetrada-v6/Tetrada-V6-lab.csv')).hexdigest()==CSV_PIN
        cards=compile_rules(z.read('tetrada-v6/Tetrada-V6-lab.json'))
        path=Path(folder)/'fixture.lua'
        failures=[]
        for member in z.namelist():
            if not member.endswith('.jsonl.gz'):
                continue
            for line in gzip.decompress(z.read(member)).splitlines():
                r=json.loads(line)
                if r['scenario']!='v6':
                    continue
                print(r['example'],flush=True)
                path.write_text('return '+lua(cards)+','+lua(fixture(r)))
                if subprocess.run([binary,'parity.lua',str(path)]).returncode:
                    failures.append(r['example'])
        assert not failures, failures
