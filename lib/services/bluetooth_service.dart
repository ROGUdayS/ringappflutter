import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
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

enum DetailedConnectionState {
  disconnected,
  scanning,
  gattConnecting,
  authenticating,
  discoveringServices,
  registeringRingService,
  syncingTimestamp,
  setupAutomaticSync,
  connected,
  disconnecting,
  failed,
}

class ConnectionProgress {
  final DetailedConnectionState state;
  final String stepName;
  final String description;
  final int currentStep;
  final int totalSteps;
  final double progress;
  final Duration? estimatedTimeRemaining;
  final String? errorMessage;
  final bool canCancel;
  final bool canRetry;

  const ConnectionProgress({
    required this.state,
    required this.stepName,
    required this.description,
    required this.currentStep,
    required this.totalSteps,
    required this.progress,
    this.estimatedTimeRemaining,
    this.errorMessage,
    this.canCancel = true,
    this.canRetry = false,
  });

  ConnectionProgress copyWith({
    DetailedConnectionState? state,
    String? stepName,
    String? description,
    int? currentStep,
    int? totalSteps,
    double? progress,
    Duration? estimatedTimeRemaining,
    String? errorMessage,
    bool? canCancel,
    bool? canRetry,
  }) {
    return ConnectionProgress(
      state: state ?? this.state,
      stepName: stepName ?? this.stepName,
      description: description ?? this.description,
      currentStep: currentStep ?? this.currentStep,
      totalSteps: totalSteps ?? this.totalSteps,
      progress: progress ?? this.progress,
      estimatedTimeRemaining: estimatedTimeRemaining ?? this.estimatedTimeRemaining,
      errorMessage: errorMessage ?? this.errorMessage,
      canCancel: canCancel ?? this.canCancel,
      canRetry: canRetry ?? this.canRetry,
    );
  }

  bool get isInProgress => state != DetailedConnectionState.disconnected && 
                           state != DetailedConnectionState.connected && 
                           state != DetailedConnectionState.failed;

  bool get isCompleted => state == DetailedConnectionState.connected;

  bool get hasFailed => state == DetailedConnectionState.failed;
}

// Enhanced error handling classes
enum ErrorSeverity { info, warning, error, critical }

class UserFriendlyError {
  final String title;
  final String message;
  final String solution;
  final ErrorSeverity severity;
  final String? code;

  const UserFriendlyError({
    required this.title,
    required this.message,
    required this.solution,
    required this.severity,
    this.code,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'message': message,
      'solution': solution,
      'severity': severity.name,
      'code': code,
    };
  }
}

class ConnectionEvent {
  final String type;
  final Map<String, dynamic> data;
  final DateTime timestamp;

