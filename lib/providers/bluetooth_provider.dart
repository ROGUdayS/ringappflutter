import 'package:flutter/foundation.dart';
import 'dart:io';
import '../services/bluetooth_service.dart';
import '../services/binding_service.dart';
// import '../services/health_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BluetoothProvider extends ChangeNotifier {
  final BluetoothService _bluetoothService = BluetoothService();
  final BindingService _bindingService = BindingService();

  // State variables
  bool _isInitialized = false;
  bool _isConnected = false;
  bool _isScanning = false;
  BluetoothState _bluetoothState = BluetoothState.unknown;
  ConnectionState _connectionState = ConnectionState.disconnected;
  String? _connectedDeviceId;
  String? _connectedDeviceName;
  int _connectedDeviceBattery = 0;
  DateTime? _lastSyncTime;

  // Enhanced connection progress state
  ConnectionProgress? _currentConnectionProgress;
  String? _connectionError;
  bool _connectionCancelled = false;

  // Device information
  String? _deviceFirmwareVersion;
  int? _deviceColor;
  String? _deviceSize;
  int? _deviceChargingMode;
  int? _deviceBatteryState;
  int? _deviceProductModel;

  // Scan results
  List<BluetoothDevice> _discoveredDevices = [];

  // Binding state
  bool _isDeviceBound = false;
  String? _boundDeviceId;

  // Permission cache
  bool? _permissionsCached = null;
  DateTime? _permissionCacheTime;
  static const Duration _permissionCacheDuration = Duration(minutes: 5);

  // Getters
  bool get isInitialized => _isInitialized;
  bool get isConnected => _isConnected;
  bool get isScanning => _isScanning;
  bool get isConnecting => _connectionState == ConnectionState.connecting;
  bool get isDisconnected => _connectionState == ConnectionState.disconnected;
  BluetoothState get bluetoothState => _bluetoothState;
  ConnectionState get connectionState => _connectionState;
  String? get connectedDeviceId => _connectedDeviceId;
  String? get connectedDeviceName => _connectedDeviceName;
  int get connectedDeviceBattery => _connectedDeviceBattery;
  DateTime? get lastSyncTime => _lastSyncTime;
  List<BluetoothDevice> get discoveredDevices => _discoveredDevices;
  bool get isDeviceBound => _isDeviceBound;
  String? get boundDeviceId => _boundDeviceId;

  // Enhanced connection progress getters
  ConnectionProgress? get currentConnectionProgress => _currentConnectionProgress;
  String? get connectionError => _connectionError;
  bool get connectionCancelled => _connectionCancelled;
  Stream<ConnectionProgress> get connectionProgressStream => _bluetoothService.connectionProgressStream;
  Stream<ConnectionEvent> get connectionEventStream => _bluetoothService.detailedConnectionEventStream;

  // Device info getters
  String? get deviceFirmwareVersion => _deviceFirmwareVersion;
  int? get deviceColor => _deviceColor;
  String? get deviceSize => _deviceSize;
  int? get deviceChargingMode => _deviceChargingMode;
  int? get deviceBatteryState => _deviceBatteryState;
  int? get deviceProductModel => _deviceProductModel;

  /// Get current charging status as boolean
  bool get isCharging => _deviceBatteryState == 1;

  /// Get device model as string (e.g., "SR23", "SR28")
  String? get deviceModelString {
    if (_deviceProductModel == null) return null;
    switch (_deviceProductModel) {
      case 51:
        return 'SR23';
      case 52:
        return 'SR28';
      case 53:
        return 'SR28C';
      default:
        return 'SR${_deviceProductModel}';
    }
  }

  BluetoothService get bluetoothService =>
      _bluetoothService; // Expose for testing

  BluetoothProvider() {
    _initialize();
  }

  Future<void> _initialize() async {
    // Test plugin first
    if (Platform.isIOS) {
      final testResult = await _bluetoothService.testPlugin();
      print('BluetoothProvider: Plugin test result: $testResult');
    }

    // Listen to Bluetooth state changes
    _bluetoothService.bluetoothStateStream.listen((state) {
      _bluetoothState = state;
      notifyListeners();
    });

    // Listen to connection state changes
    _bluetoothService.connectionStateStream.listen((state) {
      print('BluetoothProvider: Connection state stream received: $state');
      _connectionState = state;
      if (state == ConnectionState.connected) {
        print('BluetoothProvider: Setting _isConnected to true');
        _lastSyncTime = DateTime.now();
        _isConnected = true;

        // Trigger pending workout sync when device connects
        _triggerPendingWorkoutSync();
      } else if (state == ConnectionState.disconnected) {
        print('BluetoothProvider: Setting _isConnected to false');
        _isConnected = false;
        // If we have a bound device, attempt reconnection in background
        if (_isDeviceBound && _boundDeviceId != null) {
          print(
            'BluetoothProvider: Device disconnected but bound, attempting reconnection...',
          );
          _attemptReconnectInBackground();
        }
      }
      print(
        'BluetoothProvider: Current _isConnected: $_isConnected, _connectionState: $_connectionState',
      );
      notifyListeners();
    });

    // Listen to connection progress updates
    _bluetoothService.connectionProgressStream.listen((progress) {
      _currentConnectionProgress = progress;
      _connectionError = progress.errorMessage;
      
      // Update connection state based on detailed state
      if (progress.state == DetailedConnectionState.connected) {
        _connectionState = ConnectionState.connected;
      } else if (progress.state == DetailedConnectionState.failed || 
                 progress.state == DetailedConnectionState.disconnected) {
        _connectionState = ConnectionState.disconnected;
      } else {
        _connectionState = ConnectionState.connecting;
      }
      
      notifyListeners();
    });

    // Listen to detailed connection events
    _bluetoothService.detailedConnectionEventStream.listen((event) {
      // Handle ConnectionEvent objects
      if (event.type == 'error') {
        _connectionError = event.data['message'] as String?;
        notifyListeners();
      } else if (event.type == 'deviceFound') {
        // Handle device found events
      } else if (event.type == 'success') {
        // Handle success events
      }
    });

    // Listen to connection events for custom states  
    _bluetoothService.connectionEventStream.listen((event) {
      final eventType = event['type'] as String?;
      final state = event['state'] as String?;

      if (eventType == 'connectionState' && state == 'ready_to_connect') {
        print(
          'BluetoothProvider: Received ready_to_connect state, attempting reconnection...',
        );
        // Automatically attempt reconnection when ready
        _attemptReconnectInBackground();
      } else if (eventType == 'batteryUpdate') {
        // Handle battery updates from native platforms using standardized handler
        _handleBatteryUpdate(event);

        // Update connection status if this is our connected device
        final deviceId = event['deviceId'] as String?;
        if (deviceId == _connectedDeviceId) {
          print(
            'BluetoothProvider: Updated battery info for connected device',
          );
        }
      }
    });

    // Listen to scan results
    _bluetoothService.scanResultsStream.listen((devices) {
      _discoveredDevices = devices;
      notifyListeners();
    });

    // Initialize the service
    _isInitialized = await _bluetoothService.initialize();

    // Load cached permission state first
    await _loadCachedPermissions();

    // Only check if permissions are already granted, don't request them
    if (_isInitialized) {
      await checkPermissionsOnly();

      // Check for existing binding first (fast check)
      await checkExistingBinding();

      // Check if we're already connected to a device (from background service)
      await checkExistingConnection();

      // If we have a bound device but no active connection, try to reconnect immediately
      if (_isDeviceBound && _boundDeviceId != null && !isConnected) {
        print(
          'BluetoothProvider: Starting immediate reconnection for bound device...',
        );
        // Start reconnection immediately, not in background
        await attemptReconnectToBoundDevice();
      }
    }

    notifyListeners();
  }

  /// Load cached permission state from SharedPreferences
  Future<void> _loadCachedPermissions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedPermissions = prefs.getBool('bluetooth_permissions_granted');
      final cacheTime = prefs.getInt('bluetooth_permissions_cache_time');

      if (cachedPermissions != null && cacheTime != null) {
        final cacheDateTime = DateTime.fromMillisecondsSinceEpoch(cacheTime);
        final now = DateTime.now();

        // Check if cache is still valid
        if (now.difference(cacheDateTime) < _permissionCacheDuration) {
          _permissionsCached = cachedPermissions;
          _permissionCacheTime = cacheDateTime;
          print(
            'BluetoothProvider: Loaded cached permissions: $_permissionsCached (cached at $_permissionCacheTime)',
          );
        } else {
          print('BluetoothProvider: Permission cache expired, will recheck');
          _permissionsCached = null;
          _permissionCacheTime = null;
        }
      }
    } catch (e) {
      print('BluetoothProvider: Error loading cached permissions: $e');
      _permissionsCached = null;
      _permissionCacheTime = null;
    }
  }

  /// Save permission state to SharedPreferences
  Future<void> _saveCachedPermissions(bool granted) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('bluetooth_permissions_granted', granted);
      await prefs.setInt(
        'bluetooth_permissions_cache_time',
        DateTime.now().millisecondsSinceEpoch,
      );

      _permissionsCached = granted;
      _permissionCacheTime = DateTime.now();
      print('BluetoothProvider: Cached permissions: $granted');
    } catch (e) {
      print('BluetoothProvider: Error saving cached permissions: $e');
    }
  }

  /// Clear permission cache (useful when permissions are denied)
  Future<void> clearPermissionCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('bluetooth_permissions_granted');
      await prefs.remove('bluetooth_permissions_cache_time');

      _permissionsCached = null;
      _permissionCacheTime = null;
      print('BluetoothProvider: Permission cache cleared');
    } catch (e) {
      print('BluetoothProvider: Error clearing permission cache: $e');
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
          'BluetoothProvider: Using cached permissions: $_permissionsCached',
        );
        if (_permissionsCached!) {
          _bluetoothState = BluetoothState.on;
          notifyListeners();
          return true;
        } else {
          _bluetoothState = BluetoothState.unauthorized;
          notifyListeners();
          return false;
        }
      }
    }

    // Check current permission state
    final hasPermissions = await _bluetoothService.hasPermissions();
    final isAvailable = await _bluetoothService.isAvailable();

    // Cache the result
    await _saveCachedPermissions(hasPermissions);

    if (hasPermissions && isAvailable) {
      _bluetoothState = BluetoothState.on;
      notifyListeners();
      return true;
    } else {
      if (!hasPermissions) {
        _bluetoothState = BluetoothState.unauthorized;
        notifyListeners();
      }
      return false;
    }
  }

  /// Check if we're already connected to a device (from background service)
  Future<void> checkExistingConnection() async {
    try {
      final connectionState = await _bluetoothService.getConnectionState();
      if (connectionState != null) {
        final state = connectionState['state'] as String?;
        final deviceId = connectionState['deviceId'] as String?;
        final deviceName = connectionState['deviceName'] as String?;

        print(
          'BluetoothProvider: Existing connection state: $state, device: $deviceId',
        );

        if (state == 'connected' && deviceId != null) {
          _connectedDeviceId = deviceId;
          _connectedDeviceName = deviceName;
          _connectionState = ConnectionState.connected;
          _isConnected =
              true; // Ensure _isConnected is set when connection state is already connected

          // Try to get device info
          await refreshConnectedDeviceInfo();

          print(
            'BluetoothProvider: Restored connection to device: $deviceName ($deviceId)',
          );
        }
      }
    } catch (e) {
      print('BluetoothProvider: Error checking existing connection: $e');
    }
  }

  /// Check for existing binding state
  Future<void> checkExistingBinding() async {
    try {
      final bindingInfo = await _bindingService.getBindingInfo();
      if (bindingInfo != null) {
        _boundDeviceId = bindingInfo['deviceId'] as String?;
        _isDeviceBound = true;
        print(
          'BluetoothProvider: Found existing binding for device: $_boundDeviceId',
        );
        notifyListeners();
      } else {
        _isDeviceBound = false;
        _boundDeviceId = null;
        print('BluetoothProvider: No existing binding found');
      }
    } catch (e) {
      print('BluetoothProvider: Error checking existing binding: $e');
    }
  }

  /// Attempt to reconnect to a bound device
  Future<void> attemptReconnectToBoundDevice() async {
    if (!_isInitialized || _boundDeviceId == null || isConnected) {
      return;
    }

    print(
      'BluetoothProvider: Attempting to reconnect to bound device: $_boundDeviceId',
    );

    try {
      // First check if we have permissions
      final hasPermissions = await checkPermissionsOnly();
      if (!hasPermissions) {
        print('BluetoothProvider: No permissions, cannot reconnect');
        return;
      }

      // Start scanning to find the bound device
      _isScanning = true;
      notifyListeners();

      final scanSuccess = await _bluetoothService.startScan();
      if (!scanSuccess) {
        print('BluetoothProvider: Failed to start scan for reconnection');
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
          orElse: () => BluetoothDevice(
            id: '',
            name: '',
            rssi: -100,
            isConnectable: false,
          ),
        );

        if (boundDevice.id.isNotEmpty) {
          deviceFound = true;
          print('BluetoothProvider: Found bound device: ${boundDevice.name}');

          // Stop scanning
          await _bluetoothService.stopScan();
          _isScanning = false;
          notifyListeners();

          // Attempt to connect using native method first
          print('BluetoothProvider: Attempting native reconnection...');
          final connectSuccess = await _bluetoothService
              .attemptReconnectToBoundDevice(boundDevice.id);

          if (connectSuccess) {
            print(
              'BluetoothProvider: Native reconnection initiated, waiting for stability...',
            );

            // Wait longer for connection to stabilize
            await Future.delayed(const Duration(seconds: 5));

            // Verify connection is still active
            try {
              final connectionState = await _bluetoothService
                  .getConnectionState();
              if (connectionState != null &&
                  connectionState['state'] == 'connected') {
                _connectedDeviceId = boundDevice.id;
                _connectedDeviceName = boundDevice.name;
                _connectionState = ConnectionState.connected;
                _isConnected = true;

                print('BluetoothProvider: Reconnection verified as stable');

                // Ensure ring service is registered before getting device info
                try {
                  await _bluetoothService.ensureRingServiceRegistered();
                  print(
                    'BluetoothProvider: Ring service registration completed',
                  );
                  
                  // After successful ring service registration, perform SDK-required initialization
                  await _performPostConnectionSetup();
                } catch (e) {
                  print(
                    'BluetoothProvider: Ring service registration failed: $e',
                  );
                }

                // Wait a bit more for ring service registration to complete
                await Future.delayed(const Duration(seconds: 1));

                // Refresh device info
                try {
                  await refreshConnectedDeviceInfo();
                  print(
                    'BluetoothProvider: Device info refreshed after reconnection',
                  );
                } catch (e) {
                  print('BluetoothProvider: Failed to refresh device info: $e');
                }

                // Start background service
                try {
                  await startBackgroundService();
                  print('BluetoothProvider: Background service started');
                } catch (e) {
                  print(
                    'BluetoothProvider: Failed to start background service: $e',
                  );
                }

                // Start battery monitoring for real-time updates
                try {
                  await _bluetoothService.startBatteryMonitoring();
                  print('BluetoothProvider: Battery monitoring started');
                } catch (e) {
                  print(
                    'BluetoothProvider: Failed to start battery monitoring: $e',
                  );
                }

                notifyListeners();
              } else {
                print(
                  'BluetoothProvider: Reconnection failed - connection not stable',
                );
                _connectionState = ConnectionState.disconnected;
                _isConnected = false;
                notifyListeners();
              }
            } catch (e) {
              print('BluetoothProvider: Error verifying reconnection: $e');
              _connectionState = ConnectionState.disconnected;
              _isConnected = false;
              notifyListeners();
            }
          } else {
            // Fallback to regular connect method
            print(
              'BluetoothProvider: Native reconnection failed, trying regular connect...',
            );
            final fallbackSuccess = await _bluetoothService.connect(
              boundDevice.id,
            );
            if (fallbackSuccess) {
              _connectedDeviceId = boundDevice.id;
              _connectedDeviceName = boundDevice.name;
              _connectionState = ConnectionState.connected;
              _isConnected = true;

              print(
                'BluetoothProvider: Successfully reconnected using fallback method: ${boundDevice.name}',
              );

              // Wait for connection to stabilize and services to be discovered
              await Future.delayed(const Duration(seconds: 3));

              // Ensure ring service is registered before getting device info
              await _bluetoothService.ensureRingServiceRegistered();
              
              // After successful ring service registration, perform SDK-required initialization
              await _performPostConnectionSetup();

              // Wait a bit more for ring service registration to complete
              await Future.delayed(const Duration(seconds: 1));

              // Refresh device info
              await refreshConnectedDeviceInfo();

              // Start background service
              await startBackgroundService();

              // Start battery monitoring for real-time updates
              try {
                await _bluetoothService.startBatteryMonitoring();
                print(
                  'BluetoothProvider: Battery monitoring started (fallback)',
                );
              } catch (e) {
                print(
                  'BluetoothProvider: Failed to start battery monitoring (fallback): $e',
                );
              }

              notifyListeners();
            } else {
              print('BluetoothProvider: Failed to reconnect to bound device');
            }
          }
          break;
        }
      }

      if (!deviceFound) {
        print(
          'BluetoothProvider: Bound device not found after $maxAttempts seconds',
        );
        await _bluetoothService.stopScan();
        _isScanning = false;
        notifyListeners();
      }
    } catch (e) {
      print('BluetoothProvider: Error during reconnection attempt: $e');
      _isScanning = false;
      notifyListeners();
    }
  }

  /// Attempt to reconnect to bound device in background (non-blocking)
  void _attemptReconnectInBackground() {
    Future.delayed(const Duration(seconds: 2), () async {
      if (_boundDeviceId != null && !isConnected) {
        print('BluetoothProvider: Starting background reconnection...');
        await attemptReconnectToBoundDevice();
      }
    });
  }

  /// Trigger pending workout sync when device connects
  void _triggerPendingWorkoutSync() {
    // Use a delayed call to ensure the connection is fully established
    Future.delayed(const Duration(seconds: 2), () {
      print('BluetoothProvider: Triggering pending workout sync...');
      // This will be handled by the workout screen when it detects connection
      notifyListeners();
    });
  }

  /// Check if Bluetooth is available and request permissions if needed
  Future<bool> checkAndRequestPermissions() async {
    if (!_isInitialized) {
      return false;
    }

    // First check if we have cached permissions that are still valid
    if (_permissionsCached != null && _permissionCacheTime != null) {
      final now = DateTime.now();
      if (now.difference(_permissionCacheTime!) < _permissionCacheDuration) {
        print(
          'BluetoothProvider: Using cached permissions for request check: $_permissionsCached',
        );
        if (_permissionsCached!) {
          final isAvailable = await _bluetoothService.isAvailable();
          if (isAvailable) {
            _bluetoothState = BluetoothState.on;
            notifyListeners();
            return true;
          }
        }
      }
    }

    // Check current permission state
    final hasPermissions = await _bluetoothService.hasPermissions();
    if (hasPermissions) {
      final isAvailable = await _bluetoothService.isAvailable();
      if (isAvailable) {
        _bluetoothState = BluetoothState.on;
        notifyListeners();
        // Cache the successful permission state
        await _saveCachedPermissions(true);
        return true;
      }
    }

    // Only request permissions if not already granted
    final permissionsGranted = await _bluetoothService
        .forceRequestPermissions();

    // Now check if Bluetooth is available (adapter, etc.)
    final isAvailable = await _bluetoothService.isAvailable();

    if (permissionsGranted && isAvailable) {
      // Update Bluetooth state after permissions are granted
      _bluetoothState = BluetoothState.on;
      notifyListeners();
      // Cache the successful permission state
      await _saveCachedPermissions(true);
      return true;
    } else {
      if (!permissionsGranted) {
        _bluetoothState = BluetoothState.unauthorized;
        notifyListeners();
        // Cache the failed permission state
        await _saveCachedPermissions(false);
      }
      return false;
    }
  }

  /// Start scanning for Bluetooth devices
  Future<bool> startScan() async {
    if (!_isInitialized) {
      return false;
    }

    // First check if we already have permissions
    final hasPermissions = await checkPermissionsOnly();

    if (!hasPermissions) {
      // Only request permissions when user actually wants to scan
      final permissionsGranted = await checkAndRequestPermissions();
      if (!permissionsGranted) {
        return false;
      }
    }

    _isScanning = true;
    notifyListeners();

    final success = await _bluetoothService.startScan();

    if (!success) {
      _isScanning = false;
      notifyListeners();

      // If scan failed due to permissions, try requesting them again
      if (_bluetoothState == BluetoothState.unauthorized) {
        final permissionsGranted = await _bluetoothService.requestPermissions();
        if (permissionsGranted) {
          // Try scanning again
          _isScanning = true;
          notifyListeners();
          final retrySuccess = await _bluetoothService.startScan();
          if (!retrySuccess) {
            _isScanning = false;
            notifyListeners();
          }
          return retrySuccess;
        }
      }
    }

    return success;
  }

  /// Stop scanning for Bluetooth devices
  Future<bool> stopScan() async {
    if (!_isInitialized) {
      return false;
    }

    final success = await _bluetoothService.stopScan();
    _isScanning = false;
    notifyListeners();
    return success;
  }

  /// Cancel current connection attempt
  Future<bool> cancelConnection() async {
    if (!_isInitialized) {
      return false;
    }

    print('BluetoothProvider: Cancelling connection attempt...');
    _connectionCancelled = true;
    final success = await _bluetoothService.cancelConnection();
    if (success) {
      _connectionState = ConnectionState.disconnected;
      _currentConnectionProgress = null;
      _connectionError = null;
      _connectionCancelled = false;
      notifyListeners();
    }
    return success;
  }

  /// Connect to a specific device with progress tracking
  Future<bool> connectToDevice(BluetoothDevice device) async {
    if (!_isInitialized) {
      return false;
    }

    print(
      'BluetoothProvider: Starting connection to device: ${device.name} (${device.id})',
    );

    // Reset connection state
    _connectionCancelled = false;
    _connectionError = null;
    _currentConnectionProgress = null;

    // Set connecting state immediately
    _connectionState = ConnectionState.connecting;
    notifyListeners();

    // Use enhanced connection method with progress tracking
    final success = await _bluetoothService.connectWithProgress(device.id);
    if (success) {
      print(
        'BluetoothProvider: Initial connection successful, waiting for stability...',
      );

      // Wait for connection to stabilize - don't assume connected yet
      await Future.delayed(const Duration(seconds: 2));

      // Check if we're still connected (not disconnected by status 133)
      if (_connectionState != ConnectionState.connected) {
        print(
          'BluetoothProvider: Connection was not stable, checking actual state...',
        );

        // Try to get actual connection state from native side
        try {
          final connectionState = await _bluetoothService.getConnectionState();
          if (connectionState != null &&
              connectionState['state'] == 'connected') {
            print(
              'BluetoothProvider: Native side confirms connection, proceeding...',
            );
            _connectedDeviceId = device.id;
            _connectedDeviceName = device.name;
            _connectionState = ConnectionState.connected;
            _isConnected =
                true; // Ensure _isConnected is set when manually setting connected state
          } else {
            print(
              'BluetoothProvider: Native side shows disconnected, connection failed',
            );
            _connectionState = ConnectionState.disconnected;
            _isConnected =
                false; // Ensure _isConnected is set to false when connection fails
            notifyListeners();
            return false;
          }
        } catch (e) {
          print('BluetoothProvider: Error checking connection state: $e');
          _connectionState = ConnectionState.disconnected;
          _isConnected =
              false; // Ensure _isConnected is set to false when connection fails
          notifyListeners();
          return false;
        }
      } else {
        // Connection state was already set to connected by stream listener
        _connectedDeviceId = device.id;
        _connectedDeviceName = device.name;
        _isConnected =
            true; // Ensure _isConnected is set when connection state is already connected
      }

      print('BluetoothProvider: Connection stable, setting up services...');

      // Wait longer for services to be discovered and stabilized
      await Future.delayed(const Duration(seconds: 4));

      // Now try to ensure ring service is registered
      try {
        await _bluetoothService.ensureRingServiceRegistered();
        print('BluetoothProvider: Ring service registration successful');
        
        // After successful ring service registration, perform SDK-required initialization
        await _performPostConnectionSetup();
      } catch (e) {
        print('BluetoothProvider: Ring service registration failed: $e');
        // Don't fail the connection for this, we can retry later
      }

      // Wait a bit more for ring service registration to complete
      await Future.delayed(const Duration(seconds: 1));

      // Try to get device info
      try {
        await refreshConnectedDeviceInfo();
        print('BluetoothProvider: Device info retrieved successfully');
      } catch (e) {
        print('BluetoothProvider: Failed to get device info initially: $e');
        // Don't fail connection for this, can be retried
      }

      // Check if device is already bound using native method
      try {
        final isBound = await _bluetoothService.checkDeviceBindingState();
        if (!isBound) {
          // Try to bind the device
          print('BluetoothProvider: Device not bound, attempting to bind...');
          final bindSuccess = await _bluetoothService.bindDevice(
            device.id,
            device.name,
          );
          if (bindSuccess) {
            _isDeviceBound = true;
            _boundDeviceId = device.id;
            print('BluetoothProvider: Device bound successfully');
          } else {
            print('BluetoothProvider: Failed to bind device');
          }
        } else {
          _isDeviceBound = true;
          _boundDeviceId = device.id;
          print('BluetoothProvider: Device already bound');
        }
      } catch (e) {
        print('BluetoothProvider: Error checking/setting binding state: $e');
        // Assume device is bound if we get here successfully
        _isDeviceBound = true;
        _boundDeviceId = device.id;
      }

      // Start background service only if everything succeeded
      try {
        await startBackgroundService();
        print('BluetoothProvider: Background service started');
      } catch (e) {
        print('BluetoothProvider: Failed to start background service: $e');
      }

      // Start battery monitoring for real-time updates
      try {
        await _bluetoothService.startBatteryMonitoring();
        print('BluetoothProvider: Battery monitoring started');
      } catch (e) {
        print('BluetoothProvider: Failed to start battery monitoring: $e');
      }

      notifyListeners();
      return true;
    } else {
      print('BluetoothProvider: Initial connection failed');
      _connectionState = ConnectionState.disconnected;
      _isConnected =
          false; // Ensure _isConnected is set to false when initial connection fails
      notifyListeners();
      return false;
    }
  }

  /// Disconnect from the current device
  Future<bool> disconnect() async {
    if (!_isInitialized) {
      return false;
    }

    // Stop background service first
    await stopBackgroundService();

    final success = await _bluetoothService.disconnect();
    if (success) {
      _connectedDeviceId = null;
      _connectedDeviceName = null;
      _connectedDeviceBattery = 0;
      // Note: We don't unbind here - binding persists even when disconnected
      notifyListeners();
    }
    return success;
  }

  /// Disconnect from device temporarily (keep binding state)
  Future<bool> disconnectDevice() async {
    if (!_isInitialized || !isConnected) {
      return false;
    }

    print('BluetoothProvider: Temporarily disconnecting from device...');
    final success = await _bluetoothService.disconnectDevice();
    if (success) {
      _connectedDeviceId = null;
      _connectedDeviceName = null;
      _connectedDeviceBattery = 0;
      _connectionState = ConnectionState.disconnected;
      _isConnected =
          false; // Ensure _isConnected is set to false when disconnecting

      // Stop background service
      await stopBackgroundService();

      notifyListeners();
      print(
        'BluetoothProvider: Device disconnected temporarily (binding preserved)',
      );
    }
    return success;
  }

  /// Forget device completely (unbind and clear all data)
  Future<bool> forgetDevice() async {
    if (!_isInitialized) {
      return false;
    }

    print('BluetoothProvider: Forgetting device completely...');

    // First disconnect if connected
    if (isConnected) {
      await disconnectDevice();
    }

    // Forget device on native side (unbinds and clears SharedPreferences)
    final success = await _bluetoothService.forgetDevice();
    if (success) {
      // Clear all local state
      _isDeviceBound = false;
      _boundDeviceId = null;
      _connectedDeviceId = null;
      _connectedDeviceName = null;
      _connectedDeviceBattery = 0;
      _connectionState = ConnectionState.disconnected;
      _isConnected =
          false; // Ensure _isConnected is set to false when forgetting device

      notifyListeners();
      print('BluetoothProvider: Device forgotten successfully');
    }
    return success;
  }

  /// Get the current connected device information
  Future<void> refreshConnectedDeviceInfo() async {
    print(
      'BluetoothProvider: refreshConnectedDeviceInfo called - _isInitialized: $_isInitialized, _isConnected: $_isConnected, isConnected: $isConnected',
    );
    if (!_isInitialized || !isConnected) {
      print(
        'BluetoothProvider: Cannot refresh device info - not initialized or not connected',
      );
      return;
    }

    print('BluetoothProvider: Refreshing connected device info...');

    // First try to ensure ring service is registered
    try {
      await _bluetoothService.ensureRingServiceRegistered();
    } catch (e) {
      print(
        'BluetoothProvider: Warning - could not ensure ring service registration: $e',
      );
    }

    final deviceInfo = await _bluetoothService.getConnectedDevice();
    print('BluetoothProvider: Received device info: $deviceInfo');

    if (deviceInfo != null) {
      // Update device information with the data from native side
      _connectedDeviceBattery = deviceInfo['battery'] ?? 0;
      _deviceBatteryState = deviceInfo['batteryState'];
      _deviceFirmwareVersion = deviceInfo['firmwareVersion'];
      // Convert deviceSize to string if it's an integer (Android SDK returns int)
      final deviceSizeRaw = deviceInfo['deviceSize'];
      _deviceSize = deviceSizeRaw != null ? deviceSizeRaw.toString() : null;
      _deviceColor = deviceInfo['deviceColor'];
      _deviceChargingMode = deviceInfo['chargingMode'];
      _deviceProductModel = deviceInfo['productModel'];
      _lastSyncTime = DateTime.now();

      print(
        'BluetoothProvider: Updated device info - Battery: $_connectedDeviceBattery%, Firmware: $_deviceFirmwareVersion, Size: $_deviceSize, Color: $_deviceColor, Model: $_deviceProductModel',
      );

      notifyListeners();
    } else {
      print('BluetoothProvider: No device info received from native side');
    }
  }

  /// Clear discovered devices
  void clearDiscoveredDevices() {
    _discoveredDevices.clear();
    notifyListeners();
  }

  /// Get device by ID
  BluetoothDevice? getDeviceById(String deviceId) {
    try {
      return _discoveredDevices.firstWhere((device) => device.id == deviceId);
    } catch (e) {
      return null;
    }
  }

  /// Handle battery update events from native platforms
  void _handleBatteryUpdate(Map<String, dynamic> data) {
    final batteryLevel = data['batteryLevel'] as int?;
    final batteryState = data['batteryState'] as int?;
    final isCharging = data['isCharging'] as bool?;
    final voltage = data['voltage'] as int?;

    print(
      'BluetoothProvider: Received battery update - Level: $batteryLevel, State: $batteryState, Charging: $isCharging, Voltage: $voltage',
    );

    // Update battery level
    if (batteryLevel != null && batteryLevel >= 0) {
      _connectedDeviceBattery = batteryLevel;
    }

    // Update battery state (charging status)
    if (batteryState != null) {
      final oldState = _deviceBatteryState;
      _deviceBatteryState = batteryState;

      if (oldState != batteryState) {
        print(
          'BluetoothProvider: Battery state changed from $oldState to $batteryState',
        );
      }
    }

    // Update charging status from boolean if available
    if (isCharging != null) {
      final newState = isCharging ? 1 : 0;
      if (_deviceBatteryState != newState) {
        _deviceBatteryState = newState;
        print(
          'BluetoothProvider: Charging state updated to ${isCharging ? "charging" : "discharging"}',
        );
      }
    }

    // CRITICAL: Notify listeners immediately for real-time UI updates
    print(
      'BluetoothProvider: About to notify listeners - current state: $_deviceBatteryState, isCharging: ${_deviceBatteryState == 1}',
    );
    notifyListeners();

    // Also notify any HealthProvider listeners if available
    // This ensures the UI charging status updates immediately
    print(
      'BluetoothProvider: Notified listeners of battery state change - UI should update immediately',
    );
  }

  /// Get battery information (now uses cached values from automatic monitoring)
  Future<void> getBatteryInfo() async {
    try {
      if (!_isConnected) {
        print('BluetoothProvider: Cannot get battery info - not connected');
        return;
      }

      // Request fresh battery status from device
      final success = await _bluetoothService.requestBatteryStatus();
      if (success) {
        print('BluetoothProvider: Battery status request sent successfully');
      } else {
        print('BluetoothProvider: Failed to request battery status');
      }
    } catch (e) {
      print('BluetoothProvider: Error requesting battery info: $e');
    }
  }

  /// Check if a device is the currently connected device
  bool isConnectedDevice(BluetoothDevice device) {
    return _connectedDeviceId == device.id && isConnected;
  }

  /// Get connection status text
  String getConnectionStatusText() {
    switch (_connectionState) {
      case ConnectionState.disconnected:
        return 'Disconnected';
      case ConnectionState.connecting:
        return 'Connecting...';
      case ConnectionState.connected:
        return 'Connected';
      case ConnectionState.disconnecting:
        return 'Disconnecting...';
    }
  }

  /// Get Bluetooth state text
  String getBluetoothStateText() {
    switch (_bluetoothState) {
      case BluetoothState.unknown:
        return 'Unknown';
      case BluetoothState.unavailable:
        return 'Unavailable';
      case BluetoothState.unauthorized:
        return 'Permission Required';
      case BluetoothState.turningOn:
        return 'Turning On...';
      case BluetoothState.on:
        return 'On';
      case BluetoothState.turningOff:
        return 'Turning Off...';
      case BluetoothState.off:
        return 'Off';
    }
  }

  /// Get signal strength indicator
  String getSignalStrengthIndicator(int rssi) {
    if (rssi >= -50) return '●●●●●';
    if (rssi >= -60) return '●●●●○';
    if (rssi >= -70) return '●●●○○';
    if (rssi >= -80) return '●●○○○';
    return '●○○○○';
  }

  /// Get time since last sync
  String getTimeSinceLastSync() {
    if (_lastSyncTime == null) {
      return 'Never';
    }

    final difference = DateTime.now().difference(_lastSyncTime!);
    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes} min ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} hours ago';
    } else {
      return '${difference.inDays} days ago';
    }
  }

  /// Device Management Methods
  Future<void> rebootDevice() async {
    if (!_isInitialized || !isConnected) {
      return;
    }
    await _bluetoothService.rebootDevice();
  }

  Future<void> shutdownDevice() async {
    if (!_isInitialized || !isConnected) {
      return;
    }
    await _bluetoothService.shutdownDevice();
  }

  Future<void> factoryResetDevice() async {
    if (!_isInitialized || !isConnected) {
      return;
    }
    await _bluetoothService.factoryResetDevice();
  }

  Future<void> bindNewDevice() async {
    if (!_isInitialized || !isConnected) {
      return;
    }

    final success = await _bluetoothService.bindDevice(
      _connectedDeviceId!,
      _connectedDeviceName!,
    );
    if (success) {
      _isDeviceBound = true;
      _boundDeviceId = _connectedDeviceId;
      print('BluetoothProvider: Device manually bound');
      notifyListeners();
    }
  }

  Future<void> unbindDevice() async {
    if (!_isInitialized || !isConnected) {
      return;
    }

    final success = await _bluetoothService.unbindDevice();
    if (success) {
      _isDeviceBound = false;
      _boundDeviceId = null;
      print('BluetoothProvider: Device manually unbound');
      notifyListeners();
    }
  }

  Future<void> checkFirmwareUpdate() async {
    if (!_isInitialized || !isConnected) {
      return;
    }
    await _bluetoothService.checkFirmwareUpdate();
  }

  Future<void> startFirmwareUpgrade(String filePath) async {
    if (!_isInitialized || !isConnected) {
      return;
    }
    await _bluetoothService.startFirmwareUpgrade(filePath);
  }

  /// Manually request battery status from device
  Future<void> requestBatteryStatus() async {
    if (!_isInitialized || !isConnected) {
      print(
        'BluetoothProvider: Cannot request battery status - not initialized or not connected',
      );
      return;
    }

    print('BluetoothProvider: Manually requesting battery status...');
    try {
      await _bluetoothService.requestBatteryStatus();
    } catch (e) {
      print('BluetoothProvider: Error requesting battery status: $e');
    }
  }

  /// Refresh device information
  Future<void> refreshDeviceInfo() async {
    if (!_isInitialized || !isConnected) {
      print(
        'BluetoothProvider: Cannot refresh device info - not initialized or not connected',
      );
      return;
    }

    print('BluetoothProvider: Starting device info refresh...');

    // First ensure ring service is registered
    try {
      await _bluetoothService.ensureRingServiceRegistered();
    } catch (e) {
      print(
        'BluetoothProvider: Warning - could not ensure ring service registration: $e',
      );
    }

    // First trigger the native side to refresh device info
    await _bluetoothService.refreshDeviceInfo();

    // Wait a bit for the native side to process
    await Future.delayed(const Duration(milliseconds: 500));

    // Then get the updated device info
    await refreshConnectedDeviceInfo();

    print('BluetoothProvider: Device info refresh completed');
  }

  /// Background Service Methods
  /// Start background service to maintain connection when app is closed
  Future<bool> startBackgroundService() async {
    if (!_isInitialized || !isConnected || _connectedDeviceId == null) {
      print(
        'BluetoothProvider: Cannot start background service - not connected or no device ID',
      );
      return false;
    }

    print(
      'BluetoothProvider: Starting background service for device: $_connectedDeviceId',
    );
    final success = await _bluetoothService.startBackgroundService(
      _connectedDeviceId!,
      _connectedDeviceName,
    );

    if (success) {
      print('BluetoothProvider: Background service started successfully');
    } else {
      print('BluetoothProvider: Failed to start background service');
    }

    return success;
  }

  /// Stop background service
  Future<bool> stopBackgroundService() async {
    print('BluetoothProvider: Stopping background service');
    final success = await _bluetoothService.stopBackgroundService();

    if (success) {
      print('BluetoothProvider: Background service stopped successfully');
    } else {
      print('BluetoothProvider: Failed to stop background service');
    }

    return success;
  }

  /// Check if background service is running
  Future<bool> isBackgroundServiceRunning() async {
    if (!_isInitialized) {
      return false;
    }

    final isRunning = await _bluetoothService.isBackgroundServiceRunning();
    print('BluetoothProvider: Background service running: $isRunning');
    return isRunning;
  }

  /// Get health measurement duration from device
  Future<int?> getHealthMeasurementDuration() async {
    if (!_isInitialized || !isConnected) {
      print(
        'BluetoothProvider: Cannot get measurement duration - not connected',
      );
      return null;
    }

    try {
      final duration = await _bluetoothService.getHealthMeasurementDuration();
      print('BluetoothProvider: Retrieved measurement duration: $duration');
      return duration;
    } catch (e) {
      print('BluetoothProvider: Error getting measurement duration: $e');
      return null;
    }
  }

  /// Set health measurement duration on device
  Future<bool> setHealthMeasurementDuration(int durationSeconds) async {
    if (!_isInitialized || !isConnected) {
      print(
        'BluetoothProvider: Cannot set measurement duration - not connected',
      );
      return false;
    }

    try {
      final success = await _bluetoothService.setHealthMeasurementDuration(
        durationSeconds,
      );
      print('BluetoothProvider: Set measurement duration result: $success');
      return success;
    } catch (e) {
      print('BluetoothProvider: Error setting measurement duration: $e');
      return false;
    }
  }

  /// Perform SDK-required setup after successful ring service registration
  Future<void> _performPostConnectionSetup() async {
    print('BluetoothProvider: Performing post-connection SDK setup...');
    
    // Step 1: Timestamp sync (required after every connection per SDK docs)
    try {
      print('BluetoothProvider: Starting timestamp sync...');
      final timestampSyncSuccess = await _bluetoothService.performTimestampSync();
      if (timestampSyncSuccess) {
        print('BluetoothProvider: Timestamp sync completed successfully');
      } else {
        print('BluetoothProvider: Timestamp sync failed, but continuing...');
      }
    } catch (e) {
      print('BluetoothProvider: Error during timestamp sync: $e');
      // Don't fail the connection for this, continue with setup
    }

    // Step 2: Setup automatic data sync (required for auto sync per SDK docs)
    try {
      print('BluetoothProvider: Setting up automatic data sync...');
      final autoSyncSetupSuccess = await _bluetoothService.setupAutomaticDataSync();
      if (autoSyncSetupSuccess) {
        print('BluetoothProvider: Automatic data sync setup completed successfully');
        print('BluetoothProvider: Device should now sync automatically after this');
      } else {
        print('BluetoothProvider: Automatic data sync setup failed');
      }
    } catch (e) {
      print('BluetoothProvider: Error setting up automatic data sync: $e');
      // Don't fail the connection for this
    }

    print('BluetoothProvider: Post-connection SDK setup completed');
  }

  @override
  void dispose() {
    _bluetoothService.dispose();
    super.dispose();
  }
}
