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

  // Blood glucose data
  double? _latestBloodGlucoseLower;
  double? _latestBloodGlucoseUpper;
  DateTime? _bloodGlucoseTimestamp;
  bool _isMeasuringBloodGlucose = false;
  List<BloodGlucoseReading> _bloodGlucoseHistory = [];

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

  double? get latestBloodGlucoseLower => _latestBloodGlucoseLower;
  double? get latestBloodGlucoseUpper => _latestBloodGlucoseUpper;
  DateTime? get bloodGlucoseTimestamp => _bloodGlucoseTimestamp;
  bool get isMeasuringBloodGlucose => _isMeasuringBloodGlucose;
  List<BloodGlucoseReading> get bloodGlucoseHistory => _bloodGlucoseHistory;

  int? get latestHRV => _latestHRV;
  int? get latestSteps => _latestSteps;
  bool get isConnected => _isConnected;
  bool get isCharging => _isCharging;

  void initialize() {
    _updateConnectionStatus();
    _loadTemperatureHistory();
    _loadSpO2History();
    _loadHeartRateHistory();
    _loadBloodGlucoseHistory();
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

  Future<void> measureSpO2() async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure SpO2 - $blockReason');
      return;
    }

    setState(() {
      _isMeasuringSpO2 = true;
    });

    try {
      final spo2 = await _healthService.measureSpO2();

      if (spo2 != null) {
        _latestSpO2 = spo2;
        _spo2Timestamp = DateTime.now();

        // Add to history
        _spo2History.insert(
          0,
          SpO2Reading(spo2: spo2, timestamp: _spo2Timestamp!),
        );

        // Keep only last 10 readings
        if (_spo2History.length > 10) {
          _spo2History = _spo2History.take(10).toList();
        }

        // Save to local storage
        _saveSpO2History();

        print('HealthProvider: SpO2 measured: $spo2%');
      }
    } catch (e) {
      print('HealthProvider: Error measuring SpO2: $e');
    } finally {
      setState(() {
        _isMeasuringSpO2 = false;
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

  /// Update SpO2 from iOS connection provider event
  void updateSpO2FromEvent(int spo2, DateTime timestamp) {
    _latestSpO2 = spo2;
    _spo2Timestamp = timestamp;
    _isMeasuringSpO2 = false; // Stop measuring state

    // Add to history
    _spo2History.insert(0, SpO2Reading(spo2: spo2, timestamp: timestamp));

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

    setState(() {
      _isMeasuringHeartRate = true;
    });

    try {
      final heartRate = await _healthService.measureHeartRate();

      if (heartRate != null) {
        _latestHeartRate = heartRate;
        _heartRateTimestamp = DateTime.now();

        // Add to history
        _heartRateHistory.insert(
          0,
          HeartRateReading(
            heartRate: heartRate,
            timestamp: _heartRateTimestamp!,
          ),
        );

        // Keep only last 10 readings
        if (_heartRateHistory.length > 10) {
          _heartRateHistory = _heartRateHistory.take(10).toList();
        }

        // Save to local storage
        _saveHeartRateHistory();

        print('HealthProvider: Heart rate measured: ${heartRate} BPM');
      }
    } catch (e) {
      print('HealthProvider: Error measuring heart rate: $e');
    } finally {
      setState(() {
        _isMeasuringHeartRate = false;
      });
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

  /// Measure blood glucose from the connected device
  Future<void> measureBloodGlucose({
    bool fasting = false,
    bool within2HrsMeal = false,
  }) async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure blood glucose - $blockReason');
      return;
    }

    setState(() {
      _isMeasuringBloodGlucose = true;
    });

    try {
      final result = await _healthService.measureBloodGlucose(
        fasting: fasting,
        within2HrsMeal: within2HrsMeal,
      );

      if (result != null) {
        _latestBloodGlucoseLower = result['lowerBound'];
        _latestBloodGlucoseUpper = result['upperBound'];
        _bloodGlucoseTimestamp = DateTime.now();

        // Add to history
        _bloodGlucoseHistory.insert(
          0,
          BloodGlucoseReading(
            lowerBound: result['lowerBound']!,
            upperBound: result['upperBound']!,
            timestamp: _bloodGlucoseTimestamp!,
            fasting: fasting,
            within2HrsMeal: within2HrsMeal,
          ),
        );

        // Keep only last 10 readings
        if (_bloodGlucoseHistory.length > 10) {
          _bloodGlucoseHistory = _bloodGlucoseHistory.take(10).toList();
        }

        // Save to local storage
        _saveBloodGlucoseHistory();

        print(
          'HealthProvider: Blood glucose measured: ${result['lowerBound']}-${result['upperBound']} mmol/L',
        );
      }
    } catch (e) {
      print('HealthProvider: Error measuring blood glucose: $e');
    } finally {
      setState(() {
        _isMeasuringBloodGlucose = false;
      });
    }
  }

  /// Stop blood glucose monitoring
  Future<bool> stopBloodGlucoseMonitoring() async {
    try {
      final success = await _healthService.stopBloodGlucoseMonitoring();
      if (success) {
        _isMeasuringBloodGlucose = false;
        notifyListeners();
        print('HealthProvider: Blood glucose monitoring stopped successfully');
      } else {
        print('HealthProvider: Failed to stop blood glucose monitoring');
      }
      return success;
    } catch (e) {
      print('HealthProvider: Error stopping blood glucose monitoring: $e');
      return false;
    }
  }

  /// Update heart rate from event (for iOS real-time updates)
  void updateHeartRateFromEvent(int heartRate, DateTime timestamp) {
    _latestHeartRate = heartRate;
    _heartRateTimestamp = timestamp;

    // Add to history
    _heartRateHistory.insert(
      0,
      HeartRateReading(heartRate: heartRate, timestamp: timestamp),
    );

    // Keep only last 10 readings
    if (_heartRateHistory.length > 10) {
      _heartRateHistory = _heartRateHistory.take(10).toList();
    }

    // Save to local storage
    _saveHeartRateHistory();

    notifyListeners();
  }

  /// Update blood glucose from event (for iOS real-time updates)
  void updateBloodGlucoseFromEvent(
    double lowerBound,
    double upperBound,
    DateTime timestamp,
  ) {
    _latestBloodGlucoseLower = lowerBound;
    _latestBloodGlucoseUpper = upperBound;
    _bloodGlucoseTimestamp = timestamp;

    // Add to history
    _bloodGlucoseHistory.insert(
      0,
      BloodGlucoseReading(
        lowerBound: lowerBound,
        upperBound: upperBound,
        timestamp: timestamp,
      ),
    );

    // Keep only last 10 readings
    if (_bloodGlucoseHistory.length > 10) {
      _bloodGlucoseHistory = _bloodGlucoseHistory.take(10).toList();
    }

    // Save to local storage
    _saveBloodGlucoseHistory();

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

  /// Check for blood glucose events from iOS connection provider
  void checkForBloodGlucoseEvents(IOSConnectionProvider iosProvider) {
    // For now, we'll skip the iOS event checking since it requires additional
    // implementation in the iOS connection provider. The blood glucose measurement
    // will work through direct method calls instead.
    // TODO: Implement iOS blood glucose event handling when needed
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

  void _loadTemperatureHistory() {
    // Load temperature history from local storage
    // This will be implemented when we add local storage
    _temperatureHistory = [];
    notifyListeners();
  }

  void _loadSpO2History() {
    // Load SpO2 history from local storage
    // This will be implemented when we add local storage
    _spo2History = [];
    notifyListeners();
  }

  void _loadHeartRateHistory() {
    // Load heart rate history from local storage
    // This will be implemented when we add local storage
    _heartRateHistory = [];
    notifyListeners();
  }

  void _loadBloodGlucoseHistory() {
    // Load blood glucose history from local storage
    // This will be implemented when we add local storage
    _bloodGlucoseHistory = [];
    notifyListeners();
  }

  void _saveTemperatureHistory() {
    // Save temperature history to local storage
    // This will be implemented when we add local storage
  }

  void _saveSpO2History() {
    // Save SpO2 history to local storage
    // This will be implemented when we add local storage
  }

  void _saveHeartRateHistory() {
    // Save heart rate history to local storage
    // This will be implemented when we add local storage
  }

  void _saveBloodGlucoseHistory() {
    // Save blood glucose history to local storage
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

  void clearSpO2History() {
    _spo2History.clear();
    _saveSpO2History();
    notifyListeners();
  }

  void clearHeartRateHistory() {
    _heartRateHistory.clear();
    _saveHeartRateHistory();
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
        !_isMeasuringBloodGlucose;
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

class SpO2Reading {
  final int spo2;
  final DateTime timestamp;

  SpO2Reading({required this.spo2, required this.timestamp});

  Map<String, dynamic> toJson() {
    return {'spo2': spo2, 'timestamp': timestamp.toIso8601String()};
  }

  factory SpO2Reading.fromJson(Map<String, dynamic> json) {
    return SpO2Reading(
      spo2: json['spo2'] as int,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}

class HeartRateReading {
  final int heartRate;
  final DateTime timestamp;

  HeartRateReading({required this.heartRate, required this.timestamp});

  Map<String, dynamic> toJson() {
    return {'heartRate': heartRate, 'timestamp': timestamp.toIso8601String()};
  }

  factory HeartRateReading.fromJson(Map<String, dynamic> json) {
    return HeartRateReading(
      heartRate: json['heartRate'] as int,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}

class BloodGlucoseReading {
  final double lowerBound;
  final double upperBound;
  final DateTime timestamp;
  final bool fasting;
  final bool within2HrsMeal;

  BloodGlucoseReading({
    required this.lowerBound,
    required this.upperBound,
    required this.timestamp,
    this.fasting = false,
    this.within2HrsMeal = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'lowerBound': lowerBound,
      'upperBound': upperBound,
      'timestamp': timestamp.toIso8601String(),
      'fasting': fasting,
      'within2HrsMeal': within2HrsMeal,
    };
  }

  factory BloodGlucoseReading.fromJson(Map<String, dynamic> json) {
    return BloodGlucoseReading(
      lowerBound: (json['lowerBound'] as num).toDouble(),
      upperBound: (json['upperBound'] as num).toDouble(),
      timestamp: DateTime.parse(json['timestamp'] as String),
      fasting: json['fasting'] as bool? ?? false,
      within2HrsMeal: json['within2HrsMeal'] as bool? ?? false,
    );
  }
}
