local C,f=...
local embedded=type(C)=="table"
if not embedded then C,f=dofile(arg[1]) end
local n,internal=0,0
local function bind(M)
    C.replay=f.tape
    local new,commit=M.new,M.commit
    M.new=function(...)
        local s=new(...)
        s.deck=f.deck
        for _,p in ipairs(s.players) do
            p.reserve={}
            for _=1,9 do table.insert(p.reserve,table.remove(s.deck)) end
        end
        return s
    end
    M.commit=function(...)
        local s,trace,status=commit(...)
        for _,row in ipairs(trace) do
            if row.kind=='defense' and row.turn==f.last.round and row.challenge==f.terminal
                and f.terminal>0 and s.winner then
                -- Lua emits the final shield snapshot for each seat after victory.
                -- It has no physical draw and the corrected reference omits it.
                internal=internal+1
                assert(row.seat==internal and row.n==f.last.shield[row.seat])
                assert(n==#f.expected-2 and s.players[1].bag==7 and s.players[2].bag==2)
            else
                n=n+1
                local expected=assert(f.expected[n])
                local got={row.kind,row.seat,row.circle or row.n}
                assert(table.concat(expected,'/')==table.concat(got,'/'),
                    n..' expected '..table.concat(expected,'/')..' got '..table.concat(got,'/'))
            end
        end
        return s,trace,status
    end
end
local function check(s,mode)
    assert(n==#f.expected and internal==(f.terminal>0 and 2 or 0))
    for _,items in pairs(f.tape) do if type(items)=='table' then assert(#items==0) end end
    assert((s.winner or 0)==f.winner)
    if f.terminal>0 then assert(s.phase=="done" and s.winner==1) end
    for i,p in ipairs(s.players) do
        assert(p.bag==f.last.bag[i] and #p.hand==f.last.hand[i])
        assert(#p.reserve==f.last.wounds[i] and #p.board==f.last.table[i])
    end
    print(mode,n,'events, bag',s.players[1].bag,s.players[2].bag,'winner',f.winner)
end
if embedded then return bind,check end
local M=dofile('engine.lua')
C.pin='offline'
bind(M)
local s=M.new(1,C.pin)
for k,v in ipairs(f.commits) do
    s=M.commit(s,C,v[1],s.revision,tostring(k),v[2])
end
check(s,'engine')