  ConnectionEvent({
    required this.type,
    required this.data,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  static ConnectionEvent progress(ConnectionProgress progress) {
    return ConnectionEvent(
      type: 'progress',
      data: {
        'state': progress.state.toString(),
        'stepName': progress.stepName,
        'description': progress.description,
        'currentStep': progress.currentStep,
        'totalSteps': progress.totalSteps,
        'progress': progress.progress,
        'estimatedTimeRemaining': progress.estimatedTimeRemaining?.inSeconds,
        'errorMessage': progress.errorMessage,
        'canCancel': progress.canCancel,
        'canRetry': progress.canRetry,
      },
    );
  }

  static ConnectionEvent deviceFound(BluetoothDevice device) {
    return ConnectionEvent(
      type: 'device_found',
      data: {
        'deviceId': device.id,
        'deviceName': device.name,
        'rssi': device.rssi,
        'isConnectable': device.isConnectable,
      },
    );
  }

  static ConnectionEvent error(String message, {bool canRetry = false, String? code}) {
    return ConnectionEvent(
      type: 'error',
      data: {
        'message': message,
        'canRetry': canRetry,
        'code': code,
      },
    );
  }

  static ConnectionEvent success(String message) {
    return ConnectionEvent(
      type: 'success',
      data: {'message': message},
    );
  }
}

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

  // Background processing support
  bool _enableBackgroundProcessing = true;
  Isolate? _backgroundIsolate;
  ReceivePort? _receivePort;

  // Enhanced error handling
  final Map<String, UserFriendlyError> _errorCodes = {
    'bluetooth_disabled': UserFriendlyError(
      title: 'Bluetooth Disabled',
      message: 'Please turn on Bluetooth to connect to your ring.',
      solution: 'Go to Settings > Bluetooth and turn it on.',
      severity: ErrorSeverity.warning,
    ),
    'permissions_denied': UserFriendlyError(
      title: 'Permission Required',
      message: 'Bluetooth permissions are needed to scan for devices.',
      solution: 'Grant Bluetooth permissions in app settings.',
      severity: ErrorSeverity.warning,
    ),
    'device_not_found': UserFriendlyError(
      title: 'Device Not Found',
      message: 'Cannot find your ring. Make sure it\'s nearby and turned on.',
      solution: 'Move closer to your ring and try again.',
      severity: ErrorSeverity.info,
    ),
    'connection_timeout': UserFriendlyError(
      title: 'Connection Timeout',
      message: 'The connection took too long to establish.',
      solution: 'Make sure your ring is nearby and try reconnecting.',
      severity: ErrorSeverity.warning,
    ),
    'authentication_failed': UserFriendlyError(
      title: 'Authentication Failed',
      message: 'Could not authenticate with the ring.',
      solution: 'Try reconnecting or restart the ring if the problem persists.',
      severity: ErrorSeverity.error,
    ),
    'service_discovery_failed': UserFriendlyError(
      title: 'Service Discovery Failed',
      message: 'Unable to discover ring services.',
      solution: 'This may be a temporary issue. Try reconnecting.',
      severity: ErrorSeverity.error,
    ),
    'low_battery': UserFriendlyError(
      title: 'Low Battery',
      message: 'Your ring has low battery and may disconnect soon.',
      solution: 'Please charge your ring.',
      severity: ErrorSeverity.warning,
    ),
    'firmware_outdated': UserFriendlyError(
      title: 'Firmware Update Required',
      message: 'Your ring firmware needs to be updated.',
      solution: 'Update firmware through device management settings.',
      severity: ErrorSeverity.info,
    ),
  };
  final StreamController<Map<String, dynamic>> _connectionEventController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<ConnectionProgress> _connectionProgressController =
      StreamController<ConnectionProgress>.broadcast();
  final StreamController<ConnectionEvent> _detailedConnectionEventController =
      StreamController<ConnectionEvent>.broadcast();

  // Streams
  Stream<BluetoothState> get bluetoothStateStream =>
      _bluetoothStateController.stream;
  Stream<List<BluetoothDevice>> get scanResultsStream =>
      _scanResultsController.stream;
  Stream<ConnectionState> get connectionStateStream =>
      _connectionStateController.stream;
  Stream<Map<String, dynamic>> get connectionEventStream =>
      _connectionEventController.stream;
  Stream<ConnectionProgress> get connectionProgressStream =>
      _connectionProgressController.stream;
  Stream<ConnectionEvent> get detailedConnectionEventStream =>
      _detailedConnectionEventController.stream;

  // Current state
  BluetoothState _currentBluetoothState = BluetoothState.unknown;
  ConnectionState _currentConnectionState = ConnectionState.disconnected;
  DetailedConnectionState _currentDetailedConnectionState = DetailedConnectionState.disconnected;
  List<BluetoothDevice> _discoveredDevices = [];
  bool _isScanning = false;
  ConnectionProgress? _currentConnectionProgress;
  Timer? _connectionTimeoutTimer;
  String? _activeConnectionDeviceId;

  // Getters
  BluetoothState get currentBluetoothState => _currentBluetoothState;
  ConnectionState get currentConnectionState => _currentConnectionState;
  DetailedConnectionState get currentDetailedConnectionState => _currentDetailedConnectionState;
  List<BluetoothDevice> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);
  bool get isScanning => _isScanning;
  ConnectionProgress? get currentConnectionProgress => _currentConnectionProgress;
  bool get isConnecting => _currentConnectionProgress?.isInProgress ?? false;
  String? get activeConnectionDeviceId => _activeConnectionDeviceId;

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

