import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'binding_service.dart';

class NexRingDevice {
  final String id;
  final String name;
  final int rssi;
  final bool isConnectable;
  final int? color;
  final int? size;
  final int? batteryLevel;
  final bool? isCharging;
  final int? generation;
  final String? firmwareVersion;
  final bool? isBound;
  final bool? isSupportSportMode;
  final bool? isSupportEcg;
  final int? chargeType;
  final String? colorName;
  final String? chargingMode;

  NexRingDevice({
    required this.id,
    required this.name,
    required this.rssi,
    required this.isConnectable,
    this.color,
    this.size,
    this.batteryLevel,
    this.isCharging,
    this.generation,
    this.firmwareVersion,
    this.isBound,
    this.isSupportSportMode,
    this.isSupportEcg,
    this.chargeType,
    this.colorName,
    this.chargingMode,
  });

  factory NexRingDevice.fromMap(Map<String, dynamic> map) {
    return NexRingDevice(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Unknown Device',
      rssi: (map['rssi'] is int) ? map['rssi'] : -100,
      isConnectable: map['isConnectable'] == true,
      color: map['color'] as int?,
      size: map['size'] as int?,
      batteryLevel: map['batteryLevel'] as int?,
      isCharging: map['isCharging'] as bool?,
      generation: map['generation'] as int?,
      firmwareVersion: map['firmwareVersion'] as String?,
      isBound: map['isBound'] as bool?,
      isSupportSportMode: map['isSupportSportMode'] as bool?,
      isSupportEcg: map['isSupportEcg'] as bool?,
      chargeType: map['chargeType'] as int?,
      colorName: map['colorName'] as String?,
      chargingMode: map['chargingMode'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'rssi': rssi,
      'isConnectable': isConnectable,
      'color': color,
      'size': size,
      'batteryLevel': batteryLevel,
      'isCharging': isCharging,
      'generation': generation,
      'firmwareVersion': firmwareVersion,
      'isBound': isBound,
      'isSupportSportMode': isSupportSportMode,
      'isSupportEcg': isSupportEcg,
      'chargeType': chargeType,
      'colorName': colorName,
      'chargingMode': chargingMode,
    };
  }
}

class NexRingService {
  static const MethodChannel _channel = MethodChannel('nexring_service');
  static const EventChannel _eventChannel = EventChannel('nexring_events');

  // Binding service for persistent binding state
  final BindingService _bindingService = BindingService();

  // Stream controllers
  final StreamController<List<NexRingDevice>> _scanResultsController =
      StreamController<List<NexRingDevice>>.broadcast();
  final StreamController<String> _connectionStateController =
      StreamController<String>.broadcast();
  final StreamController<Map<String, dynamic>> _deviceEventController =
      StreamController<Map<String, dynamic>>.broadcast();

  // Streams
  Stream<List<NexRingDevice>> get scanResultsStream =>
      _scanResultsController.stream;
  Stream<String> get connectionStateStream => _connectionStateController.stream;
  Stream<Map<String, dynamic>> get deviceEventStream =>
      _deviceEventController.stream;

  // Current state
  List<NexRingDevice> _discoveredDevices = [];
  bool _isScanning = false;
  NexRingDevice? _connectedDevice;

  // Getters
  List<NexRingDevice> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);
  bool get isScanning => _isScanning;
  NexRingDevice? get connectedDevice => _connectedDevice;

  NexRingService() {
    _initializeChannels();
  }

  void _initializeChannels() {
    // Listen to device events
    _eventChannel.receiveBroadcastStream().listen((dynamic event) {
      print('NexRingService: Raw event received: $event');
      if (event is Map) {
        final eventType = event['type'] as String?;
        print('NexRingService: Event type: $eventType');

        switch (eventType) {
          case 'scanResults':
            _handleScanResults(event);
            break;
          case 'connectionState':
            _handleConnectionState(event);
            break;
          case 'batteryUpdate':
            _handleBatteryUpdate(event);
            break;
          case 'deviceInfo':
            _handleDeviceInfo(event);
            break;
          case 'commandResult':
            _handleCommandResult(event);
            break;
          case 'bluetoothState':
            _handleBluetoothState(event);
            break;
          case 'temperature':
            _handleTemperatureUpdate(event);
            break;
          case 'spo2':
            _handleSpO2Update(event);
            break;
          case 'heartRate':
            _handleHeartRateUpdate(event);
            break;
        }
      }
    });
  }

  void _handleScanResults(Map<dynamic, dynamic> event) {
    print('NexRingService: Received scan results event: $event');
    if (event['devices'] is List) {
      final devices = (event['devices'] as List)
          .map((device) {
            if (device is Map) {
              final Map<String, dynamic> convertedMap = {};
              device.forEach((key, value) {
                convertedMap[key.toString()] = value;
              });
              return NexRingDevice.fromMap(convertedMap);
            }
            return null;
          })
          .where((device) => device != null)
          .cast<NexRingDevice>()
          .toList();

      print('NexRingService: Processed ${devices.length} devices from scan');
      _discoveredDevices = devices;
      _scanResultsController.add(devices);
    } else {
      print('NexRingService: No devices list in scan results event');
    }
  }

