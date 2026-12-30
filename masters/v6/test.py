import json
import subprocess
import sys
import tempfile
from pathlib import Path

def lua(v):
    if isinstance(v, dict):
        return '{'+','.join('['+lua(k)+']='+lua(x) for k,x in v.items())+'}'
    if isinstance(v, list):
        return '{'+','.join(map(lua,v))+'}'
    return json.dumps(v, ensure_ascii=False)

def run(cards):
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder)/'data.lua'
        path.write_text('return '+lua(cards), encoding='utf8')
        subprocess.run([sys.argv[1], 'test.lua', str(path)], check=True)

if __name__ == '__main__':
    cards = [dict(power=3, resistance=2, symbols=['Daga','Copa'], effects=[]) for _ in range(108)]
    if len(sys.argv)>2:
        from compile import compile_rules
        cards = compile_rules(Path(sys.argv[2]).read_bytes())
    run(cards)
