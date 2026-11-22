#!/usr/bin/env node

/**
 * Supabase Auth Callback Server
 * 
 * Handles Supabase email-based authentication flow:
 * 1. Email client opens verification link
 * 2. Browser navigates to callback endpoint
 * 3. This server renders password setup form
 * 4. User submits password
 * 5. Server exchanges code for session
 * 6. Optionally redirects to mobile app
 * 
 * For development/testing: Use on localhost:3000
 * For production: Deploy to HTTPS domain
 */

import express from 'express';
import cors from 'cors';
import bodyParser from 'body-parser';
import { createClient } from '@supabase/supabase-js';
import https from 'https';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

// Environment setup
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = process.env.PORT || 3000;
const SUPABASE_URL = process.env.SUPABASE_URL;
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY;
const SUPABASE_JWT_SECRET = process.env.SUPABASE_JWT_SECRET || '';
const APP_DEEP_LINK = process.env.APP_DEEP_LINK || 'com.example.workforce://auth/callback';
const HTTPS_CERT = process.env.HTTPS_CERT_PATH || path.join(__dirname, 'localhost.crt');
const HTTPS_KEY = process.env.HTTPS_KEY_PATH || path.join(__dirname, 'localhost.key');

// Validation
if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
  console.error('ERROR: Missing required environment variables:');
  console.error('  SUPABASE_URL - Your Supabase project URL');
  console.error('  SUPABASE_ANON_KEY - Your Supabase anonymous key');
  console.error('\nSet these environment variables or create a .env file.');
  process.exit(1);
}

// Initialize Supabase client
const supabase = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
  auth: {
    autoRefreshToken: false,
    persistSession: false,
  },
});

// Express app setup
const app = express();

// Middleware
app.use(cors());
app.use(bodyParser.urlencoded({ extended: false }));
app.use(bodyParser.json());

// Logging middleware
app.use((req, res, next) => {
  const timestamp = new Date().toISOString();
  console.log(`[${timestamp}] ${req.method} ${req.path}`);
  next();
});

/**
 * GET /auth/callback
 * 
 * Handles Supabase verification callback.
 * Displays password setup form.
 */
app.get('/auth/callback', async (req, res) => {
  try {
    const { code, type, error, error_description } = req.query;

    // Handle errors from Supabase
    if (error) {
      console.error(`Auth error: ${error}`, error_description);
      return res.status(400).send(renderErrorPage(
        'Authentication Error',
        error_description || 'An error occurred during authentication.',
        'The invitation link may have expired or is invalid. Contact your administrator to request a new invitation.'
      ));
    }

    // Validate required parameters
    if (!code || !type) {
      console.error('Missing code or type parameter');
      return res.status(400).send(renderErrorPage(
        'Invalid Request',
        'Missing authentication parameters.',
        'The invitation link is incomplete. Please request a new invitation from your administrator.'
      ));
    }

    // Only handle email confirmation type
    if (type !== 'email_confirmation' && type !== 'recovery' && type !== 'invite') {
      console.error(`Unexpected auth type: ${type}`);
      return res.status(400).send(renderErrorPage(
        'Invalid Request',
        `Unknown authentication type: ${type}`,
        'Contact your administrator for a new invitation.'
      ));
    }

    // Render password setup form
    const html = renderPasswordSetupForm(code, type);
    res.header('Content-Type', 'text/html; charset=utf-8');
    res.send(html);

  } catch (error) {
    console.error('Error in /auth/callback:', error);
    res.status(500).send(renderErrorPage(
      'Server Error',
      'An unexpected error occurred.',
      'Please try again or contact your administrator.'
    ));
  }
});

/**
 * POST /auth/callback
 * 
 * Processes password submission.
 * Exchanges verification code for authenticated session.
 */
