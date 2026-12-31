local M=dofile('engine.lua')
local choose=dofile('solo.lua')
local C=dofile(arg[1])
C.pin='test'
local function equals(a,b)
    if type(a)~='table' then assert(a==b); return end
    for k,v in pairs(a) do equals(v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local ratings={{power=3,resistance=1},{power=3,resistance=2},{power=3,resistance=2}}
equals(choose({minimum=1,maximum=2,candidates={3,1,2}},ratings),{2,3})
equals(choose({minimum=0,maximum=0,candidates={}},{}),{})
for _,seat in ipairs({1,2}) do
    local a=M.new(91,C.pin)
    local b=M.new(91,C.pin)
    for turn=1,60 do
        if a.winner then break end
        local v=M.decision(a,seat)
        assert(not v.deck and not v.seed and not v.players[3-seat].hand)
        local ids=choose(v,C)
        local human=M.decision(a,3-seat)
        local other={}
        for i=1,human.maximum do other[i]=human.candidates[i] end
        local function act(s,i,selection)
            return M.commit(s,C,i,s.revision,tostring(turn),selection)
        end
        a=act(a,seat,ids)
        b=act(b,3-seat,other)
        equals(ids,choose(M.decision(b,seat),C))
        local x,y
        a,x=act(a,3-seat,other)
        b,y=act(b,seat,ids)
        equals(a,b)
        equals(x,y)
    end
end
print('solo policy: ties, legal subsets and both seat orders passed')
