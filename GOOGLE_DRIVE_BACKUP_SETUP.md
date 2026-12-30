# Google Drive Backup — Setup Guide

Warrio Tracker can back up its local data to the user's own Google Drive,
**encrypted on-device** before it ever leaves the phone (see
`lib/services/backup_encryption_service.dart`). Google never has access to
the plaintext data or the passphrase that protects it.

This document is for developers setting up the Google Cloud OAuth
credentials this feature needs. No server/backend is involved — it's a
pure client-side (installed app) OAuth flow via `google_sign_in`.

## 1. Google Cloud Console project

1. Go to <https://console.cloud.google.com/> and create (or reuse) a project.
2. **APIs & Services > Library** → enable the **Google Drive API**.
3. **APIs & Services > OAuth consent screen**:
   - User type: External (or Internal if using a Google Workspace org).
   - Scopes: add `.../auth/drive.file` (the app only ever sees files *it*
     creates — never the user's whole Drive).
   - Add yourself as a test user while the app is unverified; Google's
     verification review is only needed before a public production launch
     with this scope at scale.

## 2. OAuth client IDs

Create **two** OAuth client IDs under **APIs & Services > Credentials >
Create Credentials > OAuth client ID**:

### Android
- Application type: Android
- Package name: `com.techapps.warriotracker` (see `android/app/build.gradle.kts`)
- SHA-1 certificate fingerprint: add **both** your debug and release
  signing certificates' SHA-1 (get via
  `keytool -list -v -keystore <path-to-keystore>`; the debug keystore is
  usually `~/.android/debug.keystore`, password `android`).
- No code changes are required in `AndroidManifest.xml` for this —
  `google_sign_in` resolves the client automatically from the package name
  + SHA-1 registered in Cloud Console via Google Play services.

### iOS
- Application type: iOS
- Bundle ID: match `ios/Runner.xcodeproj` (`PRODUCT_BUNDLE_IDENTIFIER`).
- After creating it, copy the **iOS URL scheme** value (looks like
  `com.googleusercontent.apps.XXXXXXXXXXXX-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx`).
- Paste it into `ios/Runner/Info.plist`, replacing the placeholder
  `REPLACE_WITH_REVERSED_IOS_CLIENT_ID` inside the `CFBundleURLTypes` entry
  that's already there.

## 3. Minimum platform requirements

- Android: `minSdk` must be ≥ 21 (already the case — see
  `android/app/build.gradle.kts`, which uses `flutter.minSdkVersion`).
- iOS: `google_sign_in` 6.x requires iOS 13+. Check
  `ios/Podfile`'s platform line if you hit a build error about this.

## 4. What the app does with the access it's granted

- Scope: `drive.file` only — the app cannot browse or read any file it
  didn't create itself.
- A single folder, **"Warrio Tracker Backups"**, is created in the user's
  Drive (`lib/services/google_drive_backup_service.dart`) to hold encrypted
  backup blobs (`.wtbk` files, `application/octet-stream`).
- Every backup is `zip(products+notes+warranties JSON + referenced images)`
  → `AES-256-GCM` encrypted with a key derived (Argon2id) from a
  user-chosen passphrase → uploaded. The last 5 backups are kept; older
  ones are pruned automatically.
- Disconnecting the account in-app (Settings → Google Drive Backup →
  Disconnect) revokes the app's Drive access grant; existing backups stay
  untouched on Drive but become inaccessible to the app until reconnected.

## 6. Mandatory sign-in behavior (as of this change)

Google Sign-In is now a **required gate** before the dashboard, not an
optional Settings action:

- After onboarding, every user must sign in with a Google account
  (`lib/screens/auth/google_signin_gate_screen.dart`) — there is no "skip"
  or offline-only path. This also applies to existing installs that were
  previously used fully offline; the next app open after this update will
  show the sign-in gate before the dashboard.
- The very first time a given account signs in on a given device, if that
  account's Drive already has backups (e.g. restoring on a new device, or
  after a reinstall), the app offers to restore the latest one right there
  (passphrase required - cached ones are reused automatically). This is a
  one-time offer per account per device (tracked via a
  `drive_restore_offered_<email>` flag in `SharedPreferences`), not
  repeated on every launch.
- Declining the restore, not having a remembered passphrase, entering the
  wrong passphrase, or being offline at that moment never blocks app
  entry — the user still reaches the dashboard and can restore later from
  Settings > Google Drive Backup.
- Disconnecting the account from Settings now immediately returns the user
  to the sign-in gate (instead of leaving them in a dashboard session with
  no valid Drive account until next restart).

**Known limitation to be aware of:** because sign-in is mandatory, a
device with no Google account configured and no Google Play Services
available cannot use the app at all. There is intentionally no local/guest
mode fallback at this time.

## 7. Testing checklist before release

- [ ] Sign in → back up → sign out → sign back in → list backups → restore.
- [ ] Restore with the wrong passphrase shows a generic
      "could not unlock" error (never reveals whether the file was
      corrupted vs. the passphrase was wrong).
- [ ] Airplane mode: every action shows a clear "no internet connection"
      message instead of crashing or hanging.
- [ ] Revoke the app's access from
      <https://myaccount.google.com/permissions> and confirm the app
      prompts to reconnect rather than failing silently.
