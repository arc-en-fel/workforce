# Android APK Installation Guide

## APK Build Complete ✓

**APK File Location:**
```
D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk
```

**APK Details:**
- **File Name:** app-debug.apk
- **Size:** 161.27 MB
- **Build Date:** 11/16/2026 14:04:51
- **Build Type:** Debug
- **Supabase:** ✓ Configured and embedded

---

## Installation Methods

### Method 1: Using Android Studio (Recommended for First Time)

1. **Connect your Android phone** to your Windows PC via USB cable
2. **Enable USB Debugging** on your phone:
   - Settings → About Phone → Tap Build Number 7 times
   - Go back to Settings → Developer Options → Enable USB Debugging
3. **Open Android Studio**
4. **Go to:** Device File Explorer (right panel)
5. **Drag and drop** the APK file into the device explorer
6. Or use the built-in **Run** feature:
   - Android Studio → File → Open → Select the APK
   - Click Run/Install

### Method 2: Using ADB (Command Line - Fastest)

**Prerequisites:**
- Android SDK installed (already present at: C:\Users\deepa\AppData\Local\Android\sdk)
- USB Debugging enabled on your phone
- Phone connected via USB

**Commands:**

```powershell
# Navigate to Android SDK platform-tools
cd "C:\Users\deepa\AppData\Local\Android\sdk\platform-tools"

# Check connected devices
.\adb devices

# Install the APK
.\adb install "D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk"

# Wait for installation to complete
# You should see: "Success"
```

### Method 3: Direct File Transfer

1. Connect your phone via USB cable
2. Enable File Transfer mode on your phone
3. Copy the APK file to your phone's Downloads folder
4. On phone: File Manager → Downloads → Tap app-debug.apk
5. When prompted, install the app

---

## Post-Installation: Manual Testing

Once installed, follow these 6 steps to test the employee invitation workflow:

**File:** `/MANUAL_TESTING_STEPS.md`

**Quick Summary:**
1. Launch the app and sign in with demo credentials
2. Navigate to invite employees
3. Enter test email (pickachu9744@gmail.com)
4. Send invitation
5. Check email for invitation link
6. Verify employee is added to the system

---

## Troubleshooting

### "Installation failed" via ADB
- Check USB Debugging is enabled: Settings → Developer Options → USB Debugging ✓
- Try: `adb kill-server` then `adb devices` again
- Reconnect the USB cable
- Try different USB port on your PC

### App crashes on launch
- Ensure Gmail SMTP is configured in Supabase (already done)
- Check internet connection on phone
- Clear app cache: Settings → Apps → PagarBook → Storage → Clear Cache

### Can't find app after installation
- Look for "workforce_app" or "PagarBook" in your app drawer
- Or go to: Settings → Apps → Downloaded → workforce_app
- Tap to launch

### ADB device not showing
- Install USB drivers for your phone manufacturer
- Try different USB ports
- Restart adb: `adb kill-server` then `adb devices`

---

## Build Specifications

**Java Development Kit (JDK):**
- Version: OpenJDK 17.0.10 (Temurin)
- Location: C:\Java\jdk-17.0.10+7
- JAVA_HOME set and verified ✓

**Android Build Tools:**
- Android SDK Version: 36.0.0
- Build Tools: 36.0.0
- Platform: android-37.0
- Gradle Version: 9.1.0

**Flutter Configuration:**
- Flutter Version: 3.44.8 (stable channel)
- Dart Version: 3.12.2
- Target Architectures: arm64-v8a, armeabi-v7a, x86_64

**Supabase Configuration (Embedded):**
- URL: https://ejcfjqxjogcnuwygrmds.supabase.co
- Publishable Key: sb_publishable_BmijZUtzkAyvZjnqUDnNRg_BBTtOiX7
- Auth Redirect URL: com.example.workforce://auth/callback
- Email Service: Gmail SMTP (configured)

---

## Database Preservation

✓ **Demo Company:** Preserved
✓ **Admin Account:** Preserved
✓ **Employee Records:** Preserved
✓ **No Database Changes:** Made during build

The APK includes all configuration needed to connect to the live Supabase database.

---

## Next Steps

1. **Install APK** using one of the methods above
2. **Launch the app** on your Android phone
3. **Test employee invitation workflow** following /MANUAL_TESTING_STEPS.md
4. **Verify email delivery** via pickachu9744@gmail.com inbox
5. **Report any issues** with specific steps and error messages

---

**Build completed:** 11/16/2026 at 14:04:51
**Status:** Ready for deployment and testing ✓
