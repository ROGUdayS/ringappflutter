import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:async';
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

  // Foreground service integration
  bool _isForegroundServiceRunning = false;
  String? _serviceConnectionState;
  String? _serviceConnectedDevice;
  Map<String, dynamic>? _backgroundHealthData;
  Map<String, dynamic>? _backgroundSleepData;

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

  // Foreground service getters
  bool get isForegroundServiceRunning => _isForegroundServiceRunning;
  String? get serviceConnectionState => _serviceConnectionState;
  String? get serviceConnectedDevice => _serviceConnectedDevice;
  Map<String, dynamic>? get backgroundHealthData => _backgroundHealthData;
  Map<String, dynamic>? get backgroundSleepData => _backgroundSleepData;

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

    // Check foreground service status on Android
    if (Platform.isAndroid) {
      await checkForegroundServiceStatus();

      // Set up periodic background data refresh
      _setupBackgroundDataRefresh();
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

  /// Connect to a device with background service option
  Future<bool> connect(
    String deviceId, {
    bool useBackgroundService = false,
  }) async {
    if (!_isInitialized) {
      return false;
    }

    // First check if we already have permissions
    final hasPermissions = await checkPermissionsOnly();

    if (!hasPermissions) {
      // Only request permissions when user actually wants to connect
      final permissionsGranted = await checkAndRequestPermissions();
      if (!permissionsGranted) {
        return false;
      }
    }

    _connectionState = ConnectionState.connecting;
    notifyListeners();

    try {
      bool success;

      if (useBackgroundService && Platform.isAndroid) {
        // Use the foreground service for background connections
        print('BluetoothProvider: Connecting via background service...');
        success = await _bluetoothService.connectViaService(deviceId);

        if (success) {
          // Start the foreground service if not already running
          final isServiceRunning = await _bluetoothService
              .isForegroundServiceRunning();
          if (!isServiceRunning) {
            await _bluetoothService.startForegroundService();
          }

          // Update service state
          _isForegroundServiceRunning = true;
          _serviceConnectedDevice = deviceId;
          _serviceConnectionState = 'connected';
        }
      } else {
        // Use regular plugin connection
        print('BluetoothProvider: Connecting via regular plugin...');
        success = await _bluetoothService.connect(deviceId);
      }

      if (success) {
        _connectedDeviceId = deviceId;
        _connectedDeviceName = _discoveredDevices
            .firstWhere(
              (device) => device.id == deviceId,
              orElse: () => BluetoothDevice(
                id: deviceId,
                name: 'Unknown Device',
                rssi: -100,
                isConnectable: true,
              ),
            )
            .name;

        // Wait a bit for the connection to stabilize
        await Future.delayed(Duration(seconds: 2));

        // Try to get device info
        await refreshConnectedDeviceInfo();

        return true;
      } else {
        _connectionState = ConnectionState.disconnected;
        notifyListeners();
        return false;
      }
    } catch (e) {
      print('BluetoothProvider: Error connecting to device: $e');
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

    final success = await _bluetoothService.disconnect();
    if (success) {
      _connectedDeviceId = null;
      _connectedDeviceName = null;
      _connectedDeviceBattery = 0;
    }
    return success;
  }

  /// Set auto-reconnection enabled/disabled
  Future<bool> setAutoReconnectEnabled(bool enabled) async {
    if (!_isInitialized) {
      return false;
    }
    return await _bluetoothService.setAutoReconnectEnabled(enabled);
  }

  /// Check if auto-reconnection is enabled
  Future<bool> isAutoReconnectEnabled() async {
    if (!_isInitialized) {
      return false;
    }
    return await _bluetoothService.isAutoReconnectEnabled();
  }

  /// Refresh connected device info
  Future<void> refreshConnectedDeviceInfo() async {
    if (!_isInitialized || _connectionState != ConnectionState.connected) {
      print(
        'BluetoothProvider: Cannot refresh device info - not initialized or not connected',
      );
      return;
    }

    print('BluetoothProvider: Starting device info refresh...');

    try {
      // First try to get device info from the regular plugin
      final deviceInfo = await _bluetoothService.getConnectedDevice();
      if (deviceInfo != null) {
        print('BluetoothProvider: Received device info: $deviceInfo');
        _updateDeviceInfo(deviceInfo);
        return;
      }

      // If that fails, try refreshing device info
      await _bluetoothService.refreshDeviceInfo();

      // Wait a bit and try again
      await Future.delayed(Duration(seconds: 3));

      final refreshedInfo = await _bluetoothService.getConnectedDevice();
      if (refreshedInfo != null) {
        print(
          'BluetoothProvider: Received refreshed device info: $refreshedInfo',
        );
        _updateDeviceInfo(refreshedInfo);
      } else {
        print('BluetoothProvider: Failed to get device info after refresh');
      }
    } catch (e) {
      print('BluetoothProvider: Error refreshing device info: $e');
    }
  }

  void _updateDeviceInfo(Map<String, dynamic> deviceInfo) {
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
    print('BluetoothProvider: Device info refresh completed');
    notifyListeners();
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

  /// Start the Android foreground Bluetooth service
  Future<bool> startForegroundService() async {
    if (!_isInitialized) {
      return false;
    }
    return await _bluetoothService.startForegroundService();
  }

  /// Stop the Android foreground Bluetooth service
  Future<bool> stopForegroundService() async {
    if (!_isInitialized) {
      return false;
    }
    return await _bluetoothService.stopForegroundService();
  }

  /// Check foreground service status
  Future<void> checkForegroundServiceStatus() async {
    if (!_isInitialized || !Platform.isAndroid) {
      return;
    }

    try {
      _isForegroundServiceRunning = await _bluetoothService
          .isForegroundServiceRunning();
      _serviceConnectionState = await _bluetoothService
          .getServiceConnectionState();
      _serviceConnectedDevice = await _bluetoothService
          .getServiceConnectedDevice();

      // If service is running and connected, sync with service state
      if (_isForegroundServiceRunning &&
          _serviceConnectionState == 'connected') {
        _connectionState = ConnectionState.connected;
        _connectedDeviceId = _serviceConnectedDevice;
        await refreshBackgroundData();
      }

      notifyListeners();
    } catch (e) {
      print('BluetoothProvider: Error checking foreground service status: $e');
    }
  }

  /// Connect to device via foreground service
  Future<bool> connectViaService(String deviceId) async {
    if (!_isInitialized || !Platform.isAndroid) {
      return false;
    }

    final success = await _bluetoothService.connectViaService(deviceId);
    if (success) {
      _connectedDeviceId = deviceId;
      // Wait a bit for connection to establish
      await Future.delayed(const Duration(seconds: 3));
      await checkForegroundServiceStatus();
    }
    return success;
  }

  /// Disconnect via foreground service
  Future<bool> disconnectViaService() async {
    if (!_isInitialized || !Platform.isAndroid) {
      return false;
    }

    final success = await _bluetoothService.disconnectViaService();
    if (success) {
      _connectedDeviceId = null;
      _connectedDeviceName = null;
      _connectionState = ConnectionState.disconnected;
      await checkForegroundServiceStatus();
    }
    return success;
  }

  /// Refresh background data from service
  Future<void> refreshBackgroundData() async {
    if (!_isInitialized || !Platform.isAndroid) {
      return;
    }

    try {
      _backgroundHealthData = await _bluetoothService.getBackgroundHealthData();
      _backgroundSleepData = await _bluetoothService.getBackgroundSleepData();
      notifyListeners();
    } catch (e) {
      print('BluetoothProvider: Error refreshing background data: $e');
    }
  }

  /// Start foreground service and connect to device
  Future<bool> startForegroundServiceAndConnect(String deviceId) async {
    if (!_isInitialized || !Platform.isAndroid) {
      return false;
    }

    try {
      // Start the foreground service
      final serviceStarted = await _bluetoothService.startForegroundService();
      if (!serviceStarted) {
        return false;
      }

      // Wait a bit for service to start
      await Future.delayed(const Duration(seconds: 1));

      // Connect via service
      final connected = await connectViaService(deviceId);
      if (connected) {
        await checkForegroundServiceStatus();
      }
      return connected;
    } catch (e) {
      print(
        'BluetoothProvider: Error starting foreground service and connecting: $e',
      );
      return false;
    }
  }

  /// Get background connection status text
  String getBackgroundConnectionStatusText() {
    if (!Platform.isAndroid) {
      return 'Not available on this platform';
    }

    if (!_isForegroundServiceRunning) {
      return 'Background service not running';
    }

    switch (_serviceConnectionState) {
      case 'connected':
        return 'Connected in background';
      case 'connecting':
        return 'Connecting in background...';
      case 'disconnected':
        return 'Disconnected in background';
      case 'disconnecting':
        return 'Disconnecting in background...';
      default:
        return 'Unknown background state';
    }
  }

  /// Set up periodic background data refresh
  void _setupBackgroundDataRefresh() {
    // Refresh background data every 30 seconds if service is running
    Timer.periodic(const Duration(seconds: 30), (timer) async {
      if (_isForegroundServiceRunning && Platform.isAndroid) {
        await refreshBackgroundData();
      }
    });
  }

  @override
  void dispose() {
    _bluetoothService.dispose();
    super.dispose();
  }
}
