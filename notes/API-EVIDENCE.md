# API evidence

## Same-layer invitation decline (1.3.3)

Read-only donor evidence: LayerSwap **1.14.69**, `LayerSwap.lua` 8697–8726,
4821–4823 and 2509–2511; BuloLayerForever **3.0.49**, `Ask.lua` 1127–1170
and 1215–1219 (line numbers after CR stripping). Both interpret the sixth
`PARTY_INVITE_REQUEST` argument as `isXShard`: exactly `false` means same
shard; `true` means another shard. This is **the donors' reading, unproven by
us**. Neither the installed game's argument delivery nor its reliability was
measured. Missing or secret sixth arguments cause no decline and retain the
previous invitation path. The count and distrust switch are session-only.

The previously pinned Forever UI mirror
`bebcb6bf309cf41b41bd74f8ca651e6a105b2676` was read again: Classic
`Blizzard_Game/Classic/EventImplementation.lua` 61–71 names argument six
`isXShard`, formats `INVITATION`/`INVITATION_XREALM` with the inviter, optionally
appends `ACCEPTING_INVITE_WILL_REMOVE_QUEUE`, and displays `PARTY_INVITE`.
The popup's `inviteAccepted` flag suppresses its decline-on-hide path.
Wire owns the one protected decline API lookup; it marks before hiding and
closes only an exactly matching readable invitation, immediately and next
frame, with a new-invite generation guard. Unreadable or different popup text
is left visible. These source facts and mock lifecycle tests do **not** prove
native event ordering, popup timing, action permission or taint behavior.

