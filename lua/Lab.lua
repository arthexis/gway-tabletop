-- Isolated, unscripted lab only. The host chooses the operation and targets.
-- No client-supplied seat, GUID, coordinates or script.
local protocol="gway-tabletop/1"
local plan, receipt
local function revoke() plan=nil receipt=nil end
function onLoad() revoke() end
function onPlayerChangeColor() revoke() end
function onPlayerDisconnect() revoke() end
function onPlayerConnect() revoke() end
function onObjectPickUp() plan=nil end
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
            for _,o in ipairs(p.getHandObjects(i)) do held[o]=true end
        end
    end
    for _,o in ipairs(getObjects()) do
        assert(o.getLuaScript()=="")
        if o.type=="Scripting" then
            assert(not zone and o.hasTag("GWayPublic"))
            zone=o
        elseif o.type=="Hand" then
            for _,x in ipairs(o.getObjects(true)) do held[x]=true end
        else
            assert(o.type=="Card" or o.type=="Deck" or o.type=="Figurine")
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
    local function public(o)
        assert(objects[o] and not held[o] and o.use_hands==false and o.hasTag("GWayPublic"))
        assert(o.is_face_down==false and o.resting and not o.held_by_color and not o.spawning)
        assert(o.interactable==true and o.getLock()==false)
        local zones=o.getZones()
        assert((members[o] and #zones==1 and zones[1]==zone) or (not members[o] and #zones==0))
    end
    for o in pairs(members) do public(o) end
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
local function capture(p,op)
    assert(actor(p))
    local s=scene()
    local list=p.getSelectedObjects()
    assert(#list>=1 and #list<=2)
    local keys,counts={},{Card=0,Deck=0,Figurine=0}
    for o in pairs(s.members) do counts[o.type]=counts[o.type]+1 end
    for o in pairs(s.members) do table.insert(keys,identity(o)..pose(o)) end
    table.sort(keys)
    local key=(s.zone and identity(s.zone)..pose(s.zone) or "-")..table.concat(keys,",")
    for _,o in ipairs(list) do
        s.public(o)
        key=key.."|"..identity(o)..pose(o)
    end
    local g={op=op,owner=p.steam_id,color=p.color,key=key,objects=list,zone=s.zone,
        view={adapter="lab_v1",operation=op,selected=#list,occupied=s.n,members=counts,
              capacity=s.zone and 16 or 0,audience="public",bound=true}}
    if op=="join" then
        local a,b=list[1],list[2]
        assert(#list==2 and a~=b and b.type=="Card" and not s.members[a] and not s.members[b])
        g.order=ordered(a)..ordered(b)
        assert(#g.order<=54*6)
        local seen={}
        for id in g.order:gmatch("......") do assert(not seen[id]) seen[id]=true end
        g.key=g.key..g.order
    else
        assert(op=="inspect")
    end
    return g
end
local function current(g)
    if not g or Time.time>=g.expires or not same(g) then return false end
    local now=capture(Player[g.color],g.op)
    if now.key~=g.key or now.zone~=g.zone or #now.objects~=#g.objects then return false end
    for i,o in ipairs(g.objects) do if now.objects[i]~=o then return false end end
    return true
end
function onChat(message,p)
    local op=message:match("^!lab (%a+)$")
    if not op then return true end
    if not p.host then return false end
    if receipt and receipt.state=="pending" then return false end
    if op=="off" then revoke() return false end
    if receipt and receipt.state=="unknown" then
        printToColor("Inspect the table before !lab off.",p.color)
        return false
    end
    plan=nil
    local ok,g=pcall(capture,p,op)
    if ok then
        g.rev=nonce().."-1"
        g.expires=Time.time+30
        plan=g
    else
        printToColor("No eligible action.",p.color)
    end
    return false
end
local function run(g)
    assert(g.op=="join")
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
    local function finish(success)
        if receipt~=r or r.state~="pending" then return end
        r.state=success and "verified" or "unknown"
        if success then reply({verified=true},nil,r.after) else reply(nil,"outcome_unknown") end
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
            if receipt.state=="verified" then return reply({verified=true},nil,receipt.after) end
            return reply(nil,"outcome_unknown")
        end
        if receipt.state~="verified" then return reply(nil,"busy") end
    end
    local ok,valid=pcall(current,plan)
    if not ok or not valid then plan=nil return reply(nil,"forbidden") end
    if a=="table_plan" then return reply(plan.view,nil,plan.rev) end
    if q.revision~=plan.rev then return reply(nil,"stale_revision") end
    if plan.op=="inspect" then return reply(nil,"forbidden") end
    begin(plan,id,reply)
end
