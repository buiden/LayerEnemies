-- Same-layer refusals are bounded by one explicit ask. No donor code loaded.
local H=...
local test,eq,yes,no=H.test,H.eq,H.yes,H.no
local function pure()
    local N=H.load(); yes(N.SameLayer,"pure decision module exists")
    return N.SameLayer,N.SameLayer.new(),{auto=true,at=100,now=100,short="host cedar",sameDeclines=0}
end
local conditions={
    {"shard true",function(p,st,c) c.shard=true end,"ignore"},
    {"shard absent",function(p,st,c) c.shard=nil end},
    {"shard secret",function(p,st,c) c.shard=H.secret end},
    {"no ask",function(p,st,c) c.pending=nil end},
    {"not click armed",function(p) p.auto=nil end},
    {"older than 120",function(p) p.now=220.01 end},
    {"clock rollback",function(p) p.now=99 end},
    {"already accepted",function(p) p.accepted=true end},
    {"unasked inviter",function(p,st,c) c.inviter="other pine" end},
    {"foreign namesake",function(p,st,c) c.inviter="host cedar-otherrealm" end},
    {"friend",function(p,st,c) c.social=true end},
    {"guildmate",function(p,st,c) c.social=true end},
    {"social unreadable",function(p,st,c) c.social=nil end},
    {"social secret",function(p,st,c) c.social=H.secret end},
    {"sixth decline",function(p) p.sameDeclines=5 end},
    {"untrusted",function(p,st) st.trusted=false end},
    {"grouped",function(p,st,c) c.grouped=true end},
    {"group unreadable",function(p,st,c) c.grouped=nil end},
    {"instance",function(p,st,c) c.grouped=true end},
}
for _,row in ipairs(conditions) do
    test("SameLayer: condition "..row[1],function()
        local SL,st,p=pure()
        eq(SL.decide(st,p,"host cedar",false,false,false),"decline","positive control")
        local c={pending=p,inviter="host cedar",shard=false,social=false,grouped=false}
        row[2](p,st,c)
        eq(SL.decide(st,c.pending,c.inviter,c.shard,c.social,c.grouped),row[3] or "leave",row[1])
        eq(st.trusted,row[1]~="untrusted","decision does not change trust")
    end)
end
test("SameLayer: exact deadline and asked map",function()
    local SL,st,p=pure(); p.now=220; p.short=nil; p.asked={["host cedar"]={name="Host Cedar"}}
    eq(SL.decide(st,p,"host cedar",false,false,false),"decline")
    eq(p.sameDeclines,0,"pure decision has no effects")
    eq(p.sameFrom,nil)
end)
test("SameLayer: moved trust is session sticky and host scoped",function()
    local SL,st,p=pure(); p.sameFrom={["host cedar"]=true}
    SL.moved(st,p,"other pine"); yes(st.trusted)
    SL.moved(st,p,"host cedar"); eq(st.trusted,false)
    SL.moved(st,{sameFrom={}},"other pine"); eq(st.trusted,false)
    local nextAsk={auto=true,at=100,now=100,short="host birch",sameDeclines=0}
    eq(SL.decide(st,nextAsk,"host birch",false,false,false),"leave")
    eq(SL.new().trusted,true,"reload starts a new session")
end)
local function wireMocks(N)
    local state={declines=0,hides=0,dialog=nil}
    _G.INVITATION="%s invites you to a group."
    _G.INVITATION_XREALM="%s invites you from another realm."
    _G.ACCEPTING_INVITE_WILL_REMOVE_QUEUE="This removes your queue."
    state.popup=function(name)
        local text=name==H.secret and H.secret or string.format(INVITATION,name)
        return {GetTextFontString=function() return {GetText=function() return text end} end}
    end
    _G.DeclineGroup=function()
        local level=2
        while debug.getinfo(level,"S").what=="C" do level=level+1 end
        eq(debug.getinfo(level,"S").source,"@LayerEnemies/Wire.lua","decline API owner")
        state.declines=state.declines+1
    end
    _G.StaticPopup_FindVisible=function(which) eq(which,"PARTY_INVITE"); return state.dialog end
    _G.StaticPopup_Hide=function(which)
        eq(which,"PARTY_INVITE"); state.hides=state.hides+1
        -- Blizzard's hide path must not make a second decline.
        yes(state.dialog.inviteAccepted,"popup marked before hiding")
        state.dialog=nil
    end
    return state