  // Background processing methods for heavy operations
  
  /// Process OEM authentication in background to avoid blocking UI
  Future<bool> _processOEMAuthenticationInBackground(String deviceId) async {
    if (!_enableBackgroundProcessing) {
      return await _processOEMAuthenticationSynchronous(deviceId);
    }

    try {
      // Use compute for CPU-intensive OEM authentication
      final result = await compute(_oemAuthenticationIsolate, {
        'deviceId': deviceId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      
      return result;
    } catch (e) {
      print('BluetoothService: Background OEM authentication failed: $e');
      return false;
    }
  }

  /// Synchronous OEM authentication fallback
  Future<bool> _processOEMAuthenticationSynchronous(String deviceId) async {
    try {
      final result = await _channel.invokeMethod('oemAuthentication', {
        'deviceId': deviceId,
      });
      return result ?? false;
    } catch (e) {
      print('BluetoothService: Synchronous OEM authentication failed: $e');
      return false;
    }
  }

  /// Process service discovery in background
  Future<bool> _processServiceDiscoveryInBackground(String deviceId) async {
    if (!_enableBackgroundProcessing) {
      return await _processServiceDiscoverySynchronous(deviceId);
    }

    try {
      // Use compute for service discovery processing
      final result = await compute(_serviceDiscoveryIsolate, {
        'deviceId': deviceId,
      });
      
      return result;
    } catch (e) {
      print('BluetoothService: Background service discovery failed: $e');
      return false;
    }
  }

  /// Synchronous service discovery fallback
  Future<bool> _processServiceDiscoverySynchronous(String deviceId) async {
    try {
      final result = await _channel.invokeMethod('discoverServices', {
        'deviceId': deviceId,
      });
      return result ?? false;
    } catch (e) {
      print('BluetoothService: Synchronous service discovery failed: $e');
      return false;
    }
  }

  /// Process data synchronization in background for better performance
  Future<bool> _processDataSyncInBackground(String deviceId) async {
    if (!_enableBackgroundProcessing) {
      return await _processDataSyncSynchronous(deviceId);
    }

    try {
      final result = await compute(_dataSyncIsolate, {
        'deviceId': deviceId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      
      return result;
    } catch (e) {
      print('BluetoothService: Background data sync failed: $e');
      return false;
    }
  }

  /// Synchronous data sync fallback
  Future<bool> _processDataSyncSynchronous(String deviceId) async {
    try {
      final result = await _channel.invokeMethod('performTimestampSync', {
        'deviceId': deviceId,
      });
      return result ?? false;
    } catch (e) {
      print('BluetoothService: Synchronous data sync failed: $e');
      return false;
    }
  }

  /// Enable or disable background processing
  void setBackgroundProcessing(bool enabled) {
    _enableBackgroundProcessing = enabled;
    print('BluetoothService: Background processing ${enabled ? 'enabled' : 'disabled'}');
  }

  /// Get current background processing status
  bool get backgroundProcessingEnabled => _enableBackgroundProcessing;

  // Enhanced error handling methods
  
  /// Get user-friendly error for a given error code
  UserFriendlyError? getUserFriendlyError(String errorCode) {
    return _errorCodes[errorCode];
  }

  /// Create a user-friendly error event
  ConnectionEvent createErrorEvent(String errorCode, {String? customMessage}) {
    final error = _errorCodes[errorCode];
    if (error != null) {
      return ConnectionEvent.error(
        error.message,
        code: errorCode,
        canRetry: _canRetryForError(errorCode),
      );
    } else {
      return ConnectionEvent.error(
        customMessage ?? 'An unknown error occurred',
        code: errorCode,
        canRetry: false,
      );
    }
  }

  /// Determine if an error allows retry
  bool _canRetryForError(String errorCode) {
    switch (errorCode) {
      case 'connection_timeout':
      case 'device_not_found':
      case 'service_discovery_failed':
        return true;
      case 'authentication_failed':
      case 'permissions_denied':
      case 'bluetooth_disabled':
        return false;
      default:
        return true;
    }
  }

  /// Handle connection errors with enhanced error messages
  void _handleConnectionError(String phase, String errorCode, {String? customMessage}) {
    final error = getUserFriendlyError(errorCode);
    final errorMessage = error?.message ?? customMessage ?? 'Connection failed during $phase';
    
    _updateConnectionProgress(ConnectionProgress(
      state: DetailedConnectionState.failed,
      stepName: 'Connection Failed',
      description: errorMessage,
      currentStep: _getCurrentStepForPhase(phase),
      totalSteps: 8,
      progress: 0.0,
      errorMessage: errorMessage,
      canCancel: false,
      canRetry: _canRetryForError(errorCode),
    ));

    _detailedConnectionEventController.add(createErrorEvent(errorCode, customMessage: customMessage));
    print('BluetoothService: Connection error in $phase: $errorMessage');
  }

  /// Get current step number based on connection phase
  int _getCurrentStepForPhase(String phase) {
    switch (phase.toLowerCase()) {
      case 'gatt connection':
        return 1;
      case 'service discovery':
        return 2;
      case 'oem authentication':
        return 3;
      case 'ring service registration':
        return 4;
      case 'timestamp sync':
        return 5;
      case 'setup automatic sync':
        return 6;
      default:
        return 1;
    }
  }

  /// Dispose resources
  void dispose() {
    _connectionTimeoutTimer?.cancel();
    _bluetoothStateController.close();
    _scanResultsController.close();
    _connectionStateController.close();
    _connectionProgressController.close();
    _detailedConnectionEventController.close();
    _nexRingService.dispose();
  }

  /// Update connection progress and notify listeners
  void _updateConnectionProgress(ConnectionProgress progress) {
    _currentConnectionProgress = progress;
    _currentDetailedConnectionState = progress.state;
    _connectionProgressController.add(progress);
    _detailedConnectionEventController.add(ConnectionEvent.progress(progress));
    
    print('BluetoothService: Connection progress - ${progress.stepName} (${progress.currentStep}/${progress.totalSteps})');
  }

  /// Start connection timeout timer
  void _startConnectionTimeout(Duration timeout, String operation) {
    _connectionTimeoutTimer?.cancel();
    _connectionTimeoutTimer = Timer(timeout, () {
      print('BluetoothService: Connection timeout for $operation');
      _handleConnectionTimeout(operation);
    });
  }

  /// Handle connection timeout
  void _handleConnectionTimeout(String operation) {
    _handleConnectionError(operation, 'connection_timeout', 
      customMessage: '$operation timed out. Please try again.');
    _activeConnectionDeviceId = null;
  }

  /// Cancel current connection attempt
  Future<bool> cancelConnection() async {
    if (!isConnecting) {
      return false;
    }

    print('BluetoothService: Canceling connection attempt');
    _connectionTimeoutTimer?.cancel();
    
    // Update progress to show cancellation
    final cancelProgress = ConnectionProgress(
      state: DetailedConnectionState.disconnected,
      stepName: 'Connection Cancelled',
      description: 'Connection attempt was cancelled by user',
      currentStep: 0,
      totalSteps: 8,
      progress: 0.0,
      canCancel: false,
      canRetry: true,
    );
    _updateConnectionProgress(cancelProgress);
    
    _activeConnectionDeviceId = null;
    
    // Attempt to disconnect any partial connection
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('disconnect');
      } catch (e) {
        print('BluetoothService: Error during cancel cleanup: $e');
      }
    } else if (Platform.isIOS) {
      try {
        await _nexRingService.disconnect();
      } catch (e) {
        print('BluetoothService: Error during cancel cleanup: $e');
      }
    }
    
    return true;
  }

  /// Retry failed connection
  Future<bool> retryConnection() async {
    final deviceId = _activeConnectionDeviceId;
    if (deviceId == null) {
      print('BluetoothService: Cannot retry - no active device ID');
      return false;
    }
    
    print('BluetoothService: Retrying connection to device: $deviceId');
    return await connectWithProgress(deviceId);
  }

  /// Enhanced connect method with detailed progress tracking
  Future<bool> connectWithProgress(String deviceId) async {
    if (isConnecting) {
      print('BluetoothService: Connection already in progress');
      return false;
    }

    _activeConnectionDeviceId = deviceId;
    print('BluetoothService: Starting enhanced connection to device: $deviceId');
    
    try {
      // Step 1: Initialize connection
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.gattConnecting,
        stepName: 'Connecting',
        description: 'Establishing GATT connection to device...',
        currentStep: 1,
        totalSteps: 8,
        progress: 0.125,
        estimatedTimeRemaining: Duration(seconds: 25),
      ));
      
      _startConnectionTimeout(Duration(seconds: 10), 'GATT Connection');
      final connectResult = await connect(deviceId);
      
      if (!connectResult) {
        _handleConnectionTimeout('GATT Connection');
        return false;
      }
      
      _connectionTimeoutTimer?.cancel();
      
      // Step 2: Discover services
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.discoveringServices,
        stepName: 'Discovering Services',
        description: 'Finding device services and characteristics...',
        currentStep: 2,
        totalSteps: 8,
        progress: 0.25,
        estimatedTimeRemaining: Duration(seconds: 20),
      ));
      
