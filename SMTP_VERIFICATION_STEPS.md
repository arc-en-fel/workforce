# SMTP Verification and Configuration Steps

**Status:** Awaiting user confirmation  
**Project:** PagarBook Flutter App  
**Supabase Project:** ejcfjqxjogcnuwygrmds

---

## What This Document Does

This guide helps you verify whether Gmail SMTP (or another email provider) is already configured in your Supabase project, or walks you through configuring it if needed.

---

## Step 1: Check Current SMTP Configuration

### Via Supabase Dashboard

1. Open your browser to: https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds
2. Click **Authentication** in the left sidebar
3. Click **Email Templates** in the submenu
4. Scroll down to the **Email / SMTP** section

### What You'll See

**If SMTP is configured:**
- SMTP Host field has a value (e.g., `smtp.resend.com` or `smtp.gmail.com`)
- SMTP Port has a value (usually 465 or 587)
- SMTP User is filled in
- SMTP Password shows bullets (credentials are masked)

**If SMTP is NOT configured:**
- All SMTP fields are empty
- No provider name shows

### Document Your Current Status

Before proceeding, note:
- [ ] SMTP Host: ________________
- [ ] SMTP Port: ________________
- [ ] SMTP User: ________________
- [ ] Sender Email: ________________

---

## Option A: If SMTP is Already Configured

### Verify It's Working

1. In the Workforce app, open the Employee list
2. Pick any employee (or create a test one if needed)
3. Click "Invite app access"
4. Enter your personal test email address
5. Select "Employee" role
6. Click "Send invitation"

### Check the Result

- **Success:** App shows "Invitation sent successfully"
- **Failure:** App shows "Email delivery failed" or other error

### If It Works

Great! SMTP is configured and working. Proceed to the end-to-end testing workflow in `WORKFLOW_TEST_EXECUTION.md`.

### If It Fails

Check the error message:
- Does it mention SMTP? ("Email delivery failed. Your administrator must configure a custom SMTP provider")
- Does it mention rate limits?
- Does it mention something else?

Share the exact error message with the development team.

---

## Option B: If SMTP is NOT Configured (Fastest Setup)

### Recommended: Use Resend

Resend is the fastest option for development (10-15 minutes total).

#### B1: Create Resend Account (2 minutes)

1. Go to https://resend.com
2. Click **Sign up**
3. Enter your email and create a password
4. Verify your email via link Resend sends

#### B2: Add a Sending Domain (3 minutes)

1. In Resend dashboard, click **Domains** in the left sidebar
2. Click **Add Domain**
3. Enter a domain you own (or a subdomain like `mail.yourcompany.com`)
   - Or use Resend's suggested managed domain
4. Follow the DNS setup instructions
   - If you own the domain: Add the DNS records to your registrar
   - If using managed domain: Skip DNS, Resend handles it
5. Wait for verification (usually instant for managed domains)

#### B3: Get Your API Key (1 minute)

1. In Resend dashboard, click **API Keys** in the left sidebar
2. Click **Create API Key**
3. Keep settings as default (scope: "Default Server")
4. Click **Create**
5. Copy the API key (starts with `re_`)
6. **Save it safely** - you'll need it in the next step

#### B4: Configure Supabase (5 minutes)

1. Open your browser to: https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds
2. Click **Authentication** → **Email Templates**
3. Scroll to **Email / SMTP** section
4. Fill in the following fields:

```
SMTP Host:     smtp.resend.com
SMTP Port:     465
SMTP User:     default
SMTP Password: [Paste your Resend API key here]
Sender Email:  noreply@[your-domain.com]
From Name:     Workforce
Use TLS:       ✓ (checked)
```

Replace `[your-domain.com]` with:
- Your actual domain if you added one (e.g., `noreply@payroll.company.com`)
- Or Resend's managed domain (you'll see it in the Resend dashboard)

5. Click **Save** button

#### B5: Test Email Delivery (2 minutes)

1. In Workforce app: Go to any employee → "Invite app access"
2. Enter your test email address
3. Select "Employee" role
4. Click "Send invitation"

**Expected:** Success message "Invitation sent successfully"

5. Check your test email inbox (wait 1-2 minutes, check spam folder too)

**Expected:** Email arrives from noreply@[your-domain.com]

---

## Option C: Alternative Providers

