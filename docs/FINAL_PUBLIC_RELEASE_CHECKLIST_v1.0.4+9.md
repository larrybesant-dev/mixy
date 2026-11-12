# MixVy Final Public Release Checklist

Generated: November 12, 2026

Target release:

- App: MixVy
- Flutter version: `1.0.4+9`
- Android package: `com.mixandmingle.mixandmingle`
- iOS bundle identifier: `com.mixvy.app`
- Firebase project: `mixvy-v2`

This checklist records local verification plus the production room-population
validation completed against `mixvy-v2`. It does not claim that Play Console,
App Store Connect, Firebase production rules, or store declarations have been
updated.

## 1. Current launch gates

| Gate | Status | Evidence or required action |
|---|---|---|
| Android release AAB | PASS | Clean release build succeeded and signature verification passed. |
| Windows release runner | PASS | CMake/MSBuild produced the executable, 39 DLLs, and Flutter assets. |
| Privacy policy | PASS | `https://mixvy-v2.web.app/privacy.html` returned HTTP 200. |
| Account deletion page | PASS | `https://mixvy-v2.web.app/account-deletion.html` returned HTTP 200. |
| Production room population | PASS | All 9 room documents and 48 participant documents satisfy the hardened unique/disjoint population and exact member-count invariants. Legacy positional avatar arrays were migrated to UID-keyed maps. |
| Firestore security rules | PASS | Hardened rules and the rolling-client room-join compatibility fix are deployed to `mixvy-v2`; the emulator suite passes 57/57. |
| Production room entry | PASS | An authenticated deployed-web client joined an existing room without Firestore 4xx responses or permission errors after the compatibility hotfix. |
| Google Play Data Safety form | BLOCKED | The mapping below is ready, but the live Play Console answers have not been inspected or submitted. |
| Google Play app-content declarations | BLOCKED | Ads, target audience, content rating, app access, financial features, and health declarations require console confirmation. |
| Google Play production access | UNVERIFIED | Confirm closed-test eligibility and review status in Play Console. |
| Google Play listing assets | BLOCKED | Feature graphic and upload-ready 512px icon are absent; the two local screenshots are identical. |
| iOS Firebase configuration | BLOCKED | `GoogleService-Info.plist` is absent. |
| iOS push signing | BLOCKED | No Runner entitlements file or `aps-environment` entitlement is present. |
| Apple privacy manifest | BLOCKED | No app-level `PrivacyInfo.xcprivacy` is present; archive-time SDK manifest validation is still required. |
| iOS archive and signing | BLOCKED | Must be archived on macOS with the production Apple team/profile and uploaded to App Store Connect. |
| App Store privacy details | BLOCKED | The Apple privacy-label mapping below has not been entered in App Store Connect. |

Do not begin a public rollout until every `BLOCKED` or `UNVERIFIED` gate has
been resolved.

## 2. Verified production artifacts

### Android

- Command sequence:
  - `flutter clean`
  - `flutter pub get`
  - `flutter build appbundle --release`
- Artifact: `build\app\outputs\bundle\release\app-release.aab`
- Size: 169,612,170 bytes (161.8 MB)
- SHA-256:
  `43338D48EE29E049F252945AC169DF7C023E431B4844D67E73CD2A204BFE2AC5`
- Merged manifest:
  - Package: `com.mixandmingle.mixandmingle`
  - Version name: `1.0.4`
  - Version code: `9`
- Release registrant references to `integration_test` or `patrol`: `0`
- `jarsigner -verify`: passed

The Android upload certificate is self-signed and not timestamped, which is
normal for an Android upload key. Play Console must still confirm that its
certificate fingerprint matches the registered upload key.

Before upload, confirm that version code `9` has never been uploaded to any
Play track. Google Play version codes are immutable and cannot be reused. If
code `9` already exists, increment the Flutter build number and rebuild.

### Windows

