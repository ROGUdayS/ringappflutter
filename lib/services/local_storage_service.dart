import 'dart:convert';
import 'dart:io';
// import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import '../models/health_data.dart';

class LocalStorageService {
  static const String _dbName = 'health_data.db';
  static const int _dbVersion = 3;

  // SharedPreferences keys
  static const String _userProfileKey = 'user_health_profile';
  static const String _userPersonalProfileKey = 'user_personal_profile';
  static const String _lastSyncKey = 'last_sync_time';
  static const String _deviceIdKey = 'device_id';

  Database? _database;

  // Singleton pattern
  static final LocalStorageService _instance = LocalStorageService._internal();
  factory LocalStorageService() => _instance;
  LocalStorageService._internal();

  /// Initialize the storage service
  Future<void> initialize() async {
    await _initDatabase();
  }

  /// Initialize SQLite database
  Future<void> _initDatabase() async {
    final databasesPath = await getDatabasesPath();
    final dbPath = path.join(databasesPath, _dbName);

    _database = await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Create database tables
  Future<void> _onCreate(Database db, int version) async {
    // Temperature readings table
    await db.execute('''
      CREATE TABLE temperature_readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        temperature REAL NOT NULL,
        device_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // SpO2 readings table
    await db.execute('''
      CREATE TABLE spo2_readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        spo2 INTEGER NOT NULL,
        device_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // Heart rate readings table
    await db.execute('''
      CREATE TABLE heart_rate_readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        heart_rate INTEGER NOT NULL,
        device_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // Blood glucose readings table
    await db.execute('''
      CREATE TABLE blood_glucose_readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        glucose_mg_per_dl INTEGER NOT NULL,
        device_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // Health snapshots table
    await db.execute('''
      CREATE TABLE health_snapshots (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        temperature REAL,
        spo2 INTEGER,
        heart_rate INTEGER,
        hrv INTEGER,
        steps INTEGER,
        device_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // PPG data table for blood glucose measurements
    await db.execute('''
      CREATE TABLE ppg_data (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_id TEXT NOT NULL,
        session_id TEXT NOT NULL,
        timestamp TEXT NOT NULL,
        ppg_values TEXT NOT NULL,
        device_id TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // Create indexes for better performance
    await db.execute(
      'CREATE INDEX idx_temp_user_timestamp ON temperature_readings(user_id, timestamp)',
    );
    await db.execute(
      'CREATE INDEX idx_spo2_user_timestamp ON spo2_readings(user_id, timestamp)',
    );
    await db.execute(
      'CREATE INDEX idx_hr_user_timestamp ON heart_rate_readings(user_id, timestamp)',
    );
    await db.execute(
      'CREATE INDEX idx_snapshot_user_timestamp ON health_snapshots(user_id, timestamp)',
    );
    await db.execute(
      'CREATE INDEX idx_bg_user_timestamp ON blood_glucose_readings(user_id, timestamp)',
    );
    await db.execute(
      'CREATE INDEX idx_ppg_user_session ON ppg_data(user_id, session_id)',
    );
  }

  /// Handle database upgrades
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    // Handle future database schema changes here
    if (oldVersion < 2) {
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS blood_glucose_readings (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            timestamp TEXT NOT NULL,
            glucose_mg_per_dl INTEGER NOT NULL,
            device_id TEXT,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_bg_user_timestamp ON blood_glucose_readings(user_id, timestamp)',
        );
      } catch (_) {}
    }
    
    if (oldVersion < 3) {
      try {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS ppg_data (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            session_id TEXT NOT NULL,
            timestamp TEXT NOT NULL,
            ppg_values TEXT NOT NULL,
            device_id TEXT,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_ppg_user_session ON ppg_data(user_id, session_id)',
        );
      } catch (_) {}
    }
  }

  /// Save temperature reading
  Future<void> saveTemperatureReading(TemperatureReading reading) async {
    if (_database == null) await initialize();

    await _database!.insert('temperature_readings', {
      'user_id': reading.userId,
      'timestamp': reading.timestamp.toIso8601String(),
      'temperature': reading.temperature,
      'device_id': reading.deviceId,
      'created_at': DateTime.now().toIso8601String(),
    });

    await _updateUserProfile(reading.userId, reading.deviceId);
  }

  /// Save SpO2 reading
  Future<void> saveSpO2Reading(SpO2Reading reading) async {
    if (_database == null) await initialize();

    await _database!.insert('spo2_readings', {
      'user_id': reading.userId,
      'timestamp': reading.timestamp.toIso8601String(),
      'spo2': reading.spo2,
      'device_id': reading.deviceId,
      'created_at': DateTime.now().toIso8601String(),
    });

    await _updateUserProfile(reading.userId, reading.deviceId);
  }

  /// Save heart rate reading
  Future<void> saveHeartRateReading(HeartRateReading reading) async {
    if (_database == null) await initialize();

    print(
      'LocalStorageService: Saving heart rate reading for user: ${reading.userId}',
    );
    print('LocalStorageService: Heart rate value: ${reading.heartRate}');
    print('LocalStorageService: Timestamp: ${reading.timestamp}');

    await _database!.insert('heart_rate_readings', {
      'user_id': reading.userId,
      'timestamp': reading.timestamp.toIso8601String(),
      'heart_rate': reading.heartRate,
      'device_id': reading.deviceId,
      'created_at': DateTime.now().toIso8601String(),
    });

    print('LocalStorageService: Heart rate reading saved successfully');
    await _updateUserProfile(reading.userId, reading.deviceId);
  }

  /// Save blood glucose reading
  Future<void> saveBloodGlucoseReading(BloodGlucoseReading reading) async {
    if (_database == null) await initialize();

    await _database!.insert('blood_glucose_readings', {
      'user_id': reading.userId,
      'timestamp': reading.timestamp.toIso8601String(),
      'glucose_mg_per_dl': reading.glucoseMgPerDl,
      'device_id': reading.deviceId,
      'created_at': DateTime.now().toIso8601String(),
    });

    await _updateUserProfile(reading.userId, reading.deviceId);
  }

  /// Save health snapshot
  Future<void> saveHealthSnapshot(HealthDataSnapshot snapshot) async {
    if (_database == null) await initialize();

    await _database!.insert('health_snapshots', {
      'user_id': snapshot.userId,
      'timestamp': snapshot.timestamp.toIso8601String(),
      'temperature': snapshot.temperature,
      'spo2': snapshot.spo2,
      'heart_rate': snapshot.heartRate,
      'hrv': snapshot.hrv,
      'steps': snapshot.steps,
      'device_id': snapshot.deviceId,
      'created_at': DateTime.now().toIso8601String(),
    });

    await _updateUserProfile(snapshot.userId, snapshot.deviceId);
  }

  /// Get temperature readings for a user
  Future<List<TemperatureReading>> getTemperatureReadings(
    String userId, {
    int limit = 100,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_database == null) await initialize();

    String whereClause = 'user_id = ?';
    List<dynamic> whereArgs = [userId];

    if (startDate != null) {
      whereClause += ' AND timestamp >= ?';
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClause += ' AND timestamp <= ?';
      whereArgs.add(endDate.toIso8601String());
    }

    final List<Map<String, dynamic>> maps = await _database!.query(
      'temperature_readings',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC',
      limit: limit,
    );

    return List.generate(maps.length, (i) {
      return TemperatureReading(
        timestamp: DateTime.parse(maps[i]['timestamp']),
        userId: maps[i]['user_id'],
        temperature: maps[i]['temperature'],
        deviceId: maps[i]['device_id'],
      );
    });
  }

  /// Get SpO2 readings for a user
  Future<List<SpO2Reading>> getSpO2Readings(
    String userId, {
    int limit = 100,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_database == null) await initialize();

    String whereClause = 'user_id = ?';
    List<dynamic> whereArgs = [userId];

    if (startDate != null) {
      whereClause += ' AND timestamp >= ?';
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClause += ' AND timestamp <= ?';
      whereArgs.add(endDate.toIso8601String());
    }

    final List<Map<String, dynamic>> maps = await _database!.query(
      'spo2_readings',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC',
      limit: limit,
    );

    return List.generate(maps.length, (i) {
      return SpO2Reading(
        timestamp: DateTime.parse(maps[i]['timestamp']),
        userId: maps[i]['user_id'],
        spo2: maps[i]['spo2'],
        deviceId: maps[i]['device_id'],
      );
    });
  }

  /// Get heart rate readings for a user
  Future<List<HeartRateReading>> getHeartRateReadings(
    String userId, {
    int limit = 100,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_database == null) await initialize();

    print('LocalStorageService: Getting heart rate readings for user: $userId');
    print('LocalStorageService: Start date: $startDate, End date: $endDate');

    String whereClause = 'user_id = ?';
    List<dynamic> whereArgs = [userId];

    if (startDate != null) {
      whereClause += ' AND timestamp >= ?';
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClause += ' AND timestamp <= ?';
      whereArgs.add(endDate.toIso8601String());
    }

    print('LocalStorageService: Query: $whereClause with args: $whereArgs');

    final List<Map<String, dynamic>> maps = await _database!.query(
      'heart_rate_readings',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC',
      limit: limit,
    );

    print(
      'LocalStorageService: Found ${maps.length} heart rate readings in database',
    );

    return List.generate(maps.length, (i) {
      return HeartRateReading(
        timestamp: DateTime.parse(maps[i]['timestamp']),
        userId: maps[i]['user_id'],
        heartRate: maps[i]['heart_rate'],
        deviceId: maps[i]['device_id'],
      );
    });
  }

  /// Get blood glucose readings for a user
  Future<List<BloodGlucoseReading>> getBloodGlucoseReadings(
    String userId, {
    int limit = 100,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_database == null) await initialize();

    String whereClause = 'user_id = ?';
    List<dynamic> whereArgs = [userId];

    if (startDate != null) {
      whereClause += ' AND timestamp >= ?';
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClause += ' AND timestamp <= ?';
      whereArgs.add(endDate.toIso8601String());
    }

    final List<Map<String, dynamic>> maps = await _database!.query(
      'blood_glucose_readings',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC',
      limit: limit,
    );

    return List.generate(maps.length, (i) {
      return BloodGlucoseReading(
        timestamp: DateTime.parse(maps[i]['timestamp']),
        userId: maps[i]['user_id'],
        glucoseMgPerDl: maps[i]['glucose_mg_per_dl'],
        deviceId: maps[i]['device_id'],
      );
    });
  }

  /// Get health snapshots for a user
  Future<List<HealthDataSnapshot>> getHealthSnapshots(
    String userId, {
    int limit = 100,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    if (_database == null) await initialize();

    String whereClause = 'user_id = ?';
    List<dynamic> whereArgs = [userId];

    if (startDate != null) {
      whereClause += ' AND timestamp >= ?';
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClause += ' AND timestamp <= ?';
      whereArgs.add(endDate.toIso8601String());
    }

    final List<Map<String, dynamic>> maps = await _database!.query(
      'health_snapshots',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'timestamp DESC',
      limit: limit,
    );

    return List.generate(maps.length, (i) {
      return HealthDataSnapshot(
        timestamp: DateTime.parse(maps[i]['timestamp']),
        userId: maps[i]['user_id'],
        temperature: maps[i]['temperature'],
        spo2: maps[i]['spo2'],
        heartRate: maps[i]['heart_rate'],
        hrv: maps[i]['hrv'],
        steps: maps[i]['steps'],
        deviceId: maps[i]['device_id'],
      );
    });
  }

  /// Get latest readings for a user
  Future<Map<String, dynamic>> getLatestReadings(String userId) async {
    if (_database == null) await initialize();

    // Get latest temperature
    final tempResult = await _database!.query(
      'temperature_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'timestamp DESC',
      limit: 1,
    );

    // Get latest SpO2
    final spo2Result = await _database!.query(
      'spo2_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'timestamp DESC',
      limit: 1,
    );

    // Get latest heart rate
    final hrResult = await _database!.query(
      'heart_rate_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'timestamp DESC',
      limit: 1,
    );

    // Get latest blood glucose
    final bgResult = await _database!.query(
      'blood_glucose_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'timestamp DESC',
      limit: 1,
    );

    return {
      'temperature': tempResult.isNotEmpty
          ? TemperatureReading(
              timestamp: DateTime.parse(
                tempResult.first['timestamp'] as String,
              ),
              userId: tempResult.first['user_id'] as String,
              temperature: tempResult.first['temperature'] as double,
              deviceId: tempResult.first['device_id'] as String?,
            )
          : null,
      'spo2': spo2Result.isNotEmpty
          ? SpO2Reading(
              timestamp: DateTime.parse(
                spo2Result.first['timestamp'] as String,
              ),
              userId: spo2Result.first['user_id'] as String,
              spo2: spo2Result.first['spo2'] as int,
              deviceId: spo2Result.first['device_id'] as String?,
            )
          : null,
      'heartRate': hrResult.isNotEmpty
          ? HeartRateReading(
              timestamp: DateTime.parse(hrResult.first['timestamp'] as String),
              userId: hrResult.first['user_id'] as String,
              heartRate: hrResult.first['heart_rate'] as int,
              deviceId: hrResult.first['device_id'] as String?,
            )
          : null,
      'bloodGlucose': bgResult.isNotEmpty
          ? BloodGlucoseReading(
              timestamp: DateTime.parse(bgResult.first['timestamp'] as String),
              userId: bgResult.first['user_id'] as String,
              glucoseMgPerDl: bgResult.first['glucose_mg_per_dl'] as int,
              deviceId: bgResult.first['device_id'] as String?,
            )
          : null,
    };
  }

  /// Save user profile to SharedPreferences
  Future<void> saveUserProfile(UserHealthProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userProfileKey, jsonEncode(profile.toJson()));
  }

  /// Get user profile from SharedPreferences
  Future<UserHealthProfile?> getUserProfile(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final profileJson = prefs.getString(_userProfileKey);

    if (profileJson != null) {
      final profileData = jsonDecode(profileJson) as Map<String, dynamic>;
      final profile = UserHealthProfile.fromJson(profileData);

      // Only return if it matches the requested user
      if (profile.userId == userId) {
        return profile;
      }
    }

    return null;
  }

  /// Update user profile with new reading
  Future<void> _updateUserProfile(String userId, String? deviceId) async {
    final existingProfile = await getUserProfile(userId);

    final newProfile = UserHealthProfile(
      userId: userId,
      deviceId: deviceId ?? existingProfile?.deviceId,
      lastSyncTime: DateTime.now(),
      totalReadings: (existingProfile?.totalReadings ?? 0) + 1,
      firstReadingDate: existingProfile?.firstReadingDate ?? DateTime.now(),
    );

    await saveUserProfile(newProfile);
  }

  /// Clear all health data for a user (preserves user profile and device data)
  Future<void> clearUserData(String userId) async {
    if (_database == null) await initialize();

    print('LocalStorageService: Clearing health data for user: $userId');

    // Clear only health data, preserve user profile and device data
    await _database!.delete(
      'temperature_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );

    await _database!.delete(
      'spo2_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );

    await _database!.delete(
      'heart_rate_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );

    await _database!.delete(
      'blood_glucose_readings',
      where: 'user_id = ?',
      whereArgs: [userId],
    );

    await _database!.delete(
      'health_snapshots',
      where: 'user_id = ?',
      whereArgs: [userId],
    );

    // Note: User profile is preserved - only health data is cleared
    print(
      'LocalStorageService: Health data cleared successfully for user: $userId',
    );
  }

  /// Get data statistics for a user
  Future<Map<String, dynamic>> getUserStatistics(String userId) async {
    if (_database == null) await initialize();

    // Count total readings
    final tempCount = await _database!.rawQuery(
      'SELECT COUNT(*) as count FROM temperature_readings WHERE user_id = ?',
      [userId],
    );
    final tempCountValue = tempCount.isNotEmpty
        ? tempCount.first['count'] as int
        : 0;

    final spo2Count = await _database!.rawQuery(
      'SELECT COUNT(*) as count FROM spo2_readings WHERE user_id = ?',
      [userId],
    );
    final spo2CountValue = spo2Count.isNotEmpty
        ? spo2Count.first['count'] as int
        : 0;

    final hrCount = await _database!.rawQuery(
      'SELECT COUNT(*) as count FROM heart_rate_readings WHERE user_id = ?',
      [userId],
    );
    final hrCountValue = hrCount.isNotEmpty ? hrCount.first['count'] as int : 0;

    // Get date range
    final firstReadingResult = await _database!.rawQuery(
      'SELECT MIN(timestamp) as first FROM (SELECT timestamp FROM temperature_readings WHERE user_id = ? UNION SELECT timestamp FROM spo2_readings WHERE user_id = ? UNION SELECT timestamp FROM heart_rate_readings WHERE user_id = ?)',
      [userId, userId, userId],
    );
    final firstReading = firstReadingResult.isNotEmpty
        ? firstReadingResult.first['first'] as String?
        : null;

    final lastReadingResult = await _database!.rawQuery(
      'SELECT MAX(timestamp) as last FROM (SELECT timestamp FROM temperature_readings WHERE user_id = ? UNION SELECT timestamp FROM spo2_readings WHERE user_id = ? UNION SELECT timestamp FROM heart_rate_readings WHERE user_id = ?)',
      [userId, userId, userId],
    );
    final lastReading = lastReadingResult.isNotEmpty
        ? lastReadingResult.first['last'] as String?
        : null;

    return {
      'totalReadings': tempCountValue + spo2CountValue + hrCountValue,
      'temperatureReadings': tempCountValue,
      'spo2Readings': spo2CountValue,
      'heartRateReadings': hrCountValue,
      'firstReadingDate': firstReading != null
          ? DateTime.parse(firstReading)
          : null,
      'lastReadingDate': lastReading != null
          ? DateTime.parse(lastReading)
          : null,
    };
  }

  /// Close database connection
  Future<void> close() async {
    await _database?.close();
  }

  // UserProfile storage methods
  /// Save user personal profile to SharedPreferences
  Future<void> saveUserPersonalProfile(UserProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    final userSpecificKey = '${_userPersonalProfileKey}_${profile.userId}';
    await prefs.setString(userSpecificKey, jsonEncode(profile.toJson()));
    print(
      'LocalStorageService: Saved profile for user ${profile.userId} with key: $userSpecificKey',
    );
  }

  /// Get user personal profile from SharedPreferences
  Future<UserProfile?> getUserPersonalProfile(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final userSpecificKey = '${_userPersonalProfileKey}_$userId';
    final profileJson = prefs.getString(userSpecificKey);

    print(
      'LocalStorageService: Loading profile for user $userId with key: $userSpecificKey',
    );
    print('LocalStorageService: Profile JSON: $profileJson');

    if (profileJson != null) {
      try {
        final profileData = jsonDecode(profileJson) as Map<String, dynamic>;
        final profile = UserProfile.fromJson(profileData);
        print('LocalStorageService: Successfully loaded profile: $profile');
        return profile;
      } catch (e) {
        print('LocalStorageService: Error parsing profile JSON: $e');
        return null;
      }
    } else {
      print('LocalStorageService: No profile found for user $userId');
      return null;
    }
  }

  /// Update user personal profile
  Future<void> updateUserPersonalProfile(UserProfile profile) async {
    await saveUserPersonalProfile(profile);
  }

  /// Clear user personal profile
  Future<void> clearUserPersonalProfile(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final userSpecificKey = '${_userPersonalProfileKey}_$userId';
    await prefs.remove(userSpecificKey);
    print('LocalStorageService: Cleared profile for user $userId');
  }

  // Photo storage methods
  /// Save profile photo to app documents directory
  Future<String?> saveProfilePhoto(File photoFile, String userId) async {
    try {
      print(
        'LocalStorageService: Starting to save profile photo for user: $userId',
      );
      final appDir = await getApplicationDocumentsDirectory();
      final photosDir = Directory('${appDir.path}/profile_photos');

      print('LocalStorageService: App directory: ${appDir.path}');
      print('LocalStorageService: Photos directory: ${photosDir.path}');

      // Create photos directory if it doesn't exist
      if (!await photosDir.exists()) {
        print('LocalStorageService: Creating photos directory');
        await photosDir.create(recursive: true);
      }

      // Generate unique filename
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'profile_photo_${userId}_$timestamp.jpg';
      final savedPhotoPath = '${photosDir.path}/$fileName';

      print('LocalStorageService: Saving photo to: $savedPhotoPath');

      // Copy the photo to app documents directory
      await photoFile.copy(savedPhotoPath);

      print('LocalStorageService: Photo saved successfully');
      return savedPhotoPath;
    } catch (e) {
      print('LocalStorageService: Error saving profile photo: $e');
      return null;
    }
  }

  /// Get profile photo file from saved path
  Future<File?> getProfilePhoto(String photoPath) async {
    try {
      print('LocalStorageService: Getting profile photo from: $photoPath');
      final file = File(photoPath);
      if (await file.exists()) {
        print('LocalStorageService: Photo file exists');
        return file;
      } else {
        print('LocalStorageService: Photo file does not exist');
        return null;
      }
    } catch (e) {
      print('LocalStorageService: Error getting profile photo: $e');
      return null;
    }
  }

  /// Delete profile photo file
  Future<void> deleteProfilePhoto(String photoPath) async {
    try {
      print('LocalStorageService: Deleting profile photo: $photoPath');
      final file = File(photoPath);
      if (await file.exists()) {
        await file.delete();
        print('LocalStorageService: Photo deleted successfully');
      } else {
        print('LocalStorageService: Photo file does not exist for deletion');
      }
    } catch (e) {
      print('LocalStorageService: Error deleting profile photo: $e');
    }
  }

  // PPG data storage methods
  /// Save PPG data for blood glucose measurement
  Future<void> savePpgData({
    required String userId,
    required String sessionId,
    required DateTime timestamp,
    required List<int> ppgValues,
    String? deviceId,
  }) async {
    if (_database == null) await initialize();

    await _database!.insert('ppg_data', {
      'user_id': userId,
      'session_id': sessionId,
      'timestamp': timestamp.toIso8601String(),
      'ppg_values': jsonEncode(ppgValues),
      'device_id': deviceId,
      'created_at': DateTime.now().toIso8601String(),
    });

    print('LocalStorageService: Saved PPG data for session $sessionId');
  }

  /// Get PPG data for a specific session
  Future<List<int>?> getPpgData(String userId, String sessionId) async {
    if (_database == null) await initialize();

    final result = await _database!.query(
      'ppg_data',
      where: 'user_id = ? AND session_id = ?',
      whereArgs: [userId, sessionId],
      orderBy: 'timestamp ASC',
    );

    if (result.isNotEmpty) {
      final ppgValues = jsonDecode(result.first['ppg_values'] as String) as List;
      return ppgValues.map((e) => (e as num).toInt()).toList();
    }

    return null;
  }

  /// Get all PPG sessions for a user
  Future<List<Map<String, dynamic>>> getPpgSessions(String userId) async {
    if (_database == null) await initialize();

    final result = await _database!.query(
      'ppg_data',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'timestamp DESC',
      distinct: true,
      columns: ['session_id', 'timestamp', 'device_id'],
    );

    return result.map((row) => {
      'session_id': row['session_id'] as String,
      'timestamp': DateTime.parse(row['timestamp'] as String),
      'device_id': row['device_id'] as String?,
    }).toList();
  }

  /// Get the latest PPG data for a user
  Future<Map<String, dynamic>?> getLatestPpgData(String userId) async {
    if (_database == null) await initialize();

    final result = await _database!.query(
      'ppg_data',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'timestamp DESC',
      limit: 1,
    );

    if (result.isNotEmpty) {
      final row = result.first;
      final ppgValues = jsonDecode(row['ppg_values'] as String) as List;
      return {
        'session_id': row['session_id'] as String,
        'timestamp': DateTime.parse(row['timestamp'] as String),
        'ppg_values': ppgValues.map((e) => (e as num).toInt()).toList(),
        'device_id': row['device_id'] as String?,
      };
    }

    return null;
  }

  /// Clear old PPG data (keep only last 5 sessions)
  Future<void> clearOldPpgData(String userId) async {
    if (_database == null) await initialize();

    final sessions = await getPpgSessions(userId);
    if (sessions.length > 5) {
      final sessionsToDelete = sessions.skip(5).map((s) => s['session_id'] as String).toList();
      
      for (final sessionId in sessionsToDelete) {
        await _database!.delete(
          'ppg_data',
          where: 'user_id = ? AND session_id = ?',
          whereArgs: [userId, sessionId],
        );
      }
      
      print('LocalStorageService: Cleared ${sessionsToDelete.length} old PPG sessions');
    }
  }
}
