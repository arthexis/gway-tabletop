-- Optional reviewed extension. Append after Tomo.lua and before Lab.lua
-- in the SAME Lua chunk. No edits to the default Tomo Global.
local labRuleAdapter={}
do
    local function allowed(p)
        local id=accountId(p.color)
        return id and grants[id] and grants[id].cruzar and not loading and not pending
            and not joining and not dealing and not well.failed
    end
    local function fingerprint(s)
        local rows={}
        for i,o in ipairs(s.cards) do
            local pos,r=o.getPosition(),o.getRotation()
            rows[i]=table.concat({o.getGUID(),pos.x,pos.y,pos.z,r.x,r.y,r.z,
                                  tostring(o.is_face_down)},":")
        end
        return table.concat(rows,"/")
    end
    function labRuleAdapter.capture(p,op,prior)
        assert(op=="cruzar" and allowed(p))
        local o=prior and prior.objects[1] or p.getHoverObject()
        assert(o and o.type=="Card" and not o.is_face_down and o.resting and publicTable(o))
        local g=owner[o.getGUID()]
        assert(g and (not g.creator_id or controls(g,p.color)))
        local s=assert(inspect(g))
        assert(s.aligned>1 and sameAngle(o.getRotation().y,g.yaw))
        return {op=op,color=p.color,owner=p.steam_id,objects={o},group=g,aligned=s.aligned,
            key=fingerprint(s),view={adapter="tomo_v1",operation=op,selected=1,occupied=0,
                capacity=0,members={Card=0,Deck=0,Figurine=0},bound=true,audience="public"}}
    end
    function labRuleAdapter.run(choice)
        local o,g=choice.objects[1],choice.group
        assert(owner[o.getGUID()]==g and allowed(Player[choice.color]))
        turn(o,g.yaw+90)
        labelGroup(g)
        return function()
            assert(allowed(Player[choice.color]) and owner[o.getGUID()]==g)
            local s=assert(inspect(g))
            assert(s.aligned==choice.aligned-1 and not o.is_face_down and o.resting
                and sameAngle(o.getRotation().y,g.yaw+90))
            return fingerprint(s)
        end
    end
end
