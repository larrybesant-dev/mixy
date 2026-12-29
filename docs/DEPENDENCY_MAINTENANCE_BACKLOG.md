# Dependency maintenance backlog

The following upgrades remain non-blocking and should be handled separately:

- `agora-access-token` 2.0.4: the package is deprecated and has no newer
  compatible release. Migrating to `agora-token` requires validating token
  compatibility with the deployed Agora callable and Android/web room joins.
- ESLint 8.57.1: this is the final ESLint 8 release. Upgrade only after
  migrating the Functions lint configuration to flat config and validating
  ESLint 9/10 rule behavior.
- Dart `js` 0.6.7: this transitive dependency cannot currently resolve to the
  latest 0.7.2. Remove it through upstream Flutter package upgrades that expose
  `dart:js_interop`-compatible releases.

These items are intentionally excluded from the Firebase Functions 7.4.1 patch
because each requires its own compatibility validation.
