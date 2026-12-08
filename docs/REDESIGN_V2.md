# AlphaVPN Flutter UI v2

The `redesign/alphavpn-app-v2` branch is an isolated UI-development track. The production baseline `release/v3.5.0-production` is not modified.

## Visual direction

- Warm graphite surfaces with a restrained terracotta accent, inspired by the quiet hierarchy and terminal-oriented presentation of Claude Code.
- Clear section labels, compact metadata, thin borders, and less decorative glow.
- Existing VPN connection, native service, notification, authentication, and payment flows are preserved.

## App sections

- Home: connection state, selected location, latency, subscription summary.
- Servers: search, selection, and favorites.
- Access: plan, traffic, expiry, and connection check.
- Account: sign-in, registration, subscription purchase, and order history.
- More / Workspace:
  - Statistics: session duration, traffic, remaining quota, expiry, selected location, VPN server TCP ping.
  - Diagnostics: native VPN state, server count, Kill Switch state, local event log, copy action.
  - Security: Android Always-on VPN and lockdown status, plus a shortcut to Android VPN settings.
  - Settings: app themes.
  - Help / FAQ: connection, server, Kill Switch, and diagnostics guidance.
  - About: app version and privacy notes.

## Implementation notes

New screens use existing native channel methods and already-loaded app state. No unsupported network tests, fake settings toggles, or new permissions are introduced. The connection toggle and VPN core are intentionally left unchanged.
