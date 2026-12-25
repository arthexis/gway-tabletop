-- El Tomo del Poder. Standalone Global for a copy of an adopted table.
local suits={S="Daga",C="Hilo",H="Copa",D="Velo"}
local ranks={A=1,J=11,Q=12,K=13}
for i=2,10 do ranks[tostring(i)]=i end
local groups,owner,pending={},{},nil

local function identity(notes)
    local id=(notes or ""):match("^gway:poker:(.+)$")
    if id=="JOKER_RED" or id=="JOKER_BLACK" then return id,"Joker",0 end
    if not id then return end
    local rank,suit=id:sub(1,-2),suits[id:sub(-1)]
    if ranks[rank] and suit then
        local name=rank=="A" and "As" or rank
        return id,rank..suit:sub(1,1).." ("..name.." de "..suit..")",ranks[rank]
    end
end

-- Reject duplicate identities, even if the other copy is in a deck.
local function inventory()
    local seen={}
    local function record(notes,obj)
        local id=identity(notes)
        if id then
            if seen[id]~=nil then seen[id]=false else seen[id]=obj end
        end
    end
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" then record(o.getGMNotes(),o)
        elseif o.type=="Deck" then
            for _,c in ipairs(o.getObjects()) do record(c.gm_notes,o) end
        end
    end
    return seen
end

local function publicTable(o)
    if #o.getZones()>0 then return false end
    for _,seat in ipairs(Player.getAvailableColors()) do
        for i=1,Player[seat].getHandCount() do
            for _,card in ipairs(Player[seat].getHandObjects(i)) do
                if card==o then return false end
            end
        end
    end
    return true
end

-- Store strokes by logical identity, never by a transient TTS GUID.
local ink,shown,pen,ticks={},{},nil,0
local function eraseDisplay(o)
    if shown[o] then
        o.setVectorLines({})
        shown[o]=nil
    end
    if pen and pen.card==o then pen=nil end
end

local function drawable(o)
    return o and o.type=="Card" and not o.is_face_down and not o.held_by_color
        and not o.spawning and (o.resting or o.getLock()) and publicTable(o)
end

local function paint(o,id)
    local lines={}
    for _,points in ipairs(ink[id]) do
        if #points>=2 then
            table.insert(lines,{points=points,color={0.1,0.25,0.85},thickness=0.025})
        end
    end
    o.setVectorLines(lines)
    shown[o]=id
end

