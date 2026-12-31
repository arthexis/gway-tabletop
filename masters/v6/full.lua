local colors={'White','Red'}
local function hide(i,obj)
    local others={}
    for _,c in ipairs({'White','Brown','Red','Orange','Yellow','Green','Teal','Blue','Purple','Pink','Grey','Black'}) do
        if c~=colors[i] then table.insert(others,c) end
    end
    obj.setInvisibleTo(others)
end
local function seat(color)
    for i,c in ipairs(colors) do if c==color then return i end end
end
local function side(i) return i==1 and -1 or 1 end
local function point(i,n)
    local z=side(i)
    return {((n-1)%14-6.5)*0.81,1.16,z*(4.0+math.floor((n-1)/14)*0.81)}
end
local function lines(def,hits)
    local out={}
    for i=1,2 do
        local z=side(i)
        local frame={}
        for _,v in ipairs({{-5,6.5},{5,6.5},{5,9.5},{-5,9.5},{-5,6.5}}) do
            table.insert(frame,{v[1],1.1,v[2]*z})
        end
        table.insert(out,{points=frame,color={0.92,0.77,0.43},thickness=0.06})
        local d=def[i]
        for n=1,d.n do
            local p=point(i,n)
            local ring={}
            for k=0,24 do
                local a=k*math.pi/12
                table.insert(ring,{p[1]+0.31*math.cos(a),p[2],p[3]+0.31*math.sin(a)})
            end
            local rgb=n>d.n-d.temporary and {1,0.68,0.16} or {0.42,0.84,1}
            table.insert(out,{points=ring,color=rgb,thickness=0.055})
            if n<=hits[i] then
                local chip=i==1 and {0.06,0.06,0.06} or {1,1,1}
                table.insert(out,{points={{p[1]-0.05,p[2]+0.04,p[3]},
                    {p[1]+0.05,p[2]+0.04,p[3]}},color=chip,thickness=0.38})
            end
        end
    end
    Global.setVectorLines(out)
end

local H,saved,busy,paused
local objects,ids,staged={},{},{}
local hidden={'White','Brown','Red','Orange','Yellow','Green','Teal','Blue','Purple','Pink','Grey','Black'}
local io={tableId=(solo and 'Masters-V6/solo-1/' or 'Masters-V6/')..C.pin,bags={},colors={}}
local function label(i,text)
    local o=getObjectFromGUID('ae000'..i)
    if o and o.TextTool then o.TextTool.setValue(text) end
end
local function conceal()
    for _,o in ipairs(objects) do o.interactable=false; o.setInvisibleTo(hidden) end
end
local function stop()
    paused=true
    conceal()
    for i=1,2 do label(i,'Pausa · comprobar estado') end
end
local function owner(i)
    if solo and i==2 then return 'local:power-v1' end
    local p=Player[colors[i]]
    if p and p.seated and p.steam_id and p.steam_id~='' and p.steam_id~='0' then return p.steam_id end
end
local function authorized()
    if solo and Player.Red and Player.Red.seated then return false end
    return saved and owner(1)==saved.owners[1] and owner(2)==saved.owners[2]
end
local function persist(s)
    saved=s
    return true
end
io.persist=persist
io.pristine=function() return not saved end
function io.tokensMatch(a,b)
    local seen,n,total={},{0,0},{0,0}
    for name,bag in pairs(io.bags) do
        for _,row in ipairs(bag.getObjects()) do
            local i=io.colors[row.guid]
            if not i or seen[row.guid] then return false end
            seen[row.guid]=true
            total[i]=total[i]+1
            if name=='central' then n[i]=n[i]+1
            elseif name~='bowl'..i then return false end
        end
    end
    return total[1]==420 and total[2]==420 and n[1]==a and n[2]==b
end
local function hand(i)
    return saved.game.phase=='opening' and 'reserve'..i or 'hand'..i
end
local function layout(k,v)
    local z,n=v.zone,v.index-1
    local i=tonumber(z:sub(-1))
    if staged[k] and i==staged[k].seat and z==hand(i) then
        return {staged[k].x,1.4,8*side(i)},0.64,true,i
    end
    if i and z==hand(i) then
        return {((n%14)-6.5)*1.65,1.4,(12.5+2.4*math.floor(n/14))*side(i)},0.59,false,i
    end
    if i and z=='board'..i then
        return {((n%5)-2)*1.65+9*side(i),1.4,(5+2.15*math.floor(n/5))*side(i)},0.54,false,0
    end
    if z=='archive' then
        return {-14.5+(n%4)*0.56,1.4,-11+0.78*math.floor(n/4)},0.19,false,0
    end
    return {((k-1)%18-9)*0.35,1.07,(math.floor((k-1)/18)-3)*0.35},0.08,true,-1
