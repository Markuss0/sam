# SAM App

Flutter mobile app for SAM stamp cards, NFC scans, receipt OCR, map, and auth.

## Environment

The app reads runtime settings from `.env`, which is bundled into the APK/IPA:

```text
SAM_API_BASE_URL=http://YOUR_PC_LAN_IP:3000
GOOGLE_CLIENT_ID=YOUR_IOS_OAUTH_CLIENT_ID.apps.googleusercontent.com
GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID.apps.googleusercontent.com
```

`GOOGLE_SERVER_CLIENT_ID` must be the Web OAuth client ID. The backend must also
allow the same ID in `GOOGLE_CLIENT_IDS`.

For Android, register package `at.stempelqard.stempelqard_app` in Google Cloud
and add the SHA fingerprint for the build you use.

For iOS, register bundle ID `at.stempelqard.stempelqardApp`. You must also add
the iOS reversed client ID from `GoogleService-Info.plist` to
`ios/Runner/Info.plist` under `CFBundleURLTypes`.

When `.env` changes, rebuild and reinstall the app.

## Run

```powershell
flutter pub get
flutter run
```

For a physical phone, make sure `SAM_API_BASE_URL` uses the PC LAN IP address
that the phone can reach on the same network.
