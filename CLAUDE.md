# CLAUDE.md — QUALITY GATE BLOCK (Build Nova 2.1)
# Paste this into the project CLAUDE.md, above the build instructions.
# The spec (§15) says what must be true; this says the agent must verify it
# before declaring the build done.

## HARD GATE — run before you report the app as finished

Do not report completion until you have actually checked each item below in
the code you produced. Report the checklist back as a list with pass/fail,
not as a claim that "everything is done".

### G1 — Bundle configuration
- `Assets.xcassets/AppIcon.appiconset/` contains the 1024 PNG **without an
  alpha channel**, and `Contents.json` names it via `filename`. Verify with:
  `python3 -c "import struct;d=open(P,'rb').read();i=d.index(b'IHDR');print(struct.unpack('>IIBB',d[i+4:i+14]))"`
  — the fourth value must be `2`, not `6`.
- No `.entitlements` file exists unless a real capability needs it, and
  `CODE_SIGN_ENTITLEMENTS` is unset when there is no file.
- `Info.plist` contains ONLY: `ITSAppUsesNonExemptEncryption`, the usage
  descriptions for capabilities the code actually calls, and `UILaunchScreen`.
  Delete `UIBackgroundModes`, `BGTaskSchedulerPermittedIdentifiers` and
  `NSAppTransportSecurity` unless you can point at the code that needs them.
- `IPHONEOS_DEPLOYMENT_TARGET` is the same value in the project-level and
  target-level build configurations. Grep both.
- `INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone` is portrait only.
- Every usage-description string is a specific sentence about this app.
  Never "We need your permission to use camera in application".
- Grep the target's resource phase for `CLAUDE.md`, `.gitignore`,
  `codemagic.yaml`, `README` — they must not be bundled.

### G2 — Symbol availability
- Collect every `systemName:` string in the project and check each against the
  deployment target. Symbols introduced later render as an invisible gap with
  no compiler error. When in doubt, choose the older symbol.

### G3 — Data safety
- No `Data` blob (photo, signature, PDF) is stored inside the persisted model.
  Binary goes to `Application Support/<App>/media/` and the model stores the
  filename. Downscale to ≤1600px on save.
- Deleting any entity also: removes its child records, deletes its media
  files, and cancels its scheduled notifications. Write the cascade and then
  re-read the delete function to confirm all three happen.
- Persistence is debounced (300–500 ms), encodes off the main thread, and
  `flush()` is called on `scenePhase != .active`.
- No demo data is created at launch. A sample loader may exist only behind a
  launch argument and must be unreachable from the UI.

### G4 — Input
- Numeric fields hold a local `@State String`, disable the grouping separator,
  and parse on commit. Never round-trip through a formatter on every keystroke.
- Every screen containing a `.decimalPad` field has a keyboard toolbar with
  Done, and a background tap dismissal.
- Where the domain has negative values (elevations, temperatures, deltas), the
  keyboard allows a minus sign.

### G5 — Notifications
- Identifiers are deterministic and derived from the record id.
- Cancellation builds its id list synchronously and removes before adding.
  Never cancel inside a `getPendingNotificationRequests` completion handler
  while also adding in the same function — the callback lands after the adds
  and deletes them.
- A one-shot is never scheduled for a past date, and a toggle that cannot
  schedule does not switch on.
- On `scenePhase == .active`, re-arm anything enabled in-app but absent from
  the system's pending list.
- Authorization is requested at the moment the user enables a reminder, not at
  launch and not during onboarding.

### G6 — Presentation
- One `.sheet` modifier per view. Multiple sources use `.sheet(item:)` with an
  enum. Never two `.sheet(isPresented:)` on the same view.
- Never present a sheet from inside an action-sheet button in the same cycle —
  use a `Menu` or defer to the next runloop.
- `UIActivityViewController` sets `popoverPresentationController.sourceView`.
- Navigation destinations are `@ViewBuilder`, not `AnyView`.
- Tab content stays mounted (opacity + `allowsHitTesting`), not a `switch`.

### G7 — Accessibility & polish
- Fonts go through `UIFontMetrics` / `.relativeTo:` with an explicit
  `.dynamicTypeSize(...)` cap.
- Navigation and tab chrome resolve per colour scheme; nothing is hard-coded
  to one appearance.
- Formatters are `static let`.
- Any derived value read from a `body` is memoised.

### G8 — Network (only if the spec has §13)
- URLSession only. Cache-first: the screen renders from the cached file
  immediately, then revalidates.
- Airplane mode on a cold first launch shows a designed state with copy, never
  a bare spinner or a raw error.
- Each error class has its own written message.
- Location permission is requested in context and declining leaves a manual
  entry path.
- The API's attribution string appears where its terms require it.

### G9 — Account (only if the spec has §14)
- Onboarding teaching pages run before any auth screen.
- Every Firebase auth error code maps to a written message.
- Security rules restrict reads and writes to `auth.uid`.
- Database persistence is enabled and the app works offline.
- **Delete Account** exists in Settings, within two taps, and performs:
  confirm → re-authenticate → delete `/users/{uid}` → delete Storage objects →
  `user.delete()` → sign out → wipe local files. It reports failure honestly
  if any step fails. "Sign out" is a separate, non-destructive action.

### G10 — Domain safety
- If the app advises on health, structural safety, food safety or animal
  welfare, a disclaimer is visible inside the app on the screens that give the
  advice — not only in the store listing.

## VARIANCE GATE (Build Nova 2.1)
Before writing UI, read the last three lines of `registry.md`. The seven DNA
fields of this app — nav paradigm, interaction archetype, palette family,
type combination, shape language, splash construction, onboarding pattern —
must each differ from all three. Patterns older than three entries are
available again; nothing is banned permanently. Append this app's line to
`registry.md` when the build is done.

## ONBOARDING GATE
Onboarding always ships: 3-4 pages that teach the subject, then 1-2 pages
where the user enters their own first real data. No Skip button. No permission
prompts. No fictional defaults. It is replayable from Settings.