end
local function move(k,v)
    local o=objects[k]
    local pos,scale,down,visibility=layout(k,v)
    o.setInvisibleTo(hidden)
    o.interactable=false
    o.setLock(true)
    o.setDescription('')
    o.setScale({scale,scale,scale})
    o.setPosition(pos)
    o.setRotation({0,visibility==2 and 0 or 180,down and 180 or 0})
end
local function match(k,v)
    local o=objects[k]
    if not o or o.held_by_color then return false end
    local pos,_,down=layout(k,v)
    local p=o.getPosition()
    return math.abs(pos[1]-p.x)+math.abs(pos[3]-p.z)<0.18 and down==o.is_face_down
end
function io.cardsMatch(want)
    for k,v in ipairs(want) do if not match(k,v) then return false end end
    return true
end
function io.placePrivate(want)
    staged={}
    for k,v in ipairs(want) do move(k,v) end
end
local function show(want,enabled)
    for k,v in ipairs(want) do
        local o=objects[k]
        local _,_,_,visibility=layout(k,v)
        if visibility==0 then
            o.setDescription(labels[tostring(k)])
            o.setInvisibleTo({})
        elseif solo and visibility==2 then
            o.setInvisibleTo(hidden)
            o.interactable=false
            o.setLock(true)
        elseif visibility>0 then
            hide(visibility,o)
            local player=saved.game.players[visibility]
            local free=enabled and not player.ready and not saved.game.winner
            o.use_gravity=false
            o.setLock(not free)
            o.interactable=free
        end
    end
end
function io.present(obj,op,finish)
    local p=op.circle==0 and {0,2.5,2*side(op.target)} or point(op.target,op.circle)
    p[2]=1.55
    obj.use_gravity=false
    obj.setPositionSmooth(p,false,true)
    Wait.condition(function()
        if paused then return end
        obj.use_gravity=true
        finish()
    end,function()
        local v=obj.getPosition()
        return math.abs(v.x-p[1])+math.abs(v.y-p[2])+math.abs(v.z-p[3])<0.18
    end,3,stop)
