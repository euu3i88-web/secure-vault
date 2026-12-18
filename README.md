# Vaultora — Offline Private Vault

A Flutter Android starter project for an offline, encrypted personal file vault.

## Included in this starter
- First-run master password setup and subsequent unlock.
- PBKDF2-HMAC-SHA256 key derivation (210,000 iterations).
- AES-256-GCM authenticated encryption for imported file contents.
- Local encrypted index and app-private storage.
- Folder creation and optional folder passwords.
- Import multiple files and delete encrypted copies.
- Export/decrypt to a temporary file when needed.
- Dark premium UI with responsive Material 3 components.
- Codemagic workflow to build a release APK.

## Important security and product notes
1. Importing encrypts a COPY. The original remains in Downloads/Gallery/File Manager until the user deletes it manually. Do not claim the original has been hidden or removed.
2. Exporting decrypts a temporary copy in the app cache. Delete that copy after use. A production release should add a secure preview flow and reliable cache cleanup.
3. Folder passwords currently gate access in the app UI; all file content is encrypted by the master key. They are not separate cryptographic encryption domains.
4. This starter does not hide installed apps, access other apps' private data, or replace Android's system-level app lock.
5. Password loss means data loss. There is no cloud recovery or backdoor.
6. Test on real devices and obtain an independent security review before storing highly sensitive information or publishing.
7. The current implementation loads picked files into memory. Very large videos may exceed available memory; production should use streaming encryption and impose a tested file-size limit.
8. Android backup is disabled in the manifest. Do not change this without reviewing backup leakage risks.

## Build locally
Install Flutter stable and Android SDK, then run:
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
APK output:
`build/app/outputs/flutter-apk/app-release.apk`

## Build with Codemagic
1. Upload this ZIP to a Git repository (GitHub, GitLab or Bitbucket).
2. In Codemagic, add the repository and select `codemagic.yaml`.
3. For a signed release, create an Android keystore and add it in Codemagic under **Code signing identities > Android keystores** with reference name `vaultora_keystore`.
4. Change the package name from `com.example.vaultora` to your own unique reverse-domain ID before release. Update Android Gradle namespace/applicationId and the Kotlin folder/package accordingly.
5. Replace `your-email@example.com` in `codemagic.yaml` or remove the email publishing section.
6. Start the `Android Release` workflow and download the generated APK from Artifacts.

## Uptodown
Check Uptodown's current developer/publisher submission requirements before submitting. Upload the signed release APK, app name, screenshots, icon, version information and privacy policy as required. Do not upload a debug APK.
