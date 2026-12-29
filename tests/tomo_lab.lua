-- Run in its own environment so the standard Tomo suite and callbacks are unchanged.
local function source(file)
    local f=assert(io.open(file,"r"))
    local s=f:read("*a")
    f:close()
    return s
end
local env=setmetatable({},{__index=_G})
local code=source("lua/Tomo.lua").."\n"..source("lua/TomoLab.lua").."\n"..source("lua/Lab.lua")
-- Reuse the real Tomo fixtures through creation of the first two-card Amarre.
local fixture=source("tests/tomo.lua"):match('^(.-)act%(a,"Cruzar"%)')
assert(fixture)
fixture=fixture:gsub('dofile%("lua/Tomo.lua"%)','loadBundle()')
env.loadBundle=assert(load(code,"bundle","t",env))
local checks=[[
local host=Player.White
host.seated=true
host.steam_id="76561190000000001"
function Player.getPlayers() return {host} end
function host.getHoverObject() return a end
function host.showInfoDialog() end
function host.showConfirmDialog(_,accept) accept("White") end
function host.showInputDialog(_,_,cb) cb(host.steam_id.." +cruzar","White") end
local result
function sendExternalMessage(r) result=r end
function Wait.time() end
Time={time=1}
local function read()
    onExternalMessage({protocol="gway-tabletop/1",action="table_plan",request_id=string.rep("b",32)})
    return result
end
onChat("!lab cruzar",host)
assert(read().error=="forbidden")
menu["Administrar Tomo"]("White")
onChat("!lab cruzar",host)
local r=read()
assert(r.result and r.result.operation=="cruzar" and not r.result.cards)
local q={protocol="gway-tabletop/1",action="table_commit",revision=r.revision,request_id=string.rep("c",32)}
onExternalMessage(q)
drain()
assert(result.result.verified and a.r.y==90 and b.is_face_down)
onExternalMessage(q)
assert(result.result.verified and a.r.y==90)
onChat("!lab cruzar",host)
assert(read().error=="forbidden")
assert(onSave().notebook[host.steam_id].cruzar)
print("Opt-in Tomo Pase passed")
]]
assert(load(fixture.."\n"..checks,"lab fixture","t",env))()
