-- One managed deck per test table. Card identity stays with the physical card.
local valid = {JOKER_RED=true, JOKER_BLACK=true}
for suit in string.gmatch("SHDC", ".") do
    for rank in string.gmatch("A 2 3 4 5 6 7 8 9 10 J Q K", "%S+") do
        valid[rank .. suit] = true
    end
end
local jokers = {"JOKER_RED", "JOKER_BLACK"}
local playing, busy = false, false

function pokerInventory()
    local cards = {}
    local function record(notes, obj, index)
        local id = (notes or ""):match("^gway:poker:(.*)$")
        if not id then return true end
        if not valid[id] or cards[id] then return false end
        cards[id] = {object=obj, index=index}
        return true
    end
    for _, obj in ipairs(getObjects()) do
        if obj.type == "Deck" then
            for _, item in ipairs(obj.getObjects()) do
                if not record(item.gm_notes, obj, item.index) then
                    return nil, "invalid_identity"
                end
            end
        elseif obj.type == "Card" and not record(obj.getGMNotes(), obj) then
            return nil, "invalid_identity"
        end
    end
    for id in pairs(valid) do
        if not cards[id] then return nil, "missing_card" end
    end
    return cards
end

local function setup()
    local cards, err = pokerInventory()
    if not cards then return nil, err end
    local deck = cards.AS.object
    if deck.type ~= "Deck" then return nil, "collect_cards_first" end
    local count = 0
    for id, card in pairs(cards) do
        if card.object.held_by_color or card.object.spawning then return nil, "moving" end
        if card.object == deck then
            count = count + 1
        elseif (id ~= jokers[1] and id ~= jokers[2]) or
                card.object.type ~= "Card" or not card.object.getLock() then
            return nil, "collect_cards_first"
        end
    end
    if count ~= deck.getQuantity() then return nil, "foreign_cards" end
    return cards
end

function configurePoker(include_jokers, done)
    if type(include_jokers) ~= "boolean" then return done("invalid_option") end
    if playing or busy then return done("locked") end
    busy = true
    local function finish(err)
        busy = false
        done(err)
    end
    local function step(i)
        local cards, err = setup()
        if not cards then return finish(err) end
        local deck = cards.AS.object
        if i > 2 then
            if deck.getQuantity() ~= (include_jokers and 54 or 52) then
                return finish("check_table")
            end
            return finish(nil)
        end
        local entry = cards[jokers[i]]
        if (entry.object == deck) == include_jokers then return step(i+1) end
        local settled = false
        local function advance(failure)
            if settled then return end
            settled = true
            if failure then return finish(failure) end
            Wait.frames(function() step(i+1) end, 3)
        end
        Wait.time(function() advance("timeout_check_table") end, 5)
        if include_jokers then
            entry.object.setLock(false)
            deck.putObject(entry.object)
            advance()
        else
            local p = deck.getPosition()
            deck.takeObject({
                index=entry.index, smooth=false, position={p.x+5+(i-1)*4,p.y,p.z},
                callback_function=function(card)
                    if settled then return end
                    if card.getGMNotes() ~= "gway:poker:" .. jokers[i] then
                        return advance("check_table")
                    end
                    card.setLock(true)
                    advance()
                end
            })
        end
    end
    step(1)
end


-- Local test controls. Always opt in again after loading a save.
local host, epoch, lastState, serial, receipts, history, view
local events, handles, generation, scheduled, pending, lastHandles
local boundHost
local function resetControls(color)
    boundHost=color and Player[color].steam_id
    host, epoch, lastState, serial, receipts, history = color, nil, nil, 0, {}, {}
    view = "player"
    events, handles, generation, scheduled, pending, lastHandles = {}, {}, {}, false, nil, {}
    if color then
        epoch = ""
        for i=1,4 do epoch=epoch .. string.format("%08x", math.random(1,99999999)) end
    end
end
resetControls(nil)

local reads = {poker="", events="", diagnostics="", order="deck", list="", snapshot="", inspect="deck", hand="player"}
local writes = {exchange="slots", shuffle="deck", cut="deck count", deal="deck player count",
    draw="deck x z", flip="card", move="card x z", collect=""}

