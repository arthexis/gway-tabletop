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
        for suite in ('test.lua', 'integration.lua'):
            subprocess.run([sys.argv[1], suite, str(path)], check=True)

if __name__ == '__main__':
    cards = [dict(power=3, resistance=2, symbols=['Daga','Copa'], effects=[]) for _ in range(108)]
    if len(sys.argv)>2:
        from compile import compile_rules
        cards = compile_rules(Path(sys.argv[2]).read_bytes())
    run(cards)

    import scene
    from unittest.mock import patch
    ids = list(range(108))
    source = {"ObjectStates": [{"DeckIDs": ids, "ContainedObjects": [
        {"CardID": i} for i in ids]}]}
    if len(sys.argv)>2:
        script = scene.loader(Path(sys.argv[2]).read_bytes())
    else:
        import hashlib
        with patch.object(scene, "compile_rules", return_value=[]), patch.object(
                scene, "PIN", hashlib.sha256(b'[]').hexdigest()):
            script = scene.loader(b'')
    assert "LuaScript" not in source
    staged = scene.prepare(source, script)
    assert staged["ObjectStates"] == source["ObjectStates"]
    for title in ("PREPARACIÓN", "TURNO", "BOLSA", "RESISTENCIA", "RETO", "HERIDAS",
                  "ARCHIVO", "REEMPLAZOS", "FIN DE PARTIDA", "CONTROLES"):
        assert title in script
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder)/'scene.lua'
        path.write_text(script + """
local tabs={{title='private',color='Red'}}
Notes={getNotebookTabs=function() return tabs end,
       addNotebookTab=function(t) table.insert(tabs,t) end}
onLoad()
onLoad()
assert(#tabs==2 and tabs[2].color=='Grey' and tabs[1].color=='Red')
tabs[2].body='edited'
onLoad()
assert(#tabs==3 and tabs[2].body=='edited' and tabs[3].body==body)
onLoad()
assert(#tabs==3)
""", encoding="utf8")
        subprocess.run([sys.argv[1], str(path)], check=True)

    import table_preview
    if len(sys.argv)>2:
        visual = table_preview.build(Path(sys.argv[2]).read_bytes(), source)
    else:
        with patch.object(scene, "compile_rules", return_value=[]), patch.object(
                scene, "PIN", hashlib.sha256(b'[]').hexdigest()), patch.object(
                table_preview, "compile_rules", return_value=cards):
            visual = table_preview.build(b'', source)
    objects = visual["ObjectStates"]
    assert len({o["GUID"] for o in objects})==len(objects)
    assert sum(o["Name"]=="ScriptingTrigger" for o in objects)==2
    assert sum(o["Name"]=="Bag" for o in objects)==5
    assert "Notes.addNotebookTab" in visual["LuaScript"]
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder)/'visual.lua'
        path.write_text(visual["LuaScript"], encoding="utf8")
        subprocess.run([sys.argv[1], 'visual_test.lua', str(path)], check=True)

    import full
    if len(sys.argv)>2:
        game=full.assemble(Path(sys.argv[2]).read_bytes(), source)
        solo=full.assemble(Path(sys.argv[2]).read_bytes(), source,solo=True)
    else:
        for i,c in enumerate(cards):
            c.update(id=str(i+1),name='Lab',effect_text='',symbols=[],resistance=0)
        with patch.object(scene, 'compile_rules',return_value=[]), patch.object(
                scene,'PIN',hashlib.sha256(b'[]').hexdigest()), patch.object(
                table_preview,'compile_rules',return_value=cards), patch.object(
                full.json,'loads',return_value={'cards':cards}):
            game=full.assemble(b'',source)
            solo=full.assemble(b'',source,solo=True)
    for built in (game,solo):
        import xml.etree.ElementTree as ET
        panels=ET.fromstring('<root>'+built['XmlUI']+'</root>')
        assert [p.get('visibility') for p in panels]==(['White'] if built is solo else ['White','Red'])
        assert all(p.get('active')=='false' for p in panels)
        assert all(e.get('raycastTarget')=='false' for p in panels for e in p.iter())
        assert built['Table']=='Table_Hexagon'
        top=built['ObjectStates']
        guids=[v['GUID'] for o in top for v in [o,*o.get('ContainedObjects',[])]]
        assert len(guids)==len(set(guids))==961
        pieces={o['GUID']:o for o in built['ObjectStates']}
        assert pieces['ab0000']['ColorDiffuse']==dict(r=.5,g=.5,b=.5)
        for seat,color in enumerate(('white','black'),1):
            assert pieces[f'aa005{seat}']['Name']=='go_game_bowl_'+color
            stones=pieces[f'ab000{seat}']['ContainedObjects']
            assert len(stones)==420 and all(s['Name']=='go_game_piece_'+color for s in stones)
        assert all(len(g)==6 and int(g,16)>=0 for g in guids)
        assert all(not o['Hands'] and not o['Nickname'] and not o['Description']
                   for o in top if o['Name']=='Card')
        assert 'Iniciar Reto' in built['LuaScript']
    assert sum(o['Name']=='Card' for o in game['ObjectStates'])==108
    with tempfile.TemporaryDirectory() as folder:
        path=Path(folder)/'global.lua'
        path.write_text(game['LuaScript'], encoding='utf8')
        geometry=Path(folder)/'geometry.lua'
        source_lua=game['LuaScript']
        geometry.write_text(source_lua[source_lua.index('local function side(i)'):source_lua.index('local function lines(def,hits)')]+"""
for _,count in ipairs({1,4,6,8,12}) do
    local total,last=0,-100
    for n=1,count do
        local p,s=boardPose(1,n,count)
        local r=boardPose(2,n,count)
        assert(p[1]==r[1] and p[3]==-r[3])
        assert(math.abs(p[1])+s<8 and p[1]-s>last)
        assert(math.abs(p[3])-1.5*s>4.34 and math.abs(p[3])+1.5*s<6.9)
        if count<=8 then assert(s>0.61) end
        total,last=total+p[1],p[1]+s
    end
    assert(math.abs(total)<0.0001)
end
for _,count in ipairs({1,2,3,4,7}) do
    local last=4
    for j=1,count do
        local x,s,z=plaza(1,count,j)
        local a,b,c=plaza(2,count,j)
        assert(x==-a and s==b and z==-c and x==-9.15)
        assert(math.abs(x)-.78*s>8 and -z-1.1*s>last)
        last=-z+1.1*s
    end
end
""",encoding='utf8')
        subprocess.run([sys.argv[1],str(geometry)],check=True)
        data=Path(folder)/'cards.lua'
        data.write_text('return '+lua(cards), encoding='utf8')
        subprocess.run([sys.argv[1],'full_test.lua',str(path),str(data)],check=True)
        for edge in ('empty','last'):
            subprocess.run([sys.argv[1],'full_test.lua',str(path),str(data),edge],check=True)

        assert [o for o in solo["ObjectStates"] if o["GUID"]!="ae0012"]==[
            o for o in game["ObjectStates"] if o["GUID"]!="ae0012"]
        assert "SOLITARIO LOCAL" in solo["LuaScript"]
        path.write_text(solo['LuaScript'], encoding='utf8')
        subprocess.run([sys.argv[1],'full_test.lua',str(path),str(data),'solo'],check=True)
        subprocess.run([sys.argv[1],'full_test.lua',str(path),str(data),'case450'],check=True)
        path.write_text(solo['LuaScript'].replace('local stock=420','local stock=1'), encoding='utf8')
        subprocess.run([sys.argv[1],'full_test.lua',str(path),str(data),'refill'],check=True)
        subprocess.run([sys.argv[1],'solo_test.lua',str(data)],check=True)
