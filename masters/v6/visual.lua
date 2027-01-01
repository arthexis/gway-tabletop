-- One challenge-chain rehearsal in a fresh solo test scene.
-- Bind ordinary White / Red seats to white / black pieces. No public hand log.
local colors={'White','Red'}
local issued={}
local function hide(i,obj)
    local others={}
    for _,c in ipairs({'White','Brown','Red','Orange','Yellow','Green','Teal','Blue','Purple','Pink','Grey','Black'}) do
        if c~=colors[i] then table.insert(others,c) end
    end
    obj.setInvisibleTo(others)
end
local prepared,locked,origin={},{},{}
local phase='prepare'
local zones={'ad0001','ad0002'}
local function seat(color)
    for i,c in ipairs(colors) do if c==color then return i end end
end
local function inside(i,obj)
    for _,o in ipairs(getObjectFromGUID(zones[i]).getObjects()) do
        if o==obj then return true end
    end
    return false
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
        for _,v in ipairs({{-2,6},{2,6},{2,10},{-2,10},{-2,6}}) do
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
local empty={{n=0,temporary=0},{n=0,temporary=0}}
local function status(text)
    getObjectFromGUID('ab0000').setName(text)
end
local function stop()
    phase='paused'
    status('Pausa · comprobar inventario')
end
local function animate(events)
    local bags,map={},{}
    for _,name in ipairs({'central','bowl1','bowl2','tray1','tray2'}) do
        bags[name]=assert(getObjectFromGUID(CONFIG[name]))
    end
    for i=1,2 do
        for _,row in ipairs(bags['bowl'..i].getObjects()) do map[row.guid]=i end
    end
    local def,hits={},{0,0}
    local function meters()
        for i=1,2 do
            local obj=getObjectFromGUID('ae000'..i)
            if obj and obj.TextTool then
                obj.TextTool.setValue('Resistencia '..math.max(0,def[i].n-hits[i])..
                    ' / '..def[i].n..'   ·   temporales '..def[i].temporary)
            end
        end
    end
    local cursor=0
    local function advance()
        if phase~='challenge' then return end
        cursor=cursor+1
        local e=events[cursor]
        if not e then
            phase='done'
            lines(def,{0,0})
            meters()
            status('Fin de demostración')
            return
        end
        if e.kind=='defense' then
            def[e.seat]=e
            if e.seat==2 then
                status('Reto '..e.challenge..' · azul impreso / oro temporal')
                lines(def,hits)
                meters()
            end
        elseif e.kind=='wound' then
            status('Heridas · '..e.n)
        elseif e.kind=='return' and e.seat==2 then
            hits={0,0}
        end
        local q=A.queue({e})
        local function step()
            if phase~='challenge' then return end
            local function present(obj,op,finish)
                local p=op.circle==0 and {0,2.5,2*side(op.target)} or point(op.target,op.circle)
                p[2]=1.55
                obj.use_gravity=false
                obj.setPositionSmooth(p,false,true)
                Wait.condition(function()
                    if phase~='challenge' then return end
                    obj.use_gravity=true
                    finish()
                end,function()
                    local v=obj.getPosition()
                    return math.abs(v.x-p[1])+math.abs(v.y-p[2])+math.abs(v.z-p[3])<0.18
                end,3,stop)
            end
            local result=A.step(q,bags,map,function() return true end,present)
            if result=='complete' then
                if e.kind=='return' and e.seat==2 then lines(def,hits); meters() end
                Wait.frames(advance,1)
            elseif result=='pending' then
                Wait.condition(function()
                    if e.kind=='extract' and e.circle>0 then
                        hits[e.target]=e.circle
                        lines(def,hits)
                meters()
                    end
                    Wait.frames(step,5)
                end,function() return A.reconcile(q,bags)=='confirmed' end,6,stop)
            else stop() end
        end
        step()
    end
    advance()
end
function onObjectPickUp(color,obj)
    local i=seat(color)
    if not i or phase~='prepare' or locked[i] or obj.type~='Card' then return end
    if issued[obj.getGUID()]~=i then return end
    if prepared[i]==obj then prepared[i]=nil end
    -- Rehearsal uses only the two cards issued by this fixture.
    if issued[obj.getGUID()]==i then
        origin[obj.getGUID()]=i
        hide(i,obj)
    end
end
function onObjectDrop(color,obj)
    local i=seat(color)
    if not i or phase~='prepare' or locked[i] or origin[obj.getGUID()]~=i then return end
    origin[obj.getGUID()]=nil
    if not obj.is_face_down then obj.flip() end
    Wait.condition(function()
        if phase=='prepare' and not locked[i] and obj.is_face_down and not obj.held_by_color then
            if inside(i,obj) and not prepared[i] then prepared[i]=obj end
        end
    end,function() return obj.resting end,5,function() end)
end
function confirm(button,color)
    local i=seat(color)
    if not i or phase~='prepare' or locked[i] or button.getGUID()~=CONFIG['bowl'..i] then return end
    local obj=prepared[i]
    local total=0
    for _,v in ipairs(getObjectFromGUID(zones[i]).getObjects()) do
        if v.type=='Card' then total=total+1 end
    end
    if total~=1 or not obj or obj.held_by_color or not obj.resting or not obj.is_face_down
        or not inside(i,obj) then return end
    obj.setLock(true)
    status("Listo · espera al otro curador")
    locked[i]=true
    if not (locked[1] and locked[2]) then return end
    for j=1,2 do
        if not inside(j,prepared[j]) or not prepared[j].is_face_down then return stop() end
    end
    phase='reveal'
    status('Revelación simultánea')
    for j=1,2 do
        prepared[j].setLock(false)
        prepared[j].setInvisibleTo({})
        prepared[j].flip()
    end
    Wait.condition(function()
        if phase~='reveal' then return end
        phase='challenge'
        local s=M.new(23,C.pin)
        s.phase='select'
        s.turn=1
        s.deck={}
        local ids={}
        for j=1,2 do
            ids[j]=CONFIG.slots[tostring(prepared[j].getData().CardID)]
            if not ids[j] then return stop() end
        end
        if ids[1]==ids[2] then return stop() end
        for k=1,108 do if k~=ids[1] and k~=ids[2] then table.insert(s.deck,k) end end
        for j=1,2 do
            s.players[j].hand={ids[j]}
            s.players[j].reserve={}
            for _=1,8 do table.insert(s.players[j].reserve,table.remove(s.deck)) end
        end
        s=M.commit(s,C,1,0,'left',{ids[1]})
        local result,events=M.commit(s,C,2,1,'right',{ids[2]})
        M.check(result)
        animate(events)
    end,function()
        for j=1,2 do
            if prepared[j].is_face_down or not prepared[j].resting
                or not inside(j,prepared[j]) then return false end
        end
        return true
    end,6,stop)
end
local book=onLoad
function onSave() return 'rehearsal-used' end
function onLoad(saved)
    book()
    if saved and saved~='' then return stop() end
    lines(empty,{0,0})
    for guid,i in pairs(CONFIG.cards) do
        issued[guid]=i
        local obj=getObjectFromGUID(guid)
        if not obj then return stop() end
        hide(i,obj)
    end
    for i=1,2 do
        getObjectFromGUID(CONFIG['bowl'..i]).createButton({
            click_function='confirm',function_owner=Global,label='Confirmar',
            position={0,1.2,0},rotation={0,i==1 and 0 or 180,0},
            width=1250,height=360,font_size=180})
    end
end
