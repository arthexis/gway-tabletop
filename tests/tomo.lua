local scene,selected,menu,msg,hand={},{},{},nil,{}
Player={White={host=true,color="White"},Blue={host=false,color="Blue"}}
function Player.getAvailableColors() return {"Blue"} end
function Player.Blue.getHandCount() return 1 end
function Player.Blue.getHandObjects() return hand end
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
local function card(id,x,down)
    local guid=string.format("%06x",#scene+1)
    local o={type="Card",resting=true,is_face_down=down or false,p={x=x,y=1,z=0},
        r={x=0,y=0,z=down and 180 or 0},use_grid=true,use_snap_points=true,use_hands=true,
        menu={},zones={},id=id}
    function o.getGMNotes() return "gway:poker:"..o.id end
    function o.getGUID() return guid end
    function o.getZones() return o.zones end
    function o.getBoundsNormalized() return {size={x=2,y=0.05,z=3}} end
    function o.getPosition() return o.p end
    function o.getRotation() return o.r end
    function o.setPosition(p) o.p=p end
    function o.setRotation(r) o.r=r end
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
local function create(list)
    msg=nil
    selected=list
    menu["Nuevo Amarre"]("White")
    return assert(msg)
end
local function act(o,label,color)
    msg=nil
    o.menu[label](color or "White")
    return msg
end
local function check(o) return act(o,"Consultar Poder") end
assert(create({a}):find("2 a 5"))
assert(create({a,b,c,d,e,f}):find("2 a 5"))
assert(create({a,c}):find("exactamente"))
assert(create({a,b,d}):find("conectado"))
c.is_face_down,c.r.z=true,180
assert(create({b,c}):find("exactamente"))
c.is_face_down,c.r.z=false,0
b.p.y=2
assert(create({a,b}):find("conectado"))
b.p.y=1
a.zones={{}}
assert(create({a,b}):find("zonas"))
a.zones={}
hand={b}
assert(create({a,b}):find("zonas"))
hand={}
menu["Nuevo Amarre"]("Blue")
assert(not a.locked)
a.r.y=90
assert(create({a,b})=="Poder: 1 | AD (As de Daga), Misterio")
assert(not tryObjectEnterContainer(a,b) and not tryObjectRotate(a))
assert(not act(a,"Consultar Poder","Blue"))
assert(act(b,"Cruzar carta"):find("alineada"))
act(a,"Alinear amarre")
act(b,"Cruzar carta")
assert(b.r.y==90 and b.r.z==180 and b.is_face_down)
assert(act(b,"Cruzar carta"):find("Ya"))
assert(act(a,"Cruzar carta"):find("alineada"))
assert(create({a,b}):find("libres"))
act(a,"Desarmar amarre")
assert(not a.getLock() and a.use_grid and b.use_snap_points and b.use_hands)
local result=create({e,d,c,b,a})
assert(result:find("Poder: 24 ") and result:find("AV %(As de Velo%)") and result:find("10H") and result:find("QC"))
assert(not result:find("KD") and not result:find("KV"))
for _,o in ipairs({a,c,d}) do act(o,"Cruzar carta") end
assert(act(e,"Cruzar carta"):find("alineada"))
act(c,"Mover amarre")
onPlayerPing(Player.Blue,{x=10,z=10})
assert(c.p.x==4)
onPlayerPing(Player.White,{x=10,z=10})
assert(a.p.x==6 and e.p.x==14 and b.p.z==10 and #scene==6)
assert(b.r.y==90 and b.r.z==180 and not b.use_grid and not b.use_snap_points)
local saved=onSave()
assert(#saved.groups==1 and #saved.groups[1].items==5)
onLoad(saved)
assert(check(c)==result)
act(b,"Alinear amarre")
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
act(b,"Desarmar amarre")
f.p.x,f.p.z=8,12
assert(create({b,f})=="Poder: 0 | Misterio, Joker")
act(f,"Desarmar amarre")
for _,v in ipairs({{"2H",2},{"JC",11},{"KS",13}}) do
    f.id=v[1]
    assert(create({b,f}):find("Poder: "..v[2].." "))
    act(f,"Desarmar amarre")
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
onScriptingButtonDown(1,"White")
for i=1,15 do onUpdate() end
assert(#a.lines==0)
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
local queue={}
Wait={frames=function(fn) table.insert(queue,fn) end}
local deck={type="Deck",is_face_down=true,resting=true,ids={"2S","3S","4S"}}
function deck.getPosition() return {x=-20,y=1,z=0} end
function deck.getBoundsNormalized() return {size={y=0.15}} end
function deck.getQuantity() return #deck.ids end
function deck.getZones() return {} end
function deck.getObjects()
    local list={}
    for _,id in ipairs(deck.ids) do table.insert(list,{gm_notes="gway:poker:"..id}) end
    return list
end
function deck.takeObject(args)
    assert(args.index==0)
    local o=card(table.remove(deck.ids,1),0,true)
    if #deck.ids==1 then
        deck.remainder=card(table.remove(deck.ids,1),0,true)
        deck.type="Consumed"
        deck.getPosition=function() return {x=100,z=100} end
    end
    Wait.frames(function() args.callback_function(o) end)
end
table.insert(scene,deck)
selected={deck}
menu["Preparar mazo del Tomo"]("White")
while #queue>0 do table.remove(queue,1)() end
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
onChat("!orden 21",Player.White)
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
