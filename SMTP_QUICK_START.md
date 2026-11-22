# Quick Start: Configure SMTP for Email Invitations

**Problem:** Employee invitations don't send emails.  
**Solution:** Configure SMTP in Supabase (takes 10-15 minutes).

## The Fastest Path: Resend

### 1. Create Resend Account (2 min)
- Go to https://resend.com
- Click **Sign up** and verify your email

### 2. Add a Sending Domain (3 min)
- In Resend dashboard, click **Domains**
- Click **Add Domain**
- Enter your domain (e.g., `payroll.yourcompany.com` or use a free subdomain)
- Add the DNS records provided to your domain registrar
- Wait for verification (usually instant)
- Copy your domain name for next step

### 3. Get API Key (1 min)
- Go to **API Keys** in Resend dashboard
- Click **Create API Key**
- Select **Default Server**
- Copy the key (starts with `re_`)

### 4. Configure Supabase (5 min)

Open this link:  
https://supabase.com/dashboard/project/ejcfjqxjogcnuwygrmds

Navigate:
1. Left sidebar → **Authentication**
2. Click **Email Templates**
3. Scroll down to **Email / SMTP** section

Fill in these fields:

| Field | Value |
| --- | --- |
| SMTP Host | `smtp.resend.com` |
| SMTP Port | `465` |
| SMTP User | `default` |
| SMTP Password | Your API key from step 3 |
| Sender Email | `noreply@yourdomain.com` (replace with your domain) |
| From Name | `Workforce` |
| Use TLS | ✓ (checked) |

Click **Save**.

### 5. Test It (2 min)

Open Workforce app:
1. Go to **Employees** → pick any employee
2. Click **Invite app access**
3. Enter your own test email
4. Select **Employee** role
5. Click **Send invitation**
6. Check your inbox (may take 1-2 min)
7. **Done!** ✅

## What If It Doesn't Work?

### Email not arriving?

1. **Check spam folder** - mark sender as not spam
2. **Wait 2 minutes** - email can be delayed
3. **Try a different email** - some services block invitations
4. **Check domain setup** - ensure DNS records are added

### Still stuck?

1. Go back to Supabase Email/SMTP settings
2. Verify all fields are filled correctly
3. Contact Resend support (resend.com/support)
4. Share error details from Supabase Logs → Edge Functions

## Alternative Providers

If Resend doesn't work, try SendGrid:

- **Host:** `smtp.sendgrid.net`
- **Port:** `465`
- **User:** `apikey`
- **Password:** Your SendGrid API key
- Setup guide: https://app.sendgrid.com/guide/integrate

## Next Steps

After email works:
1. Invite your test Manager
2. Complete their password setup via email
3. Invite an Employee linked to an HR record
4. Test both can log in

See `/docs/android-role-testing.md` for complete testing steps.

