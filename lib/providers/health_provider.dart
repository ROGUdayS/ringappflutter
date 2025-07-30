import 'package:flutter/foundation.dart';
import '../services/health_service.dart';
import '../services/local_storage_service.dart';
import '../models/health_data.dart';
import 'ios_connection_provider.dart';

class HealthProvider extends ChangeNotifier {
  final HealthService _healthService = HealthService();
  final LocalStorageService _storageService = LocalStorageService();

  // Current user ID
  String? _currentUserId;

  // Temperature data
  double? _latestTemperature;
  DateTime? _temperatureTimestamp;
  bool _isMeasuringTemperature = false;
  List<TemperatureReading> _temperatureHistory = [];

  // SpO2 data
  int? _latestSpO2;
  DateTime? _spo2Timestamp;
  bool _isMeasuringSpO2 = false;
  List<SpO2Reading> _spo2History = [];

  // Heart rate data
  int? _latestHeartRate;
  DateTime? _heartRateTimestamp;
  bool _isMeasuringHeartRate = false;
  List<HeartRateReading> _heartRateHistory = [];

  // Other health metrics
  int? _latestHRV;
  int? _latestSteps;

  // Connection state
  bool _isConnected = false;
  bool _isCharging = false;

  // Getters
  double? get latestTemperature => _latestTemperature;
  DateTime? get temperatureTimestamp => _temperatureTimestamp;
  bool get isMeasuringTemperature => _isMeasuringTemperature;
  List<TemperatureReading> get temperatureHistory => _temperatureHistory;

  int? get latestSpO2 => _latestSpO2;
  DateTime? get spo2Timestamp => _spo2Timestamp;
  bool get isMeasuringSpO2 => _isMeasuringSpO2;
  List<SpO2Reading> get spo2History => _spo2History;

  int? get latestHeartRate => _latestHeartRate;
  DateTime? get heartRateTimestamp => _heartRateTimestamp;
  bool get isMeasuringHeartRate => _isMeasuringHeartRate;
  List<HeartRateReading> get heartRateHistory => _heartRateHistory;

  int? get latestHRV => _latestHRV;
  int? get latestSteps => _latestSteps;
  bool get isConnected => _isConnected;
  bool get isCharging => _isCharging;

  void initialize() {
    _updateConnectionStatus();
  }

  /// Set the current user ID and load their data
  Future<void> setCurrentUser(String userId) async {
    _currentUserId = userId;
    await _loadUserData();
  }

  /// Load all data for the current user
  Future<void> _loadUserData() async {
    if (_currentUserId == null) return;

    await _loadTemperatureHistory();
    await _loadSpO2History();
    await _loadHeartRateHistory();
    await _loadLatestReadings();
  }

  /// Load latest readings for the current user
  Future<void> _loadLatestReadings() async {
    if (_currentUserId == null) return;

    final latestReadings = await _storageService.getLatestReadings(
      _currentUserId!,
    );

    if (latestReadings['temperature'] != null) {
      final temp = latestReadings['temperature'] as TemperatureReading;
      _latestTemperature = temp.temperature;
      _temperatureTimestamp = temp.timestamp;
    }

    if (latestReadings['spo2'] != null) {
      final spo2 = latestReadings['spo2'] as SpO2Reading;
      _latestSpO2 = spo2.spo2;
      _spo2Timestamp = spo2.timestamp;
    }

    if (latestReadings['heartRate'] != null) {
      final hr = latestReadings['heartRate'] as HeartRateReading;
      _latestHeartRate = hr.heartRate;
      _heartRateTimestamp = hr.timestamp;
    }

    notifyListeners();
  }

  void _updateConnectionStatus() {
    // This method will be called by the providers when connection status changes
    // For now, we'll set it to false and let the providers update it
    _isConnected = false;
    notifyListeners();
  }

