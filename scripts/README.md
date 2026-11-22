# Auth Callback Server

This server handles Supabase email-based authentication for the Workforce app. When employees click invitation links in their email, this server provides the password setup form and completes the authentication flow.

## Overview

The auth callback server bridges the gap between email-based authentication and mobile deep links:

1. **Email Invitation Link** → Opens in browser
2. **Browser Request** → `https://your-domain.com/auth/callback?code=...&type=...`
3. **This Server** → Renders password setup form
4. **User Sets Password** → Server verifies and completes signup
5. **Mobile App** → User can now sign in

## Quick Start

### Step 1: Install Dependencies

```bash
cd scripts
npm install
```

### Step 2: Get Supabase Keys

1. Go to [Supabase Dashboard](https://app.supabase.com)
2. Select your project: `ejcfjqxjogcnuwygrmds`
3. Navigate to: **Settings** → **API**
4. Copy:
   - **Project URL** (Supabase URL)
   - **Public/Anonymous Key** (Supabase Anon Key)

### Step 3: Create Environment File

Copy `.env.example` to `.env`:

```bash
cp .env.example .env
```

Edit `.env` and add your Supabase keys:

```env
SUPABASE_URL=https://ejcfjqxjogcnuwygrmds.supabase.co
SUPABASE_ANON_KEY=your-key-here
PORT=3000
```

### Step 4: Start the Server

```bash
npm start
```

Or use watch mode for development:

```bash
npm run dev
```

### Step 5: Verify It's Running

Open in browser: https://localhost:3000

You should see a welcome message. If you get SSL errors, that's normal for self-signed certificates.

---

## Local Testing

### Update Supabase Local Config

Edit `supabase/config.toml`:

```toml
[auth]
site_url = "https://localhost:3000/auth/callback"
```

### Restart Supabase

```bash
supabase stop
supabase start
```

### Test the Flow

1. **Send Invitation**
   - Open Workforce app as Admin
   - Go to Employees → Select employee → Invite
   - Enter test email
   - Click Send

2. **Click Email Link**
   - Open your test email inbox
   - Click the invitation link
   - Should open password setup form

3. **Set Password**
   - Enter password (12+ characters)
   - Confirm password
   - Click "Create Account"

4. **Sign In**
   - Open Workforce app
   - Sign in with test email and password
   - Should see Employee dashboard

---

## Production Deployment

### Prerequisites

- Custom domain (e.g., `auth.company.com`)
- SSL certificate
- Node.js hosting (AWS, Heroku, VPS, etc.)

### Setup Steps

1. **Clone repository** to your server
2. **Install Node.js** (v18+)
3. **Copy `.env.example` to `.env`**
4. **Update environment variables:**
   ```bash
   SUPABASE_URL=https://ejcfjqxjogcnuwygrmds.supabase.co
   SUPABASE_ANON_KEY=your-production-key
   PORT=443  # Or use proxy
   HOST=0.0.0.0
   NODE_ENV=production
   ```
5. **Install dependencies:**
   ```bash
   npm install --production
   ```
6. **Start server:**
   ```bash
   npm start
   ```

### Update Supabase Auth

1. Go to Supabase Dashboard
2. Select your project
3. Navigate to: **Authentication** → **URL Configuration**
4. Update **Site URL**:
   - From: `com.example.workforce://auth/callback`
   - To: `https://auth.company.com/auth/callback`
5. Update **Redirect URLs**:
   - Add: `https://auth.company.com/auth/callback`

### SSL Certificate

For production, use a valid certificate:

```bash
# Using Let's Encrypt with Certbot
certbot certonly --standalone -d auth.company.com
```

Set in environment:

```env
HTTPS_CERT_PATH=/etc/letsencrypt/live/auth.company.com/fullchain.pem
HTTPS_KEY_PATH=/etc/letsencrypt/live/auth.company.com/privkey.pem
```

### Using Reverse Proxy

Most hosting platforms use a reverse proxy (nginx, Apache) for HTTPS. In that case:

```env
PORT=3000
# HTTPS handled by reverse proxy, not this server
```

---

## Docker Deployment

Create `Dockerfile`:

```dockerfile
FROM node:24-alpine

WORKDIR /app
COPY scripts/package*.json ./
RUN npm install --production

COPY scripts/*.js ./
COPY scripts/.env .

EXPOSE 3000
CMD ["node", "auth-callback-server.js"]
```

Build and run:

```bash
docker build -t workforce-auth-callback .
docker run -p 3000:3000 \
  -e SUPABASE_URL=https://... \
  -e SUPABASE_ANON_KEY=... \
  workforce-auth-callback
```

---

## API Reference

### GET `/auth/callback`

**Parameters:**
- `code` (required): Verification token from Supabase
- `type` (required): `email_confirmation`, `recovery`, or `invite`
- `error` (optional): Error code if verification failed
- `error_description` (optional): Error message

**Response:**
- HTML form for password setup (on success)
- Error page with message (on failure)

### POST `/auth/callback`

**Body:**
```json
{
  "code": "verification_token",
  "type": "email_confirmation",
  "password": "user_password",
  "password_confirm": "user_password"
}
```

**Response:**
```json
{
  "success": true,
  "message": "Account created successfully"
}
```

Or error:

```json
{
  "error": "Passwords do not match",
  "details": "Both passwords must be identical"
}
```

### GET `/health`

**Response:**
```json
{
  "status": "ok",
  "timestamp": "2024-01-01T00:00:00.000Z",
  "supabase": "https://..."
}
```

### GET `/`

Returns welcome HTML page confirming server is running.

---

## Troubleshooting

### Problem: "Cannot find module 'express'"

**Solution:** Run `npm install` in the scripts directory

```bash
cd scripts
npm install
```

### Problem: "SUPABASE_URL or SUPABASE_ANON_KEY missing"

**Solution:** Create `.env` file with required keys

```bash
cp .env.example .env
# Edit .env with your actual keys
```

### Problem: "SSL: CERTIFICATE_VERIFY_FAILED"

**Normal for localhost.** This is because we're using a self-signed certificate for development. Accept the certificate in your browser.

### Problem: "Connection refused on localhost:3000"

**Solution:** Make sure server is running:

```bash
npm start
# Check for error messages
```

### Problem: Password form displays but submission fails

**Check logs:**
1. Server console should show error
2. Look for Supabase connection issues
3. Verify `SUPABASE_ANON_KEY` is correct
4. Check browser console for JavaScript errors

### Problem: Redirect back to app doesn't work

**Note:** Browsers cannot automatically open custom URI schemes. After password setup:
- Users must manually open the Workforce app
- Or use the "Close Window" button
- The app can be called via: `com.example.workforce://auth/callback?code=...`

---

## Development

### Project Structure

```
scripts/
├── package.json              # Dependencies and scripts
├── .env.example              # Example environment variables
├── auth-callback-server.js   # Main server file
└── README.md                 # This file
```

### Key Dependencies

- **express**: Web framework
- **cors**: Cross-origin resource sharing
- **body-parser**: JSON/form parsing
- **@supabase/supabase-js**: Supabase client library

### Making Changes

1. Edit `auth-callback-server.js`
2. Restart server: `npm run dev` (with auto-reload)
3. Test in browser
4. Check error logs

### HTML Templates

Password setup and success pages are generated as HTML strings in:
- `renderPasswordSetupForm()` — Password form
- `renderSuccessPage()` — Success message
- `renderErrorPage()` — Error display

Modify these functions to change appearance or behavior.

---

## Security Considerations

1. **HTTPS Required**: Always use HTTPS in production
2. **Environment Variables**: Never commit `.env` file
3. **Password Validation**: Enforced 12-character minimum (configurable)
4. **CORS**: Configured for same-origin (adjust if needed)
5. **Error Messages**: Avoid leaking sensitive information
6. **Rate Limiting**: Consider adding in production
7. **Logging**: Sensitive data (passwords, tokens) never logged

---

## Monitoring

### Logs

The server logs all requests:

```
[2024-01-01T00:00:00.000Z] GET /health
[2024-01-01T00:00:00.001Z] POST /auth/callback
[2024-01-01T00:00:00.100Z] ✓ User verified and password set: user@example.com
```

### Health Check

Monitor server health:

```bash
curl https://localhost:3000/health
```

Or use external monitoring service to call `/health` periodically.

---

## Next Steps

1. **Local Testing** (Right Now)
   - Set up `.env` with your keys
   - Run `npm start`
   - Test invitation flow locally

2. **Production Deployment** (When Ready)
   - Choose hosting platform
   - Set up custom domain
   - Configure SSL certificate
   - Deploy server
   - Update Supabase Auth settings

3. **Advanced** (Later)
   - Add rate limiting
   - Add analytics
   - Customize HTML templates
   - Add email notifications
   - Support additional auth types

---

## Support

For issues:

1. Check **Troubleshooting** section above
2. Review server logs (in console)
3. Check browser console (F12) for JavaScript errors
4. Verify `.env` file has correct Supabase credentials
5. Ensure Supabase project is accessible

---

## Related Documentation

- [INVESTIGATION_REPORT_INVITATION_TIMEOUT.md](../INVESTIGATION_REPORT_INVITATION_TIMEOUT.md) — Technical details on why this server is needed
- [IMPLEMENTATION_PLAN_INVITATION_FIX.md](../IMPLEMENTATION_PLAN_INVITATION_FIX.md) — Implementation phases and timeline
- [docs/backend.md](../docs/backend.md) — Backend setup guide

