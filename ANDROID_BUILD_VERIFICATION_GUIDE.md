# ANDROID BUILD VERIFICATION GUIDE

**Purpose:** Verify that Android APK builds contain correct native libraries for physical device deployment

**Current APK Status:**
- Release APK: 57.8 MB (should contain native libraries)
- Debug APK: 171 MB (should contain native libraries)
- Location: `deliverables/android/`

---

## Critical Native Libraries Required

### For ARM64 Devices (Most Modern Android Phones)
**REQUIRED:** `lib/arm64-v8a/libflutter.so`
- Size: ~95 MB typical
- **This library MUST be present** for release APK to work on physical devices
- Missing = APK will crash on Android phone, work only on emulator (x86)

### For ARMv7 Devices (Older Android Phones, 32-bit)
**OPTIONAL:** `lib/armeabi-v7a/libflutter.so`
- Size: ~85 MB typical
- Provides backward compatibility
- Not present in many modern builds

### For Emulator (x86_64, Intel-based, NOT for physical devices)
**NOT NEEDED ON PHYSICAL DEVICE:** `lib/x86_64/libflutter.so`
- Size: ~100 MB typical
- Emulator-only library
- **MUST NOT be sole architecture** (would only work on emulator)

---

## Verification Methods

### Method 1: Extract and Inspect APK Contents

**Requires:** 7-Zip or unzip tool

**Steps:**
1. Navigate to APK file: `deliverables/android/app-release.apk`
2. Right-click → Open with 7-Zip (or unzip)
3. Navigate to `lib/` directory
4. Check subdirectories:
   - [ ] `arm64-v8a/` exists?
   - [ ] `libflutter.so` present in arm64-v8a?
   - [ ] `armeabi-v7a/` exists (optional)?
   - [ ] `libflutter.so` present in armeabi-v7a (if exists)?
   - [ ] `x86_64/` exists (optional, emulator only)?

**Expected for Physical Device:**
- ✅ arm64-v8a/libflutter.so (required, ~95 MB)
- ✅ armeabi-v7a/libflutter.so (optional, ~85 MB) OR x86 (optional)
- ❌ NOT solely x86_64 (emulator-only)

### Method 2: APK Analyzer (Android Studio)

**If Android Studio available:**
1. Open Android Studio
2. Go to **Build** → **Analyze APK**
3. Select APK file: `deliverables/android/app-release.apk`
4. Expand `lib/` folder
5. Verify architecture subdirectories and libflutter.so size

### Method 3: Command-Line Inspection

**Using unzip command (Windows):**
```bash
cd deliverables/android
unzip -l app-release.apk | findstr "libflutter.so"
```

**Expected output:**
```
  Length      Date    Time    Name
---------  ---------- -----   ----
 99999999  2026-11-26 14:30   lib/arm64-v8a/libflutter.so
```

---

## Device Compatibility Matrix

| Device Type | Processor | Required Library | Status |
|-----------|-----------|------------------|--------|
| Modern Android Phone | ARM64 (64-bit) | arm64-v8a/libflutter.so | ✅ Required |
| Older Android Phone | ARMv7 (32-bit) | armeabi-v7a/libflutter.so | ⚠️ Optional |
| Tablet | ARM64 or ARMv7 | Same as device | ✅ Required |
| Emulator (Intel) | x86_64 | lib/x86_64/libflutter.so | ✅ Emulator-only |
| Emulator (ARM) | ARM64/ARMv7 | arm64-v8a or armeabi-v7a | ✅ Emulator-only |

**KEY POINT:** Most modern Android devices (2018+) use ARM64. If only x86_64 present, APK will ONLY work on emulator, NOT on physical devices.

---

## Common Build Issues & Solutions

### Issue: APK Built but libflutter.so Missing
**Symptom:** APK exists but no native libraries in lib/ directory

**Cause:** Flutter build did not complete fully (interrupted, out of disk space, missing NDK)

**Solution:**
```bash
cd apps/mobile
flutter clean
flutter pub get
flutter build apk --release
```

### Issue: Only x86_64 Present (Emulator-Only Build)
**Symptom:** `lib/x86_64/libflutter.so` present, but `lib/arm64-v8a/libflutter.so` missing

**Cause:** Debug build created for emulator, not release for device

**Solution:**
```bash
cd apps/mobile
flutter build apk --release --target-platform android-arm64
```

### Issue: APK Size Too Large (>150 MB)
**Symptom:** Release APK is 150+ MB

**Likely Cause:** Debug symbols included or multiple architectures

**Solution:**
```bash
cd apps/mobile
flutter build apk --release --split-per-abi
# Creates separate APK for each architecture
```

---

## Pre-Device Installation Checklist

Before attempting to install on physical Android device:

**APK Verification:**
- [ ] APK file exists: `deliverables/android/app-release.apk`
- [ ] File size reasonable: 50-120 MB (not 150+ MB)
- [ ] arm64-v8a/libflutter.so present (required)
- [ ] File is actual APK (not corrupted, can open with 7-Zip)

**Device Preparation:**
- [ ] Android device has Developer Options enabled
- [ ] USB Debugging enabled in Developer Options
- [ ] Device has USB cable connected to PC
- [ ] USB connection mode set to "File Transfer" or "MTP"
- [ ] Device recognizes PC in ADB (`adb devices` lists it)

**Device Requirements:**
- [ ] Android version: 10.0 or later (API 29+)
- [ ] Processor: ARM64 (almost all modern phones)
- [ ] Storage: 300 MB free space
- [ ] Internet connection (for first-time login)

