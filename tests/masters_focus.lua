-- Offline two-seat fixture. The real event handlers run in a fresh environment.
local env=setmetatable({}, {__index=_G})
local views,objects={},{}
env.lab={xml="fixture",assets={},cards={ac0000="ARI2",ac0001="CAN2"}}
env.UI={
    setXml=function(x) assert(x=="fixture") views={} end,
    setAttribute=function(id,k,v) assert(k=="active") views[id]=v=="true" end
}
env.Player={getAvailableColors=function() return {} end}
for i,color in ipairs({"White","Blue"}) do
    local p={steam_id="7656119800000000"..i,seated=true,hand={}}
    p.getHandObjects=function() return p.hand end
    p.getHandCount=function() return 1 end
    p.getHoverObject=function() return p.hover end
    env.Player[color]=p
end
env.getObjectFromGUID=function(guid) return objects[guid] end
for guid,id in pairs(env.lab.cards) do
    local o={type="Card",resting=true,is_face_down=false,reads=0,zones={}}
    o.getGUID=function() return guid end
    o.getGMNotes=function() o.reads=o.reads+1 return "gway:game:masters:"..id end
    o.getZones=function() return o.zones end
    objects[guid]=o
end
assert(loadfile("design/masters-halo/focus.lua","t",env))()
local w,b=env.Player.White,env.Player.Blue
local a,z=objects.ac0000,objects.ac0001
w.hover,b.hover=a,z
local function focus(c) env.onScriptingButtonDown(1,c) end
env.onLoad()
focus("White") focus("Blue")
assert(views.WhiteARI2 and views.BlueCAN2 and not views.BlueARI2)
env.onObjectHover("White",nil)
assert(not views.WhiteARI2 and views.BlueCAN2)
env.onScriptingButtonUp(1,"Blue")
assert(not views.BlueCAN2)
w.hand={a}
a.zones={{type="Hand"}}
a.resting=false
b.hover=a
local reads=a.reads
focus("Blue") focus("Grey")
assert(not views.BlueARI2 and a.reads==reads)
focus("White")
assert(views.WhiteARI2)
w.steam_id="76561198000000003"
env.onUpdate()
assert(not views.WhiteARI2)
focus("White")
w.hand={}
a.resting=true
a.zones={}
env.onUpdate()
assert(not views.WhiteARI2)
a.is_face_down=true
reads=a.reads
focus("Blue")
a.is_face_down=false
a.zones={{type="FogOfWar"}}
focus("Blue")
assert(a.reads==reads and not views.BlueARI2)
a.zones={}
focus("Blue")
assert(views.BlueARI2)
env.onPlayerChangeColor("Blue")
assert(not views.BlueARI2)
focus("White")
env.onObjectEnterContainer({},a)
assert(not views.WhiteARI2)
focus("White")
a.is_face_down=true
env.onUpdate()
assert(not views.WhiteARI2)
env.onLoad()
assert(not next(views))
print("Masters private focus events passed")

env.lab.preview=true
a.is_face_down=false
w.hover=a
env.onObjectHover("White",a)
assert(views.WhiteARI2 and not views.BlueARI2)
env.onObjectHover("White",nil)
assert(not views.WhiteARI2)
w.hand={a}
b.hover=a
env.onObjectHover("Blue",a)
assert(not views.BlueARI2)
