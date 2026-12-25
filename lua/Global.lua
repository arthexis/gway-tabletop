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
