-- Only for the generated solo/lab scene. No hand queries and no remote interface.
local seats = {White=true, Blue=true}
local ready, selected, generation = {}, {}, 0
local active, running = nil, false
local pace = 1
local reserve = {White=0, Blue=0}
local slots = {White=1,Blue=1}
local marks = {White={},Blue={}}
local shields = {White=3,Blue=3}
local filled = {White=0,Blue=0}
local seconds = {challenge=1.55, destroy=1.9, double_wound=1.75, discard=1.35,
                 master=1.35, card=1.35, power=5.2}
local function say(text)
    UI.setAttribute("story", "text", text)
end
local function clear()
    if not active then return end
    local source, target = getObjectFromGUID(active.source), getObjectFromGUID(active.target)
    if source then source.setVectorLines({}) source.highlightOff() end
    if target then target.highlightOff() end
    active = nil
end
local function later(delay, callback)
    local stamp = generation
    Wait.time(function() if stamp == generation then callback() end end, delay)
end
local function arrow(source, target)
    local a,b = source.getPosition(),target.getPosition()
    local dx,dz = b.x-a.x,b.z-a.z
    local length = math.sqrt(dx*dx+dz*dz)
    if length < .3 then source.setVectorLines({}) return end
    local ux,uz = dx/length,dz/length
    local head = math.min(length * .22, .8)
    local y = math.max(a.y,b.y)+.23
    local function point(x,z) return source.positionToLocal({x=x,y=y,z=z}) end
    local start,tip = point(a.x,a.z),point(b.x,b.z)
    local left = point(b.x-head*ux-head*.55*uz,b.z-head*uz+head*.55*ux)
    local right = point(b.x-head*ux+head*.55*uz,b.z-head*uz-head*.55*ux)
    local color = {1,.72,.22}
    source.setVectorLines({{points={start,tip},color=color,thickness=.11},
                           {points={left,tip,right},color=color,thickness=.11}})
end
local function follow(stamp, index)
    if stamp ~= generation or not active or active.index ~= index then return end
    local a,b = getObjectFromGUID(active.source),getObjectFromGUID(active.target)
    if not a or not b then clear() return end
    arrow(a,b)
    Wait.frames(function() follow(stamp,index) end, 1)
end
local function board()
    local lines = {}
    local function line(points,color)
        lines[#lines+1]={points=points,color=color,thickness=.05}
    end
    for _,color in ipairs({"White","Blue"}) do
        local z=color=="White" and 7 or -7
        for i=1,slots[color] do
            local x=(i-(slots[color]+1)/2)*2.5
            line({{x-1,.07,z-1.4},{x+1,.07,z-1.4},{x+1,.07,z+1.4},
                  {x-1,.07,z+1.4},{x-1,.07,z-1.4}},
                 marks[color][i] and {1,.72,.22} or {.66,.78,.88})
        end
        for i=1,shields[color] do
            local x=5+(i-1)*.82
            local circle={}
            for j=0,24 do
                local angle=j*math.pi/12
                circle[#circle+1]={x+.31*math.cos(angle),.08,z+.31*math.sin(angle)}
            end
            line(circle,i<=filled[color] and {1,.64,.18} or {.66,.78,.88})
        end
    end
    Global.setVectorLines(lines)
end
local function run(index)
    clear()
    local event = visualEvents[index]
    if not event then running=false say("Demostración terminada") return end
    local beat = math.max(event.kind=="power" and 4.5 or 1.15, seconds[event.kind]*pace)
    local source,target = getObjectFromGUID(event.source),getObjectFromGUID(event.target)
    say(tostring(index).." / "..#visualEvents.."   "..event.caption)
    if source then source.highlightOn({1,.72,.22},beat) end
    if source and target and source~=target then
        active={source=event.source,target=event.target,index=index}
        follow(generation,index)
    end
    later(beat*.34,function()
        local rival=getObjectFromGUID(event.target)
        if rival and event.source~=event.target then rival.highlightOn({.9,.35,.27},beat*.66) end
    end)
    if event.kind=="power" then
        shields[event.defender]=event.capacity
        board()
        for i,draw in ipairs(event.draws) do
            later(.65+(i-1)*.47,function()
                local token=getObjectFromGUID(draw.token)
                if i<=event.capacity then
                    filled[event.defender]=i
                    board()
                end
                local z=event.defender=="White" and 7 or -7
                local x=i<=event.capacity and 5+(i-1)*.82 or 8.4
                if token then token.setPositionSmooth({x,1.15,z},false,true) end
                say(i<=event.capacity and "Resistencia · "..i.." / "..event.capacity
                    or "Desborde · herida al asiento defensor")
                if i>event.capacity and event.wound then
                    local marker=getObjectFromGUID(event.wound)
                    if marker then marker.setPositionSmooth({2,1.15,z},false,true) end
                end
            end)
        end
        later(beat*.79,function()
            for i,draw in ipairs(event.draws) do
                local token=getObjectFromGUID(draw.token)
                local z=draw.color=="White" and 7 or -7
                if token then token.setPositionSmooth({-6+i*.12,1.35,z},false,true) end
            end
            filled[event.defender]=0
            board()
            for color,amount in pairs(event.remaining) do
                reserve[color]=amount
                UI.setAttribute("reserve"..color,"text",tostring(amount))
            end
        end)
    end
    later(beat*.62,function()
        clear()
        local rival=getObjectFromGUID(event.target)
        if rival and (event.kind=="destroy" or event.kind=="discard") then
            local slot=event.destination
            rival.setPositionSmooth({slot[1],slot[2],slot[3]},false,true)
        elseif event.kind=="master" then
            slots[event.color]=math.min(4,slots[event.color]+1)
            UI.setAttribute("pick"..event.color..slots[event.color],"active","true")
            board()

        end
        say(tostring(index).." / "..#visualEvents.."   "..event.caption.."  ·  "..event.reward)
    end)
    later(beat,function() run(index+1) end)
end
function visualStage(player, _, id)
    local color=player.color
    if not seats[color] or ready[color] or running or ready.White and ready.Blue then return end
    local index=tonumber(id:match("^pick"..color.."(%d)$"))
    if not index or index<1 or index>slots[color] then return end
    marks[color][index]=not marks[color][index]
    selected[color]=marks[color][1]
    UI.setAttribute(id,"text",marks[color][index] and "Preparada" or "Opcional")
    board()
end
function visualReady(player)
    local color=player.color
    if not seats[color] or running or ready[color] then return end
    ready[color]=true
    UI.setAttribute("ready"..color,"interactable","false")
    if not (ready.White and ready.Blue) then say("Esperando al otro asiento") return end
    say("Revelación simultánea")
    for _, seat in ipairs({"White","Blue"}) do
        local card=getObjectFromGUID(visualReveal[seat])
        if card and selected[seat] then card.flip() end
    end
    running=true
    later(1.2,function() run(1) end)
end
function visualTempo(_, _, id)
    pace=id=="quick" and .72 or 1
end
function visualStop(player)
    if not player.host then return end
    generation=generation+1
    clear()
    running=false
    say("Detenido · vuelve a cargar la escena para repetir")
end
function onObjectDestroy(object)
    if active and (object.getGUID()==active.source or object.getGUID()==active.target) then clear() end
end
function onLoad()
    generation=generation+1
    clear()
    for _,event in ipairs(visualEvents) do
        local object=getObjectFromGUID(event.source)
        if object then object.setVectorLines({}) end
    end
    UI.setXml(visualUI)
    board()
end
