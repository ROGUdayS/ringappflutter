// import 'dart:convert';
import 'package:flutter/material.dart';

/// Base class for all health readings
abstract class HealthReading {
  final DateTime timestamp;
  final String userId;

  HealthReading({required this.timestamp, required this.userId});

  Map<String, dynamic> toJson();
}

/// Temperature reading data model
class TemperatureReading extends HealthReading {
  final double temperature;
  final String? deviceId;

  TemperatureReading({
    required super.timestamp,
    required super.userId,
    required this.temperature,
    this.deviceId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'temperature': temperature,
      'deviceId': deviceId,
    };
  }

  factory TemperatureReading.fromJson(Map<String, dynamic> json) {
    return TemperatureReading(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      temperature: json['temperature'] as double,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// SpO2 reading data model
class SpO2Reading extends HealthReading {
  final int spo2;
  final String? deviceId;

  SpO2Reading({
    required super.timestamp,
    required super.userId,
    required this.spo2,
    this.deviceId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'spo2': spo2,
      'deviceId': deviceId,
    };
  }

  factory SpO2Reading.fromJson(Map<String, dynamic> json) {
    return SpO2Reading(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      spo2: json['spo2'] as int,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// Blood glucose reading data model (mg/dL)
class BloodGlucoseReading extends HealthReading {
  final int glucoseMgPerDl;
  final String? deviceId;

  BloodGlucoseReading({
    required super.timestamp,
    required super.userId,
    required this.glucoseMgPerDl,
    this.deviceId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'glucoseMgPerDl': glucoseMgPerDl,
      'deviceId': deviceId,
    };
  }

  factory BloodGlucoseReading.fromJson(Map<String, dynamic> json) {
    return BloodGlucoseReading(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      glucoseMgPerDl: json['glucoseMgPerDl'] as int,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// Heart rate reading data model
class HeartRateReading extends HealthReading {
  final int heartRate;
  final String? deviceId;

  HeartRateReading({
    required super.timestamp,
    required super.userId,
    required this.heartRate,
    this.deviceId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'heartRate': heartRate,
      'deviceId': deviceId,
    };
  }

  factory HeartRateReading.fromJson(Map<String, dynamic> json) {
    return HeartRateReading(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      heartRate: json['heartRate'] as int,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// Combined health data for a specific time period
class HealthDataSnapshot {
  final DateTime timestamp;
  final String userId;
  final double? temperature;
  final int? spo2;
  final int? heartRate;
  final int? hrv;
  final int? steps;
  final String? deviceId;

  HealthDataSnapshot({
    required this.timestamp,
    required this.userId,
    this.temperature,
    this.spo2,
    this.heartRate,
    this.hrv,
    this.steps,
    this.deviceId,
  });

  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'temperature': temperature,
      'spo2': spo2,
      'heartRate': heartRate,
      'hrv': hrv,
      'steps': steps,
      'deviceId': deviceId,
    };
  }

  factory HealthDataSnapshot.fromJson(Map<String, dynamic> json) {
    return HealthDataSnapshot(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      temperature: json['temperature'] as double?,
      spo2: json['spo2'] as int?,
      heartRate: json['heartRate'] as int?,
      hrv: json['hrv'] as int?,
      steps: json['steps'] as int?,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// Health data model for storing various health metrics
class HealthData {
  final String id;
  final String userId;
  final DateTime timestamp;
  final double? heartRate;
  final double? bloodOxygen;
  final double? temperature;
  final int? steps;
  final double? hrv;
  final double? respiratoryRate;
  final String? deviceId;
  final String? dataType; // 'manual', 'device', 'workout'

  HealthData({
    required this.id,
    required this.userId,
    required this.timestamp,
    this.heartRate,
    this.bloodOxygen,
    this.temperature,
    this.steps,
    this.hrv,
    this.respiratoryRate,
    this.deviceId,
    this.dataType,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'timestamp': timestamp.toIso8601String(),
      'heartRate': heartRate,
      'bloodOxygen': bloodOxygen,
      'temperature': temperature,
      'steps': steps,
      'hrv': hrv,
      'respiratoryRate': respiratoryRate,
      'deviceId': deviceId,
      'dataType': dataType,
    };
  }

  factory HealthData.fromJson(Map<String, dynamic> json) {
    return HealthData(
      id: json['id'] as String,
      userId: json['userId'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      heartRate: json['heartRate'] as double?,
      bloodOxygen: json['bloodOxygen'] as double?,
      temperature: json['temperature'] as double?,
      steps: json['steps'] as int?,
      hrv: json['hrv'] as double?,
      respiratoryRate: json['respiratoryRate'] as double?,
      deviceId: json['deviceId'] as String?,
      dataType: json['dataType'] as String?,
    );
  }
}

/// Workout history model for storing workout sessions
class WorkoutHistory {
  final String id;
  final String userId;
  final String deviceId;
  final DateTime startTime;
  final DateTime endTime;
  final String
  workoutType; // 'running', 'walking', 'cycling', 'swimming', 'yoga'
  final int durationMinutes;
  final int totalSteps;
  final double averageHeartRate;
  final double maxHeartRate;
  final double minHeartRate;
  final double distance; // in meters
  final double calories;
  final int intensity; // 0 (easy), 1 (moderate), 2 (hard)
  final Map<String, dynamic>?
  rawData; // Raw workout data from device (nullable)
  final DateTime createdAt;

  WorkoutHistory({
    required this.id,
    required this.userId,
    required this.deviceId,
    required this.startTime,
    required this.endTime,
    required this.workoutType,
    required this.durationMinutes,
    required this.totalSteps,
    required this.averageHeartRate,
    required this.maxHeartRate,
    required this.minHeartRate,
    required this.distance,
    required this.calories,
    required this.intensity,
    this.rawData,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'deviceId': deviceId,
      'startTime': startTime.toIso8601String(),
      'endTime': endTime.toIso8601String(),
      'workoutType': workoutType,
      'durationMinutes': durationMinutes,
      'totalSteps': totalSteps,
      'averageHeartRate': averageHeartRate,
      'maxHeartRate': maxHeartRate,
      'minHeartRate': minHeartRate,
      'distance': distance,
      'calories': calories,
      'intensity': intensity,
      'rawData': rawData,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory WorkoutHistory.fromJson(Map<String, dynamic> json) {
    return WorkoutHistory(
      id: json['id'] as String,
      userId: json['userId'] as String,
      deviceId: json['deviceId'] as String,
      startTime: DateTime.parse(json['startTime'] as String),
      endTime: DateTime.parse(json['endTime'] as String),
      workoutType: json['workoutType'] as String,
      durationMinutes: json['durationMinutes'] as int,
      totalSteps: json['totalSteps'] as int,
      averageHeartRate: json['averageHeartRate'] as double,
      maxHeartRate: json['maxHeartRate'] as double,
      minHeartRate: json['minHeartRate'] as double,
      distance: json['distance'] as double,
      calories: json['calories'] as double,
      intensity: json['intensity'] as int,
      rawData: json['rawData'] as Map<String, dynamic>?,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  /// Calculate distance based on steps and user height using SDK formula
  static double calculateDistance(int steps, double heightCm) {
    // SDK Formula: StepLength (m) = 0.45 × Height (cm) ÷ 100
    final stepLength = 0.45 * heightCm / 100;
    return stepLength * steps;
  }

  /// Calculate calories using SDK formulas
  static double calculateCalories({
    required String workoutType,
    required double weightKg,
    required double durationHours,
    required int steps,
    required double heightCm,
    required int intensity,
  }) {
    switch (workoutType.toLowerCase()) {
      case 'running':
      case 'walking':
        // Formula: Calories = Distance × WeightCoefficients[intensity]
        // WeightCoefficients = {0.05, 0.08, 0.1}
        final weightCoefficients = [0.05, 0.08, 0.1];
        final distance = calculateDistance(steps, heightCm);
        return distance * weightCoefficients[intensity];

      case 'cycling':
        // Calories = Weight × MetCoefficients[intensity] × Duration
        // MetCoefficients = {4.34, 6.02, 8.54}
        final metCoefficients = [4.34, 6.02, 8.54];
        return weightKg * metCoefficients[intensity] * durationHours;

      case 'swimming':
        // MetCoefficients = {3.83, 6.85, 8.54}
        final metCoefficients = [3.83, 6.85, 8.54];
        return weightKg * metCoefficients[intensity] * durationHours;

      case 'yoga':
        // Calories = Weight × MetCoefficient × Duration
        // Different yoga types have different coefficients
        final metCoefficient = 2.5; // Default to Hatha yoga
        return weightKg * metCoefficient * durationHours;

      default:
        // Default calculation for other activities
        return weightKg * 4.0 * durationHours;
    }
  }

  /// Get formatted duration string
  String get formattedDuration {
    final hours = durationMinutes ~/ 60;
    final minutes = durationMinutes % 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else {
      return '${minutes}m';
    }
  }

  /// Get formatted distance string
  String get formattedDistance {
    if (distance >= 1000) {
      return '${(distance / 1000).toStringAsFixed(1)} km';
    } else {
      return '${distance.toStringAsFixed(0)} m';
    }
  }

  /// Get formatted date string
  String get formattedDate {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final workoutDate = DateTime(
      startTime.year,
      startTime.month,
      startTime.day,
    );

    if (workoutDate == today) {
      return 'Today, ${startTime.hour}:${startTime.minute.toString().padLeft(2, '0')}';
    } else if (workoutDate == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, ${startTime.hour}:${startTime.minute.toString().padLeft(2, '0')}';
    } else {
      final daysDiff = today.difference(workoutDate).inDays;
      if (daysDiff == 2) {
        return '2 days ago, ${startTime.hour}:${startTime.minute.toString().padLeft(2, '0')}';
      } else {
        return '${daysDiff} days ago, ${startTime.hour}:${startTime.minute.toString().padLeft(2, '0')}';
      }
    }
  }

  /// Get workout icon
  IconData get workoutIcon {
    switch (workoutType.toLowerCase()) {
      case 'running':
        return Icons.directions_run;
      case 'walking':
        return Icons.directions_walk;
      case 'cycling':
        return Icons.directions_bike;
      case 'swimming':
        return Icons.pool;
      case 'yoga':
        return Icons.self_improvement;
      default:
        return Icons.fitness_center;
    }
  }

  /// Get workout color
  Color get workoutColor {
    switch (workoutType.toLowerCase()) {
      case 'running':
        return Colors.blue;
      case 'walking':
        return Colors.green;
      case 'cycling':
        return Colors.orange;
      case 'swimming':
        return Colors.cyan;
      case 'yoga':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }
}

/// User health profile for tracking device connections and sync status
class UserHealthProfile {
  final String userId;
  final String? deviceId;
  final DateTime? lastSyncTime;
  final int totalReadings;
  final DateTime? firstReadingDate;

  UserHealthProfile({
    required this.userId,
    this.deviceId,
    this.lastSyncTime,
    this.totalReadings = 0,
    this.firstReadingDate,
  });

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'deviceId': deviceId,
      'lastSyncTime': lastSyncTime?.toIso8601String(),
      'totalReadings': totalReadings,
      'firstReadingDate': firstReadingDate?.toIso8601String(),
    };
  }

  factory UserHealthProfile.fromJson(Map<String, dynamic> json) {
    return UserHealthProfile(
      userId: json['userId'] as String,
      deviceId: json['deviceId'] as String?,
      lastSyncTime: json['lastSyncTime'] != null
          ? DateTime.parse(json['lastSyncTime'] as String)
          : null,
      totalReadings: json['totalReadings'] as int? ?? 0,
      firstReadingDate: json['firstReadingDate'] != null
          ? DateTime.parse(json['firstReadingDate'] as String)
          : null,
    );
  }
}

/// User profile with personal information
class UserProfile {
  final String userId;
  final int? age;
  final String? gender;
  final double? weight; // in kg
  final double? height; // in cm
  final String? photoPath; // path to profile photo
  final DateTime? lastUpdated;

  UserProfile({
    required this.userId,
    this.age,
    this.gender,
    this.weight,
    this.height,
    this.photoPath,
    this.lastUpdated,
  });

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'age': age,
      'gender': gender,
      'weight': weight,
      'height': height,
      'photoPath': photoPath,
      'lastUpdated': lastUpdated?.toIso8601String(),
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      userId: json['userId'] as String,
      age: json['age'] as int?,
      gender: json['gender'] as String?,
      weight: json['weight'] as double?,
      height: json['height'] as double?,
      photoPath: json['photoPath'] as String?,
      lastUpdated: json['lastUpdated'] != null
          ? DateTime.parse(json['lastUpdated'] as String)
          : null,
    );
  }

  UserProfile copyWith({
    String? userId,
    int? age,
    String? gender,
    double? weight,
    double? height,
    String? photoPath,
    DateTime? lastUpdated,
  }) {
    return UserProfile(
      userId: userId ?? this.userId,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      weight: weight ?? this.weight,
      height: height ?? this.height,
      photoPath: photoPath ?? this.photoPath,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}

/// Sleep session data model for storing sleep data from device
class SleepSession {
  final DateTime startTime;
  final DateTime endTime;
  final Duration duration;
  final double efficiency;
  final double averageHeartRate;
  final double averageHRV;
  final double averageRespiratoryRate;
  final double? averageSpO2;
  final double heartRateDip;
  final bool isNap;
  final List<SleepStage>? sleepStages;
  final List<SleepState>? sleepStates;
  final String? deviceId;
  final String? userId;

  SleepSession({
    required this.startTime,
    required this.endTime,
    required this.duration,
    required this.efficiency,
    required this.averageHeartRate,
    required this.averageHRV,
    required this.averageRespiratoryRate,
    this.averageSpO2,
    required this.heartRateDip,
    required this.isNap,
    this.sleepStages,
    this.sleepStates,
    this.deviceId,
    this.userId,
  });

  Map<String, dynamic> toJson() {
    return {
      'startTime': startTime.toIso8601String(),
      'endTime': endTime.toIso8601String(),
      'duration': duration.inMilliseconds,
      'efficiency': efficiency,
      'averageHeartRate': averageHeartRate,
      'averageHRV': averageHRV,
      'averageRespiratoryRate': averageRespiratoryRate,
      'averageSpO2': averageSpO2,
      'heartRateDip': heartRateDip,
      'isNap': isNap,
      'sleepStages': sleepStages?.map((stage) => stage.toJson()).toList(),
      'sleepStates': sleepStates?.map((state) => state.toJson()).toList(),
      'deviceId': deviceId,
      'userId': userId,
    };
  }

  factory SleepSession.fromJson(Map<String, dynamic> json) {
    return SleepSession(
      startTime: DateTime.parse(json['startTime'] as String),
      endTime: DateTime.parse(json['endTime'] as String),
      duration: Duration(milliseconds: json['duration'] as int),
      efficiency: json['efficiency'] as double,
      averageHeartRate: json['averageHeartRate'] as double,
      averageHRV: json['averageHRV'] as double,
      averageRespiratoryRate: json['averageRespiratoryRate'] as double,
      averageSpO2: json['averageSpO2'] as double?,
      heartRateDip: json['heartRateDip'] as double,
      isNap: json['isNap'] as bool,
      sleepStages: (json['sleepStages'] as List<dynamic>?)
          ?.map((stage) => SleepStage.fromJson(stage as Map<String, dynamic>))
          .toList(),
      sleepStates: (json['sleepStates'] as List<dynamic>?)
          ?.map((state) => SleepState.fromJson(state as Map<String, dynamic>))
          .toList(),
      deviceId: json['deviceId'] as String?,
      userId: json['userId'] as String?,
    );
  }
}

/// Sleep stage data model
class SleepStage {
  final double startT;
  final double endT;
  final int state;

  SleepStage({required this.startT, required this.endT, required this.state});

  Map<String, dynamic> toJson() {
    return {'startT': startT, 'endT': endT, 'state': state};
  }

  factory SleepStage.fromJson(Map<String, dynamic> json) {
    return SleepStage(
      startT: json['startT'] as double,
      endT: json['endT'] as double,
      state: json['state'] as int,
    );
  }
}

/// Sleep state data model
class SleepState {
  final int duration;
  final double percent;

  SleepState({required this.duration, required this.percent});

  Map<String, dynamic> toJson() {
    return {'duration': duration, 'percent': percent};
  }

  factory SleepState.fromJson(Map<String, dynamic> json) {
    return SleepState(
      duration: json['duration'] as int,
      percent: json['percent'] as double,
    );
  }
}

/// HRV reading data model
class HRVReading extends HealthReading {
  final int hrv;
  final String? deviceId;

  HRVReading({
    required super.timestamp,
    required super.userId,
    required this.hrv,
    this.deviceId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'hrv': hrv,
      'deviceId': deviceId,
    };
  }

  factory HRVReading.fromJson(Map<String, dynamic> json) {
    return HRVReading(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      hrv: json['hrv'] as int,
      deviceId: json['deviceId'] as String?,
    );
  }
}

/// Respiratory rate reading data model
class RespiratoryRateReading extends HealthReading {
  final int respiratoryRate;
  final String? deviceId;

  RespiratoryRateReading({
    required super.timestamp,
    required super.userId,
    required this.respiratoryRate,
    this.deviceId,
  });

  @override
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp.toIso8601String(),
      'userId': userId,
      'respiratoryRate': respiratoryRate,
      'deviceId': deviceId,
    };
  }

  factory RespiratoryRateReading.fromJson(Map<String, dynamic> json) {
    return RespiratoryRateReading(
      timestamp: DateTime.parse(json['timestamp'] as String),
      userId: json['userId'] as String,
      respiratoryRate: json['respiratoryRate'] as int,
      deviceId: json['deviceId'] as String?,
    );
  }
}
