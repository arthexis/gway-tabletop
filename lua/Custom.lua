-- The builder prepends validated local definition and templates tables.
local index,number={},{}
for i,c in ipairs(definition.cards) do index[c.id]=c number[c.id]=i end
local masters=definition.rules=="masters"
local function other(color) return color=="White" and "Blue" or "White" end
local function random(s,n)
    s.seed=(s.seed*16807)%2147483647
    return 1+s.seed%n
end
local function emptyPlayer()
    return {hand={},field={},gold=0,wounds={}}
end
local function draw(s,p)
    local card=table.remove(s.codex)
    if card then table.insert(p.hand,card) end
end
local function newGame(seed)
    local s={seed=seed,codex={},burial={},bag={},White=emptyPlayer(),Blue=emptyPlayer(),
             phase=masters and "choose" or "turn",actor="White",turn="White",round=1}
    for _,c in ipairs(definition.cards) do table.insert(s.codex,c.id) end
    for i=#s.codex,2,-1 do
        local j=random(s,i)
        s.codex[i],s.codex[j]=s.codex[j],s.codex[i]
    end
    for i=1,definition.opening do draw(s,s.White) draw(s,s.Blue) end
    return s
end

local function tokens(text)
    local out={}
    for word in text:gmatch("%S+") do table.insert(out,word) end
    return out
end
local function wound(s,color,n)
    local w=s[color].wounds
    table.insert(w,n)
    if #w==definition.wounds then s.phase="finished" s.winner=other(color) end
