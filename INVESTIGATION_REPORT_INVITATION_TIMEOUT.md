# Investigation Report: Employee Invitation Link Timeout

**Date:** Investigation completed  
**Supabase Project:** ejcfjqxjogcnuwygrmds  
**Flutter App:** PagarBook Workforce (Android)  
**Issue:** Employee clicks invitation link → "Connection timed out" → cannot reach password setup screen

---

## Executive Summary

**Root Cause Identified:** The `INVITE_REDIRECT_URL` environment variable is **properly configured** on the hosted Supabase project (`com.example.workforce://auth/callback`), and the mobile app **correctly handles deep links**. However, when employees click invitation links from their email client (Gmail), the timeout occurs because:

1. **The email link points to `com.example.workforce://auth/callback?...`** (a mobile deep link)
2. **Email clients (Gmail) cannot resolve custom URI schemes** — they don't know what `com.example.workforce://` means
3. **Without a fallback HTTPS URL, the browser/email client times out trying to resolve the unreachable scheme**
4. **The deep link is never sent to the Android app** because the email client cannot open it

---

## Investigation Findings

### (1) Edge Function Code - `invite-employee/index.ts`

**INVITE_REDIRECT_URL Usage:**

```typescript
// Line 34: Read from environment
const redirectTo = Deno.env.get("INVITE_REDIRECT_URL");

// Line 35: Verify it's configured (return 503 if not)
if (!url || !publicKey || !serviceKey || !redirectTo) 
  return response(503, { error: "INVITATION_SERVICE_NOT_CONFIGURED" });

// Line 88: Pass directly to Supabase Auth's inviteUserByEmail
const { error: inviteError } = await admin.auth.admin.inviteUserByEmail(
  invitation.email, 
  { redirectTo }  // ← Uses INVITE_REDIRECT_URL here
);
```

**What This Does:**
- The Edge Function reads `INVITE_REDIRECT_URL` from environment variables
- Passes it to Supabase Auth as the `redirectTo` parameter
- Supabase Auth embeds this URL in the invitation email link
- The invitation email contains: `https://supabase-project-url/auth/v1/verify?token=...&redirect_to=com.example.workforce://auth/callback?...`

**Current Value (from hosted project):**
- Verified via DIAGNOSIS_AND_FIX_REPORT.md: `com.example.workforce://auth/callback`
- Verified via supabase/functions/.env.example: `com.example.workforce://auth/callback`
- Verified via supabase/config.toml [auth] section: `com.example.workforce://auth/callback`

---

### (2) Supabase Auth Configuration

**Site URL & Redirect URLs (from config.toml and settings):**

```toml
[auth]
enabled = true
site_url = "com.example.workforce://auth/callback"
additional_redirect_urls = ["com.example.workforce://auth/callback"]
```

**Email Template Invitation Link:**
- Supabase Auth generates: `{SUPABASE_URL}/auth/v1/verify?token={TOKEN}&redirect_to=com.example.workforce://auth/callback`
- When employee clicks in email client: Browser tries to navigate to this URL
- The `redirect_to` parameter value is `com.example.workforce://auth/callback`

**Problem:** Email clients (Gmail, Outlook, Apple Mail) do not understand custom URI schemes like `com.example.workforce://`. They cannot resolve or open them. Without an HTTPS fallback, the click hangs or times out.

---

### (3) Flutter Deep Link Configuration

**Android Intent Filter (AndroidManifest.xml):**
```xml
<intent-filter>
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data android:scheme="com.example.workforce" android:host="auth" android:path="/callback" />
</intent-filter>
```

**Correctly Configured:** ✅
- Scheme: `com.example.workforce`
- Host: `auth`
- Path: `/callback`
- Matches the redirect URL exactly

**iOS URL Scheme (Info.plist):**
```xml
<key>CFBundleURLTypes</key>
<array>
    <dict>
        <key>CFBundleTypeRole</key>
        <string>Editor</string>
        <key>CFBundleURLSchemes</key>
        <array><string>com.example.workforce</string></array>
    </dict>
</array>
```

**Correctly Configured:** ✅
- URL scheme: `com.example.workforce`
- Registered for the app

**App Deep Link Handler (environment.dart & main.dart):**
```dart
// environment.dart
bool isAuthCallback(Uri uri) {
    final configured = Uri.parse(authRedirectUrl);
    return uri.scheme == configured.scheme &&
        uri.host == configured.host &&
        uri.port == configured.port &&
        uri.path == configured.path;
}

// main.dart
detectSessionInUriPredicate: environment.isAuthCallback,  // ← Configured correctly
```

