# Employee Invitation Workflow Testing Plan

**Date:** 11 November 2026  
**Scope:** Complete end-to-end employee invitation, account activation, and login workflow  
**Environment:** Gmail SMTP configured on Supabase project `ejcfjqxjogcnuwygrmds`  
**Status:** Testing in progress

---

## Test Scenario Overview

### Goal
Verify that an employee can:
1. Receive an invitation email
2. Activate their account through email link
3. Set a password
4. Sign in through the Android app
5. Access the Employee dashboard with correct permissions

### Success Criteria

| Criterion | Expected Result | Status |
| --- | --- | --- |
| SMTP configured | Gmail SMTP working without exposing credentials | ⏳ Testing |
| Email delivery | Invitation email arrives in 1-2 minutes | ⏳ Testing |
| Account activation | Email link opens app and allows password setup | ⏳ Testing |
| Password creation | Employee can create 12+ character password | ⏳ Testing |
| Sign in | Employee can sign in with email + new password | ⏳ Testing |
| Dashboard | Employee sees only their own profile (no directory/branches) | ⏳ Testing |
| Permissions | Employee cannot access Admin/Manager functions | ⏳ Testing |
| RLS enforcement | Database correctly enforces read-only access | ⏳ Testing |

---

## Detailed Test Steps

### Phase 1: Pre-Test Verification

#### 1.1 Check SMTP Configuration (No Credential Exposure)
- [ ] Verify SMTP is enabled in Supabase Dashboard
- [ ] Confirm no sensitive credentials in logs/output
- [ ] Verify Auth settings: email confirmed required, password minimum 12 chars

#### 1.2 Verify Existing Data
- [ ] Demo Company exists (unchanged)
- [ ] Admin account works and can sign in
- [ ] Check for existing invited employees/managers
- [ ] Identify test email address to use for invitation

#### 1.3 Check Edge Function Configuration
- [ ] `invite-employee` Edge Function is deployed
- [ ] Function has correct environment variables:
  - `SUPABASE_URL` set
  - `INVITE_REDIRECT_URL` = `com.example.workforce://auth/callback`
  - API keys configured correctly

### Phase 2: Send Test Invitation

#### 2.1 Create Test Employee (if needed)
- [ ] Go to Admin dashboard
- [ ] Create new employee:
  - Name: "Test Employee" (or reuse existing)
  - Email: Personal email you monitor
  - Code: TEST001 or similar
  - Employment type: Regular
  - Joining date: Today
  - Role/Manager: Assign to known Manager

#### 2.2 Send Invitation
- [ ] Open employee detail
- [ ] Click "Invite app access"
- [ ] Verify email is pre-filled correctly
- [ ] Select role: "Employee"
- [ ] Click "Send invitation"
- [ ] Verify success message

#### 2.3 Verify Email Delivery
- [ ] Check inbox (should arrive in 1-2 min)
- [ ] Check spam/junk folder
- [ ] Verify email:
  - From: Configured sender (Gmail or relay)
  - Subject: Account confirmation or similar
  - Content: Contains activation link
  - Link format: Should include callback URL

### Phase 3: Account Activation

#### 3.1 Test Activation Flow (Desktop/Browser First)
- [ ] Open email on PC/Mac browser first (easier testing)
- [ ] Click verification link
- [ ] Expected: Browser shows password setup form
- [ ] Enter password (12+ characters)
- [ ] Confirm password
- [ ] Click "Save" or "Set password"
- [ ] Verify: Account marked as verified in Auth
- [ ] Verify: Password successfully set

#### 3.2 Test Sign In (Browser)
- [ ] Go to login page (or Auth URL)
- [ ] Enter email
- [ ] Enter password you just set
- [ ] Click "Sign in"
- [ ] Verify: Successfully signs in
- [ ] Verify: No password reset required

#### 3.3 Prepare for Mobile Test
- [ ] Sign out from browser
- [ ] Prepare Android device/emulator with Workforce app
- [ ] Ensure app is connected to same Supabase project
- [ ] Clear app cache if needed

### Phase 4: Mobile App Activation

#### 4.1 Test Mobile Email Link
- [ ] Open email on Android phone
- [ ] Click verification link
- [ ] Expected: App opens to password setup screen
- [ ] If it doesn't open: Tap "Open in browser" → falls back to browser setup
- [ ] Enter password again (or use same from Phase 3)
- [ ] Verify: Password saved
- [ ] Verify: Redirected to dashboard or sign-in screen

#### 4.2 Mobile Sign In (First Time)
- [ ] Open Workforce app
- [ ] On login screen, enter email
- [ ] Enter password from Phase 3
- [ ] Click "Sign in"
- [ ] Wait for memberships to load
- [ ] Verify: Demo Company appears in company list
- [ ] Verify: Employee role is shown