**Installation Command:**
```bash
adb install -r deliverables/android/app-release.apk
```

**Expected Output:**
```
Success
```

**Post-Installation:**
- [ ] App appears in app drawer
- [ ] App launches without crash
- [ ] No error dialogs on startup
- [ ] Login screen appears

---

## ADB Device Detection

### Check if Device Connected
```bash
adb devices
```

**Expected Output (Device Present):**
```
List of attached devices
emulator-5554          device
XXXXXXXXXXXX           device
```

**Expected Output (No Devices):**
```
List of attached devices
```
(Empty list)

**If Device Not Detected:**
1. Check USB cable (try different port)
2. Enable USB Debugging on phone (Settings → Developer Options → USB Debugging)
3. Grant USB debugging permission when prompt appears
4. Restart ADB: `adb kill-server` then `adb devices`

---

## APK Installation Methods

### Method 1: ADB (Recommended)
```bash
adb install -r deliverables/android/app-release.apk
```

**Advantages:**
- Automatic, no manual steps
- Preserves app data (`-r` flag)
- Shows clear success/failure

**Disadvantages:**
- Requires ADB installed
- Requires USB cable

### Method 2: Direct File Transfer
1. Connect device via USB
2. Copy `app-release.apk` to device storage
3. Open file manager on device
4. Tap APK to install
5. Grant installation permission

**Advantages:**
- No ADB needed
- Works with file manager

**Disadvantages:**
- Slower
- More manual steps

### Method 3: Email or Cloud Link
1. Email APK to device
2. Download from email attachment OR
3. Download from cloud link (Google Drive, etc.)
4. Open file and tap to install

**Advantages:**
- Distribution-friendly
- No technical setup

**Disadvantages:**
- Slower
- Less reliable

---

## Post-Installation Testing

### Critical Tests (Must All Pass)

**Test 1: App Launches**
1. Install APK
2. Tap app icon in launcher
3. Verify: Splash screen appears, then main screen
4. **Result:** ✅ Pass / ❌ Fail (if crash, check logcat)

**Test 2: Login Works**
1. Enter test credentials
2. Tap Login
3. Verify: Home screen appears
4. **Result:** ✅ Pass / ❌ Fail

**Test 3: Navigation Works**
1. From home screen, navigate to different tabs
2. Tap each major feature (Attendance, Leave, Payroll, etc.)
3. Verify: No crashes, screens load
4. **Result:** ✅ Pass / ❌ Fail

**Test 4: Offline Mode**
1. Turn off device WiFi/mobile data
2. Tap Attendance → Clock In
3. Verify: Attendance works offline (shown in queue)
4. Turn on network
5. Verify: Automatic sync occurs
6. **Result:** ✅ Pass / ❌ Fail

### Optional Tests (Nice to Have)

**Test 5: GPS (if available)**
1. Go to Attendance → Clock In with GPS
2. Verify: Location captured
3. **Result:** ✅ Pass / ⚠️ Not tested

**Test 6: Notifications**
1. Have someone (or admin account) send notification
2. Verify: Notification appears in app
3. **Result:** ✅ Pass / ⚠️ Not tested

---

## Build Artifacts Expected

After successful `flutter build apk --release`:

```
build/app/outputs/apk/release/app-release.apk
  ├── lib/
  │   ├── arm64-v8a/
  │   │   ├── libflutter.so (~95 MB)
  │   │   └── [other SO files]
  │   ├── armeabi-v7a/
  │   │   ├── libflutter.so (~85 MB) [optional]
  │   │   └── [other SO files]
  │   └── [other architecture directories]
  ├── res/
  │   └── [Flutter resources]
  ├── classes.dex
  ├── AndroidManifest.xml
  └── [other APK contents]
```

**Size Indicators:**
- Native libraries: ~90-100 MB per architecture
- Total APK with 1 architecture: 50-80 MB
- Total APK with 2 architectures: 100-150 MB
- If > 200 MB: Something wrong (debug symbols included)

---

## Troubleshooting Installation Failures

### Error: "app not installed"
**Cause:** Device doesn't support app architecture
**Solution:** Verify arm64-v8a/libflutter.so is present

### Error: "INSTALL_FAILED_INVALID_APK"
**Cause:** APK file corrupted
**Solution:** Rebuild APK: `flutter build apk --release`

### Error: "INSTALL_FAILED_NO_MATCHING_ABIS"
**Cause:** No compatible native library for device processor
**Solution:** Build universal APK with both arm64 and armeabi-v7a

### Error: "device or emulator"
**Cause:** No device connected or not in ADB devices list
**Solution:** Check USB connection, enable USB debugging

---

## Success Indicators

✅ **APK Ready for Device:**
- arm64-v8a/libflutter.so present (~95 MB)
- File size 50-120 MB
- Opens with 7-Zip without errors
- Can extract without corruption

✅ **Device Installation Successful:**
- `adb install -r` returns "Success"
- App icon appears in launcher
- App launches without crash
- Home screen appears with no errors

✅ **App Functional:**
- Login works
- Navigation between screens works
- Offline attendance works
- No crash logs in logcat

---

## Related Documentation

- Main deployment guide: STEP2_HOSTED_DEPLOYMENT_PLAN.md
- Final completion report: WORKFORCE_FINAL_COMPLETION_REPORT_TEMPLATE.md
- Client handoff: deliverables/CLIENT_HANDOFF_TEMPLATE.md

---

**Last Updated:** 2026-11-26  
**Purpose:** Ensure Android APK builds contain required native libraries for physical device deployment