  void _handleConnectionState(Map<dynamic, dynamic> event) {
    final state = event['state'] as String?;
    final deviceId = event['deviceId'] as String?;

    if (state != null) {
      _connectionStateController.add(state);

      // Update connected device
      if (state == 'connected' && deviceId != null) {
        _connectedDevice = _discoveredDevices.firstWhere(
          (device) => device.id == deviceId,
          orElse: () => NexRingDevice(
            id: deviceId,
            name: 'Connected Device',
            rssi: -100,
            isConnectable: true,
          ),
        );
      } else if (state == 'disconnected') {
        _connectedDevice = null;
      }
    }
  }

  void _handleBatteryUpdate(Map<dynamic, dynamic> event) {
    final Map<String, dynamic> convertedMap = {};
    event.forEach((key, value) {
      convertedMap[key.toString()] = value;
    });
    _deviceEventController.add(convertedMap);
  }

  void _handleDeviceInfo(Map<dynamic, dynamic> event) {
    final Map<String, dynamic> convertedMap = {};
    event.forEach((key, value) {
      convertedMap[key.toString()] = value;
    });
    _deviceEventController.add(convertedMap);
  }

  void _handleCommandResult(Map<dynamic, dynamic> event) {
    final Map<String, dynamic> convertedMap = {};
    event.forEach((key, value) {
      convertedMap[key.toString()] = value;
    });
    _deviceEventController.add(convertedMap);
  }

  void _handleBluetoothState(Map<dynamic, dynamic> event) {
    final Map<String, dynamic> convertedMap = {};
    event.forEach((key, value) {
      convertedMap[key.toString()] = value;
    });
    _deviceEventController.add(convertedMap);
  }

  void _handleTemperatureUpdate(Map<dynamic, dynamic> event) {
    final temperature = event['temperature'] as double?;
    final timestamp = event['timestamp'] as double?;

    if (temperature != null) {
      print('NexRingService: Received temperature update: ${temperature}°C');

      // Send temperature event to device event stream
      _deviceEventController.add({
        'type': 'temperature',
        'temperature': temperature,
        'timestamp': timestamp != null
            ? DateTime.fromMillisecondsSinceEpoch(timestamp.toInt())
            : DateTime.now(),
      });
    }
  }

  void _handleSpO2Update(Map<dynamic, dynamic> event) {
    final spo2 = event['spo2'] as int?;
    final timestamp = event['timestamp'] as double?;

    if (spo2 != null) {
      print('NexRingService: Received SpO2 update: ${spo2}%');

      // Send SpO2 event to device event stream
      _deviceEventController.add({
        'type': 'spo2',
        'spo2': spo2,
        'timestamp': timestamp != null
            ? DateTime.fromMillisecondsSinceEpoch(timestamp.toInt())
            : DateTime.now(),
      });
    }
  }

  void _handleHeartRateUpdate(Map<dynamic, dynamic> event) {
    print('NexRingService: _handleHeartRateUpdate called with event: $event');
    final heartRate = event['heartRate'] as double?;
    final timestamp = event['timestamp'] as double?;

    print(
      'NexRingService: Parsed heartRate: $heartRate, timestamp: $timestamp',
    );

    if (heartRate != null) {
      print('NexRingService: Received heart rate update: ${heartRate} BPM');

      // Send heart rate event to device event stream
      // Keep timestamp as number (milliseconds since epoch) to avoid type casting issues
      final heartRateEvent = {
        'type': 'heartRate',
        'heartRate': heartRate,
        'timestamp': timestamp ?? DateTime.now().millisecondsSinceEpoch,
      };
      print(
        'NexRingService: Sending heart rate event to device stream: $heartRateEvent',
      );
      _deviceEventController.add(heartRateEvent);
    } else {
      print('NexRingService: Heart rate is null, not processing event');
    }
  }

  /// Initialize NexRing service
  Future<bool> initialize() async {
    try {
      if (Platform.isIOS) {
        print('NexRingService: Initializing on iOS...');
        final result = await _channel.invokeMethod('initialize');
        print('NexRingService: Initialize result: $result');
        return result ?? false;
      }
      print('NexRingService: Not on iOS platform');
      return false;
    } catch (e) {
      print('Error initializing NexRing service: $e');
      return false;
    }
  }

  /// Start scanning for devices
  Future<bool> startScan() async {
    try {
      if (Platform.isIOS) {
        print('NexRingService: Starting scan on iOS...');
        _isScanning = true;
        _discoveredDevices.clear();
        final result = await _channel.invokeMethod('startScan');
        print('NexRingService: Start scan result: $result');
        return result ?? false;
      }
      print('NexRingService: Not on iOS platform');
      return false;
    } catch (e) {
      print('Error starting scan: $e');
      _isScanning = false;
      return false;
    }
  }

