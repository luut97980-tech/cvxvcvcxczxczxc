# PTG iOS Features R8

Target: VNG 2.34.1, build 235046. Reference: the supplied U448 PC source.
The supplied iOS dump and framework hashes are checked against the existing
2.34.1 profile. Source changes cover four menu variants; the PC input is unchanged.

## Behavior

**Phase.** The PC code enumerates other actors' visual colliders and explicitly
follows the controller/motor capsule even when outside the visual hierarchy.
The iOS implementation follows the same ownership chain, then adds those
colliders to the local unit's `IgnoredColliders` list. This keeps remote
renderers and world colliders intact. It excludes the local capsule and local
transform subtree, checks remote UID/owner links, deduplicates entries and
retains pre-existing ignored entries when disabled.

**Speed.** The two Speed variants support 1.00–10.00x in 0.01x steps independently for lobby and
mini-game. The writer scales stable/extra/buff ground speed, air speed and jump
speed by f and both gravity vectors by f². It validates all fields and desired
values before writing, keeps a non-compounding baseline, reads back writes,
rolls back partial failures, respects new game values and rejects mismatched
field types/offsets. Existing death/respawn gates remain; no death flags are
cleared. No-Speed variants reserve slot 5 and keep it unavailable.

**Mini guard.** Only an alive local KMG actor in battle state 5, with no goal,
watch/result/success state, is eligible. Hazard colliders matching the current
unit's dead-box/dead-line tags are ignored; finish wins on overlapping tags.
For the matching GreenRedLight game/control, a tracked `_isSendAttack` latch
uses the existing client branch that exits before sending a local action
report. This is an alternative to the PC inline callbacks. It does not change
HP, revive actors or override server results. Timing and effectiveness on a
live iPhone are unverified.

**Floating controls.** An expandable NÚT RỜI section independently chooses any
available feature. Selection changes visibility only. Detached buttons remain
when the panel is collapsed, show ON/OFF, route to the same licensed feature
actions, support drag with tap suppression, avoid one another and the launcher,
and clamp to safe display bounds. Pin preferences/positions persist; runtime
feature activation remains off on cold start. Legacy Speed position is retained.

## Evidence and validation

- `FEATURE_CONTRACTS_R8.json` records 34 checked iOS field declarations/types/offsets,
  PC source hash, iOS dump hash and framework hash.
- `native_feature_evidence.json` contains read-only ARM64 disassembly of the
  supplied framework, including the base ignored-list filter, default/other
  filter tail calls, KMG collision paths, dead-box reporting and red-light gate.
  No PC RVA is used as an iOS address; runtime bindings use IL2CPP metadata.
- Collision fixtures exercise explicit motor capsules, visual colliders,
  owner rejection, local capsule protection, pre-existing entries, independent
  Phase/Guard ownership, death/respawn, goal/result gates, suspension, license
  loss, oversized input, restoration retry and cleanup.
- Speed fixtures additionally check launch/gravity scaling and restoration,
  external baseline changes, non-compounding updates, death/respawn and destroyed
  native-unit handling.
- ImGui tests exercise each detached control while collapsed, independent
  selection, checkbox save, rotation, clamping, overlap avoidance and license
  gating, along with prior menu behavior.
- Packaging checks exercise the real manifest generator in all four sources;
  revision 8 has the exact feature set for each variant.
- The web monitor accepts both new feature IDs and distinguishes verified
  client application from display output. Existing bot/web regression tests run
  against that app; no real Discord or hosting session is contacted.

Final machine-readable results are in `FEATURE_PORT_R8_VALIDATION.json`.
The Apple-native signature test remains skipped here. Native Plugin.mm,
Apple SDK build, IPA signing, iPhone touch delivery, live physics, server
responses and performance were not tested. CMake is unavailable here; portable
targets are compiled directly with g++ using equivalent source sets.

## Deployment

Build the chosen source with macOS/Xcode or its existing workflow, package and
sign with the existing installer, and approve the matching post-signing hash
for `PTG-iOS-2.34.1-FeaturesR8` in the web administration page. The existing real
RSA public key and signed-ticket checks remain pinned. Update the included
app.py to accept the two new telemetry IDs; keep all existing data and secrets.
Current HTTP transport remains unchanged. This update does not establish
remote attestation or remove the prior client-side tampering limitations.

## Speed precision update

Speed now uses integer hundredths (100 = 1.00x), increments/decrements by one hundredth and displays two decimal places. New persisted keys distinguish the unit from legacy tenths and migrate previous factors without changing them. The selected range remains 1.00–10.00x. Targeted ImGui and motion tests check 1.00 → 1.01, boundaries, migration and the corresponding real backend multipliers; see SPEED_PRECISION_VALIDATION.json for this update.
