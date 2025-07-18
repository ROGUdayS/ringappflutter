import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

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

  // Stream controllers
  final StreamController<BluetoothState> _bluetoothStateController =
      StreamController<BluetoothState>.broadcast();
  final StreamController<List<BluetoothDevice>> _scanResultsController =
      StreamController<List<BluetoothDevice>>.broadcast();
  final StreamController<ConnectionState> _connectionStateController =
      StreamController<ConnectionState>.broadcast();

  // Streams
  Stream<BluetoothState> get bluetoothStateStream =>
      _bluetoothStateController.stream;
  Stream<List<BluetoothDevice>> get scanResultsStream =>
      _scanResultsController.stream;
  Stream<ConnectionState> get connectionStateStream =>
      _connectionStateController.stream;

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

    // Listen to connection state changes
    _connectionChannel.receiveBroadcastStream().listen((dynamic event) {
      final state = _parseConnectionState(event);
      _currentConnectionState = state;
      _connectionStateController.add(state);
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
        final result = await _channel.invokeMethod('initialize');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error initializing Bluetooth service: $e');
      return false;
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
        final result = await _channel.invokeMethod('requestPermissions');
        return result ?? false;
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
        final result = await _channel.invokeMethod('forceRequestPermissions');
        return result ?? false;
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
        final result = await _channel.invokeMethod('startScan');
        return result ?? false;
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
        final result = await _channel.invokeMethod('stopScan');
        _isScanning = false;
        return result ?? false;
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
        final result = await _channel.invokeMethod('connect', {
          'deviceId': deviceId,
        });
        return result ?? false;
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
        final result = await _channel.invokeMethod('disconnect');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error disconnecting from device: $e');
      return false;
    }
  }

  /// Set auto-reconnection enabled/disabled
  Future<bool> setAutoReconnectEnabled(bool enabled) async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('setAutoReconnectEnabled', {
          'enabled': enabled,
        });
        return result ?? false;
      } else if (Platform.isIOS) {
        // iOS doesn't support auto-reconnection yet
        return false;
      }
      return false;
    } catch (e) {
      print('Error setting auto-reconnect: $e');
      return false;
    }
  }

  /// Check if auto-reconnection is enabled
  Future<bool> isAutoReconnectEnabled() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('isAutoReconnectEnabled');
        return result ?? false;
      } else if (Platform.isIOS) {
        // iOS doesn't support auto-reconnection yet
        return false;
      }
      return false;
    } catch (e) {
      print('Error checking auto-reconnect status: $e');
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
        final result = await _channel.invokeMethod('getConnectedDevice');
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
        await _channel.invokeMethod('refreshDeviceInfo');
      }
    } catch (e) {
      print('Error refreshing device info: $e');
    }
  }

  /// Test method to verify plugin is working
  Future<String?> testPlugin() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('test');
        return result;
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
        await _channel.invokeMethod('rebootDevice');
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
        await _channel.invokeMethod('shutdownDevice');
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
        await _channel.invokeMethod('factoryResetDevice');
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
        await _channel.invokeMethod('bindNewDevice');
      }
    } catch (e) {
      print('Error binding new device: $e');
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
        final result = await _channel.invokeMethod('checkFirmwareUpdate');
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
        await _channel.invokeMethod('startFirmwareUpgrade', {
          'filePath': filePath,
        });
      }
    } catch (e) {
      print('Error starting firmware upgrade: $e');
    }
  }

  /// Start the Android foreground Bluetooth service
  Future<bool> startForegroundService() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('startForegroundService');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error starting foreground service: $e');
      return false;
    }
  }

  /// Stop the Android foreground Bluetooth service
  Future<bool> stopForegroundService() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('stopForegroundService');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error stopping foreground service: $e');
      return false;
    }
  }

  /// Check if the foreground service is running
  Future<bool> isForegroundServiceRunning() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod(
          'isForegroundServiceRunning',
        );
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error checking foreground service status: $e');
      return false;
    }
  }

  /// Get the connection state from the foreground service
  Future<String?> getServiceConnectionState() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getServiceConnectionState');
        return result;
      }
      return null;
    } catch (e) {
      print('Error getting service connection state: $e');
      return null;
    }
  }

  /// Get the connected device from the foreground service
  Future<String?> getServiceConnectedDevice() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getServiceConnectedDevice');
        return result;
      }
      return null;
    } catch (e) {
      print('Error getting service connected device: $e');
      return null;
    }
  }

  /// Connect to a device via the foreground service
  Future<bool> connectViaService(String deviceId) async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('connectViaService', {
          'deviceId': deviceId,
        });
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error connecting via service: $e');
      return false;
    }
  }

  /// Disconnect from device via the foreground service
  Future<bool> disconnectViaService() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('disconnectViaService');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error disconnecting via service: $e');
      return false;
    }
  }

  /// Get background health data collected by the service
  Future<Map<String, dynamic>?> getBackgroundHealthData() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getBackgroundHealthData');
        if (result is Map) {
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
      print('Error getting background health data: $e');
      return null;
    }
  }

  /// Get background sleep data collected by the service
  Future<Map<String, dynamic>?> getBackgroundSleepData() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getBackgroundSleepData');
        if (result is Map) {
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
      print('Error getting background sleep data: $e');
      return null;
    }
  }

  /// Dispose resources
  void dispose() {
    _bluetoothStateController.close();
    _scanResultsController.close();
    _connectionStateController.close();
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