- Command: `flutter build windows --release`
- Artifact: `build\windows\x64\runner\Release\mixvy.exe`
- Size: 17,544,704 bytes
- SHA-256:
  `ED08080D4EB298E41496158954ADDD03C26ADC2C15A40DDC446AB8FEB163838A`
- Bundled DLL count: 39
- `data` directory: present
- `data\flutter_assets` directory: present

Windows verification does not replace Android or iOS store review.

## 3. Google Play Data Safety mapping

Google requires declarations for data collected by the app and its SDKs. A
transfer to a provider may qualify for Google's service-provider exemption
from "sharing" only if the provider processes data on MixVy's behalf and under
MixVy's instructions. Confirm the current Firebase, Agora, and Stripe
contracts before selecting "not shared."

| Google Play category | MixVy data and evidence | Required/optional | Purposes | Proposed console declaration |
|---|---|---|---|---|
| Location | Dating coordinates are requested with Android coarse and fine permissions, read at low accuracy, rounded to two decimals, and used for distance filters. | Optional | App functionality, personalization | Declare location collected. Conservatively select precise location while `ACCESS_FINE_LOCATION` remains in the manifest; remove fine permission and retest before declaring approximate-only. |
| Personal info | Email, user ID, username/display name, profile image, age, gender, relationship status, biography, interests, race/ethnicity and sexuality preferences where supplied. | Email/user ID required for accounts; most profile fields optional | Account management, app functionality, personalization, safety | Declare each applicable personal-information subtype as collected and linked to identity. Sensitive dating attributes require explicit disclosure. |
| Financial info | Coin balances, purchase history, cash-out and subscription records; Stripe handles payment processing. | Optional | Purchases, fraud prevention, account management | Declare purchase history. Declare payment information if Stripe SDK/web flows transmit it from the app; do not claim MixVy stores full card numbers unless verified. |
| Messages | Room chat, whispers, direct messages, message metadata, reactions, and moderation records. | Optional after account creation | App functionality, safety and fraud prevention | Declare other in-app messages as collected, linked, and retained until deletion/retention rules apply. |
| Photos and videos | Profile/avatar/cover/gallery media, intro videos, posts, stories, chat media, and live video transport. | Optional | App functionality, personalization, safety | Declare photos and videos. Retained uploads are collected; live video may be marked ephemeral only if it is not recorded or retained. |
| Audio files | Live-room/call microphone audio and any user-supplied audio/profile music. | Optional | App functionality | Declare audio. Mark live audio ephemeral only when Agora/WebRTC and MixVy do not record or retain it. |
| Files and documents | No general document-upload feature was verified. | N/A | N/A | Select not collected unless a production feature or SDK introduces document uploads. |
| App activity | Onboarding completion, login method, purchases, viewed items, room health and product interactions sent to Firebase Analytics. | Automatically collected when analytics is enabled | Analytics, app functionality, fraud/security | Declare app interactions and other user-generated activity as collected. |
| App info and performance | Crashlytics fatal/nonfatal events, diagnostics, recovery attempts, connection health, logs, build/device context. | Automatically collected | Analytics, app functionality, security | Declare crash logs and diagnostics. |
| Device or other IDs | Firebase/FCM installation and notification tokens, analytics identifiers, authenticated user IDs, RTC participant identifiers. | Required for enabled services; notifications are user-controllable | App functionality, notifications, analytics, security | Declare device or other IDs. |
| Contacts | MixVy friend/follower graphs are in-app relationships; no address-book upload SDK was verified. | N/A | N/A | Select not collected for device contacts unless contact import is added. |
| Health and fitness | No health or fitness collection was verified. | N/A | N/A | Select not collected. |
| Web browsing | No web-browsing history collection was verified. | N/A | N/A | Select not collected. |
| Calendar | No calendar collection was verified. | N/A | N/A | Select not collected. |

### Global Data Safety answers