app.post('/auth/callback', async (req, res) => {
  try {
    const { code, password, password_confirm, type } = req.body;

    // Validation
    if (!code || !password || !type) {
      return res.status(400).json({
        error: 'Missing required fields',
        details: 'code, password, and type are required'
      });
    }

    if (password !== password_confirm) {
      return res.status(400).json({
        error: 'Passwords do not match',
        details: 'Password and confirmation must be identical'
      });
    }

    if (password.length < 12) {
      return res.status(400).json({
        error: 'Password too short',
        details: 'Password must be at least 12 characters'
      });
    }

    // Verify the code and set password
    // Note: This flow depends on Supabase's email link handling
    // The code is embedded in the verification link by Supabase Auth
    // We exchange it for a session using verifyOtp
    console.log(`Processing ${type} verification for code: ${code.substring(0, 10)}...`);

    try {
      // Exchange verification code for session
      const { data, error } = await supabase.auth.verifyOtp({
        token_hash: code,
        type: type === 'invite' ? 'signup' : type,
      });

      if (error) {
        console.error(`Verification failed: ${error.message}`);
        return res.status(400).json({
          error: 'Verification failed',
          details: error.message || 'The code is invalid or has expired'
        });
      }

      if (!data.user) {
        console.error('No user returned after verification');
        return res.status(400).json({
          error: 'Verification failed',
          details: 'Could not verify user identity'
        });
      }

      // Update password
      const { error: updateError } = await supabase.auth.updateUser({
        password: password
      });

      if (updateError) {
        console.error(`Password update failed: ${updateError.message}`);
        return res.status(400).json({
          error: 'Failed to set password',
          details: updateError.message
        });
      }

      console.log(`✓ User verified and password set: ${data.user.email}`);

      // Success response - show completion page with options
      const successHtml = renderSuccessPage(data.user.email);
      res.header('Content-Type', 'text/html; charset=utf-8');
      res.send(successHtml);

    } catch (verifyError) {
      console.error('Verification process error:', verifyError);
      return res.status(500).json({
        error: 'Verification error',
        details: 'An error occurred during verification. Please try again or contact support.'
      });
    }

  } catch (error) {
    console.error('Error in POST /auth/callback:', error);
    res.status(500).json({
      error: 'Server error',
      details: 'An unexpected error occurred'
    });
  }
});

/**
 * Health check endpoint
 */
app.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    timestamp: new Date().toISOString(),
    supabase: SUPABASE_URL,
  });
});

/**
 * Root endpoint
 */
app.get('/', (req, res) => {
  res.send(`
    <!DOCTYPE html>
    <html>
    <head>
      <title>Workforce Auth Callback</title>
      <style>
        body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; margin: 20px; }
        h1 { color: #333; }
        p { color: #666; line-height: 1.6; }
        code { background: #f0f0f0; padding: 2px 6px; border-radius: 3px; }
      </style>
    </head>
    <body>
      <h1>Workforce Auth Callback Server</h1>
      <p>This server handles email-based authentication for the Workforce app.</p>
      <p><strong>Status:</strong> ✓ Running</p>
      <p><strong>Health Check:</strong> <code>/health</code></p>
      <p><strong>Environment:</strong> ${process.env.NODE_ENV || 'development'}</p>
    </body>
    </html>
  `);
});

/**
 * 404 handler
 */
app.use((req, res) => {
  res.status(404).json({ error: 'Not found' });
});

/**
 * Error handler
 */
app.use((err, req, res, next) => {
  console.error('Express error:', err);
  res.status(500).json({
    error: 'Server error',
    message: err.message
  });
});

/**
 * HTML Templates
 */

