# 0032. AI and VV identity secrets live in plain files, not the Keychain

## Status

Accepted

## Context

Opening Sadoyo asked, several times, for the login keychain password:
"Sadoyo wants to access key "com.sadoyo.app.ai" in your keychain", and
the same for "Sill Remote Access (recognition key)" and
"(paired devices)". Clicking "Always Allow" did not stop the next
launch from asking again.

The cause is per-app Keychain access control on legacy login-keychain
items. The AI keys (`AIKeychain`, service `<bundle id>.ai`) and the VV
host identity (`KeychainIdentityStore`, service `me.saffer.sill.remote`)
live in the login keychain because the app is signed with a self-signed
identity and has no `keychain-access-groups` entitlement, so the
data-protection keychain — which asks no questions — is not reachable.
macOS records an "Always Allow" grant as one app entry (bundle path plus
code requirement) on each item. This repository's workflow launches
rebuilt apps — `build/stage/Sadoyo.app` in each of several worktrees,
the Developer variant with its own bundle id — so every bundle is a new
applicant, and every new launch of a rebuilt build prompts again, once
per item.

The maintainer's decision: these particular secrets are not worth a
password prompt. They are the custom-endpoint bearer token, the Splash
status key, and the VV host identity; losing them means re-entering a
key or re-pairing, not exposure of personal data.

## Decisions

- **`AIKeyStore` replaces `AIKeychain`.** The endpoint key and the
  Splash key live in plain app preferences under the pre-engine keys
  `selectionToolbarLocalAIKey` and `notchSplashAPIKey`. A one-time
  launch migration reads the old Keychain items, keeps any value
  already in the preferences, stores it, and deletes the Keychain
  items; the mark `aiSecretsMigrated` makes it run exactly once. That
  read is the app's only Keychain access, so at most one password
  prompt per key can appear — on the first launch after the update —
  and no later launch touches the Keychain.
- **The VV host injects `FileIdentityStore`.** `VVService` passes the
  vendored `FileIdentityStore` a per-bundle directory,
  `Application Support/<bundle id>/SillHost` (directory 0700, every
  file 0600, an `flock` leaves one host per directory). The vendored
  `KeychainIdentityStore` stays in the tree for a signed build that
  wants Keychain-grade identity.
- **Both keys stay out of settings backups** by joining
  `SettingsBackupSupport.machineStateKeys` (they are registered
  defaults, so they would otherwise travel).
- **The Keychain read is a seam.** `AIKeyStore.migrateKeychainSecretsIfNeeded`
  takes the read/delete closures, so the test suite never touches the
  live Keychain.

## Consequences

- These secrets are plaintext on disk: any process running as the user
  can read the preferences and the 0600 identity files. The
  require-pairing record moves with them, so the property the 2026-09-27
  Sill security review (recorded in 0029) relied on — the keychain
  keeping the Mac's signing key for Sill alone — is traded away on
  self-signed builds: a same-user process can read the host key and
  forge the signed "pairing off" record. Accepted by the maintainer for
  these keys. A Developer ID-signed build with `keychain-access-groups`
  can restore the protection without a prompt by injecting
  `KeychainIdentityStore` (and the data-protection keychain) again.
- The first launch after the update may ask for the login keychain
  password once per AI key (the migration reads the item it is
  deleting). Later launches never read the Keychain.
- The VV switch is not migrated: the new file store starts with a fresh
  Mac identity, so an already-paired iPhone re-pairs once. The orphaned
  login-keychain items (`me.saffer.sill.remote`) are never read again;
  delete them with Keychain Access (or `security delete-generic-password`)
  if they should go.
- The uninstall sweeps already cover the file locations
  (`Library/Application Support`), and the keychain sweeps in the
  uninstaller stay, cleaning old items.
- No user-facing strings changed, so no localization work.

## Related code

- `Sources/Vorssaint/Services/AI/AIKeyStore.swift`, `AIEngine.swift`,
  `Sources/Vorssaint/App/AppDelegate.swift` (launch migration).
- `Sources/Vorssaint/Services/VV/VVService.swift` (store injection).
- `ThirdParty/VV/SillHost/HostIdentity.swift` (`FileIdentityStore),
  `KeychainIdentityStore.swift` (kept for signed builds).
- `Sources/Vorssaint/Core/SettingsBackupSupport.swift` (`machineStateKeys`).
- Tests: `Tests/AIEngineTests.swift` (key store), `Tests/VVFeatureTests.swift`
  (identity store).
- Records: 0029 (vendored host), 0030 (shared AI engine, amended).
