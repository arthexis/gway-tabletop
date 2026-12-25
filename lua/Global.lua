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
local function resetControls(color)
    host, epoch, lastState, serial, receipts, history = color, nil, nil, 0, {}, {}
    view = "player"
    events, handles, generation, scheduled, pending, lastHandles = {}, {}, {}, false, nil, {}
    if color then
        epoch = ""
        for i=1,4 do epoch=epoch .. string.format("%08x", math.random(1,99999999)) end
    end
end
resetControls(nil)

local reads = {events="", diagnostics="", order="deck", list="", snapshot="", inspect="deck", hand="player"}
local writes = {shuffle="deck", cut="deck count", deal="deck player count",
    draw="deck x z", flip="card", move="card x z", collect=""}

local function hex(s, n)
    return type(s) == "string" and #s == n and s:match("^[a-f0-9]+$")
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

function onPlayerChangeColor()
    if host and not Player[host].host then
        resetControls(nil)
        busy=false
    end
end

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
        if not host or not Player[host].host then return finish("disabled") end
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
    if type(q.action)~="string" or not (reads[q.action] or writes[q.action]) then return end
    local function reply(result,err,rev)
        sendExternalMessage({protocol=q.protocol,request_id=q.request_id,action=q.action,
                             result=result,error=err,revision=rev})
    end
    if not host or not Player[host].host then return reply(nil,"disabled") end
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

function onSave()
    return playing and "playing" or "setup"
end

function onLoad(saved)
    busy=false
    playing = saved == "playing"
    resetControls(nil)
    addContextMenuItem("Poker: toggle local bridge", function(color)
        if busy or not Player[color].host then return end
        if host then resetControls(nil) else resetControls(color) end
        printToColor(host and "Local bridge enabled" or "Local bridge disabled",color)
    end)
    local function mode(name)
        addContextMenuItem("Poker: view " .. name, function(color)
            if busy or host~=color or not Player[color].host then return end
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
        if not Player[color].host or busy then return end
        local cards, err = setup()
        if not cards then return printToColor(err, color) end
        playing = false
        changed("setup")
        printToColor("Poker: setup", color)
    end)
end
