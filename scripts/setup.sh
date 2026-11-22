#!/bin/bash

# Auth Callback Server Setup Script
# Installs dependencies and generates self-signed certificates for local development

set -e

echo "=== Auth Callback Server Setup ==="
echo ""

# Check Node.js
echo "✓ Checking Node.js..."
NODE_VERSION=$(node --version 2>&1 || echo "not found")
NPM_VERSION=$(npm --version 2>&1 || echo "not found")

if [[ "$NODE_VERSION" == *"v"* ]]; then
    echo "  Node.js: $NODE_VERSION"
    echo "  npm: $NPM_VERSION"
else
    echo "  ERROR: Node.js not found. Please install Node.js 18+ from https://nodejs.org"
    exit 1
fi

echo ""

# Install dependencies
echo "✓ Installing dependencies..."
npm install
echo "  Installed successfully"

echo ""

# Create .env file if it doesn't exist
echo "✓ Checking environment configuration..."
if [ ! -f ".env" ]; then
    echo "  Creating .env from template..."
    cp .env.example .env
    echo "  Created .env - please edit with your Supabase keys"
else
    echo "  .env file already exists"
fi

echo ""

# Generate self-signed certificates
echo "✓ Checking SSL certificates..."

if [ -f "localhost.crt" ] && [ -f "localhost.key" ]; then
    echo "  SSL certificates already exist"
else
    # Check if openssl is available
    if command -v openssl &> /dev/null; then
        echo "  Generating self-signed certificate..."
        openssl req -x509 -newkey rsa:4096 -keyout localhost.key -out localhost.crt -days 365 -nodes -subj "/CN=localhost"
        
        if [ $? -eq 0 ]; then
            echo "  Created localhost.crt and localhost.key"
            echo "  ⚠️  Note: This is a self-signed certificate for development only"
        else
            echo "  WARNING: Could not generate certificates"
            echo "  Server will run on HTTP. For HTTPS, install OpenSSL or create certs manually."
        fi
    else
        echo "  OpenSSL not found - skipping certificate generation"
        echo "  Server will run on HTTP only"
    fi
fi

echo ""

# Summary
echo "=== Setup Complete ==="
echo ""
echo "Next steps:"
echo "  1. Edit .env with your Supabase project URL and anonymous key"
echo "  2. Run: npm start"
echo "  3. Open: https://localhost:3000"
echo ""
echo "Documentation: README.md"