  /// Stop scanning for devices
  Future<bool> stopScan() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('stopScan');
        _isScanning = false;
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error stopping scan: $e');
      _isScanning = false;
      return false;
    }
  }

  /// Connect to a device
  Future<bool> connect(String deviceId) async {
    try {
      if (Platform.isIOS) {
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

  /// Disconnect from current device
  Future<bool> disconnect() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('disconnect');
        _connectedDevice = null;
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error disconnecting from device: $e');
      return false;
    }
  }

  /// Get device information
  Future<Map<String, dynamic>?> getDeviceInfo() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('getDeviceInfo');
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
      print('Error getting device info: $e');
      return null;
    }
  }

  /// Get battery information
  Future<Map<String, dynamic>?> getBatteryInfo() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('getBatteryInfo');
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
      print('Error getting battery info: $e');
      return null;
    }
  }

  /// Bind device
  Future<bool> bindDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('bindDevice');
        if (result == true && _connectedDevice != null) {
          // Persist binding state
          await _bindingService.bindDevice(
            _connectedDevice!.id,
            _connectedDevice!.name,
          );
        }
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error binding device: $e');
      return false;
    }
  }

  /// Unbind device
  Future<bool> unbindDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('unbindDevice');
        if (result == true) {
          // Clear binding state
          await _bindingService.unbindDevice();
        }
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error unbinding device: $e');
      return false;
    }
  }

  /// Check binding state
  Future<bool> checkBindingState() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('checkBindingState');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error checking binding state: $e');
      return false;
    }
  }

  /// Attempt to reconnect
  Future<bool> attemptReconnect() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('attemptReconnect');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error attempting reconnect: $e');
      return false;
    }
  }

  /// Get connected device
  Future<Map<String, dynamic>?> getConnectedDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('getConnectedDevice');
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
      print('Error getting connected device: $e');
      return null;
    }
  }

  /// Refresh device information
  Future<bool> refreshDeviceInfo() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('refreshDeviceInfo');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error refreshing device info: $e');
      return false;
    }
  }

  /// Start battery monitoring
  Future<bool> startBatteryMonitoring() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('startBatteryMonitoring');
        return result ?? false;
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
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('requestBatteryStatus');
        // iOS returns a Map with battery info, not a boolean
        // We consider it successful if we get a result (even if it's a Map)
        return result != null;
      }
      return false;
    } catch (e) {
      print('Error requesting battery status: $e');
      return false;
    }
  }

  /// Stop battery monitoring
  Future<bool> stopBatteryMonitoring() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('stopBatteryMonitoring');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error stopping battery monitoring: $e');
      return false;
    }
  }

  /// Request Bluetooth permission explicitly
  Future<bool> requestBluetoothPermission() async {
    try {
      if (Platform.isIOS) {
        print('NexRingService: Requesting Bluetooth permission...');
        final result = await _channel.invokeMethod(
          'requestBluetoothPermission',
        );
        print('NexRingService: Permission request result: $result');
        return result == true;
      }
      return false;
    } catch (e) {
      print('Error requesting Bluetooth permission: $e');
      return false;
    }
  }

  /// Factory reset device (iOS)
  Future<bool> factoryResetDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('factoryResetDevice');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error factory resetting device: $e');
      return false;
    }
  }

  /// Shutdown device (iOS)
  Future<bool> shutdownDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('shutdownDevice');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error shutting down device: $e');
      return false;
    }
  }

  /// Reboot device (iOS)
  Future<bool> rebootDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('rebootDevice');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error rebooting device: $e');
      return false;
    }
  }

  /// Check firmware update (iOS)
  Future<Map<String, dynamic>?> checkFirmwareUpdate() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('checkFirmwareUpdate');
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
      print('Error checking firmware update: $e');
      return null;
    }
  }

  /// Bind new device (iOS)
  Future<bool> bindNewDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('bindNewDevice');
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error binding new device: $e');
      return false;
    }
  }

  /// Forget device (iOS) - Safe implementation that unbinds and disconnects
  Future<bool> forgetDevice() async {
    try {
      if (Platform.isIOS) {
        final result = await _channel.invokeMethod('forgetDevice');
        if (result == true) {
          // Clear binding state
          await _bindingService.unbindDevice();
          _connectedDevice = null;
        }
        return result ?? false;
      }
      return false;
    } catch (e) {
      print('Error forgetting device: $e');
      return false;
    }
  }

  /// Check if device is bound (from Flutter binding service)
  Future<bool> isDeviceBound(String deviceId) async {
    return await _bindingService.isDeviceBound(deviceId);
  }

  /// Get bound device information (from Flutter binding service)
  Future<Map<String, dynamic>?> getBoundDeviceInfo() async {
    return await _bindingService.getBindingInfo();
  }

  /// Dispose resources
  void dispose() {
    _scanResultsController.close();
    _connectionStateController.close();
    _deviceEventController.close();
  }
}
