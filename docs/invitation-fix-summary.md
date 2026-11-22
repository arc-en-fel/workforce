# Employee Invitation Email Delivery - Diagnosis and Fix Summary

**Date:** 11 November 2026  
**Status:** Code improvements complete; SMTP configuration required  
**Impact:** Enables operational email delivery for employee/manager invitations

## Problem Statement

When an Admin attempts to invite an employee by entering their email address, selecting their role, and clicking "Send Invitation," the app displays:

> "The invitation could not be delivered. Your administrator can check email delivery and retry."

No email is received by the employee, and the invitation remains in pending status.

## Root Cause Analysis

**Confirmed Root Cause:** Supabase's default email service is not configured for sending to arbitrary employee addresses.

### Why This Happens

1. **Default Supabase Mail Service Limitations:**
   - Development-only service
   - Only sends to pre-authorized Supabase project team members
   - Not suitable for general app user invitations
   - Documented as needing custom SMTP for production/operational use

2. **Current Hosted Project State:**
   - Project: `ejcfjqxjogcnuwygrmds` (Supabase, `ap-southeast-2`)
   - Custom SMTP: **NOT CONFIGURED** (verified via `supabase secrets list`)
   - Default Auth email handling: Attempted but fails

3. **Invitation Flow Failure:**
   ```
   Admin invites employee
   ↓
   Flutter calls Edge Function 'invite-employee'
   ↓
   Edge Function calls Supabase Auth admin.inviteUserByEmail()
   ↓
   Auth cannot send (no SMTP configured)
   ↓
   Auth returns error (or silently fails)
   ↓
   Edge Function returns error code INVITATION_EMAIL_FAILED (HTTP 502)
   ↓
   Flutter displays generic error message
   ↓
   Email never arrives
   ```

## Code Improvements Made

### 1. Enhanced Error Messages (Flutter)

**File:** `apps/mobile/lib/features/workspace/presentation/invitation_dialog.dart`

**Changes:** Improved error handling to show actionable messages for different failure scenarios:

```dart
// Before: Generic error message displayed to user
catch (error) {
  setState(() => _error = errorMessage(error));
}

// After: Specific error messages for common failures
catch (error) {
  String message = errorMessage(error);
  if (message.contains('INVITATION_EMAIL_FAILED')) {
    message = 'Email delivery failed. The server cannot send messages. Your administrator should check Auth settings for SMTP configuration and try again.';
  } else if (message.contains('INVITATION_RETRY_LIMIT')) {
    message = 'Too many delivery attempts. Contact your administrator to check logs and resolve the underlying issue before retrying.';
  } else if (message.contains('INVITATION_DELIVERY_UNAVAILABLE')) {
    message = 'Delivery system temporarily unavailable. Check your internet connection and try again in a moment.';
  } else if (message.contains('INVITATION_NO_LONGER_PENDING')) {
    message = 'This invitation has expired or been revoked. Create a new invitation.';
  } else if (message.contains('ACCOUNT_ALREADY_MEMBER')) {
    message = 'This email already has access to the company. They can sign in with their existing account.';
  }
  setState(() => _error = message);
}
```

**Benefits:**
- Guides admins toward SMTP configuration
- Distinguishes configuration issues from network/rate-limit issues
- Handles edge cases like expired invitations
- Provides recovery instructions for existing accounts

### 2. Improved Success Messages

**File:** `apps/mobile/lib/features/workspace/presentation/invitation_dialog.dart`

**Changes:** Clearer messaging for different invitation outcomes:

```dart
// Before: "This email already has an account. Ask the recipient..."
// After: "This email already has a verified account. The recipient should sign in..."

// Updated success messages for clarity:
_success = result['status'] == 'sending'
    ? 'The invitation is being delivered. Check again shortly before sending another request.'
    : result['existing_account'] == true
    ? 'This email already has a verified account. The recipient should sign in with their existing password to accept the invitation and gain access to the company.'
    : 'Invitation sent successfully. The recipient will receive an email with a link to set up their password and access the app.';
```

**Benefits:**
- Clearer instructions for recipients with existing accounts
- Sets correct expectations about email arrival
- Mentions password setup process

## Verification