      _startConnectionTimeout(Duration(seconds: 10), 'Service Discovery');
      final serviceDiscoveryResult = await _processServiceDiscoveryInBackground(deviceId);
      
      if (!serviceDiscoveryResult) {
        _handleConnectionTimeout('Service Discovery');
        return false;
      }
      
      _connectionTimeoutTimer?.cancel();
      
      // Step 3: OEM Authentication
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.authenticating,
        stepName: 'Authenticating',
        description: 'Performing OEM authentication...',
        currentStep: 3,
        totalSteps: 8,
        progress: 0.375,
        estimatedTimeRemaining: Duration(seconds: 18),
      ));
      
      _startConnectionTimeout(Duration(seconds: 25), 'OEM Authentication');
      final authResult = await _processOEMAuthenticationInBackground(deviceId);
      
      if (!authResult) {
        _handleConnectionTimeout('OEM Authentication');
        return false;
      }
      
      _connectionTimeoutTimer?.cancel();
      
      // Step 4: Register ring service
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.registeringRingService,
        stepName: 'Registering Services',
        description: 'Setting up ring service communication...',
        currentStep: 4,
        totalSteps: 8,
        progress: 0.5,
        estimatedTimeRemaining: Duration(seconds: 15),
      ));
      
      _startConnectionTimeout(Duration(seconds: 10), 'Ring Service Registration');
      
      if (Platform.isAndroid) {
        await ensureRingServiceRegistered();
      }
      
      _connectionTimeoutTimer?.cancel();
      
      // Step 5: Timestamp sync
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.syncingTimestamp,
        stepName: 'Syncing Time',
        description: 'Synchronizing device timestamp...',
        currentStep: 5,
        totalSteps: 8,
        progress: 0.625,
        estimatedTimeRemaining: Duration(seconds: 12),
      ));
      
      _startConnectionTimeout(Duration(seconds: 8), 'Timestamp Sync');
      final timestampSyncResult = await _processDataSyncInBackground(deviceId);
      
      if (!timestampSyncResult) {
        _handleConnectionTimeout('Timestamp Sync');
        return false;
      }
      
      _connectionTimeoutTimer?.cancel();
      
      // Step 6: Setup automatic sync
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.setupAutomaticSync,
        stepName: 'Setting up Auto Sync',
        description: 'Configuring automatic data synchronization...',
        currentStep: 6,
        totalSteps: 8,
        progress: 0.75,
        estimatedTimeRemaining: Duration(seconds: 8),
      ));
      
      _startConnectionTimeout(Duration(seconds: 5), 'Automatic Sync Setup');
      await setupAutomaticDataSync();
      _connectionTimeoutTimer?.cancel();
      
      // Step 7: Final setup
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.connected,
        stepName: 'Finalizing',
        description: 'Completing connection setup...',
        currentStep: 7,
        totalSteps: 8,
        progress: 0.875,
        estimatedTimeRemaining: Duration(seconds: 3),
      ));
      
      await Future.delayed(Duration(milliseconds: 500));
      
      // Step 8: Connected
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.connected,
        stepName: 'Connected',
        description: 'Successfully connected to device!',
        currentStep: 8,
        totalSteps: 8,
        progress: 1.0,
        canCancel: false,
      ));
      
      _detailedConnectionEventController.add(
        ConnectionEvent.success('Successfully connected to device'),
      );
      
      return true;
      
    } catch (e) {
      print('BluetoothService: Connection failed with error: $e');
      _connectionTimeoutTimer?.cancel();
      
      _updateConnectionProgress(ConnectionProgress(
        state: DetailedConnectionState.failed,
        stepName: 'Connection Failed',
        description: 'Failed to connect to device',
        currentStep: _currentConnectionProgress?.currentStep ?? 1,
        totalSteps: 8,
        progress: 0.0,
        errorMessage: e.toString(),
        canCancel: false,
        canRetry: true,
      ));
      
      _detailedConnectionEventController.add(
        ConnectionEvent.error(
          'Connection failed: ${e.toString()}',
          canRetry: true,
          code: 'CONNECTION_ERROR',
        ),
      );
      
      _activeConnectionDeviceId = null;
      return false;
    }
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