function renderPasswordSetupForm(code, type) {
  return `
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>Create Your Password - Workforce</title>
      <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
          font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
          background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
          min-height: 100vh;
          display: flex;
          align-items: center;
          justify-content: center;
          padding: 20px;
        }
        .container {
          background: white;
          border-radius: 8px;
          box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
          width: 100%;
          max-width: 400px;
          padding: 40px;
        }
        .logo {
          text-align: center;
          margin-bottom: 30px;
        }
        .logo-text {
          font-size: 24px;
          font-weight: 700;
          color: #333;
        }
        h1 {
          font-size: 28px;
          font-weight: 700;
          color: #333;
          margin-bottom: 8px;
        }
        .subtitle {
          font-size: 14px;
          color: #666;
          margin-bottom: 30px;
        }
        .form-group {
          margin-bottom: 20px;
        }
        label {
          display: block;
          font-size: 14px;
          font-weight: 600;
          color: #333;
          margin-bottom: 8px;
        }
        input {
          width: 100%;
          padding: 12px;
          border: 1px solid #ddd;
          border-radius: 6px;
          font-size: 14px;
          transition: border-color 0.2s;
        }
        input:focus {
          outline: none;
          border-color: #667eea;
          box-shadow: 0 0 0 3px rgba(102, 126, 234, 0.1);
        }
        .password-hint {
          font-size: 12px;
          color: #999;
          margin-top: 6px;
        }
        .error {
          display: none;
          background: #fee;
          border: 1px solid #fcc;
          border-radius: 6px;
          padding: 12px;
          margin-bottom: 20px;
          font-size: 14px;
          color: #c33;
        }
        .error.show {
          display: block;
        }
        button {
          width: 100%;
          padding: 12px;
          background: #667eea;
          color: white;
          border: none;
          border-radius: 6px;
          font-size: 16px;
          font-weight: 600;
          cursor: pointer;
          transition: background 0.2s;
        }
        button:hover {
          background: #5568d3;
        }
        button:disabled {
          background: #ccc;
          cursor: not-allowed;
        }
        button.loading {
          opacity: 0.7;
        }
        .loading-spinner {
          display: inline-block;
          width: 16px;
          height: 16px;
          border: 2px solid #f3f3f3;
          border-top: 2px solid #667eea;
          border-radius: 50%;
          animation: spin 1s linear infinite;
          margin-right: 8px;
          vertical-align: middle;
        }
        @keyframes spin {
          0% { transform: rotate(0deg); }
          100% { transform: rotate(360deg); }
        }
        .info {
          background: #f0f4ff;
          border: 1px solid #d0deff;
          border-radius: 6px;
          padding: 12px;
          margin-bottom: 20px;
          font-size: 13px;
          color: #333;
          line-height: 1.5;
        }
      </style>
    </head>
    <body>
      <div class="container">
        <div class="logo">
          <div class="logo-text">⚙️ Workforce</div>
        </div>
        <h1>Create Your Password</h1>
        <p class="subtitle">Set up a secure password for your account</p>
        
        <div class="info">
          Password must be at least 12 characters. Use a mix of uppercase, lowercase, numbers, and symbols for better security.
        </div>

        <div class="error" id="error-message"></div>

        <form id="password-form" onsubmit="handleSubmit(event)">
          <div class="form-group">
            <label for="password">Password</label>
            <input 
              type="password" 
              id="password" 
              name="password" 
              placeholder="Enter password (12+ characters)"
              required
              minlength="12"
            >
            <div class="password-hint">Minimum 12 characters</div>
          </div>

          <div class="form-group">
            <label for="password_confirm">Confirm Password</label>
            <input 
              type="password" 
              id="password_confirm" 
              name="password_confirm" 
              placeholder="Re-enter password"
              required
              minlength="12"
            >
            <div class="password-hint">Must match password above</div>
          </div>

          <button type="submit" id="submit-btn">
            Create Account & Sign In
          </button>
        </form>
      </div>

      <script>
        const form = document.getElementById('password-form');
        const errorDiv = document.getElementById('error-message');
        const submitBtn = document.getElementById('submit-btn');
        const code = '${code}';
        const type = '${type}';

        function showError(message) {
          errorDiv.textContent = message;
          errorDiv.classList.add('show');
          submitBtn.disabled = false;
          submitBtn.classList.remove('loading');
        }

        function clearError() {
          errorDiv.textContent = '';
          errorDiv.classList.remove('show');
        }

        async function handleSubmit(event) {
          event.preventDefault();
          clearError();

          const password = document.getElementById('password').value;
          const passwordConfirm = document.getElementById('password_confirm').value;

          // Client-side validation
          if (password.length < 12) {
            showError('Password must be at least 12 characters');
            return;
          }

          if (password !== passwordConfirm) {
            showError('Passwords do not match');
            return;
          }

          // Submit to server
          submitBtn.disabled = true;
          submitBtn.classList.add('loading');
          submitBtn.innerHTML = '<span class="loading-spinner"></span>Creating account...';

          try {
            const response = await fetch('/auth/callback', {
              method: 'POST',
              headers: {
                'Content-Type': 'application/json',
              },
              body: JSON.stringify({
                code,
                type,
                password,
                password_confirm: passwordConfirm,
              }),
            });

            const data = await response.json();

            if (!response.ok) {
              showError(data.details || data.error || 'An error occurred');
              return;
            }

            // Success - show success page
            // The server will return HTML for success page
            window.location.href = window.location.href;

          } catch (error) {
            console.error('Error:', error);
            showError('Network error. Please check your connection and try again.');
          }
        }

        // Focus first input
        document.getElementById('password').focus();
      </script>
    </body>
    </html>
  `;
}

