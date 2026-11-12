# MixVy

MixVy is a Flutter social/live-room app with Firebase, Riverpod, payments, moderation, and web support.

## Prerequisites
- Flutter SDK (stable)
- Dart SDK (bundled with Flutter)
- Firebase project configured for Auth, Firestore, Functions, Storage
- Node.js 22 (for Firebase Functions)
- Java 21+ (required for Firebase Firestore emulator and `npm --prefix functions run test:rules`)

## Local Setup
1. Install dependencies:
	- flutter pub get
2. Install function dependencies:
	- cd functions && npm install
3. Align the local Functions runtime version before using npm or Firebase Functions commands:
	- use Node 22 in `functions/` (`.nvmrc` and `.node-version` are provided)
4. Ensure required environment values are available for runtime:
	- FIREBASE_API_KEY_WEB
	- FIREBASE_API_KEY_WINDOWS
	- AGORA_APP_ID (if using live A/V)
	- STRIPE keys and function env vars for payment features

## Running the App
- Mobile/Desktop:
  - flutter run
- Web (Chrome):
  - flutter run -d chrome

## Web Build and Deploy Workflow
1. Build release web:
	- flutter build web --release --base-href "/"
2. Build release web with explicit version tag (recommended for production traceability):
	- flutter build web --release --base-href "/" --dart-define=APP_VERSION=1.0.0+001
3. Optional runtime compatibility patch:
	- powershell -ExecutionPolicy Bypass -File tools/patch_flutter_web_runtime.ps1
4. Deploy hosting:
	- firebase deploy --only hosting

## Android Build and Update Workflow
- Bundled assets, including Rooms category photos, update only when a new
  Android build is installed; deploying Firebase Hosting does not update an
  installed native app.
- Increment the `version` and build number in `pubspec.yaml`, then build:
  - `flutter build apk --release`
  - `flutter build appbundle --release`
- Do not add `--no-pub` to release builds after running `flutter pub get`.
  Release-mode plugin injection must run so test-only native plugins are
  removed from `GeneratedPluginRegistrant.java`.
- Install or distribute `build/app/outputs/flutter-apk/app-release.apk`.

## Stripe Test-Mode Subscriptions
- Creator subscription checkout stays disabled unless both values are supplied at build time:
  - `--dart-define=ENABLE_PAYMENTS=true`
  - `--dart-define=STRIPE_PUBLISHABLE_KEY=pk_test_...`
- Creator memberships support fixed Bronze, Silver, and Gold tiers priced from
  $2.99 through $49.99 per month. Existing single offers migrate as Bronze.
- Upgrades are prorated immediately. Downgrades keep the current entitlement
  through the paid period and take effect on the next successful renewal.
- Creator payout setup and cash-out requests require the separate
  `--dart-define=ENABLE_CREATOR_PAYOUTS=true` flag. Leave it unset for beta.
- Cloud Functions reject `sk_live_...` keys unless `ENABLE_LIVE_STRIPE=true`
  is explicitly configured for the deployment. Beta deployments must not set it.
- Never put a Stripe secret key (`sk_test_...` or `sk_live_...`) in a client build.
- Keep checkout gated until Connect onboarding, checkout completion, renewal, failed payment, cancellation, webhook delivery, and reconciliation have all passed in Stripe test mode.
- Failed Stripe webhook events are retried from
  `stripe_webhook_failures` by the scheduled recovery function; do not grant
  membership access from client state or a checkout redirect.
- Subscriber-only updates and lounges use server-authoritative subscription records. Clients cannot grant themselves membership access.

## Launch Monitoring Checklist (First 24 Hours)
- Keep one terminal on web/runtime logs for the first 2 hours after deploy.
- Watch for repeated routing, auth persistence, and connection errors.
- Monitor `route_committed`, `route_first_frame`, `loading_timeout`, Firestore
  listener failures, and `web_vitals` operational events.
- Spot-check every few hours for recurring stack traces and error spikes.
- If an issue spikes, pause rollout expansion and triage by app version from startup logs.

## Remote Kill Switches
- `enable_live_rooms` (default `true`)
- `enable_messaging` (default `true`)

Behavior:
- Local defaults are `true` so development remains fully enabled.
- Remote Config can override both flags at runtime.
- Feature gating is applied at route entry points for graceful shutdown (`/room/*`, `/live`, `/rooms`, `/create-room`, `/messages*`, `/friends`, `/whisper`).

