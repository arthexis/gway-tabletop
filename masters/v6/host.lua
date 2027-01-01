-- Private host controller. IO functions are trusted local capabilities only.
-- Persist snapshots outside player-visible TTS state. No transport or UI here.
return function(M,A,C,io)
    local H={}
    local state,resuming
    local function save(snapshot)
        state=nil
        assert(io.persist(snapshot),'checkpoint failed')
        state=snapshot
    end
    local function seat(actor)
        assert(actor~=nil and state.owners[1]~=state.owners[2])
        for i=1,2 do if actor==state.owners[i] then return i end end
        error('unauthorized')
    end
    local function project(s)
        local zones={}
        local function zone(name,items)
            for z,id in ipairs(items) do zones[id]={zone=name,index=z} end
        end
        zone('deck',s.deck)
        for i,p in ipairs(s.players) do
            zone('hand'..i,p.hand)
            zone('reserve'..i,p.reserve)
            zone('board'..i,p.board)
        end
        for z,v in ipairs(s.archive) do zones[v.id]={zone='archive',index=z} end
        return zones
    end
    local function complete()
        local q=state.queue
        return not state.cards and not q.pending and q.next>#q.ops
    end
    local function verify()
        local s=state.game
        M.check(s)
        assert(s.version==6 and s.pin==C.pin and state.tableId==io.tableId)
        assert(io.cardsMatch(project(s)),'card reconciliation required')
        assert(io.tokensMatch(s.players[1].bag,s.players[2].bag),'token reconciliation required')
    end
    -- Snapshot every physical location before a queue starts. A pending GUID
    -- is the only one allowed to be at its destination on restore.
    local function inventory()
        local locations={}
        for name,bag in pairs(io.bags) do
            for _,row in ipairs(bag.getObjects()) do
                assert(io.colors[row.guid] and not locations[row.guid],'unknown or duplicate token')
                locations[row.guid]=name
            end
        end
        for guid in pairs(io.colors) do assert(locations[guid],'missing token') end
        return locations
    end
    local function verifyFlight(snapshot)
        local q=snapshot.queue
        local actual=inventory()
        local op=q.ops[q.next]
        if q.pending then
            assert(op and io.colors[q.pending]==op.seat and
                q.inventory[q.pending]==op.from and actual[q.pending]==op.to,
                'unconfirmed pending transfer')
        end
        for guid,name in pairs(actual) do
            local wanted=guid==q.pending and op.to or q.inventory[guid]
            assert(name==wanted,'token location changed')
        end
        assert(io.cardsMatch(project(snapshot.game)),'card reconciliation required')
    end
    function H.start(seed,one,two)
        assert(not state and one and two and one~=two and io.tableId)
        local s=M.new(seed,C.pin)
        assert(io.tokensMatch(0,0) and io.pristine())
        save({tableId=io.tableId,owners={one,two},game=s,queue=A.queue({}),cards='planned'})
    end
    function H.restore(snapshot)
        assert(not state and snapshot.tableId==io.tableId)
        assert(snapshot.game.pin==C.pin and snapshot.game.version==6)
        M.check(snapshot.game)
        local q=snapshot.queue
        if q.issue then
            local op=q.ops[q.next]
            assert(op and op.kind=='deposit' and op.key==q.issue.key and not q.pending
                and not snapshot.cards and q.issue.guid and io.colors[q.issue.guid]==op.seat
                and q.inventory[q.issue.guid]==op.from,'unconfirmed stone issuance')
            verifyFlight(snapshot)
            q.issue=nil
        end
        if q.pending or q.next<=#q.ops then
            if not snapshot.cards then verifyFlight(snapshot)
            else
                assert(not q.pending and q.next==1)
                for guid,name in pairs(inventory()) do assert(q.inventory[guid]==name) end
            end
        end
        state=snapshot
        resuming=q.pending or q.next<=#q.ops
        if complete() then verify() end
    end
    function H.view(actor)
        local i=seat(actor)
        assert(complete())
        verify()
        return M.decision(state.game,i)
    end
    function H.zones() return project(state.game) end
    function H.public()
        if not complete() then return {phase='resolving'} end
        verify()
        return M.public(state.game)
    end
    function H.submit(actor,turn,phase,action,ids)
        local i=seat(actor)
        assert(complete())
        verify()
        local s=state.game
        if s.actions[i..':'..action] then return 'duplicate' end
        assert(turn==s.turn and phase==s.phase)
        local nextState,trace,status=M.commit(s,C,i,s.revision,action,ids)
        local cards
        if nextState.turn~=s.turn or nextState.phase~=s.phase then cards='planned' end
        local queue=A.queue(trace)
        if #queue.ops>0 then queue.inventory=inventory() end
        save({tableId=state.tableId,owners=state.owners,game=nextState,
              queue=queue,cards=cards})
        return status
    end
    -- Pump from host events only, never spin or retry an uncertain write.
    function H.step()
        local s,q=state.game,state.queue
        if state.cards then
            local zones=project(s)
            if io.cardsMatch(zones) then
                state.cards=nil
                save(state)
                return 'cards-confirmed'
            end
            if state.cards=='issued' then return 'uncertain' end
            state.cards='issued'
            save(state)
            io.placePrivate(zones,s.revision)
            return 'cards-issued'
        end
        if resuming then
            verifyFlight(state)
            if not q.pending then resuming=false end
        end
        if q.pending then
            local result=A.reconcile(q,io.bags)
            if result=='confirmed' then save(state) end
            return result
        end
        if complete() then verify(); return 'ready' end
        if q.issue then
            local op=q.ops[q.next]
            local guid=q.issue.guid
            if not guid then return 'issuing' end
            for _,row in ipairs(io.bags[op.from].getObjects()) do
                if row.guid==guid then
                    verifyFlight(state)
                    q.issue=nil
                    save(state)
                    return 'stocked'
                end
            end
            return 'issuing'
        end
        local result=A.step(q,io.bags,io.colors,function() save(state); return true end,io.present,io.origin)
        local op=q.ops[q.next]
        if result~='missing' or not io.issue or op.kind~='deposit' then return result end
        -- Never refill to hide a loss or an out-of-place token.
        verifyFlight(state)
        assert(#io.bags[op.from].getObjects()==0)
        local issue={key=op.key}
        q.issue=issue
        save(state)
        io.issue(op,function(guid)
            if state.queue~=q or q.issue~=issue or issue.guid then return false end
            assert(not io.colors[guid] and not q.inventory[guid])
            issue.guid=guid
            io.colors[guid]=op.seat
            q.inventory[guid]=op.from
            save(state)
            return true
        end)
        return 'issuing'
    end
    return H
end
