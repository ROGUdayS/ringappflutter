import 'package:flutter/foundation.dart';
import 'dart:io';
import '../services/nexring_service.dart';
import '../services/binding_service.dart';
import '../services/health_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
// import 'package:provider/provider.dart';
// import 'health_provider.dart';

class IOSConnectionProvider extends ChangeNotifier {
  final NexRingService _nexRingService = NexRingService();
  final BindingService _bindingService = BindingService();

  // State variables
  bool _isInitialized = false;
  bool _isConnected = false;
  String _connectionState = 'disconnected';
  String? _connectedDeviceId;
  String? _connectedDeviceName;
  int _connectedDeviceBattery = 0;
  Map<String, dynamic>? _deviceInfo;
  Map<String, dynamic>? _batteryInfo;
  String _lastEvent = '';

  // Scan state
  bool _isScanning = false;
  List<NexRingDevice> _discoveredDevices = [];

  // Binding state
  bool _isDeviceBound = false;
  String? _boundDeviceId;
  String? _boundDeviceName;

  // Permission cache
  bool? _permissionsCached = null;
  DateTime? _permissionCacheTime;
  static const Duration _permissionCacheDuration = Duration(minutes: 5);

  // Temperature event cache
  Map<String, dynamic>? _lastTemperatureEvent;

  // SpO2 event cache
  Map<String, dynamic>? _lastSpO2Event;

  // Heart rate event cache
  Map<String, dynamic>? _lastHeartRateEvent;

  // Workout data event cache
  Map<String, dynamic>? _lastWorkoutDataEvent;

  // Charging state cache
  bool? _lastChargingState;

  // Getters
  bool get isInitialized => _isInitialized;
  bool get isConnected => _isConnected;
  String get connectionState => _connectionState;
  String? get connectedDeviceId => _connectedDeviceId;
  String? get connectedDeviceName => _connectedDeviceName;
  int get connectedDeviceBattery => _connectedDeviceBattery;
  Map<String, dynamic>? get deviceInfo => _deviceInfo;
  Map<String, dynamic>? get batteryInfo => _batteryInfo;
  String get lastEvent => _lastEvent;
  NexRingService get nexRingService => _nexRingService;

  // Scan getters
  bool get isScanning => _isScanning;
  List<NexRingDevice> get discoveredDevices => _discoveredDevices;

  // Binding getters
  bool get isDeviceBound => _isDeviceBound;
  String? get boundDeviceId => _boundDeviceId;
  String? get boundDeviceName => _boundDeviceName;

  // Temperature event getter
  Map<String, dynamic>? get lastTemperatureEvent => _lastTemperatureEvent;

  // SpO2 event getter
  Map<String, dynamic>? get lastSpO2Event => _lastSpO2Event;

  // Heart rate event getter
  Map<String, dynamic>? get lastHeartRateEvent => _lastHeartRateEvent;

  // Workout data event getter
  Map<String, dynamic>? get lastWorkoutDataEvent => _lastWorkoutDataEvent;

  // Charging state getter
  bool? get lastChargingState => _lastChargingState;

  IOSConnectionProvider() {
    if (Platform.isIOS) {
      // Set up listeners immediately to avoid timing issues
      _listenToEvents();
      _initialize();
    }
  }

  Future<void> _initialize() async {
    if (Platform.isIOS) {
      // Load cached permission state first
      await _loadCachedPermissions();

      final success = await _nexRingService.initialize();
      _isInitialized = success;

      if (success) {
        // Check for existing binding first (fast check)
        await checkExistingBinding();

        // Check if we're already connected to a device
        await checkExistingConnection();

        // If we have a bound device but no active connection, try to reconnect immediately
        if (_isDeviceBound && _boundDeviceId != null && !isConnected) {
          print(
            'IOSConnectionProvider: Starting immediate reconnection for bound device...',
          );
          // Start reconnection immediately, not in background
          await attemptReconnectToBoundDevice();
        }
      }

      notifyListeners();
    }
  }