### Phase 5: Employee Dashboard Access

#### 5.1 Verify Dashboard Loads
- [ ] Dashboard should show:
  - [ ] Company name (Demo Company)
  - [ ] Employee workspace indicator
  - [ ] Limited navigation (Overview + My profile only)
  - [ ] NOT: Employees tab, Access tab, Branches tab, Payroll tab

#### 5.2 Verify Profile Shows Correctly
- [ ] Click "My profile"
- [ ] Should see:
  - [ ] Own name and employment details
  - [ ] Own email and phone (if set)
  - [ ] Current manager (if assigned)
  - [ ] NOT: Other employees' profiles
  - [ ] NOT: Directory or list of employees

#### 5.3 Verify Restrictions Enforced
- [ ] Employee CANNOT:
  - [ ] Create new employees
  - [ ] Edit other employees
  - [ ] Deactivate anyone
  - [ ] Access branches
  - [ ] Access user management
  - [ ] View payroll or attendance
- [ ] Employee CAN:
  - [ ] View own profile
  - [ ] See own email/phone
  - [ ] See own manager assignment
  - [ ] Sign out

### Phase 6: Database Verification (RLS Check)

#### 6.1 Verify Employee Cannot Read Other Employees' Data
- [ ] In browser dev tools (Network tab) during employee session:
- [ ] Go to "Employees" tab (should show access denied)
- [ ] Expected: 403 Forbidden or similar
- [ ] Employee should not see other employee names, emails, or phone numbers

#### 6.2 Verify Private Fields Restricted
- [ ] Employee's own phone/email should only be readable by Employee + Admin
- [ ] Other employees' phone/email should not be visible
- [ ] Database RLS policies should enforce this

### Phase 7: Error Handling & Edge Cases

#### 7.1 Test Expired Invitation (if applicable)
- [ ] Older invitations (7+ days old) should show as expired
- [ ] Admin can revoke and resend
- [ ] New link should work

#### 7.2 Test Existing Account
- [ ] If email already has Auth account but no company membership:
- [ ] Invitation should show "existing_account" status
- [ ] User signs in with existing password (no reset)
- [ ] Accepts company invitation automatically

#### 7.3 Test Wrong Password
- [ ] Employee enters wrong password
- [ ] Should get "Invalid credentials" error
- [ ] Can try again or use "Forgot password"

#### 7.4 Test Password Recovery
- [ ] Employee clicks "Forgot password?" on login
- [ ] Enters email address
- [ ] Recovery email sent
- [ ] Clicks recovery link
- [ ] Sets new password
- [ ] Can sign in with new password

### Phase 8: Flutter Tests & Code Verification

#### 8.1 Run Test Suite
```bash
cd apps/mobile
flutter test
```
- [ ] All 35 tests pass
- [ ] No regressions
- [ ] Invitation tests pass:
  - [ ] Invitation dialog form validation
  - [ ] Error message handling
  - [ ] Role selection
  - [ ] Integration with repository

#### 8.2 Verify Error Messages
- [ ] SMTP failures show: "Email delivery failed. Check SMTP configuration..."
- [ ] Rate limits show: "Too many attempts..."
- [ ] Network issues show: "Check your connection..."
- [ ] Existing accounts show: "Already has verified account..."

#### 8.3 Verify No Breaking Changes
- [ ] Admin dashboard still works
- [ ] Manager dashboard still works
- [ ] All existing tests still pass
- [ ] No new errors in Flutter analysis

---

## Logs to Check

### Supabase Auth Logs
**URL:** Supabase Dashboard → Project → Logs → Auth

- [ ] Look for employee email in auth logs
- [ ] Check for successful verification event
- [ ] Check for password set event
- [ ] Verify no rate-limit errors
- [ ] Verify no SMTP errors

### Edge Function Logs
**URL:** Supabase Dashboard → Project → Edge Functions → invite-employee → Logs

- [ ] Check for invitation request from Admin
- [ ] Verify function received correct parameters
- [ ] Check for Auth inviteUserByEmail call
- [ ] Verify success or failure status
- [ ] Check delivery_status recorded in database

### Flutter/App Logs (Debug Mode)
- [ ] Check for network errors
- [ ] Verify callback URL handling
- [ ] Check for auth state changes
- [ ] Verify session management

---

## Troubleshooting Guide

### Email Not Arriving

**Likely causes:**
1. Gmail SMTP not configured or credentials wrong
   - Check: Supabase Dashboard → Auth → SMTP settings
   - Verify: Gmail App Password (not regular password)
   - Check: Gmail account allows "Less secure apps" or uses App Passwords

2. Rate limit hit (Gmail limits ~5 emails/minute to same recipient)
   - Wait: 1-2 minutes before trying again
   - Use: Different test email address

