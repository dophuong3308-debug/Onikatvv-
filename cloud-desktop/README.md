# TrollStore VIP Cloud Desktop

Responsive browser-based desktop workspace for the TrollStore VIP project.

## What it provides
- macOS-inspired responsive interface for iPhone and desktop browsers.
- Read-only GitHub Explorer for public repository files.
- Direct links to the existing unsigned and signed IPA GitHub Actions workflows.
- GitHub Pages deployment workflow.

## Important limitations
This is a web interface, not a hosted macOS virtual machine. Xcode builds execute on GitHub-hosted macOS Actions runners. It does not provide a persistent 100 GB cloud drive, OAuth write access, browser-based source editing/commits, or a standalone signing server.

Never place GitHub tokens, P12 files, private keys, provisioning profiles, or passwords in the static website. Configure signing credentials only as GitHub Actions secrets or in a properly secured backend.

## Enable GitHub Pages
In the repository, open Settings → Pages and set the build/deployment source to **GitHub Actions**. Then run the **Deploy Cloud Desktop** workflow (or push a change under cloud-desktop/).

After deployment, the site should be available at:
https://dophuong3308-debug.github.io/Onikatvv-/
