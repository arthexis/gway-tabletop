-- Host only. Bind to dedicated finite bags of single, non-stackable tokens.
-- The engine determines colour. The driver chooses a matching GUID, never re-rolls.
local A={}
function A.queue(trace)
    local q={ops={},next=1,defense={},hits={0,0},results={},resultIndex=1}
    for _,e in ipairs(trace) do
        if e.kind=='defense' then
            q.defense[e.challenge]={q.defense[e.challenge] and q.defense[e.challenge][1],e}
            q.defense[e.challenge][e.seat]=e
        end
        if e.kind=='return' and e.seat==1 and e.outcome then
            table.insert(q.results,{at=#q.ops+1,challenge=e.challenge,outcome=e.outcome})
        end
        if e.kind=='deposit' or e.kind=='extract' or e.kind=='return' then
            for u=1,e.n do
                table.insert(q.ops,{from=e.kind=='deposit' and 'bowl'..e.seat or
                    e.kind=='extract' and 'central' or 'tray'..e.seat,
                    to=e.kind=='deposit' and 'central' or
                    e.kind=='extract' and 'tray'..e.seat or 'bowl'..e.seat,
                    kind=e.kind,seat=e.seat,circle=e.circle,target=e.target,challenge=e.challenge,key=e.revision..'/'..e.index..'/'..u})
            end
        end
    end
    return q
end

local function contains(container,guid)
    for _,row in ipairs(container.getObjects()) do if row.guid==guid then return true end end
    return false
end
function A.reconcile(q,bags)
    if not q.pending then return 'idle' end
    local op=q.ops[q.next]
    local at
    for name,bag in pairs(bags) do
        if contains(bag,q.pending) then
            if at then return 'ambiguous' end
            at=name
        end
    end
    if at~=op.to then return 'uncertain' end
    if op.kind=='extract' and op.circle and op.circle>0 then q.hits[op.target]=op.circle end
    if op.kind=='return' then q.hits={0,0} end
    if q.inventory then q.inventory[q.pending]=op.to end
    q.pending=nil
    q.next=q.next+1
    return 'confirmed'
end
function A.step(q,bags,colors,checkpoint,present,origin)
    if q.pending then return 'reconcile' end
    local op=q.ops[q.next]
    if not op then return 'complete' end
    local src,dst=assert(bags[op.from]),assert(bags[op.to])
    assert(src.getGUID()~=dst.getGUID())
    local guid
    for _,row in ipairs(src.getObjects()) do
        if colors[row.guid]==op.seat then guid=row.guid; break end
    end
    if not guid then return 'missing' end
    for _,bag in pairs(bags) do
        if bag~=src and contains(bag,guid) then return 'ambiguous' end
    end
    if q.inventory and q.inventory[guid]~=op.from then return 'ambiguous' end
    q.pending=guid
    assert(checkpoint(q))
    local pos=origin and origin(op) or dst.getPosition()
    local once=false
    src.takeObject({guid=guid,position={pos.x,pos.y+2,pos.z},smooth=not origin,
        callback_function=function(obj)
            if once or q.pending~=guid or q.ops[q.next]~=op or obj.getGUID()~=guid then return end
            once=true
            local function finish()
                if q.pending==guid and q.ops[q.next]==op and not contains(dst,guid) then
                    dst.putObject(obj)
                end
            end
            if present and (op.circle or origin) then present(obj,op,finish) else finish() end
        end})
    return 'pending'
end
return A
