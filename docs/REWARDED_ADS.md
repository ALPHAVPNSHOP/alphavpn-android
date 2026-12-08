# Rewarded ads integration

Branch: `feature/startio-rewarded-flutter`

## Start.io client integration
- Flutter uses `startapp_sdk: ^1.0.1`.
- Publisher App ID: `211383286`.
- The Access screen preloads a Rewarded Video and only shows it after the user presses the reward button.
- Start.io automatic splash and return ads are disabled; no unsolicited ad placement is configured.
- The app handles load failure, show failure, dismissal, and video-completed callbacks.

## Reward crediting status
The client currently displays a completion acknowledgement but does **not** grant VPN time. A client-side SDK callback is not trusted proof of a completed view and can be forged on a modified client.

Before granting the advertised 2 hours, implement a server-verified reward flow:
1. Confirm Start.io supports server-side callbacks / signed reward verification for this publisher account and format.
2. Add an authenticated backend endpoint with replay protection and a unique transaction ID.
3. Enforce the maximum of 3 completed rewards per UTC day on the backend.
4. Credit 2 hours to the user's existing Remnawave subscription only after verification.
5. Return the updated access expiry to the app.

## Build
The GitHub Actions Flutter migration workflow now runs for this feature branch. The build script injects the Start.io App ID into the generated Flutter Android host manifest and disables automatic splash/return ads.
