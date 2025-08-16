# OEM Authentication Implementation for NexRing SDK V1.4.0

This document explains how to implement OEM authentication in your Flutter project using the NexRing Android SDK V1.4.0, following the official SDK guide and demo app patterns.

## Overview

OEM authentication is a security feature that allows device manufacturers to restrict which applications can communicate with their smart ring devices. It ensures that only authorized apps from specific manufacturers can use the device.

## Prerequisites

- NexRing Android SDK V1.4.0 or higher
- Flutter project with Android platform support
- Android Studio for Android development

## Implementation Steps

### 1. Configuration Files

#### 1.1 Create configs.xml

Create the file `android/app/src/main/res/values/configs.xml`:

```xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- OEM Authentication Configuration -->
    <!-- Add your OEM manufacturer name to this array -->
    <!-- This is required for OEM authentication if enabled on the device -->
    <string-array name="oem_array">
        <item>YOUR_OEM_NAME</item>
        <!-- Add additional OEM names if needed -->
    </string-array>

    <!-- Other configuration values can be added here -->
    <string name="measurement_interval_default" translatable="false">0</string>
</resources>
```

**Important**: Replace `YOUR_OEM_NAME` with your actual OEM manufacturer name. This name must match what was programmed into the device during manufacturing.

#### 1.2 Update ProGuard Rules

Update `android/app/proguard-rules.pro` with V1.4.0 rules:

```proguard
# NexRing SDK V1.4.0 ProGuard Rules
# Based on the official SDK guide recommendations

# Core SDK classes
-dontwarn androidx.**
-keep, includedescriptorclasses class lib.linktop.** { *; }
-keep, includedescriptorclasses interface lib.linktop.** { *; }
-keep, includedescriptorclasses class com.linktop.** { *; }
-keep, includedescriptorclasses interface com.linktop.** { *; }
-keep, includedescriptorclasses class lib.nexvoo.** { *; }
-keep, includedescriptorclasses interface lib.nexvoo.** { *; }

# Database encryption
-keep, includedescriptorclasses class net.sqlcipher.** { *; }
-keep, includedescriptorclasses interface net.sqlcipher.** { *; }

# V1.4.0 External Dependencies
-keep, includedescriptorclasses class com.ecgalgorithm.** { *; }
-keep, includedescriptorclasses interface com.ecgalgorithm.** { *; }
-keep, includedescriptorclasses class com.sleepstaging.** { *; }
-keep, includedescriptorclasses interface com.sleepstaging.** { *; }

# V1.4.0 BGEM functionality
-keep, includedescriptorclasses class com.bgem.** { *; }
-keep, includedescriptorclasses interface com.bgem.** { *; }

# V1.4.0 OEM Authentication (renamed from oemCerti to oemAuth)
-keep, includedescriptorclasses class com.linktop.oem.** { *; }
-keep, includedescriptorclasses interface com.linktop.oem.** { *; }
```

### 2. Dependencies

Ensure your `android/app/build.gradle.kts` includes the required dependencies:

```kotlin
dependencies {
    implementation(project(":sdk"))
    implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.jar", "*.aar"))))
    implementation("androidx.room:room-runtime:2.5.0")
    kapt("androidx.room:room-compiler:2.5.0")
    implementation("net.zetetic:android-database-sqlcipher:4.5.3")
}
```

### 3. OEM Authentication Manager

The `OemAuthenticationManager` class handles the complete OEM authentication workflow:

```kotlin
class OemAuthenticationManager {
    companion object {
        const val OEM_STEP_CHECK_OEM_AUTHENTICATION_STATUS = 0
        const val OEM_STEP_AUTHENTICATE_OEM = 1
        const val OEM_STEP_TIMESTAMP_SYNC = 2
        const val OEM_STEP_PROCESS_COMPLETED = 3
    }

    interface OemAuthenticationListener {
        fun onAuthenticationSuccess()
        fun onAuthenticationFailed(errorCode: Int, errorMessage: String)
        fun onAuthenticationNotRequired()
        fun onAuthenticationProgress(step: Int, message: String)
    }

    fun startAuthentication()
    fun isAuthenticated(): Boolean
    fun isAuthenticationInProgress(): Boolean
    fun resetAuthenticationState()
}
```

### 4. Integration with BluetoothPlugin

The OEM authentication is automatically integrated into the Bluetooth connection flow:

1. **After Bluetooth GATT connection** and **ring service registration**
2. **OEM authentication process starts automatically**
3. **Device setup continues after successful authentication**

## Authentication Flow

### Step 1: Check OEM Authentication Status

- Determines if the device requires OEM authentication
- If not required, proceeds directly to timestamp sync
- If required, continues to Step 2