end
local function refresh()
    local d={}
    for i,p in ipairs(saved.game.players) do
        local n=p.delta
        for _,k in ipairs(p.board) do n=n+C[k].resistance end
        d[i]={n=math.max(0,n),temporary=math.max(0,p.delta)}
        local title=saved.game.winner and (saved.game.winner==i and 'Victoria' or 'Fin')
            or p.ready and 'Listo' or saved.game.phase=='opening' and 'Elige una de nueve'
            or 'Invocación · turno '..saved.game.turn..' · máximo '..p.slots
        label(i,title..' · reserva '..#p.reserve..' · R '..d[i].n)
    end
    lines(d,{0,0})
end
local pump
local function later(frames)
    Wait.frames(function() if not paused and not pcall(pump) then stop() end end,frames or 2)
end
local messages={
    empty='Bolsa agotada · sin herida',
    wound='Herida recibida',
    prevented='Herida evitada',
    terminal='Fin de partida',
    terminal_before_draw='Fin de partida · sin extracción'
}
local function confirmed(q,op)
    if op.kind=='extract' then
        local d=q.defense[op.challenge]
        lines(d,q.hits)
        for i=1,2 do
            label(i,'Reto '..op.challenge..' · R '..(d[i].n-q.hits[i])..
                (op.circle==0 and op.target==i and ' · desborde' or ''))
        end
        later(10)
    elseif op.kind=='return' then
        lines(q.defense[op.challenge],q.hits)
        later()
    else later() end
end
pump=function()
    if not authorized() then return stop() end
    local q=saved.queue
    local op=q.ops[q.next]
    local result=q.results[q.resultIndex]
    if not q.pending and result and result.at==q.next then
        lines(q.defense[result.challenge],q.hits)
        for i=1,2 do label(i,'Reto '..result.challenge..' · '..assert(messages[result.outcome])) end
        q.resultIndex=q.resultIndex+1
        later(55)
        return
    end
    if op and op.kind=='extract' then
        lines(q.defense[op.challenge],q.hits)
    end
    local r=H.step()
    if r=='ready' then
        if solo then
            local view=H.view(owner(2))
            if view then
                local ratings={}
                for _,id in ipairs(view.candidates) do
                    ratings[id]={power=C[id].power,resistance=C[id].resistance}
                end
                local choice=solo(view,ratings)
                H.submit(owner(2),view.turn,view.phase,view.phase..'-'..view.turn,choice)
            end
        end
        show(H.zones(),true)
        busy=false
        refresh()
    elseif r=='pending' then
        Wait.condition(function() confirmed(q,op) end,function()
            if paused then return false end
            return H.step()=='confirmed'
        end,8,stop)
    elseif r=='cards-issued' then
        Wait.condition(later,function() return io.cardsMatch(H.zones()) end,4,stop)
    elseif r=='cards-confirmed' then show(H.zones(),false); later()
    elseif r=='confirmed' then confirmed(q,op)
    else stop() end
end
local function submit(button,color)
    local i=seat(color)
    if solo and (i~=1 or (Player.Red and Player.Red.seated)) then return end
    if paused or busy or not i or button~=io.bags['bowl'..i] then return end
    if not saved then
        if not owner(1) or not owner(2) or owner(1)==owner(2) then
            label(i,'Se necesitan dos asientos distintos')
            return
        end
        busy=true
        H.start(math.random(1,9999999),owner(1),owner(2))
        later()
        return
    end
    if not authorized() then return stop() end
    for _,o in ipairs(objects) do if o.held_by_color then return end end
    local view=H.view(owner(i))
    if not view then return end
    local chosen={}
    for _,k in ipairs(view.candidates) do
        if staged[k] and staged[k].seat==i then table.insert(chosen,k) end
    end
    if #chosen<view.minimum or #chosen>view.maximum then
        label(i,'Selecciona '..view.minimum..'–'..view.maximum)
        return
    end
    local second=saved.game.players[3-i].ready
    for _,o in ipairs(objects) do o.interactable=false end
    busy=true
    H.submit(owner(i),view.turn,view.phase,view.phase..'-'..view.turn,chosen)
    if second and view.phase=='select' then
        if solo then
            for index,k in ipairs(second) do
                local o=objects[k]
                o.setScale({0.64,0.64,0.64})
                o.setPosition({(index-(#second+1)/2)*1.5,1.4,8})
                o.setRotation({0,0,0})
                o.setInvisibleTo({})
            end
        end
        for k in pairs(staged) do
            objects[k].setLock(true)
            objects[k].setRotation({0,180,0})
            objects[k].setInvisibleTo({})
        end
        Wait.frames(function() later() end,35)
    else later() end
end
function confirm(button,color)
    if not pcall(submit,button,color) then stop() end
end
function onObjectDrop(color,obj)
    local i,k=seat(color),ids[obj.getGUID()]
    if not k or paused or (solo and i~=1) then return end
    if not authorized() or busy then return stop() end
    local zone=H.zones()[k]
    if not i or zone.zone~=hand(i) or saved.game.players[i].ready then return stop() end
    obj.setLock(true)
    local p=obj.getPosition()
    staged[k]=nil
    if math.abs(p.x)<5 and math.abs(p.z-side(i)*8)<1.5 then
        local x=math.floor(p.x/1.5+0.5)*1.5
        for _,v in pairs(staged) do if v.seat==i and v.x==x then x=nil; break end end
        if x then staged[k]={seat=i,x=x} end
    end
    move(k,zone)
    Wait.frames(function()
        if not paused and not busy and authorized() then show(H.zones(),true) end
    end,2)
end
function onPlayerChangeColor()
    if saved and not authorized() then stop() end
end
function onPlayerDisconnect()
    if saved and not authorized() then stop() end
end
local book=onLoad
function onSave()
    if saved then
        local stage={}
        for k,v in pairs(staged) do stage[tostring(k)]=v end
        return JSON.encode({state=saved,stage=stage})
    end
    return ''
end
function onLoad(raw)
    book()
    for k=1,108 do
        local g=string.format('f0%04x',k)
        objects[k]=assert(getObjectFromGUID(g))
        objects[k].setInvisibleTo(hidden)
        assert(objects[k].getData().CardID==CARD_IDS[k],'card identity mismatch')
        ids[g]=k
    end
    conceal()
    for name,g in pairs({central='ab0000',bowl1='ab0001',bowl2='ab0002',tray1='ac0001',tray2='ac0002'}) do
        io.bags[name]=assert(getObjectFromGUID(g))
    end
    for i=1,2 do
        for n=0,419 do io.colors[string.format('b%d%04x',i,n)]=i end
        if not solo or i==1 then io.bags['bowl'..i].createButton({click_function='confirm',function_owner=Global,
            label='Confirmar',position={0,1.2,0},width=1200,height=340,font_size=170}) end
        label(i,solo and i==2 and 'Computadora · Negro' or 'Invocación · Confirmar para iniciar')
    end
    lines({{n=0},{n=0}},{0,0})
    H=buildHost(M,A,C,io)
    if raw and raw~='' then
        local data=JSON.decode(raw)
        saved=data.state
        for k,v in pairs(data.stage or {}) do staged[tonumber(k)]=v end
        busy=true
        if not pcall(H.restore,saved) then return stop() end
        later()
    end
end
