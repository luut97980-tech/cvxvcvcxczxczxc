# Mini guard repair, VNG iOS 2.34.1

Baseline: saved source revision 13. User reports that enabling the feature
still allows death on all tested maps. This review has no device trace that
establishes a single cause for those deaths.

## Confirmed defect

The prior eligibility function accepted only character states 0–3. The supplied
dump identifies states 4–7 as stun states, 14–16 as non-terminal transitions,
and 100/200/300 as animations. The old backend fails a new live-stun fixture;
the repaired backend passes. The new policy checks current HP, flags and result
flow rather than equating every non-locomotion state with death.

Terminal/dead, watcher, terminated and confirmed-result cases still relinquish
the client changes. A retained death flag can describe an earlier life. A goal
request is treated as pending only with current locomotion, movement/jump
permission, matching PlayerActorControl and no success/result flow. No HP,
death flag, goal flag or animation state is rewritten to manufacture revival.

## Local hazard query

The prior global FindObjectsByType(Collider) scan had an 8192-object cutoff.
The guard now uses the supplied dump's five-argument
Physics.OverlapSphereNonAlloc (RVA 0xA5A0038 recorded as evidence, resolved by
metadata at runtime) with radius 48, all layers and trigger mode Collide.
A 1024-element IL2CPP Collider array is rooted and reused until cleanup.
Returned counts and header/capacity are checked; saturation is surfaced as
incomplete coverage and does not produce a green applied claim. Existing
Phase discovery is unchanged. This does not prove an FPS budget on a phone.

The supplied native constructor initializes IgnoredColliders; inspection did
not justify treating a null list as the general cause, so no speculative object
construction was added. UNIT_CTOR_NATIVE.json records that read-only inspection.

## Visible state

The menu displays why protection is waiting or unsupported. KMG actor/unit
ownership remains required. A witnessed transition from applied state to
death/zero HP latches a recent failure for the existing monitor; its source
is not guessed. Current map IDs are populated for guard-only use as well.
The server protocol and web application need no new fields/reasons for this.

## Validation and limits

The checked-in GUARD_FIX_VALIDATION.json contains the final results: 18 portable
C++ programs and 92 Python packaging tests passed; 4 native Apple tests skipped.
Fixtures exercise live/dead state matrices, retained history, HP loss, result
ownership, suspension, restoration, retries, local query contracts and three
additional KMG map class names. These map cases are simulated Unity/IL2CPP.

This remains a partial client-side hazard filter and red-light latch, not the
full PC hook arrangement. It does not intercept every SendToServerHitDeadBox
call or prevent authoritative damage/elimination/results. Other controller
families are explicitly unsupported. Passing fixtures does not establish
invulnerability on all maps. No Apple SDK build, signed IPA, iPhone gameplay,
live-server damage test or phone performance measurement was performed.

Speed 0.01 increments, the provided RSA public key, signed-ticket verification,
and the previous platform helper file are preserved. Rebuild and approve the
new post-signing hash before device validation.
