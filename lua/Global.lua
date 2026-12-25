-- Install in a dedicated test save. Do not evaluate incoming code.
function onExternalMessage(data)
    if type(data) ~= "table" or data.protocol ~= "gway-tabletop/1"
        or data.action ~= "ping" then
        return
    end
    local id = data.request_id
    if type(id) ~= "string" or #id ~= 32 or not id:match("^[0-9a-f]+$") then
        return
    end
    sendExternalMessage({
        protocol = "gway-tabletop/1",
        request_id = id,
        action = "pong"
    })
end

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

function onSave()
    return playing and "playing" or "setup"
end

function onLoad(saved)
    playing = saved == "playing"
    local function option(title, include)
        addContextMenuItem(title, function(color)
            if not Player[color].host then return end
            configurePoker(include, function(err)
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
        printToColor("Poker: hand started", color)
    end)
    addContextMenuItem("Poker: end hand", function(color)
        if not Player[color].host or busy then return end
        local cards, err = setup()
        if not cards then return printToColor(err, color) end
        playing = false
        printToColor("Poker: setup", color)
    end)
end
