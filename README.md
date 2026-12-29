# Kooli

Kooli is a Flutter app for tracking daily wages. The existing GitHub repository, Firebase project and Android application ID still use the original WageFlow identifiers.

[Download Kooli 1.2.1 for ARM64 phones](https://github.com/ananduep93/WAGEFLOW-APP/releases/download/v1.2.1/Kooli-1.2.1-arm64.apk) · [Universal Android APK](https://github.com/ananduep93/WAGEFLOW-APP/releases/download/v1.2.1/Kooli-1.2.1.apk) · [Latest release notes](https://github.com/ananduep93/WAGEFLOW-APP/releases/latest)

Choose one APK. The smaller ARM64 file is a complete app for phones such as Nothing Phone (3a). If you are unsure which file to use, choose the universal APK. Open the downloaded file from Files → Downloads. Both builds have the same app ID, signing key and version code and receive the same updates.

## Using Kooli

- Owners can manage workers and sites, mark attendance, record payments, review advances and export PDF reports.
- To record a purchase, open **Sites → select a site → Materials → Add expense**. Owners can also edit and remove purchases. Estimated profit equals the contract amount less earned wages and materials recorded so far. Wage payments do not count twice. Set a contract amount to see profit or loss.
- Workers can view attendance, payments, advances and wage balances. Sign in with the email the owner used when adding the worker.
- Use Google or email and password to sign in. Each role has its own dashboard.
- WhatsApp sharing opens an external app. Review the message there before sending it.

## Android updates

The signed Android build checks the public GitHub latest release when the app starts and on resume after six hours. Use **Settings → Check for updates** to check immediately. GitHub receives the network request and the app version. The update check sends no payroll or account data.

When prompted, allow Kooli to install updates if you want automatic updates. On metered networks Kooli asks before downloading. Android may ask you to confirm installation. The app checks the release digest, package name, signing certificate and increasing version code. Debug builds skip these checks and use a different signing key. Use a separate test device for the release build.

## Development

1. Install Flutter and an Android SDK. The tested build uses JDK 21.
2. Configure the Firebase project for Android. Provide `android/app/google-services.json` and `lib/firebase_options.dart` locally. Register the signing certificate fingerprints with Firebase for Google sign-in.
3. Run `flutter pub get`, `flutter analyze`, `flutter test` and `flutter run`.
4. After changing `assets/images/kooli.svg`, run `flutter test tool/render_icon.dart` and `dart run flutter_launcher_icons`.

### Testing owner access to materials

With the Firebase CLI, Java and Node installed, run the following in PowerShell. These tests use a local Firestore emulator and sample accounts.

```powershell
npm install --prefix build/review/rules --no-audit --no-fund --ignore-scripts @firebase/rules-unit-testing firebase
$env:NODE_PATH = (Resolve-Path build/review/rules/node_modules).Path
firebase emulators:exec --only firestore --project demo-kooli "node tool/material_rules_test.cjs"
```

## Publishing an Android update

1. Increase both parts of the version in `pubspec.yaml`, for example `1.1.1+3`. Use the same signing key for every release.
2. Keep the PKCS12 file with alias `wageflow` in `~/.android/wageflow-signing/release.p12` and the password in `password.txt` alongside it on the trusted build machine. Keep a secure backup outside the repository.
3. After checks, run `flutter build apk --release --target-platform android-arm64` and save `app-release.apk` as `Kooli-X.Y.Z-arm64.apk`. Then build the universal APK with `flutter build apk --release`. Use `apksigner` and `aapt dump badging` to verify matching certificates and version codes, plus the expected ABIs. Keep both builds on the same version code so future updates can use the universal APK.
4. Publish a stable release on the existing public repository with the exact tag `vX.Y.Z` and both signed APKs. The updater requires the universal asset `Kooli-X.Y.Z.apk` and its GitHub SHA-256 digest. Drafts and pre-releases are ignored.
5. Put a direct APK link at the top of the release notes and update the download link in this README. Confirm the public download matches the signed APK and test upgrading a previous signed build.
