# Bluetooth Setup Documentation

## Overview

This document describes the Bluetooth connectivity implementation for the LinkHealth ring application. The implementation provides a platform-agnostic interface for scanning, connecting, and managing Bluetooth devices with native Android support using the NexRing SDK and iOS UI-only implementation.

## Architecture

### Components

1. **BluetoothService** (`lib/services/bluetooth_service.dart`)

   - Platform-agnostic service layer
   - Handles method channel communication
   - Manages Bluetooth state and device discovery

2. **BluetoothProvider** (`lib/providers/bluetooth_provider.dart`)

   - State management using Provider pattern
   - Exposes Bluetooth functionality to UI
   - Handles connection state and device information

3. **ConnectScreen** (`lib/screens/connect_screen.dart`)

   - UI for device scanning and connection
   - Real-time device discovery
   - Connection management interface

4. **Android Native Plugin** (`android/app/src/main/kotlin/com/example/linkhealth/BluetoothPlugin.kt`)
   - Native Android implementation using NexRing SDK
   - Method channel handlers
   - Bluetooth LE scanning and GATT connection management

## Implementation Details

### Android Implementation

#### Permissions

The following permissions are required in `AndroidManifest.xml`:

```xml
<!-- Bluetooth permissions for Android < 12 -->
<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30" />

<!-- Bluetooth permissions for Android 12+ -->
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />

<!-- Location permission required for Bluetooth scanning -->
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
```

#### NexRing SDK Integration

The Android implementation uses the NexRing SDK (v1.2.7) for device-specific operations:

- **SDK Location**: `android/sdk/NexRingSDK_v1.2.7_release.aar`
- **Integration**: Standard Android Bluetooth LE APIs for scanning and connection
- **Device Detection**: Filters for NexRing, LinkHealth, and Ring devices
- **GATT Communication**: Standard Bluetooth GATT for device communication

#### Native Plugin Features

- Bluetooth LE scanner initialization
- Real device discovery and filtering
- GATT connection management
- Permission handling for Android 12+
- Event channel communication
- Connection state management

#### Current Implementation

- Uses Android Bluetooth LE APIs for scanning and connection
- Integrates with NexRing SDK components
- Real device discovery (no simulation)
- GATT service discovery
- Connection state management

### iOS Implementation

#### Current Status

- UI-only implementation
- Simulated device discovery
- No native Bluetooth functionality
- Mock connection states for testing

#### Future Implementation

- CoreBluetooth framework integration
- Permission handling
- NexRing SDK integration

## Usage

### Basic Setup

1. **Add Provider to Main App**

```dart
MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => AuthProvider()),
    ChangeNotifierProvider(create: (_) => BluetoothProvider()),
  ],
  child: MaterialApp(...),
)
```

2. **Initialize Bluetooth Service**

```dart
final bluetoothProvider = context.read<BluetoothProvider>();
await bluetoothProvider.checkAndRequestPermissions();
```

3. **Start Device Scanning**

```dart
await bluetoothProvider.startScan();
```

4. **Connect to Device**

```dart
final device = bluetoothProvider.discoveredDevices.first;
await bluetoothProvider.connectToDevice(device);
```

### UI Integration

#### Connect Screen

```dart
Navigator.of(context).push(
  MaterialPageRoute(
    builder: (context) => const ConnectScreen(),
  ),
);
```

#### Dashboard Integration

The dashboard automatically shows connection status and provides a button to manage connections.

## State Management

### Bluetooth States

- `unknown`: Initial state
- `unavailable`: Bluetooth not available
- `unauthorized`: Permissions not granted
- `turningOn`: Bluetooth turning on
- `on`: Bluetooth enabled
- `turningOff`: Bluetooth turning off
- `off`: Bluetooth disabled

### Connection States

- `disconnected`: No active connection
- `connecting`: Attempting to connect
- `connected`: Successfully connected
- `disconnecting`: Attempting to disconnect

### Provider Methods

#### Core Methods

- `initialize()`: Initialize Bluetooth service
- `checkAndRequestPermissions()`: Handle permissions
- `startScan()`: Begin device discovery
- `stopScan()`: Stop device discovery
- `connectToDevice(device)`: Connect to specific device
- `disconnect()`: Disconnect current device

#### Utility Methods

- `getConnectionStatusText()`: Human-readable status
- `getBluetoothStateText()`: Bluetooth state text
- `getSignalStrengthIndicator(rssi)`: Signal strength display
- `getTimeSinceLastSync()`: Last sync time