## Operational Smoke Checks
- Toggle `enable_live_rooms=false` remotely and verify `/room/:id` and `/live` redirect safely.
- Toggle `enable_messaging=false` remotely and verify `/messages` redirects safely.
- Trigger 5 identical errors within 10 minutes and verify one escalation event is logged.
- Open hidden operational overlay (top-left long press or 6 taps within 3 seconds) and confirm version/environment/user/last-error values.

## Web Stability Notes
- Hosting rewrites are configured in firebase.json to route all paths to /index.html.
- Entry boot script is now stable and no longer force-clears browser caches every load.
- Hosting revalidates cached responses for `/`, deep links, and assets; runtime
  scripts and version metadata use no-store.
- Scheduled E2E health checks do not deploy. Push-triggered E2E deployments
  publish the pushed main or develop branch unless the head commit message
  contains `[skip deploy]`; the marker skips Hosting only, not the E2E checks.
  Release changes must be merged into the deployment branch before a later
  unmarked push to avoid reverting a local-only build.
- Architecture-gated production deployments build the exact validated main
  revision; manually requested deployments build the selected revision.
- Firestore web persistence keeps the last successful feed, profile, friend,
  and conversation snapshots available during reconnects.
- Firestore automatically detects whether browser long polling is required;
  long polling is not forced for healthy browsers.
- Primary routes mount only their active screen so hidden destinations do not
  open duplicate listeners.
- Messenger sounds and Buzz are disabled by default and can be enabled
  independently in Settings. Buzz sends are limited to one every 30 seconds
  per conversation on the sending client.

## Tests

Run the local Firebase emulator Playwright journey for authentication, room
creation, and real-time messaging:

```powershell
npm run test:e2e:emulator
```

The command builds the web app with emulator routing enabled, provisions two
isolated Auth/Firestore emulator users, runs Chromium against the Hosting
emulator, and writes the HTML report to `playwright-report/`. Java 21 or newer
is required by the Firebase emulators.

Profile photos on web and mobile are normalized to JPEG and uploaded to Firebase
Storage; profile documents store download URLs, not inline image data. Inputs
must be under 20MB, and processed uploads must be under the Storage rules' 5MB
limit. Cover photos are cropped to 1200x525. In Edit Social Profile, wait for
uploads to finish and select Save; reopening the editor must retain the avatar,
cover, and gallery.

Run profile photo persistence regressions:
- flutter test test/profile_photo_upload_service_test.dart test/profile_media_persistence_test.dart test/profile_controller_test.dart test/edit_profile_screen_test.dart test/profile_screen_test.dart
- node --test functions/test/profile_media.spec.js

Run focused tests:
- flutter test test/app_router_redirect_test.dart
- flutter test test/room_service_test.dart

Run Firestore rules verification:
- npm --prefix functions run test:rules
- pwsh -File tools/run_firestore_rules_tests.ps1

Run launch load harness (room + payment replay/idempotency):
- pwsh -File tools/run_launch_load_harness.ps1 -Cycles 3 -PressureRepeatsPerCycle 1 -Shuffle
- pwsh -File tools/run_launch_load_harness.ps1 -Cycles 2 -PressureRepeatsPerCycle 1 -IncludeRulesValidation

CI launch gate profiles:
- PR/Push: blocking lightweight profile (`Cycles=1`, `PressureRepeatsPerCycle=0`)
- Nightly/manual: deeper pressure profile with rules validation (`Cycles=3`, `PressureRepeatsPerCycle=1`, `-IncludeRulesValidation`)

Run full suite:
- flutter test

Run integration tests:
- flutter test integration_test/app_tour_test.dart -d windows
- See [TESTING.md](TESTING.md) for integration test patterns and modal dismissal best practices

## Key Project Docs
- MIXVY_PRODUCT_AUDIT_2026-03-29.md
- MIXVY_AUDIT_SUMMARY.md
- ONBOARDING.md
- RELEASE_VALIDATION_PROTOCOL.md
- POST_LAUNCH_CONTROL_SYSTEM.md
- CALIBRATION_48H_MAP.md
- FIRST_25_USERS_LAUNCH_PLAYBOOK.md
- FIRST_10_USERS_SIGNAL_CHECKLIST.md
- WHEN_NOT_TO_TOUCH_SYSTEM.md
- SCALE_PAST_25_USERS_GATE.md
- STABILITY_SCORECARD_4H_DASHBOARD.md

## Current Product Audit Direction
- Apple Sign In is intentionally deferred until web behavior is validated and stable in production.
- Current priority is web reliability, safety hardening, and account-control completion.
