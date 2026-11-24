#!/usr/bin/env python3
import subprocess
import time
import base64

def run_adb(cmd):
    """Run ADB command"""
    result = subprocess.run(['adb'] + cmd, capture_output=True, text=True, check=False)
    return result.returncode == 0

def adb_tap(x, y):
    """Tap at coordinates"""
    run_adb(['shell', 'input', 'tap', str(x), str(y)])
    time.sleep(0.4)

print("Attempting alternative input method...")

print("Step 1: Close any keyboard")
run_adb(['shell', 'input', 'keyevent', '111'])
time.sleep(1)

print("Step 2: Tap on email field and try paste-based input")
adb_tap(353, 686)

# Try using the clipboard approach - create a file and use paste
print("Step 3: Set email via clipboard (base64 encoded)")
email_b64 = base64.b64encode(b"admin@test.local").decode()
run_adb(['shell', 'echo', email_b64, '|', 'base64', '-d', '|', 'xclip', '-selection', 'clipboard'])
time.sleep(0.5)

# Try pasting
run_adb(['shell', 'input', 'keyevent', '279'])  # PASTE
time.sleep(1)

print("Step 4: Take screenshot to check if paste worked")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_paste_test.png'])
run_adb(['pull', '/sdcard/phase5_paste_test.png', 'd:\\pagar_book_clone\\phase5_paste_test.png'])

print("Test complete")
