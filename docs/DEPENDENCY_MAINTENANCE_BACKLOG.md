# Dependency maintenance backlog

The following upgrades remain non-blocking and should be handled separately:

- `agora-access-token`: replace the deprecated package after validating token
  compatibility with the deployed Agora callable and Android/web room joins.
- ESLint 8: migrate the Functions lint configuration to the current ESLint
  flat-config format before upgrading the major version.
- Dart `js`: remove or replace the transitive deprecated package when its
  upstream Flutter dependencies expose `dart:js_interop`-compatible releases.

These items are intentionally excluded from the Firebase Functions 7.4.1 patch
because each requires its own compatibility validation.
