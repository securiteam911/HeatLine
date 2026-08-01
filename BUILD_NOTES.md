# Heat Line — build notes

SwiftUI, MVVM, iOS 16.0, zero third-party dependencies. 7,596 lines across 44 Swift files.
Release build: zero warnings; the `.app` contains only the binary, `Assets.car`, `Info.plist`,
`PkgInfo` and the generated icons.

    xcodebuild -scheme HeatLine -destination 'generic/platform=iOS Simulator' \
               -configuration Debug build CODE_SIGNING_ALLOWED=NO

Scheme `HeatLine` is shared (`xcshareddata/xcschemes/`) for CI. Sources are picked up by the
Xcode-26 file-system-synchronized group — dropping a `.swift` file into `HeatLine/` adds it to the
target, and **only** `.swift` files and `Assets.xcassets` may live there, because that group sweeps
everything else into the Resources phase.

## ⚠️ Xcode re-adds template junk while the project is open

Observed during this build: the bundle cleanup was applied at **21:35**, and by **22:04** a running
Xcode had put back the push `.entitlements` + `CODE_SIGN_ENTITLEMENTS`, an `Info.plist` carrying
`NSAppTransportSecurity` and `UIBackgroundModes`, a generic `NSCameraUsageDescription` for an app
with no camera, and the entire **Firebase SPM package** (Auth + Database + Messaging, 13 transitive
packages including GoogleAppMeasurement and a Google ads SDK) — whose 18 resource bundles then
shipped inside the `.app` despite no source file importing it.

That is why the fix is a re-runnable script rather than a one-off edit:

    python3 tools/clean_bundle.py            # clean, then report
    python3 tools/clean_bundle.py --verify   # report only

**Run it after closing Xcode and again before archiving.** It is idempotent and it self-checks.

## Deviations from the specification, and why

1. **Open-Meteo instead of WeatherKit (§13).** Your call. WeatherKit needs a
   `com.apple.developer.weatherkit` entitlement and a provisioned App ID; without those every fetch
   fails and the app sits permanently in its manual-entry fallback. The spec's derived solar model
   is implemented in full regardless — Open-Meteo's `shortwave_radiation` is **not** substituted for
   it, because the derivation is the signature depth. METHOD names the actual provider and carries
   the CC-BY attribution.
2. **No Firebase, no auth, no account screens (§14, §8 page 5).** The wrapper's Zero Tolerance rule
   overrides the spec, matching the Harvest Ladder precedent. Onboarding stays 4+2, but page 5 —
   originally a sign-in — now asks how many of the last fourteen days you worked in the heat, which
   is what acclimatisation is computed from everywhere else. That is *more* honest than the spec's
   pre-selected default, and it keeps the dial-advance gesture on every page.
3. **Wind height correction added beyond the spec.** Weather services report wind at 10 m; the globe
   sits at working height. A log-law correction to 1.1 m (z₀ = 0.03 m, factor 0.62) is applied
   before the still-air clamp. Omitting it makes every reading optimistic by 0.4–1.0 °C of WBGT —
   an error in the unsafe direction. Constant and roughness are shown in METHOD.
4. **`-HLTab <n>` launch argument**, DEBUG-only, opens the app on a given tab. Test scaffolding for
   scripted simulator runs, same pattern as `-HLSelfCheck`, unreachable from the UI, compiled out of
   release.

## Verified numerics — `EngineSelfCheck`, 870 assertions

