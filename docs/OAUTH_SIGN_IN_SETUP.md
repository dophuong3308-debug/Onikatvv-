# Google and Apple sign-in configuration

The API already exposes provider-token verification endpoints:
- `POST /api/auth/google` with `{"idToken":"<Google ID token>"}`
- `POST /api/auth/apple` with `{"idToken":"<Apple identity token>"}`

The iOS API client now has `RemoteAPI.signInWithProvider(base:provider:idToken:)`. It exchanges a provider-issued ID token with the backend and stores the returned app session in Keychain.

## Required provider setup

Before enabling provider buttons in the production UI, configure real provider credentials:

### Google
1. Create an OAuth 2.0 iOS client in Google Cloud Console for the exact iOS bundle identifier.
2. Create/identify the matching server audience/client ID(s).
3. Set `GOOGLE_CLIENT_IDS` on the API server to a comma-separated allowlist of accepted client IDs.
4. Integrate Google's official iOS sign-in SDK and pass its returned ID token to `signInWithProvider(... provider: "google" ...)`.

### Apple
1. Enable Sign in with Apple for the app's explicit App ID in the Apple Developer account.
2. Configure the exact iOS bundle ID / Services ID audience accepted by the server.
3. Set `APPLE_CLIENT_IDS` on the API server to a comma-separated allowlist of accepted client IDs.
4. Use AuthenticationServices to obtain the Apple identity token and pass it to `signInWithProvider(... provider: "apple" ...)`.

## Security and release notes
- Never put OAuth client secrets, JWT secrets, or Apple private keys in the iOS app or repository.
- The server must verify provider-issued tokens; the app must not treat a decoded token as proof of identity.
- The server currently requires verified email addresses.
- Provider identities are linked by stable provider subject identifiers. Existing password accounts are not silently linked when email ownership has not been verified.
- The API session is stored in Keychain. Face ID app locking is a separate local device gate.
- Provider buttons must remain disabled/hidden until the corresponding SDK and credentials are configured and tested.
- A production build and real-device sign-in tests are required before claiming these flows are live.
