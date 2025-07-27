# PPG (Photoplethysmography) Implementation Guide

## Overview

This guide explains how to implement PPG reading functionality for the NexRing smart ring on Android using the Flutter framework. The implementation includes real-time heart rate, SpO2 (blood oxygen saturation), and HRV (Heart Rate Variability) monitoring.

## Architecture

The PPG implementation follows a layered architecture:

1. **Android Native Layer** (`BluetoothPlugin.kt`)

   - Implements the `OnPPGReadingsListener` interface
   - Handles communication with the NexRing SDK
   - Sends PPG events to Flutter via EventChannel

2. **Flutter Service Layer** (`bluetooth_service.dart`)

   - Provides high-level PPG API
   - Manages PPG event streams
   - Handles platform-specific implementations

3. **UI Layer** (`ppg_test_screen.dart`)
   - Demonstrates PPG functionality
   - Shows real-time readings and history
   - Provides user controls

## Key Components

### 1. Android Implementation (`BluetoothPlugin.kt`)

#### PPG Event Channel

```kotlin
static const EventChannel _ppgChannel = EventChannel('bluetooth_ppg')
```

#### PPG Readings Listener

```kotlin
private val ppgReadingsListenerImpl = object : OnPPGReadingsListener {
    override fun onTakePPGReadingsStarted() {
        // PPG readings started
        sendPPGEvent("started", null)
    }

    override fun onCallbackPPGReadings(state: Int, spo2: Int?, heartRate: Int, hrv: Int) {
        // Real-time PPG data received
        val readingsData = mapOf(
            "state" to state,
            "spo2" to spo2,
            "heartRate" to heartRate,
            "hrv" to hrv,
            "timestamp" to System.currentTimeMillis()
        )
        sendPPGEvent("readings", readingsData)
    }

    override fun onTakePPGReadingsError(errorCode: Int) {
        // Error handling
        val errorData = mapOf("errorCode" to errorCode)
        sendPPGEvent("error", errorData)
    }
}
```

#### PPG Methods

- `startPPGReadings(onlyHeartRate: Boolean)` - Start PPG measurements
- `stopPPGReadings()` - Stop PPG measurements
- `isPPGReadingActive()` - Check if PPG is active

### 2. Flutter Service (`bluetooth_service.dart`)

#### PPG Event Stream

```dart
Stream<Map<String, dynamic>> get ppgEventStream => _ppgEventController.stream;
```

#### PPG Methods

```dart
Future<bool> startPPGReadings({bool onlyHeartRate = false})
Future<bool> stopPPGReadings()
Future<bool> isPPGReadingActive()
```

### 3. UI Implementation (`ppg_test_screen.dart`)

The test screen provides:

- Real-time PPG status indicators
- Start/Stop controls for heart rate only or heart rate + SpO2
- Live display of current readings
- History of last 10 readings

## Usage

### 1. Initialize PPG Listener

The PPG listener is automatically set up when the ring service is registered:

```kotlin
private fun setupPPGReadingsListener() {
    val manager = NexRingManager.get()
    manager.healthApi().setOnPPGReadingsListener(ppgReadingsListenerImpl)
}
```

### 2. Start PPG Readings

```dart
// Start heart rate only
await bluetoothService.startPPGReadings(onlyHeartRate: true);

// Start heart rate + SpO2
await bluetoothService.startPPGReadings(onlyHeartRate: false);
```

### 3. Listen to PPG Events

```dart
bluetoothService.ppgEventStream.listen((event) {
  switch (event['type']) {
    case 'started':
      // PPG readings started
      break;
    case 'readings':
      final data = event['data'];
      final heartRate = data['heartRate'];
      final spo2 = data['spo2'];
      final hrv = data['hrv'];
      // Update UI with readings
      break;
    case 'error':
      // Handle error
      break;
  }
});
```

### 4. Stop PPG Readings

```dart
await bluetoothService.stopPPGReadings();
```

## PPG Data Structure

### Reading Event

```json
{
  "type": "readings",
  "data": {
    "state": 2,
    "spo2": 98,
    "heartRate": 72,
    "hrv": 45,
    "timestamp": 1703123456789
  }
}
```

### State Values

- `0` - Not started
- `1` - Measuring
- `2` - Valid readings

### Error Codes

- `1` - Command failed
- `2` - OEM authentication failed
- `3` - Ring is actively measuring
- `4` - Ring is in workout mode
- `5` - Ring is performing APP-initiated measurement
- `6` - Parameter error

## Testing

### 1. Run the Test Screen

Navigate to the PPG test screen to test the functionality:

```dart
Navigator.push(
  context,
  MaterialPageRoute(builder: (context) => const PPGTestScreen()),
);
```

### 2. Test Scenarios

1. **Heart Rate Only**: Start PPG with `onlyHeartRate: true`
2. **Heart Rate + SpO2**: Start PPG with `onlyHeartRate: false`
3. **Error Handling**: Test with disconnected device
4. **Real-time Updates**: Monitor live readings
5. **History**: Check reading history

## Requirements

### Android Permissions

```xml
<uses-permission android:name="android.permission.BLUETOOTH_SCAN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
```

### Device Requirements

- NexRing device must be connected
- Ring service must be registered
- Device must support PPG functionality

## Troubleshooting

### Common Issues

1. **PPG not starting**

   - Check device connection
   - Verify ring service registration
   - Ensure device supports PPG

2. **No readings received**

   - Check PPG listener setup
   - Verify event channel connection
   - Monitor Android logs for errors

3. **Inconsistent readings**
   - Ensure proper finger placement
   - Check for motion artifacts
   - Verify device firmware version

### Debug Logs

Enable debug logging to troubleshoot issues:

```kotlin
println("BluetoothPlugin: PPG readings started")
println("BluetoothPlugin: PPG readings callback - state: $state, spo2: $spo2, heartRate: $heartRate, hrv: $hrv")
```

## Future Enhancements

1. **Raw PPG Data**: Implement raw PPG data streaming
2. **Advanced Analytics**: Add HRV analysis and trends
3. **Background Monitoring**: Enable PPG in background
4. **Data Export**: Export PPG data to files
5. **Custom Algorithms**: Implement custom PPG processing

## References

- [NexRing Android SDK Guide](Documentation/AndroidSDKGuide.md)
- [OnPPGReadingsListener Interface Documentation](Documentation/AndroidSDKGuide.md#210-interface-onppgreadingslistener)
- [HealthApi Interface Documentation](Documentation/AndroidSDKGuide.md#24-interface-healthapi)
