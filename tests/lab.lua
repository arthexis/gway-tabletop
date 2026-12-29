-- Isolated doubles. No local sockets or live client.
dofile("lua/Lab.lua")
local frames,timers,reply,selected,world,hand,zone,items
local hits=0
Time={time=10}
Wait={frames=function(f) table.insert(frames,f) end,time=function(f) table.insert(timers,f) end}
function sendExternalMessage(r) reply=r end
function getObjects() return world end
local host={host=true,seated=true,color="White",steam_id="12345",
    getSelectedObjects=function() return selected end,
    getHandCount=function() return 1 end,getHandObjects=function() return hand end}
Player={White=host,getAvailableColors=function() return {"White"} end}
local function piece(id,kind)
    local o={type=kind or "Card",resting=true,use_hands=false,is_face_down=false,interactable=true,
        pos={x=0,y=1,z=0},rot={x=0,y=0,z=0},getGUID=function() return id end,
        getLuaScript=function() return "" end,hasTag=function(t) return t=="GWayPublic" end,
        getLock=function() return false end}
    o.getPosition=function() return o.pos end
    o.getRotation=function() return o.rot end
    o.getScale=function() return {x=1,y=1,z=1} end
    o.getZones=function() for _,v in ipairs(items) do if v==o then return {zone} end end return {} end
    return o
end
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
    onExternalMessage({protocol="gway-tabletop/1",request_id=string.rep(id or "a",32),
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
