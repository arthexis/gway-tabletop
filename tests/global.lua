local replies = {}
function sendExternalMessage(data)
    table.insert(replies, data)
end
dofile("lua/Global.lua")
local id = string.rep("a1", 16)
local protocol = "gway-tabletop/1"
onExternalMessage(nil)
onExternalMessage("invalid")
onExternalMessage({protocol=protocol, action="shuffle", request_id=id})
assert(#replies == 1 and replies[1].error == "disabled")
replies = {}
onExternalMessage({protocol=protocol, action="eval", request_id=id})
onExternalMessage({protocol="other", action="ping", request_id=id})
onExternalMessage({protocol=protocol, action="ping", request_id="bad"})
onExternalMessage({protocol=protocol, action="ping", request_id=string.rep("z",32)})
assert(#replies == 0)
onExternalMessage({protocol=protocol, action="ping", request_id=id, secret="ignore"})
assert(#replies == 1 and replies[1].protocol == protocol)
assert(replies[1].request_id == id and replies[1].action == "pong")
assert(replies[1].secret == nil)
print("Lua contract passed")
