# Troll Store ( VIP PRO IPA , TIPA , TAR OR ZIP )

A SwiftUI iOS project generated with XcodeGen.

## App sections

- **Thư viện:** imports supported files into the app's local Documents directory, lists them, searches by filename, shares them, and deletes them.
- **BETA:** placeholder area for future beta features.
- **VIP Admin:** admin interface placeholder. Authentication is not implemented.
- **Cloud:** saves a server address and checks its `/health` endpoint. No hosted backend or 100 GB storage is included yet.
- **Project:** displays project information and implementation status.

## Download the IPA and source project

GitHub Actions builds three downloadable artifacts from the same commit:

1. **Troll-Store-unsigned-IPA** — the iOS `.ipa` file.
2. **Troll-Store-source-ZIP** — the complete committed source project as a `.zip`.
3. **Troll-Store-complete-package** — one ZIP containing both the IPA and source ZIP.

To download:

1. Open the repository's **Actions** tab.
2. Open the latest successful **Build Troll Store IPA and source packages** run.
3. Scroll to **Artifacts** and download the package you want.
4. On iPhone, download the IPA artifact (or the combined package, then extract the IPA) and import the IPA into ESign.

The IPA is **unsigned**. It must be signed with a valid certificate and provisioning profile before installation. No certificate, password, or signing bypass is included. GitHub Actions artifacts are temporary and expire after 30 days; download and save the files.

## Build verification

The workflow checks that the app bundle exists, creates the IPA, verifies the ZIP structure, and checks that the app's Info.plist is inside the IPA. A successful workflow run confirms packaging completed; it does not mean the IPA is signed or installable before signing.

## Not implemented yet

IPA signing and installation, VIP authentication/licensing, remote Cloud backup/restore, and production backend services are not implemented. No fake certificates, credentials, or cloud storage are bundled.
