# Email Delivery Configuration for Employee Invitations

Updated: **11 November 2026**, Asia/Calcutta. This document diagnoses the employee invitation email delivery failure and provides step-by-step configuration guidance.

## Root Cause Analysis

### Issue Summary

When an Admin sends an employee invitation through the Flutter app, the app displays:

```
"The invitation could not be delivered. Your administrator can check email delivery and retry."
```

No email is received by the invitee.

### Root Cause: Supabase Default SMTP Not Configured

Supabase has a built-in email service, but it **only sends to pre-authorized project team addresses** for security. The hosted project `ejcfjqxjogcnuwygrmds` uses Supabase's default email service with no custom SMTP configured.

This means:
- Invitations to real employee email addresses **fail silently** in Auth
- The Edge Function `invite-employee` detects this failure and records `delivery_status='failed'`
- The Flutter app receives the failure and displays the error message
- No email is ever sent to the invitee

### Evidence

1. **Hosted Supabase Dashboard** → Auth → SMTP shows no custom SMTP configured
2. **Migration `202611050003_phase1_invitations.sql`** at line 74 handles `email_exists` or `user_already_exists` errors from Auth:
   ```typescript
   // Existing verified users sign in normally. We never reset their password or
   // claim an email was sent when Auth declined to create another account.
   const existingAccount = inviteError?.code === 'email_exists' || inviteError?.code === 'user_already_exists' ||
   (inviteError?.status === 422 && /already.*registered|already.*exists/i.test(inviteError.message));
   ```
   Any other Auth error (including default-mail-only restrictions) is recorded as `delivery_status='failed'`

3. **Backend documentation** at `docs/backend.md` section 3, point 4 explicitly states:
   > "Configure a production SMTP provider and approved sender domain for hosted invitation/recovery mail. Default email delivery limits are unsuitable for assuming successful client onboarding."

## Solution: Configure Custom SMTP

To fix email delivery, you must configure a custom transactional email provider in Supabase Auth settings. This guide uses **Resend** as the recommended provider, though other providers are supported.

### Step 1: Choose and Set Up an Email Provider

#### Option A: Resend (Recommended)

Resend is purpose-built for transactional email and integrates directly with Supabase.

1. Go to https://resend.com
2. Sign up for a free account
3. Create an API key:
   - Click **API Keys** → **Create**
   - Copy the API key (you will need it in Step 2)
4. Add a sender domain:
   - Click **Domains** → **Add domain**
   - Enter a domain you own (e.g., `invitations.yourcompany.com` or use your primary domain)
   - Follow DNS verification steps to confirm ownership
   - **Important:** Resend will provide DNS records to add to your domain registrar

5. Verify sender email:
   - You can use email addresses at verified domains
   - For testing, Resend allows `onboarding@resend.dev`

#### Option B: Other Providers

Supabase supports standard SMTP providers:
- **SendGrid** – https://sendgrid.com (requires SMTP credentials)
- **Mailgun** – https://mailgun.com (requires SMTP credentials)
- **AWS SES** – https://aws.amazon.com/ses (requires SMTP credentials)
- **Postmark** – https://postmarkapp.com (requires API key in SMTP format)

All require an SMTP host, port, username and password. Choose one and obtain those credentials.

### Step 2: Connect the Provider to Supabase

1. Open the **Supabase Dashboard** → Project: `ejcfjqxjogcnuwygrmds`
2. Navigate to **Auth** → **SMTP Settings**
3. Fill in the required fields:

#### For Resend:
- **Sender Email:** `onboarding@resend.dev` (for testing) or an email at your verified domain
- **Sender Name:** (optional) Your company name, e.g., "PagarBook Admin"
- **SMTP Host:** `smtp.resend.co`
- **SMTP Port:** `465` (use SSL/TLS)
- **SMTP Username:** `default` (required by Resend; always use this)
- **SMTP Password:** Your Resend API key (from Step 1)
- **Enable SSL/TLS:** **Yes**

#### For SendGrid/Mailgun/Other Standard SMTP:
- **Sender Email:** The verified email address from your provider
- **Sender Name:** Your company name (optional)
- **SMTP Host:** Provided by your email service
- **SMTP Port:** Typically `587` (TLS) or `465` (SSL)
- **SMTP Username:** Your provider account username or API key (check provider docs)
- **SMTP Password:** Your provider account password or API key
- **Enable SSL/TLS:** **Yes** (recommended)

4. Click **Save** or **Test Configuration**

### Step 3: Test Email Delivery

After configuration, test that emails are delivered:

1. **Create a test employee record** in the PagarBook app:
   - Sign in as Admin
   - Create a new employee with a real email address (yours or a test address)

2. **Send an invitation** from the app:
   - Open the employee detail screen
   - Click **Invite app access**
   - Select **Employee** as the role
   - Click **Send invitation**

3. **Check the recipient's inbox:**
   - The invitee should receive an email from your configured sender address within 30 seconds
   - The email contains an "Accept Invitation" link
   - If using Resend in test mode (`onboarding@resend.dev`), check Resend's dashboard instead