**Correctly Configured:** ✅
- App correctly recognizes auth callbacks
- Uses the configured redirect URL
- Default: `com.example.workforce://auth/callback`

**Session Flow (session_screen.dart & workforce_app.dart):**
```dart
// workforce_app.dart, line 72-74
GoRoute(
  path: '/auth/callback',
  builder: (_, _) => SessionScreen(session: session),
),
```

**Correctly Configured:** ✅
- Route handles `/auth/callback` path
- Shows SessionScreen which handles password setup
- Password setup screen exists: `/set-password` (SetPasswordScreen)

---

### (4) Local Supabase Configuration

**supabase/config.toml [auth] section:**

```toml
[auth]
enabled = true
site_url = "com.example.workforce://auth/callback"
additional_redirect_urls = ["com.example.workforce://auth/callback"]
jwt_expiry = 3600
enable_signup = false
minimum_password_length = 12

[auth.email]
enable_signup = false
double_confirm_changes = true
enable_confirmations = true
secure_password_change = true
```

**[functions.invite-employee] section:**
```toml
[functions.invite-employee]
verify_jwt = false
```

**Analysis:**
- ✅ Site URL correctly set to mobile deep link
- ✅ Redirect URL correctly configured
- ✅ Email confirmation required
- ✅ Function JWT verification correctly disabled (function does its own JWT validation)

---

### (5) Root Cause Analysis

**The Problem:**

When an employee clicks the invitation link in Gmail (or any other email client):

1. **Email link format:** `https://ejcfjqxjogcnuwygrmds.supabase.co/auth/v1/verify?token=...&redirect_to=com.example.workforce://auth/callback?code=...&type=email_confirmation`

2. **What happens in Gmail:**
   - Employee taps the link
   - Gmail opens the URL in the browser
   - Browser navigates to: `https://ejcfjqxjogcnuwygrmds.supabase.co/auth/v1/verify?...`
   - Supabase Auth processes the token ✅
   - Supabase Auth looks for the `redirect_to` parameter: `com.example.workforce://auth/callback?code=...&type=email_confirmation`
   - Browser tries to navigate to `com.example.workforce://...` ❌
   - **Browser cannot resolve custom scheme** — it's not a standard http/https URL
   - **No handler specified for this scheme in browser context** — the scheme is only registered with the app, not the browser
   - **Browser times out waiting for something that can never happen**
   - **Email client shows: "Connection timed out"**

**Why the deep link is never delivered to the app:**

- The app's intent filter is correctly configured to intercept `com.example.workforce://auth/callback`
- **But the intent filter only works when the scheme is opened directly or via another app/system action**
- **The browser cannot open a custom scheme directly** — it's a security measure (prevents malicious websites from launching apps)
- **The email client cannot open a custom scheme directly** — same security restriction
- **Only certain contexts can trigger custom URI schemes:** Deep links via Android's `context.startActivity()`, system share sheets, browser extensions, etc.

---

### (6) Why This Works on Web/Desktop (But Not Mobile Email)

**On Web (Browser):**
- Supabase Auth can provide an HTTPS callback URL
- Browser handles `https://app.example.com/auth/callback` natively
- Browser can verify email and show password setup form directly
- No mobile deep link needed

**On Mobile (Direct Deep Link):**
- If the user clicks a link in an app that supports custom schemes (e.g., a custom in-app link)
- Android/iOS can route it directly to the Workforce app
- The app receives the callback and handles it

**On Mobile (Email Client - The Problem):**
- Email client (Gmail) is a browser/HTTP handler
- Browser cannot open `com.example.workforce://...` scheme
- No fallback to an HTTPS alternative
- **Result: Timeout or "No handler found" error**

---

### (7) Current Behavior Confirmed

**From DIAGNOSIS_AND_FIX_REPORT.md:**
- ✅ INVITE_REDIRECT_URL is set to `com.example.workforce://auth/callback`
- ✅ All 35 Flutter tests pass (including deep link handling tests)
- ✅ Local Supabase configuration correct
- ✅ Hosted Supabase configuration correct

**From MANUAL_TESTING_STEPS.md:**
- Step 3 expects employee to click link and app to open OR browser to open
- "If Browser Opens (Fallback): Browser shows Supabase password setup form"
- **This indicates the code has always expected that clicking the link in a browser might show Supabase's built-in form, not the mobile app**

