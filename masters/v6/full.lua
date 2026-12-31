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
local H,saved,busy,paused
local function capacity(i)
    if not saved or saved.game.phase=='opening' then return 1 end
    if saved.game.winner then return 0 end
    return saved.game.players[i].slots
end
local function plaza(n,index)
    local scale=math.min(1,6/n)
    return (index-(n+1)/2)*1.72*scale,scale
end
local function lines(def,hits)
    local out={}
    for i=1,2 do
        local z=side(i)
        local count=capacity(i)
        for slot=1,count do
            local x,s=plaza(count,slot)
            local frame={}
            for _,v in ipairs({{-1,-1},{1,-1},{1,1},{-1,1},{-1,-1}}) do
                table.insert(frame,{x+v[1]*0.78*s,1.1,(8+v[2]*1.1*s)*z})
            end
            table.insert(out,{points=frame,color={0.92,0.77,0.43},thickness=0.06*s})
        end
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
                local chip=i==1 and {0.88,0.12,0.1} or {1,1,1}
                table.insert(out,{points={{p[1]-0.05,p[2]+0.04,p[3]},
                    {p[1]+0.05,p[2]+0.04,p[3]}},color=chip,thickness=0.38})
            end
        end
    end
    Global.setVectorLines(out)
end

local objects,ids,staged={},{},{}
local hidden={'White','Brown','Red','Orange','Yellow','Green','Teal','Blue','Purple','Pink','Grey','Black'}
local io={tableId=(solo and 'Masters-V6/solo-2/' or 'Masters-V6/plazas-2/')..C.pin,bags={},colors={}}
local function label(i,text)
    local o=getObjectFromGUID('ae000'..i)
    if o and o.TextTool then o.TextTool.setValue(text) end
end
local focus={}
local function dismiss(i)
    if not focus[i] then return end
    focus[i]=nil
    local c=colors[i]
    UI.hide('inspect'..c)
    UI.setValue('heading'..c,'')
    UI.setValue('effect'..c,'')
end
local function clearFocus()
    dismiss(1)
    dismiss(2)
end
local function conceal()
    clearFocus()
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
        local x,s=plaza(capacity(i),assert(staged[k].slot))
        return {x,1.4,8*side(i)},0.64*s,true,i
    end
    if i and z==hand(i) then
        local player=saved.game.players[i]
        local count=#player[saved.game.phase=='opening' and 'reserve' or 'hand']
        local scale=math.min(1,9/count)
        return {(n-(count-1)/2)*1.46*scale,1.4,12*side(i)},0.59*scale,false,i
    end
    if i and z=='reserve'..i then
        return {(6.3+(n%4)*1.04)*-side(i),1.4,(6.8+math.floor(n/4)*1.52)*side(i)},0.4,false,i
    end
    if i and z=='board'..i then
        return {((n%5)-2)*1.65+9*side(i),1.4,(5+2.25*math.floor(n/5))*side(i)},0.61,false,0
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
    o.clearButtons()
    o.tooltip=false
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
local function eligible(i,o)
    if paused or busy or not authorized() or not o or o.is_face_down or o.held_by_color then return end
    local k=ids[o.getGUID()]
    if not k or staged[k] or objects[k]~=o then return end
    local v=H.zones()[k]
    if not v or not match(k,v) then return end
    local _,_,down,audience=layout(k,v)
    if not down and (audience==0 or audience==i) then return k end
end
function onObjectHover(color,o)
    local i=seat(color)
    if not i or (solo and i==2) then return end
    dismiss(i)
    local k=eligible(i,o)
    if not k or not labels[tostring(k)] then return end
    local title,body=labels[tostring(k)]:match('^(.-) · (.*)$')
    if not title then return end
    focus[i]=o
    UI.setValue('heading'..color,title..'  ·  V6.2')
    UI.setValue('effect'..color,body)
    UI.show('inspect'..color)
