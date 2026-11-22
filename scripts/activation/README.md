# Development browser activation

This loopback-only helper lets the intended first Admin open a real Supabase invitation, verify email ownership and choose a password. It does not create memberships, bypass email verification or act as a production web app.

The project must already be configured in ignored `apps/mobile/config/local.json`. Create ignored `.tools/activation-config.json` with the confirmed `email` and `company` strings. Never place passwords or server keys in either file. Then run:

```powershell
node scripts/activation/server.mjs
```

Allow the exact callback `http://127.0.0.1:47821/activation` in Supabase Auth and send the supported Auth invitation with that redirect. Keep the existing mobile callback. Open the email on the same computer running this helper. Visit [the activation page](http://127.0.0.1:47821/activation) to confirm the intended recipient before opening the email link.

The user enters a password directly in the browser. Auth requests go to Supabase over HTTPS; the local server receives no password, access token or refresh token. The page removes the callback fragment immediately, keeps the access token in memory only, and independently verifies the email through Auth before allowing password setup. The server binds only to `127.0.0.1`, checks Host/Origin, and supplies no-store, no-referrer and restrictive CSP headers.

The `/event` endpoint accepts only four fixed progress labels. `/status.json` reports those labels, not credentials. These reports are UI observations, not proof for granting access: the trusted bootstrap independently checks the actual Auth email confirmation and password state in PostgreSQL.

After password setup, execute the correctly filled secure bootstrap only when its prerequisites hold. Exact retries reuse the same company/Admin; conflicting existing records abort. The user can then use **Verify password sign-in** and **Check Admin dashboard** to exercise real Auth login and authorized membership/dashboard RPCs. This checks backend access, not the Flutter Android screen.

When activation and verification finish, stop this server and remove only its exact development callback from the hosted redirect allowlist. If the invitation expires, use the supported Auth resend/recovery process; never generate and consume an Admin link as a substitute for mailbox ownership.

Without custom SMTP, Supabase's default service is for limited development delivery to project-team addresses. An accepted invitation request is not evidence of inbox receipt. Configure custom SMTP if that service cannot deliver; keep confirmation requirements enabled. See [Supabase SMTP documentation](https://supabase.com/docs/guides/auth/auth-smtp).
