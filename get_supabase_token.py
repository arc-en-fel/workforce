#!/usr/bin/env python3
import subprocess
import json
import time
import os

# Supabase local credentials
SUPABASE_URL = "http://127.0.0.1:54321"
SUPABASE_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImV4YW1wbGUiLCJyb2xlIjoiYW5vbiIsImlhdCI6MTYxNTc3NTc5NiwiZXhwIjoyNjI5NzM5Nzk2fQ.v8swpWvQ3K5of_NsVDWps7oTAiWiZH9XO3v18EgVl8"

EMAIL = "admin@test.local"
PASSWORD = "password123"

print("Step 1: Get Supabase auth token")
try:
    # Use curl to authenticate
    cmd = [
        'curl',
        '-X', 'POST',
        f'{SUPABASE_URL}/auth/v1/token?grant_type=password',
        '-H', 'apikey: ' + SUPABASE_KEY,
        '-H', 'Content-Type: application/json',
        '-d', json.dumps({'email': EMAIL, 'password': PASSWORD})
    ]
    
    result = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
    print(f"Response: {result.stdout}")
    print(f"Error: {result.stderr}")
    
    if result.returncode == 0:
        response = json.loads(result.stdout)
        if 'access_token' in response:
            token = response['access_token']
            print(f"✓ Got access token: {token[:20]}...")
            
            # Save to file for use in next step
            with open('d:\\pagar_book_clone\\supabase_token.txt', 'w') as f:
                f.write(token)
            print("✓ Token saved to supabase_token.txt")
        else:
            print(f"✗ No access token in response: {response}")
    else:
        print(f"✗ curl failed with code {result.returncode}")
        
except Exception as e:
    print(f"✗ Error: {e}")

print("\nStep 2: Try alternative - use psql to get user")
try:
    # Connect to local postgres and query users
    env = os.environ.copy()
    env['PGPASSWORD'] = 'postgres'
    
    cmd = [
        'psql',
        '-h', 'localhost',
        '-U', 'postgres',
        '-d', 'postgres',
        '-c', "SELECT id, email FROM auth.users WHERE email = 'admin@test.local';"
    ]
    
    result = subprocess.run(cmd, capture_output=True, text=True, env=env, timeout=10)
    print(result.stdout)
    if result.stderr:
        print(f"stderr: {result.stderr}")
        
except Exception as e:
    print(f"psql not available or error: {e}")
