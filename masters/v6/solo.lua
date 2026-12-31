-- Independent policy. No capture of host state, object handles or game RNG.
return function(view,ratings)
    local ranked={}
    for _,id in ipairs(view.candidates) do
        local r=assert(ratings[id])
        ranked[#ranked+1]={id=id,power=r.power,shield=r.resistance}
    end
    table.sort(ranked,function(a,b)
        if a.power~=b.power then return a.power>b.power end
        if a.shield~=b.shield then return a.shield>b.shield end
        return a.id<b.id
    end)
    local answer={}
    for i=1,view.maximum do answer[i]=ranked[i].id end
    assert(#answer>=view.minimum)
    return answer
end
