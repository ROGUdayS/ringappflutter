import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'binding_service.dart';
import 'nexring_service.dart';

enum BluetoothState {
  unknown,
  unavailable,
  unauthorized,
  turningOn,
  on,
  turningOff,
  off,
}

enum ConnectionState { disconnected, connecting, connected, disconnecting }

class BluetoothDevice {
  final String id;
  final String name;
  final int rssi;
  final bool isConnectable;
  final int? color;
  final int? size;
  final int? batteryState;
  final int? batteryLevel;
  final int? generation;

  BluetoothDevice({
    required this.id,
    required this.name,
    required this.rssi,
    required this.isConnectable,
    this.color,
    this.size,
    this.batteryState,
    this.batteryLevel,
    this.generation,
  });

  factory BluetoothDevice.fromMap(Map<String, dynamic> map) {
    try {
      return BluetoothDevice(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? 'Unknown Device',
        rssi: (map['rssi'] is int) ? map['rssi'] : -100,
        isConnectable: map['isConnectable'] == true,
        color: map['color'] as int?,
        size: map['size'] as int?,
        batteryState: map['batteryState'] as int?,
        batteryLevel: map['batteryLevel'] as int?,
        generation: map['generation'] as int?,
      );
    } catch (e) {
      print('BluetoothService: Error parsing device map: $e');
      return BluetoothDevice(
        id: 'error-device',
        name: 'Error Device',
        rssi: -100,
        isConnectable: false,
      );
    }
  }
}

class BluetoothService {
  static const MethodChannel _channel = MethodChannel('bluetooth_service');
  static const EventChannel _stateChannel = EventChannel('bluetooth_state');
  static const EventChannel _scanChannel = EventChannel('bluetooth_scan');
  static const EventChannel _connectionChannel = EventChannel(
    'bluetooth_connection',
  );

  // Binding service for persistent binding state
  final BindingService _bindingService = BindingService();

  // NexRing service for iOS
  final NexRingService _nexRingService = NexRingService();

  // Stream controllers
  final StreamController<BluetoothState> _bluetoothStateController =
      StreamController<BluetoothState>.broadcast();
  final StreamController<List<BluetoothDevice>> _scanResultsController =
      StreamController<List<BluetoothDevice>>.broadcast();
  final StreamController<ConnectionState> _connectionStateController =
      StreamController<ConnectionState>.broadcast();
  final StreamController<Map<String, dynamic>> _connectionEventController =
      StreamController<Map<String, dynamic>>.broadcast();

  // Streams
  Stream<BluetoothState> get bluetoothStateStream =>
      _bluetoothStateController.stream;
  Stream<List<BluetoothDevice>> get scanResultsStream =>
      _scanResultsController.stream;
  Stream<ConnectionState> get connectionStateStream =>
      _connectionStateController.stream;
  Stream<Map<String, dynamic>> get connectionEventStream =>
      _connectionEventController.stream;

  // Current state
  BluetoothState _currentBluetoothState = BluetoothState.unknown;
  ConnectionState _currentConnectionState = ConnectionState.disconnected;
  List<BluetoothDevice> _discoveredDevices = [];
  bool _isScanning = false;

