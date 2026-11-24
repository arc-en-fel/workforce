#!/bin/bash

# Debug: Check what input method events work
echo "Attempting to find working input method..."

# Close keyboard first
adb shell input keyevent 111

sleep 1

# Tap email field
adb shell input tap 353 686

sleep 1

# Try typing with explicit shell
echo "admin@test.local" | adb shell 'read line; input text "$line"' &
wait

sleep 1

# Tap password field
adb shell input tap 353 816

sleep 1

# Type password
echo "password123" | adb shell 'read line; input text "$line"' &
wait

sleep 2

# Take screenshot
adb shell screencap -p /sdcard/phase5_debug.png
adb pull /sdcard/phase5_debug.png d:\pagar_book_clone\phase5_debug.png