### Step 2: Perform OEM Authentication

- Uses the `oem_array` from `configs.xml`
- Matches OEM name with device configuration
- Returns authentication result codes

### Step 3: Timestamp Synchronization

- Syncs device time with phone time
- Required for proper device operation

### Step 4: Device Setup Completion

- Device API initialization
- Connection state updates
- App launch workflow trigger

## Authentication Result Codes

| Code | Constant                                 | Description                            |
| ---- | ---------------------------------------- | -------------------------------------- |
| 0    | `OEM_AUTHENTICATION_SUCCESS`             | Authentication successful              |
| 1    | `OEM_AUTHENTICATION_FAILED_FOR_CHECK_R2` | Invalid OEM configuration              |
| 2    | `OEM_AUTHENTICATION_FAILED_FOR_DECRYPT`  | Decryption error                       |
| 3    | `OEM_AUTHENTICATION_FAILED_FOR_SN_NULL`  | Device serial number is null           |
| 4    | `OEM_AUTHENTICATION_FAILED_START`        | Authentication process failed to start |

## Flutter Event Channel Integration

The OEM authentication process sends events to Flutter via the `nexringEventsChannel`:

### Event Types

#### 1. Authentication Progress

```dart
{
  "type": "oem_authentication_progress",
  "data": {
    "step": 1,
    "message": "Performing OEM authentication...",
    "stepDescription": "Performing OEM authentication",
    "timestamp": 1234567890
  }
}
```

#### 2. Authentication Success

```dart
{
  "type": "device_ready",
  "data": {
    "timestamp": 1234567890,
    "authenticated": true
  }
}
```

#### 3. Authentication Failure

```dart
{
  "type": "oem_authentication_failed",
  "data": {
    "errorCode": 1,
    "errorMessage": "OEM authentication failed - CHECK_R2: Invalid OEM configuration",
    "timestamp": 1234567890
  }
}
```

## Usage Example

### 1. Listen to OEM Authentication Events

```dart
// In your Flutter app
EventChannel('nexring_events').receiveBroadcastStream().listen((event) {
  final data = event['data'];

  switch (event['type']) {
    case 'oem_authentication_progress':
      print('OEM Auth Progress: ${data['stepDescription']}');
      break;

    case 'device_ready':
      print('Device is ready! Authenticated: ${data['authenticated']}');
      // Start using the device
      break;

    case 'oem_authentication_failed':
      print('OEM Auth Failed: ${data['errorMessage']}');
      // Handle authentication failure
      break;
  }
});
```

### 2. Check Authentication Status

```dart
// Check if device is authenticated before performing operations
if (isDeviceAuthenticated) {
  // Perform device operations
  startHeartRateMeasurement();
} else {
  print('Device not authenticated yet');
}
```

## Troubleshooting

### Common Issues

#### 1. Authentication Always Fails

- **Check**: Verify `oem_array` in `configs.xml` matches device configuration
- **Solution**: Contact device manufacturer for correct OEM name

#### 2. Device Not Responding After Connection

- **Check**: Ensure OEM authentication completed successfully
- **Solution**: Check logs for authentication errors

#### 3. ProGuard Obfuscation Issues

- **Check**: Verify ProGuard rules include all necessary classes
- **Solution**: Update ProGuard rules with latest V1.4.0 configurations

### Debug Logging

Enable debug logging to troubleshoot authentication issues:

```kotlin
// In OemAuthenticationManager
Log.d(TAG, "OEM authentication result: $authResult")
Log.e(TAG, "Authentication error: $errorMessage")
```

## Important Notes

1. **OEM authentication is NOT enabled by default** on devices unless specifically requested
2. **Authentication must complete** before any device commands can be executed
3. **The `oem_array` configuration** is critical for successful authentication
4. **V1.4.0 changes**: APK signature verification is no longer required by default
5. **Device compatibility**: Some features may require specific device models

## Migration from V1.2.7

If upgrading from V1.2.7:

1. **Update ProGuard rules** with V1.4.0 configurations
2. **Replace oemCerti references** with oemAuth
3. **Add external dependencies** for ECG and sleep staging algorithms
4. **Update OEM authentication flow** to use new manager class

## Support

For OEM authentication issues:

1. **Check device configuration** with manufacturer
2. **Verify `oem_array` values** match device programming
3. **Review authentication logs** for specific error codes
4. **Contact technical support** with error details and device information

## References

- [NexRing Android SDK Guide V1.4.0](Documentation/AndroidSDKGuide.md)
- [Demo App Implementation](demo-android/NexRingSdkDemo/)
- [SDK API Documentation](Documentation/)