If Resend doesn't work or you prefer an alternative:

### SendGrid
- **Host:** `smtp.sendgrid.net`
- **Port:** `465`
- **User:** `apikey`
- **Password:** Your SendGrid API key
- **Setup:** https://sendgrid.com/marketing/sendgrid-free-trial/

### AWS SES
- **Host:** `email-smtp.{region}.amazonaws.com` (replace {region} with your AWS region, e.g., us-east-1)
- **Port:** `465`
- **User:** Your AWS SES SMTP username
- **Password:** Your AWS SES SMTP password
- **Setup:** https://docs.aws.amazon.com/ses/latest/dg/email-authentication-dkim.html

### MailerSend
- **Host:** `smtp.mailersend.net`
- **Port:** `465`
- **User:** Your MailerSend account username
- **Password:** Your MailerSend SMTP password
- **Setup:** https://www.mailersend.com/

For each provider, follow their setup guide to:
1. Create an account
2. Verify a sending domain
3. Get SMTP credentials
4. Copy those credentials into Supabase Auth settings

---

## Troubleshooting

### "Email delivery failed" error

**Possible causes:**
1. SMTP not configured → Follow Option B above
2. Wrong API key → Verify key is correct in Supabase settings
3. Sending domain not verified → Check provider's domain setup
4. Rate limit exceeded → Wait a few minutes and retry
5. Domain reputation issue → Check provider's sending guidelines

**Solution:**
1. Verify Supabase settings have correct SMTP values
2. Test a new API key if you changed providers
3. Check provider's dashboard for logs/errors
4. Try a different test email address

### "Too many delivery attempts" error

**Cause:** Your test email has failed 10 times already.

**Solution:**
1. Try inviting a different test email
2. Or wait 24 hours for rate limit to reset
3. Check SMTP logs in your provider's dashboard for root cause

### Email arrives in Spam folder

**Cause:** Domain reputation or SPF/DKIM records not set up.

**Solution:**
1. In your email provider (Gmail, Outlook), mark as "Not Spam"
2. Configure SPF and DKIM records (provider usually provides these)
3. Add SPF record to your domain's DNS: `v=spf1 include:{provider} ~all`
4. Add DKIM records following your provider's guide
5. Wait 24-48 hours for DNS to propagate

### Email doesn't arrive at all (after 5 minutes)

**Check these:**
1. Is SMTP actually configured? (Verify in Supabase dashboard)
2. Is the test email address correct? (No typos?)
3. Is the email address on provider's blocklist?
4. Check provider's dashboard for delivery logs/errors
5. Check spam folder first

**Next steps:**
1. Share email address (redacted if needed) with development team
2. Share error message from app
3. Request access to provider's delivery logs (usually in provider dashboard)

---

## Next Steps After SMTP Works

Once SMTP is configured and a test invitation sends successfully:

1. **User Testing:** Follow `/docs/android-role-testing.md` for full workflow testing
2. **Verify Email:** Click invitation link to activate account
3. **Test Login:** Sign in with new credentials
4. **Check Dashboard:** Verify role permissions are correct
5. **Run Tests:** Execute `flutter test` to ensure no regressions

---

## Question Checklist

Before reaching out, verify:
- [ ] SMTP is configured in Supabase Auth settings
- [ ] All 4 SMTP fields are filled (Host, Port, User, Password)
- [ ] Sender email matches your provider's verified domain
- [ ] You can see the SMTP values (though password is masked)
- [ ] Test invitation was sent and shows success message
- [ ] You checked your email inbox (including spam folder)
- [ ] You waited at least 2 minutes for delivery
- [ ] You're using the correct test email address

---

## Documentation References

- **Quick Setup:** `/SMTP_QUICK_START.md`
- **Full Provider Comparison:** `/docs/smtp-configuration.md`
- **Role Testing:** `/docs/android-role-testing.md`
- **Diagnosis Report:** `/DIAGNOSIS_AND_FIX_REPORT.md`
- **Test Execution:** `/WORKFLOW_TEST_EXECUTION.md`

---

## Support

**For questions about:**
- SMTP configuration → See `/SMTP_QUICK_START.md` or `/docs/smtp-configuration.md`
- Email providers → Visit provider's support site
- App behavior → Contact development team with error message
- Test procedures → See `/docs/android-role-testing.md`

