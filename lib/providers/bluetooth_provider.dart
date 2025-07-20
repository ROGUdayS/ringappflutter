import 'package:flutter/foundation.dart';
import 'dart:io';
import '../services/bluetooth_service.dart';
import '../services/binding_service.dart';

class BluetoothProvider extends ChangeNotifier {
  final BluetoothService _bluetoothService = BluetoothService();
  final BindingService _bindingService = BindingService();

  // State variables
  BluetoothState _bluetoothState = BluetoothState.unknown;
  ConnectionState _connectionState = ConnectionState.disconnected;
  List<BluetoothDevice> _discoveredDevices = [];
  bool _isScanning = false;
  bool _isInitialized = false;
  String? _connectedDeviceId;
  String? _connectedDeviceName;
  int _connectedDeviceBattery = 0;
  DateTime? _lastSyncTime;
  String? _deviceFirmwareVersion;
  int? _deviceSize;
  int? _deviceColor;
  int? _deviceChargingMode;
  int? _deviceBatteryState;
  bool _isDeviceBound = false;
  String? _boundDeviceId;

  // Getters
  BluetoothState get bluetoothState => _bluetoothState;
  ConnectionState get connectionState => _connectionState;
  List<BluetoothDevice> get discoveredDevices => _discoveredDevices;
  bool get isScanning => _isScanning;
  bool get isInitialized => _isInitialized;
  bool get isConnected => _connectionState == ConnectionState.connected;
  bool get isConnecting => _connectionState == ConnectionState.connecting;
  bool get isDisconnected => _connectionState == ConnectionState.disconnected;
  String? get connectedDeviceId => _connectedDeviceId;
  String? get connectedDeviceName => _connectedDeviceName;
  int get connectedDeviceBattery => _connectedDeviceBattery;
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get deviceFirmwareVersion => _deviceFirmwareVersion;
  int? get deviceSize => _deviceSize;
  int? get deviceColor => _deviceColor;
  int? get deviceChargingMode => _deviceChargingMode;
  int? get deviceBatteryState => _deviceBatteryState;
  bool get isDeviceBound => _isDeviceBound;
  String? get boundDeviceId => _boundDeviceId;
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
      _connectionState = state;
      if (state == ConnectionState.connected) {
        _lastSyncTime = DateTime.now();
      }
      notifyListeners();
    });

    // Listen to connection events for custom states
    _bluetoothService.connectionEventStream.listen((event) {
      if (event is Map<String, dynamic>) {
        final eventType = event['type'] as String?;
        final state = event['state'] as String?;

        if (eventType == 'connectionState' && state == 'ready_to_connect') {
          print(
            'BluetoothProvider: Received ready_to_connect state, attempting reconnection...',
          );
          // Automatically attempt reconnection when ready
          _attemptReconnectInBackground();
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

  /// Check if permissions are already granted (without requesting)
  Future<bool> checkPermissionsOnly() async {
    if (!_isInitialized) {
      return false;
    }

    // Only check if permissions are already granted
    final hasPermissions = await _bluetoothService.hasPermissions();
    final isAvailable = await _bluetoothService.isAvailable();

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
            print('BluetoothProvider: Native reconnection initiated, waiting for stability...');
            
            // Wait longer for connection to stabilize
            await Future.delayed(const Duration(seconds: 5));
            
            // Verify connection is still active
            try {
              final connectionState = await _bluetoothService.getConnectionState();
              if (connectionState != null && connectionState['state'] == 'connected') {
                _connectedDeviceId = boundDevice.id;
                _connectedDeviceName = boundDevice.name;
                _connectionState = ConnectionState.connected;

                print('BluetoothProvider: Reconnection verified as stable');

                // Ensure ring service is registered before getting device info
                try {
                  await _bluetoothService.ensureRingServiceRegistered();
                  print('BluetoothProvider: Ring service registration completed');
                } catch (e) {
                  print('BluetoothProvider: Ring service registration failed: $e');
                }
                
                // Wait a bit more for ring service registration to complete
                await Future.delayed(const Duration(seconds: 1));

                // Refresh device info
                try {
                  await refreshConnectedDeviceInfo();
                  print('BluetoothProvider: Device info refreshed after reconnection');
                } catch (e) {
                  print('BluetoothProvider: Failed to refresh device info: $e');
                }

                // Start background service
                try {
                  await startBackgroundService();
                  print('BluetoothProvider: Background service started');
                } catch (e) {
                  print('BluetoothProvider: Failed to start background service: $e');
                }

                notifyListeners();
              } else {
                print('BluetoothProvider: Reconnection failed - connection not stable');
                _connectionState = ConnectionState.disconnected;
                notifyListeners();
              }
            } catch (e) {
              print('BluetoothProvider: Error verifying reconnection: $e');
              _connectionState = ConnectionState.disconnected;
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

              print(
                'BluetoothProvider: Successfully reconnected using fallback method: ${boundDevice.name}',
              );

              // Wait for connection to stabilize and services to be discovered
              await Future.delayed(const Duration(seconds: 3));

              // Ensure ring service is registered before getting device info
              await _bluetoothService.ensureRingServiceRegistered();
              
              // Wait a bit more for ring service registration to complete
              await Future.delayed(const Duration(seconds: 1));

              // Refresh device info
              await refreshConnectedDeviceInfo();

              // Start background service
              await startBackgroundService();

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

  /// Check if Bluetooth is available and request permissions if needed
  Future<bool> checkAndRequestPermissions() async {
    if (!_isInitialized) {
      return false;
    }

    // First check if permissions are already granted
    final hasPermissions = await _bluetoothService.hasPermissions();
    if (hasPermissions) {
      final isAvailable = await _bluetoothService.isAvailable();
      if (isAvailable) {
        _bluetoothState = BluetoothState.on;
        notifyListeners();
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
      return true;
    } else {
      if (!permissionsGranted) {
        _bluetoothState = BluetoothState.unauthorized;
        notifyListeners();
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

  /// Connect to a specific device
  Future<bool> connectToDevice(BluetoothDevice device) async {
    if (!_isInitialized) {
      return false;
    }

    print('BluetoothProvider: Starting connection to device: ${device.name} (${device.id})');
    
    // Set connecting state immediately
    _connectionState = ConnectionState.connecting;
    notifyListeners();

    final success = await _bluetoothService.connect(device.id);
    if (success) {
      print('BluetoothProvider: Initial connection successful, waiting for stability...');
      
      // Wait for connection to stabilize - don't assume connected yet
      await Future.delayed(const Duration(seconds: 2));
      
      // Check if we're still connected (not disconnected by status 133)
      if (_connectionState != ConnectionState.connected) {
        print('BluetoothProvider: Connection was not stable, checking actual state...');
        
        // Try to get actual connection state from native side
        try {
          final connectionState = await _bluetoothService.getConnectionState();
          if (connectionState != null && connectionState['state'] == 'connected') {
            print('BluetoothProvider: Native side confirms connection, proceeding...');
            _connectedDeviceId = device.id;
            _connectedDeviceName = device.name;
            _connectionState = ConnectionState.connected;
          } else {
            print('BluetoothProvider: Native side shows disconnected, connection failed');
            _connectionState = ConnectionState.disconnected;
            notifyListeners();
            return false;
          }
        } catch (e) {
          print('BluetoothProvider: Error checking connection state: $e');
          _connectionState = ConnectionState.disconnected;
          notifyListeners();
          return false;
        }
      } else {
        // Connection state was already set to connected by stream listener
        _connectedDeviceId = device.id;
        _connectedDeviceName = device.name;
      }

      print('BluetoothProvider: Connection stable, setting up services...');
      
      // Wait longer for services to be discovered and stabilized
      await Future.delayed(const Duration(seconds: 4));
      
      // Now try to ensure ring service is registered
      try {
        await _bluetoothService.ensureRingServiceRegistered();
        print('BluetoothProvider: Ring service registration successful');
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

      notifyListeners();
      return true;
    } else {
      print('BluetoothProvider: Initial connection failed');
      _connectionState = ConnectionState.disconnected;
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

      notifyListeners();
      print('BluetoothProvider: Device forgotten successfully');
    }
    return success;
  }

  /// Get the current connected device information
  Future<void> refreshConnectedDeviceInfo() async {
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
      print('BluetoothProvider: Warning - could not ensure ring service registration: $e');
    }
    
    final deviceInfo = await _bluetoothService.getConnectedDevice();
    print('BluetoothProvider: Received device info: $deviceInfo');

    if (deviceInfo != null) {
      // Update device information with the data from native side
      _connectedDeviceBattery = deviceInfo['battery'] ?? 0;
      _deviceBatteryState = deviceInfo['batteryState'];
      _deviceFirmwareVersion = deviceInfo['firmwareVersion'];
      _deviceSize = deviceInfo['deviceSize'];
      _deviceColor = deviceInfo['deviceColor'];
      _deviceChargingMode = deviceInfo['chargingMode'];
      _lastSyncTime = DateTime.now();

      print(
        'BluetoothProvider: Updated device info - Battery: $_connectedDeviceBattery%, Firmware: $_deviceFirmwareVersion, Size: $_deviceSize, Color: $_deviceColor',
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
      print('BluetoothProvider: Warning - could not ensure ring service registration: $e');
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

  @override
  void dispose() {
    _bluetoothService.dispose();
    super.dispose();
  }
}