function renderSuccessPage(email) {
  return `
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>Account Created - Workforce</title>
      <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
          font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
          background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
          min-height: 100vh;
          display: flex;
          align-items: center;
          justify-content: center;
          padding: 20px;
        }
        .container {
          background: white;
          border-radius: 8px;
          box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
          width: 100%;
          max-width: 400px;
          padding: 40px;
          text-align: center;
        }
        .success-icon {
          font-size: 64px;
          margin-bottom: 20px;
          animation: bounce 0.6s ease-in-out;
        }
        @keyframes bounce {
          0%, 100% { transform: scale(1); }
          50% { transform: scale(1.1); }
        }
        h1 {
          font-size: 28px;
          font-weight: 700;
          color: #333;
          margin-bottom: 8px;
        }
        .subtitle {
          font-size: 14px;
          color: #666;
          margin-bottom: 24px;
        }
        .email-display {
          background: #f0f4ff;
          border: 1px solid #d0deff;
          border-radius: 6px;
          padding: 12px;
          margin-bottom: 24px;
          font-size: 14px;
          color: #333;
          word-break: break-all;
        }
        .info-box {
          background: #f9f9f9;
          border: 1px solid #eee;
          border-radius: 6px;
          padding: 16px;
          margin-bottom: 24px;
          text-align: left;
          font-size: 13px;
          line-height: 1.6;
          color: #666;
        }
        .info-box strong {
          color: #333;
        }
        .next-steps {
          list-style: none;
          padding: 0;
        }
        .next-steps li {
          padding: 8px 0;
          border-bottom: 1px solid #eee;
        }
        .next-steps li:last-child {
          border-bottom: none;
        }
        .next-steps li:before {
          content: "✓ ";
          color: #667eea;
          font-weight: 700;
          margin-right: 8px;
        }
        .button-group {
          display: flex;
          gap: 12px;
          margin-top: 24px;
        }
        a, button {
          flex: 1;
          padding: 12px;
          border-radius: 6px;
          border: none;
          font-size: 14px;
          font-weight: 600;
          cursor: pointer;
          text-decoration: none;
          transition: all 0.2s;
          display: inline-block;
        }
        .btn-primary {
          background: #667eea;
          color: white;
        }
        .btn-primary:hover {
          background: #5568d3;
        }
        .btn-secondary {
          background: #f0f0f0;
          color: #333;
        }
        .btn-secondary:hover {
          background: #e0e0e0;
        }
        .note {
          font-size: 12px;
          color: #999;
          margin-top: 16px;
        }
      </style>
    </head>
    <body>
      <div class="container">
        <div class="success-icon">✓</div>
        <h1>Welcome!</h1>
        <p class="subtitle">Your account has been created successfully</p>
        
        <div class="email-display">
          <strong>Account:</strong> ${escapeHtml(email)}
        </div>

        <div class="info-box">
          <strong>Your account is ready to use!</strong>
          <p style="margin-top: 8px;">You can now sign in to the Workforce app with your email and password on any device.</p>
        </div>

        <div class="info-box">
          <strong>What's next?</strong>
          <ul class="next-steps">
            <li>Open the Workforce app on your phone</li>
            <li>Sign in with your email and password</li>
            <li>Access your company workspace</li>
          </ul>
        </div>

        <div class="button-group">
          <button class="btn-secondary" onclick="window.close()">
            Close This Window
          </button>
        </div>

        <p class="note">
          If the app doesn't open automatically, you can manually sign in on your device.
        </p>
      </div>
    </body>
    </html>
  `;
}

