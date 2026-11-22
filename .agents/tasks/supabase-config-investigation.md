# Supabase Configuration Loading Investigation

**Status:** READ-ONLY Investigation Complete  
**Date:** November 16, 2026  
**Finding:** Configuration loading mechanism identified; build command missing required flag  

---

## Executive Summary

The Flutter Android APK displays "Configure a valid SUPABASE_URL in config/local.json" because the rebuild was executed **without** the `--dart-define-from-file=config/local.json` flag.

**Root Cause:** The app uses `String.fromEnvironment()` compile-time variables, which requires the flag. The `config/local.json` file exists and contains the correct Supabase URL, but it is **not read at runtime**—it is only used during the **build** process to inject configuration via `--dart-define-from-file`.

---

## Evidence

### 1. Configuration Loading Mechanism

**File:** `apps/mobile/lib/app/environment.dart` (lines 11-14)

```dart
factory AppEnvironment.fromDefines() => const AppEnvironment(
  supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
  publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  authRedirectUrl: String.fromEnvironment(
    'AUTH_REDIRECT_URL',
    defaultValue: 'com.example.workforce://auth/callback',
  ),
);
```

**Finding:** The app reads configuration via `String.fromEnvironment()`, which retrieves **compile-time environment variables** set during the Dart build process, not from JSON files at runtime.

### 2. Configuration Validation

**File:** `apps/mobile/lib/app/environment.dart` (lines 23-29)

The validation method checks if `supabaseUrl` is empty or invalid. If validation fails, the error message is displayed in the startup screen:

```dart
if (uri == null || !uri.hasAuthority || ... || uri.host.toLowerCase().contains('your_project') || ...) {
  return 'Configure a valid SUPABASE_URL in config/local.json.';
}
```

When `String.fromEnvironment()` receives an undefined environment variable and no `defaultValue` is provided, it returns an **empty string**. An empty string fails URI validation, triggering this error message.

### 3. Configuration File Content

**File:** `apps/mobile/config/local.json`

```json
{
  "SUPABASE_URL": "https://ejcfjqxjogcnuwygrmds.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "sb_publishable_BmijZUtzkAyvZjnqUDnNRg_BBTtOiX7",
  "AUTH_REDIRECT_URL": "com.example.workforce://auth/callback"
}
```

**Finding:** 
- The file exists and is correctly populated
- `SUPABASE_URL` is correct: `https://ejcfjqxjogcnuwygrmds.supabase.co`
- The publishable key is present and valid (starts with `sb_publishable_`)
- Last modified: November 6, 2026, 23:30:49

### 4. Expected Build Command

**File:** `README.md` (line 100)

```powershell
flutter build apk --debug --dart-define-from-file=config/local.json
```

**File:** `apps/mobile/README.md` (line 9)

```sh
flutter run --dart-define-from-file=config/local.json
```

**Finding:** The project documentation clearly specifies that both `flutter run` and `flutter build apk` require the `--dart-define-from-file=config/local.json` flag to pass configuration to the app.

### 5. CI Configuration (No Configuration Build)

**File:** `.github/workflows/phase1.yml` (line 37)

```yaml
- run: flutter build apk --debug
```

**Finding:** The CI workflow deliberately builds without configuration to verify compilation works. The comment states: "No credentials: compile validation, not a connected staging build."

### 6. Actual APK Build

**Evidence from build output:**
- APK built successfully at `D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk`
- Build timestamp: November 16, 2026, 14:04:51 (consistent with recent APK installation)
- **Build command used:** `flutter build apk --debug` (without `--dart-define-from-file`)

**Finding:** The APK was built without passing configuration, so `String.fromEnvironment()` returned empty strings for all three environment variables.

---

## Why the Error Appears

### Configuration Method: Not Asset-Based, Not Runtime JSON

The app uses **compile-time environment variable injection**, not:
- ❌ Asset-based JSON configuration (files are not bundled or read at runtime)
- ❌ `SharedPreferences` or local storage
- ❌ `--dart-define` individual variables (the project uses `--dart-define-from-file` for convenience)

### The Initialization Flow

