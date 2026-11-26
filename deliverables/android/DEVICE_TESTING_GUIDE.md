# Android Device Testing Guide

## Quick Start - Device Installation

### Prerequisites
- Physical Android device connected via USB
- ADB (Android Debug Bridge) installed and in PATH
- USB debugging enabled on device
- Developer Mode enabled on device

### Step 1: Identify Your Device

```powershell
adb devices
```

Expected output:
```
List of devices attached
emulator-5554 offline
FA7AX1A2345 device
```

The device ID (e.g., `FA7AX1A2345`) confirms connection.

### Step 2: Determine Device Architecture

```powershell
adb shell getprop ro.product.cpu.abi
```

Expected output:
- `arm64-v8a` → Modern device (most common), use `app-arm64-v8a-debug.apk`
- `armeabi-v7a` → Older device, use `app-armeabi-v7a-debug.apk`
- `x86_64` → Emulator/tablet, use `app-x86_64-debug.apk`

### Step 3: Install APK

**For ARM64 device (recommended):**
```powershell
adb install -r app-arm64-v8a-debug.apk
```

**For ARMv7 device:**
```powershell
adb install -r app-armeabi-v7a-debug.apk
```

**For x86_64 device:**
```powershell
adb install -r app-x86_64-debug.apk
```

**Or use universal APK (all devices, larger file):**
```powershell
adb install -r app-debug.apk
```

The `-r` flag allows reinstalling without removing app data.

### Step 4: Launch Application

```powershell
adb shell am start -n com.example.workforce_app/.MainActivity
```

Wait 10 seconds for app to start.

### Step 5: Check Crash Logs

```powershell
adb logcat | findstr /I "fatal exception crash"
```

Or collect full startup logs:

```powershell
adb logcat > startup.log
```

Then close the app and check `startup.log` for errors.

---

## Full Device Testing Checklist

After installation, perform these tests:

### Application Launch
- [ ] App launches without crash
- [ ] No white/blank screen lasting >5 seconds
- [ ] Main screen displays correctly

### Authentication
- [ ] Login screen appears
- [ ] Can enter employee/manager/admin credentials
- [ ] Login success navigates to dashboard

### Navigation (Phase 5-9 Screens)
- [ ] Dashboard loads with employee data
- [ ] Phase 5: Advances screen accessible
- [ ] Phase 5: Loans screen accessible  
- [ ] Phase 5: Repayments screen accessible
- [ ] Phase 6: Expenses screen accessible
- [ ] Phase 6: Receipt upload works
- [ ] Phase 7: Notifications screen shows announcements
- [ ] Phase 8: Payroll report accessible
- [ ] Phase 8: CSV export button works
- [ ] Phase 9: Attendance screen loads

### Core Functionality
- [ ] Network connectivity persists
- [ ] Offline mode activates when disconnected
- [ ] Sync occurs on reconnect
- [ ] No data loss observed

### Performance
- [ ] App responsive (no >2 second hangs)
- [ ] Screen transitions smooth
- [ ] No memory warnings in logcat
- [ ] Battery/power usage reasonable

### Screenshots
Capture screenshots of:
1. Login screen
2. Dashboard
3. Advances screen
4. Expenses screen
5. Reports export dialog
6. Settings/Account screen

---

## Troubleshooting

### "adb devices" shows no devices

**Problem:** Device not recognized

**Solutions:**
1. Check USB cable (try different cable)
2. Enable USB Debugging on device:
   - Settings > About Phone > Tap Build Number 7 times
   - Settings > Developer Options > USB Debugging = ON
3. Grant USB debugging permission when prompted on device
4. Restart ADB: `adb kill-server` then `adb devices`

### Installation fails: "Insufficient storage"

**Problem:** Device storage full

**Solutions:**
1. Delete unused apps on device
2. Clear cache: `adb shell pm clear com.example.workforce_app`
3. Try universal APK instead of split APK (may already be optimized)

### Installation fails: "INSTALL_FAILED_CONFLICTING_PACKAGE"

**Problem:** Different version already installed

**Solutions:**
```powershell
adb uninstall com.example.workforce_app
adb install -r app-arm64-v8a-debug.apk
```

### App crashes immediately on launch

**Problem:** Native library incompatibility

**Solutions:**
1. Verify device ABI: `adb shell getprop ro.product.cpu.abi`
2. Use correct APK for that ABI
3. Check crash logs: `adb logcat | findstr Exception`
4. Report error message from logs

### Crashes only during specific features

**Problem:** Feature-specific bug or permission issue

**Solutions:**
1. Check logcat for permission denials
2. Test with different user role (employee/manager/admin)
3. Try on different device if available
4. Collect detailed logs and report

---

## Collecting Debug Information

### Full Application Log

```powershell
# Clear existing logs
adb logcat -c

# Launch app
adb shell am start -n com.example.workforce_app/.MainActivity

# Wait 30 seconds
# Then save logs
adb logcat > workforce_full_logs.txt
```

### Crash Dump

```powershell
adb shell cmd dumpstate -z > device_state.zip
```

### Device Information

```powershell
# Android version
adb shell getprop ro.build.version.release

# Device model
adb shell getprop ro.product.model

# Manufacturer
adb shell getprop ro.product.manufacturer

# CPU architecture
adb shell getprop ro.product.cpu.abi

# RAM info
adb shell cat /proc/meminfo
```

---

## Uninstallation

```powershell
adb uninstall com.example.workforce_app
```

---

## Next Steps

After completing device testing:

1. **Document Results:** Record which ABI tested, Android version, device model
2. **Capture Screenshots:** Save to `d:\pagar_book_clone\deliverables\android\device-screenshots\`
3. **Report Findings:** Note any crashes, broken features, or successful tests
4. **Production Builds:** If testing successful, request signing credentials for release APK/AAB

---

## APK Selection Guide

| Device Type | ABI | Recommended APK | Size | Speed |
|-------------|-----|-----------------|------|-------|
| Modern phone (2018+) | ARM64 | app-arm64-v8a-debug.apk | 95.9 MB | Fastest |
| Older phone (2015-2017) | ARMv7 | app-armeabi-v7a-debug.apk | 75.9 MB | Good |
| Android emulator | x86_64 | app-x86_64-debug.apk | 82.5 MB | On host |
| Any device (safe) | Multi | app-debug.apk | 163.6 MB | Smaller impact |

---

## Command Reference

```powershell
# List connected devices
adb devices -l

# Install APK
adb install -r path/to/app.apk

# Uninstall app
adb uninstall com.example.workforce_app

# Launch app
adb shell am start -n com.example.workforce_app/.MainActivity

# Stop app
adb shell am force-stop com.example.workforce_app

# View logs
adb logcat

# Clear logs
adb logcat -c

# View app info
adb shell dumpsys package com.example.workforce_app

# Reboot device
adb reboot

# Access device shell
adb shell

# Push file to device
adb push localfile /sdcard/

# Pull file from device
adb pull /sdcard/filename localfile
```

---

## Device Testing Evidence

After testing, save:
- Screenshots in: `device-screenshots/`
- Logs in: `device-logs/`
- Device info in: `device-info.txt`
- Test report in: `DEVICE_TEST_RESULTS.md`

---

**Last Updated:** 2026-11-18  
**Build Revision:** Debug APKs, all native libraries verified
