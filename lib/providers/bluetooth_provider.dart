import 'package:flutter/foundation.dart';
import 'dart:io';
import '../services/bluetooth_service.dart';

class BluetoothProvider extends ChangeNotifier {
  final BluetoothService _bluetoothService = BluetoothService();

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

    final success = await _bluetoothService.connect(device.id);
    if (success) {
      _connectedDeviceId = device.id;
      _connectedDeviceName = device.name;

      print(
        'BluetoothProvider: Connected to device: ${device.name} (${device.id})',
      );

      // Wait a bit for the connection to stabilize, then get device info
      await Future.delayed(const Duration(seconds: 2));
      await refreshConnectedDeviceInfo();

      // Automatically start background service when connected
      await startBackgroundService();
    }
    return success;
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
    await _bluetoothService.bindNewDevice();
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