- [ ] Data collection: **Yes**
- [ ] Data sharing: determine per data type after confirming the
      service-provider exemption for Firebase, Agora, and Stripe.
- [ ] Data encrypted in transit: **Yes**, subject to confirming every custom
      endpoint and provider configuration uses TLS.
- [ ] Users can request deletion: **Yes**
- [ ] Account-deletion URL:
      `https://mixvy-v2.web.app/account-deletion.html`
- [ ] Privacy-policy URL: `https://mixvy-v2.web.app/privacy.html`
- [ ] State that operational logs can remain for up to 30 days and legally
      required financial/safety records can be retained longer.
- [ ] Confirm the declarations match all enabled production SDK versions,
      not only direct application code.
- [ ] Export the completed Play Console Data Safety answers and retain them
      with the release record.

## 4. Apple App Privacy mapping

Enter these in App Store Connect after validating the final archive's SDK
privacy manifests:

| Apple category | Proposed treatment |
|---|---|
| Contact Info | Name and email address: collected, linked to identity, used for app functionality and account management. |
| User ID | Collected and linked to identity for authentication, rooms, messaging, moderation, and purchases. |
| Sensitive Info | Dating/profile attributes such as race/ethnicity and sexual orientation: collected only when supplied, linked to identity, used for personalization/app functionality. |
| Coarse Location | Rounded dating coordinates: collected when permission is granted, linked to identity, used for app functionality. Revalidate Apple's current precision definition against the final implementation. |
| Purchases | Coin purchases, subscriptions, and transaction history: linked to identity, used for app functionality and fraud prevention. |
| Payment Info | Processed by Stripe. Declare if the final Stripe flow makes this data available to MixVy or a third-party SDK beyond real-time request servicing. |
| Photos or Videos | Uploaded profile/social media: collected and linked. Live video is real-time unless recording is explicitly enabled. |
| Audio Data | Live-room/call audio and uploaded audio: declare according to final retention behavior. |
| Other User Content | Posts, profiles, room content, reports, and reactions: collected and linked. |
| Emails or Text Messages | Direct messages, room chat, and whispers: collected and linked. |
| Product Interaction | Firebase Analytics and room telemetry: collected and generally linked through user/app identifiers. |
| Crash Data, Performance Data, Other Diagnostic Data | Firebase Crashlytics and connection diagnostics: collected for analytics and app functionality. |
| Device ID | Firebase installation, messaging, analytics, and service identifiers: collected. |
| Tracking | Proposed **No** only if MixVy and its SDKs do not link data across other companies' apps/sites for advertising, do not use advertising identifiers for tracking, and do not share with data brokers. |

Required iOS completion work:

- [ ] Download the production `GoogleService-Info.plist` for bundle
      `com.mixvy.app` and add it to the Runner target.
- [ ] Create the production Runner entitlements file.
- [ ] Enable Push Notifications and Background Modes/remote notifications as
      required by the final messaging implementation.
- [ ] Confirm `aps-environment` is correct for the distribution profile.
- [ ] Generate or validate `PrivacyInfo.xcprivacy` declarations for MixVy and
      every embedded SDK.
- [ ] Archive on macOS using the production Apple team and distribution
      profile.
- [ ] Confirm dSYM upload for Crashlytics.
- [ ] Upload to App Store Connect and resolve all archive privacy/signing
      warnings.
- [ ] Complete age rating, review notes, demo account/app-access instructions,
      export compliance, content rights, and App Privacy.

## 5. Store asset specifications and current gaps

### Google Play