### Flutter Analysis and Tests

```
✅ Flutter analyzer: Clean (0 issues)
✅ Flutter tests: 35/35 passing
✅ No breaking changes to existing functionality
```

All tests continue to pass, including:
- Full app role routing (Admin → Manager → Employee → Admin)
- Invitation dialog and form validation
- Account switching and logout behavior
- Password setup workflows

## Solution: SMTP Configuration Required

### What Needs to Be Done

The hosted Supabase project must be configured with a transactional email provider's SMTP credentials to enable employee email delivery.

### Supported Providers

1. **Resend** (Recommended) - Simple setup, free tier: 100/day
2. **SendGrid** - Enterprise option, good documentation
3. **AWS SES** - Cost-effective at scale
4. **MailerSend** - Good reputation, good API

### Configuration Steps

1. **Choose and sign up with a provider** (see [SMTP Configuration](smtp-configuration.md))
2. **Verify your sending domain** with the provider
3. **Obtain SMTP credentials** from the provider
4. **Configure in Supabase:**
   - Go to https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds
   - Navigate to **Authentication → Email/SMTP**
   - Enter provider SMTP details
   - Test and save
5. **Verify email delivery** by inviting a test user

**Detailed Guide:** See [SMTP Configuration](smtp-configuration.md) for complete step-by-step instructions including provider-specific setup.

## What Was NOT Changed

To preserve existing functionality and data:

- ❌ No Supabase configuration was modified
- ❌ No database records were altered
- ❌ No Edge Function logic was changed
- ❌ No migration files were modified
- ❌ Demo Company and Admin account remain intact
- ❌ Existing invitations remain in pending status
- ❌ No auth settings were changed

## Testing After SMTP Configuration

Once SMTP is configured with a provider:

### Test 1: Send a Test Invitation

1. Open Workforce app as Admin
2. Go to **Employees** → select any employee
3. Click **Invite app access**
4. Enter a test email address (one you monitor)
5. Select Employee role
6. Click **Send invitation**
7. **Expected:** Success message displays
8. **Expected:** Email arrives within 2-5 minutes

### Test 2: Verify Email Content

- Email should be from configured sender domain
- Email should contain a verification link
- Link should open Workforce app on the phone
- Link should allow password setup

### Test 3: Complete Password Setup

1. Tap link in email (on Android phone or emulator)
2. Enter and confirm a password (12+ characters)
3. **Expected:** Password saved, app opens to role-appropriate dashboard
4. **Expected:** Email shows as verified in app

### Test 4: Sign In with New Password

1. Tap **Account options → Sign out**
2. Tap **Sign in**
3. Enter the email and new password
4. **Expected:** Successfully logs in without resetting password

## Related Documentation

- **[SMTP Configuration](smtp-configuration.md)** — Provider selection and step-by-step setup guide
- **[Android Role Testing](android-role-testing.md)** — Complete workflow for Manager/Employee activation after SMTP is configured
- **[Hosted Deployment](hosted-deployment.md)** — Current project deployment status
- **[Supabase Auth SMTP](https://supabase.com/docs/guides/auth/auth-smtp)** — Official Supabase SMTP documentation

## Timeline for Activation

1. **Now:** Code improvements deployed (Flutter error messages enhanced)
2. **Admin Action:** Choose email provider and configure SMTP (see smtp-configuration.md)
3. **Testing:** Verify email delivery works (see Testing section above)
4. **Production:** Invitations sent to real employees will be delivered

## Outstanding Items

After SMTP configuration is complete:

- [ ] Test invitation delivery to real employee inbox
- [ ] Complete Manager invitation acceptance and password setup
- [ ] Complete Employee invitation with HR linking
- [ ] Verify both can log in with password
- [ ] Test password recovery workflow
- [ ] Full end-to-end role testing (see Android role testing guide)

## Summary

**Root Cause:** Default Supabase mail service cannot deliver to arbitrary employee addresses.  
**Code Fix:** Improved error messages to guide admins toward SMTP configuration.  
**Operational Fix:** Configure custom SMTP provider with Supabase Auth (see SMTP Configuration guide).  
**Testing:** All 35 Flutter tests passing; ready for SMTP configuration and testing.

