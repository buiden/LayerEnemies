"""Rules-3/decline regressions: scratch-only, compiling, named assertion kills."""
from pathlib import Path
import json
import os
import re
import runpy
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
LUA = runpy.run_path(str(ROOT / 'test/verify.py'))['LUA']
MUTANTS = [
    ('remove-want-mark', 'Hop.lua', '"inv layer <LS %d want %s-%d r%d%s>", zone, server, uid, Hp.RULES, pos',
     '"inv layer <LS %d want %s-%d%s>", zone, server, uid, pos',
     'Rules3: want current LayerSwap tag and fields'),
    ('remove-not-mark', 'Hop.lua', 'return line and (line:gsub(" want "," not ",1)) or nil',
     'return line and ((line:gsub(" want "," not ",1)):gsub(" r%d+", "")) or nil',
     'Rules3: not current LayerSwap tag and fields'),
    ('remove-blind-mark', 'Hop.lua', '"inv layer <LS %d r%d %.1f,%.1f>",zone,Hp.RULES,x*100,y*100',
     '"inv layer <LS %d %.1f,%.1f>",zone,x*100,y*100',
     'Rules3: blind current LayerSwap tag and fields'),
    ('remove-token-mark', 'Hop.lua', 'return (line:gsub("^(inv layer <LS %d+) ","%1 "..clause))',
     'return ((line:gsub("^(inv layer <LS %d+) ","%1 "..clause)):gsub(" r%d+", ""))',
     'Rules3: token current LayerSwap tag and fields'),
    ('mark-before-clause', 'Hop.lua', '"inv layer <LS %d want %s-%d r%d%s>", zone, server, uid, Hp.RULES, pos',
     '"inv layer <LS %d r%d want %s-%d%s>", zone, Hp.RULES, server, uid, pos',
     'Rules3: want current LayerSwap tag and fields'),
    ('drop-1-exact-false', 'SameLayer.lua', '    if S.secret(shard) or shard ~= false then return "leave" end\n', '',
     'SameLayer: condition shard absent'),
    ('drop-2-click-window', 'SameLayer.lua',
     '    if pending.auto ~= true or pending.accepted or not at or not time\n        or time < at or time - at > 120 then return "leave" end\n', '',
     'SameLayer: condition older than 120'),
    ('drop-3-asked-name', 'SameLayer.lua',
     '    if not S.str(inviter,100) or not (inviter == pending.short\n        or S.tab(pending.asked) and pending.asked[inviter]) then return "leave" end\n', '',
     'SameLayer: condition unasked inviter'),
    ('drop-4-social', 'SameLayer.lua', '    if S.secret(social) or social ~= false then return "leave" end\n', '',
     'SameLayer: condition friend'),
    ('drop-5-count', 'SameLayer.lua', '    if not count or count < 0 or count >= 5 then return "leave" end\n', '',
     'SameLayer: condition sixth decline'),
    ('drop-6-trusted', 'SameLayer.lua', '    if not S.tab(st) or st.trusted ~= true then return "leave" end\n', '',
     'SameLayer: condition untrusted'),
    ('drop-7-group-instance', 'SameLayer.lua', '    if S.secret(grouped) or grouped ~= false then return "leave" end\n', '',
     'SameLayer: condition grouped'),
    ('cap-five-to-six', 'SameLayer.lua', 'count >= 5', 'count >= 6',
     'SameLayer: condition sixth decline'),
    ('trust-never-cleared', 'SameLayer.lua', 'then st.trusted = false end', 'then st.trusted = true end',
     'SameLayer: moved trust is session sticky and host scoped'),
    ('dispatcher-drops-sixth', 'Main.lua', 'guarded(M.partyInvite,...)', 'guarded(M.partyInvite,(...))',
     'SameLayer: five declines sixth left other layer still accepted'),
    ('paced-send-resets-count', 'Main.lua', 'r.pending=r.pending or {any=true', 'r.pending={any=true',
     'SameLayer: later paced send keeps count and reached hosts'),
    ('no-move-observation', 'Main.lua', 'N.SameLayer.moved(M.sameLayer,w.pending,w.short)', '',
     'SameLayer: live trust after accepted later moved'),
    ('token-inequality-as-move', 'Main.lua', 'local key=N.Trust.numeric(M.store,time)\n    if transfer or key and w.from', 'local key=N.Trust.own(M.store,time)\n    if transfer or key and w.from',
     'SameLayer: hidden token change is not a move but transfer is'),
    ('paused-becomes-host', 'Hop.lua', 'hosting = host == "h"', 'hosting = host == "h" or host == "p"',
     'Rules3: reply p status and hosting'),
    ('guild-offline-is-absent', 'Adapters.lua',
     'local ok,entry=pcall(read,i)\n        local key=ok and socialName(entry)',
     'local ok,entry,_,_,_,_,_,_,_,online=pcall(read,i)\n        local key=ok and socialName(entry)\n        if key==want and online==false then return false end',
     'SameLayer: social evidence offline guildmate'),
    ('guild-ambiguous-is-absent', 'Adapters.lua', 'local member=guildContact(want)',
     'local member=guildContact(want)\n    if member==true and S.call(GetNumGuildMembers)>1 and A.guildMember(full)==false then member=false end',
     'SameLayer: social evidence guildmate plus other realm namesake'),
    ('social-realm-sensitive', 'Adapters.lua', 'return key and base(key)', 'return key',
     'SameLayer: social evidence guild namesake only'),
    ('guild-incomplete-is-absent', 'Adapters.lua',
     'if not unknown and S.num(S.call(GetNumGuildMembers))==count then return false end', 'return false',
     'SameLayer: social evidence guild empty roster name'),
    ('guild-count-change-ignored', 'Adapters.lua',
     'if not unknown and S.num(S.call(GetNumGuildMembers))==count then return false end',
     'if not unknown then return false end',
     'SameLayer: social evidence guild count changed'),
    ('friend-offline-is-absent', 'Adapters.lua',
     'if S.tab(info) and socialName(info.name)==want then return true end',
     'if S.tab(info) and socialName(info.name)==want then return info.connected==true end',
     'SameLayer: social evidence offline friend'),
    ('friend-named-misses-are-absence', 'Adapters.lua',
     'local count=S.num(S.call(api.GetNumFriends))',
     'if not unknown then return false end\n        local count=S.num(S.call(api.GetNumFriends))',
     'SameLayer: social evidence offline friend namesake'),
    ('friend-incomplete-is-absent', 'Adapters.lua',
     'if not unknown and S.num(S.call(api.GetNumFriends))==count then return false end', 'return false',
     'SameLayer: social evidence friend partial list'),
    ('friend-count-change-ignored', 'Adapters.lua',
     'if not unknown and S.num(S.call(api.GetNumFriends))==count then return false end',
     'if not unknown then return false end',
     'SameLayer: social evidence friend count changed'),
    ('auto-off-notice-hides-declines', 'Main.lua',
     'Auto accept and leave is off. Same-layer invites during a hop you clicked may still be declined.',
     'Auto accept and leave is off: invites and groups are left to you.',
     'SameLayer: auto off notice explains clicked hop declines'),
    ('nondeclined-same-skips-round-stop', 'Main.lua',
     'if same and declineSameLayer(name,shard) then return end',
     'if same then declineSameLayer(name,shard); return end',
     'SameLayer: nondeclined invite stops round stranger'),
    ('declined-invite-stops-round', 'Main.lua',
     'if same and declineSameLayer(name,shard) then return end',
     'if same then declineSameLayer(name,shard) end',
     'SameLayer: declined invite keeps round sending'),
]


