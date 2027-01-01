-- Masters V6. Authoritative private state. Only public() and token intents leave host.
local M={}
local function copy(t)
    if type(t)~='table' then return t end
    local x={}
    for k,v in pairs(t) do x[k]=copy(v) end
    return x
end
local function add(t,x) t[#t+1]=x end
local function remove(t,x)
    for k,v in ipairs(t) do if v==x then return table.remove(t,k) end end
    error('missing component')
end
local function count(t,x)
    local n=0
    for _,v in ipairs(t) do if x==v then n=n+1 end end
    return n
end
local function pick(s,t,tape)
    if tape and #t>0 then
        local id=table.remove(tape,1)
        for index,item in ipairs(t) do
            if (type(item)=='table' and item.id or item)==id then return table.remove(t,index) end
        end
        error('ineligible replay choice '..tostring(id)..' at turn '..s.turn..' size '..#t)
    end
    if #t==0 then return end
    s.seed=s.seed*48271%2147483647
    return table.remove(t,1+s.seed%#t)
end
local function player()
    return {hand={},reserve={},board={},bag=0,bonus=0,slots=1}
end
local function reset(s)
    s.seen={Copa=0,Daga=0,Velo=0,Hilo=0}
    s.challenge=0
    s.extra=0
    for _,p in ipairs(s.players) do
        p.draws,p.discards,p.hurts,p.caused,p.delta=0,0,0,0,0
        p.drawUsed,p.discardUsed,p.hit=false,false,false
    end
end
function M.new(seed,pin)
    assert(seed>0 and seed<2147483647 and seed%1==0 and type(pin)=='string')
    local s={version=6,pin=pin,seed=seed,players={player(),player()},turn=0,
        phase='opening',revision=0,deck={},archive={},actions={}}
    reset(s)
    local ids={}
    for k=1,108 do add(ids,k) end
    while #ids>0 do add(s.deck,pick(s,ids)) end
    for _,p in ipairs(s.players) do
        for _=1,9 do add(p.reserve,table.remove(s.deck)) end
    end
    return s
end
function M.check(s)
    local seen={}
    local function zone(t)
        for _,k in ipairs(t) do
            assert(type(k)=='number' and k>=1 and k<=108 and k%1==0 and not seen[k])
            seen[k]=true
        end
    end
    zone(s.deck)
    for _,a in ipairs(s.archive) do zone({a.id}) end
    for _,p in ipairs(s.players) do
        zone(p.reserve)
        zone(p.hand)
        zone(p.board)
        assert(p.bag>=0 and p.bag%1==0)
    end
    for k=1,108 do assert(seen[k]) end
end
function M.public(s)
    local view={turn=s.turn,phase=s.phase,winner=s.winner,players={}}
    for i,p in ipairs(s.players) do
        view.players[i]={board=copy(p.board),bag=p.bag,handSize=#p.hand,
            remaining=#p.reserve,modifier=p.delta,slots=p.slots}
    end
    return view
end

-- Host calls after seat authentication. No revision or opponent lock timing.
function M.decision(s,seat)
    assert(seat==1 or seat==2)
    local p=s.players[seat]
    if s.winner or p.ready then return nil end
    local v=M.public(s)
    v.seat=seat
    v.candidates=copy(s.phase=='opening' and p.reserve or p.hand)
    v.minimum=#v.candidates==0 and 0 or 1
    v.maximum=math.min(#v.candidates,s.phase=='opening' and 1 or p.slots)
    return v
end

local function resolve(s,C,trace)
    local P=s.players
    local budget=10000
    local function record(kind,i,n)
        budget=budget-1
        assert(budget>0,'reconcile runaway resolution')
        add(trace,{turn=s.turn,challenge=s.challenge,index=#trace+1,revision=s.revision,
            kind=kind,seat=i,n=n})
    end
    local function power(i,n)
        if n==0 then return end
        P[i].bag=P[i].bag+n
        record('deposit',i,n)
    end
    local function printed(i)
        local n=0
        for _,k in ipairs(P[i].board) do n=n+C[k].resistance end
        return n
    end
    local function defense(i) return math.max(0,printed(i)+P[i].delta) end
    local function symbols()
        local m={Daga=0,Copa=0,Hilo=0,Velo=0}
        for _,p in ipairs(P) do
            for _,k in ipairs(p.board) do
                for _,v in ipairs(C[k].symbols) do m[v]=m[v]+1 end
            end
        end
        return m
    end
    local function eligible(x,k,i,d,m)
        local p,q=P[i],P[3-i]
        local a=P[d.actor or i]
        if type(x)=='table' then
            local op,v=x[1],x[2]
            if op=='and' then return eligible(v,k,i,d,m) and eligible(x[3],k,i,d,m) end
            if op=='count' then return m[v]>=x[3] end
            if op=='hand_max' then return #p.hand<=v end
            if op=='hands_min' then return math.min(#p.hand,#q.hand)>=v end
            if op=='rival_hand_min' then return #q.hand>=v end
            local distinct=0
            for _,n in pairs(m) do if n>0 then distinct=distinct+1 end end
            if op=='distinct' then return distinct>=v end
            if op=='max_polarity' then return math.max(m.Daga,m.Copa,m.Hilo,m.Velo)>=v end
            assert(op=='sets_min')
            return math.min(m.Daga,m.Copa,m.Hilo,m.Velo)>=v
        end
        local conditions={always=true,more=#p.board>#q.board,fewer=#p.board<#q.board,
            le=#p.board<=#q.board,low=#p.reserve<=3,has_hand=#p.hand>0,
            least_hand=#a.hand<#P[3-(d.actor or i)].hand,hand_unequal=#p.hand~=#q.hand,
            other=k~=d.card,this=k==d.card,not_hurt=not p.hit,not_cause=not q.hit,
            cross2=d.cross,cause2=d.cross,second_daga=d.second,new_velo=s.seen.Velo>0,
            second_draw=not a.drawUsed and a.draws<2 and a.draws+(d.n or 0)>=2,
            second_discard=not a.discardUsed and a.discards==1,
            lethal=(d.n or 0)>#p.reserve and not s.saving,
            own_caused=d.source==i and d.actor==i,
            own_other_random=d.random and d.actor==i and k~=d.card}
        return conditions[x]
    end
    local function matching(ev,d)
        local rows,m={},symbols()
        for k,c in ipairs(C) do
            for i,p in ipairs(P) do
                if count(p.board,k)>0 or (d.removed==k and d.actor==i) then
                    for clause,r in ipairs(c.effects) do
                        local scope=not d.actor or r.scope=='any' or
                            (r.scope=='attacker' and d.attacker==i) or
                            (r.scope=='self' and i==d.actor) or (r.scope=='rival' and i~=d.actor)
                        if r.ev==ev and scope and (not d.only or k==d.only)
                            and (not r.match or r.match==d.n) and eligible(r.when,k,i,d,m) then
                            local n=r.n
                            if type(n)=='table' then
                                if n[1]=='revealed' then n=d.new[n[2]] or 0
                                else n=math.floor(m[n[2]]/n[3])*n[4] end
                            end
                            if n~=0 then add(rows,{k=k,i=i,r=r,n=n,clause=clause}) end
                        end
                    end
                end
            end
        end
        return rows
    end
    local emit,enter,hurt,destroy,draw,discard
    local function replace(ev,i,n,attacker)
        local x=matching(ev,{actor=i,n=n,attacker=attacker})[1]
        if not x then return n end
        record('replace',x.i,x.k)
        if x.r.when=='second_draw' then P[i].drawUsed=true end
        if x.r.when=='second_discard' then P[i].discardUsed=true end
        if x.r.act=='set' then return x.n end
        return n,x
    end
    local function candidates(seat,sel)
        local ids,high={},-math.huge
        local no=sel:match('^no_(%a+)')
        if no then sel=sel:match(':(.+)') or 'random' end
        for k,c in ipairs(C) do
            for i,p in ipairs(P) do
                if (not seat or i==seat) and count(p.board,k)>0 and count(c.symbols,no)==0 then
                    local rank=assert(({random=0,min_p=-c.power,max_p=c.power,all_max_p=c.power,
                        max_r=c.resistance,min_r=-c.resistance,max_velo=count(c.symbols,'Velo'),
                        most_Daga=count(c.symbols,'Daga')})[sel])
                    if rank>high then high=rank; ids={} end
                    if rank==high then add(ids,{id=k,owner=i}) end
                end
            end
        end
        return ids
    end
    local function kill(i,j,n,sel)
        if s.winner or n<=0 then return end
        local t=candidates(j,sel)
        if sel=='most_Daga' or sel=='all_max_p' then return destroy(i,t,false) end
        local chosen={}
        for _=1,math.min(#t,replace('destroy_replace',i,n)) do add(chosen,pick(s,t,C.replay and C.replay.kill)) end
        destroy(i,chosen,true)
    end
    destroy=function(i,t,random)
        local gone,used,rewards={},{},{}
        table.sort(t,function(a,b) return a.id<b.id end)
        for _,v in ipairs(t) do
            if not s.winner and count(P[v.owner].board,v.id)>0 then
                local x=nil -- Reset on every iteration in TTS/MoonSharp.
                for _,option in ipairs(matching('target_replace',{
                    actor=v.owner,source=i,card=v.id,random=random})) do
                    if not used[option.k] then x=option; break end
                end
                if x then
                    record('replace',x.i,x.k)
                    used[x.k]=true
                    local a=x.r.act
                    if a=='cancel_power' then power(x.i,x.n); v=nil
                    elseif a=='instead_hurt' then add(rewards,{hurt=true,seat=x.i}); v=nil
                    elseif a=='shield_destroy_draw' then
                        v={owner=x.i,id=x.k}
                        add(rewards,{seat=x.i})
                    else
                        assert(a=='redirect_destroy')
                        local opts={}
                        for _,u in ipairs(candidates(nil,'random')) do
                            if u.id~=v.id then add(opts,u) end
                        end
                        v=pick(s,opts)
                    end
                end
                if v and not s.winner and count(P[v.owner].board,v.id)>0 then
                    remove(P[v.owner].board,v.id)
                    v.turn=s.turn
                    add(s.archive,v)
                    add(gone,v)
                end
            end
        end
        for _,v in ipairs(gone) do emit('destroyed',{actor=v.owner,card=v.id,removed=v.id}) end
        for _,reward in ipairs(rewards) do
            if reward.hurt then hurt(reward.seat,nil) else draw(reward.seat,1) end
        end
    end
    draw=function(i,n)
        if s.winner or n<=0 then return end
        local p=P[i]
        local amount,x=replace('draw_replace',i,n)
        if x then
            if x.r.act=='instead_extra' then s.extra=s.extra+1
            elseif x.r.act=='redirect_draw' then draw(x.i,1)
            else assert(x.r.act=='draw_to_destroy'); kill(x.i,3-x.i,1,'no_Velo') end
            return
        end
        local before=p.draws
        for _=1,math.min(#s.deck,amount) do
            add(p.hand,table.remove(s.deck))
            p.draws=p.draws+1
        end
        if before<2 and p.draws>=2 then emit('draw_cross',{actor=i}) end
    end
    discard=function(i)
        local p=P[i]
        if s.winner or #p.hand==0 then return {} end
        local _,x=replace('discard_replace',i,1)
        if x and x.r.act=='discard_shield' then p.delta=defense(i)+1-printed(i); return {} end
        local k=pick(s,p.hand,C.replay and C.replay.discard)
        if x then enter({{id=k,owner=i}}); return {} end
        p.discards=p.discards+1
        add(s.archive,{id=k,owner=i})
        emit('discarded',{actor=i})
        return C[k].symbols
    end
    hurt=function(i,j)
        if s.winner then return end
        local p=P[i]
        local event=table.concat({s.revision,s.turn,s.challenge,#trace+1},'/')
        local used,n={},1
        while true do
            local x=nil -- Reset on every iteration in TTS/MoonSharp.
            for _,option in ipairs(matching('wound_replace',{actor=i,n=n,attacker=j})) do
                local key=option.k..':'..option.clause
                if not used[key] then
                    x=option
                    used[key]=true
                    break
                end
            end
            if not x then break end
            record('replace',x.i,x.k)
            local row=trace[#trace]
            row.event,row.source,row.clause,row.before=event,x.k,x.clause,n
            row.target,row.attacker=i,j
            row.old,row.parent_id=n,event
            if x.r.act=='set' then
                n=x.n
                row.after,row.new=n,n
            else
                assert(x.r.act=='save_last')
                s.saving=true
                n=#p.reserve
                row.after,row.new=n,n
                destroy(i,{{owner=i,id=x.k}},false)
                s.saving=nil
                if s.winner then return end
                break
            end
        end
        local actual=math.min(#p.reserve,n)
        for _=1,actual do add(p.hand,table.remove(p.reserve)) end
        record('wound',i,actual)
        trace[#trace].event=event
        if actual<n then s.winner=3-i; return end
        if actual>0 then p.hit=true end
        local before=p.hurts
        p.hurts=before+actual
        for z=1,actual do
            emit('hurt',{actor=i,cross=before+z==2})
            if j and not s.winner then
                P[j].caused=P[j].caused+1
                emit('cause',{actor=j,cross=P[j].caused==2})
            end
        end
        if actual>0 and #p.reserve==0 then emit('zero',{actor=i}) end
    end
    enter=function(batch)
        local m={}
        local before=s.seen.Daga
        table.sort(batch,function(a,b) return a.id<b.id end)
        for _,v in ipairs(batch) do
            add(P[v.owner].board,v.id)
            power(v.owner,C[v.id].power)
            for _,sym in ipairs(C[v.id].symbols) do
                m[sym]=(m[sym] or 0)+1
                s.seen[sym]=s.seen[sym]+1
            end
        end
        emit('seen',{new=m,second=before<2 and s.seen.Daga>=2})
        for _,v in ipairs(batch) do
            emit('entry',{actor=v.owner,card=v.id})
            emit('reveal',{actor=v.owner,only=v.id})
        end
    end
    emit=function(ev,d)
        if s.winner then return end
        for _,x in ipairs(matching(ev,d or {})) do
            if s.winner then return end
            local i,n,a=x.i,x.n,x.r.act
            local j=x.r.target=='rival' and 3-i or i
            local p,q=P[i],P[3-i]
            record('trigger',i,x.k)
            trace[#trace].rule=x.r.key
            if a=='power' or a=='instead_power' then power(j,n)
            elseif a=='extra' then s.extra=s.extra+n
            elseif a=='slot' then p.bonus=p.bonus+n
            elseif a=='resist' or a=='temp_shield' then
                if n<0 then
                    n=-math.min(-n,defense(j))
                    local veto=matching('resistance_replace',{actor=j})[1]
                    if n<0 and veto then
                        record('replace',j,veto.k)
                        local row=trace[#trace]
                        row.parent_id=table.concat({s.revision,s.turn,s.challenge,row.index-1},'/')
                        row.source,row.old,row.new=veto.k,x.n,veto.n
                        power(j,veto.n)
                        n=0
                    end
                end
                if n~=0 then P[j].delta=defense(j)+n-printed(j) end
            elseif a=='draw' then draw(j,n)
            elseif a=='draw_both' then draw(i,n); draw(3-i,n)
            elseif a=='discard' then for _=1,n do discard(j) end
            elseif a=='discard_larger' then discard(#p.hand>#q.hand and i or 3-i)
            elseif a=='vermeer' or a=='caravaggio' then
                local one=discard(i)
                local two=discard(3-i)
                if not s.winner then
                    if a=='vermeer' then power(i,n); power(3-i,n)
                    else power(i,n*(math.min(1,count(one,'Daga'))+math.min(1,count(two,'Daga')))) end
                end
            elseif a=='whistler' then
                if count(discard(j),'Copa')>0 and not s.winner then power(i,n) end
            elseif a=='destroy' then
                if x.r.target=='all' then j=nil end
                kill(i,j,n,x.r.selector)
            elseif a=='destroy_both' then
                local t={}
                for seat=1,2 do add(t,pick(s,candidates(seat,'random'),C.replay and C.replay.kill)) end
                destroy(i,t,true)
            elseif a=='sweep' then kill(i,nil,1,'most_Daga')
            elseif a=='self_wound' then hurt(i,nil)
            elseif a=='refresh' then
                for _=1,#p.hand do discard(i) end
                draw(i,n)
            elseif a=='beers' then draw(i,1); if #p.hand>=5 then discard(i) end
            elseif a=='wen' then
                if count(discard(i),'Daga')>0 then s.extra=s.extra+1 else draw(i,1) end
            elseif a=='recover' or a=='dahl' then
                local opts={}
                for _,v in ipairs(s.archive) do
                    if a=='recover' or (v.owner~=i and v.turn==s.turn) then add(opts,v) end
                end
                local v=pick(s,opts,C.replay and C.replay.recover)
                if v then
                    remove(s.archive,v)
                    if a=='recover' then add(p.hand,v.id) else enter({{owner=i,id=v.id}}) end
                end
            else error('unknown rule') end
        end
    end
    local function challenge()
        s.challenge=s.challenge+1
        P[1].hit,P[2].hit=false,false
        emit('start')
        for i,p in ipairs(P) do
            record('defense',i,defense(i))
            trace[#trace].temporary=math.min(defense(i),math.max(0,p.delta))
        end
        local hits={0,0}
        local outcome=s.winner and "terminal_before_draw" or "empty"
        while not s.winner and P[1].bag+P[2].bag>0 do
            s.seed=s.seed*48271%2147483647
            local i=s.seed%(P[1].bag+P[2].bag)<P[1].bag and 1 or 2
            if C.replay then i=assert(table.remove(C.replay.tokens,1)); assert(P[i].bag>0) end
            P[i].bag=P[i].bag-1
            hits[i]=hits[i]+1
            record('extract',i,1)
            trace[#trace].target=3-i
            trace[#trace].circle=hits[i]<=defense(3-i) and hits[i] or 0
            if hits[i]>defense(3-i) then
                hurt(3-i,i)
                outcome=s.winner and "terminal" or P[3-i].hit and "wound" or "prevented"
                break
            end
        end
        emit('end')
        for i=1,2 do
            record('return',i,hits[i])
            trace[#trace].outcome=outcome
        end
    end
    if s.phase=='opening' then
        for _,p in ipairs(P) do
            add(p.hand,remove(p.reserve,p.ready[1]))
            p.ready=nil
            for _=1,4 do add(p.hand,table.remove(s.deck)) end
        end
        s.turn=1
        s.phase='select'
        return
    end
    local batch={}
    for i,p in ipairs(P) do
        for _,k in ipairs(p.ready) do add(batch,{id=remove(p.hand,k),owner=i}) end
        p.ready=nil
    end
    enter(batch)
    emit('fixed')
    challenge()
    for pass=1,2 do
        while s.extra>0 and not s.winner do
            s.extra=s.extra-1
            challenge()
        end
        if pass==1 then emit('turn_end') end
    end
    if not s.winner then
        for _,p in ipairs(P) do p.slots=1+p.bonus; p.bonus=0 end
        s.turn=s.turn+1
        reset(s)
        if not C.replay or s.turn<=C.replay.untilTurn then emit('turn') end
    end
    if s.winner then s.phase='done' end
end

-- Seat is bound by the host, never accepted from a network payload.
function M.commit(old,C,seat,revision,id,selection)
    assert(old.version==6 and old.pin==C.pin and #C==108)
    assert(seat==1 or seat==2)
    assert(type(id)=='string' and #id>0 and #id<=80)
    local key=seat..':'..id
    if old.actions[key] then return old,{},'duplicate' end
    assert(old.revision==revision and not old.winner)
    local s=copy(old)
    local p=s.players[seat]
    local opening=s.phase=='opening'
    local zone=opening and p.reserve or p.hand
    assert(not p.ready and (opening or s.phase=='select'))
    local legal=assert(M.decision(s,seat))
    assert(type(selection)=='table' and #selection<=legal.maximum and #selection>=legal.minimum)
    for index in pairs(selection) do
        assert(type(index)=='number' and index>=1 and index<=#selection and index%1==0)
    end
    for _,k in ipairs(selection) do assert(count(zone,k)==1 and count(selection,k)==1) end
    p.ready=copy(selection)
    s.revision=revision+1
    s.actions[key]=true
    local trace={}
    if s.players[1].ready and s.players[2].ready then resolve(s,C,trace) end
    M.check(s)
    return s,trace,'accepted'
end
return M