  /// Load cached permission state from SharedPreferences
  Future<void> _loadCachedPermissions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedPermissions = prefs.getBool(
        'ios_bluetooth_permissions_granted',
      );
      final cacheTime = prefs.getInt('ios_bluetooth_permissions_cache_time');

      if (cachedPermissions != null && cacheTime != null) {
        final cacheDateTime = DateTime.fromMillisecondsSinceEpoch(cacheTime);
        final now = DateTime.now();

        // Check if cache is still valid
        if (now.difference(cacheDateTime) < _permissionCacheDuration) {
          _permissionsCached = cachedPermissions;
          _permissionCacheTime = cacheDateTime;
          print(
            'IOSConnectionProvider: Loaded cached permissions: $_permissionsCached (cached at $_permissionCacheTime)',
          );
        } else {
          print(
            'IOSConnectionProvider: Permission cache expired, will recheck',
          );
          _permissionsCached = null;
          _permissionCacheTime = null;
        }
      }
    } catch (e) {
      print('IOSConnectionProvider: Error loading cached permissions: $e');
      _permissionsCached = null;
      _permissionCacheTime = null;
    }
  }

  /// Save permission state to SharedPreferences
  Future<void> _saveCachedPermissions(bool granted) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('ios_bluetooth_permissions_granted', granted);
      await prefs.setInt(
        'ios_bluetooth_permissions_cache_time',
        DateTime.now().millisecondsSinceEpoch,
      );

      _permissionsCached = granted;
      _permissionCacheTime = DateTime.now();
      print('IOSConnectionProvider: Cached permissions: $granted');
    } catch (e) {
      print('IOSConnectionProvider: Error saving cached permissions: $e');
    }
  }

  /// Clear permission cache (useful when permissions are denied)
  Future<void> clearPermissionCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('ios_bluetooth_permissions_granted');
      await prefs.remove('ios_bluetooth_permissions_cache_time');

      _permissionsCached = null;
      _permissionCacheTime = null;
      print('IOSConnectionProvider: Permission cache cleared');
    } catch (e) {
      print('IOSConnectionProvider: Error clearing permission cache: $e');
    }
  }

  /// Check if permissions are already granted (without requesting)
  Future<bool> checkPermissionsOnly() async {
    if (!_isInitialized) {
      return false;
    }

    // If we have a valid cached permission state, use it
    if (_permissionsCached != null && _permissionCacheTime != null) {
      final now = DateTime.now();
      if (now.difference(_permissionCacheTime!) < _permissionCacheDuration) {
        print(
          'IOSConnectionProvider: Using cached permissions: $_permissionsCached',
        );
        return _permissionsCached!;
      }
    }

    // Check current permission state
    try {
      final hasPermissions = await _nexRingService.requestBluetoothPermission();
      // Cache the result
      await _saveCachedPermissions(hasPermissions);
      return hasPermissions;
    } catch (e) {
      print('IOSConnectionProvider: Error checking permissions: $e');
      await _saveCachedPermissions(false);
      return false;
    }
  }

  void _listenToEvents() {
    _nexRingService.connectionStateStream.listen((state) {
      print('IOSConnectionProvider: Connection state changed to: $state');
      _connectionState = state;
      _isConnected = state == 'connected' || state == 'ready';

      // If device is ready, get device info automatically
      if (state == 'ready') {
        print('IOSConnectionProvider: Device ready, getting device info');
        getDeviceInfo();
        getBatteryInfo();
        startBatteryMonitoring();

        // Trigger app launch workflow when device is ready (equivalent to onBleReady)
        _triggerAppLaunchWorkflow();
      }

      // If disconnected, clear connection info and attempt reconnection if bound
      if (state == 'disconnected') {
        print('IOSConnectionProvider: Device disconnected, clearing info');
        clearConnectionInfo();

        // If we have a bound device, attempt reconnection in background
        if (_isDeviceBound && _boundDeviceId != null) {
          print(
            'IOSConnectionProvider: Device disconnected but bound, attempting reconnection...',
          );
          _attemptReconnectInBackground();
        }
      }

      notifyListeners();
    });

    _nexRingService.scanResultsStream.listen((devices) {
      // Only log if the number of devices has changed significantly
      if (_discoveredDevices.length != devices.length) {
        print(
          'IOSConnectionProvider: Device count changed from ${_discoveredDevices.length} to ${devices.length}',
        );
      }

      // Debug: Log each device to see charging state (only when devices change)
      if (_discoveredDevices.length != devices.length) {
        devices.forEach((device) {
          print(
            'IOSConnectionProvider: Device - Name: ${device.name}, ID: ${device.id}, Charging: ${device.isCharging}, Battery: ${device.batteryLevel}%',
          );

          // Check if this is our target device
          if (device.id == 'EC:EA:05:14:C6:9B') {
            print(
              'IOSConnectionProvider: ✅ Target device found! Ready to connect.',
            );
          }
        });
      }

      // Deduplicate devices by ID to prevent multiple entries
      final Map<String, NexRingDevice> uniqueDevices = {};
      for (final device in devices) {
        if (device.id.isNotEmpty) {
          uniqueDevices[device.id] = device;
        }
      }

      final previousCount = _discoveredDevices.length;
      _discoveredDevices = uniqueDevices.values.toList();

      if (previousCount != _discoveredDevices.length) {
        print(
          'IOSConnectionProvider: Deduplicated to ${_discoveredDevices.length} unique devices',
        );

        // Check if target device is found
        final targetDevice = _discoveredDevices.firstWhere(
          (device) => device.id == 'EC:EA:05:14:C6:9B',
          orElse: () =>
              NexRingDevice(id: '', name: '', rssi: -100, isConnectable: false),
        );

        if (targetDevice.id.isNotEmpty) {
          print(
            'IOSConnectionProvider: 🎯 Target device EC:EA:05:14:C6:9B is ready for connection!',
          );
        }
      }

      notifyListeners();
    });

    _nexRingService.deviceEventStream.listen((event) {
      print('IOSConnectionProvider: Received event from iOS: $event');
      print('IOSConnectionProvider: Event type: ${event['type']}');
      _lastEvent = '${event['type']}: ${event.toString()}';

      if (event['type'] == 'batteryUpdate') {
        _handleBatteryUpdate(event);
      } else if (event['type'] == 'deviceInfo') {
        _deviceInfo = event;
        // Update device name from device info if available
        if (event['name'] != null && event['name'].toString().isNotEmpty) {
          _connectedDeviceName = event['name'];
        }
      } else if (event['type'] == 'temperature') {
        print(
          'IOSConnectionProvider: Received temperature event: ${event['temperature']}°C',
        );
        // Store temperature data for HealthProvider to access
        _lastTemperatureEvent = {
          'temperature': event['temperature'] as double?,
          'timestamp': event['timestamp'] as DateTime?,
        };
      } else if (event['type'] == 'spo2') {
        print('IOSConnectionProvider: Received SpO2 event: ${event['spo2']}%');
        _lastSpO2Event = {
          'spo2': (event['spo2'] as num?)?.toDouble(),
          'timestamp': event['timestamp'] as DateTime? ?? DateTime.now(),
        };
        print('IOSConnectionProvider: SpO2 event received: ${event['spo2']}%');
        notifyListeners(); // Notify UI that SpO2 data is available
      } else if (event['type'] == 'heartRate') {
        print(
          'IOSConnectionProvider: Received heart rate event: ${event['heartRate']} BPM',
        );
        _lastHeartRateEvent = {
          'heartRate': (event['heartRate'] as num?)?.toDouble(),
          'timestamp':
              event['timestamp']
                  as num?, // Keep as num (milliseconds since epoch)
        };
        print(
          'IOSConnectionProvider: Heart rate event received: ${event['heartRate']} BPM',
        );
        notifyListeners(); // Notify UI that heart rate data is available
      } else if (event['type'] == 'workoutData') {
        print(
          'IOSConnectionProvider: Received workout data event with ${event['entries']?.length ?? 0} entries',
        );
        _lastWorkoutDataEvent = {
          'statistics': event['statistics'] as Map?,
          'entries': event['entries'] as List?,
          'timestamp': event['timestamp'] as num?,
        };
        print(
          'IOSConnectionProvider: Workout data event received with ${event['entries']?.length ?? 0} entries',
        );
        notifyListeners(); // Notify UI that workout data is available
      } else if (event['type'] == 'disconnected') {
        print('IOSConnectionProvider: Received disconnect event');
        _isConnected = false;
        _connectionState = 'disconnected';
        clearConnectionInfo();
      }

      notifyListeners();
    });
  }

  /// Update connection info when device connects
  void updateConnectionInfo(String deviceId, String deviceName) {
    _connectedDeviceId = deviceId;
    _connectedDeviceName = deviceName;
    notifyListeners();
  }

  /// Clear connection info when device disconnects
  void clearConnectionInfo() {
    _connectedDeviceId = null;
    _connectedDeviceName = null;
    _connectedDeviceBattery = 0;
    _deviceInfo = null;
    _batteryInfo = null;
    _isConnected = false;
    _connectionState = 'disconnected';
    notifyListeners();
  }

  /// Get device information
  Future<Map<String, dynamic>?> getDeviceInfo() async {
    if (Platform.isIOS && _isConnected) {
      final info = await _nexRingService.getDeviceInfo();
      if (info != null) {
        _deviceInfo = info;
        // Update device name from device info if available
        if (info['name'] != null && info['name'].toString().isNotEmpty) {
          _connectedDeviceName = info['name'];
        }
        notifyListeners();
      }
      return info;
    }
    return null;
  }

  /// Get battery information
  Future<Map<String, dynamic>?> getBatteryInfo() async {
    if (Platform.isIOS && _isConnected) {
      final info = await _nexRingService.getBatteryInfo();
      if (info != null) {
        _batteryInfo = info;
        _connectedDeviceBattery = info['batteryLevel'] ?? 0;
        notifyListeners();
      }
      return info;
    }
    return null;
  }

  /// Start battery monitoring for real-time updates
  Future<bool> startBatteryMonitoring() async {
    if (Platform.isIOS && _isConnected) {
      print('IOSConnectionProvider: Starting battery monitoring');
      final success = await _nexRingService.startBatteryMonitoring();
      if (success) {
        print('IOSConnectionProvider: Battery monitoring started successfully');
      } else {
        print('IOSConnectionProvider: Failed to start battery monitoring');
      }
      return success;
    }
    return false;
  }

  /// Manually request battery status from device
  Future<bool> requestBatteryStatus() async {
    if (Platform.isIOS && _isConnected) {
      print('IOSConnectionProvider: Manually requesting battery status');
      try {
        await _nexRingService.requestBatteryStatus();
        return true;
      } catch (e) {
        print('IOSConnectionProvider: Error requesting battery status: $e');
        return false;
      }
    }
    return false;
  }

  /// Bind device
  Future<bool> bindDevice() async {
    if (Platform.isIOS && _isConnected) {
      final success = await _nexRingService.bindDevice();

      if (success &&
          _connectedDeviceId != null &&
          _connectedDeviceName != null) {
        // Persist binding state
        await _bindingService.bindDevice(
          _connectedDeviceId!,
          _connectedDeviceName!,
        );
        _isDeviceBound = true;
        _boundDeviceId = _connectedDeviceId;
        _boundDeviceName = _connectedDeviceName;
        print(
          'IOSConnectionProvider: Device bound and binding state persisted: $_connectedDeviceName ($_connectedDeviceId)',
        );
        notifyListeners();
      }

      return success;
    }
    return false;
  }

  /// Unbind device
  Future<bool> unbindDevice() async {
    if (Platform.isIOS && _isConnected) {
      print('IOSConnectionProvider: Unbinding device...');
      final success = await _nexRingService.unbindDevice();
      print('IOSConnectionProvider: Unbind result: $success');

      if (success) {
        // Clear binding state
        await _bindingService.unbindDevice();
        _isDeviceBound = false;
        _boundDeviceId = null;
        _boundDeviceName = null;
        print(
          'IOSConnectionProvider: Device unbound and binding state cleared',
        );
        notifyListeners();
      } else {
        print('IOSConnectionProvider: Failed to unbind device');
      }

      return success;
    } else {
      print('IOSConnectionProvider: Cannot unbind - not connected or not iOS');
      return false;
    }
  }

  /// Disconnect from current device
  Future<bool> disconnect() async {
    if (Platform.isIOS) {
      print('IOSConnectionProvider: Disconnecting device...');
      final success = await _nexRingService.disconnect();
      print('IOSConnectionProvider: Disconnect result: $success');

      if (success) {
        print(
          'IOSConnectionProvider: Device disconnected successfully, clearing connection info',
        );
        clearConnectionInfo();
      } else {
        print('IOSConnectionProvider: Failed to disconnect device');
      }

      return success;
    } else {
      print('IOSConnectionProvider: Cannot disconnect - not iOS');
      return false;
    }
  }

  /// Forget device (unbind and disconnect using native implementation)
  Future<bool> forgetDevice() async {
    if (Platform.isIOS) {
      print('IOSConnectionProvider: Starting forget device process...');

      try {
        // Use the native forgetDevice method which safely handles both unbind and disconnect
        final success = await _nexRingService.forgetDevice();

        if (success) {
          print('IOSConnectionProvider: Device forgotten successfully');
          // Clear local state as well
          clearConnectionInfo();
          // Clear binding state
          await _bindingService.unbindDevice();
          _isDeviceBound = false;
          _boundDeviceId = null;
          _boundDeviceName = null;
          notifyListeners();
        } else {
          print('IOSConnectionProvider: Failed to forget device');
        }

        return success;
      } catch (e) {
        print('IOSConnectionProvider: Error during forget device: $e');
        return false;
      }
    } else {
      print('IOSConnectionProvider: Cannot forget device - not iOS');
      return false;
    }
  }

  /// Factory reset device
  Future<bool> factoryResetDevice() async {
    if (Platform.isIOS && _isConnected) {
      final success = await _nexRingService.factoryResetDevice();
      return success;
    }
    return false;
  }

  /// Shutdown device
  Future<bool> shutdownDevice() async {
    if (Platform.isIOS && _isConnected) {
      final success = await _nexRingService.shutdownDevice();
      return success;
    }
    return false;
  }

  /// Reboot device
  Future<bool> rebootDevice() async {
    if (Platform.isIOS && _isConnected) {
      final success = await _nexRingService.rebootDevice();
      return success;
    }
    return false;
  }

  /// Check firmware update
  Future<Map<String, dynamic>?> checkFirmwareUpdate() async {
    if (Platform.isIOS && _isConnected) {
      final result = await _nexRingService.checkFirmwareUpdate();
      return result;
    }
    return null;
  }

  /// Connect to a specific device
  Future<bool> connect(String deviceId) async {
    if (Platform.isIOS) {
      print('IOSConnectionProvider: Connecting to device: $deviceId');

      final success = await _nexRingService.connect(deviceId);
      if (success) {
        print('IOSConnectionProvider: Connection initiated successfully');

        // Wait for connection to stabilize
        await Future.delayed(const Duration(seconds: 3));

        // Check if connection is successful
        final connectedDevice = await _nexRingService.getConnectedDevice();
        if (connectedDevice != null && connectedDevice['isConnected'] == true) {
          _connectedDeviceId = deviceId;
          _connectedDeviceName = connectedDevice['name'] as String?;
          _connectionState = 'connected';
          _isConnected = true;

          print('IOSConnectionProvider: Connection established successfully');

          // Get device info
          await getDeviceInfo();
          await getBatteryInfo();

          notifyListeners();
          return true;
        } else {
          print(
            'IOSConnectionProvider: Connection failed - device not connected',
          );
          _connectionState = 'disconnected';
          _isConnected = false;
          notifyListeners();
          return false;
        }
      } else {
        print('IOSConnectionProvider: Failed to initiate connection');
        return false;
      }
    }
    return false;
  }

  /// Bind new device
  Future<bool> bindNewDevice() async {
    if (Platform.isIOS && _isConnected) {
      final success = await _nexRingService.bindNewDevice();
      return success;
    }
    return false;
  }

  /// Start scanning for devices
  Future<bool> startScan() async {
    if (Platform.isIOS) {
      print('IOSConnectionProvider: Starting scan...');

      // First check if we have cached permissions that are still valid
      if (_permissionsCached != null && _permissionCacheTime != null) {
        final now = DateTime.now();
        if (now.difference(_permissionCacheTime!) < _permissionCacheDuration) {
          print(
            'IOSConnectionProvider: Using cached permissions for scan: $_permissionsCached',
          );
          if (!_permissionsCached!) {
            print(
              'IOSConnectionProvider: Cached permissions show denied, cannot scan',
            );
            return false;
          }
        }
      }

      // Check current permissions if cache is invalid or missing
      final hasPermissions = await checkPermissionsOnly();
      if (!hasPermissions) {
        print('IOSConnectionProvider: No permissions, cannot scan');
        return false;
      }

      _isScanning = true;
      _discoveredDevices.clear();
      notifyListeners();

      final success = await _nexRingService.startScan();
      print('IOSConnectionProvider: Scan start result: $success');
      if (!success) {
        _isScanning = false;
        notifyListeners();
      }
      return success;
    }
    return false;
  }

  /// Stop scanning for devices
  Future<bool> stopScan() async {
    if (Platform.isIOS) {
      print('IOSConnectionProvider: Stopping scan...');
      final success = await _nexRingService.stopScan();
      _isScanning = false;
      notifyListeners();
      print('IOSConnectionProvider: Scan stop result: $success');
      return success;
    }
    return false;
  }

  /// Clear discovered devices
  void clearDiscoveredDevices() {
    _discoveredDevices.clear();
    notifyListeners();
  }

  /// Clear the last temperature event after it's been processed
  void clearLastTemperatureEvent() {
    _lastTemperatureEvent = null;
  }

  /// Clear the last SpO2 event after it's been processed
  void clearLastSpO2Event() {
    _lastSpO2Event = null;
  }

  void clearLastHeartRateEvent() {
    _lastHeartRateEvent = null;
  }

  void clearLastWorkoutDataEvent() {
    _lastWorkoutDataEvent = null;
  }

  /// Clear the last charging state after it's been processed
  void clearLastChargingState() {
    _lastChargingState = null;
  }

  /// Handle battery update events from native iOS platform
  void _handleBatteryUpdate(Map<String, dynamic> event) {
    final batteryLevel = event['batteryLevel'] as int?;
    final isCharging = event['isCharging'] as bool?;

    print(
      'IOSConnectionProvider: Received battery update - Level: $batteryLevel, Charging: $isCharging',
    );

    // Update battery level
    if (batteryLevel != null && batteryLevel >= 0) {
      _connectedDeviceBattery = batteryLevel;
    }

    // Update charging status
    if (isCharging != null) {
      _lastChargingState = isCharging;
      print(
        'IOSConnectionProvider: Charging state updated to ${isCharging ? "charging" : "discharging"}',
      );
    }

    // Store battery info for access
    _batteryInfo = event;

    notifyListeners();
  }

  /// Check for existing binding state
  Future<void> checkExistingBinding() async {
    try {
      final bindingInfo = await _bindingService.getBindingInfo();
      if (bindingInfo != null) {
        _boundDeviceId = bindingInfo['deviceId'] as String?;
        _boundDeviceName = bindingInfo['deviceName'] as String?;
        _isDeviceBound = true;
        print(
          'IOSConnectionProvider: Found existing binding for device: $_boundDeviceId ($_boundDeviceName)',
        );
        notifyListeners();
      } else {
        _isDeviceBound = false;
        _boundDeviceId = null;
        _boundDeviceName = null;
        print('IOSConnectionProvider: No existing binding found');
      }
    } catch (e) {
      print('IOSConnectionProvider: Error checking existing binding: $e');
    }
  }

  /// Check if we're already connected to a device
  Future<void> checkExistingConnection() async {
    try {
      final connectedDevice = await _nexRingService.getConnectedDevice();
      if (connectedDevice != null) {
        final deviceId = connectedDevice['id'] as String?;
        final deviceName = connectedDevice['name'] as String?;
        final isConnected = connectedDevice['isConnected'] as bool? ?? false;

        print(
          'IOSConnectionProvider: Existing connection state: connected=$isConnected, device: $deviceId',
        );

        if (isConnected && deviceId != null) {
          _connectedDeviceId = deviceId;
          _connectedDeviceName = deviceName;
          _connectionState = 'connected';
          _isConnected = true;

          // Try to get device info
          await getDeviceInfo();
          await getBatteryInfo();

          print(
            'IOSConnectionProvider: Restored connection to device: $deviceName ($deviceId)',
          );
        }
      }
    } catch (e) {
      print('IOSConnectionProvider: Error checking existing connection: $e');
    }
  }

  /// Trigger app launch workflow when device is ready
  void _triggerAppLaunchWorkflow() async {
    try {
      print('IOSConnectionProvider: 🔄 Triggering app launch workflow...');

      // Create health service instance
      final healthService = HealthService();

      // Perform the complete workflow
      final success = await healthService.performAppLaunchWorkflow();

      if (success) {
        print(
          'IOSConnectionProvider: ✅ App launch workflow completed successfully',
        );
      } else {
        print('IOSConnectionProvider: ❌ App launch workflow failed');
      }
    } catch (e) {
      print('IOSConnectionProvider: Error in app launch workflow: $e');
    }
  }

  /// Attempt to reconnect to a bound device
  Future<void> attemptReconnectToBoundDevice() async {
    if (!_isInitialized || _boundDeviceId == null || isConnected) {
      return;
    }

    print(
      'IOSConnectionProvider: Attempting to reconnect to bound device: $_boundDeviceId',
    );

    try {
      // First check if we have permissions
      final hasPermissions = await checkPermissionsOnly();
      if (!hasPermissions) {
        print('IOSConnectionProvider: No permissions, cannot reconnect');
        return;
      }

      // Start scanning to find the bound device
      _isScanning = true;
      notifyListeners();

      final scanSuccess = await _nexRingService.startScan();
      if (!scanSuccess) {
        print('IOSConnectionProvider: Failed to start scan for reconnection');
        _isScanning = false;
        notifyListeners();
        return;
      }

      // Wait for the device to be discovered
      bool deviceFound = false;
      int attempts = 0;
      const maxAttempts = 30; // 30 seconds timeout

      while (!deviceFound && attempts < maxAttempts) {
        await Future.delayed(const Duration(seconds: 1));
        attempts++;

        // Check if the bound device is in discovered devices
        final boundDevice = _discoveredDevices.firstWhere(
          (device) => device.id == _boundDeviceId,
          orElse: () =>
              NexRingDevice(id: '', name: '', rssi: -100, isConnectable: false),
        );

        if (boundDevice.id.isNotEmpty) {
          deviceFound = true;
          print(
            'IOSConnectionProvider: Found bound device: ${boundDevice.name}',
          );

          // Stop scanning
          await _nexRingService.stopScan();
          _isScanning = false;
          notifyListeners();

          // Attempt to connect
          print('IOSConnectionProvider: Attempting reconnection...');
          final connectSuccess = await _nexRingService.connect(boundDevice.id);

          if (connectSuccess) {
            print(
              'IOSConnectionProvider: Reconnection initiated, waiting for stability...',
            );

            // Wait longer for connection to stabilize
            await Future.delayed(const Duration(seconds: 5));

            // Verify connection is still active
            try {
              final connectedDevice = await _nexRingService
                  .getConnectedDevice();
              if (connectedDevice != null &&
                  connectedDevice['isConnected'] == true) {
                _connectedDeviceId = boundDevice.id;
                _connectedDeviceName = boundDevice.name;
                _connectionState = 'connected';
                _isConnected = true;

                print('IOSConnectionProvider: Reconnection verified as stable');

                // Get device info
                try {
                  await getDeviceInfo();
                  await getBatteryInfo();
                  print(
                    'IOSConnectionProvider: Device info refreshed after reconnection',
                  );
                } catch (e) {
                  print(
                    'IOSConnectionProvider: Failed to refresh device info: $e',
                  );
                }

                notifyListeners();
              } else {
                print(
                  'IOSConnectionProvider: Reconnection failed - connection not stable',
                );
                _connectionState = 'disconnected';
                _isConnected = false;
                notifyListeners();
              }
            } catch (e) {
              print('IOSConnectionProvider: Error verifying reconnection: $e');
              _connectionState = 'disconnected';
              _isConnected = false;
              notifyListeners();
            }
          } else {
            print('IOSConnectionProvider: Failed to reconnect to bound device');
          }
          break;
        }
      }

      if (!deviceFound) {
        print(
          'IOSConnectionProvider: Bound device not found after $maxAttempts seconds',
        );
        await _nexRingService.stopScan();
        _isScanning = false;
        notifyListeners();
      }
    } catch (e) {
      print('IOSConnectionProvider: Error during reconnection attempt: $e');
      _isScanning = false;
      notifyListeners();
    }
  }

  /// Attempt to reconnect to bound device in background (non-blocking)
  void _attemptReconnectInBackground() {
    Future.delayed(const Duration(seconds: 2), () async {
      if (_boundDeviceId != null && !isConnected) {
        print('IOSConnectionProvider: Starting background reconnection...');
        await attemptReconnectToBoundDevice();
      }
    });
  }

  /// Get health measurement duration from device
  Future<int?> getHealthMeasurementDuration() async {
    if (!_isInitialized || !isConnected) {
      print(
        'IOSConnectionProvider: Cannot get measurement duration - not connected',
      );
      return null;
    }

    try {
      final duration = await _nexRingService.getHealthMeasurementDuration();
      print('IOSConnectionProvider: Retrieved measurement duration: $duration');
      return duration;
    } catch (e) {
      print('IOSConnectionProvider: Error getting measurement duration: $e');
      return null;
    }
  }

  /// Set health measurement duration on device
  Future<bool> setHealthMeasurementDuration(int durationSeconds) async {
    if (!_isInitialized || !isConnected) {
      print(
        'IOSConnectionProvider: Cannot set measurement duration - not connected',
      );
      return false;
    }

    try {
      final success = await _nexRingService.setHealthMeasurementDuration(
        durationSeconds,
      );
      print('IOSConnectionProvider: Set measurement duration result: $success');
      return success;
    } catch (e) {
      print('IOSConnectionProvider: Error setting measurement duration: $e');
      return false;
    }
  }

  @override
  void dispose() {
    _nexRingService.dispose();
    super.dispose();
  }
}
