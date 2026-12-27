local chat={}
function printToAll(line) table.insert(chat,line) end
local scene,selected,menu,msg,hand={},{},{},nil,{}
Player={White={host=true,color="White"},Blue={host=false,color="Blue"}}
function Player.getAvailableColors() return {"Blue"} end
function Player.Blue.getHandCount() return 1 end
function Player.Blue.getHandObjects() return hand end
function Player.White.getHandCount() return 0 end
function Player.White.getSelectedObjects() return selected end
function getObjects() return scene end
function getObjectFromGUID(g)
    for _,o in ipairs(scene) do if o.getGUID()==g then return o end end
end
function printToColor(text,color) assert(color=="White") msg=text end
function addContextMenuItem(label,cb) menu[label]=cb end
local function copy(t)
    if type(t)~="table" then return t end
    local x={}
    for k,v in pairs(t) do x[k]=copy(v) end
    return x
end
JSON={encode=copy,decode=copy}
local nextCardId=0
local function card(id,x,down)
    nextCardId=nextCardId+1
    local guid=string.format("%06x",nextCardId)
    local o={type="Card",resting=true,is_face_down=down or false,p={x=x,y=1,z=0},
        r={x=0,y=0,z=down and 180 or 0},use_grid=true,use_snap_points=true,use_hands=true,
        menu={},zones={},id=id}
    function o.isDestroyed() return false end
    function o.flip() o.is_face_down=not o.is_face_down o.r.z=o.is_face_down and 180 or 0 end
    function o.getGMNotes() return "gway:poker:"..o.id end
    local buttons={}
    function o.getButtons() return buttons end
    function o.createButton(args) args.index=#buttons table.insert(buttons,args) end
    function o.removeButton(index) table.remove(buttons,index+1) end
    function o.positionToLocal(p) return {x=p.x-o.p.x,y=p.y-o.p.y,z=p.z-o.p.z} end
    function o.getGUID() return guid end
    function o.getZones() return o.zones end
    function o.getBoundsNormalized() return {size={x=2,y=0.05,z=3}} end
    function o.getPosition() return o.p end
    function o.getRotation() return o.r end
    function o.setPosition(p) o.p=p end
    function o.setRotation(r) o.r=r o.is_face_down=(r.z==180) end
    function o.getLock() return o.locked end
    function o.setLock(v) o.locked=v end
    function o.clearContextMenu() o.menu={} end
    function o.addContextMenuItem(label,cb) o.menu[label]=cb end
    table.insert(scene,o)
    return o
end
dofile("lua/Tomo.lua")
onLoad("")
local a,b,c,d,e,f=card("AS",0),card("KD",2,true),card("AD",4),card("10C",6),card("QH",8),card("JOKER_RED",10)
local queue={}
Wait={frames=function(fn) table.insert(queue,fn) end}
local function drain() while #queue>0 do table.remove(queue,1)() end end
local function create(list)
    msg=nil
    local old=scene
    scene=list
    -- Isolated scenario, with a fresh unexposed card in place of the previous one.
    if not b.locked then onLoad("") end
    b.r.z,b.is_face_down=180,true
    onObjectDrop("White",b)
    drain()
    scene=old
    return msg or ""
end
local function act(o,label,color)
    msg=nil
    o.menu[label](color or "White")
    return msg
