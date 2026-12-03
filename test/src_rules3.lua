-- Independently model the read-only donor wire facts; never load a donor addon.
local H=...
local test,eq,yes,no=H.test,H.eq,H.yes,H.no
local vectors=assert(loadfile("test/fixtures/rules3_vectors.lua"))()
local function lines(N)
    return {N.Hop.line(100,"7",12,.2,.3),N.Hop.lineNot(100,"7",.2,.3),
        N.Hop.lineBlind(100,.2,.3),N.Hop.lineToken(100,"8-9",.2,.3)}
end
-- These readers intentionally do not use LE's GuildHost parser. Both donor
-- generations scan space-delimited rules anywhere, clauses and trailing position.
local function read(line,minimum,bulo)
    local body=line:match("<LS([^<>]*)>"); if not body then return end
    local words={}; for word in body:gmatch("%S+") do words[#words+1]=word end
    local r={zone=tonumber(words[1])}
    for i,word in ipairs(words) do
        if word:match("^r%d+$") then r.rules=tonumber(word:sub(2)) end
        if word=="want" then r.want=words[i+1] end
        if word=="not" and not r.avoid then r.avoid=words[i+1] end
    end
    local x,y=words[#words]:match("^(%d+%.?%d*),(%d+%.?%d*)$")
    if x and y then r.x,r.y=tonumber(x),tonumber(y) end
    if bulo and r.x then r.x,r.y=r.x/100,r.y/100 end
    if minimum and (not r.rules or r.rules<minimum) then return end
    return r
end
for i,kind in ipairs({"want","not","blind","token"}) do
    for j,donor in ipairs({"LayerSwap","Bulo"}) do
        test("Rules3: "..kind.." current "..donor.." tag and fields",function()
            local N=H.load(); local line=lines(N)[i]
            eq(line,vectors.current[j].asks[i],"mark follows clauses and precedes position")
            local r=read(line,3,j==2); yes(r,"current host rules gate")
            eq(r.rules,3); eq(r.zone,100)
            eq(r.want,i==1 and "7-12" or nil)
            eq(r.avoid,i==2 and "7-0" or i==4 and "8-9" or nil)
            eq(r.x,j==2 and .2 or 20); eq(r.y,j==2 and .3 or 30)
            no(read((line:gsub(" r3","")),3,j==2),"unmarked request refused")
            no(read((line:gsub(" r3"," r2")),3,j==2),"old rules refused by new host")
            yes(#line<255)
        end)
        test("Rules3: "..kind.." older "..donor.." keeps fields",function()
            local N=H.load(); local line=lines(N)[i]
            local r,old=read(line,nil,j==2),read(vectors.older[j].asks[i],nil,j==2)
            eq(r.rules,3); eq(old.rules,2)
            for _,field in ipairs({"zone","want","avoid","x","y"}) do eq(r[field],old[field],field) end
        end)
    end
end
test("Rules3: LE host keeps any mark and h dash replies",function()
    local N=H.load()
    for _,family in pairs(vectors) do for _,donor in ipairs(family) do for _,line in ipairs(donor.asks) do
        yes(N.GuildHost.parse(line),donor.version.." request")
    end end end
    for _,mark in ipairs({"", " r2", " r3", " r99"}) do
        local line="inv layer <LS 100 want 7-12"..mark.." 20.0,30.0>"
        local req=N.GuildHost.parse(line); yes(req); req.name="Asker Pine"
        local own={self="own pine",zone=100,key="7",id="7-12",inInstance=false,inCombat=false,
            raid=false,leader=true,members={},member=true}
        local st=N.GuildHost.new(); st.on=true
        local verdict,reply=N.GuildHost.decide(st,req,own,100)
        eq(verdict,"invite"); eq(reply,"heard Asker Pine|7-12|100|h")
        st=N.GuildHost.new(); st.on=true; own.raid=true
        verdict,reply=N.GuildHost.decide(st,req,own,100)
        eq(verdict,"busy"); eq(reply,"heard Asker Pine|7-12|100|-")
    end
    no(N.GuildHost.parse("inv layer <LS 100 r3 want 7-12 20.0,30.0>"))
end)
test("Rules3: wire byte bound and optional position",function()
    local N=H.load()
    eq(N.Hop.RULES,3)
    eq(N.Hop.line(100,"7",12),"inv layer <LS 100 want 7-12 r3>")
    eq(N.Hop.lineToken(100,nil,.2,.3),"inv layer <LS 100 r3 20.0,30.0>")
    for _,line in ipairs({N.Hop.line(999999999,"999999999",999999999,1,1),
        N.Hop.lineNot(999999999,"999999999",1,1),N.Hop.lineBlind(999999999,1,1),
        N.Hop.lineToken(999999999,"999999999-999999999",1,1)}) do yes(#line<255) end
    local large=N.Hop.line(1e150,"7",1e150,.2,.3)
    yes(not large or #large<255,"even oversized numeric input cannot exceed wire budget")
end)
for _,status in ipairs({"h","s","p","o","-"}) do
    test("Rules3: reply "..status.." status and hosting",function()
        local N=H.load(); local line="heard Asker Pine|7-12|100|"..status
        local r=N.Hop.reply(line,"Host Cedar","Asker Pine")
        yes(r,"readable status"); eq(r.kind,"heard"); eq(r.status,status); eq(r.hosting,status=="h")
        local st=N.Hop.new(); st.pending={name="Host Cedar",short="host cedar",at=100}
        local text=N.Hop.receive(st,line,"Host Cedar","Asker Pine",101)
        local words={s="has hosting on but skipped this ask",p="is paused",o="has hosting off"}
        if words[status] then yes(text:find(words[status],1,true),"status text names verdict") end
    end)
end
test("Rules3: donor reply vectors and unknown status",function()
    local N=H.load()
    for _,family in pairs(vectors) do for _,donor in ipairs(family) do for _,line in ipairs(donor.replies) do
        local r=N.Hop.reply(line,"Host Cedar","Asker Pine"); yes(r,donor.version)
        eq(r.status,line:sub(-1)); eq(r.hosting,line:sub(-1)=="h")
    end end end
    for _,mark in ipairs({"x","H","hh","","true","?"}) do
        no(N.Hop.reply("heard Asker Pine|7-12|100|"..mark,"Host Cedar","Asker Pine"))
    end
end)
for _,status in ipairs({"s","p","o","-"}) do
    test("Rules3: HopAny "..status.." negative never hosting",function()
        local N=H.load(); local st=N.HopAny.new()
        st.round={at=100,firstSend=100,asked={["host cedar"]={name="Host Cedar"}},zone=100,from="8",
            negatives={},negative=0,answered={},replies={}}
        local r,_,note=N.HopAny.receive(st,"heard Asker Pine|7-12|100|"..status,"Host Cedar","Asker Pine",101)
        yes(r); no(r.hosting); eq(st.round.negative,1); no(st.round.host); no(note)
        no(st.book["host cedar"].host)
        N.HopAny.receive(st,"heard Asker Pine|7-12|100|"..status,"Host Cedar","Asker Pine",102)
        eq(st.round.negative,1)
    end)
end
