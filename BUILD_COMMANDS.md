# Correct Build Commands for PagarBook Flutter App

## ✓ Debug APK Build (Correct)

```powershell
cd d:\pagar_book_clone\apps\mobile
flutter build apk --debug --dart-define-from-file=config/local.json
```

**Output:** `build\app\outputs\flutter-apk\app-debug.apk`

**What it does:**
- Reads configuration from `config/local.json`
- Embeds Supabase URL and publishable key in the binary
- Allows `String.fromEnvironment()` to retrieve configuration at startup
- Creates debug APK with Supabase configured

---

## ✓ Release APK Build (Correct)

```powershell
cd d:\pagar_book_clone\apps\mobile
flutter build apk --release --dart-define-from-file=config/local.json
```

**Output:** `build\app\outputs\flutter-apk\app-release.apk`

**Note:** Release builds require signing configuration in `android/key.properties`

---

## ✗ INCORRECT - Missing Configuration Flag

```powershell
flutter build apk --debug
```

**Problem:** Configuration variables will be empty
**Error:** App displays "Configure a valid SUPABASE_URL in config/local.json"
**Why it fails:** `String.fromEnvironment()` has no values because `--dart-define-from-file` flag was not used

---

## Other Useful Commands

### Clean Build
```powershell
cd d:\pagar_book_clone\apps\mobile
flutter clean
flutter pub get
flutter build apk --debug --dart-define-from-file=config/local.json
```

### Check Analysis
```powershell
cd d:\pagar_book_clone\apps\mobile
flutter analyze
```

### Run Tests
```powershell
cd d:\pagar_book_clone\apps\mobile
flutter test
```

### Run on Emulator/Device
```powershell
cd d:\pagar_book_clone\apps\mobile
flutter run --dart-define-from-file=config/local.json
```

### Doctor Check
```powershell
flutter doctor -v
```

---

## Configuration File

**File:** `apps/mobile/config/local.json`

```json
{
  "SUPABASE_URL": "https://ejcfjqxjogcnuwygrmds.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_BmijZUtzkAyvZjnqUDnNRg_BBTtOiX7",
  "AUTH_REDIRECT_URL": "com.example.workforce://auth/callback"
}
```

**Never commit secrets to this file.** Only use:
- Supabase **publishable** keys (anon keys)
- Non-sensitive URLs
- Public auth redirect URLs

---

## Installation After Build

```powershell
cd "C:\Users\deepa\AppData\Local\Android\sdk\platform-tools"

# List connected devices
.\adb devices

# Install debug APK
.\adb install "D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk"

# Install release APK
.\adb install "D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-release.apk"
```

---

## Key Takeaway

**Always include `--dart-define-from-file=config/local.json` in build commands.**

Without this flag, the app cannot initialize Supabase and will display a configuration error.

```
✓ Correct:   flutter build apk --debug --dart-define-from-file=config/local.json
✗ Wrong:     flutter build apk --debug
```