  // Getters
  BluetoothState get currentBluetoothState => _currentBluetoothState;
  ConnectionState get currentConnectionState => _currentConnectionState;
  List<BluetoothDevice> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);
  bool get isScanning => _isScanning;

  BluetoothService() {
    _initializeChannels();
  }

  void _initializeChannels() {
    // Listen to Bluetooth state changes
    _stateChannel.receiveBroadcastStream().listen((dynamic event) {
      final state = _parseBluetoothState(event);
      _currentBluetoothState = state;
      _bluetoothStateController.add(state);
    });

    // Listen to scan results
    _scanChannel.receiveBroadcastStream().listen((dynamic event) {
      if (event is List) {
        List<BluetoothDevice> allDevices = event
            .map((device) {
              // Convert Map<Object?, Object?> to Map<String, dynamic>
              if (device is Map) {
                final Map<String, dynamic> convertedMap = {};
                device.forEach((key, value) {
                  convertedMap[key.toString()] = value;
                });
                return BluetoothDevice.fromMap(convertedMap);
              } else {
                return null;
              }
            })
            .where((device) => device != null)
            .cast<BluetoothDevice>()
            .toList();

        // Apply platform-specific filtering
        _discoveredDevices = _filterDevicesByPlatform(allDevices);
        _scanResultsController.add(_discoveredDevices);
      }
    });

    // Listen to connection state changes and battery updates
    _connectionChannel.receiveBroadcastStream().listen((dynamic event) {
      if (event is Map) {
        final eventType = event['type'] as String?;

        if (eventType == 'batteryUpdate') {
          // Handle battery update
          final batteryLevel = event['batteryLevel'] as int?;
          final batteryState = event['batteryState'] as int?;
          final deviceId = event['deviceId'] as String?;

          print(
            'BluetoothService: Battery update - Level: $batteryLevel%, State: $batteryState, Device: $deviceId',
          );

          // Send battery update to connection event stream
          _connectionEventController.add(Map<String, dynamic>.from(event));
        } else if (eventType == 'connectionState') {
          // Handle custom connection states
          final state = event['state'] as String?;
          if (state == 'ready_to_connect') {
            print('BluetoothService: Received ready_to_connect state');
            _connectionEventController.add(Map<String, dynamic>.from(event));
          } else {
            // Handle standard connection states
            final connectionState = _parseConnectionState(state);
            _currentConnectionState = connectionState;
            _connectionStateController.add(connectionState);
          }
        } else {
          // Handle standard connection states (string events)
          final state = _parseConnectionState(event);
          _currentConnectionState = state;
          _connectionStateController.add(state);
        }
      } else {
        // Handle string events (legacy format)
        final state = _parseConnectionState(event);
        _currentConnectionState = state;
        _connectionStateController.add(state);
      }
    });
  }

  BluetoothState _parseBluetoothState(dynamic state) {
    switch (state) {
      case 'unknown':
        return BluetoothState.unknown;
      case 'unavailable':
        return BluetoothState.unavailable;
      case 'unauthorized':
        return BluetoothState.unauthorized;
      case 'turningOn':
        return BluetoothState.turningOn;
      case 'on':
        return BluetoothState.on;
      case 'turningOff':
        return BluetoothState.turningOff;
      case 'off':
        return BluetoothState.off;
      default:
        return BluetoothState.unknown;
    }
  }

  ConnectionState _parseConnectionState(dynamic state) {
    switch (state) {
      case 'disconnected':
        return ConnectionState.disconnected;
      case 'connecting':
        return ConnectionState.connecting;
      case 'connected':
        return ConnectionState.connected;
      case 'disconnecting':
        return ConnectionState.disconnecting;
      default:
        return ConnectionState.disconnected;
    }
  }

  /// Initialize Bluetooth service
  Future<bool> initialize() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('initialize');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.initialize();
        return result;
      }
      return false;
    } catch (e) {
      print('Error initializing Bluetooth service: $e');
      return false;
    }
  }

  /// Get current connection state
  Future<Map<String, dynamic>?> getConnectionState() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getConnectionState');
        if (result is Map) {
          // Convert Map<Object?, Object?> to Map<String, dynamic>
          final Map<String, dynamic> convertedMap = {};
          result.forEach((key, value) {
            convertedMap[key.toString()] = value;
          });
          return convertedMap;
        }
        return null;
      }
      return null;
    } catch (e) {
      print('Error getting connection state: $e');
      return null;
    }
  }

  /// Check if Bluetooth is available
  Future<bool> isAvailable() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('isAvailable');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _channel.invokeMethod('isAvailable');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error checking Bluetooth availability: $e');
      return false;
    }
  }

  /// Check if permissions are granted
  Future<bool> hasPermissions() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('hasPermissions');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _channel.invokeMethod('hasPermissions');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error checking Bluetooth permissions: $e');
      return false;
    }
  }

  /// Request Bluetooth permissions
  Future<bool> requestPermissions() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('requestPermissions');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.requestBluetoothPermission();
        return result;
      }
      return false;
    } catch (e) {
      print('Error requesting Bluetooth permissions: $e');
      return false;
    }
  }

  /// Force request Bluetooth permissions (shows dialog even if already granted)
  Future<bool> forceRequestPermissions() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('forceRequestPermissions');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.requestBluetoothPermission();
        return result;
      }
      return false;
    } catch (e) {
      print('Error force requesting Bluetooth permissions: $e');
      return false;
    }
  }

  /// Start scanning for Bluetooth devices
  Future<bool> startScan() async {
    try {
      if (Platform.isAndroid) {
        _isScanning = true;
        _discoveredDevices.clear();
        final result = await _channel.invokeMethod('startScan');
        return result ?? false;
      } else if (Platform.isIOS) {
        _isScanning = true;
        _discoveredDevices.clear();
        final result = await _nexRingService.startScan();
        return result;
      }
      return false;
    } catch (e) {
      print('Error starting Bluetooth scan: $e');
      _isScanning = false;
      return false;
    }
  }

  /// Stop scanning for Bluetooth devices
  Future<bool> stopScan() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('stopScan');
        _isScanning = false;
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.stopScan();
        _isScanning = false;
        return result;
      }
      return false;
    } catch (e) {
      print('Error stopping Bluetooth scan: $e');
      _isScanning = false;
      return false;
    }
  }

  /// Connect to a Bluetooth device
  Future<bool> connect(String deviceId) async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('connect', {
          'deviceId': deviceId,
        });
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.connect(deviceId);
        return result;
      }
      return false;
    } catch (e) {
      print('Error connecting to device: $e');
      return false;
    }
  }

  /// Disconnect from the current device
  Future<bool> disconnect() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('disconnect');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.disconnect();
        return result;
      }
      return false;
    } catch (e) {
      print('Error disconnecting from device: $e');
      return false;
    }
  }

  /// Disconnect from device temporarily (keep binding state)
  Future<bool> disconnectDevice() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('disconnectDevice');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _channel.invokeMethod('disconnectDevice');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error disconnecting device: $e');
      return false;
    }
  }

  /// Forget device completely (unbind and clear all data)
  Future<bool> forgetDevice() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('forgetDevice');
        if (result == true) {
          // Also clear Flutter-side binding data
          await _bindingService.unbindDevice();
        }
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _channel.invokeMethod('forgetDevice');
        if (result == true) {
          // Also clear Flutter-side binding data
          await _bindingService.unbindDevice();
        }
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error forgetting device: $e');
      return false;
    }
  }

  /// Start real-time battery monitoring
  Future<bool> startBatteryMonitoring() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('startBatteryMonitoring');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.startBatteryMonitoring();
        return result;
      }
      return false;
    } catch (e) {
      print('Error starting battery monitoring: $e');
      return false;
    }
  }

  /// Manually request battery status from device
  Future<bool> requestBatteryStatus() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('requestBatteryStatus');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.requestBatteryStatus();
        return result;
      }
      return false;
    } catch (e) {
      print('Error requesting battery status: $e');
      return false;
    }
  }

  /// Stop real-time battery monitoring
  Future<bool> stopBatteryMonitoring() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('stopBatteryMonitoring');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.stopBatteryMonitoring();
        return result;
      }
      return false;
    } catch (e) {
      print('Error stopping battery monitoring: $e');
      return false;
    }
  }

  /// Get connected device information
  Future<Map<String, dynamic>?> getConnectedDevice() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getConnectedDevice');
        print('BluetoothService: getConnectedDevice result: $result');

        // Convert Map<Object?, Object?> to Map<String, dynamic>
        if (result is Map) {
          final Map<String, dynamic> convertedMap = {};
          result.forEach((key, value) {
            convertedMap[key.toString()] = value;
          });
          return convertedMap;
        }
        return null;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.getConnectedDevice();
        return result;
      }
      return null;
    } catch (e) {
      print('Error getting connected device: $e');
      return null;
    }
  }

  /// Refresh device information
  Future<void> refreshDeviceInfo() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('refreshDeviceInfo');
      } else if (Platform.isIOS) {
        await _nexRingService.refreshDeviceInfo();
      }
    } catch (e) {
      print('Error refreshing device info: $e');
    }
  }

  /// Get device information (iOS only)
  Future<Map<String, dynamic>?> getDeviceInfo() async {
    try {
      if (Platform.isIOS) {
        final result = await _nexRingService.getDeviceInfo();
        return result;
      }
      return null;
    } catch (e) {
      print('Error getting device info: $e');
      return null;
    }
  }

  /// Get battery information
  Future<Map<String, dynamic>?> getBatteryInfo() async {
    try {
      if (Platform.isIOS) {
        final result = await _nexRingService.getBatteryInfo();
        return result;
      } else if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getBatteryInfo');
        // Ensure proper type casting
        if (result is Map) {
          return Map<String, dynamic>.from(result);
        }
        return null;
      }
      return null;
    } catch (e) {
      print('Error getting battery info: $e');
      return null;
    }
  }

  /// Ensure ring service is registered (Android only)
  Future<void> ensureRingServiceRegistered() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('ensureRingServiceRegistered');
        print('BluetoothService: Ring service registration ensured');
      }
    } catch (e) {
      print('Error ensuring ring service registration: $e');
    }
  }

  /// Test method to verify plugin is working
  Future<String?> testPlugin() async {
    try {
      if (Platform.isIOS) {
        // For iOS, we'll test the NexRingService instead
        final result = await _nexRingService.initialize();
        return result
            ? 'NexRingService is working!'
            : 'NexRingService failed to initialize';
      }
      return null;
    } catch (e) {
      print('Error testing plugin: $e');
      return null;
    }
  }

  /// Test SDK functionality
  Future<bool> testSDK() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('testSDK');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error testing SDK: $e');
      return false;
    }
  }

  /// Device Management Methods
  Future<void> rebootDevice() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('rebootDevice');
      } else if (Platform.isIOS) {
        await _nexRingService.rebootDevice();
      }
    } catch (e) {
      print('Error rebooting device: $e');
    }
  }

  Future<void> shutdownDevice() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('shutdownDevice');
      } else if (Platform.isIOS) {
        await _nexRingService.shutdownDevice();
      }
    } catch (e) {
      print('Error shutting down device: $e');
    }
  }

  Future<void> factoryResetDevice() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('factoryResetDevice');
      } else if (Platform.isIOS) {
        await _nexRingService.factoryResetDevice();
      }
    } catch (e) {
      print('Error factory resetting device: $e');
    }
  }

  Future<void> bindNewDevice() async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('bindNewDevice');
      } else if (Platform.isIOS) {
        await _nexRingService.bindDevice();
      }
    } catch (e) {
      print('Error binding new device: $e');
    }
  }

  /// Check if device is bound
  Future<bool> isDeviceBound(String deviceId) async {
    return await _bindingService.isDeviceBound(deviceId);
  }

  /// Get bound device information
  Future<Map<String, dynamic>?> getBoundDeviceInfo() async {
    return await _bindingService.getBindingInfo();
  }

  /// Bind device and persist binding state
  Future<bool> bindDevice(String deviceId, String deviceName) async {
    try {
      // First try to bind via native SDK
      if (Platform.isAndroid) {
        await _channel.invokeMethod('bindNewDevice');
      } else if (Platform.isIOS) {
        await _nexRingService.bindDevice();
      }

      // If successful, persist the binding state
      await _bindingService.bindDevice(deviceId, deviceName);
      print(
        'BluetoothService: Device bound and binding state persisted: $deviceName ($deviceId)',
      );
      return true;
    } catch (e) {
      print('Error binding device: $e');
      return false;
    }
  }

  /// Unbind device and clear binding state
  Future<bool> unbindDevice() async {
    try {
      // First try to unbind via native SDK
      if (Platform.isAndroid) {
        await _channel.invokeMethod('unbindDevice');
      } else if (Platform.isIOS) {
        await _nexRingService.unbindDevice();
      }

      // Clear the binding state
      await _bindingService.unbindDevice();
      print('BluetoothService: Device unbound and binding state cleared');
      return true;
    } catch (e) {
      print('Error unbinding device: $e');
      return false;
    }
  }

  /// Check binding state on device
  Future<bool> checkDeviceBindingState() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('checkBindingState');
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.checkBindingState();
        return result;
      }
      return false;
    } catch (e) {
      print('Error checking device binding state: $e');
      return false;
    }
  }

  /// Attempt to reconnect to a bound device
  Future<bool> attemptReconnectToBoundDevice(String deviceId) async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod(
          'attemptReconnectToBoundDevice',
          {'deviceId': deviceId},
        );
        return result ?? false;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.attemptReconnect();
        return result;
      }
      return false;
    } catch (e) {
      print('Error attempting to reconnect to bound device: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> checkFirmwareUpdate() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('checkFirmwareUpdate');
        if (result is Map) {
          final Map<String, dynamic> convertedMap = {};
          result.forEach((key, value) {
            convertedMap[key.toString()] = value;
          });
          return convertedMap;
        }
        return null;
      } else if (Platform.isIOS) {
        final result = await _nexRingService.checkFirmwareUpdate();
        return result;
      }
      return null;
    } catch (e) {
      print('Error checking firmware update: $e');
      return null;
    }
  }

  /// Start firmware upgrade
  Future<void> startFirmwareUpgrade(String filePath) async {
    try {
      if (Platform.isAndroid) {
        await _channel.invokeMethod('startFirmwareUpgrade', {
          'filePath': filePath,
        });
      } else if (Platform.isIOS) {
        // iOS firmware upgrade is not implemented in NexRingService yet
        print('Firmware upgrade not implemented for iOS');
      }
    } catch (e) {
      print('Error starting firmware upgrade: $e');
    }
  }

  /// Background Service Methods
  /// Start background service to maintain connection when app is closed
  Future<bool> startBackgroundService(
    String deviceId,
    String? deviceName,
  ) async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('startBackgroundService', {
          'deviceId': deviceId,
          'deviceName': deviceName,
        });
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error starting background service: $e');
      return false;
    }
  }

  /// Stop background service
  Future<bool> stopBackgroundService() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('stopBackgroundService');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error stopping background service: $e');
      return false;
    }
  }

  /// Check if background service is running
  Future<bool> isBackgroundServiceRunning() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod(
          'isBackgroundServiceRunning',
        );
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error checking background service status: $e');
      return false;
    }
  }

  /// Get health measurement duration from device
  Future<int?> getHealthMeasurementDuration() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod(
          'getHealthMeasurementDuration',
        );
        return result as int?;
      } else if (Platform.isIOS) {
        return await _nexRingService.getHealthMeasurementDuration();
      }
      return null;
    } catch (e) {
      print('Error getting health measurement duration: $e');
      return null;
    }
  }

  /// Set health measurement duration on device
  Future<bool> setHealthMeasurementDuration(int durationSeconds) async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod(
          'setHealthMeasurementDuration',
          durationSeconds,
        );
        return result ?? false;
      } else if (Platform.isIOS) {
        return await _nexRingService.setHealthMeasurementDuration(
          durationSeconds,
        );
      }
      return false;
    } catch (e) {
      print('Error setting health measurement duration: $e');
      return false;
    }
  }

  /// SDK Connection Workflow Methods
  /// Perform timestamp sync (required after every connection per SDK docs)
  Future<bool> performTimestampSync() async {
    try {
      print('BluetoothService: Performing timestamp sync...');
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('timestampSync');
        final success = result ?? false;
        print('BluetoothService: Timestamp sync result: $success');
        return success;
      } else if (Platform.isIOS) {
        // iOS timestamp sync through NexRingService
        return await _nexRingService.performTimestampSync();
      }
      return false;
    } catch (e) {
      print('BluetoothService: Error performing timestamp sync: $e');
      return false;
    }
  }

  /// Setup automatic data sync after connection (per SDK requirements)
  Future<bool> setupAutomaticDataSync() async {
    try {
      print('BluetoothService: Setting up automatic data sync...');
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('setupAutomaticDataSync');
        final success = result ?? false;
        print('BluetoothService: Automatic data sync setup result: $success');
        return success;
      } else if (Platform.isIOS) {
        // iOS automatic sync setup
        return await _nexRingService.setupAutomaticDataSync();
      }
      return false;
    } catch (e) {
      print('BluetoothService: Error setting up automatic data sync: $e');
      return false;
    }
  }

  /// Dispose resources
  void dispose() {
    _bluetoothStateController.close();
    _scanResultsController.close();
    _connectionStateController.close();
    _nexRingService.dispose();
  }

  /// Filter devices based on platform-specific requirements
  List<BluetoothDevice> _filterDevicesByPlatform(
    List<BluetoothDevice> devices,
  ) {
    if (Platform.isAndroid) {
      // Android: Keep all devices (original behavior)
      return devices;
    } else if (Platform.isIOS) {
      // iOS: Only show SR09_XXXX devices (filter out SR09WC)
      return devices.where((device) {
        final name = device.name;
        if (name.startsWith('SR09_') || name.startsWith('SR09')) {
          // Exclude SR09WC specifically
          return name != 'SR09WC';
        }
        return false;
      }).toList();
    }
    return devices;
  }
}