end
local function friends(rows)
    C_FriendList.GetNumFriends=function() return #rows end
    C_FriendList.GetFriendInfoByIndex=function(i) return rows[i] end
    C_FriendList.GetFriendInfo=function(query)
        for _,row in ipairs(rows) do if row.name==query then return row end end
    end
end
local function setup()
    local N=H.hopLoad(); local M=N.Main
    friends({})
    H.roster({{"Guild Birch",true}})
    local state=wireMocks(N)
    H.hopClick(N); H.deliver("WHO_LIST_UPDATE")
    yes(M.invite.pending,"real click reached send"); yes(M.invite.pending.asked["seeker a"])
    return N,M,state
end
local function invite(name,shard)
    H.deliver("PARTY_INVITE_REQUEST",name,false,false,false,false,shard)
end
test("SameLayer: five declines sixth left other layer still accepted",function()
    local N,M,state=setup(); local p=M.invite.pending
    local sends=#H.sent()
    for i=1,5 do
        invite("Seeker "..H.abc(i),false)
        eq(state.declines,i,"declines in same frame have no ten second spacing")
        eq(H.accepts(),0); eq(M.invite.pending,p,"same ask stays alive")
        eq(p.sameDeclines,i); yes(p.sameFrom["seeker "..H.abc(i)])
    end
    eq(#H.sent(),sends,"declining sends no new ask")
    invite("Seeker f",false); eq(state.declines,5); eq(H.accepts(),0)
    yes(table.concat(H.log(),"\n"):find("Seeker f is on your layer; the invite is left to you.",1,true))
    yes(table.concat(H.log(),"\n"):find("Seeker a is on your layer; invite declined, waiting for another host.",1,true))
    invite("Seeker g",true); eq(H.accepts(),1); eq(state.declines,5)
    no(M.invite.pending); no(M.error)
end)
test("SameLayer: later paced send keeps count and reached hosts",function()
    local N,M,state=setup()
    for i=1,5 do invite("Seeker "..H.abc(i),false) end
    H.advance(3); M.hopAnyPump()
    yes(M.invite.pending,"pending survived"); yes(M.invite.pending.asked["seeker i"],"continued existing paced queue")
    eq(M.invite.pending.sameDeclines,5)
    invite("Seeker i",false); eq(state.declines,5); eq(H.accepts(),0); no(M.error)
end)
for _,mode in ipairs({"no ask","unasked","expired","accepted","grouped","instance","social unknown","friend","guildmate"}) do
    test("SameLayer: live guard "..mode,function()
        local N,M,state
        if mode=="no ask" then N=H.hopLoad(); M=N.Main; state=wireMocks(N)
        else N,M,state=setup() end
        local name="Seeker a"
        if mode=="unasked" then name="Unknown Pine"
        elseif mode=="expired" then H.clock(H.clock()+120.01)
        elseif mode=="accepted" then M.invite.pending.accepted=true
        elseif mode=="grouped" then H.group(true)
        elseif mode=="instance" then H.instance(true)
        elseif mode=="social unknown" then C_FriendList.GetFriendInfo=nil
        elseif mode=="friend" then C_FriendList.GetFriendInfo=function() return {name=name} end
        elseif mode=="guildmate" then H.roster({{name,true}}) end
        local calls=#H.sent(); invite(name,false)
        eq(state.declines,0); eq(H.accepts(),0); eq(H.leaves(),0); eq(#H.sent(),calls); eq(state.hides,0); no(M.error)
    end)
end
-- Social protection is not guild-host eligibility: any matching character name,
-- including offline and other-realm namesakes, must leave this invite to the player.
local socialCases={
    {"not in roster or friends",function() friends({{name="Other Pine",connected=false}}) end,false,1},
    {"online guildmate",function() H.roster({{"Seeker a",true}}) end,true},
    {"offline guildmate",function() H.roster({{"Seeker a",false}}) end,true},
    {"guildmate plus other realm namesake",function() H.roster({{"Seeker a",true},{"Seeker a-OtherRealm",true}}) end,true},
    {"guild namesake only",function() H.roster({{"Seeker a-OtherRealm",false}}) end,true},
    {"guild own realm form",function() H.roster({{"Seeker a-TestRealm",false}}) end,true},
    {"guild online flag nil",function() H.roster({{"Seeker a"}}) end,true},
    {"guild online flag numeric",function() H.roster({{"Seeker a",1}}) end,true},
    {"guild online flag secret",function() H.roster({{"Seeker a",H.secret}}) end,true},
    {"guild empty roster name",function() H.roster({{"",true}}) end},
    {"guild unreadable roster",function() GetGuildRosterInfo=function() error("unreadable") end end},
    {"guild partial roster",function() GetNumGuildMembers=function() return 2 end end},
    {"guild secret roster name",function() H.roster({{H.secret,true}}) end},
    {"guild missing count",function() GetNumGuildMembers=nil end},
    {"guild empty roster",function() H.roster({}) end},
    {"guild count changed",function()
        local calls=0; GetNumGuildMembers=function() calls=calls+1; return calls==1 and 1 or 2 end
    end},
    {"offline friend",function() friends({{name="Seeker a",connected=false}}) end,true},
    {"offline friend namesake",function() friends({{name="Seeker a-OtherRealm",connected=false}}) end,true},
    {"friend own realm form",function() friends({{name="Seeker a-TestRealm",connected=false}}) end,true},
    {"friend online flag nil",function() friends({{name="Seeker a-OtherRealm"}}) end,true},
    {"friend empty row name",function() friends({{name="",connected=true}}) end},
    {"friend missing count",function() C_FriendList.GetNumFriends=nil end},
    {"friend secret count",function() C_FriendList.GetNumFriends=function() return H.secret end end},
    {"friend fractional count",function() C_FriendList.GetNumFriends=function() return 1.5 end end},
    {"friend excessive count",function() C_FriendList.GetNumFriends=function() return 1001 end end},
    {"friend unreadable row",function()
        friends({{name="Other Pine"}}); C_FriendList.GetFriendInfoByIndex=function() error("unreadable") end
    end},
    {"friend partial list",function() C_FriendList.GetNumFriends=function() return 1 end end},
    {"friend secret row name",function() friends({{name=H.secret}}); C_FriendList.GetFriendInfo=function() end end},
    {"friend count changed",function()
        local calls=0; C_FriendList.GetNumFriends=function() calls=calls+1; return calls==1 and 0 or 1 end
    end},
    {"guild match beside unreadable row",function() H.roster({{"",true},{"Seeker a",false}}) end,true},
    {"friend match beside unreadable row",function() friends({{name=""},{name="Seeker a-OtherRealm",connected=false}}) end,true},
}
for _,row in ipairs(socialCases) do
    test("SameLayer: social evidence "..row[1],function()
        local N,M,state=setup(); local p=M.invite.pending; local sends=#H.sent()
        row[2](); invite("Seeker a",false)
        eq(state.declines,row[4] or 0,"social evidence must not authorize a decline")
        eq(H.accepts(),0,"same-layer social invite is never auto-accepted")
        eq(H.leaves(),0); eq(state.hides,0); eq(#H.sent(),sends)
        eq(M.invite.pending,p); no(M.error)
        -- Reset changing-count fixtures before inspecting the same tri-state independently.
        row[2](); eq(N.Adapters.socialContact("Seeker a"),row[3],"social classification")
    end)
end
for _,kind in ipairs({"nil","secret","true"}) do
    test("SameLayer: other or absent shard preserves old accept "..kind,function()
        local N,M,state=setup(); local mark
        if kind=="secret" then mark=H.secret elseif kind=="true" then mark=true end
        invite("Seeker a",mark); eq(state.declines,0); eq(H.accepts(),1); no(M.error)
    end)
end
local roundCases={
    {"stranger",function() return "Unknown Pine",false end},
    {"asked host expired",function() H.clock(H.clock()+120.01); return "Seeker a",false end},
    {"friend",function() friends({{name="Seeker a",connected=false}}); return "Seeker a",false end},
    {"unknown social",function() C_FriendList.GetNumFriends=nil; return "Seeker a",false end},
    {"decline cap spent",function(M) M.invite.pending.sameDeclines=5; return "Seeker a",false end},
    {"decline call throws",function() DeclineGroup=function() error("refused") end; return "Seeker a",false end},
    {"other layer",function() return "Seeker a",true end,1},
    {"absent shard",function() return "Seeker a",nil end,1},
}
for _,row in ipairs(roundCases) do
    test("SameLayer: nondeclined invite stops round "..row[1],function()
        local N,M,state=setup(); eq(#H.sent(),8); eq(M.hopAnyState.round.phase,"send")
        local name,shard=row[2](M); invite(name,shard)
        eq(state.declines,0); eq(H.accepts(),row[3] or 0)
        eq(M.hopAnyState.round.phase,"wait","nondeclined invite stops the paced round as before")
        for _=1,10 do H.advance(1) end
        eq(#H.sent(),8,"no further whispers after a nondeclined invite"); no(M.error)
    end)
end
test("SameLayer: declined invite keeps round sending",function()
    local N,M,state=setup(); local p=M.invite.pending
    eq(#H.sent(),8); invite("Seeker a",false)
    eq(state.declines,1); eq(H.accepts(),0); eq(M.hopAnyState.round.phase,"send")
    eq(M.invite.pending,p)
    for _=1,10 do H.advance(1) end
    eq(#H.sent(),18,"an actual decline leaves the existing search running"); no(M.error)
end)
for _,method in ipairs({"accepted later","manual same"}) do
    test("SameLayer: live trust after "..method.." moved",function()
        local N,M,state=setup()
        if method=="manual same" then C_FriendList.GetFriendInfo=function() return {name="Seeker a"} end end
        invite("Seeker a",false)
        if method=="accepted later" then
            eq(state.declines,1); invite("Seeker a",true); eq(H.accepts(),1)
        else eq(state.declines,0); eq(H.accepts(),0) end
        H.group(true); H.units().party1={name="Seeker a",leader=true,player=true}
        H.deliver("GROUP_ROSTER_UPDATE"); M.autoTick()
        for i=3,4 do
            H.units().target={guid="Creature-0-8000-0-8-"..i.."-ABC",player=false}
            H.deliver("PLAYER_TARGET_CHANGED"); H.drain()
        end
        eq(N.Trust.numeric(M.store,H.clock()),"8000-8"); M.autoTick()
        yes(M.sameLayer,"session trust state"); eq(M.sameLayer.trusted,false,"moved same-marked host invalidates trust")
        if method=="manual same" then eq(H.leaves(),0,"manual group never auto-left") end
        H.group(false); H.units().party1=nil; H.deliver("GROUP_ROSTER_UPDATE")
        M.hopAnyStop(); H.advance(11); C_FriendList.GetFriendInfo=function() return nil end
        H.hopClick(N); H.deliver("WHO_LIST_UPDATE")
        local p=M.invite.pending; yes(p)
        local _,c=next(p.asked); invite(c.name,false)
        eq(state.declines,method=="accepted later" and 1 or 0); eq(M.sameLayer.trusted,false); no(M.error)
    end)
end
test("SameLayer: hidden token change is not a move but transfer is",function()
    local N=H.load(nil,function() GetBuildInfo=function() return "x","71037","d",16001 end end)
    local M=N.Main; H.clock(120); H.wall(1000)
    friends({}); H.roster({{"Other Pine",true}})
    local state=wireMocks(N)
    yes(N.Trust.adopt(M.store,120,"7000-7",100,"peer","Prior Pine"))
    LayerSwapDB={book={["Host Cedar"]={zone=100,layer="8000-8",host=true,at=1000}}}
    yes(M.hopAny(M.hopAnyPreview())); yes(M.invite.pending)
    invite("Host Cedar",false); eq(state.declines,1)
    invite("Host Cedar",true); eq(H.accepts(),1)
    H.group(true); H.units().party1={name="Host Cedar",leader=true,player=true}
    H.deliver("GROUP_ROSTER_UPDATE"); M.autoTick()
    yes(N.Trust.adopt(M.store,120,"8000-8",100,"peer","Host Cedar"))
    M.autoTick(); eq(M.sameLayer.trusted,true,"unequal equality token is not movement evidence")
    H.deliver("SHARD_TRANSFER"); eq(M.sameLayer.trusted,false); no(M.error)
end)
test("SameLayer: auto off notice explains clicked hop declines",function()
    local N,M,state=setup(); M.setAutoHop(false)
    eq(H.log()[#H.log()],"LayerEnemies: Auto accept and leave is off. Same-layer invites during a hop you clicked may still be declined.")
    invite("Seeker a",false); eq(state.declines,1); eq(H.accepts(),0); eq(H.leaves(),0); no(M.error)
end)
test("SameLayer: auto off manual acceptance after prior decline still loses trust",function()
    local N,M,state=setup(); M.setAutoHop(false)
    invite("Seeker a",false); eq(state.declines,1)
    invite("Seeker a",true); eq(H.accepts(),0)
    H.group(true); H.units().party1={name="Seeker a",leader=true,player=true}
    H.deliver("GROUP_ROSTER_UPDATE"); M.autoTick()
    for i=3,4 do
        H.units().target={guid="Creature-0-8000-0-8-"..i.."-ABC",player=false}
        H.deliver("PLAYER_TARGET_CHANGED"); H.drain()
    end
    M.autoTick(); eq(M.sameLayer.trusted,false); eq(H.leaves(),0); no(M.error)
end)
test("SameLayer: decline throws safely and spends at most five attempts",function()
    local N,M,state=setup(); local attempts=0
    DeclineGroup=function() attempts=attempts+1; error("unavailable") end
    for i=1,6 do invite("Seeker "..H.abc(i),false) end
    eq(attempts,5); eq(H.accepts(),0); yes(M.invite.pending); eq(state.hides,0); no(M.error)
end)
for _,race in ipairs({"same","different","unreadable"}) do
    test("SameLayer: popup next frame "..race,function()
        local N,M,state=setup()
        state.dialog=state.popup("Seeker a"); invite("Seeker a",false)
        eq(state.declines,1); eq(state.hides,1)
        state.dialog=state.popup("Seeker a")
        if race=="different" then state.dialog=state.popup("Other Pine"); invite("Other Pine",false)
        elseif race=="unreadable" then state.dialog=state.popup(H.secret) end
        H.advance(.01)
        eq(state.hides,race=="same" and 2 or 1,"never close another or unreadable inviter")
        eq(state.declines,1); no(M.error)
    end)
end
for _,mode in ipairs({"false","friend full","friend short","guildmate","missing api","throws","secret info","secret name","guild unreadable"}) do
    test("SameLayer: social adapter "..mode,function()
        local N=H.load(); yes(N.Adapters.socialContact,"social adapter exists")
        H.roster({{"Other Pine",true}}); friends({})
        local queries={}
        C_FriendList.GetFriendInfo=function(name)
            queries[#queries+1]=name
            if mode=="throws" then error("unreadable") end
            if mode=="secret info" then return H.secret end
            if mode=="secret name" then return {name=H.secret} end
            if mode=="friend full" and name=="Host Cedar-TestRealm" then return {name=name} end
            if mode=="friend short" and name=="Host Cedar" then return {name=name} end
        end
        if mode=="missing api" then C_FriendList.GetFriendInfo=nil end
        if mode=="guildmate" then H.roster({{"Host Cedar",true}}) end
        if mode=="guild unreadable" then GetNumGuildMembers=function() return H.secret end end
        local actual=N.Adapters.socialContact("Host Cedar-TestRealm")
        if mode=="false" then eq(actual,false); eq(queries[1],"Host Cedar-TestRealm"); eq(queries[2],"Host Cedar")
        elseif mode=="friend full" or mode=="friend short" or mode=="guildmate" then eq(actual,true)
        else eq(actual,nil) end
    end)
end
