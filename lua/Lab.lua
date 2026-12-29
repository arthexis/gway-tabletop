-- Isolated, unscripted lab only. The host chooses the operation and targets.
-- No client-supplied seat, GUID, coordinates or script.
local rule=labRuleAdapter -- supplied only by the optional Tomo bundle
local protocol="gway-tabletop/1"
local plan, receipt, focus
local owned,nextPing={},0
-- Save schema v2. Input is always a locally chosen operation, never remote Lua.
local completed,interrupted=0,false
local function clearUI()
    focus=nil
    if not rule then UI.setXml("") end
end
local function record()
    return JSON.encode({version=2,completed=completed,interrupted=interrupted})
end
local function restore(raw)
    completed,interrupted=0,false
    if not raw or raw=="" then return end
    local ok,v=pcall(JSON.decode,raw)
    if not ok or type(v)~="table" then interrupted=true return end
    if v.version==1 then v.completed=v.count v.interrupted=false
    elseif v.version~=2 then interrupted=true return end
    if type(v.completed)~="number" or v.completed%1~=0 or v.completed<0
        or v.completed>1000000 or type(v.interrupted)~="boolean" then interrupted=true return end
    completed,interrupted=v.completed,v.interrupted
end

local function revoke()
    owned={}
    plan=nil
    receipt=nil
    clearUI()
end
local function chain(fn,after)
    return function(...)
        after(...)
        if rule and fn then return fn(...) end
    end
end
onLoad=chain(onLoad,function(saved) revoke() if not rule then restore(saved) else interrupted=false end end)
if not rule then onSave=record end
onPlayerChangeColor=chain(onPlayerChangeColor,revoke)
onPlayerDisconnect=chain(onPlayerDisconnect,revoke)
onPlayerConnect=chain(onPlayerConnect,revoke)
onObjectPickUp=chain(onObjectPickUp,function() plan=nil clearUI() end)
function labClose(p) if p.host then clearUI() end end
local function nonce()
    local s=""
    for i=1,4 do s=s..string.format("%08x",math.random(1,99999999)) end
    return s
end
local function actor(p)
    return p and p.host==true and p.seated==true and p.color~="Grey" and p.color~="Black"
        and type(p.steam_id)=="string" and p.steam_id:match("^[1-9]%d+$")
        and Player[p.color].steam_id==p.steam_id and Player[p.color].host
end
local function same(g)
    local p=Player[g.color]
    return actor(p) and p.steam_id==g.owner
end
local function pose(o)
    local p,r,s=o.getPosition(),o.getRotation(),o.getScale()
    return table.concat({p.x,p.y,p.z,r.x,r.y,r.z,s.x,s.y,s.z},"/")
