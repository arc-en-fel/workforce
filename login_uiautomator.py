#!/usr/bin/env python3
import subprocess
import time

def run_adb(cmd):
    """Run ADB command"""
    result = subprocess.run(['adb'] + cmd, capture_output=True, text=True, check=False)
    return result

def adb_shell(cmd):
    """Run shell command on adb"""
    return run_adb(['shell'] + cmd.split())

# Use UIAutomator to find and click elements
print("Step 1: Get UI hierarchy")
run_adb(['shell', 'uiautomator', 'dump'])
time.sleep(1)

print("Step 2: Pull UI dump")
run_adb(['pull', '/sdcard/window_dump.xml', 'd:\\pagar_book_clone\\window_dump.xml'])
time.sleep(1)

# Parse the XML to find resource IDs
print("Step 3: Finding email and password fields by resource ID")

# Try using uiautomator commands to set text
print("Step 4: Try setting email field via uiautomator")
adb_shell("adb shell 'am sendtrim 1024'")  # Trim memory
time.sleep(0.5)

# Alternative: Try typing slowly with delays
print("Step 5: Attempting slow character input")
run_adb(['shell', 'input', 'tap', '353', '686'])
time.sleep(1)

# Type character by character with long delays
email = "admin"  # Use simple email without special chars first
for char in email:
    run_adb(['shell', 'input', 'text', char])
    time.sleep(0.3)

print("Step 6: Take screenshot")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_ui_attempt.png'])
run_adb(['pull', '/sdcard/phase5_ui_attempt.png', 'd:\\pagar_book_clone\\phase5_ui_attempt.png'])

print("Done")
