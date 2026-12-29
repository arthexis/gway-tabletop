OPERATIONS_TEST=true
local function exercise(size)
    local f=dofile("tests/poker.lua")
    local scene,menu=f.scene,f.menu
    local uid=0
    local function prepare(o)
        uid=uid+1
        local guid=string.format("%06x",uid)
        o.getGUID=function() return guid end
        o.is_face_down=true
        o.resting=true
        o.getZones=function() return {} end
        o.getLock=o.getLock or function() return false end
        o.pos={x=0,y=1,z=0}
        o.getPosition=function() return o.pos end
        o.setRotation=function(v) o.is_face_down=v[3]==180 end
        o.setPosition=function(v) o.owner=nil o.pos={x=v[1],y=v[2],z=v[3]} end
        o.flip=function() o.is_face_down=not o.is_face_down end
        return o
    end
    for _,c in ipairs({"White","Blue"}) do
        Player[c].getHandCount=function() return 1 end
        Player[c].getHandObjects=function()
            local hand={}
            for _,o in ipairs(scene) do if o.owner==c then table.insert(hand,o) end end
            return hand
        end
    end
    Player.getAvailableColors=function() return {"White","Blue"} end
    local d=prepare(f.deck)
    onLoad("")
    if size==52 then
        menu["Poker: 52 cards"]("White")
        f.drain()
        prepare(scene[2])
        prepare(scene[3])
    end
    local deals=0
    function d.deal(n,color)
        deals=deals+1
        Wait.frames(function()
            for i=1,n do
                local card=prepare(f.loose(table.remove(d.ids,1)))
                card.owner=color
            end
        end,1)
    end
    function d.shuffle() table.insert(d.ids,table.remove(d.ids,1)) end
    function d.takeObject(args)
        local card=prepare(f.loose(table.remove(d.ids,1)))
        card.setPosition(args.position)
    end
    function d.cut(n)
        local cut={}
        for i=1,n do table.insert(cut,table.remove(d.ids,1)) end
        prepare(f.pile(cut))
    end
    local put=d.putObject
    function d.putObject(o)
        if o.type=="Card" then return put(o) end
        for _,id in ipairs(o.ids) do table.insert(d.ids,id) end
        for i,v in ipairs(scene) do if v==o then table.remove(scene,i) break end end
    end

    local replies={}
    function sendExternalMessage(r) table.insert(replies,r) end
    local seq,rev=0,nil
    local function packet(action,p)
        seq=seq+1
        p=p or {}
        p.action,p.request_id,p.protocol=action,string.format("%032x",seq),"gway-tabletop/1"
        return p
    end
    local function send(q,err)
        onExternalMessage(q)
        f.drain()
        assert(#replies==1,q.action)
        local r=table.remove(replies)
        assert(r.request_id==q.request_id and r.action==q.action)
        assert(r.error==err,q.action.." got "..tostring(r.error).." expected "..tostring(err))
        if not err then
            assert(r.revision and r.result)
            rev=r.revision
        end
        return r.result
    end
    local function snapshot()
        local s=send(packet("snapshot"))
        assert(s.active==size and s.reserve==54-size)
        return s
    end
    menu["Poker: toggle local bridge"]("Blue")
    send(packet("snapshot"),"disabled")
    menu["Poker: toggle local bridge"]("White")
    local guid=d.getGUID()
    assert(snapshot().decks[guid]==size)
    assert(send(packet("list")).decks[guid]==size)
    local info=send(packet("inspect",{deck=guid}))
    assert(info.count==size and not info.order)
    send(packet("order",{deck=guid}),"order_disabled")
    menu["Poker: view referee"]("Blue")
    send(packet("order",{deck=guid}),"order_disabled")
    menu["Poker: view referee"]("White")
    assert(#send(packet("order",{deck=guid})).order==size)
    assert(not send(packet("inspect",{deck=guid})).order)
    send(packet("diagnostics"),"forbidden")
    menu["Poker: view developer"]("White")
    assert(send(packet("diagnostics")).active==size)
    menu["Poker: view player"]("White")
    local original=rev
    d.shuffle()
    onObjectRandomize(d,"White")
    f.drain()
    local page=send(packet("events"))
    assert(#page.entries==2 and page.entries[2].kind=="randomize" and rev~=original)
    for i=1,35 do
        d.pos.x=i
        onObjectDrop("White",d)
        f.drain()
    end
    page=send(packet("events"))
    assert(page.truncated and #page.entries==32)
    for _,e in ipairs(page.entries) do
        for k in pairs(e) do assert(k=="seq" or k=="kind") end
    end
    menu["Poker: resync"]("White")
    f.drain()
    assert(send(packet("events")).entries[32].kind=="sync")
    send(packet("hand",{player="Blue"}),"forbidden")
    send(packet("shuffle",{deck=guid,revision=rev,code="x"}),"invalid_arguments")
    d.shuffle()
    send(packet("shuffle",{deck=guid,revision=rev}),"stale_revision")
    snapshot()
    send(packet("shuffle",{deck=guid,revision=rev}))
    local deal=packet("deal",{deck=guid,count=2,player="White",revision=rev})
    onExternalMessage(deal)
    assert(#replies==0)
    onExternalMessage(deal)
    assert(table.remove(replies).error=="busy")
    f.drain()
    local receipt=table.remove(replies)
    assert(receipt.result.verified)
    send(deal)
    assert(deals==1 and rev==receipt.revision)
    deal.count=3
    send(deal,"request_conflict")
    assert(snapshot().hands.White==2)
    assert(send(packet("hand",{player="White"})).count==2)
    send(packet("deal",{deck=guid,count=1,player="Blue",revision=rev}))
    assert(snapshot().hands.Blue==1)
    send(packet("hand",{player="Blue"}),"forbidden")
    menu["Poker: view referee"]("White")
    assert(send(packet("hand",{player="Blue"})).count==1)
    menu["Poker: view player"]("White")
    send(packet("draw",{deck=guid,x=-6,z=1,revision=rev}))
    local card,face=next(snapshot().cards)
    assert(face=="hidden")
    send(packet("flip",{card=card,revision=rev}))
    local nextCard,up=next(snapshot().cards)
    assert(nextCard~=card and up~="hidden")
    send(packet("flip",{card=card,revision=rev}),"unknown_target")
    local loose=scene[#scene]
    loose.getZones=function() return {{type="Fog"}} end
    card,face=next(snapshot().cards)
    assert(face=="hidden" and card~=loose.getGUID())
    loose.getZones=function() return {} end
    card=next(snapshot().cards)
    send(packet("move",{card=card,x=-8,z=2,revision=rev}))
    send(packet("cut",{deck=guid,count=1,revision=rev}),"invalid_count")
    snapshot()
    send(packet("cut",{deck=guid,count=5,revision=rev}))
    assert(snapshot().decks[guid]==size-9)
    send(packet("collect",{revision=rev}))
    assert(snapshot().decks[guid]==size)
    assert(#scene==1+54-size)
    local announcement
    function printToAll(msg) announcement=msg end
    local function begin()
        menu["Poker: play ChatGPT"]("White")
        f.drain()
        local result=send(packet("poker"))
        assert(result.phase=="human" and not result.human and not result.assistant)
        assert(#d.ids==size-10)
        menu["Poker: view referee"]("White")
        send(packet("hand",{player="White"}),"forbidden")
        send(packet("order",{deck=guid}),"forbidden")
        send(packet("snapshot"),"forbidden")
        send(packet("collect",{revision=rev}),"forbidden")
    end
    local function collect()
        menu["Poker: collect or abort"]("White")
        f.drain()
        assert(send(packet("poker")).phase=="idle")
        assert(#d.ids==size and #scene==1+54-size)
    end
    begin()
    onChat("!draw 13",{color="Blue"})
    onChat("!draw 11",{color="White"})
    assert(send(packet("poker")).phase=="human")
    assert(onChat("!draw 13",{color="White"})==false)
    f.drain()
    local bot=send(packet("poker"))
    assert(bot.phase=="assistant" and #bot.assistant==5 and not bot.human)
    assert(#d.ids==size-12)
    send(packet("exchange",{revision=rev,slots="52"}),"invalid_arguments")
    local choice=packet("exchange",{revision=rev,slots="125"})
    send(choice)
    send(choice)
    assert(#d.ids==size-15 and announcement)
    local final=send(packet("poker"))
    assert(final.phase=="showdown" and #final.human==5 and #final.assistant==5 and final.winner)
    send(packet("exchange",{revision=rev,slots="keep"}),"check_table")
    collect()
    begin()
    onChat("!draw keep",{color="White"})
    assert(send(packet("poker")).phase=="assistant")
    send(packet("exchange",{revision=rev,slots="keep"}))
    assert(send(packet("poker")).phase=="showdown" and #d.ids==size-10)
    collect()
    begin()
    onChat("!draw 12345",{color="White"})
    f.drain()
    assert(send(packet("poker")).phase=="assistant")
    send(packet("exchange",{revision=rev,slots="12345"}))
    assert(send(packet("poker")).phase=="showdown" and #d.ids==size-20)
    collect()
    begin()
    d.shuffle()
    send(packet("poker"),"check_table")
    onLoad(onSave())
    menu["Poker: toggle local bridge"]("White")
    send(packet("hand",{player="White"}),"forbidden")
    collect()
    d.shuffle=function() end
    local stall=packet("shuffle",{deck=guid,revision=rev})
    onExternalMessage(stall)
    for i=1,4 do table.remove(f.frames,1)() end
    assert(#replies==0)
    -- Expire the timer before draining the queued verification callback.
    f.expire()
    f.drain()
    assert(table.remove(replies).error=="timeout_check_table")
    send(stall,"timeout_check_table")
    local before=rev
    onObjectDrop("White",d)
    onLoad(onSave())
    f.drain()
    send(packet("snapshot"),"disabled")
    menu["Poker: toggle local bridge"]("White")
    assert(#send(packet("events")).entries==1)
    send(packet("shuffle",{deck=guid,revision=before}),"stale_revision")
    local original=Player.White.steam_id
    Player.White.steam_id="999999"
    send(packet("snapshot"),"disabled")
    Player.White.steam_id=original
    Player.White.host=false
    onPlayerChangeColor()
    Player.White.host=true
    send(packet("snapshot"),"disabled")
end
exercise(52)
exercise(54)
print("Poker operations passed")
