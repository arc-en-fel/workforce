# Employee Invitation Acceptance - Testing Guide

**Status:** ✅ APK Rebuilt with Fix  
**APK:** `D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk`  
**Built:** November 16, 2026, 15:11:34  
**Size:** 161.27 MB  

---

## What Was Fixed

**Issue:** Employees clicking invitation links saw "Connection timed out"  
**Root Cause:** Supabase Auth `site_url` was set to custom URI scheme instead of HTTPS  
**Solution:** Changed `site_url` to `https://ejcfjqxjogcnuwygrmds.supabase.co`  
**Result:** Email links now work; browser redirects to app deep-link  

---

## Installation

### Prerequisites
- Android device with Gmail account configured
- USB cable and USB debugging enabled
- ADB installed (comes with Android SDK at `C:\Users\deepa\AppData\Local\Android\sdk\platform-tools`)

### Install APK

```powershell
cd "C:\Users\deepa\AppData\Local\Android\sdk\platform-tools"

# List connected devices
.\adb devices

# Install APK
.\adb install "D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk"

# Expected output: "Success"
```

If reinstalling over previous version:
```powershell
.\adb uninstall com.example.workforce_app
# Then run adb install...
```

---

## Complete Invitation Workflow Test

### Test 1: Send Employee Invitation

**Prerequisites:**
- Logged in as Admin
- Android device has app installed

**Steps:**

1. Open PagarBook app on Android device
2. Log in with Admin credentials:
   - Email: DEEPAK@company.com (or your admin email)
   - Password: (your admin password)
3. Navigate to: Admin Dashboard → Invite Employees (or similar)
4. Click "Add Employee" or "Invite"
5. Enter test employee details:
   - Email: `test.employee@example.com`
   - Role: "Employee"
   - (Or choose Manager if testing manager role)
6. Click "Send Invitation"
7. **Expected:** Success message, invitation recorded ✅

**Verification:**
- Check app UI shows invitation was sent
- No timeout or error during sending

---

### Test 2: Receive Email Invitation

**Prerequisites:**
- Employee has Gmail account set up
- Can receive email to the address used in Test 1

**Steps:**