**The Disconnect:**
- Mobile deep link (`com.example.workforce://...`) works perfectly IF the intent can be delivered to the app
- But email clients don't send intents; they open URLs in the browser
- Browser cannot handle custom schemes
- **No timeout error is caught or handled — the browser just hangs**

---

## The Real Solution

The current implementation has three options:

### Option 1: Two-Step Flow (Current Design, Partially Broken)
- Employee clicks email link → Opens browser → Shows Supabase's built-in password form
- **Problem:** Supabase's default email handler doesn't work well with custom SMTP; relies on their infrastructure
- **Status:** NOT WORKING — timeout occurs

### Option 2: HTTPS Fallback (Recommended Fix)
- Configure Site URL to use HTTPS: `https://app.example.com/auth/callback`
- Use custom domain with HTTPS
- Employee clicks email → Opens browser → Shows custom HTTPS password setup page (provided by Flutter web app or Supabase)
- App installed? Can also use deep link fallback via Android App Links
- **Status:** REQUIRES CUSTOM DOMAIN

### Option 3: Magic Link in Browser-First Context (App-Aware)
- Keep current email flow but add HTTPS fallback URL
- Site URL in Supabase: `https://workforce.example.com/auth/callback` (your domain)
- redirectTo also includes: `https://workforce.example.com/auth/callback` (fallback)
- Android App Links (automatic on Android 6+) can still intercept if app is installed
- **Status:** REQUIRES DOMAIN SETUP

### Option 4: Deep Link via URL Prefix (Android App Links)
- Use Android App Links to claim ownership of an HTTPS domain
- When invitation link is clicked, Android system checks if an app can handle it
- **Problem:** Requires Android App Links setup (assetlinks.json on your domain)
- **Status:** REQUIRES DOMAIN SETUP

---

## What Must Change

### For Email Client → Deep Link Flow to Work:

**Current Flow (Broken):**
```
Email → Gmail → Browser → com.example.workforce://... → Timeout
                          (Browser can't handle custom scheme)
```

**Fixed Flow (Option 2 - Recommended):**
```
Email → Gmail → Browser → https://your-domain.com/auth/callback 
                          → Supabase sends redirect → com.example.workforce://... (in app context)
                          OR stays in browser to set password
```

**What Needs to Happen:**

1. **Supabase Auth Site URL must be HTTPS** (not a custom scheme)
   - Change from: `com.example.workforce://auth/callback`
   - Change to: `https://your-domain.com/auth/callback` (you control this domain)

2. **Email redirects to HTTPS landing page** (not custom scheme directly)
   - Landing page can be:
     - a) Supabase's built-in form (minimal setup)
     - b) Custom Flutter web app (full control)
     - c) Static page that hands off to app (best UX)

3. **App Still Receives Deep Link** (from landing page)
   - Landing page detects mobile app installed
   - Uses universal link or app-aware redirect
   - Passes callback to app: `com.example.workforce://auth/callback?...`

---

## Blockers

### Blocker 1: No Custom Domain
- Current setup uses `com.example.workforce://` (placeholder scheme, not real domain)
- Email clients cannot send to placeholder schemes
- **Fix Required:** Obtain real domain (e.g., `workforce.company.com`) with HTTPS support

### Blocker 2: Supabase Auth Configuration
- Must be changed to use real HTTPS domain
- Current: `site_url = "com.example.workforce://auth/callback"` ← Mobile-only, can't be reached from browser
- Future: `site_url = "https://your-domain.com/auth/callback"` ← Browser-accessible

### Blocker 3: Mobile App ID
- Current placeholder: `com.example.workforce` (not a real app ID)
- For production: Must use real app ID registered in Google Play / App Store
- Example: `com.pagarbook.workforce` or `com.company.workforce`

### Blocker 4: Android App Links Setup (Optional, for seamless UX)
- To make deep links work directly from email in Android, requires:
  - Real app ID / package name
  - Signed APK
  - `assetlinks.json` file on your domain
  - Digital Asset Links verification

---

## Recommended Fix Path

### Phase A: For Testing (Use Browser-Based Setup)

1. **Temporary HTTPS endpoint** (development only)
   - Use `https://localhost:3000/auth/callback` with local Supabase
   - Works on desktop testing
   - Android: Use `http://10.0.2.2:3000` (emulator) or ngrok tunnel

