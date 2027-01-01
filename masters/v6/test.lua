local M=dofile("engine.lua")
local C=dofile(arg[1])
C.pin="test"
local function commit(s,i,ids)
    local id=tostring(s.revision)
    local n,t=M.commit(s,C,i,s.revision,id,ids)
    local same,empty,status=M.commit(n,C,i,s.revision,id,ids)
    assert(same==n and #empty==0 and status=="duplicate")
    return n,t
end
local function opening(seed)
    local s=M.new(seed,C.pin)
    for i=1,2 do s=commit(s,i,{s.players[i].reserve[1]}) end
    assert(#s.players[1].hand==5 and #s.players[2].reserve==8)
    return s
end
local function scenario(a,b)
    local s=M.new(42,C.pin)
    s.turn=1
    s.phase="select"
    s.deck={}
    local used={}
    for i,ids in ipairs({a,b}) do
        local p=s.players[i]
        p.reserve={}
        p.hand=ids
        p.slots=#ids
        for _,k in ipairs(ids) do used[k]=true end
    end
    for k=1,108 do if not used[k] then table.insert(s.deck,k) end end
    for _,p in ipairs(s.players) do
        for _=1,8 do table.insert(p.reserve,table.remove(s.deck)) end
    end
    s=commit(s,1,a)
    assert(not M.public(s).players[1].ready and not M.public(s).players[1].hand)
    assert(not pcall(commit,s,1,a))
    return commit(s,2,b)
end
for k=1,108 do
    local s,t=scenario({k},{})
    assert(t[1].kind=='deposit' and t[1].n==C[k].power)
    M.check(s)
end
local seen={}
for seed=1,100 do
    local s=opening(seed)
    for turn=1,30 do
        if s.winner then break end
        for i=1,2 do
            local p=s.players[i]
            local ids={}
            for j=1,math.min(p.slots,#p.hand) do ids[j]=p.hand[j] end
            local events
            s,events=commit(s,i,ids)
            for _,e in ipairs(events) do
                if e.kind=='trigger' or e.kind=='replace' then seen[e.n]=true end
            end
        end
    end
end
print('108 isolated entries and 100 seeded runs passed')

if C[1].id then
    local missing={}
    for k=1,108 do if not seen[k] then table.insert(missing,k) end end
    print("IDs without a trigger/replacement receipt: "..table.concat(missing,","))
    assert(C[62].effects[1].match==2 and C[62].effects[1].n==1)
    assert(C[104].effects[1].act=='save_last')
    assert(C[79].power==8 and C[79].rating==-2)
    for _,c in ipairs(C) do
        for _,r in ipairs(c.effects) do assert(r.ev~='shield') end
    end
end
local A=dofile('adapter.lua')
local bags={}
for _,name in ipairs({'bowl1','central','tray1'}) do
    local rows={}
    bags[name]={
        getGUID=function() return name end,
        getObjects=function() return rows end,
        getPosition=function() return {x=0,y=1,z=0} end,
        takeObject=function(args)
            assert(table.remove(rows).guid==args.guid)
            local obj={getGUID=function() return args.guid end}
            args.callback_function(obj)
            args.callback_function(obj)
        end,
        putObject=function(obj) table.insert(rows,{guid=obj.getGUID()}) end
    }
end
table.insert(bags.bowl1.getObjects(),{guid='abc'})
local trace={}
for k,kind in ipairs({'deposit','extract','return'}) do
    trace[k]={kind=kind,revision=1,index=k,n=1,seat=1}
end
local q=A.queue(trace)
for _=1,3 do
    assert(A.step(q,bags,{abc=1},function() return true end)=='pending')
    assert(A.step(q,bags,{abc=1})=='reconcile')
    assert(A.reconcile(q,bags)=='confirmed')
    assert(A.reconcile(q,bags)=='idle')
end
assert(#bags.bowl1.getObjects()==1 and A.step(q,bags,{})=='complete')

local function rule(ev,act,n,when,target)
    return {ev=ev,act=act,n=n,when=when or 'always',scope='self',target=target or 'self'}
end
for _,c in ipairs(C) do c.effects={}; c.power=0; c.resistance=2 end
C[1].power=8
C[1].effects={rule('fixed','extra',1)}
local s,t=scenario({1},{2})
assert(#s.players[2].reserve==6 and s.players[1].bag==2)
local units=0
for _,e in ipairs(t) do if e.kind=='return' then units=units+e.n end end
assert(units==6)
C[1].effects={rule('turn','resist',-2),rule('turn','resist',-1)}
C[77].effects={rule('resistance_replace','power',2)}
s=scenario({1,77},{2})
assert(s.players[1].delta==0 and s.players[1].bag==9) -- 8 - 3 + 2 + 2
C[1].effects={rule('turn','resist',-2)}
s=scenario({1,77},{2})
assert(s.players[1].bag==7) -- one event, per-shield alternative would give 9
C[1].effects={rule('turn','resist',1)}
s=scenario({1},{2})
assert(s.players[1].delta==1)
s=commit(s,1,{})
s=commit(s,2,{s.players[2].hand[1]})
assert(s.players[1].delta==1 and s.players[1].bag==0)
C[1].effects={rule('cause','resist',-1),rule('cause','power',2,nil,'rival')}
s=scenario({1,77},{2})
assert(s.players[1].bag==7 and s.players[2].bag==2)
print('carry, replacement sensitivity, expiry, callbacks and reconciliation passed')

local a=M.new(55,C.pin)
local before=M.decision(a,2)
assert(#before.candidates==9 and before.maximum==1)
assert(not before.seed and not before.deck and not before.players[1].reserve)
local b=commit(a,1,{a.players[1].reserve[1]})
assert(M.decision(b,1)==nil)
local after=M.decision(b,2)
assert(not after.players[1].ready and not after.revision)
assert(table.concat(before.candidates,',')==table.concat(after.candidates,','))
after.candidates[1]=0
assert(b.players[2].reserve[1]~=0)
assert(not pcall(commit,b,2,{b.players[1].reserve[1]}))
print('private decision boundary passed')

-- One logical wound, two distinct transformations, both seat orders.
for attacker=1,2 do
    local victim=3-attacker
    for _,reserve in ipairs({3,4}) do
        local state=M.new(19,C.pin)
        state.phase='select'
        state.turn=1
        for i,p in ipairs(state.players) do
            while #p.reserve>0 do table.insert(state.deck,table.remove(p.reserve)) end
            p.board={i==attacker and 35 or 62}
        end
        for z=#state.deck,1,-1 do
            if state.deck[z]==35 or state.deck[z]==62 then table.remove(state.deck,z) end
        end
        local p=state.players[victim]
        for _=1,reserve do table.insert(p.reserve,table.remove(state.deck)) end
        state.players[attacker].bag=3
        local double=rule('wound_replace','set',2)
        double.scope='attacker'
        double.match=1
        local halve=rule('wound_replace','set',1,'low')
        halve.match=2
        C[35].effects={double}
        C[62].effects={halve}
        state=commit(state,victim,{})
        local result,events=commit(state,attacker,{})
        local chain,wounds={},0
        for _,e in ipairs(events) do
            if e.kind=='replace' then table.insert(chain,e) end
            if e.kind=='wound' then
                wounds=wounds+1
                assert(e.event==chain[1].event and e.seat==victim)
                assert(e.n==(reserve==3 and 1 or 2))
            end
        end
        assert(wounds==1 and #chain==(reserve==3 and 2 or 1))
        assert(chain[1].source==35 and chain[1].before==1 and chain[1].after==2)
        if reserve==3 then
            assert(chain[2].event==chain[1].event and chain[2].source==62)
            assert(chain[2].before==2 and chain[2].after==1)
        end
        assert(#result.players[victim].reserve==2)
    end
end
print('Artemisia and Hals in both seats passed')

-- Vermeer pays both seats, only while both retain at least three cards.
C[5].effects={rule('end','vermeer',2,{'hands_min',3})}
C[5].power=0
for _,enough in ipairs({true,false}) do
    local state=opening(44)
    for _,p in ipairs(state.players) do
        for _,zone in ipairs({p.hand,p.reserve}) do
            for z,k in ipairs(zone) do if k==5 then table.remove(zone,z) end end
        end
    end
    for z,k in ipairs(state.deck) do if k==5 then table.remove(state.deck,z) end end
    state.players[1].board={5}
    if not enough then
        while #state.players[2].hand>3 do table.insert(state.deck,table.remove(state.players[2].hand)) end
    end
    for _,p in ipairs(state.players) do
        C[p.hand[1]].effects={}
        C[p.hand[1]].power=0
    end
    state=commit(state,1,{state.players[1].hand[1]})
    state=commit(state,2,{state.players[2].hand[1]})
    for _,p in ipairs(state.players) do assert(p.bag==(enough and 2 or 0)) end
end

-- Empty at challenge start and a closing deposit after the final shield.
for _,k in ipairs({1,2}) do C[k].power=0; C[k].effects={} end
local empty,events=scenario({1},{2})
local queue=A.queue(events)
assert(#queue.ops==0 and queue.results[1].at==1 and queue.results[1].outcome=='empty')
C[1].power=1
C[1].effects={rule('end','power',3)}
C[2].resistance=1
local closing,log=scenario({1},{2})
queue=A.queue(log)
assert(queue.results[1].outcome=='empty' and closing.players[1].bag==3)
local at=queue.results[1].at
assert(queue.ops[at-1].kind=='deposit' and queue.ops[at].kind=='return')
assert(queue.ops[2].circle==1)
print('empty start, last circle and closing deposit passed')
