-- Standalone lab. No commands, chat, save writes or gameplay hooks.
local seats={"White","Blue"}
local focus={}
local function close(c)
    local f=focus[c]
    focus[c]=nil
    if f then UI.setAttribute(f.panel,"active","false") end
end

local function eligible(c,o)
    if c~="White" and c~="Blue" then return end
    local player=Player[c]
    if not player or not player.seated or not player.steam_id:match("^%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d$") then return end
    if not o or o.type~="Card" or o.is_face_down or o.spawning or o.held_by_color
        or player.getHoverObject()~=o then return end
    local guid=o.getGUID()
    if not lab.cards[guid] or getObjectFromGUID(guid)~=o then return end
    local owner
    local seatsToCheck={White=true,Blue=true}
    for _,seat in ipairs(Player.getAvailableColors()) do seatsToCheck[seat]=true end
    for seat in pairs(seatsToCheck) do
        local p=Player[seat]
        for i=1,p.getHandCount() do
            for _,card in ipairs(p.getHandObjects(i)) do
                if card==o then
                    if owner or seat~=c then return end
                    owner=seat
                end
            end
        end
    end
    if not owner and not o.resting then return end
    for _,zone in ipairs(o.getZones()) do
        if zone.type~="Hand" or not owner then return end
    end
    -- Only registered cards, after location and viewer checks.
    local id=lab.cards[guid]
    if o.getGMNotes()~="gway:game:masters:"..id then return end
    return c..id,player.steam_id,owner
end

function onLoad()
    focus={}
    UI.setXml(lab.xml,lab.assets)
end

function onScriptingButtonDown(index,c)
    if index~=1 or (c~="White" and c~="Blue") then return end
    close(c)
    if UI.loading then return end
    local o=Player[c].getHoverObject()
    local ok,panel,user,owner=pcall(eligible,c,o)
    if ok and panel then
        focus[c]={object=o,panel=panel,user=user,owner=owner}
        UI.setAttribute(panel,"active","true")
    end
end

function onScriptingButtonUp(index,c)
    if index==1 then close(c) end
end

function onObjectHover(c,o)
    if focus[c] and focus[c].object~=o then close(c) end
    if lab.preview and o and o.type=="Card" then onScriptingButtonDown(1,c) end
end

local function clear()
    for _,c in ipairs(seats) do close(c) end
end
function onPlayerChangeColor() clear() end
function onPlayerDisconnect() clear() end
function onObjectDestroy(o)
    for _,c in ipairs(seats) do
        if focus[c] and focus[c].object==o then close(c) end
    end
end
function onObjectPickUp(_,o) onObjectDestroy(o) end
function onObjectEnterContainer(_,o) onObjectDestroy(o) end
function onUpdate()
    for _,c in ipairs(seats) do
        local f=focus[c]
        if f then
            local ok,panel,user,owner=pcall(eligible,c,f.object)
            if not ok or panel~=f.panel or user~=f.user or owner~=f.owner then close(c) end
        end
    end
end