The same pinned mirror's `FriendListDocumentation.lua` declares named
`C_FriendList.GetFriendInfo`, indexed `GetFriendInfoByIndex` (both may return
nothing), and numeric `GetNumFriends`; its `RequiresFriendList` precondition
returns nothing on failure. The decline-only check reads full and short names,
then all indexed character friends, under `pcall` and secret checks. Named nil
misses alone do not prove absence. Any matching character name protects the
invite, regardless of online flags or realm suffix, in either the friend list
or guild roster. The separate guild scan does not change `guildMember`'s online,
unambiguous host-eligibility contract. Invalid/missing rows or counts, changing
counts, unavailable APIs and a missing guild roster yield unknown, never absence.
A bounded, complete readable non-match from both lists is required to decline.
Real friend-list readiness and the donors' sixth-argument interpretation
remain unverified. **Not tested in game** (alpha, owner's decision).

Checked the Forever-era Blizzard UI mirror commit
70ef1b2fd78061a73f886c4a1e79dc5b5cff6d5e by fetching the named
API documentation files read-only. This is source-level evidence, not a real
Forever client run.

Base URL:
https://github.com/Gethe/wow-ui-source/tree/70ef1b2fd78061a73f886c4a1e79dc5b5cff6d5e/Interface/AddOns/Blizzard_APIDocumentationGenerated

- PlayerScriptDocumentation.lua, GetPlayerInfoByGUID, line 770:
  global function; MayReturnNothing=true; arguments: guid;
  returns localizedClass, englishClass, localizedRace, englishRace, sex,
  name, realmName, optional level (eighth return). SecretArguments is
  AllowedWhenTainted. The adapter still checks function availability at
  runtime, wraps it in pcall, and checks every return for secrecy. This
  documents no faction return; race is not used to infer faction.
- UnitDocumentation.lua, UnitFactionGroup, line 1207:
  accepts unitName and optional checkDisplayRace=false; returns factionGroupTag
  and localized faction. The adapter requires readable Alliance/Horde tags
  for both player and observed unit, never infers faction from hostility.
- FriendListDocumentation.lua, C_FriendList.IsIgnored, line 235:
  accepts a string token, returns boolean isIgnored; RequiresFriendList=true.
  Missing, secret, or throwing implementations make the privacy gate fail
  closed. This source declaration does not establish friend-list readiness
  or name-normalization behavior in the actual client.

Third-party reference inspection (not copied into the addon):

- BuloLayerForever 3.0.24 Core.lua lines 266-280: NS:On(event, fn), callbacks
  receive event arguments without namespace/self; Layer.lua lines 305-329
  changes full current ID through LFS_RAW and LFS_LAYER. No exported tentative
  query was found. Radar.lua lines 86-95 records only timestamp/hostility/source.
- WarEffortScout 0.2.13 Protocol.lua header defines C/E/H grammar, field bounds,
  class codes, hash algorithm, and modulo-hour timestamp positions. Comms.lua
  lines 1158-1205 filters ignored senders, guild/public contexts and silent mode.
  Config.lua exposes the initialized settings as WarEffortScoutDB. Legacy
  enablement is local, so receipt of ZRAD1 is not treated as permission to read it.

The two NPC-GUID identifier methods remain source-author assumptions until
paired-client transfer/zone tests establish their actual behavior.

## Tracked-target wire names (build 0.2.0)

Inspected WarEffortScout 0.2.13 source in the read-only reference cache:

- Protocol.lua 86–110: Hash3 is DJB2 with unsigned 32-bit modulo and three
  least-significant base-62 digits; NameKey lowercases name, appends '-',
  then lowercases realm after removing spaces and hyphens. Empty realm is
  valid and still leaves the trailing hyphen.
- Detect.lua 56–62: ReadEnemy reads both UnitName returns as name/realm, falls
  back to homeRealm if the second return is absent/empty, then hashes NameKey.
  Detect.Init initializes homeRealm from GetNormalizedRealmName/GetRealmName.
- Util.lua 50–57 and Probe.lua 685–687 explicitly describe Forever's second
  UnitName return as surname and join readable parts with a space for display.
  Comms.lua 1167 runs Ambiguate(sender, 'none'). The display convention does
  not change the detector's actual name/second-return hashing behaviour.
- Bulo Core.lua 138–168 and LayerSwap LayerSwap.lua 227–255 read the surname
  separator constant with a space fallback; LayerSwap notes that the player's
  own UnitName can already contain the full name in its first return.

Independent Python-derived fixed vectors, asserted by the Lua harness:
  alice-testrealm -> Zzm; alice- -> YNz.
Real collision fixture: pfkmeclrzj- and cuhfvpbgza- both hash to Y8Y.
These matches remain possible identities, never asserted identities.

At the Blizzard UI mirror commit above, Shared/ChatFrameUtil.lua 383–386
implements ChatFrameUtil.SendTell via SendTellWithMessage with empty text;
GetActiveWindow at 496–498 returns ACTIVE_CHAT_EDIT_BOX. These are source
checks only. SendTell itself formats and parses native whisper text. We have
not proved Forever's surname targeting or Insert behaviour in a live client;
missing/throwing APIs fall back to recipient/message instructions. No chat
send API is invoked by LayerEnemies.

## Group target observation (guild-intel PR 1)

The Forever mirror was resolved again for this addition, not assumed from the
older baseline: `bebcb6bf309cf41b41bd74f8ca651e6a105b2676`, version
`1.60.1.70938`. The needed declarations remain in
[`UnitDocumentation.lua`](https://github.com/Gethe/wow-ui-source/blob/bebcb6bf309cf41b41bd74f8ca651e6a105b2676/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua):

- `UnitIsVisible(unit: UnitToken?) -> bool`, with
  `SecretArguments = "AllowedWhenUntainted"` (lines 2428–2439).
- `UNIT_TARGET`, synchronous, one non-nil `unitTarget: UnitTokenVariant`
  payload (lines 4869–4875).

These are source declarations, not a successful addon-operation probe. Event
registration is protected; group tokens and visibility results are checked
through Safe, and unreadable instance/visibility states are refused. The
harness observes `party2target` and `raid5target`, not a native client.
It does not establish that Forever delivers those events to addons, exposes
the target fields in each combat state, or uses visibility as a reliable
same-area test. Those three points remain explicitly unknown.