local function sample()
    if not pen then return end
    local o,p=pen.card,Player[pen.color]
    if not p.host or p.getHoverObject()~=o or not drawable(o)
        or identity(o.getGMNotes())~=pen.id then pen=nil return end
    local v=o.positionToLocal(p.getPointerPosition())
    local s,scale=o.getBoundsNormalized().size,o.getScale()
    if math.abs(v.x*scale.x)>s.x/2 or math.abs(v.z*scale.z)>s.z/2 then pen=nil return end
    local line=pen.line
    local last=line[#line]
    if last and (last.x-v.x)^2+(last.z-v.z)^2<0.0004 then return end
    if #line>=256 then pen=nil return end
    line[#line+1]={x=v.x,y=(s.y/2+0.012)/scale.y,z=v.z}
    if #line==2 then table.insert(ink[pen.id],line) end
    if #line>=2 then paint(o,pen.id) end
end

function onScriptingButtonDown(index,color)
    local p=Player[color]
    if not p.host or (index~=1 and index~=2) then return end
    pen=nil
    local o=p.getHoverObject()
    if not drawable(o) then return end
    local id=identity(o.getGMNotes())
    if not id or inventory()[id]~=o then return end
    if not shown[o] and #o.getVectorLines()>0 then
        return printToColor("Hay trazos externos en esta carta.",color)
    end
    ink[id]=ink[id] or {}
    if index==2 then
        table.remove(ink[id])
        paint(o,id)
    elseif #ink[id]<64 then
        pen={card=o,id=id,color=color,line={}}
        sample()
    else printToColor("Límite de trazos alcanzado.",color) end
end

function onScriptingButtonUp(index,color)
    if index==1 and pen and color==pen.color then pen=nil end
end

function onObjectPickUp(_,o) eraseDisplay(o) end
function onObjectEnterZone(_,o) eraseDisplay(o) end
function onObjectDestroy(o) shown[o]=nil if pen and pen.card==o then pen=nil end end

function onUpdate()
    for o,id in pairs(shown) do
        if not drawable(o) or identity(o.getGMNotes())~=id then eraseDisplay(o) end
    end
    sample()
    ticks=ticks+1
    if ticks%15~=0 or not next(ink) then return end
    local seen=inventory()
    for id,lines in pairs(ink) do
        local o=seen[id]
        if #lines>0 and drawable(o) and not shown[o] and #o.getVectorLines()==0 then paint(o,id) end
    end
end

local function restoreInk()
    local seen=inventory()
    for id,lines in pairs(ink) do
        local o=seen[id]
        if o and o.type=="Card" and #lines>0 then
            o.setVectorLines({})
            if drawable(o) then paint(o,id) end
        end
    end
end

local function near(a,b) return math.abs(a-b)<0.02 end
local function sameAngle(a,b) return math.abs((a-b+180)%360-180)<0.5 end

-- Separating axes of both rotated footprints, plus vertical contact.
local function footprint(o)
    local p,s=o.getPosition(),o.getBoundsNormalized().size
    local theta=math.rad(o.getRotation().y)
    local c,t=math.cos(theta),math.sin(theta)
    return {p=p,s=s,u={c,-t},v={t,c}}
end

local function radius(box,axis)
    local function projection(v) return math.abs(v[1]*axis[1]+v[2]*axis[2]) end
    return (box.s.x*projection(box.u)+box.s.z*projection(box.v))/2
end

local function touching(a,b)
    if math.abs(a.p.y-b.p.y)>(a.s.y+b.s.y)/2+0.02 then return false end
    for _,axis in ipairs({a.u,a.v,b.u,b.v}) do
        local gap=math.abs((a.p.x-b.p.x)*axis[1]+(a.p.z-b.p.z)*axis[2])
        if gap>radius(a,axis)+radius(b,axis)+0.02 then return false end
    end
    return true
end

local function connected(cards)
    local boxes,queue,seen={},{1},{true}
    for i,o in ipairs(cards) do boxes[i]=footprint(o) end
    for _,i in ipairs(queue) do
        for j,b in ipairs(boxes) do
            if not seen[j] and touching(boxes[i],b) then
                seen[j]=true
                table.insert(queue,j)
            end
        end
    end
    return #queue==#cards
end

local function members(g)
    local cards={}
    for i,m in ipairs(g.items) do
        local o=getObjectFromGUID(m.guid)
        if not o or o.type~="Card" then return nil,"Falta una carta." end
        cards[i]=o
    end
    return cards
end

-- Derive face, orientation and power from the live cards, never from a saved score.
local function inspect(g,creating)
    local cards,err=members(g)
    if not cards then return nil,err end
    local seen,hidden,aligned,power,labels=inventory(),0,0,0,{}
    local first=cards[1].getPosition()
    for i,o in ipairs(cards) do
        local m=g.items[i]
        if o.spawning or o.held_by_color or not publicTable(o) then
            return nil,"Usa cartas libres sobre la mesa, fuera de zonas."
        end
        if creating and (not o.resting or o.getLock()) then return nil,"Suelta y desbloquea las cartas." end
        if not creating and not o.getLock() then return nil,"Carta desbloqueada. Desarma el amarre." end
        local p,r=o.getPosition(),o.getRotation()
        if not near(p.x-first.x,m.x) or not near(p.y-first.y,m.y) or not near(p.z-first.z,m.z) then
            return nil,"Posiciones alteradas. Desarma el amarre."
        end
        if not sameAngle(r.x,0) or not sameAngle(r.z,o.is_face_down and 180 or 0) then
            return nil,"Coloca las cartas planas."
        end
        if sameAngle(r.y,g.yaw) then aligned=aligned+1
        elseif not sameAngle(r.y,g.yaw+90) then return nil,"Giro no válido." end
        local id,label,value=identity(o.getGMNotes())
        if not id or seen[id]~=o then return nil,"Identidad inválida o duplicada." end
        if o.is_face_down then
            hidden=hidden+1
            labels[i]="Misterio"
        else
            power=power+value
            labels[i]=label
        end
    end
    if aligned==0 then return nil,"Debe quedar una carta alineada." end
    if hidden~=1 then return nil,"Se requiere exactamente un Misterio." end
    if creating and not connected(cards) then return nil,"Las cartas deben tocarse en un conjunto conectado." end
    return {cards=cards,aligned=aligned,text="Poder: "..power.." | "..table.concat(labels,", ")}
end

local function release(g)
    if pending and pending.group==g then pending=nil end
    for _,m in ipairs(g.items) do
        owner[m.guid]=nil
        local o=getObjectFromGUID(m.guid)
        if o and o.type=="Card" and identity(o.getGMNotes()) then
            o.clearContextMenu()
            o.use_grid,o.use_snap_points,o.use_hands=m.grid,m.snap,m.hands
            o.setLock(false)
        end
    end
    for i,v in ipairs(groups) do
        if v==g then table.remove(groups,i) break end
    end
end

local function turn(o,yaw)
    local r=o.getRotation()
    o.setRotation({x=r.x,y=yaw%360,z=r.z})
end

-- A Tomo pile is the original physical cards, locked in top-to-bottom order.
-- Only the top is interactive. No cloned preview or hidden name on the back.
local piles,stacked,loading={},{},false
local function item(o,up)
    return {guid=o.getGUID(),up=up,grid=o.use_grid,snap=o.use_snap_points,hands=o.use_hands}
end
local function exposed(p,m)
    return m.up or (m==p.cards[1] and p.reveal==m.guid)
end
local function stackPos(p,i)
    return {x=p.x,y=p.y+(#p.cards-i)*p.step,z=p.z}
end
local function stackValid(p)
    local seen=inventory()
    for i,m in ipairs(p.cards) do
        local o=getObjectFromGUID(m.guid)
        if not o or o.type~="Card" or seen[identity(o.getGMNotes())]~=o or
            not o.getLock() or not publicTable(o) or stacked[m.guid]~=p then return false end
        local a,b=o.getPosition(),stackPos(p,i)
        if not (near(a.x,b.x) and near(a.y,b.y) and near(a.z,b.z)) then return false end
    end
    return #p.cards>0 and not loading
end

local function loose(m,pos,up)
    local o=getObjectFromGUID(m.guid)
    stacked[m.guid]=nil
    eraseDisplay(o)
    o.clearContextMenu()
    o.setPosition(pos)
    o.setRotation({x=0,y=0,z=up and 0 or 180})
    o.interactable=true
    o.use_grid,o.use_snap_points,o.use_hands=m.grid,m.snap,m.hands
    o.setLock(false)
end

local render
local function shuffle(p)
    if not stackValid(p) then return end
    p.reveal=nil
    local down,up={},{}
    for _,m in ipairs(p.cards) do table.insert(m.up and up or down,m) end
    for i=#down,2,-1 do
        local j=math.random(i)
        down[i],down[j]=down[j],down[i]
    end
    -- Provisional stable order for permanently visible inserts.
    for _,m in ipairs(up) do table.insert(down,m) end
    p.cards=down
    render(p)
end

local function space(p,color)
    local x=p.x+5
    for _,o in ipairs(getObjects()) do
        local a=o.getPosition()
        if math.abs(a.x-x)<3 and math.abs(a.z-p.z)<4 then
            printToColor("Deja espacio a la derecha del mazo.",color)
            return false
        end
    end
    return true
end

local function extract(p,color,which)
    if not space(p,color) then return end
    local out,rest={},{}
    for i,m in ipairs(p.cards) do
        local take=(which=="top" and i==1) or (which=="bottom" and i==#p.cards)
            or (which=="visible" and exposed(p,m))
        if take then
            m.up=exposed(p,m)
            table.insert(out,m)
        else table.insert(rest,m) end
    end
    if #out==0 then return end
    if rest[1]~=p.cards[1] then p.reveal=nil end
    p.cards=rest
    local q={x=p.x+5,y=p.y,z=p.z,step=p.step,cards=out}
    if #out==1 then loose(out[1],stackPos(q,1),out[1].up)
    else table.insert(piles,q) render(q) end
    render(p)
end

render=function(p)
    if #p.cards==0 then
        for i,v in ipairs(piles) do if v==p then table.remove(piles,i) break end end
        return
    end
    local any=false
    for i,m in ipairs(p.cards) do
        local o=getObjectFromGUID(m.guid)
        stacked[m.guid]=p
        eraseDisplay(o)
        o.clearContextMenu()
        o.setLock(true)
        o.use_grid,o.use_snap_points,o.use_hands=false,false,false
        o.interactable=i==1
        -- Hide buried faces even when their stored orientation is permanent.
        local face=i==1 and exposed(p,m)
        o.setRotation({x=0,y=0,z=face and 0 or 180})
        o.setPosition(stackPos(p,i))
        if exposed(p,m) then any=true end
    end
    local top=getObjectFromGUID(p.cards[1].guid)
    local function option(label,fn)
        top.addContextMenuItem(label,function(color)
            if not Player[color].host then return end
            if not stackValid(p) then return printToColor("Revisa el mazo.",color) end
            fn(color)
        end)
    end
    if not exposed(p,p.cards[1]) then
        option("Revelar carta superior",function() p.reveal=p.cards[1].guid render(p) end)
    end
    option("Barajar",function() shuffle(p) end)
    option("Extraer superior",function(c) extract(p,c,"top") end)
    option("Extraer fondo",function(c) extract(p,c,"bottom") end)
    if any then option("Extraer cartas boca arriba",function(c) extract(p,c,"visible") end) end
end

function tryObjectRandomize(o,color)
    local p=stacked[o.getGUID()]
    if not p then return true end
    if color and Player[color] and Player[color].host then shuffle(p) end
    return false
end

function onObjectRandomize(o,color)
    local p=stacked[o.getGUID()]
    if p and color and Player[color] and Player[color].host then shuffle(p) end
end

function onPlayerAction(player,action,targets)
    for _,o in ipairs(targets) do
        local guid=o.getGUID()
        if stacked[guid] or owner[guid] then
            if action==Player.Action.Randomize and stacked[guid] and player.host then shuffle(stacked[guid]) end
            return action==Player.Action.Select
        end
    end
    return true
end

local function importDeck(color)
    if not Player[color].host or loading then return end
    local selected=Player[color].getSelectedObjects()
    local deck=selected[1]
    if #selected~=1 or deck.type~="Deck" or not deck.is_face_down or not deck.resting
        or not publicTable(deck) then return printToColor("Selecciona un mazo adoptado boca abajo.",color) end
    local seen,order=inventory(),{}
    for _,c in ipairs(deck.getObjects()) do
        local id=identity(c.gm_notes)
        if not id or seen[id]~=deck then return printToColor("Mazo no válido.",color) end
        table.insert(order,id)
    end
    if #order<2 then return end
    local a=deck.getPosition()
    local deckHeight=deck.getBoundsNormalized().size.y
    local p={x=a.x,z=a.z,cards={}}
    loading=true
    deck.interactable=false
    local function accept(o)
        if not o or o.type~="Card" or identity(o.getGMNotes())~=order[#p.cards+1] then return false end
        o.interactable=false
        o.setLock(true)
        p.step=o.getBoundsNormalized().size.y+0.003
        p.y=a.y-deckHeight/2+p.step/2
        table.insert(p.cards,item(o,false))
        return true
    end
    local function stop(reason)
        loading=false
        if #p.cards>0 then table.insert(piles,p) render(p) end
        printToColor(reason,color)
    end
    local function nextCard()
        local count=deck.getQuantity()
        local last
        local function taken(o)
            if not accept(o) then return stop("Revisa las cartas extraídas.") end
            if count==2 then
                Wait.frames(function()
                    if not accept(last) then return stop("Revisa la última carta.") end
                    stop("Mazo del Tomo listo.")
                end,2)
            else Wait.frames(nextCard,1) end
        end
        deck.takeObject({index=0,position={x=a.x+4,y=a.y+2+#p.cards*0.1,z=a.z},smooth=false,callback_function=taken})
        if count==2 then last=deck.remainder end
    end
    nextCard()
end

local function insert(p,group,order,color)
    if not stackValid(p) then return printToColor("Revisa el mazo.",color) end
    local s,err=inspect(group)
    if not s then return printToColor(err,color) end
    if #order~=#s.cards then return printToColor("Orden incompleto.",color) end
    local list,seen={},{}
    for digit in order:gmatch(".") do
        local i=tonumber(digit)
        if not s.cards[i] or seen[i] then return printToColor("Orden no válido.",color) end
        seen[i]=true
        local m=group.items[i]
        table.insert(list,{guid=m.guid,grid=m.grid,snap=m.snap,hands=m.hands,up=not s.cards[i].is_face_down})
    end
    release(group)
    p.reveal=nil
    for _,m in ipairs(p.cards) do table.insert(list,m) end
    p.cards=list
    render(p)
end

local function bind(g,i,o)
    local guid=g.items[i].guid
    owner[guid]=g
    o.setLock(true)
    o.use_grid,o.use_snap_points,o.use_hands=false,false,false
    o.clearContextMenu()
    local function action(label,fn)
        o.addContextMenuItem(label,function(color)
            if not Player[color].host or owner[guid]~=g then return end
            pending=nil
            if not fn then return release(g) end
            local state,err=inspect(g)
            if not state then return printToColor(err,color) end
            fn(state,color)
        end)
    end
    action("Consultar Poder",function(s,color) printToColor(s.text,color) end)
    action("Cruzar carta",function(s,color)
        if not sameAngle(o.getRotation().y,g.yaw) then return printToColor("Ya está cruzada.",color) end
        if s.aligned==1 then return printToColor("Debe quedar una carta alineada.",color) end
        turn(o,g.yaw+90)
    end)
    action("Alinear amarre",function(s)
        for _,card in ipairs(s.cards) do turn(card,g.yaw) end
    end)
    action("Mover amarre",function(_,color)
        pending={group=g,index=i,color=color}
        printToColor("Señala con Tab el destino vacío de esta carta. !cancelar para cancelar.",color)
    end)
    action("Devolver amarre",function(s,color)
        pending={returning=true,group=g,color=color}
        printToColor(s.text.."\nNumera los Materiales de izquierda a derecha en esa lista. Escribe !orden 21 (ejemplo) de arriba abajo y señala el mazo con Tab.",color)
    end)
    action("Desarmar amarre")
end

function onPlayerPing(player,position,object)
    if not pending or not player.host or player.color~=pending.color then return end
    local move=pending
    pending=nil
    if move.returning or move.single then
        local p=object and stacked[object.getGUID()]
        if not p or not stackValid(p) then return printToColor("Señala un mazo del Tomo.",player.color) end
        if move.single then
            local o=getObjectFromGUID(move.single)
            if not o or o.type~="Card" or owner[move.single] or stacked[move.single] or not drawable(o) and not o.is_face_down
                or not publicTable(o) or not o.resting or o.held_by_color or o.getLock()
                or inventory()[identity(o.getGMNotes())]~=o then return printToColor("Ofrenda no válida.",player.color) end
            p.reveal=nil
            table.insert(p.cards,1,item(o,not o.is_face_down))
            return render(p)
        end
        return insert(p,move.group,move.order or "",player.color)
    end
    if object then return printToColor("Señala un espacio vacío.",player.color) end
    local s,err=inspect(move.group)
    if not s then return printToColor(err,player.color) end
    local anchor=move.group.items[move.index]
    local y=s.cards[1].getPosition().y
    for i,o in ipairs(s.cards) do
        local m=move.group.items[i]
        o.setPosition({x=position.x+m.x-anchor.x,y=y+m.y,z=position.z+m.z-anchor.z})
    end
end

function onChat(message,sender)
    local order=message:match("^!orden ([1-5]+)$")
    if order then
        if sender.host and pending and pending.returning and sender.color==pending.color then
            pending.order=order
            printToColor("Señala el mazo con Tab.",sender.color)
        end
        return false
    end
    if message~="!cancelar" then return true end
    if sender.host then pending=nil end
    return false
end

function onPlayerChangeColor() pending=nil end

function tryObjectEnterContainer(container,object)
    if stacked[container.getGUID()] or stacked[object.getGUID()] then return false end
    if owner[container.getGUID()] or owner[object.getGUID()] then return false end
    eraseDisplay(object)
    -- Allow loose adopted cards to touch before the host creates a group.
    if container.type=="Card" and object.type=="Card" and
        identity(container.getGMNotes()) and identity(object.getGMNotes()) then return false end
    return true
end

function tryObjectRotate(object)
    if stacked[object.getGUID()] or owner[object.getGUID()] then return false end
    eraseDisplay(object)
    return true
end

local function create(color)
    if not Player[color].host then return end
    pending=nil
    local cards=Player[color].getSelectedObjects()
    if #cards<2 or #cards>5 then return printToColor("Selecciona de 2 a 5 cartas.",color) end
    local g={items={}}
    local first=cards[1].getPosition()
    local seen={}
    for i,o in ipairs(cards) do
        local guid=o.getGUID()
        if o.type~="Card" or stacked[guid] or owner[guid] or seen[guid] then return printToColor("Selecciona cartas individuales libres.",color) end
        seen[guid]=true
        local p=o.getPosition()
        g.items[i]={guid=guid,x=p.x-first.x,y=p.y-first.y,z=p.z-first.z,
                    grid=o.use_grid,snap=o.use_snap_points,hands=o.use_hands}
        local yaw=o.getRotation().y
        if not g.yaw or sameAngle(yaw+90,g.yaw) then g.yaw=yaw end
    end
    local s,err=inspect(g,true)
    if not s then return printToColor(err,color) end
    table.insert(groups,g)
    for i,o in ipairs(cards) do bind(g,i,o) end
    printToColor(s.text,color)
end

local function status(color)
    if not Player[color].host then return end
    if loading then return printToColor("Preparando mazo.",color) end
    local material,lines={},{}
    for _,g in ipairs(groups) do
        local s=inspect(g)
        if s then
            for _,o in ipairs(s.cards) do material[o]=true end
            table.insert(lines,"Amarre · Materiales "..#s.cards.." · "..s.text)
        end
    end
    local seen,out=inventory(),0
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and not material[o] then
            local id,label=identity(o.getGMNotes())
            if id then
                if stacked[o.getGUID()] or not publicTable(o) or o.held_by_color or o.spawning then
                    out=out+1
                elseif o.is_face_down or seen[id]~=o then
                    table.insert(lines,"Ofrenda boca abajo o sin verificar")
                else table.insert(lines,"Ofrenda · "..label) end
            end
        elseif o.type=="Deck" then
            for _,m in ipairs(o.getObjects()) do if identity(m.gm_notes) then out=out+1 end end
        end
    end
    table.insert(lines,"Fuera de juego (mazo, mano o zona): "..out)
    printToColor(table.concat(lines,"\n"),color)
end

local function returnOne(color)
    if not Player[color].host then return end
    local selected=Player[color].getSelectedObjects()
    if #selected~=1 or selected[1].type~="Card" then return printToColor("Selecciona una Ofrenda.",color) end
    pending={single=selected[1].getGUID(),color=color}
    printToColor("Señala el mazo con Tab para insertar arriba.",color)
end

local function restorePiles(saved)
    if type(saved)~="table" then return end
    local seen=inventory()
    for _,p in ipairs(saved) do
        local valid=type(p)=="table" and type(p.cards)=="table" and #p.cards>0 and #p.cards<=54
            and type(p.x)=="number" and type(p.y)=="number" and type(p.z)=="number"
            and type(p.step)=="number" and p.step>0
        local used={}
        if valid then
            for _,m in ipairs(p.cards) do
                local o=type(m)=="table" and type(m.guid)=="string" and getObjectFromGUID(m.guid)
                if not o or o.type~="Card" or seen[identity(o.getGMNotes())]~=o or used[m.guid]
                    or stacked[m.guid] or owner[m.guid] or type(m.up)~="boolean"
                    or not publicTable(o) then valid=false break end
                used[m.guid]=true
            end
        end
        if valid then table.insert(piles,p) render(p) end
    end
end

function onSave()
    return JSON.encode({version=1,groups=groups,ink=ink,piles=piles})
end

local function validSave(data)
    if type(data)~="table" or data.version~=1 or type(data.groups)~="table" then return false end
    local seen={}
    for _,g in ipairs(data.groups) do
        if type(g)~="table" or type(g.items)~="table" or #g.items<2 or #g.items>5
            or type(g.yaw)~="number" then return false end
        for _,m in ipairs(g.items) do
            if type(m)~="table" or type(m.guid)~="string" or #m.guid~=6 or seen[m.guid]
                or type(m.x)~="number" or type(m.y)~="number" or type(m.z)~="number"
                or type(m.grid)~="boolean" or type(m.snap)~="boolean" or type(m.hands)~="boolean" then return false end
            seen[m.guid]=true
        end
    end
    return true
end

function onLoad(saved)
    groups,owner,pending={},{},nil
    ink,shown,pen,ticks={},{},nil,0
    piles,stacked,loading={},{},false
    addContextMenuItem("Nuevo Amarre",create)
    addContextMenuItem("Estado del Tomo",status)
    addContextMenuItem("Preparar mazo del Tomo",importDeck)
    addContextMenuItem("Insertar Ofrenda",returnOne)
    if not saved or saved=="" then return end
    local ok,data=pcall(JSON.decode,saved)
    if not ok or not validSave(data) then return end
    if type(data.ink)=="table" then ink=data.ink end
    for _,g in ipairs(data.groups) do
        table.insert(groups,g)
        for i,m in ipairs(g.items) do
            local o=getObjectFromGUID(m.guid)
            if o and o.type=="Card" and identity(o.getGMNotes()) then bind(g,i,o) end
        end
    end
    restorePiles(data.piles)
    restoreInk()
end