def run(root, suite):
    return subprocess.run([str(LUA), 'test/harness.lua', '--only', suite],
                          cwd=root, capture_output=True, text=True, timeout=120)


def main():
    assert LUA, 'Set LAYERENEMIES_LUA to a Lua 5.1 binary'
    results = []
    # ROOT is checkout-relative; TMPDIR may select an authorized scratch root.
    with tempfile.TemporaryDirectory(prefix='le-rules3-', dir=os.environ.get('TMPDIR', ROOT)) as tmp:
        root = Path(tmp)
        for folder in ('LayerEnemies', 'test'):
            shutil.copytree(ROOT / folder, root / folder, ignore=shutil.ignore_patterns('__pycache__'))
        shutil.copy2(ROOT / 'README.md', root / 'README.md')
        for suite in ('Rules3', 'SameLayer'):
            base = run(root, suite)
            assert base.returncode == 0 and 'RESULT:' in base.stdout, base.stdout + base.stderr
        for label, filename, old, new, named in MUTANTS:
            target = root / 'LayerEnemies' / filename
            original = target.read_text()
            assert original.count(old) == 1, ('stale anchor', label, original.count(old))
            try:
                target.write_text(original.replace(old, new, 1))
                subprocess.run([str(LUA), '-e', 'assert(loadfile("LayerEnemies/' + filename + '"))'],
                               cwd=root, capture_output=True, check=True, timeout=30)
                proc = run(root, named.split(':', 1)[0])
                output = proc.stdout + proc.stderr
                assertions = [re.sub(r'0x[0-9a-fA-F]+', '0xADDR', line) for line in output.splitlines()
                              if line.startswith('FAIL ' + named + ':') and 'expected' in line]
                killed = proc.returncode != 0 and 'RESULT:' in output and bool(assertions)
                results.append({'mutant': label, 'killed': killed, 'named_test': named,
                                'assertions': assertions,
                                'reason': 'named assertion failure' if killed else 'no complete named assertion kill'})
                print(('KILLED ' if killed else 'SURVIVED ') + label + ': ' + named, flush=True)
            finally:
                target.write_text(original)
    report = os.environ.get('LAYERENEMIES_RULES3_REPORT')
    if report:
        data = json.dumps(results, indent=2) + '\n'
        path = Path(report)
        if not path.exists() or path.read_text() != data:
            path.write_text(data)
    count = sum(row['killed'] for row in results)
    print(f'RESULT: {count}/{len(results)} rules3 mutants killed', flush=True)
    assert count == len(results), [row for row in results if not row['killed']]


if __name__ == '__main__':
    main()
