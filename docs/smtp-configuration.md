# Email Delivery Configuration for Workforce

## Problem

When an Admin invites an employee by email, the invitation fails with:
> "Email delivery failed. The server cannot send messages. Your administrator should check Auth settings for SMTP configuration and try again."

This occurs because **Supabase's default development email service is not configured for sending to arbitrary employee addresses**. The default service only sends to pre-authorized project team addresses and is intended for development.

## Root Cause

The hosted Supabase project (`ejcfjqxjogcnuwygrmds`) does not have a custom SMTP provider configured. When the invitation workflow attempts to send an email:

1. Admin opens the Invite Employee form
2. Flutter app calls the Edge Function `invite-employee`
3. Edge Function attempts `admin.auth.admin.inviteUserByEmail(invitation_email)`
4. Supabase Auth cannot send the email (no SMTP configured)
5. Auth returns an error
6. Edge Function returns error code `INVITATION_EMAIL_FAILED` (HTTP 502)
7. Flutter displays the delivery error

## Solution: Configure Custom SMTP

You must configure a transactional email provider with Supabase. Choose one of the recommended options below:

### Option 1: Resend (Recommended for startups)

**Provider URL:** https://resend.com

**Steps:**

1. **Create a Resend account** (free tier available)
   - Visit https://resend.com
   - Sign up with your email
   - Verify your email address

2. **Create a sending domain**
   - In Resend dashboard, go to **Domains**
   - Click **Add Domain**
   - Enter your company domain (e.g., `notifications@payroll.yourcompany.com`)
   - Resend will provide DNS records to add to your domain
   - Add the DNS records and verify ownership
   - Once verified, note your domain

