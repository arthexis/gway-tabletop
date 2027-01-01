-- Fake private physical ports. Never expose the fixture to clients.
local M,A=dofile('engine.lua'),dofile('adapter.lua')
local build=dofile('host.lua')
local C=dofile(arg[1])
C.pin='fixture'
-- Use a zero-defense synthetic fixture to exercise terminal excess.
if not C[1].id then for _,c in ipairs(C) do c.resistance=0; c.symbols={} end end
local function clone(t)
    if type(t)~='table' then return t end
    local out={}
    for k,v in pairs(t) do out[k]=clone(v) end
    return out
end
local saved,zones,placements=nil,{},0
local io={tableId='lab',bags={},colors={}}
function io.persist(state) saved=clone(state); return true end
function io.pristine() return next(zones)==nil end
function io.cardsMatch(want)
    for id,v in ipairs(want) do
        if not zones[id] or zones[id].zone~=v.zone or zones[id].index~=v.index then return false end
    end
    return #want==108
end
function io.placePrivate(want)
    placements=placements+1
    zones=want
end
local rows={}
for _,key in ipairs({'bowl1','bowl2','tray1','tray2','central'}) do
    local items={}
    rows[key]=items
    io.bags[key]={
        getGUID=function() return key end,
        getObjects=function() return items end,
        getPosition=function() return {x=0,y=1,z=0} end,
        takeObject=function(a)
            for z,item in ipairs(items) do
                if item.guid==a.guid then
                    table.remove(items,z)
                    a.callback_function({getGUID=function() return a.guid end})
                    return
                end
            end
            error('absent token')
        end,
        putObject=function(o) table.insert(items,{guid=o.getGUID()}) end
    }
end
for i=1,2 do
    for k=1,250 do
        local g=i..'/'..k
        io.colors[g]=i
        table.insert(rows['bowl'..i],{guid=g})
    end
end
function io.tokensMatch(a,b)
    local counts={0,0}
    for _,item in ipairs(rows.central) do
        local i=io.colors[item.guid]
        counts[i]=counts[i]+1
    end
    return counts[1]==a and counts[2]==b and #rows.tray1+#rows.tray2==0
end
local host=build(M,A,C,io)
local function reload()
    host=build(M,A,C,io)
    host.restore(clone(saved))
end
local tested=false
local function interrupted()
    local guid=saved.queue.pending
    local op=saved.queue.ops[saved.queue.next]
    local function rejected()
        local trial=build(M,A,C,io)
        assert(not pcall(trial.restore,clone(saved)))
    end
    local target=rows[op.to]
    assert(target[#target].guid==guid)
    local moved=table.remove(target)
    rejected() -- in flight, cannot assume success
    table.insert(target,moved)
    local other=table.remove(rows.bowl2)
    table.insert(rows.tray2,other)
    rejected() -- pending arrived, unrelated GUID misplaced
    table.insert(rows.bowl2,table.remove(rows.tray2))
    table.insert(target,moved)
    rejected() -- duplicate confirmation
    table.remove(target)
    local was=zones[1].index
    zones[1].index=was+1
    rejected() -- unrelated card
    zones[1].index=was
    local trial=build(M,A,C,io)
    trial.restore(clone(saved))
    zones[1].index=was+1
    assert(not pcall(trial.step))
    zones[1].index=was
    tested=true
end
local function settle()
    for _=1,10000 do
        local phase=host.step()
        if phase=='ready' then return end
        if phase=='pending' then
            if not tested then interrupted() end
            reload()
            assert(host.public().phase=='resolving')
            assert(host.step()=='confirmed')
        else
            assert(phase=='cards-issued' or phase=='cards-confirmed')
        end
    end
    error('did not settle')
end
host.start(91,'left','right')
assert(host.step()=='cards-issued')
local staged=zones
zones={}
reload()
assert(host.step()=='uncertain' and placements==1)
zones=staged
settle()
assert(not pcall(host.view,'spectator'))
for round=1,60 do
    if host.public().winner then break end
    for _,who in ipairs({'left','right'}) do
        local d=host.view(who)
        local ids={}
        for z=1,d.maximum do ids[z]=d.candidates[z] end
        assert(not d.seed and not d.players[3-d.seat].hand)
        local key='action-'..round
        assert(host.submit(who,d.turn,d.phase,key,ids)=='accepted')
        if who=='left' then
            reload()
            assert(not host.view(who))
            assert(host.submit(who,d.turn,d.phase,key,ids)=='duplicate')
        end
        settle()
    end
end
assert(tested and host.public().winner and #zones==108)
print('host completed, winner',host.public().winner,'placements',placements)
