-- Standalone Global for a dedicated utility table. Never paste over another Global.
local protocol="gway-tabletop/1"
local title="GWay Rules"
local enabled,epoch,seq,cache,owned,shareTurns
local function reset(active)
    enabled,seq,cache,owned,shareTurns=active,0,{},nil,false
    epoch=""
    for i=1,4 do epoch=epoch..string.format("%08x",math.random(1,99999999)) end
end
function onLoad() reset(false) end
function onPlayerChangeColor() reset(false) end
function onPlayerDisconnect() reset(false) end
function onChat(message,p)
    if message=="!table turns on" or message=="!table turns off" then
        if p.host and enabled then shareTurns=message=="!table turns on" end
        return false
    end
    if message~="!table on" and message~="!table off" then return true end
    if p.host then reset(message=="!table on") end
    return false
end
local function plain(s)
    return type(s)=="string" and #s>0 and #s<=240 and s:find("%S")
        and not s:find("[%c%[%]<>]") and not s:find("\226\128[\168-\174]")
end
local function page()
    local found
    for _,tab in pairs(Notes.getNotebookTabs()) do
        if tab.color=="Grey" and tab.title==title then
            if found or not owned or tab.index~=owned.index
                or tab.body~=owned.body then return nil,"forbidden" end
            found=tab
        end
    end
    if not found and owned then return nil,"forbidden" end
    return found
end
local seats={White=true,Brown=true,Red=true,Orange=true,Yellow=true,Green=true,
             Teal=true,Blue=true,Purple=true,Pink=true}
local function nativeTurn()
    if Turns.enable==false then return {state="disabled"} end
    if Turns.enable==true then
        local color=Turns.turn_color
        if seats[color] then return {state="active",color=color} end
    end
    return {state="unknown"}
end
local function inventory()
    local held={}
    for _,color in ipairs(Player.getAvailableColors()) do
        local p=Player[color]
        for i=1,p.getHandCount() do
            for _,obj in ipairs(p.getHandObjects(i)) do held[obj]=true end
        end
    end
    local counts={cards=0,decks=0,zones=0,pieces=0}
    for _,o in ipairs(getObjectsWithTag("GWayPublic")) do
        -- Only opt-in objects on the open table. Never traverse a container.
        if o.type=="Scripting" then counts.zones=counts.zones+1
        elseif (o.type=="Card" or o.type=="Deck" or o.type=="Figurine")
            and not held[o] and o.resting and not o.held_by_color and o.is_face_down==false
            and next(o.getZones())==nil and o.use_hands==false then
            local key=({Card="cards",Deck="decks",Figurine="pieces"})[o.type]
            counts[key]=counts[key]+1
        end
    end
    if shareTurns then
        local ok,turn=pcall(nativeTurn)
        counts.native_turn=ok and turn or {state="unknown"}
    end
    return counts
end
function onExternalMessage(q)
    if type(q)~="table" or q.protocol~=protocol or type(q.request_id)~="string"
        or #q.request_id~=32 or not q.request_id:match("^[a-f0-9]+$") then return end
    local id,a=q.request_id,q.action
    local function rev() return epoch.."-"..seq end
    local function reply(result,err,revision)
        sendExternalMessage({protocol=protocol,action=a,request_id=id,
            result=result,error=err,revision=revision or rev()})
    end
    if a=="ping" then
        return sendExternalMessage({protocol=protocol,action="pong",request_id=id})
    end
    local write=a=="chat_announce" or a=="notebook_write"
    for k in pairs(q) do
        if k~="protocol" and k~="action" and k~="request_id"
            and not (write and (k=="revision" or k=="text")) then
            return reply(nil,"invalid_arguments")
        end
    end
    if a=="table_status" then return reply({enabled=enabled}) end
    if not enabled then return reply(nil,"disabled") end
    if a=="table_inventory" then return reply(inventory()) end
    if a=="notebook_read" then
        local tab,err=page()
        if err then return reply(nil,err) end
        return reply({exists=tab~=nil,body=tab and tab.body or ""})
    end
    if not write or not plain(q.text) then return reply(nil,"invalid_arguments") end
    local old=cache[id]
    if old then
        if old.action~=a or old.text~=q.text or old.before~=q.revision then
            return reply(nil,"request_conflict")
        end
        return reply(old.result,old.error,old.after)
    end
    if q.revision~=rev() then return reply(nil,"stale_revision") end
    if seq>=128 then return reply(nil,"disabled") end
    local tab,err
    if a=="notebook_write" then
        tab,err=page()
        if err then return reply(nil,err) end
    end
    seq=seq+1
    local receipt={action=a,text=q.text,before=q.revision,after=rev(),error="outcome_unknown"}
    cache[id]=receipt
    local ok=pcall(function()
        if a=="chat_announce" then
            printToAll("GWay · "..q.text)
        else
            local index
            if tab then
                index=tab.index
                Notes.editNotebookTab({index=index,body=q.text})
            else
                index=Notes.addNotebookTab({title=title,color="Grey",body=q.text})
                assert(type(index)=="number" and index>=0)
            end
            owned={index=index,body=q.text}
            assert(page())
        end
    end)
    if ok then receipt.result={accepted=true} receipt.error=nil end
    reply(receipt.result,receipt.error)
end