end
-- Only a single registered public scripting zone. Reject unknown scene types.
local function scene()
    local zone,objects,held=nil,{},{}
    for _,color in ipairs(Player.getAvailableColors()) do
        local p=Player[color]
        for i=1,p.getHandCount() do
            for slot,o in ipairs(p.getHandObjects(i)) do
                if held[o] then held[o]="ambiguous" else held[o]={color=color,index=i,slot=slot} end
            end
        end
    end
    for _,o in ipairs(getObjects()) do
        assert(o.getLuaScript()=="")
        if o.type=="Scripting" then
            assert(not zone and o.hasTag("GWayPublic"))
            zone=o
        elseif o.type=="Hand" then
            for _,x in ipairs(o.getObjects(true)) do held[x]=held[x] or "unknown" end
        else
            assert(o.type=="Card" or o.type=="Deck" or o.type=="Figurine"
                or o.type=="Dice" or o.type=="Counter" or o.type=="Clock" or o.type=="Block")
            objects[o]=true
        end
    end
    local members,n={},0
    if zone then
        for _,o in ipairs(zone.getObjects(true)) do
            assert(objects[o] and not members[o])
            members[o]=true
            n=n+1
        end
    end
    assert(n<=16)
    local function public(o,locked)
        assert(objects[o] and not held[o] and o.use_hands==false and o.hasTag("GWayPublic"))
        assert((o.is_face_down==false or o.type=="Dice") and o.resting and not o.held_by_color and not o.spawning)
        assert(o.interactable==true and o.getLock()==(locked or false))
        local zones=o.getZones()
        assert((members[o] and #zones==1 and zones[1]==zone) or (not members[o] and #zones==0))
    end
    for o in pairs(members) do
        assert(o.type=="Card" or o.type=="Deck" or o.type=="Figurine")
        public(o)
    end
    return {zone=zone,n=n,members=members,public=public,objects=objects,held=held}
end
local function identity(o)
    local guid=o.getGUID()
    assert(#guid==6 and guid:match("^[a-f0-9]+$"))
    return guid
end
local function ordered(o)
    if o.type=="Card" then return identity(o) end
    assert(o.type=="Deck")
    local ids={}
    for i,entry in ipairs(o.getObjects()) do
        assert(type(entry.guid)=="string" and #entry.guid==6 and entry.guid:match("^[a-f0-9]+$"))
        ids[i]=entry.guid
    end
    assert(#ids>=2 and #ids<=54)
    return table.concat(ids)
end
local function within(a,b)
    return math.abs(a.x-b.x)<0.25 and math.abs(a.z-b.z)<0.25 and math.abs(a.y-b.y)<2
end
local function clearDestination(s,o,target)
    assert(math.abs(target.x)<=12 and math.abs(target.z)<=8 and target.y>=0 and target.y<=5)
    local size=o and o.getBounds().size or {x=1,y=1,z=1}
    assert(size.x<=4 and size.z<=4 and size.y<=5)
    for other in pairs(s.objects) do
        if other~=o then
            local b=other.getBounds()
            assert(math.abs(target.x-b.center.x)>3+b.size.x/2
                or math.abs(target.z-b.center.z)>3+b.size.z/2)
        end
    end
    for _,color in ipairs(Player.getAvailableColors()) do
        local p=Player[color]
        for i=1,p.getHandCount() do
            local h=p.getHandTransform(i)
            local radius=math.abs(h.scale.x)+math.abs(h.scale.z)+3
            assert(math.abs(target.x-h.position.x)>radius or math.abs(target.z-h.position.z)>radius)
        end
    end
end
local function gesture(g,s)
    local op,a=g.op,g.objects[1]
    assert(#g.objects==1 and not s.members[a])
    local pos=a.getPosition()
    if op=="rotate" or op=="move" or op=="deposit" then
        assert(a.type=="Figurine")
    elseif op=="extract" then
        assert(a.type=="Deck")
        g.order=ordered(a)
        assert(#g.order>=18)
        g.key=g.key..g.order
    elseif op=="play" then
        assert(a.type=="Card" and type(s.held[a])=="table" and s.held[a].color==g.color and a.is_face_down==false and s.objects[a] and a.use_hands==true)
        g.key=g.key.."/"..s.held[a].index.."/"..s.held[a].slot
        assert(a.getLuaScript()=="" and a.hasTag("GWayPlayable") and a.hasTag("GWayPublic") and a.getLock()==false)
        assert(not a.held_by_color and not a.spawning and a.interactable and not s.members[a])
    else error("unsupported") end
    if op=="rotate" then
        local r=a.getRotation()
        g.yaw=(r.y+90)%360
        g.target=pos
    elseif op=="deposit" then
        assert(s.zone and s.n==0)
        g.target=s.zone.getPosition()
        local size=s.zone.getScale()
        assert(size.x>=5 and size.z>=5)
    else
        assert(not s.zone)
        g.target={x=0,y=2,z=0}
        assert(not within(pos,g.target))
    end
    clearDestination(s,a,g.target)
end
-- Generic tools share the local plan, consent, expiry and one-shot receipt.
-- All ownership below is transient. Never adopt a saved object by tag alone.
local globalOps={spawn=true,handup=true,handdown=true,nextturn=true,note=true,erase=true}
local pieceOps={lock=true,unlock=true,roll=true,ping=true,camera=true,mark=true,guard=true,
    remove=true,increment=true,decrement=true,score=true,start=true,pause=true,resume=true}

local function tabFor(color)
    local found
    for _,tab in pairs(Notes.getNotebookTabs()) do
        if tab.title=="GWay Lab" and tab.color==color then
            assert(not found)
            found=tab
        end
    end
    return found
end
local function ownedTab(g)
    local tab=tabFor(g.color)
    local old=owned.note
    if tab or old then
        assert(tab and old and old.owner==g.owner and old.color==g.color
            and tab.index==old.index and tab.body==old.body)
    end
    return tab
end
local function handKey(h)
    local p,r,s=h.position,h.rotation,h.scale
    return table.concat({p.x,p.y,p.z,r.x,r.y,r.z,s.x,s.y,s.z},"/")
end
local function emptyHand(p)
    assert(p.getHandCount()==1 and #p.getHandObjects(1)==0)
    local h=p.getHandTransform(1)
    assert(h.position.y>=0 and h.position.y<=8)
    return h
end
local function counter(o)
    assert(o.type=="Counter")
    local n=o.Counter.getValue()
    assert(type(n)=="number" and n%1==0 and n>=0 and n<=999)
    return n
end
local function permitted(g,s,p)
    local op,o=g.op,g.objects[1]
    assert(not s.zone and #g.objects==(globalOps[op] and 0 or 1))
    local key=""
    if op=="handup" or op=="handdown" then
        assert(not next(s.objects) and not next(s.held))
        local h=emptyHand(p)
        key=handKey(h)
        local pos=h.position
        if op=="handdown" then
            assert(owned.hand and owned.hand.owner==g.owner and owned.hand.after==key)
            g.target=owned.hand.original
        else
            assert(not owned.hand and pos.y<=7)
            g.original={x=pos.x,y=pos.y,z=pos.z}
            g.target={x=pos.x,y=pos.y+1,z=pos.z}
        end
        g.handResult=handKey({position=g.target,rotation=h.rotation,scale=h.scale})
    elseif op=="nextturn" then
        assert(Turns.enable and Turns.turn_color==g.color)
        local color=Turns.getNextTurnColor()
        assert(color and color~=g.color and color~="Grey" and color~="Black")
        local who=Player[color]
        assert(who and who.seated and type(who.steam_id)=="string" and who.steam_id:match("^[1-9]%d+$"))
        g.nextColor,g.nextOwner=color,who.steam_id
        key=color.."/"..who.steam_id
    elseif op=="note" then
        local tab=ownedTab(g)
        key=tab and tab.body or "-"
    elseif op=="spawn" then
        assert(not owned.block and not next(s.objects) and not next(s.held))
        g.target={x=0,y=2,z=0}
        clearDestination(s,nil,g.target)
    elseif op=="remove" then
        assert(owned.block and owned.block.owner==g.owner and owned.block.object==o
            and o.type=="Block" and o.hasTag("GWayTemporary") and pose(o)==owned.block.pose
            and o.getJSON()==owned.block.data)
    elseif op=="unlock" then
        assert(owned.lock and owned.lock.owner==g.owner and owned.lock.object==o
            and owned.lock.pose==pose(o) and o.getLock())
    elseif op=="lock" then
        assert(o.type=="Figurine" and not owned.lock)
    elseif op=="roll" then
        assert(o.type=="Dice" and o.getData().Name=="Die_6" and not next(s.held))
        clearDestination(s,o,o.getPosition())
        g.before=pose(o)
    elseif op=="increment" or op=="decrement" or op=="score" then
        local n=counter(o)
        g.value=n+(op=="increment" and 1 or op=="decrement" and -1 or 0)
        assert(g.value>=0 and g.value<=999)
        key=tostring(n)
        g.view.value=n
    elseif op=="start" or op=="pause" or op=="resume" then
        assert(o.type=="Clock")
        if op=="start" then
            assert(not owned.clock and o.Clock.getValue()==0 and o.hasTag("GWayStopwatch"))
        else
            assert(owned.clock and owned.clock.object==o and owned.clock.owner==g.owner
                and o.Clock.paused==(op=="resume"))
        end
    elseif op=="mark" then
        assert(not owned.line and #Global.getVectorLines()==0)
    elseif op=="erase" then
        assert(owned.line and owned.line.owner==g.owner
            and JSON.encode(Global.getVectorLines())==owned.line.snapshot)
    elseif op=="ping" then
        assert(Time.time>=nextPing)
    elseif op=="guard" then
        assert(o.type=="Figurine")
    else assert(op=="camera") end
    g.key=g.key.."|"..key
end

if not rule then
    function onPlayerAction(_,action,targets)
        local guard=owned.guard
        if not guard or (action~=Player.Action.Delete and action~=Player.Action.Cut) then return end
        local ok,valid=pcall(function()
            if Time.time>=guard.untilTime or not same(guard) then return false end
            scene().public(guard.object)
            return pose(guard.object)==guard.pose
        end)
        if not ok or not valid then owned.guard=nil return end
        for _,target in ipairs(targets) do
            if target==guard.object then return false end
        end
    end
end

local function executeTool(g)
    local op,o,p=g.op,g.objects[1],Player[g.color]
    if op=="nextturn" then
        Turns.turn_color=g.nextColor
        return function()
            local who=Player[g.nextColor]
            assert(Turns.enable and Turns.turn_color==g.nextColor and who.seated and who.steam_id==g.nextOwner)
            return "turn"
        end
    elseif op=="handup" or op=="handdown" then
        p.setHandTransform({position=g.target},1)
        return function()
            assert(handKey(emptyHand(p))==g.handResult and not next(scene().objects))
            if op=="handup" then
                owned.hand={original=g.original,after=g.handResult,owner=g.owner}
            else owned.hand=nil end
            return g.handResult
        end
    elseif op=="note" then
        local before=ownedTab(g)
        local tab={title="GWay Lab",color=g.color,body="Completed actions: "..completed}
        if before then
            tab.index=before.index
            Notes.editNotebookTab(tab)
        else tab.index=Notes.addNotebookTab(tab) end
        assert(type(tab.index)=="number" and tab.index>=0)
        owned.note={index=tab.index,body=tab.body,owner=g.owner,color=g.color}
        return function() assert(ownedTab(g)) return "note" end
    elseif op=="mark" or op=="erase" then
        if op=="erase" then
            Global.setVectorLines({})
            owned.line=nil
            return function() assert(#Global.getVectorLines()==0) return "empty" end
        end
        local pos=o.getPosition()
        local points={{x=pos.x-1,y=0.1,z=pos.z},{x=pos.x+1,y=0.1,z=pos.z}}
        Global.setVectorLines({{points=points,color={1,0,0},thickness=0.1}})
        return function()
            local lines=Global.getVectorLines()
            assert(#lines==1 and #lines[1].points==2)
            for i,v in ipairs(lines[1].points) do
                assert(math.abs(v.x-points[i].x)<0.001 and math.abs(v.z-points[i].z)<0.001)
            end
            local snapshot=JSON.encode(lines)
            owned.line={owner=g.owner,snapshot=snapshot}
            return snapshot
        end
    elseif op=="spawn" then
        local block=assert(spawnObject({type="BlockSquare",position=g.target,sound=false}))
        block.use_hands=false
        block.addTag("GWayPublic")
        block.addTag("GWayTemporary")
        return function()
            scene().public(block)
            assert(block.type=="Block" and block.hasTag("GWayTemporary") and within(block.getPosition(),g.target))
            local data=block.getJSON()
            assert(type(data)=="string" and #data>0 and #data<=65536)
            owned.block={owner=g.owner,object=block,pose=pose(block),data=data}
            return identity(block)..pose(block)
        end
    elseif op=="remove" then
        local id=identity(o)
        owned.block=nil
        o.destruct()
        return function()
            assert(not scene().objects[o] and not getObjectFromGUID(id))
            return "removed"
        end
    elseif op=="lock" or op=="unlock" then
        local locked=op=="lock"
        local before=pose(o)
        o.setLock(locked)
        return function()
            scene().public(o,locked)
            assert(pose(o)==before and o.getLock()==locked)
            owned.lock=locked and {object=o,owner=g.owner,pose=before} or nil
            return before
        end
    elseif op=="roll" then
        o.roll()
        return function()
            scene().public(o)
            assert(pose(o)~=g.before)
            local r=o.getRotation()
            for _,angle in ipairs({r.x,r.z}) do assert(math.abs((angle+45)%90-45)<3) end
            local face=o.getRotationValue()
            assert(type(face)=="number" and face%1==0 and face>=1 and face<=6)
            g.reading=face
            return pose(o).."/"..face
        end
    elseif op=="increment" or op=="decrement" then
        o.Counter.setValue(g.value)
        return function()
            scene().public(o)
            assert(counter(o)==g.value)
            g.reading=g.value
            return pose(o)
        end
    elseif op=="start" or op=="pause" or op=="resume" then
        if op=="start" then
            o.Clock.startStopwatch()
            owned.clock={object=o,owner=g.owner}
        else o.Clock.pauseStart() end
        return function()
            scene().public(o)
            local seconds=o.Clock.getValue()
            assert(o.Clock.paused==(op=="pause") and seconds>=0 and seconds<86400)
            g.reading=math.floor(seconds)
            return pose(o)
        end
    elseif op=="ping" then
        nextPing=Time.time+5
        p.pingTable(o.getPosition())
    elseif op=="camera" then
        p.lookAt({position=o.getPosition(),pitch=50,distance=12})
    elseif op=="score" then
        UI.setXml('<Panel id="labScore" width="180" height="60" color="#173349"><Text color="White">Score: '..g.value..'</Text></Panel>')
        Wait.time(function() if receipt and receipt.before==g.rev then clearUI() end end,10)
    elseif op=="guard" then
        owned.guard={color=g.color,owner=g.owner,object=o,pose=pose(o),untilTime=Time.time+30}
    else error("invalid operation") end
    return function()
        scene().public(o)
        if op=="score" then assert(counter(o)==g.value) end
        return pose(o)
    end
end

local function capture(p,op,prior)
    assert(actor(p))
    if rule then return rule.capture(p,op,prior) end
    local s=scene()
    local list=p.getSelectedObjects()
    if op=="unlock" and #list==0 and owned.lock then list={owned.lock.object} end
    if globalOps[op] then assert(#list==0) else assert(#list>=1 and #list<=2) end
    local keys,counts={},{Card=0,Deck=0,Figurine=0}
    for o in pairs(s.members) do counts[o.type]=counts[o.type]+1 end
    for o in pairs(s.members) do table.insert(keys,identity(o)..pose(o)) end
    table.sort(keys)
    local key=(s.zone and identity(s.zone)..pose(s.zone) or "-")..table.concat(keys,",")
    for _,o in ipairs(list) do
        if op~="play" then s.public(o,op=="unlock") end
        key=key.."|"..identity(o)..pose(o)
    end
    local g={op=op,owner=p.steam_id,color=p.color,key=key,objects=list,zone=s.zone,zonePose=s.zone and pose(s.zone),
        view={adapter="lab_v2",completed=completed,operation=op,selected=#list,occupied=s.n,members=counts,
              capacity=s.zone and 16 or 0,audience="public",bound=true}}
    if pieceOps[op] or globalOps[op] then
        g.view.adapter="lab_v3"
        permitted(g,s,p)
    elseif op=="join" then
        local a,b=list[1],list[2]
        assert(#list==2 and a~=b and b.type=="Card" and not s.members[a] and not s.members[b])
        g.order=ordered(a)..ordered(b)
        assert(#g.order<=54*6)
        local seen={}
        for id in g.order:gmatch("......") do assert(not seen[id]) seen[id]=true end
        g.key=g.key..g.order
    else
        if op~="inspect" and op~="focus" and op~="notify" then gesture(g,s) end
    end
    return g
end
local function current(g)
    if not g or Time.time>=g.expires or not same(g) then return false end
    local now=capture(Player[g.color],g.op,g)
    if now.key~=g.key or now.group~=g.group or now.zone~=g.zone or #now.objects~=#g.objects then return false end
    for i,o in ipairs(g.objects) do if now.objects[i]~=o then return false end end
    return true
end
if not rule then
    function onUpdate()
        if focus then
            local ok,valid=pcall(current,focus)
            if not ok or not valid then clearUI() end
        elseif plan and Time.time>=plan.expires then
            plan=nil
            clearUI()
        end
    end
end
function labDecision(p,_,id)
    local g=plan
    if rule or not g or g.op~="play" or g.confirmed or not p.host
        or p.color~=g.color or p.steam_id~=g.owner then return end
    if id=="deny"..g.rev then plan=nil clearUI() return end
    if id~="allow"..g.rev then return end
    clearUI()
    local ok,valid=pcall(current,g)
    if ok and valid then g.confirmed=true else plan=nil end
end
local originalChat=onChat
function onChat(message,p)
    local op=message:match("^!lab (%a+)$")
    if not op then
        if rule then return originalChat(message,p) end
        return true
    end
    if not p.host then return false end
    if receipt and receipt.state=="pending" then return false end
    if op=="off" then revoke() interrupted=false return false end
    if interrupted or (receipt and receipt.state=="unknown") then
        printToColor("Inspect the table before !lab off.",p.color)
        return false
    end
    plan=nil
    clearUI()
    local ok,g=pcall(capture,p,op)
    if ok then
        g.rev=nonce().."-1"
        g.expires=Time.time+30
        plan=g
        g.confirmed=op=="inspect"
        if op=="play" then
            UI.setXml('<Panel visibility="'..g.color..'" width="420" height="150" color="#173349">'
                ..'<VerticalLayout><Text color="White">Reveal selected card at center?</Text>'
                ..'<Button id="allow'..g.rev..'" onClick="labDecision">Reveal</Button>'
                ..'<Button id="deny'..g.rev..'" onClick="labDecision">Cancel</Button></VerticalLayout></Panel>')
        elseif not g.confirmed then
            p.showConfirmDialog("Allow one GWay action: "..op.."?",function(caller)
                if caller~=g.color or plan~=g or g.confirmed then return end
                local safe,valid=pcall(current,g)
                if safe and valid then g.confirmed=true else plan=nil end
            end)
        end
    else
        printToColor("No eligible action.",p.color)
    end
    return false
end
local function perform(g)
    local op,a=g.op,g.objects[1]
    if op=="notify" then
        printToColor("GWay: public selection verified.",g.color)
        return function() return "submitted" end
    end
    if op=="focus" then
        focus=g
        local text="Public "..a.type.." / "..math.floor(a.getRotation().y+0.5)%360 .." degrees"
        UI.setXml('<Panel visibility="'..g.color..'" width="340" height="100" position="0 210 0" color="#173349"><VerticalLayout><Text color="White">'..text..'</Text><Button onClick="labClose">Close</Button></VerticalLayout></Panel>')
        Wait.time(function() if receipt and receipt.before==g.rev then clearUI() end end,8)
        return function() assert(current(g)) return "submitted" end
    end
    local target=a
    if op=="rotate" then
        local r=a.getRotation()
        a.setRotationSmooth({x=r.x,y=g.yaw,z=r.z},false,true)
    elseif op=="extract" then
        target=a.takeObject({guid=g.order:sub(1,6),position=g.target,smooth=false})
    else
        if op=="play" then a.use_hands=false end
        if op=="move" then a.setPositionSmooth(g.target,false,true) else a.setPosition(g.target) end
    end
    return function()
        local s=scene()
        s.public(target)
        assert(s.zone==g.zone and within(target.getPosition(),g.target))
        if op=="deposit" then
            assert(s.n==1 and s.members[target] and pose(s.zone)==g.zonePose)
        else assert(not s.members[target]) end
        if op=="rotate" then assert(math.abs((target.getRotation().y-g.yaw+180)%360-180)<1) end
        if op=="extract" then
            s.public(a)
            assert(target.type=="Card" and identity(target)==g.order:sub(1,6)
                and ordered(a)==g.order:sub(7))
        end
        clearDestination(s,target,g.target)
        return identity(target)..pose(target)
    end
end
local function run(g)
    if rule then return rule.run(g) end
    if g.view.adapter=="lab_v3" then return executeTool(g) end
    if g.op~="join" then return perform(g) end
    local a,b=g.objects[1],g.objects[2]
    if a.type=="Card" then group({a,b}) else a.putObject(b) end
    return function()
        local s=scene()
        for o in pairs(s.objects) do
            if o.type=="Deck" and not s.members[o] and o.resting and not o.spawning then
                s.public(o)
                if ordered(o)==g.order and not s.objects[b] and (o==a or not s.objects[a]) then
                    return identity(o)..pose(o)
                end
            end
        end
    end
end
local function begin(g,id,reply)
    plan=nil
    local r={id=id,before=g.rev,after=g.rev:sub(1,32).."-2",state="pending"}
    receipt=r
    interrupted=true
    local function finish(success)
        if receipt~=r or r.state~="pending" then return end
        if success then interrupted=false completed=math.min(1000000,completed+1) end
        r.state=success and "verified" or "unknown"
        if success then
            r.result={verified=true}
            if g.reading then r.result.operation=g.op r.result.value=g.reading end
            reply(r.result,nil,r.after)
        else reply(nil,"outcome_unknown") end
    end
    local ok,check=pcall(run,g)
    if not ok then return finish(false) end
    local previous
    local function poll()
        if receipt~=r or r.state~="pending" then return end
        local valid,key=pcall(function() assert(same(g)) return check() end)
        if not valid then key=nil end
        if key and key==previous then return finish(true) end
        previous=key
        Wait.frames(poll,3)
    end
    Wait.time(function() finish(false) end,4)
    Wait.frames(poll,3)
end
function onExternalMessage(q)
    if type(q)~="table" or q.protocol~=protocol or type(q.request_id)~="string"
        or #q.request_id~=32 or not q.request_id:match("^[a-f0-9]+$") then return end
    local a,id=q.action,q.request_id
    local function reply(result,err,rev)
        sendExternalMessage({protocol=protocol,action=a,request_id=id,result=result,error=err,revision=rev})
    end
    if a~="table_plan" and a~="table_commit" then return reply(nil,"disabled") end
    for k in pairs(q) do
        if k~="protocol" and k~="action" and k~="request_id"
            and not (a=="table_commit" and k=="revision") then return reply(nil,"invalid_arguments") end
    end
    if a=="table_commit" and receipt then
        if receipt.id==id then
            if receipt.before~=q.revision then return reply(nil,"request_conflict") end
            if receipt.state=="verified" then return reply(receipt.result,nil,receipt.after) end
            return reply(nil,"outcome_unknown")
        end
        if receipt.state~="verified" then return reply(nil,"busy") end
    end
    local ok,valid=pcall(current,plan)
    if not ok or not valid then
        if plan then clearUI() end
        plan=nil
        return reply(nil,"forbidden")
    end
    if not plan.confirmed then return reply(nil,"forbidden") end
    if a=="table_plan" then return reply(plan.view,nil,plan.rev) end
    if q.revision~=plan.rev then return reply(nil,"stale_revision") end
    if plan.op=="inspect" then return reply(nil,"forbidden") end
    begin(plan,id,reply)
end