local function hex(s, n)
    return type(s) == "string" and #s == n and s:match("^[a-f0-9]+$")
end

-- Five-card draw. Larger category first, then kickers in base 15.
local categories={"high_card","pair","two_pair","trips","straight","flush",
                  "full_house","quads","straight_flush","five_kind"}
local ranks={A=14,K=13,Q=12,J=11}
local function score(counts, suited)
    local groups, distinct, high, low={},0,0,15
    for r=14,2,-1 do
        local n=counts[r] or 0
        if n>0 then
            groups[n]=groups[n] or {}
            table.insert(groups[n],r)
            distinct=distinct+1
            high,low=math.max(high,r),math.min(low,r)
        end
    end
    local wheel=distinct==5 and counts[14] and counts[2] and counts[3] and counts[4] and counts[5]
    local straight=distinct==5 and (high-low==4 or wheel)
    local category=1
    if groups[5] then category=10
    elseif straight and suited then category=9
    elseif groups[4] then category=8
    elseif groups[3] and groups[2] then category=7
    elseif suited and distinct==5 then category=6
    elseif straight then category=5
    elseif groups[3] then category=4
    elseif groups[2] then category=#groups[2]==2 and 3 or 2 end
    local kickers={}
    if straight then kickers[1]=wheel and 5 or high
    else
        for n=5,1,-1 do
            for _,r in ipairs(groups[n] or {}) do table.insert(kickers,r) end
        end
    end
    local value=category
    for i=1,5 do value=value*15+(kickers[i] or 0) end
    return value,categories[category]
end

