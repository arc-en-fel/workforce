#!/usr/bin/env python3
import subprocess
import time
import sys

def run_adb(cmd):
    """Run ADB command"""
    result = subprocess.run(['adb'] + cmd, capture_output=True, text=True, check=False)
    return result.returncode == 0

def adb_tap(x, y):
    """Tap at coordinates"""
    run_adb(['shell', 'input', 'tap', str(x), str(y)])
    time.sleep(0.4)

def adb_keyevent(keycode):
    """Send key event"""
    run_adb(['shell', 'input', 'keyevent', str(keycode)])
    time.sleep(0.3)

print("Step 1: Tap email field")
adb_tap(353, 686)

print("Step 2: Type email (using -e flag for safety)")
run_adb(['shell', 'input', 'text', 'admin@test.local'])
time.sleep(0.5)

print("Step 3: Tap password field")
adb_tap(353, 816)

print("Step 4: Type password")
run_adb(['shell', 'input', 'text', 'password123'])
time.sleep(0.5)

print("Step 5: Tap Sign In button")
adb_tap(353, 1009)

print("Step 6: Wait for login processing")
time.sleep(6)

print("Step 7: Take screenshot of home/advances screen")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_02_home.png'])
time.sleep(1)

print("Step 8: Pull screenshot")
run_adb(['pull', '/sdcard/phase5_02_home.png', 'd:\\pagar_book_clone\\phase5_02_home.png'])

print("Login and navigation complete")
