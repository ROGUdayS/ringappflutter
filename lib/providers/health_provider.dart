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

  // Blood glucose data
  int? _latestBloodGlucose; // mg/dL
  DateTime? _bloodGlucoseTimestamp;
  bool _isMeasuringBloodGlucose = false;
  List<BloodGlucoseReading> _bloodGlucoseHistory = [];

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

  // Measurement progress
  String? _measurementStatus;

  // Getters
  double? get latestTemperature => _latestTemperature;
  DateTime? get temperatureTimestamp => _temperatureTimestamp;
  bool get isMeasuringTemperature => _isMeasuringTemperature;
  List<TemperatureReading> get temperatureHistory => _temperatureHistory;

  int? get latestSpO2 => _latestSpO2;
  DateTime? get spo2Timestamp => _spo2Timestamp;
  bool get isMeasuringSpO2 => _isMeasuringSpO2;
  List<SpO2Reading> get spo2History => _spo2History;

  int? get latestBloodGlucose => _latestBloodGlucose;
  DateTime? get bloodGlucoseTimestamp => _bloodGlucoseTimestamp;
  bool get isMeasuringBloodGlucose => _isMeasuringBloodGlucose;
  List<BloodGlucoseReading> get bloodGlucoseHistory => _bloodGlucoseHistory;

  int? get latestHeartRate => _latestHeartRate;
  DateTime? get heartRateTimestamp => _heartRateTimestamp;
  bool get isMeasuringHeartRate => _isMeasuringHeartRate;
  List<HeartRateReading> get heartRateHistory => _heartRateHistory;

  int? get latestHRV => _latestHRV;
  int? get latestSteps => _latestSteps;
  bool get isConnected => _isConnected;
  bool get isCharging => _isCharging;
  String? get measurementStatus => _measurementStatus;

  void initialize() {
    _updateConnectionStatus();
  }

  /// Set the current user ID and load their data
  Future<void> setCurrentUser(String userId) async {
    print('HealthProvider: Setting current user ID: $userId');
    _currentUserId = userId;
    await _loadUserData();
  }

  /// Get the current user ID, with fallback to default if none is set
  String _getCurrentUserId() {
    if (_currentUserId != null) {
      return _currentUserId!;
    }
    // Fallback to a default user ID if none is set
    print('HealthProvider: No user ID set, using default user ID');
    return 'default_user';
  }

  /// Load all data for the current user
  Future<void> _loadUserData() async {
    if (_currentUserId == null) return;
    
    // Load previously saved PPG data
    await _loadPreviousPpgData();

    await _loadTemperatureHistory();
    await _loadSpO2History();
    await _loadHeartRateHistory();
    await _loadBloodGlucoseHistory();
    await _loadLatestReadings();
  }

  /// Load previously saved PPG data from persistent storage
  Future<void> _loadPreviousPpgData() async {
    try {
      final latestPpgData = await _storageService.getLatestPpgData(_getCurrentUserId());
      if (latestPpgData != null) {
        // Restore the session ID and some basic info
        _currentBgemSessionId = latestPpgData['session_id'] as String;
        print('HealthProvider: Loaded previous PPG data: $_currentBgemSessionId');
      }
    } catch (e) {
      print('HealthProvider: Error loading previous PPG data: $e');
    }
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

    if (latestReadings['bloodGlucose'] != null) {
      final bg = latestReadings['bloodGlucose'] as BloodGlucoseReading;
      _latestBloodGlucose = bg.glucoseMgPerDl;
      _bloodGlucoseTimestamp = bg.timestamp;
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

      if (temperature != null) {
        _latestTemperature = temperature;
        _temperatureTimestamp = DateTime.now();

        // Create new reading with user ID
        final reading = TemperatureReading(
          temperature: temperature,
          timestamp: _temperatureTimestamp!,
          userId: _getCurrentUserId(),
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
        print('HealthProvider: Temperature measurement returned null');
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

    // Use fallback user ID if none is set
    final userId = _getCurrentUserId();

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
          userId: userId,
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

  /// Handle BGEM PPG stream events to compute/display glucose (placeholder: show raw sample count)
  int? _bgemStartMs;
  // Aggregate raw packets into 1-second frames of 100 samples
  final List<int> _bgemFrameBuffer = [];
  int? _bgemFrameTsMs;
  void handleBgemPpgEvent(Map<String, dynamic> event) async {
    final ppg = (event['ppg'] as List?)?.cast<int>() ?? [];
    final ts = (event['timestamp'] as num?)?.toInt();
    if (_bgemStartMs == null && ts != null) {
      _bgemStartMs = ts;
      // Generate unique session ID for this measurement
      _currentBgemSessionId = 'bgem_${_bgemStartMs}_${_getCurrentUserId()}';
    }
    // Accumulate into frame buffer
    _bgemBufferedPpg.addAll(ppg);
    if (_bgemFrameTsMs == null) {
      // Align to the beginning of the current second
      _bgemFrameTsMs = ts != null
          ? (ts ~/ 1000) * 1000
          : DateTime.now().millisecondsSinceEpoch;
    }
    _bgemFrameBuffer.addAll(ppg);
    // Build 1-second frames of 100 samples (100Hz)
    while (_bgemFrameBuffer.length >= 100 && _bgemFrameTsMs != null) {
      final frame = List<int>.from(_bgemFrameBuffer.getRange(0, 100));
      _bgemPackets.add({'ppg': frame, 'timestamp': _bgemFrameTsMs!});
      _bgemFrameBuffer.removeRange(0, 100);
      _bgemFrameTsMs = _bgemFrameTsMs! + 1000;
    }
    
    // Save PPG data persistently every 10 seconds
    if (_bgemPackets.length % 10 == 0 && _currentBgemSessionId != null) {
      await _savePpgDataPersistently();
    }
    
    // For user feedback
    _measurementStatus = 'Collecting PPG... (${_bgemPackets.length}s)';
    notifyListeners();
  }

  /// Handle BGEM status (worn/adjusting)
  void handleBgemStatusEvent(Map<String, dynamic> event) {
    final worn = event['worn'] == true;
    final adjusting = event['adjusting'] == true;
    _measurementStatus = worn
        ? (adjusting ? 'Adjusting sensor brightness...' : 'Collecting PPG...')
        : 'Please wear the ring properly';
    notifyListeners();
  }

  // BGEM buffer and upload helpers
  final List<int> _bgemBufferedPpg = [];
  final List<Map<String, dynamic>> _bgemPackets = [];
  String? _currentBgemSessionId;

  void clearBgemBuffer() {
    _bgemBufferedPpg.clear();
    _bgemPackets.clear();
    _bgemStartMs = null;
    _bgemFrameBuffer.clear();
    _bgemFrameTsMs = null;
    _currentBgemSessionId = null;
  }

  List<int> takeBgemBufferSnapshot() => List<int>.from(_bgemBufferedPpg);

  List<Map<String, dynamic>> takeBgemPacketsSnapshot() => _bgemPackets
      .map(
        (e) => {
          'ppg': (e['ppg'] as List).cast<int>(),
          'timestamp': (e['timestamp'] as num).toInt(),
        },
      )
      .toList();

  int? getBgemStartMs() => _bgemStartMs;

  void endBloodGlucoseCapture() {
    _isMeasuringBloodGlucose = false;
    notifyListeners();
  }

  int getBgemPacketCount() => _bgemPackets.length;

  /// Save PPG data persistently to local storage
  Future<void> _savePpgDataPersistently() async {
    if (_currentBgemSessionId == null || _bgemPackets.isEmpty) return;
    
    try {
      // Get the latest PPG frame
      final latestFrame = _bgemPackets.last;
      final ppgValues = (latestFrame['ppg'] as List).cast<int>();
      final timestamp = DateTime.fromMillisecondsSinceEpoch(latestFrame['timestamp'] as int);
      
      await _storageService.savePpgData(
        userId: _getCurrentUserId(),
        sessionId: _currentBgemSessionId!,
        timestamp: timestamp,
        ppgValues: ppgValues,
        deviceId: null, // Will be set when device info is available
      );
      
      print('HealthProvider: Saved PPG data persistently for session $_currentBgemSessionId');
    } catch (e) {
      print('HealthProvider: Error saving PPG data persistently: $e');
    }
  }

  /// Get previously saved PPG data for reuse
  Future<List<Map<String, dynamic>>?> getPreviousPpgData() async {
    try {
      final latestPpgData = await _storageService.getLatestPpgData(_getCurrentUserId());
      if (latestPpgData != null) {
        // Convert the stored PPG data to the format expected by the API
        final ppgValues = latestPpgData['ppg_values'] as List<int>;
        final timestamp = latestPpgData['timestamp'] as DateTime;
        
        // Create packets in the expected format
        final packets = <Map<String, dynamic>>[];
        for (int i = 0; i < ppgValues.length; i += 100) {
          if (i + 100 <= ppgValues.length) {
            final frame = ppgValues.sublist(i, i + 100);
            final frameTimestamp = timestamp.millisecondsSinceEpoch + (i ~/ 100) * 1000;
            packets.add({
              'ppg': frame,
              'timestamp': frameTimestamp,
            });
          }
        }
        
        print('HealthProvider: Retrieved ${packets.length} PPG packets from persistent storage');
        return packets;
      }
    } catch (e) {
      print('HealthProvider: Error getting previous PPG data: $e');
    }
    return null;
  }

  Future<void> saveBloodGlucoseResult(int value) async {
    _latestBloodGlucose = value;
    _bloodGlucoseTimestamp = DateTime.now();
    final reading = BloodGlucoseReading(
      glucoseMgPerDl: value,
      timestamp: _bloodGlucoseTimestamp!,
      userId: _getCurrentUserId(),
    );
    _bloodGlucoseHistory.insert(0, reading);
    if (_bloodGlucoseHistory.length > 10) {
      _bloodGlucoseHistory = _bloodGlucoseHistory.take(10).toList();
    }
    await _storageService.saveBloodGlucoseReading(reading);
    notifyListeners();
  }

  /// Measure heart rate from the connected device
  Future<void> measureHeartRate() async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure heart rate - $blockReason');
      return;
    }

    // Use fallback user ID if none is set
    final userId = _getCurrentUserId();

    _isMeasuringHeartRate = true;
    _measurementStatus = "Initializing heart rate measurement...";
    notifyListeners();

    try {
      _measurementStatus =
          "Measuring heart rate - please keep still (30 seconds)";
      notifyListeners();

      final heartRate = await _healthService.measureHeartRate().timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          print(
            'HealthProvider: Heart rate measurement timed out after 30 seconds',
          );
          return null;
        },
      );

      if (heartRate != null) {
        _measurementStatus = "Heart rate measurement completed!";
        _latestHeartRate = heartRate;
        _heartRateTimestamp = DateTime.now();

        // Create new reading with user ID
        final reading = HeartRateReading(
          heartRate: heartRate,
          timestamp: _heartRateTimestamp!,
          userId: userId,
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
        _measurementStatus = "Heart rate measurement failed - please try again";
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
      // Clear status after a brief delay to show completion message
      if (_measurementStatus != null) {
        Future.delayed(const Duration(seconds: 2), () {
          _measurementStatus = null;
          notifyListeners();
        });
      }
      notifyListeners();
    }
  }

  /// Measure blood glucose using BGEM flow (Android only in this project)
  Future<void> measureBloodGlucose() async {
    final blockReason = getHealthMeasurementBlockReason();
    if (blockReason != null) {
      print('HealthProvider: Cannot measure blood glucose - $blockReason');
      return;
    }

    final userId = _getCurrentUserId();
    _isMeasuringBloodGlucose = true;
    _measurementStatus = "Measuring blood glucose - please keep still";
    notifyListeners();

    try {
      final glucose = await _healthService.measureBloodGlucose();

      if (glucose != null) {
        _latestBloodGlucose = glucose;
        _bloodGlucoseTimestamp = DateTime.now();
        _measurementStatus = "Blood glucose measurement completed!";

        final reading = BloodGlucoseReading(
          glucoseMgPerDl: glucose,
          timestamp: _bloodGlucoseTimestamp!,
          userId: userId,
        );

        _bloodGlucoseHistory.insert(0, reading);
        if (_bloodGlucoseHistory.length > 10) {
          _bloodGlucoseHistory = _bloodGlucoseHistory.take(10).toList();
        }
        await _storageService.saveBloodGlucoseReading(reading);
        notifyListeners();
      }
    } catch (e) {
      print('HealthProvider: Error measuring blood glucose: $e');
    } finally {
      // Keep measuring state; will be cleared on manual stop or when a reading/event finalizes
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

  /// Set connection status and sync data if connected
  Future<void> setConnectionStatusAndSync(
    bool connected,
    String? deviceMac,
  ) async {
    _isConnected = connected;
    notifyListeners();

    // If connected and device MAC is available, sync data
    if (connected && deviceMac != null) {
      await syncDataFromDevice(deviceMac);
    }
  }

  Future<void> _loadTemperatureHistory() async {
    if (_currentUserId == null) return;

    try {
      print(
        'HealthProvider: Loading temperature history from storage for user: $_currentUserId',
      );
      _temperatureHistory = await _storageService.getTemperatureReadings(
        _currentUserId!,
        limit: 50,
      );
      print(
        'HealthProvider: Loaded ${_temperatureHistory.length} temperature readings from storage',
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
      print(
        'HealthProvider: Loading SpO2 history from storage for user: $_currentUserId',
      );
      _spo2History = await _storageService.getSpO2Readings(
        _currentUserId!,
        limit: 50,
      );
      print(
        'HealthProvider: Loaded ${_spo2History.length} SpO2 readings from storage',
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
      print(
        'HealthProvider: Loading heart rate history from storage for user: $_currentUserId',
      );
      _heartRateHistory = await _storageService.getHeartRateReadings(
        _currentUserId!,
        limit: 50,
      );
      print(
        'HealthProvider: Loaded ${_heartRateHistory.length} heart rate readings from storage',
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading heart rate history: $e');
      _heartRateHistory = [];
      notifyListeners();
    }
  }

  Future<void> _loadBloodGlucoseHistory() async {
    if (_currentUserId == null) return;

    try {
      print(
        'HealthProvider: Loading blood glucose history from storage for user: $_currentUserId',
      );
      _bloodGlucoseHistory = await _storageService.getBloodGlucoseReadings(
        _currentUserId!,
        limit: 50,
      );
      print(
        'HealthProvider: Loaded ${_bloodGlucoseHistory.length} blood glucose readings from storage',
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading blood glucose history: $e');
      _bloodGlucoseHistory = [];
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

  /// Clear all health data for the current user (both local and synced data)
  Future<void> clearAllHealthData() async {
    try {
      print(
        'HealthProvider: Clearing all health data for user: $_currentUserId',
      );

      // Clear all data from local storage (both manual and synced data)
      if (_currentUserId != null) {
        await _storageService.clearUserData(_currentUserId!);
        print('HealthProvider: Cleared health data from local storage');
      }

      // Clear all in-memory data
      _temperatureHistory.clear();
      _spo2History.clear();
      _heartRateHistory.clear();
      print('HealthProvider: Cleared in-memory health data');

      // Reset latest readings
      _latestTemperature = null;
      _temperatureTimestamp = null;
      _latestSpO2 = null;
      _spo2Timestamp = null;
      _latestHeartRate = null;
      _heartRateTimestamp = null;
      print('HealthProvider: Reset latest readings');

      // Reset measurement states
      _isMeasuringHeartRate = false;
      _isMeasuringTemperature = false;
      _isMeasuringSpO2 = false;
      print('HealthProvider: Reset measurement states');

      // Notify listeners to update UI
      notifyListeners();
      print('HealthProvider: All health data cleared successfully');
    } catch (e) {
      print('HealthProvider: Error clearing health data: $e');
      rethrow;
    }
  }

  /// Set the charging status of the device
  /// Called by the connection providers when charging status changes
  void setChargingStatus(bool isCharging) {
    _isCharging = isCharging;
    notifyListeners();
  }

  /// Sync data from device when connection is established
  Future<void> syncDataFromDevice(String deviceMac) async {
    try {
      print('HealthProvider: Syncing data from device: $deviceMac');

      // Load last 24 hours of data for both heart rate and temperature
      final endTime = DateTime.now();
      final startTime = endTime.subtract(const Duration(hours: 24));

      // Load heart rate history
      await loadHeartRateHistory(
        deviceMac: deviceMac,
        startTime: startTime,
        endTime: endTime,
      );

      // Load temperature history
      await loadTemperatureHistory(
        deviceMac: deviceMac,
        startTime: startTime,
        endTime: endTime,
      );

      print('HealthProvider: Data sync completed successfully');
    } catch (e) {
      print('HealthProvider: Error syncing data from device: $e');
    }
  }

  /// Refresh data after comprehensive sync
  Future<void> refreshDataAfterSync() async {
    try {
      print('HealthProvider: Refreshing data after comprehensive sync');

      // Load the latest data from app storage (which now includes synced data)
      await _loadUserData();

      print(
        'HealthProvider: Data refresh completed - loaded data from app storage',
      );
    } catch (e) {
      print('HealthProvider: Error refreshing data after sync: $e');
    }
  }

  /// Check if health measurements are allowed
  /// Returns true if device is connected, not charging, and not currently measuring
  bool canPerformHealthMeasurement() {
    return _isConnected &&
        !_isCharging &&
        !_isMeasuringHeartRate &&
        !_isMeasuringTemperature &&
        !_isMeasuringSpO2 &&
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

  /// Get current health measurement duration (interval)
  Future<int?> getHealthMeasurementDuration() async {
    try {
      print('HealthProvider: Getting health measurement duration...');
      final duration = await _healthService.getHealthMeasurementDuration();
      print('HealthProvider: Health measurement duration: $duration seconds');
      return duration;
    } catch (e) {
      print('HealthProvider: Error getting health measurement duration: $e');
      return null;
    }
  }

  /// Set health measurement duration (interval)
  Future<bool> setHealthMeasurementDuration(int durationSeconds) async {
    try {
      print(
        'HealthProvider: Setting health measurement duration to $durationSeconds seconds...',
      );
      final success = await _healthService.setHealthMeasurementDuration(
        durationSeconds,
      );
      if (success) {
        print('HealthProvider: Health measurement duration set successfully');
      } else {
        print('HealthProvider: Failed to set health measurement duration');
      }
      return success;
    } catch (e) {
      print('HealthProvider: Error setting health measurement duration: $e');
      return false;
    }
  }

  /// Load heart rate history from both app storage and device
  Future<void> loadHeartRateHistory({
    required String deviceMac,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      print(
        'HealthProvider: Loading heart rate history from app storage and device...',
      );

      // Load from app storage (manual readings + previously synced data)
      final appStorageReadings = await _storageService.getHeartRateReadings(
        _getCurrentUserId(),
        startDate: startTime,
        endDate: endTime,
      );

      // Load from device (new synced data)
      final deviceReadings = await _healthService.getHeartRateHistory(
        deviceMac: deviceMac,
        startTime: startTime,
        endTime: endTime,
      );

      // Combine both sources
      final allReadings = <HeartRateReading>[];

      // Add app storage readings
      if (appStorageReadings != null) {
        allReadings.addAll(appStorageReadings);
        print(
          'HealthProvider: Loaded ${appStorageReadings.length} readings from app storage',
        );
      }

      // Add device readings (avoid duplicates by checking timestamps)
      if (deviceReadings != null) {
        for (final deviceReading in deviceReadings) {
          // Check if this reading already exists in app storage
          final exists = allReadings.any(
            (appReading) =>
                appReading.timestamp
                        .difference(deviceReading.timestamp)
                        .abs()
                        .inMinutes <
                    1 &&
                appReading.heartRate == deviceReading.heartRate,
          );

          if (!exists) {
            allReadings.add(deviceReading);
          }
        }
        print(
          'HealthProvider: Added ${deviceReadings.length} new readings from device',
        );
      }

      // Sort by timestamp
      allReadings.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      _heartRateHistory = allReadings;
      print(
        'HealthProvider: Combined ${allReadings.length} heart rate readings total',
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading heart rate history: $e');
    }
  }

  /// Load temperature history from both app storage and device
  Future<void> loadTemperatureHistory({
    required String deviceMac,
    required DateTime startTime,
    required DateTime endTime,
  }) async {
    try {
      print(
        'HealthProvider: Loading temperature history from app storage and device...',
      );

      // Load from app storage (manual readings + previously synced data)
      final appStorageReadings = await _storageService.getTemperatureReadings(
        _getCurrentUserId(),
        startDate: startTime,
        endDate: endTime,
      );

      // Load from device (new synced data)
      final deviceReadings = await _healthService.getTemperatureHistory(
        deviceMac: deviceMac,
        startTime: startTime,
        endTime: endTime,
      );

      // Combine both sources
      final allReadings = <TemperatureReading>[];

      // Add app storage readings
      if (appStorageReadings != null) {
        allReadings.addAll(appStorageReadings);
        print(
          'HealthProvider: Loaded ${appStorageReadings.length} readings from app storage',
        );
      }

      // Add device readings (avoid duplicates by checking timestamps)
      if (deviceReadings != null) {
        for (final deviceReading in deviceReadings) {
          // Check if this reading already exists in app storage
          final exists = allReadings.any(
            (appReading) =>
                appReading.timestamp
                        .difference(deviceReading.timestamp)
                        .abs()
                        .inMinutes <
                    1 &&
                (appReading.temperature - deviceReading.temperature).abs() <
                    0.1,
          );

          if (!exists) {
            allReadings.add(deviceReading);
          }
        }
        print(
          'HealthProvider: Added ${deviceReadings.length} new readings from device',
        );
      }

      // Sort by timestamp
      allReadings.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      _temperatureHistory = allReadings;
      print(
        'HealthProvider: Combined ${allReadings.length} temperature readings total',
      );
      notifyListeners();
    } catch (e) {
      print('HealthProvider: Error loading temperature history: $e');
    }
  }

  /// Get SpO2 measurement parameters
  Future<Map<String, dynamic>?> getSpOMeasurementParam() async {
    try {
      print('HealthProvider: Getting SpO2 measurement parameters...');
      final parameters = await _healthService.getSpOMeasurementParam();
      print('HealthProvider: SpO2 measurement parameters: $parameters');
      return parameters;
    } catch (e) {
      print('HealthProvider: Error getting SpO2 measurement parameters: $e');
      return null;
    }
  }

  /// Set SpO2 measurement parameters
  Future<bool> setSpOMeasurementParam(Map<String, dynamic> parameters) async {
    try {
      print('HealthProvider: Setting SpO2 measurement parameters: $parameters');
      final success = await _healthService.setSpOMeasurementParam(parameters);
      if (success) {
        print('HealthProvider: SpO2 measurement parameters set successfully');
      } else {
        print('HealthProvider: Failed to set SpO2 measurement parameters');
      }
      return success;
    } catch (e) {
      print('HealthProvider: Error setting SpO2 measurement parameters: $e');
      return false;
    }
  }
}