end
local function check(o) return act(o,"Consultar Poder") end
onObjectDrop("White",a)
drain()
assert(not a.locked and not b.locked)
create({a,b,c,d,e,f})
assert(not b.is_face_down and not a.locked and not f.locked)
c.is_face_down,c.r.z=true,180
create({b,c})
assert(not b.is_face_down and c.is_face_down)
c.is_face_down,c.r.z=false,0
b.p.y=2
create({a,b})
assert(not b.is_face_down and not a.locked)
b.p.y=1
b.zones={{}}
create({a,b})
assert(b.is_face_down and not a.locked)
b.zones={}
hand={b}
create({a,b})
assert(b.is_face_down and not a.locked)
hand={}
onObjectDrop("Blue",b)
drain()
assert(not a.locked)
a.r.y=90
assert(create({a,b})=="Amarre · Materiales 2 · Poder: 11 | Misterio, AD (As de Daga)")
assert(not tryObjectEnterContainer(a,b) and not tryObjectRotate(a))
assert(not act(a,"Consultar Poder","Blue"))
assert(a.r.y==0 and a.getButtons()[1].label=="[11]")
act(a,"Cruzar")
assert(not b.menu["Cruzar"])
act(a,"Alinear")
act(b,"Cruzar")
assert(b.r.y==90 and b.r.z==180 and b.is_face_down)
assert(not b.menu["Cruzar"])
assert(not a.menu["Cruzar"])
assert(create({a,b})=="")
act(b,"Revelar Misterio")
assert(not a.getLock() and a.use_grid and b.use_snap_points and not b.use_hands and not b.is_face_down)
local result=create({e,d,c,b,a})
assert(result:find("Poder: 20 ",1,true) and result:find("AV %(As de Velo%)") and result:find("10H") and result:find("QC"))
assert(not result:find("KD") and not result:find("KV"))
for _,o in ipairs({b,a,c,d}) do act(o,"Cruzar") end
assert(not e.menu["Cruzar"])
act(c,"Mover amarre")
onPlayerPing(Player.Blue,{x=10,z=10})
assert(c.p.x==4)
onPlayerPing(Player.White,{x=10,z=10})
assert(a.p.x==6 and e.p.x==14 and b.p.z==10 and #scene==6)
assert(b.r.y==90 and b.r.z==180 and not b.use_grid and not b.use_snap_points)
local saved=onSave()
assert(#saved.groups==1 and #saved.groups[1].items==5)
onLoad(saved)
assert(check(c):find("Poder: 10★♦♠♣ ",1,true))
act(b,"Alinear")
for _,o in ipairs({a,b,c,d,e}) do assert(o.r.y==0 and o.p.z==10) end
assert(b.r.z==180 and a.p.x==6 and e.p.x==14)
b.r.z,b.is_face_down=0,false
assert(check(c):find("exactamente"))
b.r.z,b.is_face_down=180,true
a.p.x=7
assert(check(c):find("alteradas"))
a.p.x=6
d.r.y=45
assert(check(b):find("Giro"))
d.r.y=0
f.id="AS"
assert(check(b):find("duplicada"))
f.id="JOKER_RED"
act(b,"Revelar Misterio")
f.p.x,f.p.z=8,12
assert(create({b,f})=="Amarre · Materiales 2 · Poder: 0 | Misterio, Joker")
act(b,"Revelar Misterio")
for _,v in ipairs({{"2H",2},{"JC",10},{"QD",10},{"KS",10}}) do
    f.id=v[1]
    assert(create({b,f}):find("Poder: "..v[2].." "))
    act(b,"Revelar Misterio")
end
saved.groups[1].items[2].guid=saved.groups[1].items[1].guid
onLoad(saved)
assert(#onSave().groups==0)
print("El Tomo del Poder passed")

local pointer={x=0,y=1,z=0}
function Player.White.getHoverObject() return a end
function Player.White.getPointerPosition() return pointer end
function a.getScale() return {x=1,y=1,z=1} end
function a.positionToLocal(p) return p end
function a.getVectorLines() return a.lines or {} end
function a.setVectorLines(lines) a.lines=lines end
onScriptingButtonDown(1,"Blue")
onScriptingButtonDown(1,"White")
pointer.x=0.3
onUpdate()
onScriptingButtonUp(1,"White")
assert(#a.lines==1 and a.lines[1].points[2].x==0.3)
a.r.y=90
a.p.x=50
onLoad(onSave())
assert(#a.lines==1 and a.lines[1].points[2].x==0.3)
onObjectPickUp("White",a)
a.is_face_down=true
hand={a}
onScriptingButtonDown(1,"White")
for i=1,15 do onUpdate() end
assert(#a.lines==0)
hand={}
a.is_face_down=false
for i=1,15 do onUpdate() end
assert(#a.lines==1)
onScriptingButtonDown(2,"White")
assert(#a.lines==0)
print("Tomo ink passed")

local function status()
    menu["Estado del Tomo"]("White")
    return msg
end
onLoad("")
b.r.z,b.is_face_down=180,true
a.p.x,a.r.y=6,0
a.is_face_down=false
assert(status():find("Ofrenda · AD") and not status():find("KV"))
assert(not status():find("Materiales"))
assert(create({a,b}):find("Poder"))
assert(status():find("Materiales 2") and not status():find("Ofrenda · AD"))
a.p.x=9
assert(not status():find("Materiales") and status():find("Ofrenda · AD"))
a.p.x=6
hand={c}
assert(not status():find("AV %("))
hand={}
-- Existing pre-native saved pile, retained for migration tests.
local legacy=onSave()
local old={x=-20,y=1,z=0,step=0.053,cards={}}
for i,id in ipairs({"2S","3S","4S"}) do
    local o=card(id,-20,true)
    old.cards[i]={guid=o.getGUID(),up=false,grid=true,snap=true,hands=true}
end
legacy.piles={old}
onLoad(legacy)
drain()
local function pile(i) return onSave().piles[i or 1] end
local function at(i,index) return getObjectFromGUID(pile(i).cards[index or 1].guid) end
local function moveAside(o) o.p.x=60 end
local function signal(o) onPlayerPing(Player.White,o.p,o) end
local function put(o,p)
    selected={o}
    menu["Insertar Ofrenda"]("White")
    signal(p)
end
assert(#pile().cards==3 and at(1).id=="2S" and not at(1).menu["Extraer cartas boca arriba"])
local count=#scene
act(a,"Devolver amarre")
onChat("!orden 11",Player.White)
signal(at(1))
assert(#pile().cards==3 and a.menu["Consultar Poder"])
act(a,"Devolver amarre")
onChat("!orden 12",Player.White)
signal(at(1))
assert(at(1)==b and at(1,2)==a and not a.menu["Consultar Poder"])
assert(#pile().cards==5 and not pile().cards[1].up and pile().cards[2].up)
act(b,"Revelar carta superior","Blue")
assert(not pile().reveal)
act(b,"Revelar carta superior")
onLoad(onSave())
assert(pile().reveal==b.getGUID() and b.r.z==0 and not pile().cards[1].up)
onObjectRandomize(b,"White")
assert(not pile().reveal and at(1,5)==a and at(1).r.z==180)
assert(pile().cards[5].up and not pile().cards[1].up)
act(at(1),"Extraer fondo")
assert(a.r.z==0 and not a.locked and #pile().cards==4)
moveAside(a)
local top=at(1)
act(top,"Revelar carta superior")
act(top,"Extraer cartas boca arriba")
assert(not top.locked and top.r.z==0 and #pile().cards==3 and not pile(2))
moveAside(top)
local one,two,three=at(1),at(1,2),at(1,3)
put(a,one)
put(c,a)
assert(at(1)==c and at(1,2)==a and #pile().cards==5)
assert(tryObjectRandomize(c,"White")==false)
assert(at(1,4)==c and at(1,5)==a)
one,two,three=at(1),at(1,2),at(1,3)
act(one,"Revelar carta superior")
act(one,"Extraer cartas boca arriba")
onLoad(onSave())
assert(#pile().cards==2 and at(1)==two and at(1,2)==three)
assert(#pile(2).cards==3 and at(2)==one and at(2,2)==c and at(2,3)==a)
assert(not at(1).menu["Extraer cartas boca arriba"])
assert(at(2).r.z==0 and at(1).r.z==180 and #scene==count)
act(at(2),"Extraer cartas boca arriba")
assert(#onSave().piles==2 and at(2)==one and at(2,2)==c and at(2,3)==a and #scene==count)
act(at(1),"Extraer superior")
assert(two.r.z==180 and not two.locked and at(1)==three)
print("Tomo piles and offerings passed")

-- Natural gesture on the complete table, without selection or a menu.
local generated={}
Player.White.seated=true
function stringColorToRGB(c) assert(c=="White") return {r=1,g=1,b=1} end
local effects,pulses={},0
function spawnObject(args)
    if args.type=="BlockSquare" then
        local particle={type="Block"}
        if args.sound then pulses=pulses+1 end
        function particle.getGMNotes() return particle.tag end
        function particle.setGMNotes(tag) particle.tag=tag end
        function particle.setPosition(p) particle.p=p end
        function particle.setLock(v) particle.locked=v end
        function particle.setColorTint(v) particle.tint=v end
        function particle.isDestroyed() return particle.removed end
        function particle.destruct() particle.removed=true end
        table.insert(effects,particle)
        args.callback_function(particle)
        return particle
    end
    assert(args.type=="PlayerPawn" and not args.snap_to_grid)
    local pawn={type="Figurine",removed=false}
    local guid=string.format("aa%04x",#generated+1)
    function pawn.getGUID() return guid end
    function pawn.getGMNotes() return pawn.notes end
    function pawn.setGMNotes(v) pawn.notes=v end
    function pawn.setColorTint(t) pawn.tint=t end
    function pawn.getPosition() return pawn.p end
    function pawn.setPosition(p) pawn.p=p end
    function pawn.setLock(v) pawn.locked=v end
    function pawn.isDestroyed() return pawn.removed end
    function pawn.destruct() assert(not pawn.removed) pawn.removed=true end
    table.insert(scene,pawn)
    table.insert(generated,pawn)
    args.callback_function(pawn)
    return pawn
end
drain()
effects,pulses={},0
local v=card("6C",90)
local w=card("7H",92)
local mystery=card("8D",94,true)
selected={}
onObjectDrop("White",v)
onObjectDrop("White",w)
drain()
assert(not v.locked and not w.locked)
mystery.resting=false
onObjectDrop("White",mystery)
table.remove(queue,1)()
assert(mystery.is_face_down and not mystery.locked)
mystery.resting=true
drain()
assert(v.locked and w.locked and mystery.is_face_down and check(w):find("Poder: 13 "))
assert(#effects==8 and pulses==1)
for _,o in ipairs(effects) do assert(o.removed and o.locked) end
local dialog,initial
function Player.White.showInputDialog(_,value,cb) initial,dialog=value,cb end
act(w,"Nombrar Amarre","Blue")
assert(not dialog)
act(mystery,"Nombrar Amarre")
assert(initial=="")
dialog("Desconocido","Blue")
assert(not onSave().groups[1].name)
dialog("Luz","White")
act(v,"Nombrar Amarre")
assert(initial=="Luz")
for _,invalid in ipairs({"<b>Nombre</b>","[ff0000]","dos\nfilas",string.rep("x",33)}) do
    dialog(invalid,"White")
    assert(onSave().groups[1].name=="Luz")
end
dialog(string.rep("★",32),"White")
assert(onSave().groups[1].name==string.rep("★",32))
dialog(string.rep("★",33),"White")
assert(onSave().groups[1].name==string.rep("★",32))
dialog("  Máscara de otoño ♠♣♥♦★  ","White")
local function label()
    assert(#mystery.getButtons()==0 and #v.getButtons()+#w.getButtons()==1)
    local carrier=#v.getButtons()==1 and v or w
    local button=carrier.getButtons()[1]
    assert(button.label=="Máscara de otoño ♠♣♥♦★ [13]" and button.tooltip==button.label and button.width==0 and button.height==0)
    return carrier.p.x+button.position.x,carrier.p.z+button.position.z
end
local x,z=label()
assert(x==92 and z>1.5 and status():find("Máscara de otoño"))
local pawn=generated[1]
assert(#generated==1 and not pawn.locked and pawn.interactable and pawn.tint.r==1 and pawn.p.x==94 and status():find("Máscara"))
onLoad(onSave())
assert(onSave().groups[1].name=="Máscara de otoño ♠♣♥♦★")
assert(check(w):find("Poder: 13 ",1,true))
assert(#generated==1 and not pawn.removed and #effects==8 and pulses==1)
act(w,"Mover amarre")
onPlayerPing(Player.White,{x=122,z=20})
local movedX,movedZ=label()
assert(movedX==x+30 and math.abs(movedZ-z-20)<0.001)
assert(pawn.p.x==124 and pawn.p.z==20 and pawn.p.y>mystery.p.y)
act(w,"Mover amarre")
onPlayerPing(Player.White,{x=92,z=0})
local extra=card("9H",96,true)
onObjectDrop("White",extra)
drain()
assert(not extra.is_face_down and not extra.locked and mystery.is_face_down and w.locked)
extra=card("9C",150,true)
onObjectDrop("White",extra)
onObjectPickUp("White",extra)
drain()
assert(extra.is_face_down)
onObjectDrop("White",extra)
drain()
assert(not extra.is_face_down and status():find("Ofrenda · 9H"))
print("Natural drop passed")

Player.Action={FlipOver=1,Randomize=2,Select=3,FlipIncrementalLeft=4,FlipIncrementalRight=5}
assert(not onPlayerAction(Player.White,1,{v}))
assert(not tryObjectRotate(v,0,180,"White",0,0))
assert(not v.menu["Devolver Misterio a la mano"])
function Player.White.getHandCount() return 1 end
function Player.White.getHandTransform() return {position={x=-70,y=1,z=0}} end
act(v,"Nombrar Amarre")
dialog("","White")
assert(#v.getButtons()+#w.getButtons()==1)
assert((v.getButtons()[1] or w.getButtons()[1]).label=="[13]")
dialog("Luna","White")
act(mystery,"Devolver Misterio a la mano")
dialog("Caducado","White")
assert(#v.getButtons()+#w.getButtons()==0 and not status():find("Luna"))
hand={mystery}
drain()
assert(#effects==16 and pulses==3 and pawn.removed)
assert(mystery.p.x==-70 and mystery.is_face_down and mystery.use_hands)
assert(not v.locked and not w.locked and not v.use_hands and not w.use_hands)
assert(not status():find("8V") and not status():find("Materiales"))
onLoad(onSave())
assert(mystery.is_face_down and mystery.p.x==-70 and not tryObjectRotate(v,0,180,"White",0,0))
v.p.x=-70
hand={mystery,v}
onObjectEnterZone({},v)
drain()
assert(v.p.x==90 and not v.use_hands and mystery.p.x==-70)
hand={}
v.flip()
onObjectRotate(v)
drain()
assert(not v.is_face_down)
mystery.p.x=88
onObjectDrop("White",mystery)
drain()
assert(mystery.locked and v.locked)
assert(not onPlayerAction(Player.White,1,{mystery}))
assert(#generated==2 and generated[2].removed)
assert(not mystery.is_face_down and not mystery.locked and not v.locked and not w.locked)
assert(not mystery.use_hands and not tryObjectRotate(mystery,0,180,"White",0,0))
local other=card("unmanaged",200)
assert(tryObjectRotate(other,0,180,"White",0,0))
assert(onPlayerAction(Player.White,1,{other}))
print("Tomo reveal and hand guards passed")

for _,size in ipairs({2,4,5,6}) do
    local root=card("A"..size,250+size*20,true)
    root.id=({"3C","4C","5C","7C","8C","9S"})[size]
    local testScene={root}
    for i=1,size-1 do
        local visible=card(tostring(i+1).."D",root.p.x+2*i)
        table.insert(testScene,visible)
    end
    local old=scene
    scene=testScene
    onObjectDrop("White",root)
    drain()
    assert(#generated==2 and root.is_face_down==(size<=5))
    if size<=5 then
        assert(root.locked)
        local visible=testScene[2]
        visible.createButton({click_function="other"})
        local note=visible.getGMNotes()
        act(root,"Nombrar Amarre")
        dialog("Río","White")
        act(visible,"Cruzar")
        assert(#visible.getButtons()==2 and visible.getButtons()[2].rotation[2]==-90)
        act(root,"Alinear")
        assert(#visible.getButtons()==2 and visible.getButtons()[2].rotation[2]==0)
        act(root,"Revelar Misterio")
        assert(#visible.getButtons()==1 and visible.getButtons()[1].click_function=="other")
        assert(visible.getGMNotes()==note)
    else
        for _,o in ipairs(scene) do assert(not o.locked and not o.is_face_down) end
    end
    scene=old
end
print("Máscara pawn passed")

-- No inferred seat, and no removal of an unrelated figurine.
local unrelated={type="Figurine"}
function unrelated.getGUID() return "ffbbaa" end
function unrelated.getGMNotes() return "" end
function unrelated.destruct() error("unrelated pawn removed") end
local root=card("5H",410,true)
local left=card("6H",408)
local right=card("8H",412)
scene={root,left,right,unrelated}
Player.White.seated=false
onObjectDrop("White",root)
drain()
assert(#generated==2 and root.locked and status():find("Máscara"))
act(root,"Revelar Misterio")
assert(not root.locked)
print("Unseated creator passed")

-- Draw Hand must use the invoking non-host's hand, never White's.
Player.Blue.seated=true
Player.Blue.steam_id="blue-seat"
function Player.White.getHandObjects() error("wrong destination") end
function printToColor(text,color) assert(color=="Blue" or color=="White") msg=text end
local function drawCase(have,size,block,temporary,want)
    scene,hand={},{}
    local list={}
    for i=1,size do
        local o=card((i+1).."C",0,true)
        function o.deal(n,color,index)
            assert(n==1 and color=="Blue" and index==1 and o.use_hands and not o.locked)
            Wait.frames(function() table.insert(hand,o) end,1)
        end
        list[i]={guid=o.getGUID(),up=not temporary and block==i,grid=true,snap=true,hands=true}
    end
    for i=1,have do table.insert(hand,{type="Card"}) end
    local p={x=0,y=1,z=0,step=0.06,cards=list}
    if temporary then p.reveal=list[1].guid end
    onLoad({version=1,groups={},piles={p}})
    local top=at(1)
    msg=nil
    top.menu["Draw Hand"]("Blue")
    if #queue>0 and pile() then at(1).menu["Draw Hand"]("Blue") end
    drain()
    assert(#hand==have+want)
    assert((pile() and #pile().cards or 0)==size-want)
    if block then assert(msg:find("visible") and at(1)==scene[block]) end
    for i=1,want do assert(hand[have+i]==scene[i]) end
end
drawCase(0,7,nil,false,5)
drawCase(3,4,nil,false,2)
drawCase(5,2,nil,false,0)
drawCase(6,2,nil,false,0)
drawCase(0,2,nil,false,2)
drawCase(0,3,1,true,0)
drawCase(0,3,1,false,0)
drawCase(0,4,3,false,2)
print("Draw Hand passed")

-- Only a completed Pase from hand/deck to a public Ofrenda gets a name.
assert(#chat==0)
chat={}
scene,hand={},{}
Player.White.seated=true
Player.White.steam_id="white-seat"
Player.White.steam_name="Rafael"
local whiteHand={}
function Player.White.getHandObjects() return whiteHand end
function Player.getAvailableColors() return {"White","Blue"} end
Player.Blue.steam_name="Azul"
Player.Action.PickUp=6
onLoad("")
menu["Nombre del personaje"]("White")
dialog("Aristóteles Palimpsesto III","White")
onLoad(onSave())
local offer=card("8C",0)
local function fromHandToTable(o,color)
    if color=="White" then whiteHand={o} else hand={o} end
    onPlayerAction(Player[color],Player.Action.PickUp,{o})
    whiteHand,hand={},{}
    onObjectPickUp(color,o)
    onObjectDrop(color,o)
end
offer.resting=false
fromHandToTable(offer,"White")
table.remove(queue,1)()
assert(#chat==0)
offer.resting=true
onObjectDrop("White",offer)
drain()
assert(#chat==1 and chat[1]=="Aristóteles Palimpsesto III: Hacer una Ofrenda → Ocho de Hilos")
onObjectPickUp("White",offer)
onObjectDrop("White",offer)
drain()
onLoad(onSave())
drain()
assert(#chat==1)
local blue=card("2D",20)
fromHandToTable(blue,"Blue")
drain()
assert(#chat==2 and chat[2]=="Azul: Hacer una Ofrenda → Dos de Velos")
local hidden=card("KD",2,true)
fromHandToTable(hidden,"White")
drain()
assert(hidden.locked and #chat==2)
act(hidden,"Revelar Misterio")
drain()
assert(#chat==2)
local private=card("QH",40)
fromHandToTable(private,"Blue")
hand={private}
drain()
assert(#chat==2)
hand={}
local direct=card("AS",60)
local function topDraw(o,bottom)
    local deck={type="Deck",is_face_down=true,getZones=function() return {} end,
        getGUID=function() return "abcdef" end,
        getObjects=function() return {{guid=bottom and "999999" or o.getGUID(),gm_notes=o.getGMNotes()},{guid="123456"}} end}
    onPlayerAction(Player.White,Player.Action.PickUp,{deck})
    onObjectLeaveContainer(deck,o)
end
topDraw(direct)
onObjectPickUp("White",direct)
onObjectDrop("White",direct)
drain()
assert(#chat==3 and chat[3]=="Aristóteles Palimpsesto III: Tentar el Velo → As de Daga")
local cancelled=card("3D",80)
fromHandToTable(cancelled,"Blue")
onObjectEnterContainer({type="Deck"},cancelled)
drain()
assert(#chat==3)
local pass=card("5S",100)
fromHandToTable(pass,"White")
onLoad(onSave())
drain()
assert(#chat==3)
local drawn=card("JC",120,true)
local pileData={x=120,y=1,z=0,step=0.06,cards={{guid=drawn.getGUID(),up=false,grid=true,snap=true,hands=true}}}
onLoad({version=1,groups={},piles={pileData}})
act(drawn,"Extraer superior")
assert(#chat==3)
drain()
assert(#chat==3)
pileData.cards[1].up=true
onLoad({version=1,groups={},piles={pileData}})
act(drawn,"Extraer superior")
drain()
assert(#chat==4 and chat[4]=="Rafael: Tentar el Velo → Jota de Hilos")
local groupA,groupB=card("2H",180),card("3H",200)
hand={groupA,groupB}
onPlayerAction(Player.Blue,Player.Action.PickUp,hand)
hand={}
for _,o in ipairs({groupA,groupB}) do onObjectPickUp("Blue",o) onObjectDrop("Blue",o) end
drain()
assert(#chat==4)
local turned=card("10H",250,true)
fromHandToTable(turned,"White")
drain()
assert(not turned.is_face_down and #chat==5 and chat[5]=="Rafael: Hacer una Ofrenda → Diez de Copas")
local viaHand=card("7C",290)
onObjectLeaveContainer({type="Deck"},viaHand)
onObjectEnterZone({type="Hand"},viaHand)
hand={viaHand}
drain()
assert(#chat==5)
fromHandToTable(viaHand,"Blue")
drain()
assert(#chat==6 and chat[6]=="Azul: Hacer una Ofrenda → Siete de Hilos")
local foreign=card("4C",310)
hand={foreign}
onPlayerAction(Player.White,Player.Action.PickUp,{foreign})
onObjectPickUp("White",foreign)
hand={}
onObjectDrop("White",foreign)
drain()
assert(#chat==6)
local secret=card("9D",330,true)
fromHandToTable(secret,"Blue")
drain()
assert(#chat==6)
do
    local before=#chat
    -- The receipt belongs to the committed group, never to the hidden face.
    for i=1,4 do
        scene={}
        onLoad("")
        for j=1,i do card((j+1).."H",2*j) end
        local root=card("KD",0,true)
        topDraw(root)
        onObjectPickUp("White",root)
        onObjectDrop("White",root)
        onObjectDrop("White",root)
        assert(#chat==before)
        drain()
        before=before+1
        assert(root.locked and root.is_face_down and #chat==before and chat[before]=="Rafael: Jalar la Palanca",i.." "..tostring(msg).." "..#chat)
        onLoad(onSave())
        drain()
        assert(#chat==before)
    end
    scene={}
    onLoad("")
    local looseCard=card("9C",10,true)
    topDraw(looseCard)
    onObjectPickUp("White",looseCard)
    onObjectDrop("White",looseCard)
    assert(#chat==before)
    drain()
    before=before+1
    assert(not looseCard.is_face_down and #chat==before and chat[before]=="Rafael: Tentar el Velo → Nueve de Hilos")
    local bottom=card("5H",40)
    topDraw(bottom,true)
    onObjectPickUp("White",bottom)
    onObjectDrop("White",bottom)
    drain()
    assert(#chat==before)

    local alice,bob="76561198000000001","76561198000000002"
    local oldPlayers=Player.getPlayers
    function Player.getPlayers() return {Player.White,Player.Blue} end
    Player.White.steam_id,Player.Blue.steam_id=alice,bob
    local function give(to,swap)
        whiteHand,hand={},{}
        local o=card("KD",55,true)
        whiteHand={o}
        onPlayerAction(Player.White,Player.Action.PickUp,{o})
        whiteHand={}
        onObjectPickUp("White",o)
        if to=="Blue" then hand={o} else whiteHand={o} end
        onObjectEnterZone({type="Hand"},o)
        onObjectDrop("White",o)
        onObjectDrop("White",o)
        if swap then
            Player.White.steam_id,Player.Blue.steam_id=bob,alice
            onPlayerChangeColor()
        end
        drain()
        assert(o.is_face_down and not o.locked)
    end
    give("Blue")
    before=before+1
    assert(#chat==before and chat[before]=="Rafael: Forjar un Pacto → Azul")
    give("White")
    give("Blue",true)
    Player.White.steam_id,Player.Blue.steam_id=alice,alice
    give("Blue")
    assert(#chat==before)
    Player.White.steam_id,Player.Blue.steam_id="white-seat","blue-seat"
    Player.getPlayers=oldPlayers
    whiteHand,hand={},{}
end
print("Tomo public action log passed")

for _,case in ipairs({
    {{"AS","AH"},12}, {{"AS","AD","9C"},21}, {{"AC","KH"},21},
    {{"AS","AH","JD"},12}, {{"JH","QC","KS"},12},
    {{"10S","6D","5H"},21}, {{"10S","6D","6H"},20}, {{"10S","9D","6H"},17},
    {{"9H","8D","6S","AC"},18},
    {{"5D","6S"},11},
}) do
    scene,hand,whiteHand={},{},{}
    onLoad("")
    local mystery=card("AC",0,true)
    for i,id in ipairs(case[1]) do
        if id=="AC" then mystery.id="AD" end
        card(id,2*i)
    end
    onObjectDrop("White",mystery)
    drain()
    local result=check(mystery)
    assert(result:find("Poder: "..case[2].." | Misterio, ",1,true),result)
    assert(not result:find(mystery.id=="AC" and "As de Hilo" or "As de Velo",1,true))
    onLoad(onSave())
    assert(check(mystery)==result)
end
print("Blackjack Poder passed")

-- Two independent Máscaras for one seated player.
scene,hand,whiteHand,chat={},{},{},{}
onLoad("")
local function mask(x,first,second,third)
    local root=card(first,x,true)
    card(second,x+2)
    card(third,x+4)
    onObjectDrop("White",root)
    drain()
    return root,generated[#generated]
end
local m1,p1=mask(0,"AS","2S","3S")
local m2,p2=mask(20,"KH","4H","5H")
local named=card("8C",40)
local count=#generated
local g1,g2=onSave().groups[1],onSave().groups[2]
assert(g1.origin_mask_id~=g2.origin_mask_id and p1~=p2 and g1.creator==g2.creator)
assert(g1.pawn==p1.getGUID() and g2.pawn==p2.getGUID())
assert(onPlayerAction(Player.White,Player.Action.PickUp,{p1}))
assert(not onPlayerAction(Player.Blue,Player.Action.PickUp,{p1}))
local function aim(p,o,color)
    p.setPosition({x=o.p.x,y=o.p.y+0.1,z=o.p.z})
    onObjectDrop(color or "White",p)
end
aim(p1,named,"Blue")
assert(#chat==0 and p1.p.x==0)
aim(p1,named)
aim(p1,named)
assert(#chat==1 and chat[1]=="Rafael: Apuntar → Ocho de Hilos")
assert(onSave().groups[1].target_id==named.getGUID())
act(m2,"Nombrar Amarre")
dialog("La Luna","White")
aim(p1,m2)
assert(#chat==2 and chat[2]=="Rafael: Apuntar → Máscara de Poder 9 (La Luna)")
assert(onSave().groups[1].target_id==g2.id and onSave().groups[1].target_type=="Amarre")
onLoad(onSave())
assert(#generated==count and p1.p.x>20 and p1.p.x<21 and #chat==2)
act(m2,"Mover amarre")
onPlayerPing(Player.White,{x=30,z=10})
assert(p1.p.z==10 and p2.p.z==10)
aim(p1,m1)
assert(not onSave().groups[1].target_id and p1.p.x==0 and #chat==2)
local mirror=card("AC",80,true)
card("10D",82)
card("9D",84)
card("6D",86)
onObjectDrop("White",mirror)
drain()
aim(p1,mirror)
assert(chat[3]=="Rafael: Apuntar → Amarre de Poder 17")
aim(p1,m1)
act(mirror,"Nombrar Amarre")
dialog("Espejo","White")
aim(p1,mirror)
assert(chat[4]=="Rafael: Apuntar → Amarre de Poder 17 (Espejo)")
act(mirror,"Revelar Misterio")
assert(not onSave().groups[1].target_id and p1.p.x==0)
aim(p1,named)
local function destroy(o)
    onObjectDestroy(o)
    for i,v in ipairs(scene) do if o==v then table.remove(scene,i) break end end
    drain()
end
destroy(named)
assert(not onSave().groups[1].target_id and p1.p.x==0)
aim(p1,m2)
destroy(m2)
assert(p2.removed and not p1.removed and p1.p.x==0 and not onSave().groups[1].target_id)
local target=card("6H",50)
aim(p1,target)
assert(p1.p.x==50)
destroy(m1)
assert(p1.removed and #onSave().groups==0 and #generated==count)
print("Independent Máscara targets passed")

-- Active values and suit symbols always follow saved Material order.
local function polarized(ids)
    scene,hand,whiteHand={}, {}, {}
    onLoad("")
    local list={}
    for i,id in ipairs(ids) do list[i]=card(id,2*i,i==1) end
    onObjectDrop("White",list[1])
    drain()
    return list
end
local function caption(list,expected)
    local button=list[2].getButtons()[1]
    assert(button and button.label==expected and button.tooltip==expected,button and button.label)
    assert(#list[1].getButtons()==0)
end
local function tap(list,i) act(list[i],"Cruzar") end
local x=polarized({"KS","AD","9H"})
caption(x,"[20]")
act(x[3],"Nombrar Amarre")
dialog("Espejo","White")
caption(x,"Espejo [20]")
tap(x,3)
caption(x,"Espejo [11♥]")
tap(x,1)
caption(x,"Espejo [11★♥]")
assert(not check(x[2]):find("♠",1,true) and not check(x[2]):find("KD",1,true))
assert(not x[2].menu["Cruzar"])
x[2].spawning=true
onLoad(onSave())
x[2].spawning=false
drain()
caption(x,"Espejo [11★♥]")
act(x[1],"Alinear")
caption(x,"Espejo [20]")
x=polarized({"7H","10D","QC","5S"})
caption(x,"[17]")
tap(x,4)
caption(x,"[20♠]")
tap(x,3)
caption(x,"[10♣♣♠]")
tap(x,2)
caption(x,"[0♦♣♣♠]")
act(x[2],"Alinear")
caption(x,"[17]")
x=polarized({"4D","AS","AH","JC"})
caption(x,"[12]")
tap(x,4)
caption(x,"[12♣♣]")
tap(x,2)
caption(x,"[11♠♣♣]")
x=polarized({"KD","JOKER_RED","KH","6D","JOKER_BLACK"})
caption(x,"[16]")
tap(x,5)
tap(x,3)
tap(x,2)
tap(x,1)
caption(x,"[6★★♥♥★]")
assert(not x[4].menu["Cruzar"])
onLoad(onSave())
caption(x,"[6★★♥♥★]")
act(x[1],"Alinear")
caption(x,"[16]")
print("Polarized Poder passed")

local function flags(n,turned)
    local snapshot=tomoSnapshot()
    assert(#snapshot.groups==1 and not snapshot.loading)
    local g=snapshot.groups[1]
    assert(g.size==n and g.aligned==n-turned and not g.cards and not g.items)
    assert(g.active==(turned>0) and g.crossed==(turned>0))
    assert(g.fully_crossed==(turned==n-1))
    local label=turned==0 and "Pasivo" or (turned==n-1 and "Activo · Totalmente Cruzado" or "Activo · Cruzado")
    assert(status():find(label,1,true))
end
for n=2,5 do
    local ids={"QS","JOKER_RED","7H","2D","3C"}
    while #ids>n do table.remove(ids) end
    local cards=polarized(ids)
    flags(n,0)
    local stale=cards[n].menu["Cruzar"]
    assert(stale and not cards[n].menu["Alinear"])
    for i=1,n-1 do
        tap(cards,i)
        flags(n,i)
        assert(not cards[i].menu["Cruzar"] and cards[i].menu["Alinear"])
        assert((cards[n].menu["Cruzar"]~=nil)==(i<n-1))
    end
    assert(not cards[n].menu["Cruzar"] and cards[n].menu["Alinear"])
    msg=nil
    stale("White")
    assert(msg:find("alineada") and cards[n].r.y==0)
    onLoad(onSave())
    assert(not cards[n].menu["Cruzar"] and cards[n].menu["Alinear"])
    flags(n,n-1)
    act(cards[n],"Alinear")
    flags(n,0)
    for _,o in ipairs(cards) do assert(o.menu["Cruzar"] and not o.menu["Alinear"]) end
    tap(cards,2)
    flags(n,1)
    assert(tomoSnapshot().groups[1].display:find("★",1,true))
end
print("Tomo crossing states passed")

-- Five cards: every aligned visible Material counts, even above 21.
x=polarized({"KS","10C","10D","5H","4S"})
caption(x,"[13]")
tap(x,5)
caption(x,"[17♠]")
tap(x,4)
caption(x,"[20♥♠]")
onLoad(onSave())
caption(x,"[20♥♠]")
act(x[1],"Alinear")
caption(x,"[13]")
x=polarized({"KS","AC","10D","5H","4S"})
caption(x,"[20]")
tap(x,3)
caption(x,"[20♦]") -- Ace now counts as eleven.
for n=2,10 do
    x=polarized({"KS","10C","10D","10H",n.."S"})
    local expected=12-n
    assert(tomoSnapshot().groups[1].power==expected)
    caption(x,"["..expected.."]")
end
caption(x,"[2]") -- Four tens, sum 40.
print("Tomo five-card scoring passed")

-- Simulate engine-owned containers, including replacement GUIDs on collapse.
do
    local function remove(o)
        for i,v in ipairs(scene) do if o==v then table.remove(scene,i) return end end
        error("missing object")
    end
local native = {
    [0]="KC","QC","JC","AC","10C","KD","QD","JD","AD","10D",
    "9C","8C","7C","6C","5C","9D","8D","7D","6D","5D",
    "4C","3C","2C","3D","2D","4D","5S","4S","3S","2S",
    "KH","QH","JH","AH","10H","KS","QS","JS","AS","10S",
    "9H","8H","7H","6H","5H","9S","8S","7S","6S","4H","3H","2H"
}
    function Player.Blue.getHandTransform() return {position={x=-70,z=0},scale={x=7,z=3}} end
    local dialogs={}
    local function enable(o)
        function o.getData()
            if o.type=="Deck" then
                local data={Name="Deck",GUID=o.getGUID(),ContainedObjects={}}
                for i,v in ipairs(o.contents) do data.ContainedObjects[i]=v.getData() end
                return data
            end
            local number=52
            for n,id in pairs(native) do if o.id==id then number=n end end
            return {Name="Card",GUID=o.getGUID(),CardID=number}
        end
        function o.setVectorLines(lines) o.lines=lines end
        function o.getVectorLines() return o.lines or {} end
        function o.destruct()
            remove(o)
            for i,v in ipairs(whiteHand) do if v==o then table.remove(whiteHand,i) end end
        end
        function o.addToPlayerSelection(color) table.insert(selected,o) end
        function o.putObject(other,index)
            if other.failJoin then error("private fault") end
            assert(index==0 and (not o.locked or tryObjectEnterContainer(o,other)))
            local cards=o.contents or {o}
            remove(other)
            remove(o)
            table.insert(cards,1,other)
            local deck=card("native",o.p.x,o.is_face_down)
            deck.type="Deck"
            deck.contents=cards
            function deck.getQuantity() return #cards end
            function deck.getObjects()
                local r={}
                for i,v in ipairs(cards) do r[i]={index=i-1,guid=v.getGUID(),gm_notes=v.getGMNotes()} end
                return r
            end
            function deck.getBoundsNormalized() return {size={x=2,y=0.05*#cards,z=3}} end
            function deck.shuffle()
                assert(tryObjectRandomize(deck,"White"))
                cards[1],cards[#cards]=cards[#cards],cards[1]
                onObjectRandomize(deck,"White")
            end
            function deck.takeObject(args)
                local idx=args.index and args.index+1
                if args.guid then
                    for i,c in ipairs(cards) do if c.getGUID()==args.guid then idx=i end end
                end
                local v=table.remove(cards,assert(idx))
                v.setPosition(args.position)
                v.setRotation(args.rotation)
                table.insert(scene,v)
                if #cards==1 then
                    remove(deck)
                    deck.remainder=cards[1]
                    table.insert(scene,cards[1])
                end
                onObjectLeaveContainer(deck,v)
                return v
            end
            if other.delayed then
                local original=deck.getGUID
                deck.getGUID=function() deck.getGUID=original return "" end
            end
            enable(deck)
            if not other.delayed then return deck end
        end
        return o
    end

    local pairCount=0
    function group(pair)
        assert(#pair==2 and pair[1].type=="Card" and pair[2].type=="Card")
        for _,o in ipairs(pair) do assert(o.locked and not o.interactable) end
        pairCount=pairCount+1
        if pair[1].deferGroup then
            Wait.frames(function()
                assert(tryObjectEnterContainer(pair[2],pair[1]))
                assert(not tryObjectEnterContainer(pair[2],pair[1].foreign))
                pair[2].putObject(pair[1],0)
            end,1)
            return {}
        end
        return {pair[2].putObject(pair[1],0)}
    end
    scene,hand,whiteHand,chat={},{},{},{}
    local alice,bob="76561198000000001","76561198000000002"
    Player.White.steam_id,Player.Blue.steam_id=alice,bob
    Player.White.seated,Player.Blue.seated=true,true
    function Player.getPlayers() return {Player.White,Player.Blue} end
    function Player.Blue.getSelectedObjects() return selected end
    function printToColor(s,c) msg=s end
    onLoad("")
    local function deck(x)
        local first=enable(card("3C",x,true))
        local second=enable(card("7S",x,true))
        local d=first.putObject(second,0)
        d.p={x=x,y=1,z=0}
        return d
    end
    local function arm(o,color)
        selected={o}
        menu["Armar el Mazo"](color)
        drain()
    end
    for _,color in ipairs({"White","Blue"}) do
        Player[color].showInputDialog=function(_,_,cb) dialogs[color]=cb end
    end
    local d,e=deck(0),deck(50)
    arm(d,"White")
    arm(e,"Blue")
    assert(#chat==2 and chat[1]:find("Armar el Mazo",1,true))
    assert(#scene==2 and not d.locked and not e.locked and not pile())
    assert(onSave().arms[alice].down==d.getGUID() and onSave().arms[bob].down==e.getGUID())
    assert(onPlayerAction(Player.Blue,Player.Action.PickUp,{e}))
    assert(tryObjectRandomize(d,"White"))
    d.shuffle()
    assert(not d.menu["Revelar carta superior"] and not d.menu["Extraer cartas boca arriba"])
    onLoad(onSave())
    Player.White.steam_id,Player.Blue.steam_id=bob,alice
    onPlayerChangeColor()
    arm(e,"Blue")
    assert(dialogs.Blue and #chat==2)
    dialogs.Blue("","Blue")
    Player.White.steam_id,Player.Blue.steam_id=alice,bob
    local hidden=enable(card("9H",20,true))
    local first=enable(card("2S",22))
    local second=enable(card("4D",24))
    onObjectDrop("White",hidden)
    drain()
    act(first,"Devolver amarre")
    onChat("!orden 312",Player.White)
    signal(d)
    drain()
    local r=onSave().arms[alice]
    for _,o in ipairs(scene) do assert(o.type=="Deck" or o.removed) end
    assert(not r.failed and #onSave().groups==0,msg)
    local upper,lower=getObjectFromGUID(r.down),getObjectFromGUID(onSave().well.up)
    assert(upper.contents[1]==hidden and upper.is_face_down)
    assert(lower.contents[1]==second and lower.contents[2]==first)
    assert(not lower.sticky and not lower.is_face_down and not lower.use_hands)
    assert(not menu["Seleccionar mi mazo"])
    lower.p.x=-25
    onObjectDrop("White",lower)
    drain()
    assert(lower.p.x==-25)
    upper.p.x=-16
    onObjectDrop("White",upper)
    drain()
    assert(lower.p.x==-25 and upper.p.x==-16)
    assert(not tryObjectEnterContainer(upper,lower))
    assert(not upper.locked and not lower.locked)
    onLoad(onSave())
    upper.shuffle()
    assert(lower.contents[1]==second)
    local drawn=lower.takeObject({index=0,position={x=29,y=1,z=0},rotation={x=0,y=0,z=0}})
    assert(onSave().well.up==first.getGUID() and drawn==second and not drawn.use_hands)
    remove(e)
    onLoad(onSave())
    arm(upper,"Blue")
    assert(msg:find("bloqueado") and #chat==2 and not onSave().arms[bob].down)
    scene={}
    local old={x=0,z=0,y=1,step=0.053,cards={}}
    local list={}
    for i,id in ipairs({"2H","3D","4S","5C"}) do
        local o=enable(card(id,0,true))
        o.setVectorLines=function() end
        o.getVectorLines=function() return {} end
        list[i]=o
        old.cards[i]={guid=o.getGUID(),up=i%2==0,grid=true,snap=true,hands=true}
    end
    onLoad({version=1,groups={},piles={old},ink={["3D"]={{{x=1,z=0},{x=2,z=0}}}}})
    selected={}
    pairCount=0
    list[1].deferGroup,list[1].foreign=true,list[4]
    list[2].deferGroup,list[2].foreign=true,list[3]
    act(list[1],"Armar el Mazo","Blue")
    assert(pile() and not onSave().arms[bob])
    act(list[1],"Armar el Mazo","White")
    drain()
    r=onSave().arms[alice]
    assert(not tryObjectEnterContainer(list[3],list[1]))
    assert(pairCount==2 and not r.failed and not pile() and #scene==2,msg)
    assert(onSave().ink["tomo/"..r.family.."/2"])
    upper,lower=getObjectFromGUID(r.down),getObjectFromGUID(onSave().well.up)
    assert(upper.contents[1]==list[1] and upper.contents[2]==list[3])
    assert(lower.contents[1]==list[2] and lower.contents[2]==list[4])

    scene,whiteHand,hand,chat={},{},{},{}
    onLoad("")
    local fault,spawnCount=nil,0
    function spawnObjectData(args)
        spawnCount=spawnCount+1
        if fault=="spawn" then error("engine fault") end
        local fresh
        for i=#args.data.ContainedObjects,1,-1 do
            local id=args.data.ContainedObjects[i].GMNotes:match("^gway:poker:(.+)$")
            local o=enable(card(id,args.position.x,true))
            fresh=fresh and fresh.putObject(o,0) or o
        end
        fresh.p=args.position
        if fault=="wrong" then fresh.contents[1].id="KS" end
        args.callback_function(fresh)
        return fresh
    end
    local function reset()
        dialogs.White=nil
        menu["Armar el Mazo"]("White")
        assert(dialogs.White,msg)
        return dialogs.White
    end
    local function draw(o,x)
        return o.takeObject({index=0,position={x=x,y=1,z=0},rotation={x=0,y=0,z=180}})
    end
    local function currentDeck(id) return getObjectFromGUID(onSave().arms[id].down) end
    local a,b=deck(0),deck(50)
    arm(a,"White")
    arm(b,"Blue")
    local saved=onSave()
    local ak="tomo/"..saved.arms[alice].family.."/1"
    local bk="tomo/"..saved.arms[bob].family.."/1"
    saved.ink[ak]={{{x=11,z=0},{x=12,z=0}}}
    saved.ink[bk]={{{x=21,z=0},{x=22,z=0}}}
    onLoad(saved)
    reset()("","White")
    assert(spawnCount==0 and #scene==2)
    local stale=reset()
    onPlayerChangeColor()
    stale("REINICIAR","White")
    stale=reset()
    onLoad(onSave())
    stale("REINICIAR","White")
    stale=reset()
    a.shuffle()
    stale("REINICIAR","White")
    assert(spawnCount==0 and #scene==2)
    local held=draw(a,10)
    whiteHand={held}
    fault="spawn"
    reset()("REINICIAR","White")
    assert(#scene==3 and #whiteHand==1 and onSave().arms[alice].generation==1)
    fault="wrong"
    reset()("REINICIAR","White")
    assert(#scene==3 and #whiteHand==1 and currentDeck(bob)==b)
    fault=nil
    local ok=reset()
    ok("REINICIAR","White")
    ok("REINICIAR","White")
    assert(spawnCount==3 and #scene==2 and #whiteHand==0 and currentDeck(bob)==b,msg)
    saved=onSave()
    assert(saved.arms[alice].generation==2 and saved.arms[bob].generation==1)
    assert(saved.ink[ak][1][1].x==11 and saved.ink[bk][1][1].x==21)
    onLoad(saved)
    local fresh=currentDeck(alice)
    fresh.shuffle()
    local released=draw(fresh,14)
    local marked=currentDeck(alice)
    onLoad(onSave())
    assert(marked.is_face_down and #marked.getVectorLines()==0)
    marked.flip()
    for i=1,15 do onUpdate() end
    assert(marked.getVectorLines()[1].points[1].x==11)
    local foreign=draw(b,16)
    foreign.flip()
    released.p.x=18
    marked.p.x=42
    onObjectDrop("White",released)
    drain()
    assert(#onSave().groups==1)
    dialogs.White=nil
    menu["Armar el Mazo"]("White")
    assert(not dialogs.White and #scene==4 and #onSave().groups==1)
    scene,whiteHand,hand={},{},{}
    onLoad("")

    local dup=enable(card("7S",0,true)).putObject(enable(card("7S",0,true)),0)
    dup=dup.putObject(enable(card("JOKER_RED",0,true)),0)
    dup=dup.putObject(enable(card("JOKER_BLACK",0,true)),0)
    arm(dup,"White")
    saved=onSave()
    local family="tomo/"..saved.arms[alice].family.."/"
    for i=1,4 do saved.ink[family..i]={{{x=i,z=0},{x=i+1,z=0}}} end
    onLoad(saved)
    reset()("REINICIAR","White")
    onLoad(onSave())
    fresh=currentDeck(alice)
    assert(fresh.contents[1].id=="JOKER_BLACK" and fresh.contents[2].id=="JOKER_RED")
    for i,v in ipairs(fresh.contents) do
        assert(onSave().arms[alice].slots[v.getGUID()]==i and onSave().ink[family..i][1][1].x==i)
    end
    fresh.destruct=function() error("retirement failed") end
    reset()("REINICIAR","White")
    assert(not onSave().arms[alice].reset and #scene==1)
    local loose=draw(fresh,25)
    loose.destruct=function() error("second retirement failed") end
    fresh.destruct=function() remove(fresh) end
    reset()("REINICIAR","White")
    local blocked=onSave()
    assert(blocked.arms[alice].reset.retiring)
    onLoad(blocked)
    dialogs.White=nil
    menu["Armar el Mazo"]("White")
    assert(not dialogs.White and #scene==2)
    print("Generation reset and persistent ink passed")
    scene,hand,whiteHand,chat={},{},{},{}
    onLoad("")
    local one,two=deck(0),deck(50)
    one=one.putObject(enable(card("9C",0,true)),0)
    two=two.putObject(enable(card("9C",50,true)),0)
    one.p.x,two.p.x=0,50
    arm(one,"White")
    arm(two,"Blue")
    local ca,cb=draw(one,17),draw(two,25)
    ca.flip()
    cb.flip()
    local private=draw(two,29)
    private.flip()
    hand={private}
    local other=enable(card("JH",37))
    local lone=enable(card("4H",44,true))
    local visible=enable(card("AD",46))
    onObjectDrop("White",lone)
    drain()
    assert(#onSave().groups==1)
    local mark="tomo/"..onSave().arms[alice].family.."/1"
    local st=onSave()
    st.ink[mark]={{{x=4,z=0},{x=5,z=0}}}
    onLoad(st)
    menu["Limpiar la Mesa"]("Blue")
    assert(not onSave().well.up)
    menu["Limpiar la Mesa"]("White")
    drain()
    local common=getObjectFromGUID(onSave().well.up)
    assert(#common.contents==3 and common.contents[1]==ca and common.contents[2]==cb and common.contents[3]==other)
    assert(hand[1]==private and private.p.x==29)
    assert(#onSave().groups==1 and onSave().ink[mark][1][1].x==4)
    onLoad(onSave())
    assert(getObjectFromGUID(onSave().well.up)==common)
    common.p.x=-25
    local hover=Player.White.getHoverObject
    act(visible,"Devolver amarre")
    onChat("!orden 12",Player.White)
    Player.White.getHoverObject=function() return visible end
    onScriptingButtonDown(3,"White")
    Player.White.getHoverObject=function() return one end
    onScriptingButtonUp(3,"White")
    Player.White.getHoverObject=hover
    drain()
    assert(#onSave().groups==0 and currentDeck(alice).contents[1]==lone,msg)
    local well=getObjectFromGUID(onSave().well.up)
    assert(well.contents[1]==visible and well.contents[2]==ca and well.p.x==-25)
    assert(well.contents[3]==cb and well.contents[4]==other and private.p.x==29)
    print("Common Pozo cleanup and return passed")
    do
        scene,hand,whiteHand={},{},{}
        onLoad("")
        local a,b,c=enable(card("2H",10)),enable(card("3D",20)),enable(card("4S",30))
        a.failJoin=true
        menu["Limpiar la Mesa"]("White")
        drain()
        assert(msg:find("restauradas") and not onSave().well.failed,msg)
        assert(not onSave().well.up and not next(onSave().well.members) and #scene==3)
        assert(not a.locked and not b.locked and not c.locked and a.p.x==10 and b.p.x==20 and c.p.x==30)
        onLoad(onSave())
        a.failJoin=nil
        a.delayed,b.delayed,c.delayed=true,true,true
        b.deferGroup,b.foreign=true,a
        menu["Limpiar la Mesa"]("White")
        drain()
        local base=getObjectFromGUID(onSave().well.up)
        assert(#base.contents==3 and not base.locked,msg)
        local x,y=enable(card("5C",40)),enable(card("6D",50))
        x.failJoin=true
        menu["Limpiar la Mesa"]("White")
        drain()
        assert(msg:find("restauradas") and not onSave().well.failed,msg)
        assert(#getObjectFromGUID(onSave().well.up).contents==3 and #scene==3)
        assert(not x.locked and not y.locked and y.p.x==50)
        print("Pozo delayed GUID and rollback passed")
    end
    scene,whiteHand,hand,chat={},{},{},{}
    onLoad("")
    local da,db=deck(0),deck(50)
    arm(da,"White")
    arm(db,"Blue")
    local x,y=draw(da,17),draw(db,25)
    x.flip()
    y.flip()
    local saved=onSave()
    local k1="tomo/"..saved.arms[alice].family.."/1"
    local k2="tomo/"..saved.arms[bob].family.."/1"
    saved.ink[k1]={{{x=10,z=0},{x=11,z=0}}}
    saved.ink[k2]={{{x=20,z=0},{x=21,z=0}}}
    onLoad(saved)
    local function collect()
        menu["Limpiar la Mesa"]("White")
        drain()
        onLoad(onSave())
        return getObjectFromGUID(onSave().well.up)
    end
    local common=collect()
    assert(common.contents[1]==x and common.contents[2]==y)
    assert(collect()==common)
    reset()("REINICIAR","White")
    drain()
    saved=onSave()
    assert(saved.arms[alice].generation==2 and saved.arms[bob].generation==1,msg)
    assert(saved.well.up==y.getGUID() and not y.is_face_down and not y.locked)
    assert(saved.ink[k1][1][1].x==10 and saved.ink[k2][1][1].x==20)
    assert(collect()==y)
    menu["Armar el Mazo"]("Blue")
    dialogs.Blue("REINICIAR","Blue")
    drain()
    assert(onSave().arms[bob].generation==2 and not onSave().well.up,msg)
    assert(not next(onSave().well.members) and #scene==2)
    scene={}
    onLoad("")
    local left,right=deck(0),deck(50)
    for _,face in ipairs({"2C","6D"}) do
        left=left.putObject(enable(card(face,0,true)),0)
        right=right.putObject(enable(card(face,50,true)),0)
    end
    arm(left,"White")
    arm(right,"Blue")
    local survivors={}
    for i=1,2 do
        local x,y=draw(left,16+i*4),draw(right,30+i*4)
        x.flip()
        y.flip()
        survivors[i]=y
    end
    drain()
    local mixed=collect()
    assert(#mixed.contents==4)
    local prior=reset()
    mixed.contents[1],mixed.contents[2]=mixed.contents[2],mixed.contents[1]
    prior("REINICIAR","White")
    assert(onSave().arms[alice].generation==1 and #mixed.contents==4)
    reset()("REINICIAR","White")
    drain()
    onLoad(onSave())
    assert(onSave().arms[alice].generation==2 and onSave().arms[bob].generation==1,msg)
    assert(getObjectFromGUID(onSave().well.up)==mixed and #mixed.contents==2)
    assert(mixed.contents[1]==survivors[1] and mixed.contents[2]==survivors[2])
    print("Shared Pozo selective retirement passed")

end

-- Notebook pages are seat-local launchers. Personalized text must never be
-- persisted in Notes or sent to the chat, even before a seat-change callback.
do
    local alice,bob="76561198000000001","76561198000000002"
    local tabs={{index=0,title="Reglas",color="Grey",body="manual"},
                {index=1,title="Tomo · Pases",color="Red",body="privado"}}
    local views,edit={},nil
    local before=#chat
    Notes={
        getNotebookTabs=function() return copy(tabs) end,
        addNotebookTab=function(t)
            assert(t.color=="White" or t.color=="Blue")
            t.index=#tabs
            table.insert(tabs,t)
            return t.index
        end
    }
    function Player.getPlayers() return {Player.White,Player.Blue} end
    for color,id in pairs({White=alice,Blue=bob}) do
        local p=Player[color]
        p.steam_id,p.seated=id,true
        p.showInfoDialog=function(body) views[color]=body end
        p.showInputDialog=function(_,_,cb) edit=cb end
    end
    scene,hand,whiteHand={},{},{}
    onLoad("")
    assert(#tabs==10)
    tabs[3].body="anotación humana"
    onPlayerConnect()
    onPlayerChangeColor()
    onPlayerDisconnect()
    onLoad(onSave())
    assert(#tabs==10 and tabs[1].body=="manual" and tabs[2].body=="privado" and tabs[3].body=="anotación humana")
    local function read(color,title,needle)
        views[color]=nil
        menu["Tomo · "..title](color)
        return views[color] and views[color]:find(needle,1,true)
    end
    local function grant(id,key)
        edit=nil
        menu["Administrar Tomo"]("White")
        edit(id.." "..key,"White")
    end
    menu["Administrar Tomo"]("Blue")
    assert(not edit)
    for _,pair in ipairs({{"Glosario","pase","peón de una Máscara"},{"Glosario","palos","Daga"},{"Reglas","suma","42 menos"},
        {"Pases","mano","Hacer una Ofrenda"},{"Suertes","ejemplo","Ejemplo ilustrativo"}}) do
        local title,key,needle=table.unpack(pair)
        assert(not read("White",title,needle))
        grant(alice,"+"..key)
        grant(alice,"+"..key)
        assert(read("White",title,needle))
        assert(select(2,views.White:gsub(needle,""))==1)
        assert(not read("Blue",title,needle))
        grant(alice,"-"..key)
        assert(not read("White",title,needle))
    end
    for _,color in ipairs({"White","Blue"}) do
        assert(read(color,"Suertes","Armar el Mazo"))
        assert(read(color,"Suertes","REINICIAR") and read(color,"Suertes","Las marcas se conservan"))
        assert(not read(color,"Suertes","Ejemplo ilustrativo"))
    end
    grant(alice,"-armar")
    onLoad(onSave())
    assert(read("White","Suertes","Armar el Mazo"))
    grant(alice,"+pozo")
    assert(read("White","Glosario","un solo Pozo"))
    assert(not read("Blue","Glosario","un solo Pozo"))
    assert(read("Blue","Suertes","Del Pozo común solo se retiran las tuyas"))
    grant(alice,"+limpiar")
    assert(read("White","Reglas","Pozo común de toda la mesa"))
    assert(read("White","Reglas","Limpiar la Mesa"))
    assert(not read("Blue","Reglas","Limpiar la Mesa"))
    assert(not read("White","Suertes","Limpiar la Mesa"))
    assert(not read("White","Pases","Limpiar la Mesa"))
    grant(alice,"+apuntar")
    grant(bob,"+velo")
    grant(bob,"+pacto")
    grant(bob,"+jalar")
    grant(bob,"+mazo")
    local state=onSave()
    onLoad(state)
    assert(read("White","Pases","Apuntar") and not read("White","Suertes","Jalar"))
    assert(read("Blue","Suertes","Jalar la Palanca") and not read("Blue","Pases","Jalar la Palanca"))
    assert(read("Blue","Pases","Forjar un Pacto") and not read("White","Pases","Forjar un Pacto"))
    assert(read("Blue","Pases","Tentar el Velo") and not read("Blue","Pases","Apuntar"))
    assert(read("Blue","Reglas","Sin entradas"))
    local c=card("JC",120,true)
    state.piles={{x=120,y=1,z=0,step=0.06,cards={{guid=c.getGUID(),up=false,grid=true,snap=true,hands=true}}}}
    onLoad(state)
    assert(read("Blue","Reglas","Mazo preparado"))
    act(c,"Extraer superior")
    drain()
    assert(read("Blue","Reglas","Sin entradas"))
    menu["Administrar Tomo"]("White")
    Player.White.steam_id,Player.Blue.steam_id=bob,alice
    edit(bob.." +apuntar","White")
    assert(read("White","Suertes","Jalar") and not read("White","Pases","Apuntar"))
    onPlayerChangeColor()
    assert(read("Blue","Pases","Apuntar") and #tabs==10)
    Player.Blue.steam_id=bob
    assert(not read("White","Suertes","Jalar") and not views.White)
    Player.Blue.steam_id=""
    assert(not read("Blue","Pases","Apuntar") and not views.Blue)
    for _,t in ipairs(tabs) do
        assert(not t.body:find("Jalar") and not t.body:find("Apuntar") and not t.body:find("7656119"))
    end
    assert(#chat==before) -- hidden extraction and private grants stay silent
end
print("Private Tomo notebook passed")
