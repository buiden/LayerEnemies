-- Pure same-layer policy. The caller supplies pending.now (a clock snapshot),
-- a canonical inviter key, and grouped=true for a group OR an instance.
-- Session trust is never saved; all effects and accounting belong to Main.
local _, N = ...
local S = N.Safe
local SL = {}
N.SameLayer = SL
function SL.new() return { trusted = true } end
function SL.decide(st, pending, inviter, shard, social, grouped)
    if not S.secret(shard) and shard == true then return "ignore" end
    if S.secret(shard) or shard ~= false then return "leave" end
    if not S.tab(pending) then return "leave" end
    local at, time = S.num(pending.at), S.num(pending.now)
    if pending.auto ~= true or pending.accepted or not at or not time
        or time < at or time - at > 120 then return "leave" end
    if not S.str(inviter,100) or not (inviter == pending.short
        or S.tab(pending.asked) and pending.asked[inviter]) then return "leave" end
    if S.secret(social) or social ~= false then return "leave" end
    local count = pending.sameDeclines == nil and 0 or S.num(pending.sameDeclines)
    if not count or count < 0 or count >= 5 then return "leave" end
    if not S.tab(st) or st.trusted ~= true then return "leave" end
    if S.secret(grouped) or grouped ~= false then return "leave" end
    return "decline"
end
function SL.moved(st, pending, host)
    if S.tab(st) and S.tab(pending) and S.tab(pending.sameFrom)
        and S.str(host,100) and pending.sameFrom[host] then st.trusted = false end
end
