# Auth Callback Server Setup Script
# Installs dependencies and generates self-signed certificates for local development

Write-Host "=== Auth Callback Server Setup ===" -ForegroundColor Green
Write-Host ""

# Check Node.js
Write-Host "✓ Checking Node.js..." -ForegroundColor Cyan
$nodeVersion = node --version 2>&1
$npmVersion = npm --version 2>&1

if ($nodeVersion -match "v") {
    Write-Host "  Node.js: $nodeVersion" -ForegroundColor Green
    Write-Host "  npm: $npmVersion" -ForegroundColor Green
} else {
    Write-Host "  ERROR: Node.js not found. Please install Node.js 18+ from https://nodejs.org" -ForegroundColor Red
    exit 1
}

Write-Host ""

# Install dependencies
Write-Host "✓ Installing dependencies..." -ForegroundColor Cyan
npm install
if ($LASTEXITCODE -ne 0) {
    Write-Host "  ERROR: npm install failed" -ForegroundColor Red
    exit 1
}
Write-Host "  Installed successfully" -ForegroundColor Green

Write-Host ""

# Create .env file if it doesn't exist
Write-Host "✓ Checking environment configuration..." -ForegroundColor Cyan
if (-not (Test-Path ".env")) {
    Write-Host "  Creating .env from template..." -ForegroundColor Yellow
    Copy-Item ".env.example" ".env"
    Write-Host "  Created .env - please edit with your Supabase keys" -ForegroundColor Green
} else {
    Write-Host "  .env file already exists" -ForegroundColor Green
}

Write-Host ""

# Generate self-signed certificates (if openssl available)
Write-Host "✓ Checking SSL certificates..." -ForegroundColor Cyan

if (Test-Path "localhost.crt" -and Test-Path "localhost.key") {
    Write-Host "  SSL certificates already exist" -ForegroundColor Green
} else {
    # Check if openssl is available
    $opensslVersion = openssl version 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  Generating self-signed certificate..." -ForegroundColor Yellow
        openssl req -x509 -newkey rsa:4096 -keyout localhost.key -out localhost.crt -days 365 -nodes -subj "/CN=localhost"
        
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  Created localhost.crt and localhost.key" -ForegroundColor Green
            Write-Host "  ⚠️  Note: This is a self-signed certificate for development only" -ForegroundColor Yellow
        } else {
            Write-Host "  WARNING: Could not generate certificates" -ForegroundColor Yellow
            Write-Host "  Server will run on HTTP. For HTTPS, install OpenSSL or create certs manually." -ForegroundColor Yellow
        }
    } else {
        Write-Host "  OpenSSL not found - skipping certificate generation" -ForegroundColor Yellow
        Write-Host "  Server will run on HTTP only" -ForegroundColor Yellow
    }
}

Write-Host ""

# Summary
Write-Host "=== Setup Complete ===" -ForegroundColor Green
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "  1. Edit .env with your Supabase project URL and anonymous key" -ForegroundColor White
Write-Host "  2. Run: npm start" -ForegroundColor White
Write-Host "  3. Open: https://localhost:3000" -ForegroundColor White
Write-Host ""
Write-Host "Documentation: README.md" -ForegroundColor Cyan