| Asset | Required specification | Current status |
|---|---|---|
| Store icon | Exactly 512 x 512, 32-bit PNG with alpha, maximum 1024 KB. | BLOCKED: no dedicated 512 x 512 upload asset was found. Launcher mipmaps do not replace the store icon. |
| Feature graphic | Exactly 1024 x 500, JPEG or 24-bit PNG without alpha. | BLOCKED: absent. |
| Screenshots | JPEG or 24-bit PNG without alpha; 320-3840 px; longest side no more than twice the shortest; up to 8 per device type. | BLOCKED: only two 1280 x 720 files exist and they are byte-identical, so there is only one distinct screenshot. |
| Recommended phone set | At least four real UI screenshots at 1080 x 1920 portrait or 1920 x 1080 landscape for recommendation eligibility. | Create onboarding/auth, discovery, live room, messaging, and profile/payment-safe screens. |
| Tablet set | At least four real tablet UI screenshots, 1080-7680 px, 9:16 portrait or 16:9 landscape. | Create separate 7-inch and 10-inch/tablet captures if those form factors are distributed. |

Asset content rules:

- Show the real production UI and current version.
- Do not show personal test-user data, secrets, payment credentials, or
  unlicensed third-party content.
- Keep the feature-graphic focal point centered and away from crop zones.
- Avoid rankings, testimonials, prices, "Free," "Best," "#1," awards, or
  time-sensitive claims.
- Add concise alt text to graphical assets where the console supports it.

### Apple App Store

- App Store Connect accepts 1-10 screenshots per device size in PNG/JPEG
  without alpha.
- Required iPhone target: Dynamic Island medium display. Accepted portrait
  sizes include 1179 x 2556 and 1206 x 2622; landscape is the inverse.
- Because MixVy supports iPad, provide at least one 13-inch iPad screenshot.
  Accepted portrait sizes include 2064 x 2752 and 2048 x 2732; landscape is
  the inverse.
- A 1024 x 1024 App Store icon is present in the iOS asset catalog. Confirm it
  has no transparency and matches the approved production brand.
- The local 1280 x 720 screenshots are not accepted iPhone/iPad screenshot
  dimensions and cannot be used as the required Apple set.

## 6. Google Play closed-test to production workflow

1. In Play Console, verify the current closed-testing release, package,
   version code, review status, targeted countries, tester list, and opt-in
   duration.
2. If the developer account is a personal account created after November 13,
   2023, confirm at least 12 testers remained continuously opted in for at
   least 14 days.
3. Preserve a summary of tester engagement, feedback, defects found, and
   changes made.
4. Run and review the Play pre-launch report. Resolve crashes, ANRs,
   accessibility issues, and device compatibility failures.
5. Complete Store Listing, Data Safety, App Content, Content Rating, Pricing
   and Distribution, target audience, app access, and account deletion.
6. On the Play Console Dashboard, select **Apply for production** when
   eligible. Complete:
   - About your closed test
   - About your app/game
   - About your production readiness
7. After production access is approved, go to **Test and release >
   Production** and create a release.
8. Upload the verified AAB only if version code `9` is unused. Otherwise bump
   the build number and rebuild.
9. Confirm Play App Signing accepts the upload certificate and inspect the
   generated device APKs.
10. Add release notes, resolve every blocking console error, and submit for
    review.

Important: Google states rollout-percentage options are unavailable for a
first production release. The first production launch publishes to all users
in the selected countries/regions when started. Use closed/open testing and
limited country targeting if a restricted first launch is required. Staged
percentages apply to production updates.

## 7. Staged rollout policy for production updates

This percentage schedule is a MixVy operational policy, not a Google-mandated
schedule:

1. Start at 5%.
2. Hold for at least 24 hours and a meaningful sample.
3. Increase to 10% if all gates below pass.
4. Hold for at least 24-48 hours.
5. Increase to 25%, then 50%, with a monitoring hold at each stage.
6. Increase to 100% only after all technical and support gates remain green.

At each stage:

- Open **Test and release > Production > Release details**.
- Review installation volume, rollout history, Android vitals, crashes, ANRs,
  ratings, reviews, and support tickets.
- Open Firebase Crashlytics and filter to version `1.0.4` / build `9`.
- Compare crash-free users and crash-free sessions with the previous stable
  release.
