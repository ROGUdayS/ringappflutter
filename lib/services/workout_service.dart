import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/health_data.dart';
import 'local_storage_service.dart';
import 'nexring_service.dart';

class WorkoutService {
  static const String _workoutHistoryKey = 'workout_history';
  static const String _userProfileKey = 'user_profile';

  final LocalStorageService _localStorageService = LocalStorageService();

  /// Save workout history to local storage
  Future<void> saveWorkoutHistory(WorkoutHistory workout) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = '${_workoutHistoryKey}_${workout.userId}';
      final existingData = prefs.getStringList(userSpecificKey) ?? [];

      // Add new workout to the list
      existingData.add(jsonEncode(workout.toJson()));

      // Keep only the last 100 workouts to prevent storage bloat
      if (existingData.length > 100) {
        existingData.removeRange(0, existingData.length - 100);
      }

      await prefs.setStringList(userSpecificKey, existingData);
      print(
        'WorkoutService: Saved workout history for user ${workout.userId} - ${workout.id}',
      );
    } catch (e) {
      print('WorkoutService: Error saving workout history: $e');
    }
  }

  /// Get all workout history for a user
  Future<List<WorkoutHistory>> getWorkoutHistory(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = '${_workoutHistoryKey}_$userId';
      final data = prefs.getStringList(userSpecificKey) ?? [];

      final workouts = <WorkoutHistory>[];
      for (final jsonString in data) {
        try {
          final json = jsonDecode(jsonString) as Map<String, dynamic>;
          final workout = WorkoutHistory.fromJson(json);
          workouts.add(workout);
        } catch (e) {
          print('WorkoutService: Error parsing workout data: $e');
        }
      }

      // Sort by creation date (newest first)
      workouts.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      print(
        'WorkoutService: Retrieved ${workouts.length} workouts for user $userId',
      );
      return workouts;
    } catch (e) {
      print('WorkoutService: Error getting workout history: $e');
      return [];
    }
  }

  /// Get recent workout history (last 10 workouts)
  Future<List<WorkoutHistory>> getRecentWorkoutHistory(String userId) async {
    final allWorkouts = await getWorkoutHistory(userId);
    return allWorkouts.take(10).toList();
  }

  /// Fetch complete workout data from device and process it (preferred method)
  Future<WorkoutHistory?> fetchAndProcessWorkoutData({
    required String userId,
    required String deviceId,
    required DateTime startTime,
    required DateTime endTime,
    required String workoutType,
    required UserProfile userProfile,
    int intensity = 1, // Default to moderate intensity
  }) async {
    try {
      print('WorkoutService: Fetching complete workout data from device...');
      
      // Convert timestamps to milliseconds
      final beginTs = startTime.millisecondsSinceEpoch;
      final endTs = endTime.millisecondsSinceEpoch;
      
      final nexRingService = NexRingService();
      
      // Step 1: Try to get complete workout data first (includes steps, HR timeline, etc.)
      print('WorkoutService: Step 1 - Attempting to get complete workout data from device...');
      final workoutData = await nexRingService.getWorkoutData(
        btMac: deviceId,
        startTs: beginTs,
        endTs: endTs,
      );
      
      if (workoutData != null && workoutData.isNotEmpty) {
        print('WorkoutService: SUCCESS! Retrieved complete workout data with ${workoutData.length} entries');
        
        // Process the complete workout data (includes heart rate timeline, steps, etc.)
        return await _processCompleteWorkoutData(
          userId: userId,
          deviceId: deviceId,
          startTime: startTime,
          endTime: endTime,
          workoutType: workoutType,
          workoutData: workoutData as List<dynamic>,
          userProfile: userProfile,
          intensity: intensity,
        );
      } else {
        print('WorkoutService: No complete workout data found, falling back to heart rate query...');
        
        // Step 2: Fallback to heart rate query if no complete workout data
        final heartRateData = await nexRingService.queryHeartRateData(
          macAddress: deviceId,
          beginTs: beginTs,
          endTs: endTs,
          isDesc: false,
        );
        
        if (heartRateData != null) {
          print('WorkoutService: Fallback - Retrieved heart rate data: ${heartRateData['count']} entries');
          
          return await _processHeartRateOnlyData(
            userId: userId,
            deviceId: deviceId,
            startTime: startTime,
            endTime: endTime,
            workoutType: workoutType,
            heartRateData: heartRateData,
            userProfile: userProfile,
            intensity: intensity,
          );
        } else {
          print('WorkoutService: No workout data available from device');
          return null;
        }
      }
    } catch (e) {
      print('WorkoutService: Error fetching workout data: $e');
      return null;
    }
  }
  
  /// Process complete workout data from device (preferred)
  Future<WorkoutHistory?> _processCompleteWorkoutData({
    required String userId,
    required String deviceId,
    required DateTime startTime,
    required DateTime endTime,
    required String workoutType,
    required List<dynamic> workoutData,
    required UserProfile userProfile,
    int intensity = 1,
  }) async {
    try {
      print('WorkoutService: Processing complete workout data with ${workoutData.length} entries');
      
      // Separate heart rate entries and sport entries
      final heartRateEntries = <Map<String, dynamic>>[];
      final sportEntries = <Map<String, dynamic>>[];
      
      for (final entry in workoutData) {
        final entryMap = entry as Map<String, dynamic>;
        final dataType = entryMap['dataType'] as String?;
        
        if (dataType == 'heartRate') {
          heartRateEntries.add(entryMap);
        } else if (dataType == 'sport') {
          sportEntries.add(entryMap);
        }
      }
      
      print('WorkoutService: Found ${heartRateEntries.length} heart rate entries and ${sportEntries.length} sport entries');
      
      // Calculate heart rate statistics
      double avgHr = 0.0, maxHr = 0.0, minHr = 200.0;
      if (heartRateEntries.isNotEmpty) {
        final heartRates = heartRateEntries.map((e) => (e['heartRate'] as num).toDouble()).toList();
        avgHr = heartRates.reduce((a, b) => a + b) / heartRates.length;
        maxHr = heartRates.reduce((a, b) => a > b ? a : b);
        minHr = heartRates.reduce((a, b) => a < b ? a : b);
      }
      
      // Extract total steps from the latest sport entry or calculate from data
      int totalSteps = 0;
      if (sportEntries.isNotEmpty) {
        final lastEntry = sportEntries.last;
        totalSteps = (lastEntry['steps'] as int?) ?? 0;
      }
      
      // Calculate duration in minutes
      final durationMinutes = endTime.difference(startTime).inMinutes;
      
      // Calculate distance and calories using user profile
      double distance = 0.0;
      double calories = 0.0;
      
      if (userProfile.height != null && userProfile.weight != null) {
        distance = WorkoutHistory.calculateDistance(totalSteps, userProfile.height!);
        
        final durationHours = durationMinutes / 60.0;
        calories = WorkoutHistory.calculateCalories(
          workoutType: workoutType,
          weightKg: userProfile.weight!,
          durationHours: durationHours,
          steps: totalSteps,
          heightCm: userProfile.height!,
          intensity: intensity,
        );
      }
      
      // Create workout history with complete data
      final workout = WorkoutHistory(
        id: '${startTime.millisecondsSinceEpoch}_${userId}',
        userId: userId,
        deviceId: deviceId,
        startTime: startTime,
        endTime: endTime,
        workoutType: workoutType,
        durationMinutes: durationMinutes,
        totalSteps: totalSteps,
        averageHeartRate: avgHr,
        maxHeartRate: maxHr,
        minHeartRate: minHr,
        distance: distance,
        calories: calories,
        intensity: intensity,
        rawData: {
          'completeWorkoutData': workoutData,
          'heartRateEntries': heartRateEntries,
          'sportEntries': sportEntries,
        },
        heartRateData: heartRateEntries,
        createdAt: DateTime.now(),
      );
      
      await saveWorkoutHistory(workout);
      
      print('WorkoutService: ✅ Processed complete workout data successfully:');
      print('  Duration: ${workout.durationMinutes} min, Steps: ${workout.totalSteps}');
      print('  HR: avg=${workout.averageHeartRate.toInt()}, max=${workout.maxHeartRate.toInt()}, min=${workout.minHeartRate.toInt()}');
      print('  Distance: ${workout.formattedDistance}, Calories: ${workout.calories.toStringAsFixed(1)}');
      print('  Device data entries: ${heartRateEntries.length} HR, ${sportEntries.length} sport');
      
      return workout;
    } catch (e) {
      print('WorkoutService: Error processing complete workout data: $e');
      return null;
    }
  }
  
  /// Process heart rate only data (fallback)
  Future<WorkoutHistory?> _processHeartRateOnlyData({
    required String userId,
    required String deviceId,
    required DateTime startTime,
    required DateTime endTime,
    required String workoutType,
    required Map<String, dynamic> heartRateData,
    required UserProfile userProfile,
    int intensity = 1,
  }) async {
    try {
      // Extract heart rate statistics
      final heartRateEntries = heartRateData['data'] as List? ?? [];
      final maxHr = heartRateData['maxHr'] as int? ?? 0;
      final minHr = heartRateData['minHr'] as int? ?? 0;
      final avgHr = heartRateData['avgHr'] as int? ?? 0;
      
      // Filter sport mode heart rate data
      final sportModeHeartRateData = heartRateEntries
          .where((entry) => entry['isSportMode'] == true)
          .map((entry) => Map<String, dynamic>.from(entry))
          .toList();
      
      print('WorkoutService: ⚠️ Fallback - Processing heart rate only data (${sportModeHeartRateData.length} sport mode entries)');
      
      final durationMinutes = endTime.difference(startTime).inMinutes;
      
      // Since we don't have device workout data, estimate values
      // This is a fallback scenario
      final estimatedSteps = (durationMinutes * 100).clamp(0, 10000); // Rough estimate
      final distance = userProfile.height != null 
          ? WorkoutHistory.calculateDistance(estimatedSteps, userProfile.height!)
          : 0.0;
      final calories = userProfile.weight != null && userProfile.height != null
          ? calculateCaloriesByWorkoutType(
              workoutType: workoutType,
              weightKg: userProfile.weight!,
              durationHours: durationMinutes / 60.0,
              steps: estimatedSteps,
              heightCm: userProfile.height!,
              intensity: intensity,
            )
          : 0.0;
      
      final workout = WorkoutHistory(
        id: '${startTime.millisecondsSinceEpoch}_${userId}',
        userId: userId,
        deviceId: deviceId,
        startTime: startTime,
        endTime: endTime,
        workoutType: workoutType,
        durationMinutes: durationMinutes,
        totalSteps: estimatedSteps,
        averageHeartRate: avgHr.toDouble(),
        maxHeartRate: maxHr.toDouble(),
        minHeartRate: minHr.toDouble(),
        distance: distance,
        calories: calories,
        intensity: intensity,
        rawData: {
          'heartRateData': heartRateData,
          'sportModeHeartRateData': sportModeHeartRateData,
          'isEstimated': true, // Flag to indicate this is estimated data
        },
        heartRateData: sportModeHeartRateData,
        createdAt: DateTime.now(),
      );
      
      await saveWorkoutHistory(workout);
      
      print('WorkoutService: ⚠️ Processed fallback heart rate data (estimated steps/calories)');
      print('  Duration: ${workout.durationMinutes} min, Steps: ${workout.totalSteps} (est)');
      print('  HR: avg=${workout.averageHeartRate.toInt()}, max=${workout.maxHeartRate.toInt()}, min=${workout.minHeartRate.toInt()}');
      print('  Sport Mode HR Entries: ${sportModeHeartRateData.length}');
      
      return workout;
    } catch (e) {
      print('WorkoutService: Error processing heart rate only data: $e');
      return null;
    }
  }

  /// Process raw workout data from device and create WorkoutHistory
  Future<WorkoutHistory?> processWorkoutData({
    required String userId,
    required String deviceId,
    required DateTime startTime,
    required DateTime endTime,
    required String workoutType,
    required Map<String, dynamic> rawData,
    required UserProfile userProfile,
    int intensity = 1, // Default to moderate intensity
  }) async {
    try {
      // Extract statistics from raw data
      final statistics = rawData['statistics'] as Map<String, dynamic>?;
      final workoutData = rawData['workoutData'] as List<dynamic>?;

      if (statistics == null || workoutData == null) {
        print('WorkoutService: Invalid raw data format');
        return null;
      }

      // Calculate total steps from workout data
      int totalSteps = 0;
      if (workoutData.isNotEmpty) {
        final lastEntry = workoutData.last as Map<String, dynamic>;
        totalSteps = (lastEntry['steps'] as int?) ?? 0;
      }

      // Get heart rate statistics
      final avgHr = (statistics['average'] as num?)?.toDouble() ?? 0.0;
      final maxHr = (statistics['max'] as num?)?.toDouble() ?? 0.0;
      final minHr = (statistics['min'] as num?)?.toDouble() ?? 0.0;

      // Calculate duration in minutes
      final durationMinutes = endTime.difference(startTime).inMinutes;

      // Calculate distance and calories using SDK formulas
      double distance = 0.0;
      double calories = 0.0;

      if (userProfile.height != null && userProfile.weight != null) {
        // Calculate distance using SDK formula
        distance = WorkoutHistory.calculateDistance(
          totalSteps,
          userProfile.height!,
        );

        // Calculate calories using SDK formula based on workout type
        final durationHours = durationMinutes / 60.0;
        calories = WorkoutHistory.calculateCalories(
          workoutType: workoutType,
          weightKg: userProfile.weight!,
          durationHours: durationHours,
          steps: totalSteps,
          heightCm: userProfile.height!,
          intensity: intensity,
        );
      }

      // Create workout history
      final workout = WorkoutHistory(
        id: '${startTime.millisecondsSinceEpoch}_${userId}',
        userId: userId,
        deviceId: deviceId,
        startTime: startTime,
        endTime: endTime,
        workoutType: workoutType,
        durationMinutes: durationMinutes,
        totalSteps: totalSteps,
        averageHeartRate: avgHr,
        maxHeartRate: maxHr,
        minHeartRate: minHr,
        distance: distance,
        calories: calories,
        intensity: intensity,
        rawData: rawData,
        createdAt: DateTime.now(),
      );

      // Save to local storage
      await saveWorkoutHistory(workout);

      print(
        'WorkoutService: Processed workout data - Duration: ${workout.durationMinutes}min, Steps: ${workout.totalSteps}, Distance: ${workout.formattedDistance}, Calories: ${workout.calories.toStringAsFixed(1)}',
      );

      return workout;
    } catch (e) {
      print('WorkoutService: Error processing workout data: $e');
      return null;
    }
  }

  /// Calculate calories based on workout type using SDK documentation formulas
  double calculateCaloriesByWorkoutType({
    required String workoutType,
    required double weightKg,
    required double durationHours,
    required int steps,
    required double heightCm,
    required int intensity,
  }) {
    // Step-based workouts (Running, Walking)
    if (workoutType == 'running' || workoutType == 'walking') {
      return _calculateCaloriesBySteps(weightKg, steps, heightCm, intensity);
    }

    // Duration-based workouts (Cycling, Swimming, Mountain Biking)
    if (workoutType == 'cycling' ||
        workoutType == 'swimming' ||
        workoutType == 'mountain_biking') {
      return _calculateCaloriesByDuration(
        workoutType,
        weightKg,
        durationHours,
        intensity,
      );
    }

    // Yoga workouts (no intensity parameter)
    if (workoutType == 'yoga') {
      return _calculateCaloriesForYoga(workoutType, weightKg, durationHours);
    }

    // Default to step-based calculation
    return _calculateCaloriesBySteps(weightKg, steps, heightCm, intensity);
  }

  /// Calculate calories for step-based workouts (Running, Walking)
  double _calculateCaloriesBySteps(
    double weightKg,
    int steps,
    double heightCm,
    int intensity,
  ) {
    // Step length calculation: 0.45 × Height (cm) ÷ 100
    final stepLength = 0.45 * heightCm / 100;

    // Distance calculation: StepLength × Steps
    final distance = stepLength * steps;

    // Weight coefficients based on intensity
    final weightCoefficients = [0.05, 0.08, 0.1]; // Easy, Moderate, Hard
    final weightCoefficient = weightCoefficients[intensity.clamp(0, 2)];

    // Calories calculation: Distance × WeightCoefficient
    return distance * weightCoefficient;
  }

  /// Calculate calories for duration-based workouts (Cycling, Swimming, Mountain Biking)
  double _calculateCaloriesByDuration(
    String workoutType,
    double weightKg,
    double durationHours,
    int intensity,
  ) {
    // Met coefficients for different workouts and intensities
    final Map<String, List<double>> metCoefficients = {
      'cycling': [4.34, 6.02, 8.54],
      'mountain_biking': [6.02, 7.02, 12.57],
      'swimming': [3.83, 6.85, 8.54],
    };

    final coefficients = metCoefficients[workoutType] ?? [6.0, 7.0, 8.0];
    final metCoefficient = coefficients[intensity.clamp(0, 2)];

    // Calories calculation: Weight × MetCoefficient × Duration
    return weightKg * metCoefficient * durationHours;
  }

  /// Calculate calories for yoga workouts (no intensity parameter)
  double _calculateCaloriesForYoga(
    String yogaType,
    double weightKg,
    double durationHours,
  ) {
    // Met coefficients for different yoga types
    final Map<String, double> yogaMetCoefficients = {
      'hatha_yoga': 2.5,
      'iyengar_yoga': 2.3,
      'vinyasa_yoga': 5.0,
      'power_yoga': 4.0,
      'hot_yoga': 6.0,
      'ashtanga_yoga': 4.8,
      'yoga': 2.5, // Default yoga type
    };

    final metCoefficient = yogaMetCoefficients[yogaType] ?? 2.5;

    // Calories calculation: Weight × MetCoefficient × Duration
    return weightKg * metCoefficient * durationHours;
  }

  /// Create a workout history entry with metadata (for workouts without device data)
  Future<WorkoutHistory?> createWorkoutHistoryWithMetadata({
    required String userId,
    required String deviceId,
    required DateTime startTime,
    required DateTime endTime,
    required String workoutType,
    required int durationMinutes,
    required int intensity,
    required UserProfile userProfile,
    Map<String, dynamic>? rawData,
  }) async {
    try {
      // Calculate calories based on user profile and workout type
      double calories = 0.0;
      double distance = 0.0;
      int totalSteps = 0;
      double avgHeartRate = 0.0;
      double maxHeartRate = 0.0;
      double minHeartRate = 0.0;

      // If we have raw data, use it
      if (rawData != null) {
        final statistics = rawData['statistics'] as Map<String, dynamic>?;
        final workoutData = rawData['workoutData'] as List<dynamic>?;

        if (statistics != null) {
          avgHeartRate = (statistics['average'] as num?)?.toDouble() ?? 0.0;
          maxHeartRate = (statistics['max'] as num?)?.toDouble() ?? 0.0;
          minHeartRate = (statistics['min'] as num?)?.toDouble() ?? 0.0;
        }

        if (workoutData != null && workoutData.isNotEmpty) {
          final lastEntry = workoutData.last as Map<String, dynamic>;
          totalSteps = (lastEntry['steps'] as int?) ?? 0;
        }
      }

      // Calculate distance and calories using SDK formulas
      if (userProfile.height != null && userProfile.weight != null) {
        // Calculate distance using SDK formula
        distance = WorkoutHistory.calculateDistance(
          totalSteps,
          userProfile.height!,
        );

        // Calculate calories using SDK formula
        final durationHours = durationMinutes / 60.0;
        calories = WorkoutHistory.calculateCalories(
          workoutType: workoutType,
          weightKg: userProfile.weight!,
          durationHours: durationHours,
          steps: totalSteps,
          heightCm: userProfile.height!,
          intensity: intensity,
        );
      }

      // Create workout history
      final workout = WorkoutHistory(
        id: '${startTime.millisecondsSinceEpoch}_${userId}',
        userId: userId,
        deviceId: deviceId,
        startTime: startTime,
        endTime: endTime,
        workoutType: workoutType,
        durationMinutes: durationMinutes,
        totalSteps: totalSteps,
        averageHeartRate: avgHeartRate,
        maxHeartRate: maxHeartRate,
        minHeartRate: minHeartRate,
        distance: distance,
        calories: calories,
        intensity: intensity,
        rawData: rawData ?? {},
        createdAt: DateTime.now(),
      );

      // Save to local storage
      await saveWorkoutHistory(workout);

      // If no device data available, mark as pending sync
      if (rawData == null) {
        await _addPendingWorkoutSync(workout);
      }

      print(
        'WorkoutService: Created workout with metadata - Duration: ${workout.durationMinutes}min, Steps: ${workout.totalSteps}, Distance: ${workout.formattedDistance}, Calories: ${workout.calories.toStringAsFixed(1)}',
      );

      return workout;
    } catch (e) {
      print('WorkoutService: Error creating workout with metadata: $e');
      return null;
    }
  }

  /// Add workout to pending sync list
  Future<void> _addPendingWorkoutSync(WorkoutHistory workout) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingKey = 'pending_workout_sync_${workout.userId}';
      final pendingData = prefs.getStringList(pendingKey) ?? [];

      final pendingWorkout = {
        'workoutId': workout.id,
        'deviceId': workout.deviceId,
        'startTime': workout.startTime.millisecondsSinceEpoch,
        'endTime': workout.endTime.millisecondsSinceEpoch,
        'workoutType': workout.workoutType,
        'durationMinutes': workout.durationMinutes,
        'intensity': workout.intensity,
      };

      pendingData.add(jsonEncode(pendingWorkout));
      await prefs.setStringList(pendingKey, pendingData);

      print('WorkoutService: Added workout ${workout.id} to pending sync list');
    } catch (e) {
      print('WorkoutService: Error adding workout to pending sync: $e');
    }
  }

  /// Get pending workouts that need device data sync
  Future<List<Map<String, dynamic>>> getPendingWorkoutSyncs(
    String userId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingKey = 'pending_workout_sync_$userId';
      final pendingData = prefs.getStringList(pendingKey) ?? [];

      final pendingWorkouts = <Map<String, dynamic>>[];
      for (final jsonString in pendingData) {
        try {
          final json = jsonDecode(jsonString) as Map<String, dynamic>;
          pendingWorkouts.add(json);
        } catch (e) {
          print('WorkoutService: Error parsing pending workout: $e');
        }
      }

      print(
        'WorkoutService: Found ${pendingWorkouts.length} pending workouts for user $userId',
      );
      return pendingWorkouts;
    } catch (e) {
      print('WorkoutService: Error getting pending workouts: $e');
      return [];
    }
  }

  /// Update workout with device data and remove from pending sync
  Future<void> updateWorkoutWithDeviceData({
    required String userId,
    required String workoutId,
    required Map<String, dynamic> deviceData,
  }) async {
    try {
      // Get the workout from history
      final workouts = await getWorkoutHistory(userId);
      WorkoutHistory? workout;
      try {
        workout = workouts.firstWhere((w) => w.id == workoutId);
      } catch (e) {
        workout = null;
      }

      if (workout == null) {
        print(
          'WorkoutService: Workout $workoutId not found for user $userId - discarding device data',
        );
        return;
      }

      // Check if workout already has device data (statistics and workoutData)
      final existingRawData = workout.rawData;
      if (existingRawData != null && existingRawData.isNotEmpty) {
        final hasStatistics = existingRawData['statistics'] != null;
        final hasWorkoutData =
            existingRawData['workoutData'] != null &&
            (existingRawData['workoutData'] as List).isNotEmpty;

        if (hasStatistics && hasWorkoutData) {
          print(
            'WorkoutService: Workout $workoutId already has device data - discarding new data',
          );
          return;
        }
      }

      print('WorkoutService: Updating workout $workoutId with device data');

      // Extract device data
      final statistics = deviceData['statistics'] as Map<String, dynamic>?;
      final workoutData = deviceData['workoutData'] as List<dynamic>?;

      double avgHeartRate = workout.averageHeartRate;
      double maxHeartRate = workout.maxHeartRate;
      double minHeartRate = workout.minHeartRate;
      int totalSteps = workout.totalSteps;

      if (statistics != null) {
        avgHeartRate =
            (statistics['average'] as num?)?.toDouble() ?? avgHeartRate;
        maxHeartRate = (statistics['max'] as num?)?.toDouble() ?? maxHeartRate;
        minHeartRate = (statistics['min'] as num?)?.toDouble() ?? minHeartRate;
      }

      if (workoutData != null && workoutData.isNotEmpty) {
        final lastEntry = workoutData.last as Map<String, dynamic>;
        totalSteps = (lastEntry['steps'] as int?) ?? totalSteps;
      }

      // Recalculate calories and distance with device data
      double distance = workout.distance;
      double calories = workout.calories;

      if (workout.rawData != null && workout.rawData!['userProfile'] != null) {
        final userProfile = UserProfile.fromJson(
          workout.rawData!['userProfile'],
        );

        if (userProfile.height != null && userProfile.weight != null) {
          distance = WorkoutHistory.calculateDistance(
            totalSteps,
            userProfile.height!,
          );

          final durationHours = workout.durationMinutes / 60.0;
          calories = WorkoutHistory.calculateCalories(
            workoutType: workout.workoutType,
            weightKg: userProfile.weight!,
            durationHours: durationHours,
            steps: totalSteps,
            heightCm: userProfile.height!,
            intensity: workout.intensity,
          );
        }
      }

      // Create updated workout
      final updatedWorkout = WorkoutHistory(
        id: workout.id,
        userId: workout.userId,
        deviceId: workout.deviceId,
        startTime: workout.startTime,
        endTime: workout.endTime,
        workoutType: workout.workoutType,
        durationMinutes: workout.durationMinutes,
        totalSteps: totalSteps,
        averageHeartRate: avgHeartRate,
        maxHeartRate: maxHeartRate,
        minHeartRate: minHeartRate,
        distance: distance,
        calories: calories,
        intensity: workout.intensity,
        rawData: deviceData,
        createdAt: workout.createdAt,
      );

      // Update in storage
      await _updateWorkoutInStorage(updatedWorkout);

      // Remove from pending sync
      await removePendingWorkoutSync(userId, workoutId);

      print('WorkoutService: Updated workout $workoutId with device data');
    } catch (e) {
      print('WorkoutService: Error updating workout with device data: $e');
    }
  }

  /// Update workout in storage
  Future<void> _updateWorkoutInStorage(WorkoutHistory updatedWorkout) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = '${_workoutHistoryKey}_${updatedWorkout.userId}';
      final existingData = prefs.getStringList(userSpecificKey) ?? [];

      // Find and replace the workout
      final updatedData = <String>[];
      bool found = false;

      for (final jsonString in existingData) {
        try {
          final json = jsonDecode(jsonString) as Map<String, dynamic>;
          final workout = WorkoutHistory.fromJson(json);

          if (workout.id == updatedWorkout.id) {
            updatedData.add(jsonEncode(updatedWorkout.toJson()));
            found = true;
          } else {
            updatedData.add(jsonString);
          }
        } catch (e) {
          print('WorkoutService: Error parsing workout data: $e');
        }
      }

      if (!found) {
        updatedData.add(jsonEncode(updatedWorkout.toJson()));
      }

      await prefs.setStringList(userSpecificKey, updatedData);
    } catch (e) {
      print('WorkoutService: Error updating workout in storage: $e');
    }
  }

  /// Remove workout from pending sync list
  Future<void> removePendingWorkoutSync(String userId, String workoutId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingKey = 'pending_workout_sync_$userId';
      final pendingData = prefs.getStringList(pendingKey) ?? [];

      final filteredData = <String>[];
      for (final jsonString in pendingData) {
        try {
          final json = jsonDecode(jsonString) as Map<String, dynamic>;
          if (json['workoutId'] != workoutId) {
            filteredData.add(jsonString);
          }
        } catch (e) {
          print('WorkoutService: Error parsing pending workout: $e');
        }
      }

      await prefs.setStringList(pendingKey, filteredData);
      print(
        'WorkoutService: Removed workout $workoutId from pending sync list',
      );
    } catch (e) {
      print('WorkoutService: Error removing pending workout sync: $e');
    }
  }

  /// Get user profile for workout calculations
  Future<UserProfile?> getUserProfile(String userId) async {
    try {
      return await _localStorageService.getUserPersonalProfile(userId);
    } catch (e) {
      print('WorkoutService: Error getting user profile: $e');
      return null;
    }
  }

  /// Check if user has complete profile data for workout calculations
  bool hasCompleteProfile(UserProfile? profile) {
    print('WorkoutService: Checking profile completeness - profile: $profile');
    if (profile == null) {
      print('WorkoutService: Profile is null, returning false');
      return false;
    }

    final hasWeight = profile.weight != null && profile.weight! > 0;
    final hasHeight = profile.height != null && profile.height! > 0;

    print(
      'WorkoutService: Profile weight: ${profile.weight} (valid: $hasWeight)',
    );
    print(
      'WorkoutService: Profile height: ${profile.height} (valid: $hasHeight)',
    );

    final isComplete = hasWeight && hasHeight;
    print('WorkoutService: Profile is complete: $isComplete');

    return isComplete;
  }

  /// Get workout statistics for a user
  Future<Map<String, dynamic>> getWorkoutStatistics(String userId) async {
    try {
      final workouts = await getWorkoutHistory(userId);

      if (workouts.isEmpty) {
        return {
          'totalWorkouts': 0,
          'totalDuration': 0,
          'totalDistance': 0.0,
          'totalCalories': 0.0,
          'averageHeartRate': 0.0,
        };
      }

      int totalWorkouts = workouts.length;
      int totalDuration = 0;
      double totalDistance = 0.0;
      double totalCalories = 0.0;
      double totalHeartRate = 0.0;
      int heartRateCount = 0;

      for (final workout in workouts) {
        totalDuration += workout.durationMinutes;
        totalDistance += workout.distance;
        totalCalories += workout.calories;

        if (workout.averageHeartRate > 0) {
          totalHeartRate += workout.averageHeartRate;
          heartRateCount++;
        }
      }

      return {
        'totalWorkouts': totalWorkouts,
        'totalDuration': totalDuration,
        'totalDistance': totalDistance,
        'totalCalories': totalCalories,
        'averageHeartRate': heartRateCount > 0
            ? totalHeartRate / heartRateCount
            : 0.0,
      };
    } catch (e) {
      print('WorkoutService: Error getting workout statistics: $e');
      return {
        'totalWorkouts': 0,
        'totalDuration': 0,
        'totalDistance': 0.0,
        'totalCalories': 0.0,
        'averageHeartRate': 0.0,
      };
    }
  }

  /// Clear all workout history for a user
  Future<void> clearWorkoutHistory(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = '${_workoutHistoryKey}_$userId';
      final existingData = prefs.getStringList(userSpecificKey) ?? [];

      // Filter out workouts for the specified user
      final filteredData = existingData.where((jsonString) {
        try {
          final json = jsonDecode(jsonString) as Map<String, dynamic>;
          return json['userId'] != userId;
        } catch (e) {
          return true; // Keep invalid entries to avoid data loss
        }
      }).toList();

      await prefs.setStringList(userSpecificKey, filteredData);
      print('WorkoutService: Cleared workout history for user $userId');
    } catch (e) {
      print('WorkoutService: Error clearing workout history: $e');
    }
  }

  /// Save active workout state
  Future<void> saveActiveWorkout({
    required String userId,
    required String deviceId,
    required String workoutType,
    required DateTime startTime,
    required int durationMinutes,
    required int intervalSeconds,
    required int intensity,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = 'active_workout_$userId';

      final activeWorkout = {
        'userId': userId,
        'deviceId': deviceId,
        'workoutType': workoutType,
        'startTime': startTime.millisecondsSinceEpoch,
        'durationMinutes': durationMinutes,
        'intervalSeconds': intervalSeconds,
        'intensity': intensity,
        'isActive': true,
      };

      await prefs.setString(userSpecificKey, jsonEncode(activeWorkout));
      print('WorkoutService: Saved active workout for user $userId');
    } catch (e) {
      print('WorkoutService: Error saving active workout: $e');
    }
  }

  /// Get active workout state
  Future<Map<String, dynamic>?> getActiveWorkout(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = 'active_workout_$userId';
      final data = prefs.getString(userSpecificKey);

      if (data == null) {
        return null;
      }

      final workout = jsonDecode(data) as Map<String, dynamic>;

      // Check if workout is still valid (not too old - max 24 hours)
      final startTime = DateTime.fromMillisecondsSinceEpoch(
        workout['startTime'],
      );
      final now = DateTime.now();
      final difference = now.difference(startTime);

      if (difference.inHours > 24) {
        // Workout is too old, clear it
        await clearActiveWorkout(userId);
        return null;
      }

      print('WorkoutService: Retrieved active workout for user $userId');
      return workout;
    } catch (e) {
      print('WorkoutService: Error getting active workout: $e');
      return null;
    }
  }

  /// Clear active workout state
  Future<void> clearActiveWorkout(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userSpecificKey = 'active_workout_$userId';
      await prefs.remove(userSpecificKey);
      print('WorkoutService: Cleared active workout for user $userId');
    } catch (e) {
      print('WorkoutService: Error clearing active workout: $e');
    }
  }

  /// Check if there's an active workout and restore it
  Future<Map<String, dynamic>?> checkAndRestoreActiveWorkout(
    String userId,
  ) async {
    try {
      final activeWorkout = await getActiveWorkout(userId);

      if (activeWorkout != null) {
        print(
          'WorkoutService: Found active workout for user $userId - ${activeWorkout['workoutType']}',
        );
        return activeWorkout;
      }

      return null;
    } catch (e) {
      print('WorkoutService: Error checking active workout: $e');
      return null;
    }
  }
}
