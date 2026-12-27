-- El Tomo del Poder. Standalone Global for a copy of an adopted table.
local suits={S="Daga",C="Hilo",H="Copa",D="Velo"}
local polarity={S="♠",C="♣",H="♥",D="♦"}
local ranks={A=1,J=10,Q=10,K=10}
for i=2,10 do ranks[tostring(i)]=i end
local groups,owner,pending={},{},nil
local serial=0
local syncPawns,release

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

-- Each seat can change hands. Persist the account's use even with no cards.
local arms,claims,joining={},{},nil
local function validAccount(id)
    return type(id)=="string" and #id==17 and id:match("^7656119%d+$")
end
local function accountId(color)
    if color=="Grey" or color=="Black" or not Player.getPlayers then return end
    local p=Player[color]
    if not p or not p.seated or not validAccount(p.steam_id) then return end
    local found=false
    for _,v in ipairs(Player.getPlayers()) do
        if v.steam_id==p.steam_id or v.color==color then
            if found or v.color~=color or v.steam_id~=p.steam_id then return end
            found=true
        end
    end
    if found then return p.steam_id end
end

local well={members={}}
local function linked(o)
    if o and o.getGUID then
        local guid=o.getGUID()
        if well.up==guid then return well,"up" end
        for id,p in pairs(arms) do
            if p.down==guid then return p,"down",id end
        end
    end
end

local function cardKey(notes,guid)
    local id=identity(notes)
    local p=guid and arms[claims[guid]]
    if id and p and p.slots and p.slots[guid] then
        if p.members[guid]~=id then return nil end
        return "tomo/"..p.family.."/"..p.slots[guid]
    end
    if id and guid and claims[guid] then return guid..":"..id end
    return id
end

local function key(o) return cardKey(o.getGMNotes(),o.getGUID()) end

-- Reject duplicate identities, even if the other copy is in a deck.
local function inventory()
    local seen={}
    local function record(notes,obj,guid)
        local id=cardKey(notes,guid)
        if id then
            if seen[id]~=nil then seen[id]=false else seen[id]=obj end
        end
    end
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" then record(o.getGMNotes(),o,o.getGUID())
        elseif o.type=="Deck" then
            for _,c in ipairs(o.getObjects()) do record(c.gm_notes,o,c.guid) end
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
local piles,stacked,loading={},{},false
-- Only public cards get a return point. Never infer it from a private hand.
local revealed,dealing={},nil
local function remember(o)
    if not publicTable(o) then return end
    local p=o.getPosition()
    revealed[o.getGUID()]={x=p.x,y=p.y,z=p.z,id=identity(o.getGMNotes())}
    o.use_hands=false
end

local function anchor(o)
    local a=revealed[o.getGUID()]
    if a and o.type=="Card" and a.id==identity(o.getGMNotes()) then return a end
end

local function reconcile(o)
    if dealing and dealing.guid==o.getGUID() then return end
    if o.type~="Card" or o.spawning or o.held_by_color or not identity(o.getGMNotes()) then return end
    local a=anchor(o)
    if a then
        o.use_hands=false
        if not publicTable(o) then
            o.setPosition({x=a.x,y=a.y,z=a.z})
            return
        end
        if o.is_face_down then
            o.setRotation({x=0,y=o.getRotation().y,z=0})
            return
        end
    end
    if not o.is_face_down and o.resting and publicTable(o) then remember(o) end
end

local function afterTurn(o)
    if o.isDestroyed() or stacked[o.getGUID()] then return end
    reconcile(o)
end

function onObjectRotate(o)
    if o.type=="Card" then Wait.frames(function() afterTurn(o) end,2) end
end

local drops={}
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
        or key(o)~=pen.id then pen=nil return end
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

local dragReturn
function onScriptingButtonDown(index,color)
    if index==3 then return dragReturn(color,true) end
    local p=Player[color]
    if not p.host or (index~=1 and index~=2) then return end
    pen=nil
    local o=p.getHoverObject()
    if not drawable(o) then return end
    local id=key(o)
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
    if index==3 then return dragReturn(color,false) end
    if index==1 and pen and color==pen.color then pen=nil end
end

