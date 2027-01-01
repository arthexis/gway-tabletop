-- Execute after Global.lua produced by the actual scene generator.
local items={}
local queued,frames={},{}
local messages, lamps, moves, flippers={}, {}, {}, {}
local board
local reserves, reserveHistory={}, {}
UI={setXml=function(xml) assert(xml:find("Listo")) end,
    setAttribute=function(id,key,value)
        if id:find("^reserve") then reserves[id]=value reserveHistory[#reserveHistory+1]=value end
        if id=="story" then messages[#messages+1]=value end
        if id=="pickWhite2" and key=="active" and value=="true" then lamps.slot=true end
    end}
Global={setVectorLines=function(lines) board=lines end}
local function object(guid,x)
    local o={lines={},x=x,z=0}
    o.getGUID=function() return guid end
    o.getPosition=function() return {x=o.x,y=1,z=o.z} end
    o.positionToLocal=function(p) return {p.x-o.x,p.y-1,p.z-o.z} end
    o.setVectorLines=function(lines) o.lines=lines end
    o.highlightOn=function() lamps[guid]=true end
    o.highlightOff=function() lamps[guid]=false end
    o.setPositionSmooth=function(pos) moves[#moves+1]=guid o.x=pos[1] o.z=pos[3] end
    o.flip=function() flippers[#flippers+1]=guid end
    return o
end
for i=0,11 do local g=string.format("df%04x",i) items[g]=object(g,i*3) end
for i=1,6 do local g="df00a"..i items[g]=object(g,12+i) end
items.df00c1=object("df00c1",-8)
function getObjectFromGUID(guid) return items[guid] end
local time=0
Wait={time=function(fn,delay) queued[#queued+1]={at=time+delay,fn=fn} end,
      frames=function(fn) frames[#frames+1]=fn end}
local function nextBeat()
    table.sort(queued,function(a,b) return a.at<b.at end)
    local e=table.remove(queued,1)
    time=e.at
    e.fn()
    local pending=frames frames={}
    for _,f in ipairs(pending) do f() end
end
local white,blue={color="White",host=true},{color="Blue"}
onLoad()
assert(#board==8)
visualStage(white,"","pickBlue1") -- cannot stage for the other seat
visualStage(white,"","pickWhite1")
visualReady(white)
assert(#flippers==0 and #queued==0)
visualReady(blue) -- optional slot empty
assert(#flippers==1 and flippers[1]=="df000a")
nextBeat()
assert(#items.df0000.lines==2 and lamps.df0000)
local oldTip=items.df0000.lines[1].points[2][1]
items.df0001.x=items.df0001.x+1
nextBeat()
assert(lamps.df0001 and items.df0000.lines[1].points[2][1]~=oldTip)
nextBeat()
assert(#items.df0000.lines==0)
while #queued>0 and #reserveHistory==0 do nextBeat() end
assert(items.df00a5.x==17 and items.df00a6.x==18)
assert(reserves.reserveWhite=="1" and reserves.reserveBlue=="1")
while #queued>0 do nextBeat() end
assert(moves[1]=="df0006" and moves[2]=="df0005")
local woundCount=0
for _,guid in ipairs(moves) do if guid=="df00c1" then woundCount=woundCount+1 end end
assert(woundCount==1)
for i=1,6 do assert(items["df00a"..i].z==(i%2==1 and 7 or -7)) end
assert(reserves.reserveWhite=="0" and reserves.reserveBlue=="0")
assert(lamps.slot and #board==10)
for _,line in ipairs(board) do assert(line.color[1]~=1 or line.color[2]~=.64) end
for i=1,9 do
    local found=false
    for _,m in ipairs(messages) do if m:find("Reto "..i.." ·",1,true) then found=true end end
    assert(found)
end
for _,o in pairs(items) do assert(#o.lines==0) end
visualStop(white)
assert(#frames==0)
print("Visual lab: readiness, nine causal arrows, movement, Archivo and dynamic widgets passed")