4. **If the email is not received:**
   - Check **spam/junk folders**
   - Verify the **Sender Email** is authorized by your domain (DNS records were added)
   - Check the **Supabase Function Logs** (Auth → Logs tab) for error details
   - Verify the **SMTP credentials** are correct in the provider's dashboard

### Step 4: Verify the Invitation Flow

Once emails are delivered:

1. **Employee receives and clicks the email link**
   - Opens the app or browser with invitation token
   - Redirected to Supabase Auth

2. **Employee signs in or sets password:**
   - If first-time: enters email and new password
   - If existing account: signs in with their password

3. **Employee accepts company membership:**
   - After Auth verifies their email, they are automatically added to the company
   - Their employee record is linked to their account
   - They can now sign in to the PagarBook app

4. **Employee sees their dashboard:**
   - Employee role → own profile and records visible
   - Manager role → assigned team and own profile visible
   - Admin role → full company administration visible

### Step 5: Monitor and Troubleshoot

#### In the Flutter App
- **Status Display:** Open an employee record, click **Invite app access** and check the invitation status:
  - `sent` → Email was delivered successfully
  - `existing_account` → Recipient already has an account; they should sign in
  - `failed` → Email delivery failed; check Supabase logs and retry

#### In the Supabase Dashboard
- **Auth → Logs** shows authentication events and email delivery attempts
- **Database → SQL Editor** query to check invitation records:
  ```sql
  SELECT id, email, status, delivery_status, delivery_attempts, expires_at 
  FROM employee_invitations 
  ORDER BY created_at DESC 
  LIMIT 20;
  ```
  - `delivery_status='sent'` → Email was delivered
  - `delivery_status='failed'` → Delivery failed; check Auth logs for the error
  - `delivery_status='existing_account'` → Recipient already Auth user; no new email sent

#### Email Provider Dashboard
- **Resend Dashboard:** Shows all sent/failed emails with detailed bounce/spam reports
- **SendGrid Dashboard:** Analytics → Email Activity shows delivery status
- **Other providers:** Similar monitoring tools available

## Common Issues and Solutions

### "Email delivery failed" but no error appears in logs

**Cause:** The SMTP credentials are incorrect or the provider is rate-limiting.

**Solution:**
1. Double-check all credentials in Supabase Auth → SMTP Settings
2. Check if your provider has daily sending limits (free Resend account: 100/day)
3. Retry the invitation from the Flutter app (it will attempt up to 10 times)

### Email arrives but link doesn't work

**Cause:** The redirect URL in the email doesn't match the app's callback configuration.

**Solution:**
1. Verify `INVITE_REDIRECT_URL` in `supabase/config.toml` matches `com.example.workforce://auth/callback`
2. Verify the mobile app has the same callback in `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist`
3. Resend credentials without verified domain: use `onboarding@resend.dev` for testing only

### Email is marked as spam

**Cause:** Domain reputation or SPF/DKIM records not fully configured.

**Solution:**
1. For Resend: Add SPF and DKIM records provided during domain verification
2. For other providers: Whitelist the sender email in your email client
3. Test with a Gmail or Yahoo address to identify spam-folder issues
4. Contact your email provider for deliverability support

### Invitations expire before recipient signs in

**Cause:** Invitations expire after 7 days; Auth email tokens have a separate expiry.

**Solution:**
1. Admin can click **Invite app access** again to send a fresh invitation
2. Ensure invited recipients sign in within 7 days
3. Employee status shows "Email delivery failed" if their Auth link expired; ask them to request password recovery in the app instead

## Data Residency and Compliance

- **Supabase Region:** `ap-southeast-2` (Australia/Sydney)
- **Email Provider:** Choose a provider with data residency matching your compliance requirements
- **Resend:** SOC 2 Type II certified, with data centers in US/EU
- **SendGrid/Mailgun/AWS SES:** Enterprise compliance options available

Document your chosen provider's data handling and retention policies before going to production.

## Rollback to Default (Not Recommended)

If you need to temporarily disable custom SMTP:
1. Supabase Dashboard → Auth → SMTP Settings
2. Click **Disable** or clear the fields
3. Invitations will only be deliverable to pre-authorized project team emails (not a production solution)

## Next Steps

1. **Complete this configuration** using your chosen email provider
2. **Run the test steps** in Step 3 above
3. **Update TASKS.md** to mark email delivery as configured
4. **Train admins** on the invitation workflow and status indicators
5. **Monitor email metrics** in your provider's dashboard after launch

---

**For Supabase Documentation:**
- [Supabase Custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp)
- [Supabase Email Configuration](https://supabase.com/docs/guides/auth/email-templates)

**For Provider Documentation:**
- [Resend Docs](https://resend.com/docs)
- [SendGrid SMTP Integration](https://sendgrid.com/docs/for-developers/sending-email/integrating-with-the-smtp-api/)
- [Mailgun SMTP](https://documentation.mailgun.com/docs/mailgun/quickstart/sending-via-smtp/)
