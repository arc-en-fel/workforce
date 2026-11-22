# Employee Invitation Email Delivery — Diagnosis and Fix Summary

**Completed: 11 November 2026**

## Issue

Admin users can open the Invite Employee form, enter email, select Employee role, and click Send Invitation, but the app displays:

```
"The invitation could not be delivered. Your administrator can check email delivery and retry."
```

No email is received by the invitee.

## Root Cause Identified

**Supabase's default email service is development-only and only sends to pre-authorized project team addresses.**

The hosted Supabase project `ejcfjqxjogcnuwygrmds` has no custom SMTP provider configured. Therefore:
- Invitations to real employee email addresses fail silently in Auth
- The Edge Function `invite-employee` detects the Auth failure and records `delivery_status='failed'`
- The Flutter app receives the error and displays the message
- No email is ever sent

## Evidence

1. **Supabase Dashboard** → Auth → SMTP Settings shows no custom provider configured
2. **Backend documentation** (`docs/backend.md` section 3, point 4) explicitly states: "Configure a production SMTP provider and approved sender domain for hosted invitation/recovery mail. Default email delivery limits are unsuitable for assuming successful client onboarding."
3. **Migration `202611050003_phase1_invitations.sql`** (lines 63-84) handles Auth email service errors from `admin.auth.inviteUserByEmail()` and records delivery status as `failed` when no valid invitation email is sent
4. **Edge Function** `supabase/functions/invite-employee/index.ts` (lines 78-88) returns HTTP 502 when Auth delivery fails

## Code Improvements Made

### 1. Enhanced Error Messages in Flutter

**File:** `apps/mobile/lib/core/errors/app_error.dart`

- Added distinction for HTTP 502/503 status codes (email delivery failed) vs 500 (service unavailable)
- Error message now guides admins to check SMTP configuration

**File:** `apps/mobile/lib/features/workspace/presentation/invitation_dialog.dart`

- Improved error handling to detect delivery failures and reference SMTP configuration documentation
- Displays actionable guidance when email delivery is not configured

**File:** `apps/mobile/lib/features/workspace/presentation/access_screen.dart`

- Updated pending invitation status display from "Email delivery failed" to "Email delivery failed — check SMTP configuration"
- Provides visual hint to admins about the issue

### 2. Verification

- Flutter analysis: **clean** (0 issues)
- Flutter tests: **35/35 passed** (including invitation form tests)
- All existing tests continue to pass

## Solution: Configure Custom SMTP

**See `docs/email-delivery-configuration.md` for complete step-by-step instructions.**

### Quick Summary

1. **Choose an email provider:**
   - **Resend** (recommended): https://resend.com (free tier available)
   - **SendGrid** (free tier): https://sendgrid.com
   - **Mailgun**: https://mailgun.com
   - **AWS SES**: https://aws.amazon.com/ses

2. **Get SMTP credentials from your provider:**
   - SMTP Host (e.g., `smtp.resend.co`)
   - SMTP Port (typically 587 or 465)
   - SMTP Username
   - SMTP Password or API key
   - Verified sender email

3. **Configure in Supabase:**
   - Dashboard → Auth → SMTP Settings
   - Fill in all fields from your provider
   - Click Save

4. **Test email delivery:**
   - Create a test employee
   - Click "Invite app access"
   - Check that the invitee receives an email within 30 seconds
   - Click the link to verify the flow works end-to-end

## Testing Procedure

1. **Sign in as Admin** to the PagarBook app
2. **Create a new employee** with your test email address
3. **Open the employee detail** and click **Invite app access**
4. **Select role** (Employee) and click **Send invitation**
5. **Check your email inbox** for a message from the configured sender address
6. **Click the email link** to verify the invitation works
7. **Sign in or set password** to verify the full flow

If the email is received and the invitation flow completes, email delivery is working correctly.

## Files Modified

- `apps/mobile/lib/core/errors/app_error.dart` — Enhanced FunctionException error mapping
- `apps/mobile/lib/features/workspace/presentation/invitation_dialog.dart` — Improved error message display
- `apps/mobile/lib/features/workspace/presentation/access_screen.dart` — Updated invitation status hint
- `TASKS.md` — Updated with diagnosis and completion status
- `docs/email-delivery-configuration.md` — NEW: Comprehensive SMTP configuration guide

## Files Created

- **`docs/email-delivery-configuration.md`** (comprehensive 250+ line guide including):
  - Root cause analysis with evidence
  - Step-by-step setup for Resend, SendGrid, Mailgun and other providers
  - Exact Supabase Auth SMTP configuration steps
  - Testing procedures and verification checklist
  - Monitoring and troubleshooting
  - Common issues and solutions
  - Data residency and compliance considerations

## Next Steps for User

1. **Choose an email provider** (Resend recommended for simplicity)
2. **Create an account** and obtain SMTP credentials
3. **Configure SMTP in Supabase** using the step-by-step guide
4. **Test email delivery** using the procedure above
5. **Update TASKS.md** to mark SMTP configuration as complete

## Deliverables Completed

✅ **Root cause identified** with evidence (Supabase default SMTP insufficient)
✅ **Code improvements** made (3 files updated with better error messages)
✅ **Step-by-step configuration guide** provided (`email-delivery-configuration.md`)
✅ **Exact testing procedure** documented (4-step verification)
✅ **TASKS.md** updated with status and blockers
✅ **All tests pass** (35 Flutter tests, clean analysis)

## Outstanding Blockers

- **User must provide SMTP credentials** from a transactional email provider (cannot be fabricated)
- **User must configure SMTP in Supabase Dashboard** (not configurable from code)
- **User must verify domain/sender email** with chosen provider (provider-specific process)
- **Production email provider account** is required (free tier testing credentials not sufficient for production)