-- Only completed actions with an agreed public name may reach chat.
-- Internal tokens are not serialized and never contain a rank or hand data.
-- Native pages belong to colors, including after a seat transfer. Keep
-- identity-specific text out of Notes, even between a transfer and its callback.
local pages={"Glosario","Reglas","Pases","Suertes"}
-- Safe for any occupant. Never put unlocks, grants or game state here.
local tutorial={
    "Consulta los términos que conoces y sus definiciones.",
    "Consulta las reglas disponibles en esta mesa.",
    "Consulta cada acción disponible y el gesto para realizarla.",
    "Consulta las condiciones, los gestos y los efectos disponibles."
}
local entries={
    {1,"ofrenda","Ofrenda","Carta adoptada suelta en la mesa fuera de un Amarre válido. El contacto por sí solo no las agrupa."},
    {1,"amarre","Amarre","Conjunto conectado de dos a cinco Materiales. El único Material boca abajo es el Misterio."},
    {1,"mascara","Máscara","Amarre de tres Materiales con peón propio del color de su creador cuando se conoce."},
    {1,"palos","Palos","♠ Daga, ♣ Hilo, ♥ Copa, ♦ Velo."},
    {1,"pase","Pase","Movimiento reconocido por las reglas de una carta u otro objeto del juego, como el peón de una Máscara. No todo arrastre constituye un Pase."},
    {1,"poder","Poder","Valor del Amarre calculado con los Materiales visibles alineados."},
    {2,"formar","Formación","Suelta una carta boca abajo tocando de una a cuatro Ofrendas visibles conectadas. Si la colocación pública es inválida, solo se revela la carta colocada."},
    {2,"disolver","Disolución","Revelar el Misterio o devolverlo oculto a la mano deja los demás Materiales como Ofrendas. Las cartas reveladas no vuelven a la mano ni se ocultan."},
    {2,"suma","Cálculo","Suma todos los visibles alineados. Del 2 al 10 usa el valor impreso, J/Q/K valen 10 y Joker 0. Cuenta los Ases como 1 y suma 10 si no pasas de 21. Si superas 21, usa 42 menos la suma."},
    {2,"polaridad","Polaridad","Cada Material cruzado sale de la suma. Aporta su palo una vez o dos si es Noble. Un Misterio o Joker cruzado aporta ★. Sin cruces está Pasivo, con alguno está Activo y Cruzado, con solo uno alineado está Totalmente Cruzado."},
    {1,"pozo","Mazo y Pozo","El Mazo está boca abajo. El del narrador se llama Tomo. Hay un solo Pozo boca arriba, compartido por toda la mesa. Cada carta conserva su propietario y sus marcas."},
    {2,"mazo","Mazo preparado","Cada Mazo se mueve por separado. El Misterio cerrado vuelve al Mazo correspondiente y los Materiales visibles van al Pozo común en su orden relativo.",function() return #piles>0 or next(arms)~=nil end},
    {2,"limpiar","Limpiar la Mesa","El anfitrión recoge las Ofrendas libres y visibles en el Pozo común de toda la mesa. Las manos, las zonas privadas y los Amarres quedan fuera."},
    {3,"mano","Hacer una Ofrenda","Coloca una carta visible de tu mano en la mesa como Ofrenda."},
    {3,"pacto","Forjar un Pacto","Entrega una carta de tu mano directamente a la mano de otro jugador."},
    {3,"velo","Tentar el Velo","Coloca la carta superior del Mazo directamente en la mesa. Debe quedar boca arriba como Ofrenda."},
    {3,"apuntar","Apuntar","Suelta el peón de tu Máscara sobre una Ofrenda visible u otro Amarre. Devuélvelo al origen para dejar de apuntar."},
    {3,"cruzar","Cruzar","En el menú del Material, gíralo 90°. Debe quedar al menos uno alineado."},
    {3,"alinear","Alinear","En el menú de un Material, alinea todo el Amarre y elimina las polaridades."},
    {4,"jalar","Jalar la Palanca","Con una o más Ofrendas ya en mesa, coloca directamente la carta superior del Mazo boca abajo en contacto con ellas. Debe formar un Amarre válido como Misterio. Desde la mano no cuenta."},
    {4,"armar","Armar el Mazo","Suerte inicial repetible. Selecciona tu mazo nativo adoptado boca abajo y usa el menú de mesa. Para reiniciar, guarda una copia y vuelve a elegir la acción. Escribe REINICIAR en privado para retirar tus cartas de esa generación y crear un mazo nuevo. Del Pozo común solo se retiran las tuyas. Las marcas se conservan. Cancela dejando el campo vacío.",nil,true},
    {4,"suerte","Suerte","Se manifiesta al combinar varios Pases."},
    {4,"ejemplo","Ejemplo ilustrativo sin efecto de juego","Imagina desplazar varias cartas con un solo gesto. Este ejemplo no habilita ninguna acción."}
}
local byId={}
for _,entry in ipairs(entries) do
    assert(not byId[entry[2]])
    byId[entry[2]]=entry
end
local vocabulary={
    Pase={pawn={point=byId.apuntar[3]},hand={offering=byId.mano[3],transfer=byId.pacto[3]},deck={offering=byId.velo[3]}},
    Suerte={deck={amarre=byId.jalar[3]}}
}
local grants={}
local function restoreGrants(saved)
    if type(saved)~="table" then return end
    for id,flags in pairs(saved) do
        if validAccount(id) and type(flags)=="table" then
            for key,on in pairs(flags) do
                if on==true and byId[key] and not byId[key][6] then
                    grants[id]=grants[id] or {}
                    grants[id][key]=true
                end
            end
        end
    end
end

local function readPage(color,page)
    local id=accountId(color)
    if not id then return end
    local lines={pages[page]}
    for _,e in ipairs(entries) do
        if e[1]==page and (e[6] or (grants[id] and grants[id][e[2]])) and (not e[5] or e[5]()) then
            table.insert(lines,e[3].." — "..e[4])
        end
    end
    if #lines==1 then table.insert(lines,"Sin entradas disponibles.") end
    if accountId(color)==id then Player[color].showInfoDialog(table.concat(lines,"\n\n")) end
end

local function managePages(color)
    local host=accountId(color)
    if not host or not Player[color].host then return end
    Player[color].showInputDialog("SteamID64 y +clave o -clave","",function(value,caller)
        if caller~=color or accountId(color)~=host or not Player[color].host or type(value)~="string" then return end
        local id,sign,key=value:match("^(%d+)%s+([+-])([a-z]+)$")
        if not validAccount(id) or not byId[key] or byId[key][6] then
            return Player[color].showInfoDialog("Identidad o clave no válida.")
        end
        grants[id]=grants[id] or {}
        grants[id][key]=sign=="+" or nil
        Player[color].showInfoDialog("Permiso actualizado.")
    end)
end

-- No readback of human content into the game. A matching title reserves
-- that slot even if the owner edited its body. Never edit or remove tabs.
local function ensurePages()
    if not Notes or not Player.getPlayers then return end
    local slots={}
    for _,tab in pairs(Notes.getNotebookTabs()) do
        slots[tab.color]=slots[tab.color] or {}
        slots[tab.color][tab.title]=true
    end
    for _,p in ipairs(Player.getPlayers()) do
        local color=p.color
        if accountId(color) then
            slots[color]=slots[color] or {}
            for page,title in ipairs(pages) do
                local name="Tomo · "..title
                if not slots[color][name] then
                    local body="El Tomo del Poder\n"..tutorial[page].."\nMenú de mesa → "..name..
                        "\nConsulta privada según tu cuenta y las reglas activas. Vuelve a abrir para actualizar."
                    local index=Notes.addNotebookTab({title=name,color=color,body=body})
                    if index==-1 then return end
                    slots[color][name]=true
                end
            end
        end
    end
end
local function refreshSeats()
    local ok=pcall(ensurePages)
    if not ok then log("Tomo: Notebook no disponible.") end
end
function onPlayerConnect() refreshSeats() end
function onPlayerDisconnect() refreshSeats() end

local origins={}
local characters={}
local rankNames={A="As",["2"]="Dos",["3"]="Tres",["4"]="Cuatro",["5"]="Cinco",
    ["6"]="Seis",["7"]="Siete",["8"]="Ocho",["9"]="Nueve",["10"]="Diez",
    J="Jota",Q="Reina",K="Rey"}
local function publicFace(o)
    if o.is_face_down or not publicTable(o) then return nil end
    local id=identity(o.getGMNotes())
    if not id then return nil end
    if id:match("^JOKER_") then return "Joker" end
    local r=id:sub(1,-2)
    return rankNames[r].." de "..suits[id:sub(-1)]..(r=="A" and "" or "s")
end

local function displayName(color)
    local player=Player[color]
    local name=characters[player.steam_id] or player.steam_name
    if type(name)~="string" then return color end
    name=name:gsub("[%c%[%]<>]",""):match("^ *(.-) *$")
    return name~="" and name or color
end

local function announce(move,destination,o)
    if move.count~=1 then return end
    local kind=destination=="amarre" and "Suerte" or "Pase"
    local route=vocabulary[kind][move.source]
    local label=route and route[destination]
    if label and not move.sent then
        move.sent=true
        local face=destination=="offering" and publicFace(o)
        if destination=="offering" and not face then return end
        printToAll(move.actor..": "..label..(face and " → "..face or ""))
    end
end

local function startMove(o,source,color,count)
    if loading or o.type~="Card" or not identity(o.getGMNotes()) or owner[o.getGUID()]
        or stacked[o.getGUID()] or (dealing and dealing.guid==o.getGUID()) then return end
    origins[o]={source=source,color=color,count=count or 1,actor=color and displayName(color)}
end

-- Custody changes only. No card data belongs in the public receipt.
local function handSeat(o)
    local seat
    for _,color in ipairs(Player.getAvailableColors()) do
        local p=Player[color]
        for i=1,p.getHandCount() do
            for _,held in ipairs(p.getHandObjects(i)) do
                if held==o then
                    if seat then return nil end
                    seat=color
                end
            end
        end
    end
    return seat
end

local function finishTransfer(o,color)
    local move=origins[o]
    if not move or move.source~="hand" then return end
    origins[o]=nil
    if move.sent or move.count~=1 or move.color~=color or not move.sender
        or accountId(color)~=move.sender or anchor(o) then return end
    local recipient=handSeat(o)
    if not recipient or recipient==color then return end
    local id=accountId(recipient)
    if not id or id==move.sender then return end
    move.sent=true
    printToAll(move.actor..": "..vocabulary.Pase.hand.transfer.." → "..displayName(recipient))
end

local function fromHand(o,color,count)
    if o.type~="Card" or anchor(o) or not color or not Player[color] then return end
    if handSeat(o)==color then
        startMove(o,"hand",color,count)
        if origins[o] then origins[o].sender=accountId(color) end
    end
end

-- LeaveContainer alone says nothing about which end was drawn.
local tops={}
local function observeDeck(deck)
    tops[deck]=nil
    if loading or not deck.is_face_down or not deck.getObjects or not publicTable(deck) then return end
    local cards=deck.getObjects()
    local first=cards[1]
    if #cards>=2 and first.guid and identity(first.gm_notes) then
        tops[deck]=first.guid
    end
end

local function priorOfferings()
    local prior={}
    for _,v in ipairs(getObjects()) do
        if v.type=="Card" and not v.is_face_down and v.resting and not v.spawning and not v.held_by_color
            and not owner[v.getGUID()] and not stacked[v.getGUID()] and not drops[v.getGUID()]
            and not origins[v] and identity(v.getGMNotes()) and publicTable(v) and not linked(v) then
            prior[v.getGUID()]=true
        end
    end
    return prior
end

function onObjectLeaveContainer(container,o)
    local pair,lane=linked(container)
    if pair and not loading then
        local last=container.remainder
        if last then
            pair[lane]=last.getGUID()
            last.use_hands=lane=="down"
            last.sticky=false
        end
        if lane=="up" then well.members[o.getGUID()]=nil o.use_hands=false end
    end
    local top=tops[container]
    tops[container]=nil
    if container.type~="Deck" or loading or not top or top~=o.getGUID() or lane=="up" then return end
    startMove(o,"deck",o.held_by_color)
    if origins[o] then origins[o].prior=priorOfferings() end
    local move=origins[o]
    if move then Wait.frames(function()
        if origins[o]==move and not o.isDestroyed() and not o.held_by_color and not drops[o.getGUID()] then origins[o]=nil end
    end,3) end
end

function onObjectEnterContainer(container,o)
    tops[container]=nil
    origins[o]=nil
    drops[o.getGUID()]=nil
end

local function completedOffering(o,color)
    local move=origins[o]
    origins[o]=nil
    if not move or (move.color and move.color~=color) or not Player[color] then return end
    if (move.source=="deck" or move.source=="hand") and publicTable(o) and not o.getLock()
        and not owner[o.getGUID()] and not stacked[o.getGUID()] and not o.held_by_color then
        move.color=color
        move.actor=move.actor or displayName(color)
        announce(move,"offering",o)
    end
end

-- Scripted placement and auto-reveal need a final physics check.
local function awaitPlacement(o,color)
    local move=origins[o]
    if move then move.scripted=true end
    local function check(n)
        if not move or origins[o]~=move then return end
        if o.isDestroyed() or o.held_by_color or n==0 then origins[o]=nil return end
        if o.resting and not o.spawning then return completedOffering(o,color) end
        Wait.frames(function() check(n-1) end,2)
    end
    Wait.frames(function() check(90) end,2)
end

function onObjectPickUp(color,o)
    if not loading and o.type=="Card" and linked(o)==well then well.up=nil well.members={} end
    if linked(o) then return end
    if drops[o.getGUID()] or (origins[o] and origins[o].scripted) then origins[o]=nil end
    if not origins[o] then fromHand(o,color,1) end
    if origins[o] and not origins[o].color then origins[o].color,origins[o].actor=color,displayName(color) end
    drops[o.getGUID()]=nil
    eraseDisplay(o)
end
function onObjectEnterZone(zone,o)
    local pair,lane=linked(o)
    if pair and lane=="down" and o.type=="Card" and not publicTable(o) then pair.down=nil end
    local move=origins[o]
    if move and move.source=="hand" and zone and zone.type=="Hand" then
        move.enteredHand=true
    else origins[o]=nil end
    eraseDisplay(o)
    if anchor(o) then Wait.frames(function()
        if not o.isDestroyed() and not stacked[o.getGUID()] then reconcile(o) end
    end,2) end
end
function onObjectDestroy(o)
    origins[o],shown[o]=nil,nil
    if pen and pen.card==o then pen=nil end
    if o.type~="Card" then return end
    local guid=o.getGUID()
    local old=owner[guid]
    Wait.frames(function()
        if getObjectFromGUID(guid) then return end
        if old and owner[guid]==old then release(old) end
        syncPawns()
    end,1)
end

local releaseExposed
function onUpdate()
    for o,id in pairs(shown) do
        if not drawable(o) or key(o)~=id then eraseDisplay(o) end
    end
    sample()
    ticks=ticks+1
    if ticks%15~=0 or loading then return end
    tops={}
    for _,o in ipairs(getObjects()) do
        if o.type=="Deck" then observeDeck(o) end
        if o.type=="Card" and not stacked[o.getGUID()] then reconcile(o) end
    end
    for i=#groups,1,-1 do releaseExposed(groups[i]) end
    syncPawns()
    if not next(ink) then return end
    local seen=inventory()
    for id,lines in pairs(ink) do
        local o=seen[id]
        if #lines>0 and drawable(o) and not shown[o] and #o.getVectorLines()==0 then paint(o,id) end
    end
end

local function restoreInk()
    if not next(ink) then return end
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
    local ace,symbols=false,{}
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
        local upright=sameAngle(r.y,g.yaw)
        if upright then aligned=aligned+1
        elseif not sameAngle(r.y,g.yaw+90) then return nil,"Giro no válido." end
        local id,label,value=identity(o.getGMNotes())
        if not id or seen[key(o)]~=o then return nil,"Identidad inválida o duplicada." end
        if o.is_face_down then
            hidden=hidden+1
            labels[i]="Misterio"
            if not creating and not upright then table.insert(symbols,"★") end
        else
            if upright or creating then
                power=power+value
                if value==1 then ace=true end
            elseif value==0 then
                table.insert(symbols,"★")
            else
                -- Preserve Material order, independent of the order of taps.
                local count=id:match("^[JQK]") and 2 or 1
                table.insert(symbols,string.rep(polarity[id:sub(-1)],count))
            end
            labels[i]=label
        end
    end
    if aligned==0 then return nil,"Debe quedar una carta alineada." end
    if hidden~=1 then return nil,"Se requiere exactamente un Misterio." end
    if creating and not connected(cards) then return nil,"Las cartas deben tocarse en un conjunto conectado." end
    -- All aces start at one. At most one can be promoted without exceeding 21.
    if ace and power+10<=21 then power=power+10 end
    -- Subtract one point from 21 per point of excess across all aligned visible Materiales.
    if power>21 then power=42-power end
    local display=tostring(power)..table.concat(symbols)
    if creating then aligned=#cards end
    local crossed=aligned<#cards
    return {cards=cards,aligned=aligned,power=power,display=display,
            active=crossed,crossed=crossed,fully_crossed=aligned==1,
            text="Poder: "..display.." | "..table.concat(labels,", ")}
end

local function kind(g)
    return #g.items==3 and "Máscara" or "Amarre"
end

local function stamp(g)
    return "gway:tomo:mask:"..g.items[1].guid..":"..g.items[2].guid..":"..g.items[3].guid
end

local function pawnFor(g)
    if #g.items~=3 or not g.creator or not g.pawn then return end
    local o=getObjectFromGUID(g.pawn)
    if o and o.type=="Figurine" and o.getGMNotes()==stamp(g) then return o end
end

local function pawnOwner(o)
    if o.type~="Figurine" then return end
    for _,g in ipairs(groups) do if pawnFor(g)==o then return g end end
end

local function controls(g,color)
    local p=color and Player[color]
    return p and p.seated and color==g.creator and (not g.creator_id or g.creator_id==p.steam_id)
end

local function targetCard(g)
    if g.target_type=="Amarre" then
        for _,other in ipairs(groups) do
            if other~=g and other.id==g.target_id and inspect(other) then
                return getObjectFromGUID(other.items[1].guid),other
            end
        end
    elseif g.target_type=="Ofrenda" then
        local o=getObjectFromGUID(g.target_id)
        if o and o.type=="Card" and not owner[g.target_id] and not stacked[g.target_id]
            and publicTable(o) and not o.is_face_down and identity(o.getGMNotes()) then return o end
    end
end

local function placePawn(g,pawn)
    if pawn.held_by_color then return end
    local p,group=targetCard(g)
    if not p then
        g.target_type,g.target_id=nil,nil
        p,group=getObjectFromGUID(g.items[1].guid),g
    end
    if not p or p.held_by_color then return end
    local a=p.getPosition()
    local y=a.y+p.getBoundsNormalized().size.y/2
    if group then
        for _,m in ipairs(group.items) do
            local card=getObjectFromGUID(m.guid)
            if card then y=math.max(y,card.getPosition().y+card.getBoundsNormalized().size.y/2) end
        end
    end
    local x,z=a.x,a.z
    if group and group~=g and group.pawn then x=x+0.65 end
    pawn.use_grid,pawn.use_snap_points,pawn.use_hands,pawn.use_gravity=false,false,false,false
    pawn.interactable=true
    pawn.setLock(false)
    if pawn.setVelocity then
        pawn.setVelocity({0,0,0})
        pawn.setAngularVelocity({0,0,0})
    end
    pawn.setPosition({x=x,y=y+0.02,z=z})
end

syncPawns=function()
    for _,g in ipairs(groups) do
        local pawn=pawnFor(g)
        if pawn then placePawn(g,pawn) end
    end
end

local function pointPawn(g,pawn,color)
    if not controls(g,color) or not inspect(g) then return placePawn(g,pawn) end
    local pos=pawn.getPosition()
    local target,id,label
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and not stacked[o.getGUID()] and publicTable(o) and not o.held_by_color
            and not o.spawning and identity(o.getGMNotes()) then
            local b=footprint(o)
            local dx,dz=pos.x-b.p.x,pos.z-b.p.z
            if math.abs(dx*b.u[1]+dz*b.u[2])<=b.s.x/2 and math.abs(dx*b.v[1]+dz*b.v[2])<=b.s.z/2
                and pos.y>=b.p.y-0.05 and pos.y<=b.p.y+3 then
                local other=owner[o.getGUID()]
                local k,key,text
                local state=other and inspect(other)
                if state then
                    k,key="Amarre",other.id
                    text=kind(other).." de Poder "..state.display..(other.name and " ("..other.name..")" or "")
                elseif not other and o.resting and not o.getLock() and not o.is_face_down then
                    k,key,text="Ofrenda",o.getGUID(),publicFace(o)
                end
                if not k or (target and (target~=k or id~=key)) then return placePawn(g,pawn) end
                target,id,label=k,key,text
            end
        end
    end
    if target=="Amarre" and id==g.origin_mask_id then
        g.target_type,g.target_id=nil,nil
    elseif target and (target~=g.target_type or id~=g.target_id) then
        g.target_type,g.target_id=target,id
        printToAll(displayName(color)..": "..vocabulary.Pase.pawn.point.." → "..label)
    end
    placePawn(g,pawn)
end

local function makePawn(g,color)
    if #g.items~=3 or not color or color=="Grey" or not Player[color] or not Player[color].seated then return end
    local tint=stringColorToRGB(color)
    if not tint then return end
    g.creator,g.creator_id,g.origin_mask_id=color,Player[color].steam_id,g.id
    local pos=getObjectFromGUID(g.items[1].guid).getPosition()
    local function attach(o)
        if owner[g.items[1].guid]~=g then
            -- Only this callback's freshly generated pawn can be retired here.
            if not o.isDestroyed() then o.destruct() end
            return
        end
        o.setGMNotes(stamp(g))
        o.setColorTint(tint)
        g.pawn=o.getGUID()
        placePawn(g,o)
    end
    local pawn=spawnObject({type="PlayerPawn",position={x=pos.x,y=pos.y+1,z=pos.z},
        sound=false,snap_to_grid=false,callback_function=attach})
    if pawn and not g.pawn then
        pawn.setGMNotes(stamp(g))
        g.pawn=pawn.getGUID()
    end
end

-- Small locked native blocks above the table, never clones of game pieces.
-- One sound at convergence, two staggered pulses on dispersal.
local particles,sounds=true,true
local fxTag="gway:tomo:transient:v1"
local function transition(g,forming)
    if not particles and not sounds then return end
    local base=getObjectFromGUID(g.items[1].guid)
    if not base then return end
    local pos=base.getPosition()
    local function spark(i,audible)
        local theta=i*math.pi/4
        local function point(frame)
            local t=frame/12
            local r=0.18+1.35*(forming and (1-t)^2 or 1-(1-t)^2)
            local angle=theta+t*0.55
            return {x=pos.x+r*math.cos(angle),y=pos.y+1.8+r*0.3,z=pos.z+r*math.sin(angle)}
        end
        local size=particles and 0.075 or 0.01
        local function animate(o)
            o.setGMNotes(fxTag)
            o.setLock(true)
            o.interactable=false
            o.use_grid,o.use_snap_points,o.use_hands=false,false,false
            local function expire()
                if not o.isDestroyed() and o.getGMNotes()==fxTag then o.destruct() end
            end
            Wait.frames(expire,16)
            if particles then
                o.setColorTint(forming and {1,0.78,0.25} or {0.2,0.8,1})
                local function step(frame)
                    if o.isDestroyed() or o.getGMNotes()~=fxTag then return end
                    o.setPosition(point(frame))
                    if frame<12 then Wait.frames(function() step(frame+1) end,1) end
                end
                step(0)
            end
        end
        local o=spawnObject({type="BlockSquare",position=point(0),scale={x=size,y=size,z=size},
            snap_to_grid=false,sound=sounds and audible,callback_function=animate})
        if o and not o.isDestroyed() then
            o.setGMNotes(fxTag)
            o.setLock(true)
            o.interactable=false
        end
    end
    for i=1,8 do
        local audible=i==1 or (not forming and i==5)
        if particles or audible then
            if audible and sounds and (forming or i==5) then
                local index=i
                Wait.frames(function() pcall(spark,index,true) end,forming and 7 or 6)
            else spark(i,audible) end
        end
    end
end

-- A zero-size TTS button draws only its label. One visible Material carries
-- the rendering; the name belongs exclusively to the Amarre in saved state.
function tomoGroupLabel() end

local glyphs={"♠","♣","♥","♦","★"}
local function plainName(value,allowGlyphs)
    if type(value)~="string" or #value>96 then return nil end
    value=value:match("^ *(.-) *$")
    local ascii=value
    if allowGlyphs then
        for _,glyph in ipairs(glyphs) do ascii=ascii:gsub(glyph,"x") end
    end
    for _,letter in ipairs({"Á","É","Í","Ó","Ú","Ü","Ñ","á","é","í","ó","ú","ü","ñ"}) do
        ascii=ascii:gsub(letter,"a")
    end
    if #ascii>32 or ascii:find("[^a-zA-Z0-9 .,'%-]") then return nil end
    return value
end

local function nameCharacter(color)
    local p=Player[color]
    local key=p.steam_id
    if not p.seated or not key or key=="" then return end
    p.showInputDialog("Nombre público del personaje. Vacío para usar el de Steam.",
        characters[key] or "",function(value,caller)
            if caller~=color or not p.seated or p.steam_id~=key then return end
            local name=plainName(value)
            if not name then return printToColor("Nombre no válido.",color) end
            characters[key]=name~="" and name or nil
        end)
end

local function clearLabel(g)
    local o=getObjectFromGUID(g.items[2].guid)
    if not o or o.type~="Card" then return end
    local buttons=o.getButtons() or {}
    for i=#buttons,1,-1 do
        if buttons[i].click_function=="tomoGroupLabel" then o.removeButton(buttons[i].index) end
    end
end

local installMenu
local function labelGroup(g,retries)
    clearLabel(g)
    local state=inspect(g)
    if not state and (retries or 0)>0 then
        Wait.frames(function()
            if owner[g.items[1].guid]==g then labelGroup(g,retries-1) end
        end,2)
    end
    if not state or state.cards[2].is_face_down then return end
    local cards=state.cards
    for i,o in ipairs(cards) do installMenu(g,i,o,state) end
    local caption=(g.name and (g.name.." ") or "").."["..state.display.."]"
    local left,right,back,top=math.huge,-math.huge,-math.huge,-math.huge
    for _,o in ipairs(cards) do
        if not publicTable(o) then return end
        local b=footprint(o)
        local dx=radius(b,{1,0})
        left,right=math.min(left,b.p.x-dx),math.max(right,b.p.x+dx)
        back=math.max(back,b.p.z+radius(b,{0,1}))
        top=math.max(top,b.p.y+b.s.y/2)
    end
    local card=cards[2]
    local p=card.positionToLocal({x=(left+right)/2,y=top+0.25,z=back+0.65})
    card.createButton({click_function="tomoGroupLabel",label=caption,tooltip=caption,width=0,height=0,
        position=p,rotation={0,-card.getRotation().y,0},font_size=145,
        font_color={1,0.92,0.57,1}})
end

local function nameGroup(g,color)
    local actor=Player[color].steam_id
    Player[color].showInputDialog("Nombre público del Amarre (máximo 32). Vacío para borrar.",
        g.name or "",function(value,caller)
            if caller~=color or not Player[color].host or Player[color].steam_id~=actor
                or owner[g.items[1].guid]~=g or not inspect(g) then return end
            local name=plainName(value,true)
            if not name then return printToColor("Usa hasta 32 letras, números o signos simples.",color) end
            g.name=name~="" and name or nil
            labelGroup(g)
        end)
end

release=function(g)
    if owner[g.items[1].guid]~=g then return end
    clearLabel(g)
    pcall(transition,g,false)
    local pawn=pawnFor(g)
    if pawn then pawn.destruct() end
    if pending and pending.group==g then pending=nil end
    for _,m in ipairs(g.items) do
        owner[m.guid]=nil
        local o=getObjectFromGUID(m.guid)
        if o and o.type=="Card" and identity(o.getGMNotes()) then
            o.clearContextMenu()
            o.use_grid,o.use_snap_points,o.use_hands=m.grid,m.snap,m.hands
            o.setLock(false)
            if anchor(o) then o.use_hands=false end
        end
    end
    for i,v in ipairs(groups) do
        if v==g then table.remove(groups,i) break end
    end
    syncPawns()
end

-- A native flip that bypassed the pre-action hooks must also release the group.
releaseExposed=function(g)
    local cards=members(g)
    if not cards then return end
    for _,o in ipairs(cards) do
        if o.is_face_down or not publicTable(o) or o.held_by_color or o.spawning then return end
    end
    release(g)
    for _,o in ipairs(cards) do remember(o) end
end

local function turn(o,yaw)
    local r=o.getRotation()
    o.setRotation({x=r.x,y=yaw%360,z=r.z})
end

-- A Tomo pile is the original physical cards, locked in top-to-bottom order.
-- Only the top is interactive. No cloned preview or hidden name on the back.
local function item(o,up)
    return {guid=o.getGUID(),up=up,grid=o.use_grid,snap=o.use_snap_points,hands=o.use_hands}
end
local function exposed(p,m)
    return m.up or (m==p.cards[1] and p.reveal==m.guid)
end
local function stackPos(p,i)
    return {x=p.x,y=p.y+(#p.cards-i)*p.step,z=p.z}
end
local function stackValid(p,internal)
    if dealing and not internal then return false end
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
    if up then remember(o) end
end

local render,disclose,arm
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
    if #out==1 then
        loose(out[1],stackPos(q,1),out[1].up)
        local o=getObjectFromGUID(out[1].guid)
        if which=="top" then
            startMove(o,"deck",color)
            awaitPlacement(o,color)
        end
    else table.insert(piles,q) render(q) end
    render(p)
end

local function handSize(player)
    local n=0
    for index=1,player.getHandCount() do
        for _,o in ipairs(player.getHandObjects(index)) do
            if o.type=="Card" then n=n+1
            elseif o.type=="Deck" then n=n+o.getQuantity() end
        end
    end
    return n
end

-- Draw Hand is the only non-host action. Resolve the caller from the menu,
-- never from chat arguments. Confirm each arrival before drawing another.
local function drawHand(p,color)
    local player=Player[color]
    if not player or not player.seated or player.getHandCount()<1 then return end
    if dealing or not stackValid(p) then return printToColor("Mazo no disponible.",color) end
    local token={seat=player.steam_id}
    dealing=token
    local limit=math.max(0,5-handSize(player))
    local function finish(reason)
        if dealing~=token then return end
        dealing=nil
        if reason then printToColor(reason,color) end
    end
    local function step()
        if dealing~=token then return end
        if not player.seated or player.steam_id~=token.seat or player.getHandCount()<1 then return finish() end
        if limit<=0 or handSize(player)>=5 then return finish() end
        if #p.cards==0 then return finish("Mazo agotado.") end
        if not stackValid(p,true) then return finish("Revisa el mazo.") end
        local m=p.cards[1]
        local o=getObjectFromGUID(m.guid)
        if exposed(p,m) or not o.is_face_down or anchor(o) then
            return finish("La carta superior está visible. Robo detenido.")
        end
        limit=limit-1
        token.guid=m.guid
        table.remove(p.cards,1)
        stacked[m.guid]=nil
        eraseDisplay(o)
        o.clearContextMenu()
        o.interactable=true
        o.use_grid,o.use_snap_points,o.use_hands=m.grid,m.snap,true
        o.setLock(false)
        local ok=pcall(o.deal,1,color,1)
        render(p)
        local function confirm(left)
            if dealing~=token then return end
            if not player.seated or player.steam_id~=token.seat or player.getHandCount()<1 then return finish() end
            for _,held in ipairs(player.getHandObjects(1)) do
                if held==o then return step() end
            end
            if not ok or left==0 then return finish("Robo sin confirmar. Revisa la mesa.") end
            Wait.frames(function() confirm(left-1) end,3)
        end
        Wait.frames(function() confirm(60) end,3)
    end
    step()
end

render=function(p)
    if #p.cards==0 then
        for i,v in ipairs(piles) do if v==p then table.remove(piles,i) break end end
        return
    end
    local any=false
    for i,m in ipairs(p.cards) do
        local o=getObjectFromGUID(m.guid)
        revealed[m.guid]=nil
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
    option(byId.armar[3],function(color)
        if p.cards[1] and getObjectFromGUID(p.cards[1].guid)==top then arm(color,top) end
    end)
    top.addContextMenuItem("Draw Hand",function(color) drawHand(p,color) end)
    option("Barajar",function() shuffle(p) end)
    option("Extraer superior",function(c) extract(p,c,"top") end)
    option("Extraer fondo",function(c) extract(p,c,"bottom") end)
    if any then option("Extraer cartas boca arriba",function(c) extract(p,c,"visible") end) end
end

function tryObjectRandomize(o,color)
    local _,lane=linked(o)
    if lane=="up" then return false end
    local p=stacked[o.getGUID()]
    if not p then return true end
    if color and Player[color] and Player[color].host then shuffle(p) end
    return false
end

function onObjectRandomize(o,color)
    tops[o]=nil
    local p=stacked[o.getGUID()]
    if p and color and Player[color] and Player[color].host then shuffle(p) end
end

function onPlayerAction(player,action,targets)
    for _,o in ipairs(targets) do
        local g=pawnOwner(o)
        if g then return #targets==1 and controls(g,player.color) and (action==Player.Action.PickUp or action==Player.Action.Select) end
    end
    if action==Player.Action.PickUp then
        for _,o in ipairs(targets) do
            if o.type=="Deck" then observeDeck(o) else fromHand(o,player.color,#targets) end
        end
    end
    for _,o in ipairs(targets) do
        local guid=o.getGUID()
        local flip=action==Player.Action.FlipOver or action==Player.Action.FlipIncrementalLeft
            or action==Player.Action.FlipIncrementalRight
        local pair,lane=linked(o)
        if pair and (flip or (lane=="up" and (action==Player.Action.Randomize or action==Player.Action.Deal))) then return false end
        if flip and owner[guid] and o.is_face_down and player.host and #targets==1 then
            disclose(owner[guid],player.color)
            return false
        end
        if flip and (anchor(o) or (o.type=="Card" and identity(o.getGMNotes()) and
            not o.is_face_down and publicTable(o))) then return false end
        if stacked[guid] or owner[guid] then
            if action==Player.Action.Randomize and stacked[guid] and player.host then shuffle(stacked[guid]) end
            return action==Player.Action.Select
        end
    end
    return true
end

-- Native Deck objects retain their own order, draw, cut and shuffle mechanics.
-- Each lane may also have just one Card or be empty.
local function records(o)
    if o.type=="Card" then return {{guid=o.getGUID(),gm_notes=o.getGMNotes()}} end
    if o.type=="Deck" then return o.getObjects() end
    return {}
end

local function fits(p,o)
    local list=records(o)
    if #list==0 then return false end
    local used={}
    for _,m in ipairs(list) do
        if used[m.guid] then return false end
        if not p.members[m.guid] or p.members[m.guid]~=identity(m.gm_notes) then return false end
        used[m.guid]=true
    end
    return true
end

local function setLane(p,k,o)
    p[k]=o and o.getGUID() or nil
    if o then
        o.sticky=false
        o.use_hands=k=="down"
        o.interactable=true
        o.setLock(false)
    end
end

local function attach(p,id,guid,face,seen)
    if not claims[guid] and ink[face] and seen[face] then
        local tag=p.slots and p.slots[guid] and ("tomo/"..p.family.."/"..p.slots[guid]) or guid..":"..face
        ink[tag],ink[face]=ink[face],nil
    end
    p.members[guid],claims[guid]=face,id
end

local function ready(p)
    if p.failed or p.reset or loading or dealing then return false end
    local k=p==well and "up" or "down"
    if not p[k] then return p~=well or not next(well.members) end
    local o=getObjectFromGUID(p[k])
    if not o or not fits(p,o) or o.held_by_color or o.spawning or not publicTable(o)
        or o.is_face_down~=(k=="down") or not o.resting then return false end
    if p==well then
        local count=0
        for _ in pairs(well.members) do count=count+1 end
        if #records(o)~=count then return false end
    end
    return true
end

local function announceArm(color)
    printToAll(displayName(color)..": "..byId.armar[3])
end

-- Roll back cleanup using physical originals only. No cloned or deleted
-- cards. A changed container or missing identity requires manual recovery.
local function cleanupJournal(list)
    local entries,prior={},{}
    if well.up then
        for i,m in ipairs(records(getObjectFromGUID(well.up))) do prior[i]=m.guid end
    end
    for _,o in ipairs(list) do
        local guid=o.getGUID()
        assert(not entries[guid] and not well.members[guid])
        local a,r=o.getPosition(),o.getRotation()
        entries[guid]={pos={x=a.x,y=a.y,z=a.z},rot={x=r.x,y=r.y,z=r.z}}
    end
    return function()
        coroutine.yield()
        local base=well.up and getObjectFromGUID(well.up)
        local function check()
            assert(base and not base.held_by_color and publicTable(base) and not base.is_face_down and fits(well,base))
            local n=0
            for _,m in ipairs(records(base)) do
                if not entries[m.guid] then
                    n=n+1
                    assert(prior[n]==m.guid)
                end
            end
            assert(n==#prior)
        end
        for guid,item in pairs(entries) do
            local o=getObjectFromGUID(guid)
            if not o then
                check()
                local count=#records(base)
                assert(count>=2)
                o=assert(base.takeObject({guid=guid,smooth=false,position=item.pos,rotation=item.rot}))
                o.setLock(true)
                o.interactable=false
                if count==2 then base=base.remainder end
                coroutine.yield()
            end
            assert(o.type=="Card" and o.getGUID()==guid and not o.held_by_color and publicTable(o)
                and identity(o.getGMNotes())==well.members[guid])
            o.setRotation(item.rot)
            o.setPosition(item.pos)
            if o==base then base=nil end
        end
        if #prior>0 then check() assert(#records(base)==#prior) else assert(not base) end
        for guid in pairs(entries) do
            local o=assert(getObjectFromGUID(guid))
            assert(not o.is_face_down and publicTable(o) and not o.held_by_color)
            well.members[guid]=nil
            o.interactable=true
            o.setLock(false)
            remember(o)
        end
        setLane(well,"up",base)
    end
end

-- Move physical originals only. Validate each resulting Deck by its actual
-- top-to-bottom GUID list before adding another card. Never replay a failure.
local function routeCards(p,id,list,pos,color,migrating)
    local batch=well
    local rollback=not p and cleanupJournal(list)
    local stage="preparación"
    well.routing=true
    local dest={}
    loading=true
    local seen=inventory()
    for i,o in ipairs(list) do
        local guid=o.getGUID()
        local up=o.is_face_down==false
        if migrating then up=migrating.cards[i].up end
        local k=up and "up" or "down"
        local lane=up and well or p
        if not dest[k] then
            local base=lane[k] and getObjectFromGUID(lane[k])
            local ref=base or o
            local a=ref.getPosition()
            dest[k]={x=a.x,y=a.y-ref.getBoundsNormalized().size.y/2,z=a.z}
            if migrating and not base then
                dest[k]={x=pos.x+(up and 5 or 0),y=pos.y,z=pos.z}
            end
            if base then base.setLock(true) base.interactable=false end
        end
        if migrating or (not up and not claims[guid]) then attach(p,id,guid,identity(o.getGMNotes()),seen) end
        if up then well.members[guid]=identity(o.getGMNotes()) end
        revealed[guid],stacked[guid],origins[o],drops[guid]=nil,nil,nil,nil
        eraseDisplay(o)
        o.clearContextMenu()
        o.setLock(true)
        o.use_hands,o.interactable=false,false
    end
    local task=coroutine.create(function()
        if migrating then coroutine.yield() end
        for i=#list,1,-1 do
            local o=list[i]
            local k=o.is_face_down and "down" or "up"
            if migrating then assert((k=="up")==migrating.cards[i].up) end
            local lane=k=="up" and well or p
            local base=lane[k] and getObjectFromGUID(lane[k])
            local guid=o.getGUID()
            if base then
                stage="inserción"
                local before=records(base)
                local a=base.getPosition()
                o.setPosition({x=a.x,y=a.y+base.getBoundsNormalized().size.y+1,z=a.z})
                joining={base,o}
                if base.type=="Card" then
                    -- Group only this pair. Keep every other legacy card
                    -- locked and never leave the pair interactive.
                    stage="agrupar dos cartas"
                    local result=group({o,base})
                    if result and #result==1 and result[1].type=="Deck" then
                        result[1].setLock(true)
                        result[1].interactable=false
                    end
                else
                    stage="putObject"
                    base.putObject(o,0)
                end
                -- Keep only this exact pair authorized across deferred native callbacks.
                -- Card + Card may invalidate both old references. Never
                -- retry insertion or infer the new deck from its position.
                stage=#before==1 and "identificación del par" or "identificación del mazo"
                local deck,after
                local expected={[guid]=true}
                for _,m in ipairs(before) do expected[m.guid]=true end
                for attempt=1,20 do
                    coroutine.yield()
                    for _,candidate in ipairs(getObjects()) do
                        if candidate.type=="Deck" and not candidate.spawning and not candidate.held_by_color
                            and publicTable(candidate) then
                            local ref=candidate.getGUID()
                            if ref and ref~="" and getObjectFromGUID(ref)==candidate then
                                local items=records(candidate)
                                local exact=#items==#before+1
                                if exact then
                                    for _,m in ipairs(items) do
                                        if not expected[m.guid] then exact=false break end
                                    end
                                end
                                if exact and fits(lane,candidate) then
                                    assert(not deck)
                                    deck,after=candidate,items
                                end
                            end
                        end
                    end
                    if deck then break end
                end
                joining=nil
                assert(deck)
                lane[k]=deck.getGUID()
                stage="bloqueo"
                deck.setLock(true)
                deck.interactable=false
                stage="orientación"
                assert(deck.is_face_down==(k=="down"))
                stage="orden"
                assert(after[1].guid==guid)
                for j,m in ipairs(before) do assert(after[j+1].guid==m.guid) end
            else
                lane[k]=guid
            end
        end
        stage="posición"
        for k,a in pairs(dest) do
            local lane=k=="up" and well or p
            local o=assert(getObjectFromGUID(lane[k]))
            o.setPosition({x=a.x,y=a.y+o.getBoundsNormalized().size.y/2,z=a.z})
            setLane(lane,k,o)
        end
    end)
    local actor=displayName(color)
    local function step()
        if well~=batch or (p and arms[id]~=p) then return end
        local ok=coroutine.resume(task)
        if ok and coroutine.status(task)~="dead" then return Wait.frames(step,3) end
        joining=nil
        if not ok and rollback then
            task=coroutine.create(rollback)
            rollback=nil
            stage="recuperación tras "..stage
            return Wait.frames(step,3)
        end
        loading=false
        well.routing=nil
        if not ok then
            well.failed=true
            if p then p.failed=true end
            return printToColor("Operación interrumpida ("..stage.."). No guardes. Recupera la copia anterior.",color)
        end
        if not p and not rollback then
            return printToColor("Limpieza cancelada. Ofrendas restauradas ("..stage..").",color)
        end
        if migrating then printToAll(actor..": "..byId.armar[3]) end
    end
    step()
end

-- Template slots are immutable. Only the slot-to-physical-GUID map rotates.
local native = {
    [0]="KC","QC","JC","AC","10C","KD","QD","JD","AD","10D",
    "9C","8C","7C","6C","5C","9D","8D","7D","6D","5D",
    "4C","3C","2C","3D","2D","4D","5S","4S","3S","2S",
    "KH","QH","JH","AH","10H","KS","QS","JS","AS","10S",
    "9H","8H","7H","6H","5H","9S","8S","7S","6S","4H","3H","2H"
}
local questions={}
local function templateCard(card,id)
    assert(card and card.Name=="Card" and (card.LuaScript or "")=="" and (card.XmlUI or "")=="")
    assert(not card.CustomDeck or not next(card.CustomDeck))
    assert(not card.States or not next(card.States))
    local n=card.CardID
    assert(native[n]==id or ((n==52 or n==53) and (id=="JOKER_RED" or id=="JOKER_BLACK")))
    return n
end

local function registerTemplate(p,id,list,origin,source)
    local slots,template={},{}
    for i,o in ipairs(list) do
        local guid,face=o.guid,identity(o.gm_notes)
        assert(face and not slots[guid] and not claims[guid])
        local n=templateCard(o.data,face)
        slots[guid]=i
        template[i]={face=face,number=n}
    end
    p.home={x=origin.x,y=origin.y,z=origin.z}
    p.source,p.generation,p.slots,p.template=source,1,slots,template
    p.family=id.."/"..list[1].guid
end

local function validSlot(p,m)
    local slot=p.slots[m.guid]
    local spec=slot and p.template[slot]
    return spec and spec.face==identity(m.gm_notes) and p.members[m.guid]==spec.face
end

-- Any ambiguous physical ownership aborts before a group is released.
local function planReset(p,id,color)
    local shared
    assert(p.template and not p.failed and not dealing and not pen and not well.failed)
    local found,targets,signatures,groupsToRelease={}, {}, {p.family,tostring(p.generation)}, {}
    local hands={}
    for _,seat in ipairs(Player.getAvailableColors()) do
        for i=1,Player[seat].getHandCount() do
            for _,o in ipairs(Player[seat].getHandObjects(i)) do hands[o]=seat.."/"..i end
        end
    end
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" or o.type=="Deck" then
            local list=records(o)
            local mine,parts=0,{}
            for _,m in ipairs(list) do
                if m.guid and p.members[m.guid] then
                    assert(claims[m.guid]==id and validSlot(p,m) and not found[m.guid])
                    found[m.guid]=true
                    mine=mine+1
                    table.insert(parts,m.guid)
                end
            end
            if mine>0 then
                local common=o.getGUID()==well.up
                assert((mine==#list or common) and not o.spawning and not o.held_by_color and not stacked[o.getGUID()])
                assert((hands[o] and hands[o]:match("^([^/]+)")==color) or publicTable(o))
                if common then
                    assert(not well.failed and not o.is_face_down and publicTable(o) and o.resting and fits(well,o))
                    shared={}
                    for i,m in ipairs(list) do shared[i]=m.guid end
                    parts=shared
                end
                local data=o.getData()
                assert((data.LuaScript or "")=="" and (data.XmlUI or "")=="")
                assert(not data.AttachedObjects or not next(data.AttachedObjects))
                for i,m in ipairs(list) do
                    local card=o.type=="Deck" and data.ContainedObjects[i] or data
                    if p.members[m.guid] then
                        assert(card.GUID==m.guid and templateCard(card,p.members[m.guid])==p.template[p.slots[m.guid]].number)
                    end
                end
                local g=owner[o.getGUID()]
                if g then
                    assert(inspect(g))
                    for _,m in ipairs(g.items) do assert(found[m.guid] or p.slots[m.guid]) end
                    if g.pawn then assert(g.creator_id==id and pawnFor(g)) end
                    groupsToRelease[g]=true
                end
                local pos=o.getPosition()
                local r=o.getRotation()
                table.insert(signatures,table.concat({o.getGUID(),table.concat(parts,","),hands[o] or "table",
                    g and g.id or "-",g and g.pawn or "-",pos.x,pos.y,pos.z,r.x,r.y,r.z},"/"))
                if not common then table.insert(targets,o) end
            end
        end
    end
    local occupied={}
    for guid,i in pairs(p.slots) do
        assert(found[guid] and not occupied[i])
        occupied[i]=true
    end
    for i=1,#p.template do
        assert(occupied[i])
        local strokes=ink["tomo/"..p.family.."/"..i] or {}
        local revision={tostring(i)}
        for _,line in ipairs(strokes) do
            revision[#revision+1]="line"
            for _,point in ipairs(line) do
                revision[#revision+1]=tostring(point.x)..","..tostring(point.z)
            end
        end
        table.insert(signatures,table.concat(revision,"/"))
    end
    for guid in pairs(p.members) do assert(found[guid]) end
    table.sort(signatures)
    return {shared=shared,targets=targets,groups=groupsToRelease,signature=p.generation..":"..table.concat(signatures,";")}
end

local function cleanDeck(p)
    local transform={posX=0,posY=0,posZ=0,rotX=0,rotY=0,rotZ=180,scaleX=1,scaleY=1,scaleZ=1}
    local data={Name="Deck",DeckIDs={},ContainedObjects={},Locked=true,Transform=transform}
    for i,s in ipairs(p.template) do
        data.DeckIDs[i]=s.number
        local card={Name="Card",GMNotes="gway:poker:"..s.face,CardID=s.number,Transform=transform}
        templateCard(card,s.face)
        data.ContainedObjects[i]=card
    end
    return data
end

local function verifyStage(p,deck)
    assert(deck and deck.type=="Deck" and deck.is_face_down and publicTable(deck) and not deck.held_by_color)
    local list=records(deck)
    local data=deck.getData()
    local slots,members={},{}
    assert(#list==#p.template)
    for i,m in ipairs(list) do
        local spec=p.template[i]
        assert(type(m.guid)=="string" and #m.guid==6 and not claims[m.guid] and not slots[m.guid])
        assert(identity(m.gm_notes)==spec.face)
        local card=data.ContainedObjects[i]
        assert(card.GUID==m.guid and templateCard(card,spec.face)==spec.number)
        slots[m.guid],members[m.guid]=i,spec.face
    end
    return slots,members
end

-- Remove only confirmed generation GUIDs. A mixed Pozo never becomes a
-- wholesale destruction target. Check every survivor in original order.
local function retireFromWell(p,guids,current)
    local o=assert(getObjectFromGUID(well.up))
    local function check()
        assert(current() and publicTable(o) and not o.held_by_color and not o.is_face_down)
        local list=records(o)
        assert(#list==#guids)
        for i,m in ipairs(list) do
            assert(m.guid==guids[i] and identity(m.gm_notes)==well.members[m.guid])
        end
    end
    check()
    o.setLock(true)
    o.interactable=false
    for i=#guids,1,-1 do
        local guid=guids[i]
        if p.members[guid] then
            check()
            local card=o
            if #guids>1 then
                local pos=o.getPosition()
                card=assert(o.takeObject({guid=guid,smooth=false,position={x=pos.x,y=pos.y+3,z=pos.z},
                    rotation={x=0,y=0,z=0}}))
                card.setLock(true)
                card.interactable=false
                if #guids==2 then
                    o=assert(o.remainder)
                    well.up=o.getGUID()
                    o.setLock(true)
                    o.interactable=false
                end
                coroutine.yield()
            end
            assert(current() and card.type=="Card" and card.getGUID()==guid and not card.held_by_color)
            assert(p.members[guid]==identity(card.getGMNotes()))
            table.remove(guids,i)
            if #guids>0 then check() else well.up=nil end
            card.destruct()
            well.members[guid]=nil
        end
    end
    if #guids>0 then setLane(well,"up",o) end
end

local function requestReset(id,p,color)
    local function refuse()
        printToColor("Reinicio bloqueado. Revisa la copia y separa cartas ajenas o en movimiento.",color)
    end
    if p.reset then return printToColor("Reinicio interrumpido. Recupera la copia anterior.",color) end
    if loading then return refuse() end
    local ok,plan=pcall(planReset,p,id,color)
    if not ok then return refuse() end
    local token={}
    questions[id]=token
    local function current()
        return questions[id]==token and arms[id]==p and accountId(color)==id
    end
    local function abort()
        questions[id]=nil
        if accountId(color)==id then refuse() end
    end
    local function confirm(value,caller)
        if questions[id]~=token then return end
        if token.started then return end
        if caller~=color or value~="REINICIAR" or not current() or loading then
            questions[id]=nil
            return
        end
        token.started=true
        local valid,now=pcall(planReset,p,id,color)
        if not valid or now.signature~=plan.signature then return abort() end
        local pos
        for _,offset in ipairs({5,-5}) do
            local clear=true
            for _,o in ipairs(getObjects()) do
                local a=o.getPosition()
                if math.abs(a.x-p.home.x-offset)<2.5 and math.abs(a.z-p.home.z)<3.5 then clear=false end
            end
            if clear then pos={x=p.home.x+offset,y=p.home.y+2,z=p.home.z} break end
        end
        if not pos then return abort() end
        local function staged(deck)
            if token.done or arms[id]~=p then return end
            token.done=true
            local released=false
            local work=coroutine.create(function()
                deck.interactable=false
                deck.setLock(true)
                assert(current() and not p.reset.retiring and not deck.held_by_color)
                local slots,members=verifyStage(p,deck)
                local final=planReset(p,id,color)
                assert(final.signature==plan.signature)
                -- Journal before retirement. A partial commit cannot start another
                -- generation. Recover from the last clean save if engine calls fail.
                p.reset.staged,p.reset.retiring=deck.getGUID(),true
                for g in pairs(final.groups) do released=true release(g) end
                for _,o in ipairs(final.targets) do
                    assert(getObjectFromGUID(o.getGUID())==o)
                    o.destruct()
                    released=true
                end
                if final.shared then
                    released=true
                    retireFromWell(p,final.shared,current)
                end
                assert(current())
                for guid in pairs(p.members) do claims[guid],revealed[guid]=nil,nil end
                for guid in pairs(members) do claims[guid]=id end
                p.members,p.slots,p.generation=members,slots,p.generation+1
                setLane(p,"down",deck)
                p.reset=nil
            end)
            local function advance()
                if arms[id]~=p then return end
                local success=coroutine.resume(work)
                if success and coroutine.status(work)~="dead" then return Wait.frames(advance,3) end
                if not success and not released and deck and not deck.isDestroyed() then
                    local intact,check=pcall(planReset,p,id,color)
                    if not p.reset.retiring or (intact and check.signature==plan.signature) then
                        if pcall(deck.destruct) then p.reset=nil end
                    end
                end
                loading=false
                questions[id]=nil
                if not success and p.reset then
                    return printToColor("Reinicio interrumpido. No guardes. Recupera la copia anterior.",color)
                end
                if not success then return refuse() end
                announceArm(color)
            end
            advance()
        end
        loading=true
        p.reset={generation=p.generation+1}
        local spawned,deck=pcall(function()
            return spawnObjectData({data=cleanDeck(p),position=pos,rotation={x=0,y=0,z=180},
                sound=false,callback_function=staged})
        end)
        if not token.done and (not spawned or not deck) then
            token.done=true
            p.reset=nil
            loading=false
            abort()
        elseif not token.done then
            p.reset.staged=deck.getGUID()
            deck.interactable=false
            deck.setLock(true)
        end
    end
    Player[color].showInputDialog("Reiniciar tu mazo retirará todas sus cartas, incluidas mano, Amarres y submazos. Se conservan las marcas. Guarda una copia antes. Escribe REINICIAR para confirmar o deja vacío para cancelar.","",confirm)
end

arm=function(color,legacyTop)
    local id=accountId(color)
    local function stop(msg) printToColor(msg,color) end
    if not id then return stop("Ocupa un asiento con identidad de Steam.") end
    if legacyTop and (arms[id] or not stacked[legacyTop.getGUID()]) then return stop("Revisa la pila anterior.") end
    if arms[id] then return requestReset(id,arms[id],color) end
    if loading or dealing then return stop("Espera a que termine la operación.") end
    local selection=legacyTop and {legacyTop} or Player[color].getSelectedObjects()
    local deck=selection[1]
    if #selection~=1 or not deck or linked(deck) or not publicTable(deck) or deck.held_by_color then
        return stop("Selecciona solo tu mazo adoptado.")
    end
    local p={members={}}
    local old=stacked[deck.getGUID()]
    if old then
        if not ready(well) then return stop("Revisa el Pozo.") end
        if old.reveal then return stop("Extrae la carta revelada antes de convertir.") end
        if not stackValid(old) then return stop("Revisa la pila anterior.") end
        local list={}
        for _,m in ipairs(old.cards) do
            if claims[m.guid] then return stop("Pila ya registrada.") end
            table.insert(list,getObjectFromGUID(m.guid))
        end
        local source={}
        for i,o in ipairs(list) do
            source[i]={guid=o.getGUID(),gm_notes=o.getGMNotes(),data=o.getData()}
        end
        if not pcall(registerTemplate,p,id,source,old,"legacy") then return stop("Plantilla no válida.") end
        arms[id]=p
        for i,q in ipairs(piles) do if q==old then table.remove(piles,i) break end end
        for i,m in ipairs(old.cards) do
            local o=list[i]
            o.use_grid,o.use_snap_points=m.grid,m.snap
            o.setRotation({x=0,y=0,z=m.up and 0 or 180})
        end
        return routeCards(p,id,list,{x=old.x,y=old.y-old.step/2,z=old.z},color,old)
    end
    if deck.type~="Deck" or not deck.resting or not deck.is_face_down then
        return stop("Selecciona un mazo adoptado boca abajo.")
    end
    local cards=records(deck)
    if #cards<2 or #cards>54 then return stop("Mazo no válido.") end
    local guids={}
    for _,m in ipairs(cards) do
        local face=identity(m.gm_notes)
        if not face or type(m.guid)~="string" or #m.guid~=6 or guids[m.guid] or claims[m.guid] then
            return stop("Revisa la adopción y las identidades del mazo.")
        end
        guids[m.guid]=true
    end
    local data=deck.getData()
    if data.Name~="Deck" or type(data.ContainedObjects)~="table" then return stop("Mazo no estándar.") end
    for i,m in ipairs(cards) do
        m.data=data.ContainedObjects[i]
        if not m.data or m.data.GUID~=m.guid then return stop("Identidad no verificable.") end
    end
    if not pcall(registerTemplate,p,id,cards,deck.getPosition(),"adopted") then return stop("Plantilla no válida.") end
    local seen=inventory()
    arms[id]=p
    for _,m in ipairs(cards) do attach(p,id,m.guid,identity(m.gm_notes),seen) end
    setLane(p,"down",deck)
    announceArm(color)
end

-- One public Pozo. Keep ownership in claims, independent of this container.
local function cleanTable(color)
    if not Player[color].host or not ready(well) then return end
    local list,seen={},inventory()
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and not o.is_face_down and o.resting and not o.held_by_color
            and not o.spawning and not o.getLock() and not linked(o) and publicTable(o) then
            local guid=o.getGUID()
            local p=arms[claims[guid]]
            if not owner[guid] and not stacked[guid] and not drops[guid] and not origins[o]
                and key(o) and seen[key(o)]==o and (not p or validSlot(p,records(o)[1])) then
                list[#list+1]=o
            end
        end
    end
    if #list>0 then routeCards(nil,nil,list,nil,color,false) end
end

local function returnNative(p,id,move,color)
    if not ready(p) or not ready(well) or not Player[color].host then return end
    local list,used={},{}
    if move.single then
        local o=getObjectFromGUID(move.single)
        if not o or o.type~="Card" or linked(o) or owner[move.single] or stacked[move.single]
            or o.getLock() or o.is_face_down or not publicTable(o) or not o.resting then return end
        list[1]=o
    else
        local s=inspect(move.group)
        if not s or #(move.order or "")~=#s.cards then return printToColor("Revisa el orden.",color) end
        for digit in move.order:gmatch(".") do
            local o=s.cards[tonumber(digit)]
            if not o or used[o] then return printToColor("Orden no válido.",color) end
            used[o]=true
            table.insert(list,o)
        end
    end
    local seen=inventory()
    for _,o in ipairs(list) do
        local guid=o.getGUID()
        if (o.is_face_down and (p==well or (claims[guid] or accountId(color))~=id))
            or not key(o) or seen[key(o)]~=o then
            return printToColor("Material ajeno o ambiguo.",color)
        end
    end
    if move.group then release(move.group) end
    routeCards(p,id,list,nil,color,false)
end

dragReturn=function(color,start)
    if not Player[color].host or loading then return end
    local o=Player[color].getHoverObject()
    if start then
        local g=o and owner[o.getGUID()]
        if g and pending and pending.returning and pending.group==g and pending.order and pending.color==color then
            pending.drag=true
            pending.seat=accountId(color)
        end
    elseif pending and pending.drag and pending.color==color then
        local move=pending
        pending=nil
        local p,lane,id=linked(o)
        if p and lane=="down" and id==move.seat and id==accountId(color) then
            returnNative(p,id,move,color)
        end
    end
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

disclose=function(g,color)
    local s,err=inspect(g)
    if not s then return printToColor(err,color) end
    release(g)
    for _,o in ipairs(s.cards) do
        if o.is_face_down then o.setRotation({x=0,y=o.getRotation().y,z=0}) end
        remember(o)
    end
    printToColor("Misterio revelado. Todos los Materiales son Ofrendas.",color)
end

local function bind(g,i,o)
    local guid=g.items[i].guid
    owner[guid]=g
    if not o.is_face_down then remember(o) end
    o.setLock(true)
    o.use_grid,o.use_snap_points,o.use_hands=false,false,false
    installMenu(g,i,o,nil)
end

installMenu=function(g,i,o,current)
    local guid=g.items[i].guid
    o.clearContextMenu()
    local function action(label,fn)
        o.addContextMenuItem(label,function(color)
            if not Player[color].host or owner[guid]~=g then return end
            pending=nil
            local state,err=inspect(g)
            if not state then return printToColor(err,color) end
            fn(state,color)
        end)
    end
    action("Nombrar Amarre",function(_,color) nameGroup(g,color) end)
    action("Consultar Poder",function(s,color) printToColor(s.text,color) end)
    if current and not current.fully_crossed and sameAngle(o.getRotation().y,g.yaw) then
        action(byId.cruzar[3],function(s,color)
            if not sameAngle(o.getRotation().y,g.yaw) then return printToColor("Ya está cruzada.",color) end
            if s.aligned==1 then return printToColor("Debe quedar una carta alineada.",color) end
            turn(o,g.yaw+90)
            labelGroup(g)
        end)
    end
    if current and current.crossed then
        action(byId.alinear[3],function(s)
            for _,card in ipairs(s.cards) do turn(card,g.yaw) end
            labelGroup(g)
        end)
    end
    action("Mover amarre",function(_,color)
        pending={group=g,index=i,color=color}
        printToColor("Señala con Tab el destino vacío de esta carta. !cancelar para cancelar.",color)
    end)
    action("Devolver amarre",function(s,color)
        pending={returning=true,group=g,color=color}
        printToColor(s.text.."\nNumera los Materiales de izquierda a derecha en esa lista. Escribe !orden 21 (ejemplo) de arriba abajo y señala el mazo con Tab.",color)
    end)
    if o.is_face_down then
        action("Devolver Misterio a la mano",function(s,color)
            local host=Player[color]
            if host.getHandCount()<1 then return printToColor("Falta una mano del anfitrión.",color) end
            local target=host.getHandTransform(1).position
            release(g)
            for _,card in ipairs(s.cards) do
                if card~=o then remember(card) end
            end
            eraseDisplay(o)
            o.use_hands=true
            o.setPosition(target)
            printToColor("Amarre disuelto. Los Materiales visibles son Ofrendas.",color)
        end)
        action("Revelar Misterio",function(_,color) disclose(g,color) end)
    end
    o.addContextMenuItem("Liberar Amarre inválido",function(color)
        if not Player[color].host or owner[guid]~=g or inspect(g) then return end
        release(g)
    end)
end

function onPlayerPing(player,position,object)
    if not pending or not player.host or player.color~=pending.color then return end
    local move=pending
    pending=nil
    if move.returning or move.single then
        local pair,_,id=linked(object)
        if pair then return returnNative(pair,id,move,player.color) end
        local p=object and stacked[object.getGUID()]
        if not p or not stackValid(p) then return printToColor("Señala un mazo del Tomo.",player.color) end
        if move.single then
            local o=getObjectFromGUID(move.single)
            if not o or o.type~="Card" or owner[move.single] or stacked[move.single] or o.spawning
                or (o.is_face_down and anchor(o))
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
    labelGroup(move.group)
    syncPawns()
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

function onPlayerChangeColor() origins={} pending=nil questions={} refreshSeats() end

function tryObjectEnterContainer(container,object)
    if joining and ((container==joining[1] and object==joining[2]) or
        (container==joining[2] and object==joining[1])) then return true end
    if linked(container) or linked(object) then return false end
    if pawnOwner(object) then return false end
    if anchor(object) or anchor(container) then return false end
    if stacked[container.getGUID()] or stacked[object.getGUID()] then return false end
    if owner[container.getGUID()] or owner[object.getGUID()] then return false end
    eraseDisplay(object)
    -- Allow loose adopted cards to touch before the host creates a group.
    if container.type=="Card" and object.type=="Card" and
        identity(container.getGMNotes()) and identity(object.getGMNotes()) then return false end
    return true
end

function tryObjectRotate(object,spin,flip,color,oldSpin,oldFlip)
    if linked(object) and flip and flip~=oldFlip then return false end
    local g=owner[object.getGUID()]
    if g and object.is_face_down and flip==0 and color and Player[color].host then disclose(g,color) end
    if flip and flip~=oldFlip and (anchor(object) or (object.type=="Card" and identity(object.getGMNotes()) and not object.is_face_down and publicTable(object))) then return false end
    if stacked[object.getGUID()] or owner[object.getGUID()] then return false end
    eraseDisplay(object)
    return true
end

local function create(color,cards)
    if not Player[color].host then return end
    pending=nil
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
    serial=serial+1
    g.id="amarre-"..serial
    table.insert(groups,g)
    for i,o in ipairs(cards) do
        bind(g,i,o)
        if not sameAngle(o.getRotation().y,g.yaw) then turn(o,g.yaw) end
    end
    labelGroup(g)
    syncPawns()
    makePawn(g,color)
    pcall(transition,g,true)
    printToColor(kind(g).." · Materiales "..#cards.." · "..s.text,color)
end

-- Only the host dropping a face-down Ofrenda can start an Amarre.
-- Walk the complete component before changing locks or menus.
local function form(color,root)
    if not Player[color].host or not root.is_face_down or not publicTable(root) then return end
    local all,boxes={},{}
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and not linked(o) and identity(o.getGMNotes()) and publicTable(o) then
            table.insert(all,o)
            boxes[o]=footprint(o)
        end
    end
    if not boxes[root] then return end
    local cards,seen={root},{[root]=true}
    for _,a in ipairs(cards) do
        for _,o in ipairs(all) do
            if not seen[o] and touching(boxes[a],boxes[o]) then
                if owner[o.getGUID()] or stacked[o.getGUID()] then
                    return printToColor("Contacto con otro Amarre o mazo. Separa las cartas.",color)
                end
                if o.is_face_down then return printToColor("Se requiere exactamente un Misterio.",color) end
                if #cards==5 then return printToColor("Más de cinco Materiales. Separa las Ofrendas.",color) end
                seen[o]=true
                table.insert(cards,o)
            end
        end
    end
    if #cards<2 then return printToColor("Ofrenda sin contacto.",color) end
    create(color,cards)
end

function onObjectDrop(color,o)
    local mask=pawnOwner(o)
    if mask then return pointPawn(mask,o,color) end
    if linked(o) then return end
    if loading or not color or not Player[color] or (not Player[color].host and not origins[o]) or o.type~="Card" or
        not identity(o.getGMNotes()) then return end
    local guid=o.getGUID()
    if owner[guid] or stacked[guid] or (dealing and dealing.guid==guid) or (origins[o] and origins[o].scripted) then return end
    local token={}
    drops[guid]=token
    local function settle(n)
        if drops[guid]~=token then return end
        if getObjectFromGUID(guid)~=o or o.held_by_color or owner[guid]
            or stacked[guid] or loading then drops[guid],origins[o]=nil,nil return end
        if not o.resting or o.spawning then
            if n>0 then return Wait.frames(function() settle(n-1) end,2) end
            drops[guid],origins[o]=nil,nil
            return printToColor("La carta no se estabilizó.",color)
        end
        drops[guid]=nil
        if not publicTable(o) or o.getLock() then
            if not o.getLock() then finishTransfer(o,color) end
            origins[o]=nil
            return reconcile(o)
        end
        if origins[o] and origins[o].enteredHand then origins[o]=nil end
        if not Player[color].host then return completedOffering(o,color) end
        if anchor(o) or not o.is_face_down then
            reconcile(o)
            return completedOffering(o,color)
        end
        form(color,o)
        local group=owner[guid]
        if group then
            local move=origins[o]
            origins[o]=nil
            if move and move.source=="deck" and move.color==color and o.is_face_down and move.prior then
                for _,m in ipairs(group.items) do
                    if move.prior[m.guid] then
                        announce(move,"amarre",o)
                        break
                    end
                end
            end
            return
        end
        if not owner[guid] and o.is_face_down and publicTable(o) then
            o.setRotation({x=0,y=o.getRotation().y,z=0})
            remember(o)
            printToColor("La carta colocada se revela como Ofrenda.",color)
            if origins[o] then return awaitPlacement(o,color) end
        end
        completedOffering(o,color)
    end
    Wait.frames(function() settle(90) end,2)
end

-- Public Lua projection only. Do not return object handles or raw card IDs.
function tomoSnapshot()
    local snapshot={groups={},loading=loading}
    if not loading then
        for _,g in ipairs(groups) do
            local s=inspect(g)
            if s then
                table.insert(snapshot.groups,{id=g.id,name=g.name,kind=kind(g),
                    size=#s.cards,aligned=s.aligned,power=s.power,display=s.display,
                    active=s.active,crossed=s.crossed,fully_crossed=s.fully_crossed})
            end
        end
    end
    return snapshot
end

local function status(color)
    if not Player[color].host then return end
    if loading then return printToColor("Preparando mazo.",color) end
    local material,lines={},{}
    for _,g in ipairs(groups) do
        local s=inspect(g)
        if s then
            for _,o in ipairs(s.cards) do material[o]=true end
            local state=s.fully_crossed and "Activo · Totalmente Cruzado"
                or (s.crossed and "Activo · Cruzado" or "Pasivo")
            table.insert(lines,kind(g)..(g.name and " · "..g.name or "").." · "..state..
                " · Materiales "..#s.cards.." · "..s.text)
        end
    end
    local seen,out=inventory(),0
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and not material[o] then
            local id,label=identity(o.getGMNotes())
            if id then
                if linked(o) or stacked[o.getGUID()] or not publicTable(o) or o.held_by_color or o.spawning then
                    out=out+1
                elseif o.is_face_down or seen[key(o)]~=o then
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
    return JSON.encode({version=1,notebook=grants,well=well,arms=arms,serial=serial,groups=groups,ink=ink,piles=piles,revealed=revealed,characters=characters})
end

local function validSave(data)
    if type(data)~="table" or data.version~=1 or type(data.groups)~="table" then return false end
    local seen,ids={},{}
    for _,g in ipairs(data.groups) do
        if type(g)~="table" or type(g.items)~="table" or #g.items<2 or #g.items>5
            or type(g.yaw)~="number" then return false end
        if g.id~=nil then
            local n=type(g.id)=="string" and tonumber(g.id:match("^amarre%-(%d+)$"))
            if not n or ids[g.id] or type(data.serial)~="number" or n>data.serial then return false end
            ids[g.id]=true
        end
        if g.target_id and (type(g.target_id)~="string" or g.target_id==g.id
            or (g.target_type~="Ofrenda" and g.target_type~="Amarre")) then return false end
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
    grants={}
    for page,title in ipairs(pages) do
        addContextMenuItem("Tomo · "..title,function(color) readPage(color,page) end)
    end
    addContextMenuItem("Administrar Tomo",managePages)
    refreshSeats()
    questions={}
    well={members={}}
    arms,claims,joining={},{},nil
    groups,owner,pending={},{},nil
    serial=0
    ink,shown,pen,ticks={},{},nil,0
    piles,stacked,loading={},{},false
    drops,origins,characters,tops={},{},{},{}
    revealed,dealing={},nil
    for _,o in ipairs(getObjects()) do
        if o.type=="Block" and o.getGMNotes()==fxTag then o.destruct() end
    end
    addContextMenuItem("Nombre del personaje",nameCharacter)
    addContextMenuItem("Estado del Tomo",status)
    addContextMenuItem(byId.armar[3],function(color) arm(color) end)
    addContextMenuItem(byId.limpiar[3],cleanTable)
    addContextMenuItem("Insertar Ofrenda",returnOne)
    if not saved or saved=="" then return end
    local ok,data=pcall(JSON.decode,saved)
    if not ok or not validSave(data) then return end
    restoreGrants(data.notebook)
    if type(data.well)=="table" and type(data.well.members)=="table" then well=data.well end
    if well.routing then well.failed=true printToAll("Operación incompleta. Recupera la copia anterior.") end
    if type(data.arms)=="table" then
        for id,p in pairs(data.arms) do
            if type(p)=="table" and type(p.members)=="table" then
                arms[id]=p
                for guid in pairs(p.members) do claims[guid]=id end
                if p.up then
                    if well.up then well.failed=true
                    else
                        well.up=p.up
                        local old=getObjectFromGUID(p.up)
                        if old then for _,m in ipairs(records(old)) do well.members[m.guid]=p.members[m.guid] end end
                    end
                    p.up=nil
                end
                for _,k in ipairs({"down"}) do
                    local o=type(p[k])=="string" and getObjectFromGUID(p[k])
                    if p[k] and (not o or not fits(p,o)) then p[k]=nil end
                end
            end
        end
    end
    if type(data.characters)=="table" then
        for id,name in pairs(data.characters) do characters[id]=plainName(name) end
    end
    if type(data.revealed)=="table" then revealed=data.revealed end
    if type(data.ink)=="table" then ink=data.ink end
    serial=type(data.serial)=="number" and data.serial or 0
    for _,g in ipairs(data.groups) do
        if not g.id then serial=serial+1 g.id="amarre-"..serial end
        if #g.items==3 then g.origin_mask_id=g.id end
        table.insert(groups,g)
        for i,m in ipairs(g.items) do
            local o=getObjectFromGUID(m.guid)
            if o and o.type=="Card" and identity(o.getGMNotes()) then bind(g,i,o) end
        end
        g.name=plainName(g.name,true)
        labelGroup(g,30)
    end
    restorePiles(data.piles)
    syncPawns()
    restoreInk()
    for guid in pairs(revealed) do
        local o=getObjectFromGUID(guid)
        if o and not stacked[guid] then reconcile(o) end
    end
end
