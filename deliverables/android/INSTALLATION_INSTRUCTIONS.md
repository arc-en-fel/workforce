# Workforce Android — Installation Instructions

## For Testing (Debug APK)

### Prerequisites
- Android device with USB debugging enabled
- Android 7.0 or higher (SDK 24+)
- USB cable

### Installation Steps

1. **Download debug APK:**
   ```
   workforce-universal-debug.apk (171.3 MB)
   ```

2. **Connect Android device via USB**
   ```powershell
   adb devices -l
   ```
   You should see your device listed.

3. **Install APK:**
   ```powershell
   adb install -r "path/to/workforce-universal-debug.apk"
   ```

4. **Launch Application:**
   - Look for "Workforce" app icon on home screen
   - Tap to launch
   - App should open without crashes

5. **Verify Installation:**
   - Login screen should appear
   - Application should remain responsive
   - No crashes or error messages

---

## For Production (Release APK)

### Status: UNSIGNED

The release APK must be signed with the production signing key before distribution to end users.

**APK File:** `workforce-universal-release-unsigned.apk` (57.8 MB)

### Signing Instructions (Android Studio / Command Line)

#### Option 1: Using Android Studio
1. Open Android Studio
2. Go to Build → Generate Signed Bundle/APK
3. Select APK
4. Select the production signing key
5. Configure release build options
6. Build and sign

#### Option 2: Using Command Line (jarsigner)
```powershell
# Sign the APK
jarsigner -verbose -sigalg SHA1withRSA -digestalg SHA1 `
  -keystore "path/to/production.keystore" `
  -keypass "keypassword" `
  -storepass "storepassword" `
  "workforce-universal-release-unsigned.apk" "keyalias"

# Align the APK (optimize file structure)
zipalign -v 4 "workforce-universal-release-unsigned.apk" "workforce-release-signed-aligned.apk"

# Verify signature
jarsigner -verify -verbose -certs "workforce-release-signed-aligned.apk"
```

### Distribution After Signing

1. **Verify signed APK:**
   ```powershell
   jarsigner -verify -verbose "workforce-release-signed-aligned.apk"
   ```
   Should show: "jar verified."

2. **Calculate checksum for delivery:**
   ```powershell
   Get-FileHash "workforce-release-signed-aligned.apk" -Algorithm SHA256
   ```

3. **Install on device:**
   ```powershell
   adb install -r "workforce-release-signed-aligned.apk"
   ```

4. **Test on multiple devices:**
   - ARM64 device (primary): iQOO Z10 Lite 5G equivalent
   - ARMv7 device (older support)
   - x86-64 device (emulator/tablets)

---

## Supported Architectures

| Architecture | File Name | Devices |
|--------------|-----------|---------|
| ARM64 | `lib/arm64-v8a/libflutter.so` | Snapdragon 870+, modern devices |
| ARMv7 | `lib/armeabi-v7a/libflutter.so` | Devices from 2015-2018 |
| x86-64 | `lib/x86_64/libflutter.so` | Emulators, tablets |

**APK Size:**
- Debug: 171.3 MB (includes Dart VM, debug symbols)
- Release: 57.8 MB (optimized, Dart AOT compiled)

---

## Troubleshooting

### "App not installed" Error
- Verify device has ≥500 MB free space
- Check Android version is 7.0 or higher
- Ensure app was not previously signed with different key

### "MissingLibraryException" Error
- **This should NOT occur** (issue was fixed)
- If it appears, verify correct APK was installed:
  - Debug APK: `workforce-universal-debug.apk`
  - Release APK: `workforce-universal-release-unsigned.apk` (signed version)

### Application Crashes on Launch
- Clear app cache: `adb shell pm clear com.example.workforce_app`
- Reinstall APK: `adb install -r "path/to/apk"`
- Check Logcat: `adb logcat | grep flutter`

### Cannot Connect to Backend
- Verify internet connection on device
- Check Supabase project is online
- Verify API key is correct (check config/local.json)

---

## Verification Checksums

**Debug APK:**
```
SHA-256: 96710ED9131477EDB9B19D373AB9BD437ABCA10711F492B5CA088772A24A0E34
Size: 171,301,546 bytes
```

**Release APK (Unsigned):**
```
SHA-256: C8F0E21626AA89326EDA912AEA29DF6F6AD39345B825DBC40D373327520680AB
Size: 57,832,851 bytes
```

---

## Device Requirements

| Requirement | Minimum | Recommended |
|-------------|---------|-------------|
| Android OS | 7.0 (SDK 24) | 12.0+ (SDK 31+) |
| RAM | 2 GB | 4 GB+ |
| Storage | 300 MB free | 500 MB+ free |
| Processor | ARMv7 (2015+) | ARM64 (2018+) |
| Network | 3G/4G | LTE/5G |

---

## Next Steps

1. ✅ Debug APK testing complete
2. ⏳ Sign release APK with production key
3. ⏳ Install signed release APK on physical devices
4. ⏳ Run smoke tests (login, dashboard, features)
5. ⏳ Distribute to end users
6. ⏳ Provide end-user installation link

---

**For Support:** Contact development team with device model, Android version, and Logcat output from crash.

**Documentation:** See `COMPLETION_REPORT.md` for technical details and architecture decisions.