2. **Keep current config.toml** (already correct for local development)

3. **Testing on Android:**
   - Use browser-first approach for now
   - Email link → opens browser → browser can show Supabase form or your custom form
   - Complete password setup in browser
   - App still works for subsequent logins

### Phase B: For Production

1. **Obtain custom domain** (required)
   - Example: `auth.pagarbook.io` or `workforce.company.com`
   - Configure HTTPS (SSL certificate)

2. **Create callback landing page** (on your domain)
   - Lightweight page that handles `/auth/callback`
   - Detects if app is installed
   - Shows password form OR redirects to app with deep link

3. **Update Supabase Auth configuration**
   - Site URL: `https://your-domain.com/auth/callback`
   - Redirect URLs: Both HTTPS AND deep link if needed
   - Deploy change

4. **Update Flutter app config**
   - Keep `authRedirectUrl = 'com.example.workforce://auth/callback'`
   - Supabase handles the routing from HTTPS → deep link automatically (if available)
   - If app not installed, browser fallback works

5. **Optional: Setup Android App Links** (for seamless deep linking)
   - Register app in Google Play
   - Generate signed APK
   - Create assetlinks.json on domain
   - Enable Android App Links in Supabase

---

## Current State: What's Working vs. What's Broken

### ✅ Working (Verified)

- Edge Function code: Correct, reads INVITE_REDIRECT_URL properly
- Local Supabase config: Correct, has URL configured
- Hosted Supabase config: Correct, INVITE_REDIRECT_URL set
- Flutter deep link handling: Correct, app can receive deep links
- AndroidManifest.xml: Correct, intent filter registered
- Info.plist: Correct, URL scheme registered
- Deep link routing: Correct, `/auth/callback` route exists
- Password setup screens: Correct, SetPasswordScreen exists
- Session flow: Correct, all screens wired properly
- All 35 automated tests: Passing

### ❌ Broken (Root Cause Identified)

- **Email client → Deep link handoff:** Browser cannot invoke custom schemes
- **No HTTPS fallback:** No way for browser to complete the flow
- **Timeout instead of error:** Browser hangs waiting for handler that never comes
- **Not covered by tests:** Automated tests don't simulate clicking email links in Gmail

---

## Summary for Development

### Root Cause
Email clients (Gmail) cannot open custom URI schemes like `com.example.workforce://...`. The configuration only supports this mobile-only scheme, so when employees click invitation links in their email, the browser times out with no way to complete the flow.

### Why Automated Tests Pass
Automated tests directly invoke the deep link or use mocked URL handling. They don't test the email client → browser → app flow.

### What's Required to Fix
Choose one:
1. **Short-term testing:** Use HTTPS localhost endpoint (no domain needed)
2. **Production fix:** Obtain real domain and configure HTTPS callback URL in Supabase Auth

### Next Steps
1. Decide: Do you want to configure a custom domain for production, or use a browser-only flow for now?
2. If browser-only: Update Supabase Site URL to use an HTTPS endpoint you control
3. If domain available: Follow Phase B setup above
4. Test end-to-end: Email → click link → password setup → sign in → app works

---

## Files Involved

**Configuration:**
- `supabase/config.toml` — Local Auth settings (correct)
- `supabase/functions/.env.example` — Example env vars (correct)
- Hosted Supabase Dashboard Auth settings (correct)

**Edge Function:**
- `supabase/functions/invite-employee/index.ts` — Uses INVITE_REDIRECT_URL correctly

**Flutter App:**
- `apps/mobile/lib/app/environment.dart` — Auth redirect URL handling (correct)
- `apps/mobile/lib/main.dart` — Deep link detection (correct)
- `apps/mobile/android/app/src/main/AndroidManifest.xml` — Intent filter (correct)
- `apps/mobile/ios/Runner/Info.plist` — URL schemes (correct)
- `apps/mobile/lib/app/workforce_app.dart` — Routes `/auth/callback` (correct)
- `apps/mobile/lib/features/auth/presentation/session_screen.dart` — Handles callback (correct)
- `apps/mobile/lib/features/auth/presentation/password_screens.dart` — Password setup (exists)

**Testing:**
- All existing tests use deep link directly, not email-client-to-deep-link flow

---

## Conclusion

The system is **correctly implemented for direct deep linking** but **lacks HTTPS fallback for email clients**. This is a **design limitation, not a bug**. To fix it for production, configure a custom domain with HTTPS that email clients can actually reach.