- Review new fatal issues, regressions, issue velocity, affected devices/OS
  versions, nonfatal payment/auth/room errors, and breadcrumbs/custom keys.
- Verify auth, room join/leave, mic queue, messaging, gifts, purchases,
  account deletion, and push-notification health.

Suggested internal advance gates:

- Crash-free users and sessions remain at or above 99.5%.
- No new release-blocking fatal issue or ANR regression.
- No confirmed payment duplication/lost-credit incident.
- No auth outage, room-join outage, privacy leak, or account-deletion failure.
- No material increase in one-star reviews or support contacts.

Halt the rollout immediately for a security/privacy incident, payment
integrity failure, account loss, crash/ANR spike, or core room outage. In Play
Console, halt the release, preserve evidence, triage by release/device/OS,
ship a higher version code, validate it in testing, and resume or replace the
rollout only after the fix is verified.

## 8. Crashlytics and telemetry verification

Before public release:

- [ ] Use an internal or closed-test build to force one controlled test crash.
      Never expose a test-crash control in production.
- [ ] Relaunch the app so the report uploads.
- [ ] Confirm the issue appears in Firebase Crashlytics within the expected
      reporting window.
- [ ] Verify release version/build, user identifier policy, custom keys,
      breadcrumbs, fatal/nonfatal classification, and stack-symbol quality.
- [ ] On iOS, test without the Xcode debugger attached and confirm dSYM upload.
- [ ] Confirm diagnostic metadata never contains message bodies, access
      tokens, payment details, precise coordinates, or other sensitive values.
- [ ] Create alert ownership for fatal regressions, velocity alerts, and
      payment/auth/room-health operational alerts.

## 9. Review and support operations

- Check Play Console and App Store Connect review status daily while pending.
- Respond to reviewer requests with a stable demo account and exact feature
  navigation steps; do not send credentials through public issue trackers.
- Triage reviews by crash, billing, login, room/media, safety, and usability.
- Reply without exposing account details or promising unsupported refunds.
- Route billing disputes through Google Play, Apple, or Stripe as applicable.
- Preserve release notes, artifact hashes, console declaration exports,
  tester evidence, and incident decisions for each build.

## 10. Final go/no-go checklist

- [x] Production room data normalized and validated with
  `npm --prefix functions run validate:rooms:production`.
- [x] Hardened Firestore rules deployed to `mixvy-v2` and smoke-tested.
- [x] Current source changes reviewed and committed.
- [ ] Full CI and emulator suites green on the release commit.
- [ ] Android version code confirmed unused.
- [ ] Android upload certificate accepted by Play Console.
- [ ] Closed-test and production-access requirements confirmed.
- [ ] Data Safety and all App Content forms submitted and reviewed.
- [ ] Feature graphic, 512px icon, and distinct phone/tablet screenshots
      uploaded.
- [ ] Play pre-launch report has no release-blocking issue.
- [ ] iOS Firebase plist, entitlements, privacy manifest, signing, archive, and
      dSYMs verified.
- [ ] App Store Privacy, age rating, review access, screenshots, and review
      notes complete.
- [ ] Crashlytics test event and alert routing verified.
- [ ] Rollback owner, support owner, and incident channel assigned.
- [ ] Explicit human go/no-go approval recorded.

## Official references

- Google Play Data Safety:
  https://support.google.com/googleplay/android-developer/answer/10787469
- Google Play preview assets:
  https://support.google.com/googleplay/android-developer/answer/9866151
- Google Play release workflow:
  https://support.google.com/googleplay/android-developer/answer/9859348
- Google Play production access requirements:
  https://support.google.com/googleplay/android-developer/answer/14151465
- Apple App Privacy:
  https://developer.apple.com/app-store/app-privacy-details/
- Apple screenshot specifications:
  https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications
- Firebase Crashlytics test implementation:
  https://firebase.google.com/docs/crashlytics/flutter/test-implementation