end
-- TTS can omit hover events for non-interactable cards. Only hit-test
-- locked visible board/reserve positions. Apply the same authorization twice.
local tick=0
function onUpdate()
    tick=(tick+1)%5
    if paused or busy or not authorized() then return clearFocus() end
    if tick~=0 then return end
    for i=1,(solo and 1 or 2) do
        local p=Player[colors[i]]
        local o=p.getHoverObject()
        if not o and p.getPointerPosition then
            local at=p.getPointerPosition()
            if at then
                for k,v in ipairs(H.zones()) do
                    if v.zone=='board1' or v.zone=='board2' or v.zone=='reserve'..i then
                        local pos,s,down,audience=layout(k,v)
                        if not down and (audience==0 or audience==i)
                            and math.abs(at.x-pos[1])<s and math.abs(at.z-pos[3])<1.4*s then
                            if o then o=nil; break end
                            o=objects[k]
                        end
                    end
                end
            end
        end
        if o~=focus[i] then onObjectHover(colors[i],o)
        elseif o and not eligible(i,o) then dismiss(i) end
    end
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
        o.clearButtons()
        o.tooltip=visibility==0
        if visibility~=0 then o.setDescription('') end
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
            local free=enabled and not player.ready and not saved.game.winner and v.zone==hand(visibility)
            if free then
                o.createButton({click_function='chooseCard',function_owner=Global,
                    position={0,staged[k] and -0.15 or 0.15,0},rotation={0,0,staged[k] and 180 or 0},
                    label=staged[k] and '-' or '+',width=400,height=400,font_size=330})
            end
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
    if paused or busy or not i or button~=io.bags.central then return end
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
    label(i,'Resolviendo…')
    local secondSlots=capacity(3-i)
    local second=saved.game.players[3-i].ready
    for _,o in ipairs(objects) do o.interactable=false end
    busy=true
    H.submit(owner(i),view.turn,view.phase,view.phase..'-'..view.turn,chosen)
    if second and view.phase=='select' then
        if solo then
            for index,k in ipairs(second) do
                local o=objects[k]
                local x,s=plaza(secondSlots,index)
                o.setScale({0.64*s,0.64*s,0.64*s})
                o.setPosition({x,1.4,8})
                o.setRotation({0,0,0})
                o.setInvisibleTo({})
            end
        end
        for k in pairs(staged) do
            objects[k].clearButtons()
            objects[k].setLock(true)
            objects[k].setRotation({0,180,0})
            objects[k].setInvisibleTo({})
        end
        Wait.frames(function() later() end,35)
    else later() end
end
function confirmWhite(button,color)
    if color=='White' and not pcall(submit,button,color) then stop() end
end
function confirmRed(button,color)
    if color=='Red' and not pcall(submit,button,color) then stop() end
end
local function stage(color,obj,toggle)
    local i,k=seat(color),ids[obj.getGUID()]
    if not k or paused or (solo and i~=1) then return end
    if toggle and (not i or busy or not authorized() or not obj.interactable) then return end
    if not authorized() or busy then return stop() end
    local zone=H.zones()[k]
    if not i or zone.zone~=hand(i) or saved.game.players[i].ready then
        if not toggle then stop() end
        return
    end
    obj.setLock(true)
    local player=Player[color]
    local p=player.getPointerPosition and player.getPointerPosition() or obj.getPosition()
    local removing=toggle and staged[k]
    staged[k]=nil
    local count=capacity(i)
    for slot=1,count do
        local x,s=plaza(count,slot)
        if removing then break end
        if toggle or (math.abs(p.x-x)<=0.86*s and math.abs(p.z-side(i)*8)<=1.2*s) then
            local free=true
            for _,v in pairs(staged) do
                if v.seat==i and v.slot==slot then free=false end
            end
            if free then staged[k]={seat=i,slot=slot}; break end
        end
    end
    move(k,zone)
    if staged[k] then label(i,'Selección lista · Iniciar Reto')
    elseif not removing then label(i,'Usa una plaza libre')
    else refresh() end
    Wait.frames(function()
        if not paused and not busy and authorized() then show(H.zones(),true) end
    end,2)
end
function chooseCard(obj,color) stage(color,obj,true) end
function onObjectDrop(color,obj) stage(color,obj,false) end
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
        objects[k].tooltip=false
        objects[k].setDescription('')
        assert(objects[k].getData().CardID==CARD_IDS[k],'card identity mismatch')
        ids[g]=k
    end
    conceal()
    for name,g in pairs({central='ab0000',bowl1='ab0001',bowl2='ab0002',tray1='ac0001',tray2='ac0002'}) do
        io.bags[name]=assert(getObjectFromGUID(g))
        if name:sub(1,4)=='tray' then
            io.bags[name].interactable=false
            io.bags[name].setInvisibleTo(hidden)
        end
    end
    for i=1,2 do
        for n=0,419 do io.colors[string.format('b%d%04x',i,n)]=i end
        if not solo or i==1 then io.bags.central.createButton({click_function='confirm'..colors[i],function_owner=Global,
            label='Iniciar Reto',position={0,0.6,2.95*side(i)},rotation={0,i==1 and 180 or 0,0},
            width=2650,height=460,font_size=245}) end
        label(i,solo and i==2 and 'Computadora · Rojo' or 'Invocación · Iniciar Reto')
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
