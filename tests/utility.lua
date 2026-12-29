-- Offline native API doubles, no real TTS connection.
local tabs,chat,response={},{}
function printToAll(text) table.insert(chat,text) end
function sendExternalMessage(r) response=r end
Notes={
    getNotebookTabs=function() return tabs end,
    addNotebookTab=function(t) t.index=#tabs table.insert(tabs,t) return t.index end,
    editNotebookTab=function(t) tabs[t.index+1].body=t.body end
}
local inHand={type="Card",resting=true,use_hands=false,is_face_down=false,getZones=function() return {} end}
Player={getAvailableColors=function() return {"Blue"} end,
    Blue={getHandCount=function() return 1 end,getHandObjects=function() return {inHand} end}}
function getObjectsWithTag(tag)
    assert(tag=="GWayPublic")
    return {inHand,{type="Card",is_face_down=true,resting=true},
        {type="Scripting"},{type="Deck",resting=true,use_hands=false,is_face_down=false,getZones=function() return {} end},
        {type="Figurine",resting=true,use_hands=false,is_face_down=false,getZones=function() return {{type="Hidden"}} end}}
end
dofile("lua/Utility.lua")
onLoad()
local function call(action,n,text,revision)
    response=nil
    onExternalMessage({protocol="gway-tabletop/1",action=action,request_id=string.rep(n,32),
        text=text,revision=revision})
    return assert(response)
end
assert(not call("table_status","0").result.enabled)
onChat("!table on",{host=false})
assert(call("notebook_read","1").error=="disabled")
onChat("!table on",{host=true})
local counts=call("table_inventory","2").result
assert(counts.cards==0 and counts.zones==1 and counts.decks==1 and counts.pieces==0)
assert(not counts.native_turn)
Turns={enable=true,turn_color="Blue",order={"SECRET"}}
local function turn() return call("table_inventory","2").result.native_turn end
onChat("!table turns on",{host=false})
assert(not turn())
onChat("!table turns on",{host=true})
assert(turn().state=="active" and turn().color=="Blue" and not turn().order)
Turns.turn_color="Red"
assert(turn().color=="Red")
Turns.turn_color="Black"
assert(turn().state=="unknown" and not turn().color)
Turns.enable=false
assert(turn().state=="disabled" and not turn().color)
Turns=nil
assert(turn().state=="unknown")
onChat("!table turns off",{host=true})
assert(not turn())
onChat("!table turns on",{host=true})
onPlayerChangeColor()
onChat("!table on",{host=true})
assert(not turn())
tabs[1]={title="GWay Rules",color="Blue",body="SECRET",index=0}
local before=call("notebook_read","3")
assert(not before.result.exists and before.result.body=="")
local rev=before.revision
assert(call("chat_announce","4","[red]",rev).error=="invalid_arguments")
local done=call("chat_announce","4","Hola",rev)
assert(done.result.accepted and call("chat_announce","4","Hola",rev).revision==done.revision)
assert(#chat==1 and chat[1]=="GWay · Hola")
assert(call("chat_announce","4","Other",rev).error=="request_conflict")
assert(call("notebook_write","5","Uno",rev).error=="stale_revision")
local first=call("notebook_write","5","Uno",done.revision)
assert(first.result.accepted and tabs[2].color=="Grey")
assert(call("notebook_read","6").result.body=="Uno")
local edit=call("notebook_write","7","Dos",first.revision)
assert(edit.result.accepted and tabs[2].body=="Dos" and tabs[1].body=="SECRET")
tabs[2].color="White"
assert(call("notebook_read","8").error=="forbidden")
tabs[2].color="Grey"
tabs[2].body="Human edit"
assert(call("notebook_write","9","Tres",edit.revision).error=="forbidden")
assert(tabs[2].body=="Human edit")
onPlayerChangeColor()
assert(call("table_inventory","a").error=="disabled")
onChat("!table on",{host=true})
assert(call("notebook_read","b").error=="forbidden")
assert(call("chat_announce","4","Hola",rev).error=="stale_revision")
onLoad()
assert(not call("table_status","c").result.enabled)
print("Utility adapter passed")

Time={time=10}
local hits=0
local yaw=45
local function blank() return "" end
local function yes() return true end
local function no() return false end
local piece={type="Figurine",getLuaScript=blank,hasTag=yes,resting=true,use_hands=false,
    is_face_down=false,interactable=true,getLock=no,getPosition=function() return {x=1,y=1,z=1} end,
    getRotation=function() return {x=0,y=yaw,z=0} end,getZones=function() return {} end,
    highlightOn=function(_,seconds) assert(seconds==2) hits=hits+1 end}
local selected={piece}
local host={host=true,getSelectedObjects=function() return selected end}
local zone={type="Scripting",getLuaScript=blank,hasTag=yes,
    getObjects=function(ignore) assert(ignore==true) return {piece} end}
local objects={piece,zone}
function getObjects() return objects end
function printToColor() end
local function inspect() return call("object_inspect","1") end
local function arm()
    onChat("!piece highlight",host)
    return inspect()
end
local function pulse(r,n)
    response=nil
    onExternalMessage({protocol="gway-tabletop/1",action="object_highlight",request_id=string.rep(n,32),
        handle=r.result.handle,revision=r.revision})
    return assert(response)
end
onChat("!table on",host)
onChat("!piece highlight",{host=false})
assert(inspect().error=="forbidden")
onChat("!piece inspect",host)
local r=inspect()
assert(r.result.yaw==45 and r.result.public_zone and not r.result.highlight_allowed)
assert(pulse(r,"2").error=="forbidden")
r=arm()
assert(pulse(r,"2").result.accepted and pulse(r,"2").result.accepted and hits==1)
assert(pulse(r,"3").error=="stale_revision")
r=arm()
arm()
assert(pulse(r,"3").error=="forbidden")
r=arm()
zone.hasTag=no
assert(pulse(r,"3").error=="forbidden")
zone.hasTag=yes
zone.type="Hand"
assert(arm().error=="forbidden")
zone.type="Hidden"
assert(arm().error=="forbidden")
zone.type="Scripting"
objects={piece,zone,zone}
assert(arm().error=="forbidden")
objects={piece}
assert(not arm().result.public_zone)
piece.type="Card"
assert(arm().error=="forbidden")
piece.type="Figurine"
piece.getLock=yes
assert(arm().error=="forbidden")
piece.getLock=no
piece.getLuaScript=function() return "secret" end
assert(arm().error=="forbidden")
piece.getLuaScript=blank
selected={piece,inHand}
assert(arm().error=="forbidden")
selected={piece}
r=arm()
yaw=90
assert(pulse(r,"3").error=="forbidden")
r=arm()
Time.time=40
assert(pulse(r,"3").error=="forbidden")
r=arm()
onObjectPickUp("White",piece)
assert(pulse(r,"3").error=="forbidden")
r=arm()
onChat("!piece off",host)
assert(pulse(r,"3").error=="forbidden")
r=arm()
onPlayerDisconnect()
assert(pulse(r,"3").error=="disabled")
assert(hits==1)
print("Host-scoped piece observations and highlight passed")
dofile("tests/lab.lua")
