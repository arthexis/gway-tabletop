local M=dofile('engine.lua')
local C,f=dofile(arg[1])
C.pin='offline'
C.replay=f.tape
local s=M.new(1,C.pin)
s.deck=f.deck
for _,p in ipairs(s.players) do
    p.reserve={}
    for _=1,9 do table.insert(p.reserve,table.remove(s.deck)) end
end
local n=0
for k,v in ipairs(f.commits) do
    local trace
    s,trace=M.commit(s,C,v[1],s.revision,tostring(k),v[2])
    for _,row in ipairs(trace) do
        n=n+1
        local expected=assert(f.expected[n])
        local got={row.kind,row.seat,row.circle or row.n}
        assert(table.concat(expected,'/')==table.concat(got,'/'),
            n..' expected '..table.concat(expected,'/')..' got '..table.concat(got,'/'))
    end
end
assert(n==#f.expected)
for _,items in pairs(f.tape) do if type(items)=="table" then assert(#items==0) end end
print(n,'normalized events matched')