3. Email caught in spam
   - Check: Spam/Junk folder
   - Mark: Sender as "not spam"
   - Add: Sender to contacts

4. Invitation already sent (duplicate attempt)
   - Check: Database for existing invitation (status='pending' or 'sent')
   - Revoke: Old invitation if email/role conflict
   - Resend: New invitation if old one failed

**Action:**
- [ ] Check SMTP logs in Supabase Dashboard
- [ ] Verify Gmail credentials are correct
- [ ] Check Gmail security settings
- [ ] Try different test email address
- [ ] Wait 2 minutes and retry

### App Link Not Working

**Likely causes:**
1. Callback URL not registered in Auth
   - Check: Supabase Auth settings → Redirect URLs
   - Verify: `com.example.workforce://auth/callback` is listed
   - On mobile: May need to click "Open in browser" instead

2. App not installed or updated
   - Rebuild: `flutter run` or `flutter build apk`
   - Reinstall: APK or app from store
   - Check: App version matches redirect config

3. Deep link not configured in AndroidManifest.xml
   - Check: `android/app/src/main/AndroidManifest.xml`
   - Verify: `com.example.workforce` scheme is registered
   - Rebuild: If changed

**Action:**
- [ ] Verify callback URL in Supabase
- [ ] Check AndroidManifest.xml for deep link
- [ ] Rebuild and reinstall app
- [ ] Use fallback: Click "Open in browser" if link doesn't work

### Password Not Setting

**Likely causes:**
1. Password validation failed
   - Check: Must be 12+ characters
   - Check: No spaces at start/end (try trimming)
   - Check: Confirm matches original

2. Verification code required
   - Gmail may send verification code
   - Check: Email for verification code
   - Enter: Code when prompted

3. Session expired
   - Link valid for ~24 hours
   - Resend: If link doesn't work (ask Admin to retry invitation)

**Action:**
- [ ] Check password requirements (12 chars min)
- [ ] Look for verification code email
- [ ] Try different password
- [ ] If still fails: Have Admin resend invitation

### Employee Can't Sign In

**Likely causes:**
1. Email not verified in Auth
   - Check: Auth logs for verification event
   - Resend: Verification email if needed
   - Check: Email spam folder

2. Password wrong or not set
   - Use: "Forgot password?" to reset
   - Should receive recovery email
   - Set new password from recovery link

3. Employee membership not activated
   - Check: Database `company_memberships` table
   - Verify: Employee's user_id is linked
   - Verify: Status = 'active'
   - Verify: Employee's company_id matches Demo Company

4. Session revoked or membership disabled
   - Check: If Admin changed employee role/status
   - Re-invite: If membership was deleted
   - Contact: Admin to restore access

**Action:**
- [ ] Verify email is verified in Auth
- [ ] Use password recovery if unsure
- [ ] Check that membership is active (Admin dashboard)
- [ ] Verify employee was invited to correct company

### Employee Dashboard Doesn't Load

**Likely causes:**
1. RLS policy denying access
   - Check: Database logs for permission errors
   - Verify: Employee membership is active
   - Verify: Employee user_id matches authenticated user

2. API failure (network or Supabase issue)
   - Check: Internet connection
   - Check: Supabase service status
   - Retry: Refresh app or sign in again

3. Permissions not updated
   - Clear: App cache and re-sign in
   - Rebuild: If Flutter code changed
   - Contact: Admin if issue persists

**Action:**
- [ ] Check internet connection
- [ ] Sign out and sign back in
- [ ] Clear app cache (settings or app details)
- [ ] Verify Supabase service is healthy
- [ ] Check Supabase logs for API errors

---

## Document Locations

**SMTP Setup:** `/docs/email-delivery-configuration.md`  
**Invitation Logic:** `/supabase/migrations/202611050003_phase1_invitations.sql`  
**Flutter Auth:** `/apps/mobile/lib/features/auth/`  
**Flutter Invitation:** `/apps/mobile/lib/features/workspace/presentation/invitation_dialog.dart`  

---

## Sign-Off Checklist

### Pre-Testing
- [ ] SMTP configured (Gmail or provider)
- [ ] Demo Company exists
- [ ] Admin account works
- [ ] Android app is installed/updated
- [ ] Test email address ready

### During Testing
- [ ] Each phase documented with pass/fail
- [ ] Screenshots taken of key steps
- [ ] Errors noted and diagnosed
- [ ] Workarounds documented

### Post-Testing
- [ ] All 8 phases completed
- [ ] Flutter tests pass (35/35)
- [ ] No regressions
- [ ] TASKS.md updated
- [ ] Outstanding issues documented

### Production Readiness
- [ ] Email delivery verified working
- [ ] End-to-end flow tested
- [ ] Error handling verified
- [ ] Permissions correctly enforced
- [ ] Ready for real employees

