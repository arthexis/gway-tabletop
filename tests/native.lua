-- Loading the Poker Global must leave every native notebook page alone.
local notebookTouched=false
Notes=setmetatable({}, {__index=function() notebookTouched=true return function() return {} end end})
OPERATIONS_TEST=true
local function exercise(n)
    local f=dofile("tests/poker.lua")
    local scene,menu=f.scene,f.menu
    table.remove(scene)
    local source={type="Deck",resting=true}
    local raw={Name="Deck",GUID="source",Transform={},DeckIDs={},ContainedObjects={}}
    for i=1,n do
        local number=(i*17)%n
        raw.DeckIDs[i]=number
        raw.ContainedObjects[i]={Name="Card",CardID=number,Transform={},GUID="shared"}
    end
    function source.getData() return raw end
    function source.getQuantity() return n end
    function source.getObjects() return {} end
    function source.getPosition() return {x=-8,y=1,z=0} end
    table.insert(scene,source)
    local selected={source}
    function Player.White.getSelectedObjects() return selected end
    local message,copies,managed=nil,0,nil
    function printToColor(text,color)
        assert(color=="White")
        message=text
    end
    function spawnObjectData(args)
        copies=copies+1
        local data=args.data
        assert(data.Name=="Deck" and not data.GUID and not data.CustomDeck)
        assert(#data.DeckIDs==54 and #data.ContainedObjects==54)
        assert(args.position.x==0 and args.rotation[3]==180)
        local ids={}
        for i,item in ipairs(data.ContainedObjects) do
            assert(item.CardID==data.DeckIDs[i] and not item.GUID and not item.CustomDeck)
            assert(not item.LuaScript and item.Name=="Card")
            if i<=n then assert(item.CardID==raw.DeckIDs[i]) end
            ids[i]=item.GMNotes:match("^gway:poker:(.+)$")
            if item.CardID==38 then assert(ids[i]=="AS") end
            if item.CardID==0 then assert(ids[i]=="KC") end
            if item.CardID==21 then assert(ids[i]=="3C") end
            if item.CardID==5 then assert(ids[i]=="KD") end
            if item.CardID==41 then assert(ids[i]=="8H") end
        end
        managed=f.pile(ids)
        args.callback_function(managed)
    end
    onLoad("")
    local adopt=menu["Poker: adopt native copy"]
    adopt("Blue")
    selected={source,source}
    adopt("White")
    selected={source}
    raw.CustomDeck={["1"]={}}
    adopt("White")
    raw.CustomDeck=nil
    local old=raw.DeckIDs[1]
    raw.DeckIDs[1]=raw.DeckIDs[2]
    raw.ContainedObjects[1].CardID=raw.DeckIDs[2]
    adopt("White")
    raw.DeckIDs[1]=old
    raw.ContainedObjects[1].CardID=old
    raw.ContainedObjects[1].LuaScript="unknown"
    adopt("White")
    raw.ContainedObjects[1].LuaScript=nil
    table.insert(scene,{type="Block",getPosition=function() return {x=0,z=0} end})
    adopt("White")
    table.remove(scene)
    assert(copies==0)
    assert(onChat("!adopt",{color="White"})==false)
    local function face(expected,color)
        message=nil
        assert(onChat("!face",{color=color or "White"})==false)
        assert(message==expected,tostring(message))
    end
    face("!face: Operation in progress.")
    adopt("White")
    f.drain()
    assert(copies==1 and message:find("54 cards"),message)
    for _,item in ipairs(raw.ContainedObjects) do
        assert(not item.GMNotes and item.GUID=="shared")
    end
    onLoad(onSave())
    adopt("White")
    assert(copies==1 and message=="Managed cards already present")
    menu["Poker: 52 cards"]("White")
    f.drain()
    assert(managed.getQuantity()==52 and #scene==4)
    local cards=pokerInventory()
    assert(cards.JOKER_RED.object.locked and cards.JOKER_BLACK.object.locked)
    menu["Poker: 54 cards"]("White")
    f.drain()
    assert(managed.getQuantity()==54 and #scene==2)
    local loose=f.loose(table.remove(managed.ids,1))
    selected={}
    face("!face: Nothing selected. Drag a box around one card.")
    selected={source,loose}
    face("!face: Multiple objects selected.")
    selected={source}
    face("!face: Select a loose card.")
    selected={loose}
    local notes=loose.getGMNotes
    function loose.getGMNotes() error("Private notes read") end
    loose.resting=true
    loose.is_face_down=true
    face("!face: Card is face down.")
    loose.is_face_down=false
    loose.resting=false
    face("!face: Card is not resting.")
    loose.resting=true
    function Player.getAvailableColors() return {"White","Blue"} end
    function Player.White.getHandCount() return 0 end
    function Player.Blue.getHandCount() return 1 end
    function Player.Blue.getHandObjects() return {loose} end
    function loose.getZones() return {{}} end
    face("!face: Card is in a hand.")
    function Player.Blue.getHandObjects() return {} end
    face("!face: Card is inside a zone.")
    function loose.getZones() return {} end
    function loose.getGMNotes() return "gway:poker:INVALID" end
    face("!face: No valid GWay poker identity.")
    loose.getGMNotes=notes
    function loose.getData() return {CardID=17} end
    face(nil,"Blue")
    face("Expected: "..notes():match("poker:(.+)").." | CardID 17")
    menu["Poker: toggle local bridge"]("White")
    face("!face: Local bridge enabled.")
    onLoad("playing")
    face("!face: Hand in progress.")
    onLoad("interrupted")
    face("!face: Duel active or interrupted.")
end
exercise(52)
exercise(54)
print("Native adoption passed")

assert(not notebookTouched,"Poker accessed the Tomo notebook")
