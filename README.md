# Troll Store ( VIP PRO IPA , TIPA , TAR OR ZIP )

A SwiftUI iOS project generated with XcodeGen.

## App sections

- **Thư viện:** imports supported files into the app's local Documents directory, lists them, searches by filename, shares them, and deletes them.
- **BETA:** placeholder area for future beta features.
- **VIP Admin:** admin interface placeholder. Authentication is not implemented.
- **Cloud:** saves a server address and checks its `/health` endpoint. No hosted backend or 100 GB storage is included yet.
- **Project:** displays project information and implementation status.

## Build an unsigned IPA

GitHub Actions uses a macOS runner and XcodeGen.

1. Open the **Actions** tab.
2. Select **Build Troll Store unsigned IPA**.
3. Choose **Run workflow**.
4. After a successful run, download the `Troll-Store-unsigned-IPA` artifact.
5. If the build fails, download `Troll-Store-build-log` to inspect the compiler output.

The generated IPA is **unsigned** and must be signed with a valid signing method before installation. A successful workflow run is required before the IPA can be considered build-verified.

## Not implemented yet

IPA signing and installation, VIP authentication/licensing, remote Cloud backup/restore, and production backend services are not implemented. No fake certificates, credentials, or cloud storage are bundled.
