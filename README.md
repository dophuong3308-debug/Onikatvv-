# Troll Store ( VIP PRO IPA , TIPA , TAR OR ZIP )

SwiftUI iOS project with five sections: Library, BETA, VIP Admin, Cloud, and Project.

## Build

The Xcode project is generated from `project.yml` with XcodeGen. GitHub Actions runs on macOS and attempts an unsigned iOS build.

1. Open the **Actions** tab.
2. Select **Build Troll Store unsigned IPA**.
3. Run the workflow with **Run workflow** or push a change to the configured paths.
4. Download the `Troll-Store-unsigned-IPA` artifact after a successful run.

The IPA produced by this workflow is **unsigned**. It must be signed with a valid signing method before installation. A successful workflow run is required before considering the IPA build verified.

## Current implementation status

- Library: basic file import and list UI.
- BETA and VIP Admin: placeholder screens.
- Cloud: placeholder screen only; no real cloud storage or backend is connected.
- Project: placeholder screen.
- IPA signing and installation: not implemented.