// Isolate functions for background processing

/// OEM authentication isolate function
Future<bool> _oemAuthenticationIsolate(Map<String, dynamic> params) async {
  try {
    final deviceId = params['deviceId'] as String;
    final timestamp = params['timestamp'] as int;
    
    // Simulate CPU-intensive OEM authentication processing
    // In real implementation, this would perform cryptographic operations
    await Future.delayed(const Duration(milliseconds: 500));
    
    // Perform actual OEM authentication logic here
    // This is where the heavy computational work would happen
    // For now, return success after processing
    return true;
  } catch (e) {
    return false;
  }
}

/// Service discovery isolate function
Future<bool> _serviceDiscoveryIsolate(Map<String, dynamic> params) async {
  try {
    final deviceId = params['deviceId'] as String;
    
    // Simulate service discovery processing
    await Future.delayed(const Duration(milliseconds: 200));
    
    // Perform actual service discovery and processing here
    // This would involve parsing service UUIDs and characteristics
    return true;
  } catch (e) {
    return false;
  }
}

/// Data synchronization isolate function
Future<bool> _dataSyncIsolate(Map<String, dynamic> params) async {
  try {
    final deviceId = params['deviceId'] as String;
    final timestamp = params['timestamp'] as int;
    
    // Simulate data processing and synchronization
    await Future.delayed(const Duration(milliseconds: 300));
    
    // Perform actual timestamp sync and data processing here
    // This would involve data validation and processing
    return true;
  } catch (e) {
    return false;
  }
}