function renderErrorPage(title, message, details) {
  return `
    <!DOCTYPE html>
    <html lang="en">
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>${escapeHtml(title)} - Workforce</title>
      <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
          font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
          background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
          min-height: 100vh;
          display: flex;
          align-items: center;
          justify-content: center;
          padding: 20px;
        }
        .container {
          background: white;
          border-radius: 8px;
          box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);
          width: 100%;
          max-width: 400px;
          padding: 40px;
          text-align: center;
        }
        .error-icon {
          font-size: 64px;
          margin-bottom: 20px;
        }
        h1 {
          font-size: 24px;
          font-weight: 700;
          color: #c33;
          margin-bottom: 12px;
        }
        p {
          font-size: 14px;
          color: #666;
          line-height: 1.6;
          margin-bottom: 12px;
        }
        .details {
          background: #fee;
          border: 1px solid #fcc;
          border-radius: 6px;
          padding: 12px;
          font-size: 13px;
          color: #c33;
          margin-top: 20px;
        }
        button {
          margin-top: 24px;
          padding: 12px 24px;
          background: #667eea;
          color: white;
          border: none;
          border-radius: 6px;
          font-size: 14px;
          font-weight: 600;
          cursor: pointer;
        }
        button:hover {
          background: #5568d3;
        }
      </style>
    </head>
    <body>
      <div class="container">
        <div class="error-icon">⚠️</div>
        <h1>${escapeHtml(title)}</h1>
        <p>${escapeHtml(message)}</p>
        ${details ? `<div class="details">${escapeHtml(details)}</div>` : ''}
        <button onclick="window.close()">Close</button>
      </div>
    </body>
    </html>
  `;
}

function escapeHtml(text) {
  if (!text) return '';
  return text
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#039;');
}

/**
 * Server startup
 */

// Check for self-signed certificates (for local development)
function startServer() {
  const isLocalhost = ['localhost', '127.0.0.1', '::1'].includes(process.env.HOST || 'localhost');
  
  if (isLocalhost && fs.existsSync(HTTPS_CERT) && fs.existsSync(HTTPS_KEY)) {
    // HTTPS with self-signed certificate
    const options = {
      cert: fs.readFileSync(HTTPS_CERT),
      key: fs.readFileSync(HTTPS_KEY),
    };
    https.createServer(options, app).listen(PORT, () => {
      console.log(`\n✓ Auth Callback Server running on https://localhost:${PORT}`);
      console.log(`  Password setup form: https://localhost:${PORT}/auth/callback`);
      console.log(`  Health check: https://localhost:${PORT}/health\n`);
    });
  } else {
    // HTTP (for Docker/production or no certs)
    app.listen(PORT, () => {
      console.log(`\n✓ Auth Callback Server running on http://localhost:${PORT}`);
      console.log(`  Password setup form: http://localhost:${PORT}/auth/callback`);
      console.log(`  Health check: http://localhost:${PORT}/health\n`);
    });
  }
}

startServer();

// Graceful shutdown
process.on('SIGTERM', () => {
  console.log('\nShutting down gracefully...');
  process.exit(0);
});

process.on('SIGINT', () => {
  console.log('\nShutting down gracefully...');
  process.exit(0);
});