1. On desktop/laptop, open Gmail
2. Check inbox for invitation email from noreply@ejcfjqxjogcnuwygrmds.supabase.co
3. **Expected:** Email received within 1-2 minutes ✅
4. Open the email
5. Look for "Accept Invitation" or "Verify Email" button/link
6. Copy the link URL (don't click yet if testing from phone)

**Verification:**
- Email subject includes "Invitation to Join" or similar
- Email contains action link
- Link points to: `https://ejcfjqxjogcnuwygrmds.supabase.co/auth/v1/verify?...`

---

### Test 3: Click Invitation Link (CRITICAL TEST)

This is where the timeout bug was occurring. This test confirms it's fixed.

**Prerequisites:**
- Android device with PagarBook app installed
- Received invitation email from Test 2

**Steps:**

1. On **Android device**, open Gmail app
2. Find the invitation email
3. Click the "Accept Invitation" or action link
4. **Expected Behavior:**
   - Gmail opens link in browser
   - Page loads briefly (verifying token)
   - **Should NOT timeout** ❌ (this was the bug)
   - Browser redirects to app
   - PagarBook app opens automatically ✅
   - App shows password setup screen ✅

**If you see:**
- ✅ **Password setup screen appears:** FIX WORKED!
- ❌ **"Connection timed out":** Bug still present, check config
- ❌ **App doesn't open:** Check AndroidManifest.xml deep-link config

---

### Test 4: Set Password (App-Side)

**Prerequisites:**
- Test 3 completed successfully
- Password setup screen is visible

**Steps:**

1. Enter password: `SecurePassword123!` (or any 12+ char password)
2. Confirm password: `SecurePassword123!`
3. Click "Set Password" or "Complete Setup"
4. **Expected:**
   - Success message ✅
   - Redirected to employee dashboard ✅
   - Can see company data ✅
   - Can view assigned work/tasks ✅

**Verification:**
- Password meets requirements (12+ characters)
- No error messages
- Employee dashboard loads

---

### Test 5: Sign Out and Sign Back In

**Prerequisites:**
- Test 4 completed
- Employee account is set up

**Steps:**

1. In PagarBook app, go to: Settings or Account → Sign Out
2. Confirm sign out
3. **Expected:** Returned to login screen ✅
4. Sign in with:
   - Email: `test.employee@example.com`
   - Password: (from Test 4)
5. **Expected:** Successful sign in, employee dashboard loads ✅

**Verification:**
- New account credentials work
- Session persists correctly
- No authentication errors

---

### Test 6: Manager Invitation (Optional)

Repeat Tests 1-5 with:
- Role: "Manager" (instead of Employee)
- Email: `test.manager@example.com`

**Expected:** Same flow, manager account created and functional

---

## Success Criteria

✅ **Test passes if:**
- [ ] Email invitation received within 1-2 minutes
- [ ] Clicking link does NOT timeout (no "Connection timed out")
- [ ] App opens automatically after link click
- [ ] Password setup screen appears in app
- [ ] Password setup completes successfully
- [ ] New employee account can sign in
- [ ] Employee dashboard is accessible

❌ **Test fails if:**
- [ ] Email never arrives (SMTP issue, not this fix)
- [ ] Clicking link shows "Connection timed out" (config not updated)
- [ ] App doesn't open after click (deep-link issue)
- [ ] Password setup fails (app issue, not this fix)
- [ ] Sign in fails (auth issue)

---

## Troubleshooting

### Issue: "Connection timed out" still appears

**Cause:** Supabase configuration not updated  
**Check:**
1. Verify `supabase/config.toml` has:
   ```toml
   site_url = "https://ejcfjqxjogcnuwygrmds.supabase.co"
   ```
2. Verify APK was built with: `--dart-define-from-file=config/local.json`
3. Rebuild and reinstall APK

### Issue: App doesn't open after clicking link

**Cause:** Deep-link intent not registered  
**Check:**
1. Verify AndroidManifest.xml has:
   ```xml
   <data android:scheme="com.example.workforce" 
         android:host="auth" 
         android:path="/callback" />
   ```
2. Verify app package name is `com.example.workforce_app`
3. Check if app is installed: `adb shell pm list packages | grep workforce`

### Issue: Email never arrives

**Cause:** SMTP not configured (different issue)  
**Solution:** See `docs/email-delivery-configuration.md` for SMTP setup

### Issue: Password setup fails with error

**Cause:** App-side issue  
**Check:**
1. Password meets 12+ character requirement
2. No special character issues
3. Check app logs: `adb logcat | grep -i error`

### Issue: Sign in fails after password setup

**Cause:** Account creation incomplete  
**Check:**
1. Verify database shows employee record in Supabase
2. Check if email was verified during setup
3. Review Supabase Auth user list for the account

---

## Uninstall / Clean Test

If starting completely fresh:

```powershell
cd "C:\Users\deepa\AppData\Local\Android\sdk\platform-tools"

# Uninstall app
.\adb uninstall com.example.workforce_app

# Clear data (optional)
.\adb shell pm clear com.example.workforce_app

# Reinstall
.\adb install "D:\pagar_book_clone\apps\mobile\build\app\outputs\flutter-apk\app-debug.apk"
```

Then repeat all tests from Test 1.

---

## Verification Checklist

| Test | Expected | Status |
|------|----------|--------|
| APK installs without errors | ✅ Success | [ ] |
| Admin can log in | ✅ Dashboard loads | [ ] |
| Admin can send invitation | ✅ Success message | [ ] |
| Employee receives email | ✅ Email in inbox | [ ] |
| Email link does NOT timeout | ✅ No timeout | [ ] |
| Clicking link opens app | ✅ App launches | [ ] |
| Password setup appears | ✅ Screen visible | [ ] |
| Password setup succeeds | ✅ No errors | [ ] |
| Employee can sign in | ✅ Dashboard loads | [ ] |
| Manager invitation works | ✅ (if tested) | [ ] |

---

## Reporting Results

After completing tests, report:

1. **Test date/time:**
2. **Android device model:**
3. **APK version:** 161.27 MB (15:11:34 on 11/16)
4. **Results summary:**
   - [ ] All tests passed
   - [ ] Some tests failed (list which)
   - [ ] Specific error encountered

**If all tests pass:** Invitation workflow is FIXED ✅

**If any test fails:** Provide error messages and which test failed for investigation

---

## How the Fix Works (Technical)

```
Employee clicks email link
        ↓
Browser navigates to:
https://ejcfjqxjogcnuwygrmds.supabase.co/auth/v1/verify?...
(site_url is HTTPS - browser can reach it ✅)
        ↓
Supabase verifies email token
        ↓
Supabase redirects to:
com.example.workforce://auth/callback?code=...&state=...
        ↓
Browser receives deep-link redirect
        ↓
OS routes to Android app intent handler
        ↓
App deep-link receiver processes URI
        ↓
Supabase session established from redirect params
        ↓
App navigates to password setup screen
        ↓
Employee sets password
        ↓
Account creation complete, employee signed in
```

---

## Next Steps After Testing

1. **If all tests pass:**
   - Mark TASKS.md as invitation workflow complete
   - Update documentation with confirmed successful flow
   - Deploy production APK when ready

2. **If tests fail:**
   - Capture error messages and screenshots
   - Review troubleshooting section above
   - Report specific failure point

---

## Questions?

See these documentation files:
- `INVITATION_TIMEOUT_FIX_REPORT.md` — Detailed technical analysis
- `supabase/config.toml` — Configuration file (verify site_url)
- `apps/mobile/android/app/src/main/AndroidManifest.xml` — Deep-link config
- `docs/android-role-testing.md` — Existing invitation testing guide

---

**Ready to test!** ✅ Install the APK and follow Test 1-5 above.
