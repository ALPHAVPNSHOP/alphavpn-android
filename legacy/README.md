# Legacy Compose client

`MainActivity.kt` and `CompactDashboard.kt` are the old Jetpack Compose UI. The shipped app is the
Flutter client: `ci/build_flutter.sh` copies `flutter_native/*.kt` plus the shared core
(`Api`, `AlphaVpnService`, `XrayConfig`, ...) into a generated Flutter host, so nothing here is
compiled into the release APK. Kept for reference only.
