-- Isolated doubles. No local sockets or live client.
local xml
UI={setXml=function(s) xml=s end}
JSON={encode=function(t) return t end,decode=function(t) return t end}
dofile("lua/Lab.lua")
local frames,timers,reply,selected,world,hand,zone,items
local hits=0
Time={time=10}
Wait={frames=function(f) table.insert(frames,f) end,time=function(f) table.insert(timers,f) end}
function sendExternalMessage(r) reply=r end
function getObjects() return world end
local host={showConfirmDialog=function(_,cb) cb("White") end,host=true,seated=true,color="White",steam_id="12345",
    getSelectedObjects=function() return selected end,
    getHandCount=function() return 1 end,getHandObjects=function() return hand end}
Player={White=host,getAvailableColors=function() return {"White"} end}
local function piece(id,kind)
    local o={type=kind or "Card",resting=true,use_hands=false,is_face_down=false,interactable=true,
        pos={x=0,y=1,z=0},rot={x=0,y=0,z=0},getGUID=function() return id end,
        getLuaScript=function() return "" end,hasTag=function(t) return t=="GWayPublic" or t=="GWayPlayable" end,
        getLock=function() return false end}
    o.getPosition=function() return o.pos end
    o.getRotation=function() return o.rot end
    o.getScale=function() return {x=6,y=1,z=6} end
    o.getBounds=function() return {center=o.pos,size={x=1,y=1,z=1}} end
    o.setPosition=function(pos) o.pos=pos hand={} end
    o.setPositionSmooth=o.setPosition
    o.setRotationSmooth=function(rot) o.rot=rot end
    o.getZones=function() for _,v in ipairs(items) do if v==o then return {zone} end end return {} end
    return o
end
function host.getHandTransform() return {position={x=-30,z=0},scale={x=5,z=2}} end
local function setup()
    onLoad("")
    frames,timers,hand,items={},{},{},{}
    selected={piece("111111"),piece("222222")}
    zone=piece("aaaaaa","Scripting")
    zone.getObjects=function() return items end
    world={selected[1],selected[2],zone}
end
local function call(action,rev,id)
    reply=nil
    onExternalMessage({protocol="gway-tabletop/1",request_id=type(id)=="number" and string.format("%032x",id) or string.rep(id or "a",32),
        action=action,revision=rev})
    return reply
end
local function arm(op)
    onChat("!lab "..op,host)
    return call("table_plan")
end
local function commit(r) return call("table_commit",r.revision,"b") end
local function drain() for i=1,3 do if #frames>0 then table.remove(frames,1)() end end end
function group(list)
    hits=hits+1
    local deck=piece("333333","Deck")
    deck.getObjects=function() return {{guid="111111"},{guid="222222"}} end
    world={deck,zone}
end
setup()
assert(call("table_plan").error=="forbidden")
items={selected[1]}
local r=arm("inspect")
assert(r.result.members.Card==1 and r.result.capacity==16 and not r.result.owner)
assert(commit(r).error=="forbidden")
items={}
r=arm("join")
hand={selected[2]}
assert(commit(r).error=="forbidden")
hand={}
r=arm("join")
host.steam_id="9876"
assert(commit(r).error=="forbidden")
r=arm("join")
onPlayerChangeColor()
assert(commit(r).error=="forbidden")
r=arm("join")
selected[1].pos.x=1
assert(commit(r).error=="forbidden")
r=arm("join")
Time.time=41
assert(commit(r).error=="forbidden")
r=arm("join")
assert(call("table_commit","stale").error=="stale_revision")
assert(not commit(r))
assert(commit(r).error=="outcome_unknown")
drain()
assert(reply.result.verified and commit(r).result.verified and hits==1)
setup()
r=arm("join")
assert(not commit(r))
world[1].getObjects=function() return {{guid="222222"},{guid="111111"}} end
drain()
timers[1]()
assert(reply.error=="outcome_unknown" and commit(r).error=="outcome_unknown" and hits==2)
assert(arm("join").error=="forbidden")
setup()
selected[1].is_face_down=true
assert(arm("inspect").error=="forbidden")
selected[1].is_face_down=false
table.insert(world,piece("aaaaab","HiddenZone"))
assert(arm("inspect").error=="forbidden")
print("Lab consent, scene checks, verified grouping and uncertainty passed")

