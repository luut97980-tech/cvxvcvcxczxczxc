# PTG iOS licensing review — SignedR1

Date: 2026-12-06. Scope: owner-provided four iOS 2.34.1 menu sources and the
shared license server. This is a source review and local negative testing,
not a successful crack of an installed iOS binary or a complete product audit.

## Findings and changes

| Finding | Evidence | Change |
| --- | --- | --- |
| Client did not verify server license signatures | Baseline red runtime grant accepted HTTP 200/ok with no cryptographic proof; normal callbacks also relied on response fields | Verify exact ticket bytes with pinned RSA-3072 public DER and Apple Security RSA-PSS/SHA-256 |
| Local state and permissive response paths could authorize without a verified ticket | Plain settings contained validity; normal code contained a release-not-approved success path | Always restore unlicensed; runtime-only finite grants; remove success fallback |
| Device ID alone could recover a license token | Server check path recovered a device without a matching token | Require token hash plus matching device, including legacy API clients |
| Release auto-approval was unsuitable for new protected iOS distribution | Global setting could approve arbitrary new client-reported fingerprints | New PTG-iOS family enters pending after license authentication and needs owner approval |
| Async and cached state needed bounded lifetime | Stale callbacks/settings are not a license authority | Request generation guards and at most 300-second runtime leases; continuous clock counts sleep |

The source-level grant probe returned `1` for unsigned success with the prior
red grant policy and `0` with the new policy using the same call. This probe
does **not** demonstrate exploitation of the released dylib on a device.

Signed claims checked: schema, strict boolean success, issuer, product,
positive license ID, protocol, nonce, device ID, build ID, image hash, token
SHA-256, issue time, signed deadline and optional license expiry. The verifier
uses the server's `keydesk-license-v1` NUL-separated domain followed by decoded
ticket bytes, without JSON reserialization. RSA-PSS salt length is SHA-256's
digest length. Wrong/unsigned/malformed proofs never grant a new session.

The server keeps existing signing material. `export-ios-public` writes only
PKCS#1 public DER, refuses overwriting the private-key path, does not open the
database or start Discord, and refuses to create new keys if the original key
is absent. The production trust header is now configured with the user-provided
RSA-3072 public DER in all four menu sources. SHA-256 of the PKCS#1 DER: `13c1ec402331cc9ac2d994efbda4486fa5966ade8e8400014f84a49d1f8bae67`. Each embedded header was decoded back to the exact supplied bytes and compiled with g++. The supplied key was not checked against a live signed hosting response. The fixture public key remains separate from the production key.

## Verification

- Server: 40 tests passed (32 existing web/Discord tests and 8 security tests).
- iOS packaging Python: 90 passed, 4 Apple-specific tests skipped on Linux.
- Portable C++: 22 executables compiled with g++ and passed across four sources.
  CMake is not installed here, so its generated build was not exercised.
- Independent cryptography check: valid server wire format accepted;
  modified signature/body rejected. Public DER generator accepted a public
  fixture and rejected malformed input.
- Native verifier: 19 positive/negative fixtures supplied for the macOS
  unittest step. **Not executed here**; no Apple SDK is installed.
- The license-only revision preserved the feature backend/UI. Features R8 now
  updates those files for Phase, mini guard, PC-style Speed and selected floating
  controls; see FEATURE_PORT_R8.md for the current feature review.
- No live server deployment, real Discord login, IPA signing, native dylib
  build, device security test or iPhone gameplay test was performed.

Reproduce server tests after installing requirements:

```bash
python -m unittest discover -s . -p 'test_*.py'
```

From each menu source on macOS, run the existing portable CMake tests plus:

```bash
python3 -m unittest discover -s tests -p 'test_*.py'
bash build_dylib.sh
```

Native build requires macOS/Xcode. The supplied public DER is now included at each menu source root together with its generated trust header; native compilation and device validation remain outstanding.

## Deployment and residual risks

Back up app.py and all data before updating. Keep the original signing key,
database, bot token environment and hosting command. Export only public DER
and pin that key in each source. Approve the exact post-signing dylib hash on
the owner's server. Loss of a token now requires key reactivation; hardware-ID
auto-resume no longer grants a token on its own. Existing desktop tickets
retain their previous 20-second lifetime; iOS receives 300-second tickets.

Client-reported hashes are not attestation: a modified client can report a
different hash. A person controlling an iPhone can patch client-side checks.
Local settings/token confidentiality is not solved by signature verification.
The configured HTTP transport still exposes key/token contents in transit;
HTTPS migration remains outstanding and was not silently claimed as completed.
Current source hardening does not retrofit verification into already-issued
old binaries. Retire old releases through the existing administration controls
and distribute the new build after native/device verification.

Apple continuous-clock reference used during implementation:
https://developer.apple.com/documentation/kernel/1646199-mach_continuous_time

## Public-key integration update

The supplied file is a valid 398-byte PKCS#1 RSA-3072 public key with exponent 65537. No private material was received or generated. This update changes trust configuration, public-key files, documentation and package manifests only; it does not change the licensing logic or game functions from archive 10.

## Features R8 integration

The same supplied public key remains pinned in all four sources. The feature update uses build ID `PTG-iOS-2.34.1-FeaturesR8`, revision 8 installer manifests and the original protocol-2 signed ticket checks. It adds two authenticated monitor feature IDs. Current test results are recorded in FEATURE_PORT_R8_VALIDATION.json; earlier counts above describe the license-only validation. Native compilation/device validation remains outstanding.
