import 'package:flutter/foundation.dart';
import '../services/health_service.dart';
import 'ios_connection_provider.dart';

class HealthProvider extends ChangeNotifier {
  final HealthService _healthService = HealthService();

  // Temperature data
  double? _latestTemperature;
  DateTime? _temperatureTimestamp;
  bool _isMeasuringTemperature = false;
  List<TemperatureReading> _temperatureHistory = [];

  // Other health metrics
  int? _latestHeartRate;
  int? _latestSpO2;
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
  int? get latestHeartRate => _latestHeartRate;
  int? get latestSpO2 => _latestSpO2;
  int? get latestHRV => _latestHRV;
  int? get latestSteps => _latestSteps;
  bool get isConnected => _isConnected;
  bool get isCharging => _isCharging;

  void initialize() {
    _updateConnectionStatus();
    _loadTemperatureHistory();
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

    setState(() {
      _isMeasuringTemperature = true;
    });

    try {
      final temperature = await _healthService.getFingerTemperature();

      if (temperature != null) {
        _latestTemperature = temperature;
        _temperatureTimestamp = DateTime.now();

        // Add to history
        _temperatureHistory.insert(
          0,
          TemperatureReading(
            temperature: temperature,
            timestamp: _temperatureTimestamp!,
          ),
        );

        // Keep only last 10 readings
        if (_temperatureHistory.length > 10) {
          _temperatureHistory = _temperatureHistory.take(10).toList();
        }

        // Save to local storage
        _saveTemperatureHistory();

        print('HealthProvider: Temperature measured: ${temperature}°C');
      }
    } catch (e) {
      print('HealthProvider: Error measuring temperature: $e');
    } finally {
      setState(() {
        _isMeasuringTemperature = false;
      });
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
  void updateTemperatureFromEvent(double temperature, DateTime timestamp) {
    _latestTemperature = temperature;
    _temperatureTimestamp = timestamp;
    _isMeasuringTemperature = false; // Stop measuring state

    // Add to history
    _temperatureHistory.insert(
      0,
      TemperatureReading(temperature: temperature, timestamp: timestamp),
    );

    // Keep only last 10 readings
    if (_temperatureHistory.length > 10) {
      _temperatureHistory = _temperatureHistory.take(10).toList();
    }

    // Save to local storage
    _saveTemperatureHistory();

    print('HealthProvider: Temperature updated from event: ${temperature}°C');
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

  /// Check for charging state events from iOS connection provider
  void checkForChargingStateEvents(IOSConnectionProvider iosProvider) {
    final chargingState = iosProvider.lastChargingState;
    if (chargingState != null) {
      setChargingStatus(chargingState);
      print(
        'HealthProvider: Charging state updated from event: $chargingState',
      );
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

  void _loadTemperatureHistory() {
    // Load temperature history from local storage
    // This will be implemented when we add local storage
    _temperatureHistory = [];
    notifyListeners();
  }

  void _saveTemperatureHistory() {
    // Save temperature history to local storage
    // This will be implemented when we add local storage
  }

  void setState(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  void clearTemperatureHistory() {
    _temperatureHistory.clear();
    _saveTemperatureHistory();
    notifyListeners();
  }

  /// Set the charging status of the device
  /// Called by the connection providers when charging status changes
  void setChargingStatus(bool isCharging) {
    _isCharging = isCharging;
    notifyListeners();
  }

  /// Check if health measurements are allowed
  /// Returns true if device is connected and not charging
  bool canPerformHealthMeasurement() {
    return _isConnected && !_isCharging;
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

class TemperatureReading {
  final double temperature;
  final DateTime timestamp;

  TemperatureReading({required this.temperature, required this.timestamp});

  Map<String, dynamic> toJson() {
    return {
      'temperature': temperature,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory TemperatureReading.fromJson(Map<String, dynamic> json) {
    return TemperatureReading(
      temperature: json['temperature'] as double,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}