function pokerScore(ids)
    assert(#ids==5)
    local counts,suit,wild,seen={},nil,0,{}
    for _,id in ipairs(ids) do
        assert(valid[id] and not seen[id])
        seen[id]=true
        if id==jokers[1] or id==jokers[2] then wild=wild+1
        else
            local rank=id:sub(1,-2)
            local r=ranks[rank] or tonumber(rank)
            counts[r]=(counts[r] or 0)+1
            if suit==nil then suit=id:sub(-1)
            elseif suit~=id:sub(-1) then suit=false end
        end
    end
    local best,label=0,nil
    local function substitute(left,minimum)
        if left==0 then
            local value,name=score(counts,suit)
            if value>best then best,label=value,name end
            return
        end
        for r=minimum,14 do
            counts[r]=(counts[r] or 0)+1
            substitute(left-1,r)
            counts[r]=counts[r]-1
            if counts[r]==0 then counts[r]=nil end
        end
    end
    substitute(wild,2)
    return best,label
end

local duel
local function slots(text)
    if text=="keep" then return true end
    return type(text)=="string" and #text<=5 and text:match("^[1-5]+$")
        and not text:match("(%d)%1") and text:match("^1?2?3?4?5?$")
end

local function seatCards(s,color)
    local ids=s.hands[color]
    if not ids or #ids~=5 then return end
    table.sort(ids)
    for _,id in ipairs(ids) do
        if s.cards[id].group.deck then return end
    end
    return ids
end

-- Ignore hand positions and discard pile stacking. Check identities and stock order.
local function fingerprint(s)
    local stock=s.groups[duel.deck]
    local human,bot=seatCards(s,duel.human),seatCards(s,"Blue")
    if not stock or stock.owner or not stock.down or not human or not bot
        or s.active~=duel.size or Player.Blue.seated then return end
    for id in pairs(duel.out) do
        local g=s.cards[id].group
        if g.owner or g.reserve or not g.down or g==stock then return end
    end
    if stock.n+10+duel.discarded~=s.active then return end
    return stock.order.."|"..table.concat(human,",").."|"..table.concat(bot,",")
end

local function duelView(s)
    if not duel then return {phase="idle"} end
    if not duel.key or fingerprint(s)~=duel.key then return nil,"check_table" end
    local result={phase=duel.phase,active=duel.size}
    if duel.phase=="assistant" then result.assistant=s.hands.Blue end
    if duel.phase=="showdown" then
        result.human,result.assistant=s.hands[duel.human],s.hands.Blue
        local a,h
        a,result.assistant_rank=pokerScore(result.assistant)
        h,result.human_rank=pokerScore(result.human)
        result.winner=a==h and "tie" or (a>h and "assistant" or "human")
    end
    return result
end

local function ready(s,phase)
    local key=fingerprint(s)
    if not key then return false end
    duel.key,duel.phase=key,phase
    if phase=="human" then
        local labels={}
        for i,id in ipairs(s.hands[duel.human]) do labels[i]=i.."="..id end
        printToColor(table.concat(labels,"  ").." | !draw 13 or !draw keep",duel.human)
    elseif phase=="assistant" then
        printToColor("ChatGPT to draw",duel.human)
    else
        local r=duelView(s)
        printToAll("Human: "..table.concat(r.human," ").." ("..r.human_rank..") | ChatGPT: "
            ..table.concat(r.assistant," ").." ("..r.assistant_rank..") | "..r.winner)
    end
    return true
end

local function openDuel(s)
    local stock=s.cards.AS.group
    if playing or host~="White" or not s.hands.White or not s.hands.Blue
        or Player.Blue.seated or stock.n~=s.active or stock.owner or not stock.down then
        return nil,"check_table"
    end
    playing=true
    view="player"
    duel={human=host,deck=stock.guid,size=s.active,out={},discarded=0,phase="dealing"}
    stock.obj.shuffle()
    return function(now)
        local deck=now.groups[stock.guid]
        if not deck or deck.order==stock.order then return false end
        deck.obj.deal(5,"White")
        return function(nextState)
            if not seatCards(nextState,"White") then return false end
            nextState.groups[stock.guid].obj.deal(5,"Blue")
            return function(final) return ready(final,"human") end
        end
    end
end

local function exchange(s,actor,choice)
    if not duel or duel.phase~=actor or not duel.key or fingerprint(s)~=duel.key
        or not slots(choice) then return nil,"check_table" end
    local color=actor=="human" and duel.human or "Blue"
    local phase=actor=="human" and "assistant" or "showdown"
    if choice=="keep" then return ready(s,phase) end
    local ids=s.hands[color]
    local p=s.groups[duel.deck].p
    duel.key=nil
    local function discard(now,i)
        if i>#choice then
            now.groups[duel.deck].obj.deal(#choice,color)
            return function(final) return ready(final,phase) end
        end
        local id=ids[tonumber(choice:sub(i,i))]
        local obj=now.cards[id].object
        duel.out[id]=true
        duel.discarded=duel.discarded+1
        obj.setRotation({0,180,180})
        obj.setPosition({p.x-6,p.y+2,p.z})
        return function(nextState)
            local g=nextState.cards[id].group
            if g.owner or not g.down then return false end
            return discard(nextState,i+1)
        end
    end
    return discard(s,1)
end

local function signature(q)
    local keys = reads[q.action] or writes[q.action]
    if not keys then return end
    if writes[q.action] then keys = keys .. " revision" end
    local allowed = {protocol=true, request_id=true, action=true}
    local parts = {q.action}
    for key in keys:gmatch("%S+") do
        local v = q[key]
        if key == "deck" or key == "card" then
            if not hex(v,6) then return end
        elseif key=="slots" then
            if not slots(v) then return end
        elseif key == "player" then
            if type(v) ~= "string" or #v > 12 or not v:match("^%u%l+$") then return end
        elseif key == "revision" then
            if type(v) ~= "string" or #v > 48 or not v:match("^[a-f0-9]+%-%d+$") then return end
        elseif key == "count" then
            if type(v) ~= "number" or v%1 ~= 0 or v < 1 or v > 54 then return end
        elseif type(v) ~= "number" or not (v >= -40 and v <= 40) then return end
        allowed[key] = true
        table.insert(parts,tostring(v))
    end
    for key in pairs(q) do if not allowed[key] then return end end
    return table.concat(parts,":")
end

local function scan()
    local cards, err = pokerInventory()
    if not cards then return nil,err end
    local owners, hands = {}, {}
    for _, color in ipairs(Player.getAvailableColors()) do
        hands[color] = {}
        for i=1,Player[color].getHandCount() do
            for _,obj in ipairs(Player[color].getHandObjects(i)) do
                local guid = obj.getGUID()
                if owners[guid] and owners[guid] ~= color then return nil,"overlapping_hands" end
                owners[guid] = color
            end
        end
    end
    local state = {groups={}, cards=cards, hands=hands, active=0, piles={}, loose={}}
    local parts = {tostring(playing)}
    for id,entry in pairs(cards) do
        local o = entry.object
        local guid = o.getGUID()
        if o.spawning or o.held_by_color or o.resting == false and not owners[guid] and not o.getLock() then
            return nil,"moving"
        end
        local g = state.groups[guid]
        if not g then
            g = {obj=o, guid=guid, owner=owners[guid], ids={}, n=0, down=o.is_face_down,
                 p=o.getPosition(), deck=o.type=="Deck"}
            state.groups[guid] = g
        end
        if g.obj ~= o then return nil,"moving" end
        local index = (entry.index or 0)+1
        if g.ids[index] then return nil,"invalid_index" end
        g.ids[index], g.n = id, g.n+1
        entry.group = g
    end
    for guid,g in pairs(state.groups) do
        if g.deck and g.n ~= g.obj.getQuantity() then return nil,"foreign_cards" end
        g.order = table.concat(g.ids,",",1,g.n)
        g.reserve = not g.deck and not g.owner and g.obj.getLock()
            and (g.order == jokers[1] or g.order == jokers[2])
        if not g.reserve then
            if g.obj.getLock() then return nil,"locked_object" end
            state.active = state.active+g.n
            if g.owner then
                for _,id in ipairs(g.ids) do table.insert(hands[g.owner],id) end
            elseif g.deck then
                state.piles[guid] = g.n
            else
                local hidden = g.down ~= false
                for _,zone in ipairs(g.obj.getZones()) do
                    if zone.type ~= "Scripting" then hidden=true end
                end
                state.loose[guid] = hidden and "hidden" or g.order
                table.insert(parts, guid .. ":" .. tostring(hidden))
            end
        end
        table.insert(parts, string.format("%s:%s:%s:%s:%s:%.2f:%.2f",guid,g.order,
            g.owner or "-",tostring(g.down),tostring(g.reserve),g.p.x,g.p.z))
    end
    if state.active == 53 then return nil,"check_reserve" end
    table.sort(parts)
    state.key = table.concat(parts,"|")
    return state
end

-- Only fixed categories and sequence numbers ever enter the public history.
local function revision(state, kind)
    if kind or lastState ~= state.key then
        serial, lastState = serial+1, state.key
        local label = kind or (serial==1 and "sync" or pending or "reconcile")
        table.insert(events, {seq=serial, kind=label})
        if #events>32 then table.remove(events,1) end
        lastHandles, handles = handles, {}
        for guid in pairs(state.loose) do
            local token
            repeat
                token=string.format("%06x",math.random(0,16777215))
            until not handles[token] and not lastHandles[token] and not state.groups[token]
            handles[token]=guid
        end
    end
    pending=nil
    return epoch .. "-" .. serial
end

-- Debounce bursts from the physics engine. Never keep a background poll alive.
local function changed(kind)
    if not host or busy then return end
    pending = pending and "reconcile" or kind
    if scheduled then return end
    scheduled=true
    local session=generation
    local function settle(remaining)
        if session~=generation then return end
        if busy or not pending then scheduled=false return end
        local ok,state=pcall(scan)
        if ok and state then
            revision(state)
        elseif remaining>0 then
            Wait.frames(function() settle(remaining-1) end, 6)
            return
        else
            lastState=nil
        end
        scheduled=false
    end
    Wait.frames(function() settle(8) end, 3)
end

function onObjectDrop() changed("drop") end
function onObjectRandomize() changed("randomize") end
function onObjectEnterContainer() changed("group") end
function onObjectLeaveContainer() changed("split") end
function onObjectEnterZone() changed("zone") end
function onObjectLeaveZone() changed("zone") end
function onObjectDestroy() changed("reconcile") end
function onObjectSpawn() changed("reconcile") end

local function publicCards(s)
    local visible={}
    for token,guid in pairs(handles) do visible[token]=s.loose[guid] end
    return visible
end

local function summary(s)
    local counts = {}
    for color,ids in pairs(s.hands) do if #ids > 0 then counts[color]=#ids end end
    return {active=s.active, reserve=54-s.active, decks=s.piles, cards=publicCards(s),
            hands=counts, playing=playing}
end

local function read(q,s)
    if q.action=="poker" then return duelView(s) end
    if q.action=="events" then
        local page={}
        for i,e in ipairs(events) do page[i]={seq=e.seq,kind=e.kind} end
        return {entries=page, truncated=serial>#page}
    end
    if q.action=="diagnostics" then
        if view~="developer" then return nil,"forbidden" end
        return {active=s.active, retained=#history, sequence=serial}
    end
    if q.action == "snapshot" then return summary(s) end
    if q.action == "list" then return {decks=s.piles} end
    if q.action == "hand" then
        if (view=="player" and q.player ~= host) or not s.hands[q.player] then return nil,"forbidden" end
        return {cards=s.hands[q.player], count=#s.hands[q.player]}
    end
    local g = s.groups[q.deck]
    if not g or not g.deck or g.owner then return nil,"unknown_deck" end
    local result = {count=g.n, face_down=g.down}
    if q.action=="order" then
        if view=="player" then return nil,"order_disabled" end
        result.order=g.ids
    end
    return result
end

local function near(g,q)
    return math.abs(g.p.x-q.x)<0.4 and math.abs(g.p.z-q.z)<0.4
end

-- Start a native operation once. Poll only its postcondition, never replay it.
local function start(q,s)
    local a = q.action
    if a=="openDuel" then return openDuel(s) end
    if a=="humanDraw" then return exchange(s,"human",q.slots) end
    if a=="exchange" then return exchange(s,"assistant",q.slots) end
    if a == "collect" then
        local function join(now)
            local first, second
            for _,g in pairs(now.groups) do
                if not g.reserve then
                    if not first or (not g.owner and (first.owner or g.n>first.n)) then
                        second, first = first, g
                    else second = g end
                end
            end
            if first.owner then return nil,"place_one_card_on_table" end
            if not second then return true end
            local id, other = first.ids[1], second.ids[1]
            first.obj.putObject(second.obj)
            return function(nextState)
                if nextState.cards[id].group ~= nextState.cards[other].group then return false end
                return join(nextState)
            end
        end
        return join(s)
    end
    local g = s.groups[q.deck or handles[q.card]]
    if not g or g.owner or g.reserve or g.deck ~= (q.deck ~= nil) then
        return nil,"unknown_target"
    end
    local o = g.obj
    if a == "flip" then
        o.flip()
        return function(now)
            local c = now.cards[g.order].group
            return not c.deck and not c.owner and c.down ~= g.down
        end
    elseif a == "move" or a == "draw" then
        local pos = {q.x, g.p.y+1, q.z}
        if a == "move" then o.setPosition(pos)
        else o.takeObject({position=pos, smooth=false, top=true}) end
        return function(now)
            for _,id in ipairs(g.ids) do
                local c = now.cards[id].group
                if not c.deck and not c.owner and near(c,q) then
                    if a=="move" then return true end
                    local rest
                    for _,key in ipairs(g.ids) do
                        if key ~= id then rest=now.cards[key].group break end
                    end
                    return rest.n==g.n-1 and not rest.owner
                end
            end
            return false
        end
    elseif a == "shuffle" then
        o.shuffle()
        return function(now)
            local d = now.groups[g.guid]
            return d and d.n==g.n and d.order~=g.order
        end
    elseif a == "cut" then
        if q.count<2 or q.count>g.n-2 then return nil,"invalid_count" end
        o.cut(q.count)
        return function(now)
            local sizes = {}
            for _,id in ipairs(g.ids) do
                local d=now.cards[id].group
                if d.owner or not d.deck then return false end
                sizes[d.guid]=d.n
            end
            local first,n=next(sizes)
            local second,m=next(sizes,first)
            return second and not next(sizes,second) and n+m==g.n and
                (n==q.count or m==q.count)
        end
    elseif a == "deal" then
        if not s.hands[q.player] or Player[q.player].getHandCount()<1 then
            return nil,"unknown_hand"
        end
        if q.count>g.n then return nil,"invalid_count" end
        o.deal(q.count,q.player)
        return function(now)
            local n=0
            for _,id in ipairs(g.ids) do
                if now.cards[id].group.owner==q.player then n=n+1 end
            end
            return n==q.count and #now.hands[q.player]==#s.hands[q.player]+n
        end
    end
end

local function validHost()
    return host and type(boundHost)=="string" and boundHost:match("^[1-9]%d+$")
        and Player[host].host and Player[host].steam_id==boundHost
end

function onPlayerChangeColor()
    if host then
        resetControls(nil)
        busy=false
    end
end

function onPlayerDisconnect() onPlayerChangeColor() end
function onPlayerConnect() onPlayerChangeColor() end

local function execute(q, sig, initial, reply)
    busy = true
    local finished, session = false, generation
    local function finish(err, state)
        if finished or session~=generation then return end
        finished, busy = true, false
        if err then lastState = nil end
        local result, rev
        if state then
            rev = revision(state,"operation")
            result = {active=state.active, verified=true}
        end
        receipts[q.request_id] = {sig=sig, result=result, rev=rev, err=err}
        table.insert(history,q.request_id)
        if #history>128 then receipts[table.remove(history,1)] = nil end
        reply(result,err,rev)
    end
    local ok, check, err = pcall(start,q,initial)
    if not ok then return finish("check_table") end
    if not check then return finish(err or "check_table") end
    if check==true then return finish(nil,initial) end
    Wait.time(function() finish("timeout_check_table") end,20)
    local previous
    local function verify()
        if finished or session~=generation then return end
        local scanned, now = pcall(scan)
        if not scanned then return finish("check_table") end
        if not validHost() then return finish("disabled") end
        if now and now.active==initial.active and previous==now.key then
            local success, result, failure = pcall(check,now)
            if not success then return finish("check_table") end
            if failure then return finish(failure) end
            if result==true then return finish(nil,now) end
            if type(result)=="function" then check, now=result,nil end
        end
        previous = now and now.key
        Wait.frames(verify,3)
    end
    Wait.frames(verify,3)
end

function onExternalMessage(q)
    if type(q)~="table" or q.protocol~="gway-tabletop/1" or not hex(q.request_id,32) then return end
    if q.action=="ping" then
        return sendExternalMessage({protocol=q.protocol,request_id=q.request_id,action="pong"})
    end
    if q.action=="game_state" or q.action=="game_hand" or q.action=="game_play" then
        return sendExternalMessage({protocol=q.protocol,action=q.action,request_id=q.request_id,error="disabled"})
    end
    if type(q.action)~="string" or not (reads[q.action] or writes[q.action]) then return end
    local function reply(result,err,rev)
        sendExternalMessage({protocol=q.protocol,request_id=q.request_id,action=q.action,
                             result=result,error=err,revision=rev})
    end
    if not validHost() then return reply(nil,"disabled") end
    if duel and q.action~="poker" and q.action~="exchange" then
        return reply(nil,"forbidden")
    end
    local sig = signature(q)
    if not sig then return reply(nil,"invalid_arguments") end
    local old = receipts[q.request_id]
    if old then
        if sig~=old.sig then return reply(nil,"request_conflict") end
        return reply(old.result,old.err,old.rev)
    end
    if busy then return reply(nil,"busy") end
    local ok, state, err = pcall(scan)
    if not ok then return reply(nil,"check_table") end
    if not state then lastState=nil return reply(nil,err) end
    local rev=revision(state)
    if reads[q.action] then
        local result, failure=read(q,state)
        return reply(result,failure,rev)
    end
    if q.revision~=rev then return reply(nil,"stale_revision",rev) end
    execute(q,sig,state,reply)
end

local function localPlay(action,color,choice)
    if busy or host~=color or not Player[color].host then return end
    local s,err=scan()
    if not s then return printToColor(err,color) end
    local q={action=action,slots=choice,request_id="local-"..serial}
    execute(q,action,s,function(_,failure)
        if failure then printToColor(failure,color)
        elseif action=="collect" then
            duel,playing=nil,false
            resetControls(color)
            printToColor("Collected. Player view restored.",color)
        end
    end)
end

-- Native index hypothesis and visual verification procedure are in README.
-- Never infer rank from stack position, nickname, or transient GUID.
local native = {
    [0]="KC","QC","JC","AC","10C","KD","QD","JD","AD","10D",
    "9C","8C","7C","6C","5C","9D","8D","7D","6D","5D",
    "4C","3C","2C","3D","2D","4D","5S","4S","3S","2S",
    "KH","QH","JH","AH","10H","KS","QS","JS","AS","10S",
    "9H","8H","7H","6H","5H","9S","8S","7S","6S","4H","3H","2H"
}

local function plain(data)
    return type(data)=="table" and (not data.CustomDeck or next(data.CustomDeck)==nil)
        and (data.LuaScript or "")=="" and (data.GMNotes or "")==""
        and (not data.States or next(data.States)==nil)
end

local function nativeCopy(source)
    local data=source.getData()
    local n=source.getQuantity()
    if not plain(data) or data.Name~="Deck" or (n~=52 and n~=54)
        or type(data.ContainedObjects)~="table" or #data.ContainedObjects~=n
        or type(data.DeckIDs)~="table" or #data.DeckIDs~=n then return end

    -- Build clean native records. No copied GUIDs, scripts, labels or URLs.
    local copy={Name="Deck",Transform=data.Transform,Nickname="GWay Native Poker",
                DeckIDs={},ContainedObjects={}}
    local used, wild={},0
    local function append(number,id,transform)
        if not valid[id] or used[id] then return false end
        used[id]=true
        table.insert(copy.DeckIDs,number)
        table.insert(copy.ContainedObjects,{Name="Card",CardID=number,
            Transform=transform,GMNotes="gway:poker:"..id})
        return true
    end
    for i,c in ipairs(data.ContainedObjects) do
        if not plain(c) or c.Name~="Card" or data.DeckIDs[i]~=c.CardID then return end
        local id=native[c.CardID]
        if c.CardID==52 or c.CardID==53 then
            wild=wild+1
            if c.CardID==53 then id=jokers[2]
            elseif used[jokers[1]] then id=jokers[2]
            else id=jokers[1] end
        end
        if not append(c.CardID,id,c.Transform) then return end
    end
    if n==52 and wild==0 then
        -- Some stock decks have only one joker graphic. Identity lives in GM Notes.
        for _,id in ipairs(jokers) do append(52,id,data.ContainedObjects[1].Transform) end
    end
    for id in pairs(valid) do if not used[id] then return end end
    return copy
end

local function hasManagedSet()
    local function marked(notes) return (notes or ""):match("^gway:poker:") end
    for _,o in ipairs(getObjects()) do
        if o.type=="Card" and marked(o.getGMNotes()) then return true end
        if o.type=="Deck" then
            for _,item in ipairs(o.getObjects()) do
                if marked(item.gm_notes) then return true end
            end
        end
    end
    return false
end

local function adoptNative(color)
    if not Player[color].host or busy or playing or duel then return end
    local selection=Player[color].getSelectedObjects()
    local source=selection[1]
    if #selection~=1 or source.type~="Deck" or source.held_by_color or source.spawning
        or not source.resting then
        return printToColor("Select one resting native poker deck",color)
    end
    if hasManagedSet() then return printToColor("Managed cards already present",color) end
    local ok,data=pcall(nativeCopy,source)
    if not ok or not data then return printToColor("Unsupported native deck",color) end
    local p=source.getPosition()
    local target={x=p.x+8,y=p.y+2,z=p.z}
    for _,o in ipairs(getObjects()) do
        local pos=o.getPosition()
        if math.abs(pos.x-target.x)<3 and math.abs(pos.z-target.z)<4 then
            return printToColor("Clear space to the right of the source",color)
        end
    end
    resetControls(nil)
    busy=true
    local session,completed=generation,false
    local function finish(text)
        if completed or session~=generation or not busy then return end
        completed=true
        busy=false
        printToColor(text,color)
    end
    local function verify(deck)
        if completed or session~=generation or not busy then return end
        local success,cards=pcall(setup)
        if success and cards and cards.AS.object==deck and deck.getQuantity()==54 then
            finish("GWay Native Poker: 54 cards. Check faces before enabling the bridge.")
        else
            finish("Check the spawned deck. Source unchanged.")
        end
    end
    local spawning=pcall(spawnObjectData,{data=data,position=target,
        rotation={0,180,180},callback_function=function(deck)
            Wait.frames(function() verify(deck) end,3)
        end})
    if not spawning then return finish("Native spawn failed. Check table.") end
    Wait.time(function()
        if session==generation and busy then finish("Native spawn timed out. Check table.") end
    end,10)
end

local function checkFace(color)
    if not Player[color].host then return end
    local function reject(reason) printToColor("!face: "..reason,color) end
    if busy then return reject("Operation in progress.") end
    if duel then return reject("Duel active or interrupted.") end
    if playing then return reject("Hand in progress.") end
    if host then return reject("Local bridge enabled.") end
    local selected=Player[color].getSelectedObjects()
    if #selected==0 then return reject("Nothing selected. Drag a box around one card.") end
    if #selected>1 then return reject("Multiple objects selected.") end
    local card=selected[1]
    if card.type~="Card" then return reject("Select a loose card.") end
    if card.is_face_down then return reject("Card is face down.") end
    if not card.resting then return reject("Card is not resting.") end
    for _,seat in ipairs(Player.getAvailableColors()) do
        for i=1,Player[seat].getHandCount() do
            for _,held in ipairs(Player[seat].getHandObjects(i)) do
                if held==card then return reject("Card is in a hand.") end
            end
        end
    end
    if #card.getZones()>0 then return reject("Card is inside a zone.") end
    local id=card.getGMNotes():match("^gway:poker:(.+)$")
    if not valid[id] then return reject("No valid GWay poker identity.") end
    printToColor("Expected: "..id.." | CardID "..tostring(card.getData().CardID),color)
end

function onChat(message,sender)
    if message=="!adopt" then adoptNative(sender.color) return false end
    if message=="!face" then checkFace(sender.color) return false end
    if message:sub(1,5)~="!draw" then return true end
    local choice=message:match("^!draw (%S+)$")
    if duel and duel.phase=="human" and slots(choice) then
        localPlay("humanDraw",sender.color,choice)
    end
    return false
end

function onSave()
    if duel then return "interrupted" end
    return playing and "playing" or "setup"
end

function onLoad(saved)
    busy=false
    duel = nil
    if saved=="interrupted" then duel={phase="interrupted"} end
    playing = saved == "playing" or duel~=nil
    addContextMenuItem("Poker: adopt native copy",adoptNative)
    addContextMenuItem("Poker: play ChatGPT",function(color)
        if not duel then localPlay("openDuel",color) end
    end)
    addContextMenuItem("Poker: collect or abort",function(color)
        if duel then localPlay("collect",color) end
    end)
    resetControls(nil)
    addContextMenuItem("Poker: toggle local bridge", function(color)
        if busy or not Player[color].host then return end
        if host then resetControls(nil) else resetControls(color) end
        printToColor(host and "Local bridge enabled" or "Local bridge disabled",color)
    end)
    local function mode(name)
        addContextMenuItem("Poker: view " .. name, function(color)
            if duel or busy or host~=color or not Player[color].host then return end
            view=name
            printToColor("Local bridge view: " .. name,color)
        end)
    end
    mode("player")
    mode("referee")
    mode("developer")
    addContextMenuItem("Poker: resync",function(color)
        if busy or host~=color or not Player[color].host then return end
        lastState=nil
        changed("sync")
    end)
    local function option(title, include)
        addContextMenuItem(title, function(color)
            if not Player[color].host then return end
            configurePoker(include, function(err)
                changed("setup")
                printToColor(err or title, color)
            end)
        end)
    end
    option("Poker: 54 cards", true)
    option("Poker: 52 cards", false)
    addContextMenuItem("Poker: begin hand", function(color)
        if not Player[color].host or busy or playing then return end
        local cards, err = setup()
        if not cards or cards.AS.object.getQuantity() == 53 then
            return printToColor(err or "check_table", color)
        end
        playing = true
        changed("setup")
        printToColor("Poker: hand started", color)
    end)
    addContextMenuItem("Poker: end hand", function(color)
        if duel or not Player[color].host or busy then return end
        local cards, err = setup()
        if not cards then return printToColor(err, color) end
        playing = false
        changed("setup")
        printToColor("Poker: setup", color)
    end)
end
