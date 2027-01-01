"""Project the pinned private V6 reference. Never ship the source catalog."""
import hashlib
import json
import sys
from pathlib import Path

PIN = '034833cd326f6ddb5dd385e24ca57a6ab5b34c2deedc01d2c71494959d40946f'
CSV_PIN = '365ae934643c8ef717c9bb776087bf19adcb46e030d0e049cbabcc3ad4618f57'


def compile_rules(raw):
    if hashlib.sha256(raw).hexdigest() != PIN:
        raise ValueError('Expected exact V6-reference')
    data = json.loads(raw)
    assert data['csv_sha256'] == CSV_PIN
    rows = data['cards']
    assert [int(c['id']) for c in rows] == list(range(1, 109))
    return [{key: c[key] for key in ('id', 'power', 'rating', 'symbols',
                                    'resistance', 'effects')} for c in rows]


if __name__ == '__main__':
    data = json.dumps(compile_rules(Path(sys.argv[1]).read_bytes()),
                      sort_keys=True, separators=(',', ':')).encode()
    print(hashlib.sha256(data).hexdigest(), file=sys.stderr)
    sys.stdout.buffer.write(data)
