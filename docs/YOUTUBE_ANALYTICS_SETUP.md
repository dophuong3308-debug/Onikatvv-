# YouTube Analytics setup

The Library's YouTube panel uses Google's OAuth authorization flow. It never asks for a Google password inside Troll Store VIP; authentication is presented by Google through iOS ASWebAuthenticationSession. The account picker can show previously used Google accounts, and the user can choose another account to enter an email, password, and any required 2-Step Verification. A separate button opens Google's official account-signup page in the system browser. Refresh tokens are stored in iOS Keychain.

## One-time Google Cloud configuration

1. Create/select a Google Cloud project.
2. Enable **YouTube Data API v3** and **YouTube Analytics API**.
3. Configure the OAuth consent screen and add authorized test users while the app is in testing.
4. Create an **iOS OAuth client ID** whose bundle ID is exactly `com.dophuong3308.trollstore.vip`.
5. Replace `YouTubeOAuthConfig.clientID` in `TrollStore/MediaAndYouTube.swift` with the full client ID.
6. In `TrollStore-Info.plist`, replace the URL scheme placeholder with the reversed iOS client ID scheme. For a client ID such as `123-example.apps.googleusercontent.com`, the scheme is `com.googleusercontent.apps.123-example`.

Do not add a Google client secret to the iOS app or commit one to the repository. The app uses authorization code + PKCE.

## What the app displays

After the channel owner authorizes the requested read-only YouTube scopes (including `yt-analytics-monetary.readonly` for revenue), the app requests the channel name and the `estimatedRevenue` metric for the most recent 28-day period from YouTube Analytics. This is an estimate, not a payable balance or proof of a payment. Availability depends on channel permissions, monetization, API access, and YouTube's reporting delay.

## Media library

The Library can import multiple photos and videos from Photos, and multiple audio files through the Files picker. Media remains stored locally in the app's Documents/TrollStoreLibrary directory. Playback is local; it does not download music or videos from third-party services.
