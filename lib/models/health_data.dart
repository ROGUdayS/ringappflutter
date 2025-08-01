import 'dart:convert';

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

/// User health profile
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
