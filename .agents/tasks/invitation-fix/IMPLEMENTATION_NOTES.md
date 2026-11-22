# Invitation Acceptance Timeout - Implementation Notes

## Root Cause Identified

The invitation email timeout was caused by incorrect `site_url` configuration in Supabase Auth:

**Before (Broken):**
```toml
site_url = "com.example.workforce://auth/callback"
```

**After (Fixed):**
```toml
site_url = "https://ejcfjqxjogcnuwygrmds.supabase.co"
```

## Why This Matters

1. **site_url**: Used in email verification links. Email clients need an HTTPS URL they can navigate to
2. **redirect_to parameter**: Contains the deep-link URI (`com.example.workforce://auth/callback`)
3. **Proper flow**:
   - Employee clicks email link → Browser opens HTTPS Supabase URL ✓
   - Supabase verifies token → Browser receives redirect to deep-link ✓
   - Android app receives intent → Opens Workforce app with session ✓
   - App calls acceptInvitations() → Membership created ✓
   - App shows dashboard or password setup screen ✓

## Changes Made

### 1. supabase/config.toml
- Changed `site_url` from mobile scheme to project HTTPS URL
- Kept `additional_redirect_urls` with deep-link scheme
- Added documentation explaining the flow

### 2. apps/mobile/lib/features/auth/application/session_controller.dart
- Added error handling for acceptInvitations() to prevent failures if no pending invitations
- Added detailed comments explaining the invitation acceptance flow

### 3. Verification (Already Correct)
- ✅ `apps/mobile/config/local.json` - Supabase URL and credentials
- ✅ `apps/mobile/lib/app/environment.dart` - Auth redirect URL validation
- ✅ `apps/mobile/lib/main.dart` - Supabase initialization with deep-link detection
- ✅ `apps/mobile/android/app/src/main/AndroidManifest.xml` - Intent filter for deep-link
- ✅ `supabase/functions/invite-employee/index.ts` - Uses INVITE_REDIRECT_URL correctly

## Required Hosted Supabase Configuration

The hosted project (ejcfjqxjogcnuwygrmds) must be configured via Supabase Dashboard:

1. Go to: https://app.supabase.com/project/ejcfjqxjogcnuwygrmds/auth/providers
2. Set **Site URL**: `https://ejcfjqxjogcnuwygrmds.supabase.co`
3. Set **Redirect URLs** to include: `com.example.workforce://auth/callback`
4. Verify **INVITE_REDIRECT_URL** secret is set to: `com.example.workforce://auth/callback`

## Test Flow

1. Admin sends invitation to: pickachu9744@gmail.com
2. Employee receives email with HTTPS Supabase link
3. Clicking link:
   - Opens Supabase Auth verification page (HTTPS) ✓
   - Verifies token ✓
   - Redirects to deep-link: `com.example.workforce://auth/callback?...` ✓
   - Android system recognizes deep-link → Opens Workforce app ✓
4. App receives deep-link:
   - Supabase detects session via `detectSessionInUriPredicate`
   - Session controller calls `acceptInvitations()`
   - Pending invitation becomes membership
5. App shows:
   - Password setup screen (if mustSetPassword = true) OR
   - Dashboard (if already has password)

## No External Components Needed

- ✅ No Node.js callback server
- ✅ No custom domain required
- ✅ No ngrok or localhost tunneling
- ✅ No additional infrastructure

All existing Flutter/Android/Supabase components work correctly together.

## Rebuild Instructions

```powershell
cd D:\pagar_book_clone\apps\mobile
flutter clean
flutter pub get
flutter build apk --debug --dart-define-from-file=config/local.json
```

Expected output: `build/app/outputs/flutter-apk/app-debug.apk`

## Verification Checklist

- [ ] config.toml has correct site_url
- [ ] Hosted Supabase Dashboard updated with same settings
- [ ] INVITE_REDIRECT_URL environment variable set on hosted project
- [ ] APK rebuilt with correct configuration
- [ ] Manual test: Email → Click link → App opens → Password setup → Sign in

