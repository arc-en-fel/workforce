#!/usr/bin/env python3
import subprocess
import time

def run_adb(cmd):
    """Run ADB command"""
    result = subprocess.run(['adb'] + cmd, capture_output=True, text=True)
    return result

def adb_tap(x, y):
    """Tap at coordinates"""
    run_adb(['shell', 'input', 'tap', str(x), str(y)])
    time.sleep(0.3)

def adb_keyevent(keycode):
    """Send key event"""
    run_adb(['shell', 'input', 'keyevent', str(keycode)])
    time.sleep(0.2)

def adb_text(text):
    """Input text using shell"""
    run_adb(['shell', 'input', 'text', text])
    time.sleep(0.1)

def clear_field():
    """Aggressively clear field"""
    # Try Ctrl+A to select all
    adb_keyevent(29)  # CTRL
    time.sleep(0.2)
    adb_keyevent(67)  # DEL
    time.sleep(0.3)
    
    # Additional delete presses
    for _ in range(5):
        adb_keyevent(67)
        time.sleep(0.1)

print("Step 1: Press back to get clean state")
adb_keyevent(4)  # BACK
time.sleep(2)

print("Step 2: Take screenshot to see login screen")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_clean_login.png'])
time.sleep(0.5)
run_adb(['pull', '/sdcard/phase5_clean_login.png', 'd:\\pagar_book_clone\\phase5_clean_login.png'])

print("Step 3: Tap email field")
adb_tap(353, 500)  # Adjusted coordinates for clean login
time.sleep(0.5)

print("Step 4: Long press to select all")
run_adb(['shell', 'input', 'keyevent', '24'])  # VOLUME_UP as workaround
time.sleep(0.3)

# Use adb shell to directly input - with explicit clearing
print("Step 5: Use adb shell to clear and input email")
run_adb(['shell', 'am', 'broadcast', '-a', 'ADB_INPUT_TEXT', '-e', 'text', 'admin@test.local'])

# Alternative: use different approach - direct shell commands
print("Step 6: Clear using paste buffer trick")
adb_keyevent(111)  # Close IME
time.sleep(0.5)

# Restart approach - restart the app
print("Step 7: Restart the app")
run_adb(['shell', 'am', 'force-stop', 'com.example.workforce'])
time.sleep(2)
run_adb(['shell', 'am', 'start', '-n', 'com.example.workforce/.MainActivity'])
time.sleep(3)

print("Step 8: Take screenshot after restart")
run_adb(['shell', 'screencap', '-p', '/sdcard/phase5_restart.png'])
time.sleep(0.5)
run_adb(['pull', '/sdcard/phase5_restart.png', 'd:\\pagar_book_clone\\phase5_restart.png'])

print("Done")
