# Phase 7: Push Notification Infrastructure Setup

## Overview

This document provides complete setup instructions for integrating push notifications with the Workforce application using Firebase Cloud Messaging (FCM) for Android and Apple Push Notification service (APNs) for iOS.

## Current Implementation Status

### In-App Notifications ✅
- In-app notification center with read/unread states
- Notification filtering by type
- Mark all as read functionality
- Notification history with pagination
- Notification preferences screen
- Real-time notification counts

### Push Notification Infrastructure ✅ Prepared
- Device token registration (RPC: `register_device_token_v1`)
- Device token storage with platform support (iOS, Android, Web)
- RPC functions prepared for push sending (non-functional in Phase 7)
- Permission handling code framework prepared
- Trigger functions for automatic notifications on events

### Event Triggers ✅
Automatic notifications created for:
- Attendance check-in/check-out
- Leave request status changes (approval/rejection)
- Advance request status changes
- Loan application status changes
- Expense claim status changes
- Payroll finalization
- Company announcements

## Firebase Cloud Messaging (FCM) - Android Setup

### Prerequisites
- Google Cloud Console project
- Firebase project linked to Google Cloud
- Flutter Firebase plugins installed

### Step 1: Create Firebase Project

1. Go to [Firebase Console](https://console.firebase.google.com)
2. Click "Create a project"
3. Enter project name (e.g., "Workforce-Notifications")
4. Enable Google Analytics (optional)
5. Create the project

### Step 2: Register Android App

1. In Firebase Console, click "Add app" → Android
2. Enter package name: `com.example.workforce` (or your actual package)
3. Download `google-services.json`
4. Place it in `apps/mobile/android/app/google-services.json`

### Step 3: Add Firebase Dependencies

```yaml
# In apps/mobile/pubspec.yaml
dev_dependencies:
  firebase_core: ^3.0.0
  firebase_messaging: ^15.0.0
  flutter_local_notifications: ^14.0.0
```

```bash
cd apps/mobile
flutter pub add firebase_core firebase_messaging flutter_local_notifications
```

### Step 4: Configure Android Manifest

```xml
<!-- android/app/src/main/AndroidManifest.xml -->
<manifest ...>
  <!-- FCM Permissions -->
  <uses-permission android:name="android.permission.INTERNET" />
  <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
  
  <application ...>
    <!-- FCM Service -->
    <service
        android:name=".FirebaseMessagingService"
        android:exported="false">
        <intent-filter>
            <action android:name="com.google.firebase.MESSAGING_EVENT" />
        </intent-filter>
    </service>
  </application>
</manifest>
```

### Step 5: Implement Android Foreground Service (Kotlin)

Create `android/app/src/main/kotlin/com/example/workforce/FirebaseMessagingService.kt`:

```kotlin
package com.example.workforce

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

class FirebaseMessagingService : FirebaseMessagingService() {

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        // Handle FCM message
        val notificationData = remoteMessage.data
        val title = remoteMessage.notification?.title ?: "Workforce"
        val body = remoteMessage.notification?.body ?: "New notification"
        
        sendNotification(title, body, notificationData)
    }

    override fun onNewToken(token: String) {
        // Send token to Supabase
        // This will be handled by Flutter code
        sendTokenToBackend(token)
    }

    private fun sendNotification(title: String, body: String, data: Map<String, String>) {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        
        // Create notification channel for Android 8+
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                "workforce_notifications",
                "Workforce Notifications",
                NotificationManager.IMPORTANCE_DEFAULT
            )
            notificationManager.createNotificationChannel(channel)
        }
        
        // Build notification
        val notification = NotificationCompat.Builder(this, "workforce_notifications")
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(R.drawable.ic_notification)
            .setAutoCancel(true)
            .build()
        
        notificationManager.notify(1, notification)
    }

    private fun sendTokenToBackend(token: String) {
        // This will be called from Flutter
        // Token is registered via register_device_token_v1 RPC
    }
}
```

### Step 6: Get Server Key

1. In Firebase Console → Project Settings → Service Accounts
2. Click "Generate New Private Key"
3. Store securely (never commit to repository)
4. This key is used by backend to send notifications

## Apple Push Notification Service (APNs) - iOS Setup

### Prerequisites
- Apple Developer Account
- iOS certificates and provisioning profiles
- Flutter iOS deployment configured

### Step 1: Create APNs Certificate

1. Go to [Apple Developer Console](https://developer.apple.com)
2. Navigate to Certificates, Identifiers & Profiles
3. Create a new identifier for your app
4. Enable Push Notifications capability
5. Create APNs certificate (Development and Production)

### Step 2: Create Certificate Signing Request

On macOS:
1. Open Keychain Access → Certificate Assistant → Request a Certificate
2. Create request for your Apple ID
3. Save to disk

### Step 3: Create APNs Certificate

1. In Apple Developer Console, upload CSR
2. Download `.cer` file
3. Convert to `.p8` file:

```bash
# Export from keychain as .p12
# Convert to .pem
openssl pkcs12 -in Certificates.p12 -nodes -out Certificates.pem
```

### Step 4: Configure iOS Project

```
iOS/Runner/Runner.xcworkspace/project.pbxproj
```

Enable Push Notifications capability in Xcode:
1. Select Runner project
2. Select Runner target
3. Signing & Capabilities
4. Add Capability → Push Notifications

### Step 5: Implement iOS Notification Handling (Swift)

Create `ios/Runner/NotificationService.swift`:

```swift
import UserNotifications
import Firebase

@UIApplicationMain
@objc class GeneratedPluginRegistrant: NSObject {
  @objc class func register(with registry: FlutterEngine) { }
}

class NotificationService: UNNotificationServiceExtension {
    var contentHandler: ((UNNotificationContent) -> Void)?
    var bestAttemptContent: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        bestAttemptContent = (request.content.mutableCopy() as? UNMutableNotificationContent)
        
        if let bestAttemptContent = bestAttemptContent {
            bestAttemptContent.title = request.content.title
            bestAttemptContent.body = request.content.body
            contentHandler(bestAttemptContent)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let contentHandler = contentHandler,
           let bestAttemptContent = bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }
}
```

### Step 6: Configure AppDelegate

```swift
// ios/Runner/GeneratedPluginRegistrant.m
// Firebase configuration handled automatically via CocoaPods

// In Podfile, ensure:
pod 'firebase_messaging'
pod 'Flutter'
```

## Flutter Implementation

### Step 1: Initialize Firebase

```dart
// lib/main.dart
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Handle background message
  print('Background message: ${message.notification?.title}');
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(const WorkforceApp());
}
```

### Step 2: Register Device Token

```dart
// lib/features/notifications/presentation/notification_handler.dart
import 'package:firebase_messaging/firebase_messaging.dart';
import '../data/services/notification_service.dart';

class NotificationHandler {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final NotificationService _service;

  NotificationHandler(this._service);

  Future<void> initialize(String companyId, String userId) async {
    // Request permission
    await _fcm.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carryForwardNotificationSettings: true,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    // Get device token
    String? token = await _fcm.getToken();
    if (token != null) {
      await _registerDeviceToken(companyId, userId, token);
    }

    // Listen for token refresh
    _fcm.onTokenRefresh.listen((newToken) {
      _registerDeviceToken(companyId, userId, newToken);
    });

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('Message received in foreground: ${message.notification?.title}');
      _handleMessage(message);
    });

    // Handle notification tap
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      print('Message opened: ${message.notification?.title}');
      _navigateToNotification(message);
    });
  }

  Future<void> _registerDeviceToken(
      String companyId, String userId, String token) async {
    final deviceId = _getDeviceId();
    final platform = _getPlatform();
    
    await _service.registerDeviceToken(
      companyId: companyId,
      deviceId: deviceId,
      token: token,
      platform: platform,
    );
  }

  String _getDeviceId() {
    // Generate or retrieve unique device ID
    // Could use device_info package
    return 'device_${DateTime.now().millisecondsSinceEpoch}';
  }

  String _getPlatform() {
    // Determine platform: 'ANDROID', 'IOS', or 'WEB'
    return 'ANDROID'; // Implement based on Platform.isAndroid, etc.
  }

  void _handleMessage(RemoteMessage message) {
    // Show local notification or update UI
  }

  void _navigateToNotification(RemoteMessage message) {
    // Navigate to relevant screen based on message data
  }
}
```

### Step 3: Request Permissions

```dart
// lib/features/notifications/presentation/permission_handler.dart
import 'package:permission_handler/permission_handler.dart';

Future<void> requestNotificationPermissions() async {
  final status = await Permission.notification.request();
  
  if (status.isDenied) {
    print('Notification permission denied');
  } else if (status.isGranted) {
    print('Notification permission granted');
  } else if (status.isPermanentlyDenied) {
    // Open app settings
    openAppSettings();
  }
}
```

## RPC Functions (Already Implemented)

### register_device_token_v1

```sql
CREATE OR REPLACE FUNCTION public.register_device_token_v1(
  p_company_id UUID,
  p_device_id TEXT,
  p_token TEXT,
  p_platform TEXT
)
RETURNS TABLE(
  token_id UUID,
  status TEXT,
  error TEXT
) AS $$
-- See migration 202611260006_phase7_notifications.sql
-- Registers or updates device token for push notifications
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
```

### send_push_notification_v1 (Prepared for Future)

```sql
-- This function is prepared but not activated in Phase 7
-- Will be fully implemented when FCM/APNs credentials are configured
CREATE OR REPLACE FUNCTION public.send_push_notification_v1(
  p_company_id UUID,
  p_recipient_id UUID,
  p_title TEXT,
  p_message TEXT,
  p_data JSONB DEFAULT NULL
)
RETURNS TABLE(
  sent_count INTEGER,
  status TEXT,
  error TEXT
) AS $$
BEGIN
  -- Phase 7: Return success without sending
  -- Phase 8: Implement actual push sending via FCM/APNs
  RETURN QUERY SELECT 0::INTEGER, 'PREPARED'::TEXT, NULL::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
```

## Security Considerations

### Never Commit Credentials
1. Create `.env` or `.env.local` files (add to `.gitignore`)
2. Store Firebase keys in environment variables
3. Use secrets management system in production
4. Rotate keys regularly

### Secure Token Storage
```dart
// Use flutter_secure_storage for sensitive data
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const storage = FlutterSecureStorage();

// Store FCM token securely
await storage.write(key: 'fcm_token', value: token);

// Retrieve token
String? token = await storage.read(key: 'fcm_token');
```

### RLS Policies
- Only authenticated users can register tokens
- Users can only register tokens for themselves
- Admins can query all device tokens for their company
- Tokens are automatically validated before sending

### Rate Limiting
```sql
-- Prevent token spam
CREATE TABLE IF NOT EXISTS public.token_registration_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL,
  registered_at TIMESTAMPTZ DEFAULT now(),
  FOREIGN KEY (user_id) REFERENCES auth.users(id)
);

-- Check registration frequency before allowing
-- Max 5 registrations per hour per user
```

## Testing

### Local Testing
```dart
// Test notification model
test('Device token registers correctly', () async {
  final service = NotificationService(supabaseClient);
  final result = await service.registerDeviceToken(
    companyId: 'test-company',
    deviceId: 'test-device',
    token: 'test-fcm-token',
    platform: 'ANDROID',
  );
  expect(result['status'], 'REGISTERED');
});
```

### FCM Testing via Console
1. Firebase Console → Cloud Messaging
2. Send test message to device token
3. Verify delivery in app

## Troubleshooting

### Common Issues

**Issue: Token not registering**
- Check internet connectivity
- Verify Firebase project ID
- Check RLS policies in Supabase
- Verify user is authenticated

**Issue: Notifications not received**
- Check device token is active
- Verify platform setting (ANDROID/IOS/WEB)
- Check FCM/APNs credentials
- Review Firebase Cloud Messaging logs

**Issue: Permission denied**
- Request notification permission on app first run
- Check Android 13+ POST_NOTIFICATIONS permission
- Verify iOS NSUserNotificationUsageDescription in Info.plist

## Migration Path

### Phase 7 (Current)
- In-app notifications ✅
- Device token registration ✅
- Event triggers prepared ✅
- Push infrastructure documented ✅

### Phase 8+
- Implement actual FCM sending
- Implement APNs certificate handling
- Add notification preference persistence
- Implement analytics and delivery tracking
- Add notification templates
- Implement scheduled notifications

## References

- [Firebase Cloud Messaging Documentation](https://firebase.google.com/docs/cloud-messaging)
- [Apple Push Notification Service](https://developer.apple.com/documentation/usernotifications/setting_up_a_remote_notification_server)
- [Flutter Firebase Messaging](https://pub.dev/packages/firebase_messaging)
- [Flutter Local Notifications](https://pub.dev/packages/flutter_local_notifications)

## Maintenance

### Regular Tasks
- Monitor token expiration and renewal
- Review notification delivery metrics
- Update Firebase SDKs quarterly
- Audit notification permission logs
- Clean up inactive device tokens

### Credential Rotation
- Rotate Firebase keys annually
- Update APNs certificates before expiration
- Test recovery procedures
- Document backup procedures
