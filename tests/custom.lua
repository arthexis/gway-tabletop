-- Append to generated Global.lua so tests exercise the actual embedded definition.
local saved,reply,private
JSON={encode=function(v) saved=v return "saved" end,decode=function(_) return saved end}
Player={Blue={seated=false}}
function printToColor(text) private=text end
function printToAll() end
function getObjects() return {} end
function sendExternalMessage(msg) reply=msg end
function spawnObjectData(params)
    assert(params.data.Locked and params.data.GMNotes:find("gway:field:"))
    return {setPosition=function() end,setRotation=function() end,destruct=function() end}
end

local function request(action,command,id,rev)
    onExternalMessage({request_id=string.rep(id or "a",32),protocol="gway-tabletop/1",
        action=action,command=command,revision=rev or revision()})
    return reply
end
local white={color="White",host=true}
onLoad("")
assert(#state.codex==100 and #state.White.hand==4)
assert(request("game_hand").error=="disabled")
onChat("!bridge Blue",white)
local pub=request("game_state").result
assert(not pub.bag and not pub.seed and pub.White.hand==4 and not pub.White.cards)
onChat("!choose 3",white)
local rev=revision()
local ok=request("game_play","choose 4","a",rev)
assert(ok.result.accepted and #state.Blue.wounds==1)
assert(request("game_play","choose 4","a",rev).revision==ok.revision)
assert(request("game_play","choose 1","a",rev).error=="request_conflict")
assert(request("game_play","end","b",rev).error=="stale_revision")
assert(request("game_play","end","b").error=="invalid_arguments")
assert(request("game_hand").result.cards[1].id==state.Blue.hand[1])
local first=state.White.hand[1]
onChat("!draw",white)
onChat("!summon "..first,white)
assert(state.White.field[first]==false and #state.White.hand==4)
assert(not play("White","draw") and not play("White","summon "..state.White.hand[1]))
onChat("!end",white)
local b=state.Blue.hand[1]
assert(request("game_play","summon "..b,"c").result.accepted)
assert(request("game_play","end","d").result.accepted)
assert(state.White.gold==1)
onChat("!challenge "..first,white)
assert(state.phase=="response")
assert(request("game_play","respond "..b,"e").result.accepted)
assert(state.phase=="turn" and state.actor=="White" and state.last)
assert(#state.White.wounds+#state.Blue.wounds==3)
onChat("!destroy "..first,white)
onChat("!bury "..state.White.hand[1],white)
assert(#state.burial==2)
local before=state
onSave()
onLoad("saved")
assert(request("game_hand").error=="disabled")
assert(before.seed==state.seed and before.last==state.last)
assert(table.concat(before.codex)==table.concat(state.codex))
assert(table.concat(before.bag)==table.concat(state.bag))
assert(table.concat(before.burial)==table.concat(state.burial))
conserved(state)
saved.stamp="wrong"
assert(not pcall(replay,saved))

local s=newGame(42)
s.phase="turn"
s.White.field={ARI1=false,ARI2=false,ARI3=false}
s.Blue.field={TAU1=false}
assert(not apply(s,"White","challenge ARI3 ARI3"))
assert(s.White.field.ARI3==false)
assert(apply(s,"White","challenge ARI1"))
assert(apply(s,"Blue","respond"))
assert(s.last=="Blue" and #s.White.wounds==1)
assert(apply(s,"White","challenge ARI3"))
assert(apply(s,"Blue","respond"))
assert(s.last=="White" and #s.Blue.wounds==1)
assert(apply(s,"White","gold ARI2") and s.White.gold==1)
assert(apply(s,"White","end") and apply(s,"Blue","end"))
assert(s.White.gold==1 and not s.White.field.ARI2)
s.bag={"White","White","White"}
resolve(s)
assert(#s.bag==1)
while s.phase~="finished" do s.bag={} resolve(s) end
assert(#s.White.wounds==9 and s.winner=="Blue" and not apply(s,"White","end"))
print("Custom game and replay passed")

dofile("tests/masters_focus.lua")