end
local function resolve(s)
    local seen,winner={},nil
    while #s.bag>0 do
        local color=table.remove(s.bag,random(s,#s.bag))
        if seen[color] then winner=color break end
        seen[color]=true
    end
    local loser=winner and other(winner) or s.turn
    s.last=other(loser)
    s.phase,s.actor="turn",s.turn
    local available={}
    for n=1,definition.wounds do
        local used=false
        for _,k in ipairs(s[loser].wounds) do if k==n then used=true end end
        if not used then table.insert(available,n) end
    end
    wound(s,loser,available[random(s,#available)])
end

-- Validate the whole action before changing any zone.
local function apply(s,color,command)
    if s.actor~=color or s.phase=="finished" or #command>128 then return false end
    local p=s[color]
    local args=tokens(command)
    local action=table.remove(args,1)
    local id=args[1]
    if s.phase=="choose" then
        local n=tonumber(id)
        if action~="choose" or #args~=1 or not n or n%1~=0 or n<1 or n>definition.wounds then return false end
        wound(s,color,n)
        if color=="Blue" then s.phase="turn" end
        s.actor=other(color)
    elseif action=="respond" or action=="challenge" or action=="power" then
        local response=action=="respond"
        if (s.phase=="response")~=response or (not response and not id) then return false end
        local touched={}
        for _,key in ipairs(args) do
            if p.field[key]~=false or touched[key] then return false end
            touched[key]=true
        end
        for _,key in ipairs(args) do
            p.field[key]=true
            for i=1,index[key].power do table.insert(s.bag,color) end
        end
        if response then resolve(s)
        elseif action=="challenge" then s.phase,s.actor="response",other(color) end
    elseif s.phase~="turn" then return false
    elseif action=="draw" and not id and #s.codex>0 and not s.drew then
        draw(s,p)
        s.drew=masters
    elseif (action=="summon" or action=="bury") and #args==1 then
        local pos
        for i,k in ipairs(p.hand) do if k==id then pos=i end end
        if not pos then return false end
        if action=="summon" then
            if s.summoned or number[id]==nil then return false end
            p.field[id]=false
            s.summoned=masters
        else table.insert(s.burial,id) end
        table.remove(p.hand,pos)
    elseif action=="gold" and #args==1 and p.field[id]==false then
        p.field[id]=true
        p.gold=p.gold+1
    elseif action=="destroy" and #args==1 and p.field[id]~=nil then
        p.field[id]=nil
        table.insert(s.burial,id)
    elseif action=="end" and not id then
        s.turn,s.actor=other(color),other(color)
        s.drew,s.summoned=false,false
        s.round=s.round+1
        local nextPlayer=s[s.turn]
        for key,tapped in pairs(nextPlayer.field) do
            if masters and not tapped then nextPlayer.gold=nextPlayer.gold+1 end
            nextPlayer.field[key]=false
        end
    else return false end
    return true
end

local function conserved(s)
    local seen={}
    local function add(id)
        assert(index[id] and not seen[id])
        seen[id]=true
    end
    for _,id in ipairs(s.codex) do add(id) end
    for _,id in ipairs(s.burial) do add(id) end
    for _,p in ipairs({s.White,s.Blue}) do
        for _,id in ipairs(p.hand) do add(id) end
        for id in pairs(p.field) do add(id) end
    end
    for id in pairs(index) do assert(seen[id]) end
end

local function replay(log)
    assert(log.stamp==stamp and log.game==definition.id and log.version==1 and type(log.actions)=="table")
    assert(type(log.seed)=="number" and log.seed>=1 and log.seed<2147483647 and log.seed%1==0)
    local s=newGame(log.seed)
    for _,step in ipairs(log.actions) do assert(apply(s,step.color,step.command)) end
    conserved(s)
    return s
end

local state,log,seat,epoch,cache,queue
local function revision() return epoch.."-"..(#log.actions+1) end
local function reset()
    seat,cache,queue,epoch=nil,{},{ },""
    for i=1,4 do epoch=epoch..string.format("%08x",math.random(1,99999999)) end
end
local function hand(color)
    local result={}
    for _,id in ipairs(state[color].hand) do
        local c=index[id]
        table.insert(result,{id=id,power=c.power,effect=c.effect})
    end
    return {cards=result,wounds=state[color].wounds}
end
local function snapshot()
    local result={game=definition.id,phase=state.phase,actor=state.actor,turn=state.turn,
        round=state.round,codex=#state.codex,burial=#state.burial,winner=state.winner,last=state.last}
    for _,color in ipairs({"White","Blue"}) do
        local p=state[color]
        local field={}
        for id,tapped in pairs(p.field) do field[id]=tapped end
        result[color]={hand=#p.hand+#p.wounds,wounds=#p.wounds,gold=p.gold,field=field}
    end
    return result
end

-- Project public field cards only. Hidden zones remain local Lua state.
local visible={}
local function render()
    local wanted={}
    for _,color in ipairs({"White","Blue"}) do
        local ids={}
        for id in pairs(state[color].field) do table.insert(ids,id) end
        table.sort(ids)
        for i,id in ipairs(ids) do
            wanted[id]=true
            local pos={((i-1)%8-3.5)*4,1.1,(color=="White" and -1 or 1)*(3+math.floor((i-1)/8)*5)}
            local rot={0,state[color].field[id] and 90 or 180,0}
            local obj=visible[id]
            if not obj then
                local data=templates[number[id]]
                data.Locked=true
                data.GMNotes="gway:field:"..definition.id..":"..id
                obj=spawnObjectData({data=data,position=pos,rotation=rot})
                visible[id]=obj
                obj.interactable=false
            else obj.setPosition(pos) obj.setRotation(rot) end
        end
    end
    for id,obj in pairs(visible) do
        if not wanted[id] then obj.destruct() visible[id]=nil end
    end
end

function onLoad(saved)
    reset()
    state=nil
    log={stamp=stamp,version=1,game=definition.id,seed=math.random(1,99999999),actions={}}
    if saved and saved~="" then log=JSON.decode(saved) end
    state=replay(log)
    visible={}
    local prefix="gway:field:"..definition.id..":"
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and o.getGMNotes():sub(1,#prefix)==prefix then o.destruct() end
    end
    render()
end
function onSave() return JSON.encode(log) end

local function play(color,command)
    if not apply(state,color,command) then return false end
    table.insert(log.actions,{color=color,command=command})
    conserved(state)
    if not pcall(render) then printToAll("Reload to restore the field") end
    local v=snapshot()
    printToAll(v.phase.." / "..(v.winner or v.actor).." | Gold W/B "..v.White.gold.."/"..v.Blue.gold
        .." | Wounds W/B "..v.White.wounds.."/"..v.Blue.wounds)
    if v.last and command:match("^respond") then printToAll("Challenge winner: "..v.last) end
    return true
end

function onChat(message,sender)
    if message:sub(1,1)~="!" then return true end
    local command=message:sub(2)
    local color=sender.color
    if sender.host and command=="bridge off" then reset()
    elseif sender.host and command=="bridge Blue" and not Player.Blue.seated then
        reset()
        seat="Blue"
    elseif color=="White" or color=="Blue" then
        if command=="hand" then
            local p=hand(color)
            local labels={}
            for _,c in ipairs(p.cards) do table.insert(labels,c.id.." ("..c.power.."/"..c.effect..")") end
            printToColor(table.concat(labels," ").." | Wounds "..table.concat(p.wounds," "),color)
        elseif command=="state" then
            local s=snapshot()
            printToColor(s.phase.." / "..(s.winner or s.actor).." | Codex "..s.codex.." | Burial "..s.burial,color)
            for _,who in ipairs({"White","Blue"}) do
                local names={}
                for id,tapped in pairs(s[who].field) do table.insert(names,id..(tapped and "*" or "")) end
                printToColor(who.." "..table.concat(names," ").." | Gold "..s[who].gold.." | Wounds "..s[who].wounds,color)
            end
        elseif not play(color,command) then printToColor("Invalid action",color) end
    end
    return false
end

function onPlayerChangeColor() reset() end
function onExternalMessage(q)
    if type(q)~="table" or q.protocol~="gway-tabletop/1" or type(q.request_id)~="string"
        or #q.request_id~=32 or not q.request_id:match("^[a-f0-9]+$") then return end
    local id=q.request_id
    local function reply(result,err,rev)
        sendExternalMessage({protocol=q.protocol,action=q.action,request_id=id,
            result=result,error=err,revision=rev or revision()})
    end
    if q.action=="ping" then
        return sendExternalMessage({protocol=q.protocol,request_id=id,action="pong"})
    end
    if not seat or Player.Blue.seated then return reply(nil,"disabled") end
    if q.action=="game_state" then return reply(snapshot()) end
    if q.action=="game_hand" then return reply(hand(seat)) end
    if q.action~="game_play" or type(q.command)~="string" then return reply(nil,"invalid_arguments") end
    local old=cache[id]
    if old then
        if old.command~=q.command or old.rev~=q.revision then return reply(nil,"request_conflict") end
        return reply({accepted=true},nil,old.after)
    end
    if q.revision~=revision() then return reply(nil,"stale_revision") end
    if not play(seat,q.command) then return reply(nil,"invalid_arguments") end
    cache[id]={command=q.command,rev=q.revision,after=revision()}
    table.insert(queue,id)
    if #queue>128 then cache[table.remove(queue,1)]=nil end
    reply({accepted=true})
end
