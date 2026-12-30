-- Exercise generated Global, with no client, graphics, or remote IO.
local decoded=0
local config={central='ab0000',bowl1='ab0001',bowl2='ab0002',tray1='ac0001',tray2='ac0002',
    slots={['101']=1,['102']=2},cards={left=1,right=2,other=1}}
JSON={decode=function()
    decoded=decoded+1
    if decoded==2 then return config end
    local c={}
    for i=1,108 do c[i]={power=6,symbols={'Daga'},resistance=1,effects={
        {ev='start',act='temp_shield',scope='self',target='self',n=1,when='always'}}} end
    return c
end}
local tabs={}
Notes={getNotebookTabs=function() return tabs end,addNotebookTab=function(x) table.insert(tabs,x) end}
local maxLines,lastLines,visits=0,0,0
Global={setVectorLines=function(t) maxLines=math.max(maxLines,#t);lastLines=#t end}
Wait={condition=function(ok,test,_,fail) if test() then ok() else fail() end end,
      frames=function(fn) fn() end}
local objects={}
function getObjectFromGUID(guid) return objects[guid] end
local function bag(id)
    local rows={}
    local obj={rows=rows,getObjects=function() return rows end,getGUID=function() return id end,
        createButton=function() end,getPosition=function() return {x=0,z=0,y=1} end}
    obj.setName=function(name) obj.name=name end
    obj.takeObject=function(a)
        for j,v in ipairs(rows) do
            if v.guid==a.guid then
                table.remove(rows,j)
                local p
                a.callback_function({getGUID=function() return v.guid end,
                    setPositionSmooth=function(pos) p=pos; visits=visits+1 end,
                    getPosition=function() return {x=p[1],y=p[2],z=p[3]} end})
                return
            end
        end
        error('unexpected token')
    end
    obj.putObject=function(item) table.insert(rows,{guid=item.getGUID()}) end
    objects[id]=obj
    return obj
end
local central=bag(config.central)
for i=1,2 do
    bag('ad000'..i)
    bag(config['tray'..i])
    local b=bag(config['bowl'..i])
    for n=1,6 do table.insert(b.rows,{guid=i..'-'..n}) end
end
for id,owner in pairs(config.cards) do
    local card={type='Card',resting=true,is_face_down=false}
    card.getGUID=function() return id end
    card.getData=function() return {CardID=100+owner} end
    card.flip=function() card.is_face_down=not card.is_face_down end
    card.setLock=function(b) card.locked=b end
    card.setInvisibleTo=function(t) card.hidden=t end
    objects[id]=card
end
dofile(arg[1])
onLoad('')
assert(#tabs==1 and lastLines==2)
local function place(id,color,i)
    local card=objects[id]
    onObjectPickUp(color,card)
    objects['ad000'..i].rows[1]=card
    onObjectDrop(color,card)
    assert(card.is_face_down and #card.hidden==11)
end
place('other','White',1)
onObjectPickUp('White',objects.other)
objects.ad0001.rows[1]=nil
onObjectDrop('White',objects.other)
place('left','White',1)
confirm(objects.ab0001,'Red')
assert(not objects.left.locked)
confirm(objects.ab0001,'White')
confirm(objects.ab0001,'White')
assert(objects.left.locked and objects.left.is_face_down)
place('right','Red',2)
confirm(objects.ab0002,'Red')
assert(not objects.left.is_face_down and not objects.right.is_face_down)
assert(maxLines>6 and lastLines==6 and visits>=3)
assert(#central.rows==12-visits and #objects.ac0001.rows+#objects.ac0002.rows==0)
assert(central.name=='Fin de demostración')
print('native Global rehearsal: selection, withdrawal, reveal, printed and temporary circles, overflow, returns passed')