## NexRing SDK Integration

### Current Status

- SDK files included in project (`android/sdk/NexRingSDK_v1.2.7_release.aar`)
- Basic integration implemented
- Real device scanning and connection
- GATT service discovery

### Implementation Details

#### Android

1. **SDK Integration**

```kotlin
// SDK is included as AAR dependency
implementation(project(":sdk"))
```

2. **Device Scanning**

```kotlin
// Use Android Bluetooth LE APIs
bluetoothLeScanner?.startScan(null, scanSettings, scanCallback)
```

3. **Connection Management**

```kotlin
// Use GATT for connection
bluetoothGatt = device.connectGatt(context, false, gattCallback)
```

4. **Device Detection**

```kotlin
// Filter for NexRing devices
val isNexRingDevice = device.name?.contains("NexRing", ignoreCase = true) == true ||
                     device.name?.contains("LinkHealth", ignoreCase = true) == true ||
                     device.name?.contains("Ring", ignoreCase = true) == true
```

#### iOS

1. **SDK Framework Integration** (Planned)
2. **Permission Handling** (Planned)
3. **Device Discovery** (Planned)
4. **Connection Management** (Planned)

## Testing

### Android Testing

- Real device required for Bluetooth functionality
- Emulator limitations for Bluetooth features
- Permission testing on different Android versions
- Test with actual NexRing devices

### iOS Testing

- Simulator supports UI testing
- Real device required for Bluetooth functionality
- Permission testing on different iOS versions

### Real Device Testing

The implementation now supports real device discovery:

- NexRing devices
- LinkHealth rings
- Other smart ring devices

## Error Handling

### Common Errors

1. **Bluetooth Unavailable**

   - Check device Bluetooth capability
   - Handle gracefully in UI

2. **Permission Denied**

   - Request permissions again
   - Show user guidance

3. **Connection Failed**

   - Retry mechanism
   - User feedback

4. **Device Not Found**
   - Extend scan time
   - User guidance for device setup

## Future Enhancements

### Phase 1: Complete SDK Integration

- [x] Basic NexRing SDK integration for Android
- [x] Real device discovery and connection
- [ ] Full SDK API utilization
- [ ] iOS native Bluetooth implementation

### Phase 2: Advanced Features

- [ ] Automatic reconnection
- [ ] Background scanning
- [ ] Device pairing management
- [ ] Firmware update support

### Phase 3: Data Synchronization

- [ ] Health data retrieval
- [ ] Real-time data streaming
- [ ] Data storage and management
- [ ] Sync scheduling

## Troubleshooting

### Common Issues

1. **Bluetooth Not Working on Android**

   - Check permissions in settings
   - Verify Bluetooth is enabled
   - Restart the app

2. **No Devices Found**

   - Ensure device is in pairing mode
   - Check device proximity
   - Restart Bluetooth on device

3. **Connection Drops**
   - Check device battery
   - Verify device proximity
   - Restart connection

### Debug Information

Enable debug logging for troubleshooting:

```dart
// Add to BluetoothService
print('Bluetooth state: $_currentBluetoothState');
print('Connection state: $_currentConnectionState');
```

## Security Considerations

1. **Permission Management**

   - Request only necessary permissions
   - Handle permission denials gracefully
   - Provide clear permission explanations

2. **Data Security**

   - Encrypt sensitive data
   - Secure device communication
   - Implement proper authentication

3. **Privacy**
   - Minimize data collection
   - User consent for data sharing
   - Clear privacy policy

## Performance Optimization

1. **Scan Optimization**

   - Limit scan duration
   - Implement scan intervals
   - Filter devices by criteria

2. **Connection Management**

   - Implement connection pooling
   - Handle multiple devices
   - Optimize reconnection logic

3. **Memory Management**
   - Dispose resources properly
   - Limit cached devices
   - Monitor memory usage

## Version History

### Iteration 0: Initial Implementation

- Basic Bluetooth service structure
- Platform-agnostic interface
- Mock data for testing

### Iteration 1: Previous Implementation

- Android native plugin with simulation
- iOS UI implementation
- State management with Provider
- Connect screen with device discovery

### Iteration 2: Current Implementation

- Real NexRing SDK integration
- Android Bluetooth LE APIs
- Real device discovery and connection
- GATT service management
- Enhanced error handling and logging

### Iteration 3: Planned

- Full SDK API utilization
- iOS native implementation
- Advanced device features
- Data synchronization
