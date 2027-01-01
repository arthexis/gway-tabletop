local C,fixture,cardids,labels=dofile(arg[2])
local bind,check
if fixture then
    bind,check=assert(loadfile('parity.lua'))(C,fixture)
end
local refill=arg[3]=='refill'
local repro=arg[3]=='case450' or refill
local soloMode=arg[3]=='solo' or repro
local edge=not soloMode and arg[3]
if edge then
    for _,c in ipairs(C) do
        c.resistance=1
        c.power=edge=='empty' and 0 or 1
        c.effects={{ev='end',act='power',n=1,scope='self',target='self',when='always'}}
    end
end
local index=0
local function clone(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=clone(v) end
    return out
end
JSON={encode=clone,decode=function(x)
    if type(x)=='table' then return clone(x) end
    index=index+1
    if index==1 then return C end
    if cardids then return index==2 and cardids or labels end
    if index==2 then local ids={};for k=1,108 do ids[k]=k end;return ids end
    local fake={}
    for k=1,108 do fake[tostring(k)]='Lab · '..string.rep('a',121) end
    return fake
end}
local file=assert(io.open('official_v6_1.txt','r'))
local old=file:read('*a'):gsub('%s+$','')
file:close()
local title='Masters V6 · Reglas'
local tabs={{index=0,title=title,color='Red',body=old},
    {index=1,title='Personal',color='Grey',body='Notas'},
    {index=2,title=title,color='Grey',body=old},
    {index=3,title=title,color='Grey',body=old..' editado'}}
local edits=0
Notes={getNotebookTabs=function() return tabs end,
    editNotebookTab=function(p)
        assert(p.index==2 and p.body:find('Notebook V6.2',1,true))
        tabs[p.index+1].body=p.body
        edits=edits+1
    end,
    addNotebookTab=function(t) table.insert(tabs,t) end}
local panel={}
UI={setValue=function(id,value) panel[id]=value end,
    show=function(id) panel[id]=true end,hide=function(id) panel[id]=false end}
local pending={}
local function settle()
    local steps=0
    while #pending>0 do
        table.remove(pending,1)()
        steps=steps+1
        assert(steps<20000)
    end
end
local drawn,shown,cleared,lastLabel=0,0,0,''
Wait={frames=function(fn,frames)
        if frames==55 then
            local q=onSave().state.queue
            local r=q.results[q.resultIndex-1]
            assert(drawn==q.hits[1]+q.hits[2])
            if edge then
                assert(r.outcome=='empty' and drawn==(edge=='empty' and 0 or 2))
                assert(q.ops[q.next-1].kind=='deposit')
                if edge=='last' then assert(q.ops[q.next].kind=='return') end
            end
            assert((lastLabel:find('Bolsa agotada',1,true)~=nil)==(r.outcome=='empty'))
            if r.outcome=='terminal_before_draw' then
                assert(lastLabel:find('sin extracción',1,true) and drawn==0)
            end
            shown=shown+1
        end
        table.insert(pending,fn)
    end,
    condition=function(yes,test,_,no)
        local attempts=0
        local function poll()
            attempts=attempts+1
            if test() then yes() elseif attempts<4 then table.insert(pending,poll) else no() end
        end
        table.insert(pending,poll)
    end}
Player={White={seated=true,steam_id='one'},Red={seated=true,steam_id='two'}}
if soloMode then Player.Red.seated=false end
local frames
Global={setVectorLines=function(t)
    frames={0,0}
    for _,line in ipairs(t) do
        if #line.points==5 then
            local seat=line.points[1][3]<0 and 1 or 2
            frames[seat]=frames[seat]+1
        end
    end
    local previous=drawn
    drawn=0
    for _,line in ipairs(t) do if #line.points==2 then drawn=drawn+1 end end
    if previous>0 and drawn==0 then cleared=cleared+1 end
end}
local objects={}
function getObjectFromGUID(id) return objects[id] end
local badges={}
local function item(g)
    local o={rows={},is_face_down=true}
    objects[g]=o
    o.getGUID=function() return g end
    o.getData=function() return {CardID=cardids and cardids[tonumber(g:sub(3),16)] or tonumber(g:sub(3),16)} end
    o.setScale=function() end
    o.setPosition=function(v) o.p={x=v[1],y=v[2],z=v[3]} end
    o.setPositionSmooth=function(v,collide,fast)
        if g:sub(1,2)=='f0' then
            assert(not o.is_face_down and #o.hidden==0 and not collide)
            return o.setPosition(v)
        end
        local q=onSave().state.queue
        local op=q.ops[q.next]
        if confirmWhite then
            assert(q.pending==g and not collide)
            assert(fast==(op.kind=='deposit'))
            local remaining={0,0}
            for j=q.next,#q.ops do
                local e=q.ops[j]
                if e.kind~='deposit' then break end
                remaining[e.seat]=remaining[e.seat]+1
            end
            for i=1,2 do
                assert(badges[i]==(remaining[i]>0 and '+'..remaining[i] or ''))
            end
        end
        o.setPosition(v)
    end
    o.getPosition=function() return o.p end
    o.setRotation=function(v) o.is_face_down=v[3]==180 end
    o.setInvisibleTo=function(t) o.hidden=t end
    o.setLock=function(v) o.locked=v end
    o.setDescription=function(t) o.desc=t end
    o.clearButtons=function() o.button=nil end
    o.createButton=function(t) o.button=t end
    o.getObjects=function() return o.rows end
    o.putObject=function(x) table.insert(o.rows,{guid=x.getGUID()}) end
    o.takeObject=function(a)
        for i,v in ipairs(o.rows) do
            if v.guid==a.guid then table.remove(o.rows,i);a.callback_function(item(v.guid));return end
        end
        error('missing token')
    end
    o.setPosition({0,0,0})
    return o
end
local function card(k) return objects[string.format('f0%04x',k)] end
for i=1,108 do item(string.format('f0%04x',i)) end
item('ab0000')
for i=1,2 do item('ae000'..i).TextTool={setValue=function(t) lastLabel=t end} end
for i=1,2 do
    item('ae001'..i).TextTool={setValue=function(t) badges[i]=t end}
    item('aa005'..i)
    local bag=item('ab000'..i)
    item('ac000'..i)
    for n=0,(refill and 0 or 419) do table.insert(bag.rows,{guid=string.format('b%d%04x',i,n)}) end
end
local spawned=0
function spawnObject(params)
    assert(refill)
    local before=onSave().state.queue
    local op=before.ops[before.next]
    assert(before.issue.key==op.key and not before.issue.guid and op.kind=='deposit')
    assert(params.type==(op.seat==1 and 'go_game_piece_white' or 'go_game_piece_black'))
    spawned=spawned+1
    local stone=item(string.format('c%05x',spawned))
    stone.type='GoPiece'
    params.callback_function(stone)
    params.callback_function(stone)
    local snapshot=onSave()
    assert(snapshot.issued[stone.getGUID()]==op.seat)
    assert(snapshot.state.queue.next==before.next)
    assert(#objects['ab000'..op.seat].rows==1)
end
local raw
local function reload()
    index=0
    local M=dofile(arg[1])
    if fixture then bind(M) end
    onLoad(raw)
    settle()
    assert(#tabs==4 and edits==1 and tabs[1].body==old and tabs[2].body=='Notas')
    assert(tabs[4].body==old..' editado')
end
math.random=function() return repro and 6357309 or 91 end
reload()
local center=objects.ab0000
local legacy=fixture and not confirmWhite
local function press(i,color)
    if legacy then return confirm(objects['ab000'..i],color) end
    return (i==1 and confirmWhite or confirmRed)(center,color)
end
if not legacy then
    assert(center.button.label=='Iniciar Reto')
    assert(center.button.position[3]==(soloMode and -2.95 or 2.95))
    press(1,'Red')
    press(2,'White')
    assert(onSave()=='')
end
press(1,'White')
settle()
local function drop(o,color,x,z)
    o.setPosition({x,1,z})
    onObjectDrop(color,o)
    settle()
end
if refill then
    local original=onSave()
    raw=clone(original)
    raw.stage={[tostring(raw.state.game.players[2].reserve[1])]={seat=1,slot=1}}
    reload()
    assert(lastLabel:find('Pausa',1,true))
    for k=1,108 do assert(#card(k).hidden==12 and not card(k).interactable) end
    raw=original
    reload()
end
local rounds=0
for turn=1,edge and 2 or fixture and #fixture.commits/2 or 60 do
    if onSave().state.game.winner then break end
    for i,color in ipairs(soloMode and {'White'} or {'White','Red'}) do
        local data=onSave().state.game
        local p=data.players[i]
        if soloMode then
            assert(data.players[2].ready and not data.players[1].ready)
            for _,k in ipairs(data.players[2].hand) do
                assert(#card(k).hidden==12 and not card(k).interactable and card(k).is_face_down)
            end
            press(2,'Red')
            assert(onSave().state.game.revision==data.revision)
        end
        if not legacy then
            for seat,player in ipairs(data.players) do
                for _,k in ipairs(player.board) do
                    onObjectHover(color,card(k))
                    assert(panel['inspect'..color])
                    onObjectHover(color,nil)
                    Player[color].getPointerPosition=function() return card(k).p end
                    for _=1,5 do onUpdate() end
                    assert(panel['inspect'..color])
                    Player[color].getPointerPosition=nil
                    onObjectHover(color,nil)
                    assert(not panel['inspect'..color])
                end
                assert(frames[seat]==(data.phase=='opening' and 1 or player.slots))
                for _,id in ipairs(player.reserve) do
                    local obj=card(id)
                    assert(not obj.tooltip and obj.desc=='')
                    assert(#obj.hidden==((soloMode and seat==2) and 12 or 11))
                    for _,c in ipairs(obj.hidden) do
                        assert((soloMode and seat==2) or c~=(seat==1 and 'White' or 'Red'))
                    end
                    if data.phase~='opening' then assert(obj.locked and not obj.interactable) end
                end
            end
        end
        local zone=data.phase=='opening' and p.reserve or p.hand
        if repro and #zone>0 then
            zone=clone(zone)
            local slot=turn==1 and 5 or turn==2 and 2 or #zone
            zone[1],zone[slot]=zone[slot],zone[1]
        end
        if fixture then zone=fixture.commits[2*(turn-1)+i][2] end
        for j=1,math.min(p.slots,#zone) do
            local o=card(zone[j])
            assert(o.interactable and #o.hidden==11 and not o.is_face_down)
            local count=data.phase=='opening' and 1 or p.slots
            local sign=i==1 and -1 or 1
            local x=legacy and (j-1)*1.5 or sign*9.15
            local lane=sign*(legacy and 8 or 5.57+(j-1)*2.35*math.min(1,3/count))
            if not legacy and turn==1 then
                assert(not o.button)
                local rival=i==1 and 'Red' or 'White'
                onObjectHover(rival,o)
                assert(not panel['inspect'..rival])
                onObjectHover(color,o)
                assert(panel['inspect'..color] and panel['heading'..color]:find('V6.2',1,true))
                if not fixture then assert(#panel['effect'..color]==121) end
                Player[color].getHoverObject=function() return nil end
                for _,peer in pairs(Player) do peer.getHoverObject=function() return nil end end
                for _=1,5 do onUpdate() end
                assert(not panel['inspect'..color] and panel['effect'..color]=='')
                local sign=i==1 and -1 or 1
                local before=o.p
                drop(o,color,9,0)
                assert(not o.is_face_down and o.p.x==before.x and o.p.z==before.z)
                drop(o,color,x,lane)
                assert(o.is_face_down and not o.button)
                drop(o,color,9,0)
                assert(o.is_face_down and o.p.x==x and o.p.z==lane)
                onObjectHover(color,o)
                assert(not panel['inspect'..color])
                drop(o,color,0,12*sign)
                assert(not o.is_face_down)
            end
            drop(o,color,x,lane)
            assert(o.is_face_down)
        end
        press(i,color)
        press(i,color)
        if refill and spawned==0 then
            while #pending>0 and spawned==0 do table.remove(pending,1)() end
            if spawned>0 then
                pending={}
                local registered=onSave()
                local q=registered.state.queue
                assert(q.issue.guid and q.inventory[q.issue.guid])
                raw=clone(registered)
                raw.state.queue.issue.guid=nil
                reload()
                assert(lastLabel:find('Pausa',1,true) and spawned==1)
                raw=registered
                reload()
                assert(not lastLabel:find('Pausa',1,true))
            end
        end
        settle()
        raw=onSave()
        assert(raw.state.game.revision==data.revision+((soloMode and not raw.state.game.winner) and 2 or 1))
        if i==1 then reload(); assert(raw.state.game.revision==onSave().state.game.revision) end
    end
    if turn==1 and not legacy and not soloMode then
        local actual=onSave()
        for _,counts in ipairs({{1,2},{3,1},{4,3},{7,2}}) do
            raw=clone(actual)
            for n=1,2 do raw.state.game.players[n].slots=counts[n] end
            reload()
            assert(frames[1]==counts[1] and frames[2]==counts[2])
            local hand=raw.state.game.players[1].hand
            local used={}
            for j=1,math.min(#hand,counts[1]) do
                local o=card(hand[j])
                drop(o,'White',-9.15,-5.57-(j-1)*2.35*math.min(1,3/counts[1]))
                settle()
                assert(o.is_face_down and not used[o.p.z])
                used[o.p.z]=true
            end
            raw=onSave()
            reload()
            assert(frames[1]==counts[1] and frames[2]==counts[2])
            for j=1,math.min(#hand,counts[1]) do
                local o=card(hand[j])
                assert(o.is_face_down and used[o.p.z])
                drop(o,'White',0,-12)
                settle()
            end
        end
        raw=actual
        reload()
    end
    rounds=turn
end
if edge then
    assert(shown==1 and drawn==0)
    assert(edge=='empty' or cleared>0)
    print('UI result after closing deposits passed',edge)
elseif fixture then check(onSave().state.game,'Global')
else assert(onSave().state.game.winner) end
assert(shown>0)
if refill then
    assert(spawned>0)
    print('dynamic stone registration and reuse',spawned)
end
if fixture then assert(cleared>0) end
Player.White.steam_id='stranger'
onPlayerChangeColor()
for k=1,108 do assert(#card(k).hidden==12 and not card(k).interactable) end
print('full Global: finish, private selections, seat change, reload',rounds)
