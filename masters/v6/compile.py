"""Offline. Project pinned private metadata into data only, never executable Lua."""
import hashlib
import json
import sys
from pathlib import Path

PIN = 'c9448c3d57753710cbd4dd1aa7030a43fc86b5b02f25077829abd4eb980fabc8'
POWER = {8: 9, 23: 7, 27: 3, 17: 5, 79: 8}


def compile_rules(raw):
    if hashlib.sha256(raw).hexdigest() != PIN:
        raise ValueError('Expected exact V5-reference')
    rows = json.loads(raw)['cards']
    assert [int(c['id']) for c in rows] == list(range(1, 109))
    result = []
    for i, c in enumerate(rows, 1):
        rules = c['effects']
        first = rules[0]
        for r in rules:
            if r['ev'] == 'shield':
                r.update(ev='turn', act='resist')
        if i == 1:
            first.update(when='fewer', n=3)
        if i == 5:
            first.update(when=['hands_min', 3], act='paired')
        if i == 25:
            first.update(when='second_daga')
        if i == 26:
            first.update(act='daggers')
        if i == 27:
            first.update(act='cup')
        if i == 77:
            first.update(ev='penalty', act='power', n=2)
        if i == 79:
            first.update(n=2)
            rules.insert(0, dict(first, target='self', act='resist', n=-1))
        additions = {
            7: ('turn', 1), 8: ('turn', 2), 11: ('hurt', 2),
            15: ('end', 2), 16: ('hurt', 3), 17: ('hurt', 1),
            18: ('discarded', 2), 22: ('turn', 2), 23: ('turn', 1),
            25: ('seen', 2), 36: ('turn', 2), 50: ('end', 1),
            52: ('turn', 3), 70: ('hurt', 1), 86: ('end', 2), 90: ('end', 1),
        }
        if i in additions:
            ev, n = additions[i]
            cond = first['when'] if i in (17, 22, 25, 36, 50, 52, 86, 90) else 'always'
            index = 0 if i in (7, 16, 17, 23, 25, 70) else len(rules)
            rules.insert(index, dict(ev=ev, n=n, when=cond, act='power',
                                     scope='self', target='self', selector='random'))
        result.append(dict(id=c['id'], power=POWER.get(i, c['power']+2),
                           rating=-2 if i == 79 else c['rating'],
                           symbols=c['symbols'], resistance=c['resistance'],
                           effects=[{k: v for k, v in r.items()
                                     if k not in ('candidate', 'key', 'id')} for r in rules]))
    return result


if __name__ == '__main__':
    data = json.dumps(compile_rules(Path(sys.argv[1]).read_bytes()),
                      sort_keys=True, separators=(',', ':')).encode()
    print(hashlib.sha256(data).hexdigest(), file=sys.stderr)
    sys.stdout.buffer.write(data)
