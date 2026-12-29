dofile("lua/Global.lua")
local scene, menu, timers, frames = {}, {}, {}, {}
function getObjects() return scene end
function addContextMenuItem(name, fn) menu[name]=fn end
function printToColor() end
Player = {White={host=true,steam_id="12345"}, Blue={host=false}}
Wait = {
    time=function(fn) table.insert(timers, fn) end,
    frames=function(fn) table.insert(frames, fn) end
}
local function loose(id)
    local c = {type="Card", locked=false}
    function c.getGMNotes() return "gway:poker:" .. id end
    function c.setLock(v) c.locked=v end
    function c.getLock() return c.locked end
    table.insert(scene,c)
    return c
end
local function pile(ids)
    local d = {type="Deck", ids=ids}
    function d.getObjects()
        local list = {}
        for i,id in ipairs(ids) do
            list[i]={index=i-1, gm_notes="gway:poker:"..id, guid="shared"}
        end
        return list
    end
    function d.getQuantity() return #ids end
    function d.getPosition() return {x=0,y=2,z=0} end
    function d.takeObject(args)
        if d.stall then return end
        local c = loose(table.remove(ids,args.index+1))
        args.callback_function(c)
    end
    function d.putObject(c)
        assert(not c.getLock())
        table.insert(ids, c.getGMNotes():match("poker:(.*)$"))
        for i,o in ipairs(scene) do
            if o == c then table.remove(scene,i) break end
        end
    end
    table.insert(scene,d)
    return d
end
local ids = {}
for s in ("CDHS"):gmatch(".") do
    for r in ("A 2 3 4 5 6 7 8 9 10 J Q K"):gmatch("%S+") do
        table.insert(ids, r..s)
    end
end
table.insert(ids,3,"JOKER_RED")
table.insert(ids,39,"JOKER_BLACK")
local deck=pile(ids)
local function drain()
    while #frames > 0 do table.remove(frames,1)() end
    while #timers > 0 do table.remove(timers,1)() end
end
if OPERATIONS_TEST then return {expire=function() table.remove(timers,1)() end,scene=scene,menu=menu,deck=deck,ids=ids,pile=pile,loose=loose,drain=drain,frames=frames} end
local function check(include, expected)
    local called=0
    configurePoker(include,function(err)
        called=called+1
        assert(err==expected, tostring(err))
    end)
    drain()
    assert(called==1)
end
onLoad("")
menu["Poker: 52 cards"]("Blue")
assert(#ids==54)
for i=1,3 do
    check(false)
    check(false)
    assert(#ids==52 and #scene==3 and scene[2].locked and scene[3].locked)
    onLoad(onSave())
    check(true)
    check(true)
    assert(#ids==54 and #scene==1)
end
menu["Poker: begin hand"]("White")
onLoad(onSave())
check(false,"locked")
menu["Poker: end hand"]("White")
deck.stall=true
check(false,"timeout_check_table")
deck.stall=false
local first=table.remove(ids,1)
check(false,"missing_card")
local single=loose(first)
assert(pokerInventory()[first].object==single)
check(false,"collect_cards_first")
table.remove(scene)
local other=pile({first, table.remove(ids,1)})
assert(pokerInventory()[first].object==other)
check(false,"collect_cards_first")
table.remove(scene)
for _,id in ipairs(other.ids) do table.insert(ids,id) end
check(false)
loose("AS")
check(true,"invalid_identity")
assert(#ids==52)
print("Poker setup contract passed")
