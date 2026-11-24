#!/usr/bin/env python3
import subprocess
import time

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

print("Step 1: Close keyboard")
adb_keyevent(111)
time.sleep(1)

print("Step 2: Tap email field and triple-click to select all")
adb_tap(353, 686)
time.sleep(0.5)
adb_tap(353, 686)
time.sleep(0.3)
adb_tap(353, 686)
time.sleep(0.3)

print("Step 3: Delete selected text")
adb_keyevent(67)  # DEL
time.sleep(0.3)

print("Step 4: Type email slowly")
adb_text("admin@test.local")
time.sleep(1)

print("Step 5: Tap password field")
adb_tap(353, 816)
time.sleep(0.5)

print("Step 6: Select all and delete")
adb_keyevent(229)  # Select All
time.sleep(0.3)
adb_keyevent(67)   # Delete
time.sleep(0.3)

print("Step 7: Type password slowly")
adb_text("password123")
time.sleep(1)

print("Step 8: Close keyboard by pressing back or enter")
adb_keyevent(111)
time.sleep(1)

print("Step 9: Tap Sign In")
adb_tap(353, 1009)
time.sleep(5)

print("Step 10: Take screenshot")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_01_logged_in.png'])
time.sleep(1)

print("Step 11: Pull screenshot")
run_adb(['pull', '/sdcard/phase5_01_logged_in.png', 'd:\\pagar_book_clone\\phase5_01_logged_in.png'])

print("Login complete")