  Future<void> getFingerTemperature() async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure temperature - $blockReason');
      return;
    }

    print('HealthProvider: Starting temperature measurement...');
    _isMeasuringTemperature = true;
    notifyListeners();

    try {
      final temperature = await _healthService.getFingerTemperature().timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          print(
            'HealthProvider: Temperature measurement timed out after 15 seconds',
          );
          return null;
        },
      );

      if (temperature != null && _currentUserId != null) {
        _latestTemperature = temperature;
        _temperatureTimestamp = DateTime.now();

        // Create new reading with user ID
        final reading = TemperatureReading(
          temperature: temperature,
          timestamp: _temperatureTimestamp!,
          userId: _currentUserId!,
        );

        // Add to history
        _temperatureHistory.insert(0, reading);

        // Keep only last 10 readings
        if (_temperatureHistory.length > 10) {
          _temperatureHistory = _temperatureHistory.take(10).toList();
        }

        // Save to local storage
        await _storageService.saveTemperatureReading(reading);

        print('HealthProvider: Temperature measured: ${temperature}°C');

        // Notify listeners immediately after updating the temperature
        notifyListeners();
      } else {
        print(
          'HealthProvider: Temperature measurement returned null or no user ID',
        );
        // Notify listeners even when measurement fails to clear loading state
        notifyListeners();
      }
    } catch (e) {
      print('HealthProvider: Error measuring temperature: $e');
      // Check if it's an "already measuring" error and don't show it as an error
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthProvider: Measurement already in progress, ignoring duplicate call',
        );
      }
    } finally {
      print(
        'HealthProvider: Temperature measurement completed, clearing loading state',
      );
      _isMeasuringTemperature = false;
      notifyListeners();
    }
  }

  Future<void> measureSpO2() async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure SpO2 - $blockReason');
      return;
    }

    // Check if user ID is available
    if (_currentUserId == null) {
      print('HealthProvider: Cannot measure SpO2 - no user ID available');
      return;
    }

    _isMeasuringSpO2 = true;
    notifyListeners();

    try {
      final spo2 = await _healthService.measureSpO2().timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          print('HealthProvider: SpO2 measurement timed out after 20 seconds');
          return null;
        },
      );

      if (spo2 != null) {
        _latestSpO2 = spo2;
        _spo2Timestamp = DateTime.now();

        // Create new reading with user ID
        final reading = SpO2Reading(
          spo2: spo2,
          timestamp: _spo2Timestamp!,
          userId: _currentUserId!,
        );

        // Add to history
        _spo2History.insert(0, reading);

        // Keep only last 10 readings
        if (_spo2History.length > 10) {
          _spo2History = _spo2History.take(10).toList();
        }

        // Save to local storage
        await _storageService.saveSpO2Reading(reading);

        print('HealthProvider: SpO2 measured: $spo2%');

        // Notify listeners immediately after updating the SpO2
        notifyListeners();
      } else {
        print('HealthProvider: SpO2 measurement returned null');
        // Notify listeners even when measurement fails to clear loading state
        notifyListeners();
      }
    } catch (e) {
      print('HealthProvider: Error measuring SpO2: $e');
      // Check if it's an "already measuring" error and don't show it as an error
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthProvider: SpO2 measurement already in progress, ignoring duplicate call',
        );
      }
    } finally {
      _isMeasuringSpO2 = false;
      notifyListeners();
    }
  }

  void updateHeartRate(int heartRate) {
    _latestHeartRate = heartRate;
    notifyListeners();
  }

  void updateSpO2(int spo2) {
    _latestSpO2 = spo2;
    notifyListeners();
  }

  /// Update temperature from iOS connection provider event
  Future<void> updateTemperatureFromEvent(
    double temperature,
    DateTime timestamp,
  ) async {
    _latestTemperature = temperature;
    _temperatureTimestamp = timestamp;
    _isMeasuringTemperature = false; // Stop measuring state

    // Create new reading with user ID
    final reading = TemperatureReading(
      temperature: temperature,
      timestamp: timestamp,
      userId: _currentUserId!,
    );

    // Add to history
    _temperatureHistory.insert(0, reading);

    // Keep only last 10 readings
    if (_temperatureHistory.length > 10) {
      _temperatureHistory = _temperatureHistory.take(10).toList();
    }

    // Save to local storage
    await _storageService.saveTemperatureReading(reading);

    print('HealthProvider: Temperature updated from event: ${temperature}°C');
    notifyListeners();
  }

  /// Update SpO2 from iOS connection provider event
  Future<void> updateSpO2FromEvent(int spo2, DateTime timestamp) async {
    _latestSpO2 = spo2;
    _spo2Timestamp = timestamp;
    _isMeasuringSpO2 = false; // Stop measuring state

    // Create new reading with user ID
    final reading = SpO2Reading(
      spo2: spo2,
      timestamp: timestamp,
      userId: _currentUserId!,
    );

    // Add to history
    _spo2History.insert(0, reading);

    // Keep only last 10 readings
    if (_spo2History.length > 10) {
      _spo2History = _spo2History.take(10).toList();
    }

    // Save to local storage
    _saveSpO2History();

    notifyListeners();
  }

  /// Check for temperature events from iOS connection provider
  void checkForTemperatureEvents(IOSConnectionProvider iosProvider) {
    final temperatureEvent = iosProvider.lastTemperatureEvent;
    if (temperatureEvent != null) {
      final temperature = temperatureEvent['temperature'] as double?;
      final timestamp = temperatureEvent['timestamp'] as DateTime?;

      if (temperature != null) {
        updateTemperatureFromEvent(temperature, timestamp ?? DateTime.now());
        // Clear the event after processing
        iosProvider.clearLastTemperatureEvent();
      }
    }
  }

  /// Check for SpO2 events from iOS connection provider
  void checkForSpO2Events(IOSConnectionProvider iosProvider) {
    final spo2Event = iosProvider.lastSpO2Event;
    if (spo2Event != null) {
      final spo2Double = spo2Event['spo2'] as double?;
      final timestamp = spo2Event['timestamp'] as DateTime?;

      if (spo2Double != null) {
        final spo2Int = spo2Double.round(); // Convert double to int
        updateSpO2FromEvent(spo2Int, timestamp ?? DateTime.now());
        print('HealthProvider: SpO2 reading updated: $spo2Int%');
        // Clear the event after processing
        iosProvider.clearLastSpO2Event();
      }
    }
  }

  /// Measure heart rate from the connected device
  Future<void> measureHeartRate() async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure heart rate - $blockReason');
      return;
    }

    // Check if user ID is available
    if (_currentUserId == null) {
      print('HealthProvider: Cannot measure heart rate - no user ID available');
      return;
    }

    _isMeasuringHeartRate = true;
    notifyListeners();

    try {
      final heartRate = await _healthService.measureHeartRate().timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          print(
            'HealthProvider: Heart rate measurement timed out after 20 seconds',
          );
          return null;
        },
      );

      if (heartRate != null) {
        _latestHeartRate = heartRate;
        _heartRateTimestamp = DateTime.now();

        // Create new reading with user ID
        final reading = HeartRateReading(
          heartRate: heartRate,
          timestamp: _heartRateTimestamp!,
          userId: _currentUserId!,
        );

        // Add to history
        _heartRateHistory.insert(0, reading);

        // Keep only last 10 readings
        if (_heartRateHistory.length > 10) {
          _heartRateHistory = _heartRateHistory.take(10).toList();
        }

        // Save to local storage
        await _storageService.saveHeartRateReading(reading);

        print('HealthProvider: Heart rate measured: ${heartRate} BPM');

        // Notify listeners immediately after updating the heart rate
        notifyListeners();
      } else {
        print('HealthProvider: Heart rate measurement returned null');
        // Notify listeners even when measurement fails to clear loading state
        notifyListeners();
      }
    } catch (e) {
      print('HealthProvider: Error measuring heart rate: $e');
      // Check if it's an "already measuring" error and don't show it as an error
      if (e.toString().contains('ALREADY_MEASURING')) {
        print(
          'HealthProvider: Heart rate measurement already in progress, ignoring duplicate call',
        );
      }
    } finally {
      _isMeasuringHeartRate = false;
      notifyListeners();
    }
  }

  /// Stop heart rate monitoring
  Future<bool> stopHeartRateMonitoring() async {
    try {
      final success = await _healthService.stopHeartRateMonitoring();
      if (success) {
        _isMeasuringHeartRate = false;
        notifyListeners();
        print('HealthProvider: Heart rate monitoring stopped successfully');
      } else {
        print('HealthProvider: Failed to stop heart rate monitoring');
      }
      return success;
    } catch (e) {
      print('HealthProvider: Error stopping heart rate monitoring: $e');
      return false;
    }
  }

  /// Update heart rate from event (for iOS real-time updates)
  Future<void> updateHeartRateFromEvent(
    int heartRate,
    DateTime timestamp,
  ) async {
    _latestHeartRate = heartRate;
    _heartRateTimestamp = timestamp;

    // Create new reading with user ID
    final reading = HeartRateReading(
      heartRate: heartRate,
      timestamp: timestamp,
      userId: _currentUserId!,
    );

    // Add to history
    _heartRateHistory.insert(0, reading);

    // Keep only last 10 readings
    if (_heartRateHistory.length > 10) {
      _heartRateHistory = _heartRateHistory.take(10).toList();
    }

    // Save to local storage
    _saveHeartRateHistory();

    notifyListeners();
  }

  /// Check for heart rate events from iOS connection provider
  void checkForHeartRateEvents(IOSConnectionProvider iosProvider) {
    final heartRateEvent = iosProvider.lastHeartRateEvent;
    if (heartRateEvent != null) {
      final heartRateDouble = heartRateEvent['heartRate'] as double?;
      final timestampMs = heartRateEvent['timestamp'] as num?;

      if (heartRateDouble != null) {
        final heartRateInt = heartRateDouble.round(); // Convert double to int
        final timestamp = timestampMs != null
            ? DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt())
            : DateTime.now();
        updateHeartRateFromEvent(heartRateInt, timestamp);
        print('HealthProvider: Heart rate reading updated: $heartRateInt BPM');
        // Clear the event after processing
        iosProvider.clearLastHeartRateEvent();
      }
    }
  }

  /// Check for charging state events from iOS connection provider
  void checkForChargingStateEvents(IOSConnectionProvider iosProvider) {
    final chargingState = iosProvider.lastChargingState;
    if (chargingState != null) {
      setChargingStatus(chargingState);
      // Clear the event after processing
      iosProvider.clearLastChargingState();
    }
  }

  void updateHRV(int hrv) {
    _latestHRV = hrv;
    notifyListeners();
  }

  void updateSteps(int steps) {
    _latestSteps = steps;
    notifyListeners();
  }

  void setConnectionStatus(bool connected) {
    _isConnected = connected;
    notifyListeners();
  }

  Future<void> _loadTemperatureHistory() async {
    if (_currentUserId == null) return;

    try {
      _temperatureHistory = await _storageService.getTemperatureReadings(
        _currentUserId!,
        limit: 50,
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading temperature history: $e');
      _temperatureHistory = [];
      notifyListeners();
    }
  }

  Future<void> _loadSpO2History() async {
    if (_currentUserId == null) return;

    try {
      _spo2History = await _storageService.getSpO2Readings(
        _currentUserId!,
        limit: 50,
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading SpO2 history: $e');
      _spo2History = [];
      notifyListeners();
    }
  }

  Future<void> _loadHeartRateHistory() async {
    if (_currentUserId == null) return;

    try {
      _heartRateHistory = await _storageService.getHeartRateReadings(
        _currentUserId!,
        limit: 50,
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading heart rate history: $e');
      _heartRateHistory = [];
      notifyListeners();
    }
  }

  Future<void> _saveTemperatureHistory() async {
    if (_currentUserId == null) return;

    try {
      for (final reading in _temperatureHistory) {
        await _storageService.saveTemperatureReading(reading);
      }
    } catch (e) {
      print('HealthProvider: Error saving temperature history: $e');
    }
  }

  Future<void> _saveSpO2History() async {
    if (_currentUserId == null) return;

    try {
      for (final reading in _spo2History) {
        await _storageService.saveSpO2Reading(reading);
      }
    } catch (e) {
      print('HealthProvider: Error saving SpO2 history: $e');
    }
  }

  Future<void> _saveHeartRateHistory() async {
    if (_currentUserId == null) return;

    try {
      for (final reading in _heartRateHistory) {
        await _storageService.saveHeartRateReading(reading);
      }
    } catch (e) {
      print('HealthProvider: Error saving heart rate history: $e');
    }
  }

  void setState(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  Future<void> clearTemperatureHistory() async {
    if (_currentUserId != null) {
      await _storageService.clearUserData(_currentUserId!);
    }
    _temperatureHistory.clear();
    notifyListeners();
  }

  Future<void> clearSpO2History() async {
    if (_currentUserId != null) {
      await _storageService.clearUserData(_currentUserId!);
    }
    _spo2History.clear();
    notifyListeners();
  }

  Future<void> clearHeartRateHistory() async {
    if (_currentUserId != null) {
      await _storageService.clearUserData(_currentUserId!);
    }
    _heartRateHistory.clear();
    notifyListeners();
  }

  /// Clear all health data for the current user
  Future<void> clearAllHealthData() async {
    if (_currentUserId != null) {
      await _storageService.clearUserData(_currentUserId!);
    }

    // Clear all in-memory data
    _temperatureHistory.clear();
    _spo2History.clear();
    _heartRateHistory.clear();

    // Reset latest readings
    _latestTemperature = null;
    _temperatureTimestamp = null;
    _latestSpO2 = null;
    _spo2Timestamp = null;
    _latestHeartRate = null;
    _heartRateTimestamp = null;

    notifyListeners();
  }

  /// Set the charging status of the device
  /// Called by the connection providers when charging status changes
  void setChargingStatus(bool isCharging) {
    _isCharging = isCharging;
    notifyListeners();
  }

  /// Check if health measurements are allowed
  /// Returns true if device is connected, not charging, and not currently measuring
  bool canPerformHealthMeasurement() {
    return _isConnected &&
        !_isCharging &&
        !_isMeasuringHeartRate &&
        !_isMeasuringTemperature &&
        !_isMeasuringSpO2;
  }

  /// Get the reason why health measurements are not allowed
  /// Returns null if measurements are allowed
  String? getHealthMeasurementBlockReason() {
    if (!_isConnected) {
      return 'Device not connected';
    }
    if (_isCharging) {
      return 'Device is charging';
    }
    return null;
  }
}