3. **Get your API key**
   - In Resend dashboard, go to **API Keys**
   - Click **Create API Key**
   - Choose **Default Server** type
   - Save this key securely (you'll need it for Supabase)

4. **Configure Supabase Auth settings**
   - Go to https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds
   - Navigate to **Authentication → Email Templates**
   - Then go to **Email / SMTP** (in the same menu)
   - Under **SMTP settings**, enter:

     | Field | Value |
     | --- | --- |
     | **SMTP Host** | `smtp.resend.com` |
     | **SMTP Port** | `465` |
     | **SMTP User** | `default` |
     | **SMTP Password** | Your Resend API key from step 3 |
     | **Sender Email** | `noreply@yourdomain.com` (use your verified domain) |
     | **From Name** | `Workforce` or your company name |

5. **Enable TLS/SSL**
   - Ensure **Use TLS** is checked
   - Port should be `465` for SSL

6. **Test the configuration**
   - Click **Test Email** (if available) or proceed to test through the app
   - Send a test invitation to verify email delivery

### Option 2: SendGrid

**Provider URL:** https://sendgrid.com

**Setup:**

1. Create a SendGrid account at https://sendgrid.com
2. Verify a sender domain (required for SendGrid)
3. Generate an API key from Settings → API Keys
4. In Supabase **Email / SMTP settings**, enter:

   | Field | Value |
   | --- | --- |
   | **SMTP Host** | `smtp.sendgrid.net` |
   | **SMTP Port** | `465` |
   | **SMTP User** | `apikey` |
   | **SMTP Password** | Your SendGrid API key |
   | **Sender Email** | `noreply@yourdomain.com` |
   | **From Name** | `Workforce` |

### Option 3: AWS SES (Amazon Simple Email Service)

**Provider URL:** https://aws.amazon.com/ses/

**Setup:**

1. Log in to AWS Console
2. Go to **SES → Email Addresses** and verify your domain
3. Create SMTP credentials from **Account dashboard → SMTP settings**
4. In Supabase **Email / SMTP settings**, enter:

   | Field | Value |
   | --- | --- |
   | **SMTP Host** | `email-smtp.{region}.amazonaws.com` (e.g., `email-smtp.us-east-1.amazonaws.com`) |
   | **SMTP Port** | `465` |
   | **SMTP User** | Your SMTP username from AWS |
   | **SMTP Password** | Your SMTP password from AWS |
   | **Sender Email** | Your verified AWS sender email |
   | **From Name** | `Workforce` |

### Option 4: MailerSend

**Provider URL:** https://www.mailersend.com/

**Setup:**

1. Create account at https://www.mailersend.com
2. Verify your sending domain
3. Go to **Settings → SMTP** and get your credentials
4. In Supabase **Email / SMTP settings**, enter:

   | Field | Value |
   | --- | --- |
   | **SMTP Host** | `smtp.mailersend.net` |
   | **SMTP Port** | `465` |
   | **SMTP User** | Your MailerSend SMTP username |
   | **SMTP Password** | Your MailerSend SMTP password |
   | **Sender Email** | `noreply@yourdomain.com` |
   | **From Name** | `Workforce` |

## Configuration Steps in Supabase Dashboard

Once you have your SMTP credentials from your chosen provider:

1. **Open Supabase Dashboard**
   - Go to https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds

2. **Navigate to Auth Settings**
   - Left sidebar → **Authentication**
   - Click **Email Templates** tab
   - Scroll down to **SMTP Configuration** section

3. **Enter SMTP Details**
   - Fill in all fields as provided by your email provider
   - Enable **Use TLS**
   - Use port `465` (SSL) or `587` (TLS, for compatible providers)

4. **Test Configuration** (if available)
   - Look for a **Test** button or **Send test email** option
   - Send a test email to verify the configuration works

5. **Save**
   - Click **Save** and confirm the settings are applied

## Verification After Configuration

### Test 1: Admin Dashboard Test

1. Open Workforce app as Admin
2. Go to **Employees** → select an employee
3. Click **Invite app access**
4. Enter a test recipient email (one you can check)
5. Select **Employee** role
6. Click **Send invitation**
7. **Expected:** Success message and email arrives within 2 minutes

### Test 2: Check Email Receipt

1. Open the recipient's email inbox
2. Look for an email from `Workforce` (or your configured sender name)
3. Subject should contain "Confirm your account" or similar
4. Click the verification link in the email
5. **Expected:** Link opens the Workforce app and begins password setup

### Test 3: Verify Spam Folder

- Check spam/junk folder if email doesn't arrive in inbox
- Mark the sender domain as "not spam" if needed
- This helps establish sender reputation

### Test 4: Check Supabase Logs

If emails still don't arrive:

1. Go to Supabase Dashboard → **Logs** → **Edge Functions**
2. Look for `invite-employee` function calls
3. Check for error codes:
   - `INVITATION_EMAIL_FAILED` = SMTP delivery failed
   - `INVALID_DELIVERY_STATUS` = Response recording failed
   - Other codes = Invitation creation or Auth issue

## Troubleshooting

### Email still not arriving after SMTP configuration

1. **Check sender domain verification**
   - Most SMTP providers require you to verify a domain
   - Verify that the domain is fully set up with DNS records
   - Wait a few minutes for DNS propagation

2. **Check rate limits**
   - Development/free SMTP tiers have daily/hourly limits
   - Upgrade to a paid plan if needed
   - Different providers have different limits:
     - Resend Free: 100 emails/day
     - SendGrid Free: 100 emails/day
     - AWS SES Trial: 1 email/second
     - MailerSend: Depends on plan

3. **Verify SMTP credentials**
   - Double-check the SMTP host, port, username, and password
   - Ensure TLS/SSL settings match provider requirements
   - Test credentials directly with the provider's SMTP tool if available

4. **Check recipient email address**
   - Ensure the recipient email is spelled correctly
   - Some providers block temporary/disposable email addresses
   - Try with a well-known domain first (gmail.com, company domain)

5. **Review Supabase Auth settings**
   - Confirm **Public signup** is still **DISABLED**
   - Confirm **Email confirmation** is still **REQUIRED**
   - Confirm **Minimum password length** is still **12**
   - These settings prevent registration bypass and should remain enabled

### SMTP Test Shows Success But Emails Don't Arrive

1. **Check spam folder** - provider reputation may need time to build
2. **Check DKIM/SPF/DMARC records** - verify domain setup
3. **Contact email provider support** - they can check delivery logs
4. **Try a different test address** - ensure it's not a list-server block

### "INVITATION_EMAIL_FAILED" Error Still Appears

1. Go back to Supabase **Email / SMTP** settings
2. Verify all fields are filled and saved
3. Click **Test Email** if available
4. Check Supabase logs for specific error messages
5. Contact your email provider support with the error details

## Email Delivery Best Practices

Once SMTP is configured:

1. **Monitor sender reputation**
   - Use provider dashboards to track delivery rates
   - Keep bounce rates low by maintaining accurate email lists
   - Avoid sending to invalid/inactive addresses

2. **Sender domain setup**
   - Set up SPF, DKIM, and DMARC records for your domain
   - This improves deliverability and prevents spoofing
   - Most email providers have guides for this

3. **Test recovery emails**
   - After password invitation succeeds, test **Forgot Password?**
   - Recovery emails use the same SMTP provider
   - Ensure those work too

4. **Monitor invite expiration**
   - Invitations expire after 7 days by default in Supabase
   - If a recipient doesn't activate, Admin can revoke and resend
   - All attempts reuse the same email/role/HR record

5. **Rate limiting considerations**
   - Sending many invitations at once may hit provider limits
   - Space out bulk invitations or use provider's batch APIs
   - Current app sends one invitation per request

## Related Documentation

- [Supabase Auth SMTP Documentation](https://supabase.com/docs/guides/auth/auth-smtp)
- [Supabase Email Templates](https://supabase.com/docs/guides/auth/auth-email-templates)
- [Workforce Android Role Testing](android-role-testing.md) — Employee activation steps after email is received
- [Hosted Deployment](hosted-deployment.md) — Current project configuration
- [PLAN.md](../PLAN.md) — Overall project architecture

## What's Next

After configuring SMTP:

1. ✅ Test email delivery (see Verification section above)
2. ✅ Invite a test Manager and complete their password setup
3. ✅ Invite a test Employee linked to an HR record
4. ✅ Verify both can sign in and access the app
5. ✅ Test password recovery on both accounts
6. Go to [Android Role Testing](android-role-testing.md) for complete end-to-end testing

