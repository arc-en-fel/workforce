import subprocess
import time
import sys

def adb_input_text(text):
    """Input text character by character using adb"""
    # First clear the field
    subprocess.run(['adb', 'shell', 'input', 'keyevent', '229'], check=False)  # Select All
    time.sleep(0.3)
    subprocess.run(['adb', 'shell', 'input', 'keyevent', '67'], check=False)   # Delete
    time.sleep(0.3)
    
    # Now type the text using shell
    for char in text:
        if char == '@':
            subprocess.run(['adb', 'shell', 'input', 'text', '@'], check=False)
        elif char == '.':
            subprocess.run(['adb', 'shell', 'input', 'text', '.'], check=False)
        elif char == '-':
            subprocess.run(['adb', 'shell', 'input', 'text', '-'], check=False)
        else:
            subprocess.run(['adb', 'shell', 'input', 'text', char], check=False)
        time.sleep(0.05)

def adb_tap(x, y):
    """Tap at coordinates"""
    subprocess.run(['adb', 'shell', 'input', 'tap', str(x), str(y)], check=False)
    time.sleep(0.5)

def adb_press_key(keycode):
    """Press a key"""
    subprocess.run(['adb', 'shell', 'input', 'keyevent', str(keycode)], check=False)
    time.sleep(0.3)

# Login with employee credentials
print("Logging in as employee...")

# Tap email field
adb_tap(540, 1050)
time.sleep(1)

# Input employee email - using a test employee account
adb_input_text("employee@test.com")
print("Email entered")

# Tap password field
adb_tap(540, 1250)
time.sleep(1)

# Input password
adb_input_text("password123")
print("Password entered")

# Tap Sign In button
adb_tap(540, 1545)
time.sleep(2)

print("Sign in executed")
