# iOS Release Preparation Guide — Workforce

**App Name:** Workforce  
**Bundle ID:** com.pagar.workforce  
**Platform:** iOS (Flutter)  
**Status:** Pre-release preparation (ready for macOS environment)

---

## Table of Contents

1. [macOS Environment Requirements](#macos-environment-requirements)
2. [Apple Developer Account & Signing](#apple-developer-account--signing)
3. [Provisioning Profiles & App ID](#provisioning-profiles--app-id)
4. [APNs Configuration](#apns-configuration)
5. [In-App Notifications](#in-app-notifications)
6. [Xcode Build Configuration](#xcode-build-configuration)
7. [Build & Release Process](#build--release-process)
8. [Troubleshooting](#troubleshooting)

---

## macOS Environment Requirements

### Required macOS Version

- **Minimum:** macOS 10.14 (Mojave)
- **Recommended:** macOS 13.0+ (Ventura or later)
- **Latest:** macOS 14+ (Sonoma) for best compatibility

**Verification on macOS:**
```bash
sw_vers
```

### Required Xcode Version

- **Minimum:** Xcode 12.0
- **Recommended:** Xcode 15.0+ (latest stable)
- **Command Line Tools:** Must be installed

**Installation:**
1. Download from Mac App Store or [developer.apple.com/xcode](https://developer.apple.com/xcode/)
2. Install Command Line Tools:
   ```bash
   xcode-select --install
   ```

**Verification:**
```bash
xcode-select -p
# Should output: /Applications/Xcode.app/Contents/Developer

swift --version
clang --version
```

### Required CocoaPods

- **Minimum:** CocoaPods 1.11.0
- **Recommended:** CocoaPods 1.14.0+

**Installation:**
```bash
sudo gem install cocoapods
pod repo update
```

**Verification:**
```bash
pod --version
pod repo update
```

### Recommended Setup Checklist

- [ ] macOS 13.0+ installed
- [ ] Xcode 15.0+ installed and verified
- [ ] Command Line Tools installed
- [ ] CocoaPods 1.14+ installed
- [ ] Accept Xcode license: `sudo xcode-select --reset`
- [ ] Run `pod setup` (one-time, may take several minutes)

---

## Apple Developer Account & Signing

### Required Account Setup

You **must** have an active Apple Developer account to:
- Register the App ID (`com.pagar.workforce`)
- Create signing certificates
- Generate provisioning profiles
- Access APNs configuration
- Submit to App Store

**Cost:** $99/year (individual or company program)

**Link:** [developer.apple.com](https://developer.apple.com)

### App Signing Certificate Requirements

Certificates are required for each signing identity. Store securely and back up locally.

#### Development Certificate

**When needed:** Building and testing on physical devices

**Steps on Apple Developer Portal:**
1. Log in to [developer.apple.com](https://developer.apple.com)
2. Navigate: **Certificates, Identifiers & Profiles** → **Certificates**
3. Click **+ (Create a new certificate)**
4. Select **iOS App Development**
5. Upload a Certificate Signing Request (CSR)
   - On macOS, open **Keychain Access** → **Certificate Assistant** → **Request a Certificate from a Certificate Authority**
   - Provide email and common name (your name)
   - Save to file, then upload
6. Download the `.cer` file
7. Double-click to import into Keychain

#### Production Certificate (App Store)

**When needed:** Submitting to App Store

**Steps on Apple Developer Portal:**
1. Log in to [developer.apple.com](https://developer.apple.com)
2. Navigate: **Certificates, Identifiers & Profiles** → **Certificates**
3. Click **+ (Create a new certificate)**
4. Select **App Store and Ad Hoc**
5. Upload a Certificate Signing Request (CSR)
   - Use same process as development certificate
6. Download the `.cer` file
7. Double-click to import into Keychain

### Team ID

Your Team ID identifies your organization on Apple Developer.

**Find your Team ID:**
1. Log in to [developer.apple.com](https://developer.apple.com)
2. Navigate: **Membership**
3. Look for **Team ID** (e.g., `ABC123XYZ9`)

**Record:** `________________________________________` (save for later reference)

### Bundle ID

**Bundle ID:** `com.pagar.workforce`

This uniquely identifies the Workforce app in the App Store and Apple ecosystem. It must match:
- Xcode project settings: **Build Settings** → **Product Bundle Identifier**
- Provisioning profiles
- App ID in Apple Developer

---

## Provisioning Profiles & App ID

### Step 1: Create App ID

**Purpose:** Registers the app with Apple and enables services like APNs, push notifications, and other entitlements.

**Steps on Apple Developer Portal:**

1. Log in to [developer.apple.com](https://developer.apple.com)
2. Navigate: **Certificates, Identifiers & Profiles** → **Identifiers**
3. Click **+ (Create a new identifier)**
4. Select **App IDs**
5. Choose **App** (not App Clip)
6. Configure:
   - **Description:** Workforce Employee App
   - **Bundle ID:** Select **Explicit** and enter `com.pagar.workforce`
   - **Capabilities:**
     - ✓ Push Notifications (required for APNs)
     - ✓ Location Services
     - ✓ File Sharing
     - ✓ Document Sharing
     - ✓ Associated Domains (if needed)
7. Click **Continue** → **Register** → **Done**

**Note:** For each capability, you may need to configure additional settings.

### Step 2: Create Provisioning Profiles

You need three profiles:

#### Development Profile

**Purpose:** Building and testing on devices

**Steps:**
1. Navigate: **Certificates, Identifiers & Profiles** → **Profiles**
2. Click **+ (Create a new profile)**
3. Select **iOS App Development**
4. Select App ID: `com.pagar.workforce`
5. Select Development Certificate (created earlier)
6. Register devices:
   - If testing on physical devices, add their UDIDs
   - Obtain UDID: Connect device to macOS, open Xcode, navigate to **Device and Simulators** → **Devices** → see UDID
   - Or use: `instruments -s devices`
7. Download profile and open in Xcode (double-click to install)
   - Saves to: `~/Library/MobileDevice/Provisioning Profiles/`

#### Ad Hoc Profile

**Purpose:** Distributing test builds to external testers (email, enterprise app store, etc.)

**Steps:**
1. Navigate: **Certificates, Identifiers & Profiles** → **Profiles**
2. Click **+ (Create a new profile)**
3. Select **Ad Hoc**
4. Select App ID: `com.pagar.workforce`
5. Select Production Certificate (created earlier)
6. Register devices: Add all test device UDIDs
7. Download profile and open in Xcode

#### App Store Profile

**Purpose:** Final release to Apple App Store

**Steps:**
1. Navigate: **Certificates, Identifiers & Profiles** → **Profiles**
2. Click **+ (Create a new profile)**
3. Select **App Store**
4. Select App ID: `com.pagar.workforce`
5. Select Production Certificate (created earlier)
6. Download profile and open in Xcode

### Step 3: Configure Automatic Signing in Xcode

**On macOS, in the Flutter project:**

1. Open `ios/Runner.xcodeproj` with Xcode:
   ```bash
   open ios/Runner.xcodeproj
   ```
2. Select **Runner** in the project navigator
3. Select target **Runner**
4. Go to **Signing & Capabilities** tab
5. Enable **Automatically manage signing**
6. Select **Team:** (your Apple Developer Team)
7. Verify **Bundle Identifier:** `com.pagar.workforce`

Xcode will automatically select the correct provisioning profile for each build configuration.

### Signing Checklist

- [ ] Apple Developer account created and active
- [ ] Team ID recorded: `_________________________________`
- [ ] Development certificate created and imported into Keychain
- [ ] Production certificate created and imported into Keychain
- [ ] App ID `com.pagar.workforce` registered
- [ ] Development provisioning profile created and installed
- [ ] Ad Hoc provisioning profile created and installed
- [ ] App Store provisioning profile created and installed
- [ ] Automatic signing enabled in Xcode
- [ ] All certificates backed up locally (`.p12` files)

---

## APNs Configuration

### Overview

Apple Push Notification service (APNs) enables remote push notifications. The Workforce app can send notifications for:
- Attendance reminders
- Leave approvals
- Advance approvals
- Shift changes
- Announcements
- Financial updates

**Note:** APNs configuration is optional for initial release. Local notifications work without it.

### APNs Certificate vs. Key

**APNs Certificate (deprecated but simpler):**
- Easier to generate but can only be used for one app
- Single certificate for both development and production
- Cannot revoke individual certificates

**APNs Key (recommended):**
- One key serves all your apps
- Can create multiple keys and revoke individually
- More flexible for multiple apps

### Generate APNs Key (Recommended)

**Steps on Apple Developer Portal:**

1. Log in to [developer.apple.com](https://developer.apple.com)
2. Navigate: **Certificates, Identifiers & Profiles** → **Keys**
3. Click **+ (Create a new key)**
4. Enter **Key Name:** `APNs Key - Workforce`
5. Select **Apple Push Notifications service (APNs)**
6. Click **Continue** → **Register** → **Download**
   - Save the `.p8` file securely (e.g., `AuthKey_ABC123XYZ.p8`)
   - Record the **Key ID** (shown after download)
   - Record the **Team ID** (from [developer.apple.com/account](https://developer.apple.com/account))

**You will need:**
- Key ID: `_________________________________`
- Team ID: `_________________________________`
- `.p8` file location: `_________________________________`

### Generate APNs Certificate (Alternative)

**Steps on Apple Developer Portal:**

1. Navigate: **Certificates, Identifiers & Profiles** → **Identifiers**
2. Select App ID: `com.pagar.workforce`
3. Scroll to **Push Notifications** section
4. For Development:
   - Click **Configure** → **Create Certificate** → follow CSR steps (see [Apple Developer Account & Signing](#apple-developer-account--signing))
5. For Production:
   - Click **Configure** → **Create Certificate** → follow CSR steps
6. Download the `.cer` files and import into Keychain

### Upload to Firebase Cloud Messaging (Optional)

**If using Firebase for push notifications:**

1. Go to [Firebase Console](https://console.firebase.google.com)
2. Select your Workforce project
3. Navigate: **Project Settings** → **Cloud Messaging** → **iOS APNs Credentials**
4. Upload:
   - Either the APNs `.p8` key with Key ID and Team ID
   - Or the APNs development `.cer` and production `.cer` certificates
5. Click **Upload** and verify

### Direct APNs Configuration (Without Firebase)

**If not using Firebase:**

1. Store the APNs `.p8` key or `.cer` certificates securely on your server
2. Configure your backend to use them when sending remote notifications
3. Ensure your app's bundle ID matches the configured App ID on Apple Developer
4. Test APNs connectivity with Apple's server

### APNs Checklist

- [ ] App ID registered with Push Notifications enabled
- [ ] APNs Key or Certificate generated
- [ ] Key ID recorded (if using key): `_________________________________`
- [ ] `.p8` file or `.cer` files downloaded and stored securely
- [ ] Team ID recorded: `_________________________________`
- [ ] (Optional) Credentials uploaded to Firebase Cloud Messaging
- [ ] Backend configured to use APNs credentials

---

## In-App Notifications

### Current Implementation

The Workforce app includes local in-app notifications that work without APNs or Firebase:

**Notification Triggers:**
- Attendance check-in/check-out confirmation
- Leave request status changes (approved, rejected, pending)
- Advance request approvals
- Financial updates
- Expense reimbursements
- Shift announcements
- System messages

**Features:**
- In-app notification center with read/unread tracking
- Real-time updates via Supabase subscriptions
- Deep linking from notifications to relevant screens
- Announcement support with priority and expiration
- Device token registration for future remote push support

### Local Notification Capability

**Status:** ✅ Fully implemented

The app displays all notifications in-app even if APNs credentials are unavailable. Users see:
1. **Notification Center** (accessible from workspace shell)
2. **Unread count badge** on the notifications icon
3. **Real-time updates** when new notifications arrive
4. **Deep links** to navigate to related content
5. **Mark as read / Mark all as read** functionality

**Testing locally (no APNs needed):**

1. Log in as an Admin or Manager
2. Create a test notification via backend RPC or database insert
3. Verify it appears in the Notification Center within seconds
4. Click to mark as read and verify UI updates

### Remote Push Notifications (Future)

**To enable remote push notifications after initial release:**

1. Configure APNs credentials (see [APNs Configuration](#apns-configuration))
2. Register device tokens when user logs in:
   ```dart
   await notificationService.registerDeviceToken(
     companyId: user.companyId,
     deviceId: deviceId,
     token: fcmToken,  // or APNs device token
     platform: 'ios',
   );
   ```
3. Send remote notifications from backend RPC
4. Handle incoming notifications in app lifecycle (not covered in this release)

### Notification Feature Status

| Feature | Status | Notes |
|---------|--------|-------|
| In-app notification center | ✅ Implemented | Real-time, Supabase-backed |
| Local notifications | ✅ Implemented | No APNs required |
| Unread count tracking | ✅ Implemented | Real-time |
| Deep linking | ✅ Implemented | Navigates to related screens |
| Announcements | ✅ Implemented | Priority and expiration |
| Remote APNs notifications | ⏸ Optional | Requires APNs configuration |
| FCM integration | ⏸ Optional | Requires Firebase setup |

---

## Xcode Build Configuration

### Project Structure

```
ios/
├── Runner/                    # Main app target
│   ├── Info.plist            # App configuration
│   ├── GeneratedPluginRegistrant.swift  # Flutter plugin registration
│   ├── GeneratedPluginRegistrant.h
│   ├── Assets.xcassets       # App icons, launch images
│   └── Runner.xcodeproj      # Xcode project file
├── Flutter/
│   ├── Flutter-Debug.xcconfig     # Debug configuration
│   ├── Flutter-Release.xcconfig   # Release configuration
│   ├── Generated.xcconfig         # Generated plugins config
│   └── ephemeral/                 # Temporary Flutter files
└── Podfile                        # CocoaPods dependencies (auto-generated)
```

### Build Settings

**On macOS, in Xcode:**

1. Open `ios/Runner.xcodeproj`:
   ```bash
   open ios/Runner.xcodeproj
   ```

2. Select **Runner** project → **Runner** target

3. Navigate: **Build Settings** tab

4. Verify:
   - **Product Name:** Workforce
   - **Product Bundle Identifier:** `com.pagar.workforce`
   - **iOS Deployment Target:** 12.0 or higher
   - **Swift Language Version:** 5.9+

### Build Schemes

**Debug Scheme:**
- Target: **Runner**
- Configuration: **Debug**
- Used for: Local testing on physical devices or simulators
- Signing: Development certificate

**Release Scheme:**
- Target: **Runner**
- Configuration: **Release**
- Used for: App Store submission or external testing
- Signing: Production certificate

---

## Build & Release Process

### Prerequisites

- ✅ macOS 13.0+ with Xcode 15.0+
- ✅ CocoaPods installed
- ✅ All signing certificates and provisioning profiles configured
- ✅ App ID registered on Apple Developer
- ✅ Team ID and Bundle ID verified

### Step 1: Prepare Flutter Project

```bash
cd apps/mobile

# Clean previous builds
flutter clean

# Get dependencies
flutter pub get

# Generate Hive adapters (if needed)
flutter pub run build_runner build --delete-conflicting-outputs

# Analyze code
flutter analyze
```

### Step 2: Build for Debug (Testing on Device)

**On macOS:**

```bash
flutter build ios --debug

# Or for a specific simulator:
flutter run -d "iPhone 15 Pro"
```

**Output:** Xcode project ready to run

### Step 3: Build for Release (Ad Hoc or App Store)

#### Ad Hoc Build (External Testers)

```bash
flutter build ios --release --split-debug-info=build/ios_symbols

# Archive for distribution:
# 1. Open ios/Runner.xcodeproj in Xcode
# 2. Select Runner → Generic iOS Device
# 3. Product → Archive
# 4. Use Organizer to export as Ad Hoc IPA
```

#### App Store Build

```bash
flutter build ios --release

# In Xcode:
# 1. Open ios/Runner.xcodeproj
# 2. Select Runner → Generic iOS Device
# 3. Product → Archive
# 4. Use Organizer to distribute to App Store
```

### Step 4: Configure App Store Submission (Xcode)

1. Open `ios/Runner.xcodeproj`
2. Select **Runner** target
3. Navigate: **General** tab
4. Verify:
   - **Display Name:** Workforce
   - **Bundle Identifier:** `com.pagar.workforce`
   - **Version:** (matches version in pubspec.yaml)
   - **Build:** Increment for each release
   - **Supported Destinations:** iPhone only (or iPad if supported)
   - **Deployment Target:** iOS 12.0+
5. Navigate: **Signing & Capabilities**
   - Verify team and automatic signing are configured

### Step 5: Archive for App Store

```bash
# In Xcode:
# 1. Product → Archive
# 2. Wait for build to complete
# 3. Organizer opens automatically
# 4. Select the archive and click "Distribute App"
# 5. Choose "App Store Connect"
# 6. Follow prompts to upload
```

### Step 6: Monitor App Store

1. Log in to [App Store Connect](https://appstoreconnect.apple.com)
2. Navigate to **Workforce**
3. Watch for:
   - Build processing (1–10 minutes)
   - Binary validity checks
   - App Review submission (if automatic review enabled)

### Build Checklist

- [ ] Flutter project cleaned
- [ ] Dependencies updated (`flutter pub get`)
- [ ] Code analyzed (`flutter analyze`)
- [ ] Debug build successful on simulator
- [ ] Debug build successful on physical device
- [ ] Release build successful
- [ ] Archive created in Xcode
- [ ] All signing configurations verified
- [ ] App version bumped in pubspec.yaml
- [ ] Build number incremented in Xcode

---

## Troubleshooting

### Common Issues & Solutions

#### "Provisioning Profile Not Found"

**Symptom:** Xcode build fails with provisioning profile error

**Solution:**
1. Verify automatic signing is enabled: **Target** → **Signing & Capabilities** → **Automatically manage signing**
2. Verify correct team is selected
3. Reset Xcode's data:
   ```bash
   rm -rf ~/Library/Caches/com.apple.dt.Xcode
   rm -rf ~/Library/Developer/Xcode/DerivedData
   ```
4. Restart Xcode and rebuild

#### "Invalid Provisioning Profile" for App Store

**Symptom:** Provisioning profile doesn't match bundle ID or capabilities

**Solution:**
1. Verify Bundle ID exactly matches: `com.pagar.workforce`
2. Regenerate provisioning profiles on Apple Developer
3. Download new profiles and install in Xcode

#### "Module Not Found" or Pod Dependency Error

**Symptom:** CocoaPods dependency missing

**Solution:**
```bash
cd ios
pod repo update
pod install
cd ..
flutter pub get
flutter build ios
```

#### APNs Certificate Expired

**Symptom:** Remote notifications stop working after a year

**Solution:**
1. Log into Apple Developer
2. Create a new APNs certificate or key
3. Update your backend configuration
4. Upload new certificate to Firebase (if using)

#### Build Fails with "Bitcode" Error

**Symptom:** Bitcode is deprecated in Xcode 14+

**Solution:**
1. Open `ios/Runner.xcodeproj` in Xcode
2. Select **Runner** target
3. **Build Settings** → Search "Bitcode"
4. Set **Enable Bitcode** to **No**

#### App Crashes on Launch (Physical Device)

**Symptom:** App installs but crashes immediately

**Solution:**
1. Check crash logs in Xcode **Console**
2. Verify all native libraries are included (see [STEP 5 — Android Device Compatibility](../WORKFORCE_HOSTED_DEPLOYMENT_APPROVAL.md#step-5--android-device-compatibility) for similar guidance)
3. Enable development logging:
   ```dart
   // In main.dart
   debugPrint('App launched');
   ```
4. Test on simulator first to isolate device-specific issues

#### "Team ID Mismatch" Error

**Symptom:** Code signing fails during build

**Solution:**
1. Verify Team ID in Xcode matches your Apple Developer account
2. Run:
   ```bash
   security find-identity -v -p codesigning
   ```
3. Confirm the team certificate is listed
4. Reset signing identity in Xcode and re-select team

---

## Deployment Timeline

### Pre-Release (Before First App Store Submission)

| Task | Duration | Owner |
|------|----------|-------|
| macOS environment setup | 30 min | Developer |
| Apple Developer account setup | 1 day | Client |
| Certificate & provisioning profile generation | 1 hour | Developer |
| Xcode configuration | 30 min | Developer |
| Local build & test on simulator | 1 hour | Developer |
| Local build & test on physical device | 1 hour | Developer (if device available) |
| **Total** | **~1 day** | |

### App Store Release

| Task | Duration | Owner |
|------|----------|-------|
| Final code review & testing | 2 hours | Developer |
| Build release version | 15 min | Developer |
| Create App Store listing (description, screenshots, etc.) | 2 hours | Client/Product |
| Submit for App Store Review | 10 min | Developer |
| App Review processing | 1–3 days | Apple |
| **Total** | **1–4 days** | |

---

## Next Steps

1. **On macOS Machine:**
   - Set up development environment (macOS, Xcode, CocoaPods)
   - Create Apple Developer account and Team ID
   - Generate signing certificates and provisioning profiles
   - Run `flutter build ios` and test on simulator/device

2. **In Xcode:**
   - Open `ios/Runner.xcodeproj`
   - Configure signing and capabilities
   - Build and run on physical device

3. **For APNs (Optional):**
   - Generate APNs credentials
   - Configure backend to send remote notifications
   - Test end-to-end push notifications

4. **For App Store:**
   - Create app listing and store metadata
   - Prepare screenshots and app preview video
   - Submit for App Review

---

## Resources

- [Flutter iOS Deployment](https://flutter.dev/docs/deployment/ios)
- [Apple Developer Documentation](https://developer.apple.com/documentation/)
- [Xcode Help](https://help.apple.com/xcode/)
- [App Store Connect Help](https://help.apple.com/app-store-connect/)
- [CocoaPods Documentation](https://guides.cocoapods.org/)
- [Push Notifications Guide](https://developer.apple.com/notifications/)

---

## Document Version

- **Version:** 1.0
- **Last Updated:** 2026-11-26
- **Status:** Ready for macOS environment implementation
- **iOS Build Verification:** Deferred to macOS machine

**Note:** This document was prepared on Windows. Full iOS build verification, testing, and App Store submission must be completed on a macOS machine with Xcode installed.
