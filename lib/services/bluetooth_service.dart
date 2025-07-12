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
        _discoveredDevices = event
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
        // iOS implementation will be UI-only for now
        return true;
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
        // iOS implementation will be UI-only for now
        return false;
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
        // iOS implementation will be UI-only for now
        return false;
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
        // iOS implementation will be UI-only for now
        return false;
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
        // iOS implementation will be UI-only for now
        return false;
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
        // iOS implementation will be UI-only for now
        _isScanning = true;
        // Simulate scan results for UI testing
        _simulateIOSScanResults();
        return true;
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
        // iOS implementation will be UI-only for now
        _isScanning = false;
        return true;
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
        // iOS implementation will be UI-only for now
        _currentConnectionState = ConnectionState.connecting;
        _connectionStateController.add(_currentConnectionState);

        // Simulate connection for UI testing
        Future.delayed(const Duration(seconds: 2), () {
          _currentConnectionState = ConnectionState.connected;
          _connectionStateController.add(_currentConnectionState);
        });
        return true;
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
        // iOS implementation will be UI-only for now
        _currentConnectionState = ConnectionState.disconnected;
        _connectionStateController.add(_currentConnectionState);
        return true;
      }
      return false;
    } catch (e) {
      print('Error disconnecting from device: $e');
      return false;
    }
  }

  /// Get connected device information
  Future<Map<String, dynamic>?> getConnectedDevice() async {
    try {
      if (Platform.isAndroid) {
        final result = await _channel.invokeMethod('getConnectedDevice');
        return result;
      } else if (Platform.isIOS) {
        // iOS implementation will be UI-only for now
        return null;
      }
      return null;
    } catch (e) {
      print('Error getting connected device: $e');
      return null;
    }
  }

  /// Simulate iOS scan results for UI testing
  void _simulateIOSScanResults() {
    final mockDevices = [
      BluetoothDevice(
        id: 'mock-device-1',
        name: 'LinkHealth Ring',
        rssi: -45,
        isConnectable: true,
      ),
      BluetoothDevice(
        id: 'mock-device-2',
        name: 'NexRing Pro',
        rssi: -67,
        isConnectable: true,
      ),
      BluetoothDevice(
        id: 'mock-device-3',
        name: 'SmartRing X1',
        rssi: -89,
        isConnectable: false,
      ),
    ];

    _discoveredDevices = mockDevices;
    _scanResultsController.add(_discoveredDevices);

    // Stop scanning after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      _isScanning = false;
    });
  }

  /// Dispose resources
  void dispose() {
    _bluetoothStateController.close();
    _scanResultsController.close();
    _connectionStateController.close();
  }
}