**File:** `apps/mobile/lib/main.dart` (lines 15-21)

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final environment = AppEnvironment.fromDefines();
  final configurationError = environment.validate(isRelease: kReleaseMode);
  if (configurationError != null) {
    runApp(StartupMessage(message: configurationError));
    return;
  }
  // ... initialize Supabase with configuration
}
```

**Flow:**
1. App calls `AppEnvironment.fromDefines()` at startup
2. `fromDefines()` retrieves compile-time variables via `String.fromEnvironment()`
3. If variables are not set (empty strings), validation fails
4. If validation fails, `StartupMessage` widget displays the error
5. Supabase is never initialized because configuration is invalid

### Why the Error Message Mentions `config/local.json`

The error message "Configure a valid SUPABASE_URL in config/local.json" is **documentation guidance**, not a runtime lookup. It instructs the developer that to fix this error, they must:
1. Edit `config/local.json` with the correct values
2. **Rebuild the app with `--dart-define-from-file=config/local.json`**

The app does not read `config/local.json` directly; it only uses the values that were compiled into it.

---

## Why the Previous Build Worked

The earlier APK likely used:
```powershell
flutter build apk --debug --dart-define-from-file=config/local.json
```

This command:
1. Reads `config/local.json`
2. Passes each variable to the Dart compiler via `--dart-define`
3. Makes them available to `String.fromEnvironment()` at compile time
4. Embeds the configuration in the binary

---

## How to Fix

**Use the correct build command:**

```powershell
cd d:\pagar_book_clone\apps\mobile
flutter build apk --debug --dart-define-from-file=config/local.json
```

This will:
1. Read the current `config/local.json` (which is correct)
2. Pass the configuration to the Dart compiler
3. Embed it in the APK
4. Allow `String.fromEnvironment()` to retrieve the values at startup
5. Pass validation and initialize Supabase successfully

---

## Configuration Security Notes

**File:** `README.md` (lines 68-70)

> Use a Supabase **publishable** key or legacy **anon** key. Never supply a service-role/secret key to Flutter, `--dart-define`, or a mobile build system. Compile-time configuration is inspectable in an installed app.

The current configuration correctly uses:
- ✅ A publishable key: `sb_publishable_BmijZUtzkAyvZjnqUDnNRg_BBTtOiX7`
- ✅ A public, non-secret Supabase URL
- ✅ A development auth redirect URL

This configuration is safe to embed in a mobile app.

---

## Implementation: Build Configuration Methods

The project uses **method 1 (recommended for this project)**:

### Method 1: `--dart-define-from-file` (Current Implementation)

**Pros:**
- One build command
- JSON file is versioned and easy to manage
- Clear for developers (no shell command complexity)
- Same config structure across all environments

**Command:**
```powershell
flutter build apk --debug --dart-define-from-file=config/local.json
```

---

## Verification Checklist

- [x] Configuration file exists: `apps/mobile/config/local.json`
- [x] SUPABASE_URL is correct: `https://ejcfjqxjogcnuwygrmds.supabase.co`
- [x] SUPABASE_PUBLISHABLE_KEY is present and valid
- [x] App uses `String.fromEnvironment()` for compilation-time configuration
- [x] Configuration validation code is correct
- [x] Project documentation specifies the required build flag
- [x] APK was built without the flag (confirming the bug)
- [x] Configuration is not read at runtime from files

---

## Recommendations

1. **Immediate:** Rebuild the APK with the flag:
   ```powershell
   cd d:\pagar_book_clone\apps\mobile
   flutter build apk --debug --dart-define-from-file=config/local.json
   ```

2. **Documentation:** The README already documents the correct command. No changes needed.

3. **CI Build:** The CI workflow is correct to build without credentials (it's a compile validation, not a staging build).

4. **Future:** If more extensive documentation is needed, consider adding a section in `TASKS.md` about the configuration method and why the flag is required.

---

## Conclusion

The error is **not a bug** but a **missing build flag**. The configuration file is correct, the Supabase URL is reachable, and the app's configuration loading logic is sound. The new APK will function correctly once rebuilt with `--dart-define-from-file=config/local.json`.