local function single(kind)
    setup()
    local o=piece("dddddd",kind)
    o.pos.x=8
    selected,world={o},{o}
    return o
end
local nextId=0
local function execute(op)
    local r=arm(op)
    if op=="play" then
        assert(r.error=="forbidden")
        local id=assert(xml:match('id="(allow[^"]+)"'))
        labDecision({host=false,color="Blue"},nil,id)
        assert(call("table_plan").error=="forbidden")
        labDecision(host,nil,id)
        labDecision(host,nil,id)
        r=call("table_plan")
    end
    assert(r.result and r.result.operation==op,op)
    nextId=nextId+1
    assert(not call('table_commit',r.revision,nextId),op)
    drain()
    assert(reply and reply.result.verified)
    return r
end
local o=single("Figurine")
local confirm
host.showConfirmDialog=function(_,cb) confirm=cb end
assert(arm("move").error=="forbidden")
onPlayerDisconnect()
confirm("White")
assert(call("table_plan").error=="forbidden")
host.showConfirmDialog=function(_,cb) cb("White") end
execute("move")
assert(o.pos.x==0)
execute("rotate")
assert(o.rot.y==90)
local saved=onSave()
onLoad(saved)
assert(call("table_plan").error=="forbidden" and arm("inspect").result.completed==2)
onLoad({version=1,count=4})
assert(arm("inspect").result.completed==4)
onLoad({version=2,completed=4,interrupted=true})
assert(arm("inspect").error=="forbidden")
onChat("!lab off",host)
execute("focus")
assert(xml:find("White") and not xml:find(host.steam_id))
o.is_face_down=true
onUpdate()
assert(xml=="")
o.is_face_down=false
labClose(host)
local delivered
function printToColor(msg,color) delivered=color end
execute("notify")
assert(delivered=="White")
o=single("Card")
hand={o}
o.use_hands=true
assert(arm("focus").error=="forbidden")
execute("play")
assert(not o.use_hands and #hand==0)
o=single("Figurine")
world={o,zone}
o.setPosition=function(pos) o.pos=pos items={o} end
execute("deposit")
assert(items[1]==o)
o=single("Deck")
local ids={{guid="111111"},{guid="222222"},{guid="333333"}}
o.getObjects=function() return ids end
o.takeObject=function(args)
    assert(args.guid==ids[1].guid)
    local card=piece(table.remove(ids,1).guid)
    card.pos=args.position
    table.insert(world,card)
    return card
end
execute("extract")
assert(#ids==2)
assert(arm("extract").error=="forbidden")
o=single("Figurine")
table.insert(world,piece("123abc"))
assert(arm("move").error=="forbidden")
print("Lab gestures, UI, seat revocation and restore passed")

-- Public operations. The seat owns every capability and every transient resource.
local function empty()
    setup()
    world,selected={},{}
end
local function choose(o) selected={o} end
local function reject(op) assert(arm(op).error=="forbidden",op) end
o=single("Figurine")
local locked=false
o.getLock=function() return locked end
o.setLock=function(v) locked=v end
execute("lock")
assert(locked)
selected={}
execute("unlock")
assert(not locked)
choose(o)
execute("lock")
onPlayerChangeColor()
reject("unlock")
o=single("Dice")
o.getData=function() return {Name="Die_6"} end
o.getRotationValue=function() return 5 end
local rolled=0
o.roll=function() rolled=rolled+1 o.rot.z=90 end
local rolledPlan=execute("roll")
assert(reply.result.value==5)
assert(call("table_commit",rolledPlan.revision,nextId).result.value==5 and rolled==1)
o.roll=function() o.rot.z=45 end
local badRoll=arm("roll")
assert(not commit(badRoll))
drain()
timers[#timers]()
assert(reply.error=="outcome_unknown")
o=single("Counter")
local value=7
o.Counter={getValue=function() return value end,setValue=function(n) value=n end}
local before=arm("increment")
value=8
assert(commit(before).error=="forbidden")
execute("increment")
assert(value==9 and reply.result.value==9)
execute("decrement")
assert(value==8)
execute("score")
assert(xml:find("Score: 8"))
value=999
reject("increment")
value=0
reject("decrement")
o=single("Clock")
local seconds=0
o.hasTag=function() return true end
o.Clock={getValue=function() return seconds end,paused=true,
    startStopwatch=function() o.Clock.paused=false end,
    pauseStart=function() o.Clock.paused=not o.Clock.paused end}
reject("resume")
execute("start")
seconds=3
execute("pause")
assert(o.Clock.paused and reply.result.value==3)
execute("resume")
assert(not o.Clock.paused)
reject("start")
o=single("Figurine")
local pinged,view
host.pingTable=function(pos) pinged=pos end
host.lookAt=function(v) view=v end
execute("ping")
assert(pinged==o.pos)
reject("ping")
execute("camera")
assert(view.position==o.pos)
Player.Action={Delete=10,Cut=11}
execute("guard")
assert(onPlayerAction(host,10,{o})==false)
assert(onPlayerAction(host,11,{o})==false)
assert(onPlayerAction(host,11,{piece("f00000")})==nil)
Time.time=Time.time+31
assert(onPlayerAction(host,10,{o})==nil)
local lines={}
Global={getVectorLines=function() return lines end,setVectorLines=function(t) lines=t end}
JSON.encode=function(v) return tostring(v) end
execute("mark")
assert(#lines==1)
selected={}
execute("erase")
assert(#lines==0)
choose(o)
execute("mark")
lines={{points={}}}
selected={}
reject("erase")
assert(#lines==1)
empty()
local h={position={x=20,y=1,z=0},scale={x=3,y=1,z=2},rotation={x=0,y=180,z=0}}
host.getHandTransform=function(i) assert(i==1) return h end
host.setHandTransform=function(t,i) assert(i==1) h.position=t.position end
execute("handup")
assert(h.position.y==2)
hand={piece("cccccc")}
reject("handdown")
hand={}
execute("handdown")
assert(h.position.y==1)
Player.Blue={seated=true,steam_id="7654321"}
Turns={turn_color="White",enable=true,getNextTurnColor=function() return "Blue" end}
local r=arm("nextturn")
Player.Blue.steam_id="11111"
assert(commit(r).error=="forbidden")
execute("nextturn")
assert(Turns.turn_color=="Blue")
reject("nextturn")
local pages={}
Notes={getNotebookTabs=function() return pages end,
    addNotebookTab=function(t) pages[1]=t t.index=0 return 0 end,
    editNotebookTab=function(t) assert(t.index==0) pages[1]=t end}
execute("note")
assert(pages[1].color=="White")
execute("note")
pages[1].body="private edit"
reject("note")
assert(pages[1].body=="private edit")
empty()
function spawnObject(params)
    assert(params.type=="BlockSquare")
    local block=piece("777777","Block")
    block.pos=params.position
    local tags={}
    block.addTag=function(t) tags[t]=true end
    block.hasTag=function(t) return tags[t] end
    block.data="initial"
    block.getJSON=function() return block.data end
    block.destruct=function() world={} end
    world={block}
    return block
end
function getObjectFromGUID(id)
    for _,obj in ipairs(world) do if obj.getGUID()==id then return obj end end
end
execute("spawn")
assert(#world==1)
reject("spawn")
choose(piece("888888","Block"))
reject("remove")
choose(world[1])
world[1].data="edited"
reject("remove")
world[1].data="initial"
execute("remove")
assert(#world==0)
print("Generic lab controls and revocation passed")

dofile("tests/tomo_lab.lua")
