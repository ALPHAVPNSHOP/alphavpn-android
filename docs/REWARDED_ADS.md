# Rewarded ads integration

Branch: `feature/rewarded-access`

## Current client test stage
- Flutter Google Mobile Ads SDK is initialized at startup.
- The Access screen loads Google's official Android rewarded test ad unit.
- The app only acknowledges the test callback; it does not grant VPN access locally.
- The generated Android manifest currently uses Google's sample AdMob App ID for test ads only.

## Production activation still required
1. Create the AlphaVPN Android app in AdMob and replace the sample App ID and rewarded ad unit ID.
2. Configure AdMob rewarded Server-Side Verification (SSV) to call a backend endpoint.
3. Verify Google's SSV signature and transaction ID on the backend, enforce the daily reward cap, and credit time to the user's Remnawave subscription.
4. Expose reward balance/remaining daily views to the app through authenticated API methods.
5. Test the complete flow with test ads before enabling production ad units.

Proposed reward policy: 2 hours per completed rewarded ad, maximum 3 per rolling UTC day. The backend must enforce the limit; the client is not trusted to grant time.
