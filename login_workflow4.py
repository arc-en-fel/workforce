#!/usr/bin/env python3
import subprocess
import time
import sys

def run_adb(cmd):
    """Run ADB command"""
    result = subprocess.run(['adb'] + cmd, capture_output=True, text=True)
    return result.returncode == 0

def adb_tap(x, y):
    """Tap at coordinates"""
    run_adb(['shell', 'input', 'tap', str(x), str(y)])
    time.sleep(0.5)

def adb_keyevent(keycode):
    """Send key event"""
    run_adb(['shell', 'input', 'keyevent', str(keycode)])
    time.sleep(0.3)

def adb_text(text):
    """Input text using shell"""
    run_adb(['shell', 'input', 'text', text])
    time.sleep(0.1)

print("Step 1: Clear any keyboard")
adb_keyevent(111)  # Close IME
time.sleep(1)

print("Step 2: Tap email field")
adb_tap(353, 686)
time.sleep(1)

print("Step 3: Clear field content")
adb_keyevent(229)  # Select All
time.sleep(0.3)
adb_keyevent(67)   # Delete
time.sleep(0.3)

print("Step 4: Type email character by character")
email = "admin@test.local"
for char in email:
    if char == '@':
        adb_text('@')
    elif char == '.':
        adb_text('.')
    else:
        adb_text(char)
    time.sleep(0.05)

print("Step 5: Tap password field")
adb_tap(353, 816)
time.sleep(1)

print("Step 6: Type password")
password = "password123"
for char in password:
    adb_text(char)
    time.sleep(0.05)

print("Step 7: Close keyboard")
adb_keyevent(111)
time.sleep(1)

print("Step 8: Tap Sign In button")
adb_tap(353, 1009)
time.sleep(4)

print("Step 9: Take screenshot")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_01_logged_in.png'])
time.sleep(1)

print("Step 10: Pull screenshot")
run_adb(['pull', '/sdcard/phase5_01_logged_in.png', 'd:\\pagar_book_clone\\phase5_01_logged_in.png'])

print("Login workflow complete")