Runs under `#if DEBUG` behind `-HLSelfCheck` (unreachable from the UI, so it can never be mistaken
for seeded data). Also compiles standalone, because `Models/` and `Engine/` depend on Foundation
alone:

    swiftc -O -o /tmp/selfcheck HeatLine/Models/*.swift HeatLine/Engine/*.swift main.swift

Both blocking ship-checklist items resolved:

- **Item 17 — globe constants: the spec's claim holds.** a = 0.0189, b = 1.0, c = 0.05 gives
  ΔTg = **+16.20 °C** at S = 900 / v = 1 m/s and **+8.76 °C** at v = 3, against the spec's ≈16 and ≈9
  targets. ΔTg is exactly linear in S.
- **Item 16 — table transcribed and asserted monotonic** in both directions for all eight columns.
  Still needs checking against the current published ACGIH edition before release; the code is
  correct with respect to the figures as transcribed.

Three corrections the assertions encode:

- **Stull is in radians, not degrees.** The prompt asserted degrees. Degrees gives Tw = 1048 °C at
  20 °C/50 % — two orders of magnitude out — and only radians satisfies the physical identity
  Tw → T as RH → 100 %. Swift's `atan` is already correct, so the naive transcription is the right
  one and the file says so, because "convert to degrees" is the tempting wrong fix.
- **Acceptance criterion 4 cannot pass as worded.** It asks for less than a full band per 0.5 °C.
  A band is 25 % of the hour = 15 minutes. Measured by sweeping every column at 0.01 °C:

  | column | worst Δ per 0.5 °C |
  |---|---|
  | acclimatised / unacclimatised **light** | **15 min — exactly one band** |
  | moderate (both states) | 10 min |
  | heavy, very heavy (both states) | 5 min |

  So the criterion holds everywhere except the two light-work columns, where the step is exactly one
  band rather than less than one. The cause is the published table: acclimatised light lists 31.0
  *twice* and unacclimatised light lists 28.0 and 28.5. Coalescing duplicated thresholds while
  keeping the higher work fraction is what holds it to one band; dropping that, or anchoring the
  first band at 100 % instead of its midpoint, both make it worse. Restating it in air temperature
  does not help either — d(adjWBGT)/d(airT) measures 0.776 at RH 20 % and 0.972 at RH 80 %.
  **It ships documented, asserted at the measured bound, with the band edges drawn on the tick
  ladder and the 0.55 s shadow sweep making the jump legible.** Smoothing it would mean inventing
  numbers, which §10 bans.
- **Timezone cancels out of true solar time**: `LST = UTC + lon/15 + EoT/60`. No `TimeZone` lookup
  and no DST branch anywhere, so the app is correct on a phone with the wrong zone set.

Two colour findings, both acted on: clay on chalk is **3.55:1** and ember on the dark surface is
**3.21:1** — below AA for small text. Clay and ember are therefore fills, rules, arc sectors and
72pt display only; small-text emphasis uses `textPrimary` beside a coloured rule. "Ember keeps its
luminance in dark mode" is honoured as *most saturated, lowest-value chromatic in both schemes* —
literal equal luminance (0.077) would be invisible on `#191714`.

## Verified in the simulator

- **Ship checklist 2 + 3 together (the portfolio's known failure mode).** A session anchored 70
  minutes in the past, loaded cold from `session.json`: the app opened on the correct phase with
  **9:46** remaining computed from the wall clock, "work until 22:15", and the replay line
  *"While you were away: rest at 21:15, back to work at 21:55."* — both boundaries named, in order.
- All-stop (ember arc, written copy, no 0/60), no-restriction (needle in the shade sector, no
  invented ratio), restricted (**20 / 40** at 72pt, verified by hand against the model), empty,
  and shade-estimate labelling.
- Dark mode on Dial and Shifts; the ember all-stop keeps its presence at night.
- Season chart with 22 shifts: open marks for estimates, filled for measured, 14-day strip reading
  11 days and correctly offering acclimatised in Setup.

## Two bugs found by running it, not by reading it

- **`SessionView` rendered nothing at all.** `TimelineView(.periodic(from: .now, by: 1))` re-anchors
  its schedule at a fresh `.now` on every body evaluation, and `reconcile` publishes on each tick —
  so the view invalidated itself in a tight loop and never drew. Replaced with a stored
  `Timer.publish(...).autoconnect()`; the countdown is still computed from the wall clock, the tick
  only says "look again".
- **A shift logged without a completed cycle collapsed to a zero-height chart bar**, hiding it from
  the one screen that exists to show it. `workedHours` now falls back to the shift's elapsed span.

## Known gaps

- **Ship checklist 16 is still open**: the ACGIH figures need verifying against the current
  published edition. The interpolation is correct with respect to what is transcribed.
- **Spec §11's device pass "iPhone SE — arc and all three rings visible without scrolling"** is not
  met and is not reachable: the spec's own §5.1 layout (header + arc + disclaimer + tick-ladder
  readouts + three rings + START) exceeds one 4.7-inch screen. The Dial scrolls. Reported rather
  than quietly reinterpreted.
- Notification delivery at a phase boundary was not observed end to end in the simulator; the
  scheduling path is asserted (deterministic 32-slot id space, remove-before-add, `rearm` adds
  only) but the buzz itself wants a device test.
- The crew view is deferred exactly as §14 specifies — no paths are written, since there is no
  backend.
