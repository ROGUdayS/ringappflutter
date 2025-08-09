import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import 'dart:io';
import '../services/nexring_service.dart';
import '../services/workout_service.dart';
import '../models/health_data.dart';
import '../screens/user_profile_screen.dart';

class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({super.key});

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final NexRingService _nexRingService = NexRingService();
  final WorkoutService _workoutService = WorkoutService();

  // Workout state
  bool _isWorkoutActive = false;
  bool _isLoading = false;
  int _elapsedSeconds = 0;
  Timer? _workoutTimer;
  DateTime? _workoutStartTime;
  int?
  _workoutStartTimestamp; // Exact start timestamp (rounded to nearest second)
  String? _currentDeviceId;
  String _workoutStatus = 'Ready to start workout';

  // Workout parameters
  int _duration = 15; // Default 5 minutes
  int _interval = 30; // Default 30 seconds
  String _selectedActivity = 'running'; // Default activity
  int _intensity = 1; // Default moderate intensity

  // Workout data
  List<WorkoutHistory> _workoutHistory = [];
  UserProfile? _userProfile;
  bool _hasProfileWarning = false;

  // Connection state throttling
  bool _hasTriggeredWorkoutSync = false;

  // Supported workout types with their calorie calculation methods
  final Map<String, Map<String, dynamic>> _supportedWorkouts = {
    'running': {
      'name': 'Running',
      'icon': Icons.directions_run,
      'color': Colors.red,
      'calculation': 'steps', // Uses step-based calculation
      'intensity': true, // Supports intensity levels
    },
    'walking': {
      'name': 'Walking',
      'icon': Icons.directions_walk,
      'color': Colors.green,
      'calculation': 'steps', // Uses step-based calculation
      'intensity': true, // Supports intensity levels
    },
    'cycling': {
      'name': 'Cycling',
      'icon': Icons.directions_bike,
      'color': Colors.blue,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': true, // Supports intensity levels
    },
    'mountain_biking': {
      'name': 'Mountain Biking',
      'icon': Icons.terrain,
      'color': Colors.brown,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': true, // Supports intensity levels
    },
    'swimming': {
      'name': 'Swimming',
      'icon': Icons.pool,
      'color': Colors.cyan,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': true, // Supports intensity levels
    },
    'yoga': {
      'name': 'Yoga',
      'icon': Icons.self_improvement,
      'color': Colors.purple,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': false, // No intensity for yoga
    },
    'hatha_yoga': {
      'name': 'Hatha Yoga',
      'icon': Icons.self_improvement,
      'color': Colors.purple,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': false, // No intensity for yoga
    },
    'vinyasa_yoga': {
      'name': 'Vinyasa Yoga',
      'icon': Icons.self_improvement,
      'color': Colors.deepPurple,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': false, // No intensity for yoga
    },
    'power_yoga': {
      'name': 'Power Yoga',
      'icon': Icons.fitness_center,
      'color': Colors.orange,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': false, // No intensity for yoga
    },
    'hot_yoga': {
      'name': 'Hot Yoga',
      'icon': Icons.local_fire_department,
      'color': Colors.red,
      'calculation': 'duration', // Uses duration-based calculation
      'intensity': false, // No intensity for yoga
    },
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 1) {
        _loadWorkoutHistory();
      }
    });
    _loadUserProfile();
    _loadWorkoutState();
    _checkWorkoutStatus();
    _checkForActiveWorkout(); // Check for active workout on app start

    // Check and reset any stuck workout state
    _checkAndResetStuckWorkout();

    // Listen for device connection to trigger pending workout sync
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        iosProvider.addListener(_onConnectionStateChanged);
      } else {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        bluetoothProvider.addListener(_onBluetoothStateChanged);
      }

      // Listen for workout data events from the device
      _nexRingService.deviceEventStream.listen(_onWorkoutDataReceived);

      // Removed periodic timer to avoid conflicts with connection state listeners
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _workoutTimer?.cancel();

    // Remove listener
    if (Platform.isIOS) {
      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );
      iosProvider.removeListener(_onConnectionStateChanged);
    } else {
      final bluetoothProvider = Provider.of<BluetoothProvider>(
        context,
        listen: false,
      );
      bluetoothProvider.removeListener(_onBluetoothStateChanged);
    }

    super.dispose();
  }

  void _onBluetoothStateChanged() {
    final bluetoothProvider = Provider.of<BluetoothProvider>(
      context,
      listen: false,
    );

    if (bluetoothProvider.isConnected) {
      _currentDeviceId = bluetoothProvider.connectedDeviceId;
      setState(() {
        _workoutStatus = 'Ready to start workout';
      });
      
      // Only trigger workout sync if we haven't already triggered it recently
      if (!_hasTriggeredWorkoutSync) {
        _hasTriggeredWorkoutSync = true;
        _syncPendingWorkouts();
        
        // Reset the flag after 5 seconds to allow future triggers
        Future.delayed(const Duration(seconds: 5), () {
          if (mounted) {
            _hasTriggeredWorkoutSync = false;
          }
        });
      }
    } else {
      setState(() {
        _workoutStatus = 'No device connected';
      });
      // Reset the flag when disconnected
      _hasTriggeredWorkoutSync = false;
    }
  }

  void _onConnectionStateChanged() {
    if (Platform.isIOS) {
      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );

      if (iosProvider.isConnected) {
        _currentDeviceId = iosProvider.connectedDeviceId;
        // Direct setState call for immediate update
        if (mounted) {
          setState(() {
            _workoutStatus = 'Ready to start workout';
          });
        }
        
        // Only trigger workout sync if we haven't already triggered it recently
        if (!_hasTriggeredWorkoutSync) {
          _hasTriggeredWorkoutSync = true;
          _syncPendingWorkouts();
          
          // Reset the flag after 5 seconds to allow future triggers
          Future.delayed(const Duration(seconds: 5), () {
            if (mounted) {
              _hasTriggeredWorkoutSync = false;
            }
          });
        }
      } else {
        // Direct setState call for immediate update
        if (mounted) {
          setState(() {
            _workoutStatus = 'No device connected';
          });
        }
        // Reset the flag when disconnected
        _hasTriggeredWorkoutSync = false;
      }
    }
  }

  void _onWorkoutDataReceived(Map<String, dynamic> event) {
    print('WorkoutScreen: Received workout data event: $event');

    if (event['type'] == 'workoutData') {
      final statistics = event['statistics'] as Map?;
      final entries = event['entries'] as List?;

      print(
        'WorkoutScreen: Processing workout data with ${entries?.length ?? 0} entries',
      );

      if (entries != null && entries.isNotEmpty) {
        // Process and save the workout data
        _processWorkoutDataFromDevice(statistics, entries);
      } else {
        print('WorkoutScreen: No workout entries received');
      }
    }
  }

  /// Calculate distance based on steps and user height
  double _calculateDistance(int steps) {
    if (_userProfile?.height == null) {
      // Default calculation if no height available
      return steps * 0.7; // Average step length of 0.7 meters
    }

    // Use SDK formula: StepLength (m) = 0.45 × Height (cm) ÷ 100
    final stepLength = 0.45 * _userProfile!.height! / 100;
    return stepLength * steps;
  }

  /// Calculate calories based on activity type and user profile using SDK formulas
  double _calculateCalories(
    int steps,
    int durationMinutes,
    String activityType,
  ) {
    if (_userProfile?.weight == null) {
      return 0.0; // Cannot calculate without weight
    }

    final weightKg = _userProfile!.weight!;
    final durationHours = durationMinutes / 60.0;
    final heightCm =
        _userProfile?.height ?? 170.0; // Default height if not available

    // Use the workout service for accurate calorie calculations
    return _workoutService.calculateCaloriesByWorkoutType(
      workoutType: activityType,
      weightKg: weightKg,
      durationHours: durationHours,
      steps: steps,
      heightCm: heightCm,
      intensity: _intensity,
    );
  }

  /// Get intensity multiplier based on intensity level
  double _getIntensityMultiplier() {
    switch (_intensity) {
      case 0: // Easy
        return 0.7;
      case 1: // Moderate
        return 1.0;
      case 2: // Hard
        return 1.3;
      default:
        return 1.0;
    }
  }

  /// Calculate interval based on intensity level
  /// Higher intensity = more frequent heart rate readings
  int _calculateIntervalFromIntensity() {
    switch (_intensity) {
      case 0: // Easy - less frequent readings
        return 60; // 60 seconds
      case 1: // Moderate - standard frequency
        return 30; // 30 seconds
      case 2: // Hard - more frequent readings
        return 15; // 15 seconds
      default:
        return 30; // Default to moderate
    }
  }

  void _processWorkoutDataFromDevice(Map? statistics, List entries) {
    print('WorkoutScreen: Processing workout data from device');

    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user == null) {
        print('WorkoutScreen: No user found, cannot save workout data');
        return;
      }

      // Calculate total steps and heart rate data from entries
      int totalSteps = 0;
      int totalHeartRate = 0;
      int heartRateCount = 0;
      int maxHeartRate = 0;
      int minHeartRate = 999;
      List<Map<String, dynamic>> heartRateData = [];

      for (final entry in entries) {
        if (entry is Map) {
          final steps = entry['steps'] as int? ?? 0;
          final heartRate = entry['hr'] as int? ?? 0;
          final timestamp = entry['timestamp'] as int? ?? 0;

          totalSteps += steps;
          if (heartRate > 0) {
            totalHeartRate += heartRate;
            heartRateCount++;

            // Track min/max heart rate
            if (heartRate > maxHeartRate) maxHeartRate = heartRate;
            if (heartRate < minHeartRate) minHeartRate = heartRate;

            // Store individual heart rate reading
            heartRateData.add({'timestamp': timestamp, 'heartRate': heartRate});
          }
        }
      }

      final averageHeartRate = heartRateCount > 0
          ? totalHeartRate / heartRateCount
          : 0;

      // Use calculated min/max or fallback to average
      final finalMaxHeartRate = maxHeartRate > 0
          ? maxHeartRate.toDouble()
          : averageHeartRate.toDouble();
      final finalMinHeartRate = minHeartRate < 999
          ? minHeartRate.toDouble()
          : averageHeartRate.toDouble();

      // Get device ID from current connection
      String deviceId;
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        deviceId = iosProvider.connectedDeviceId ?? 'unknown';
      } else {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        deviceId = bluetoothProvider.connectedDeviceId ?? 'unknown';
      }

      // Calculate distance and calories
      final distance = _calculateDistance(totalSteps);
      final calories = _calculateCalories(
        totalSteps,
        _duration,
        _selectedActivity,
      );

      // Create workout history entry
      final workoutEntry = WorkoutHistory(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        userId: user.uid,
        deviceId: deviceId,
        startTime: _workoutStartTime ?? DateTime.now(),
        endTime: DateTime.now(),
        workoutType: _selectedActivity,
        durationMinutes: _duration,
        totalSteps: totalSteps,
        averageHeartRate: averageHeartRate.toDouble(),
        maxHeartRate: finalMaxHeartRate,
        minHeartRate: finalMinHeartRate,
        distance: distance,
        calories: calories,
        intensity: _intensity,
        rawData: {'statistics': statistics, 'entries': entries},
        heartRateData: heartRateData.isNotEmpty ? heartRateData : null,
        createdAt: DateTime.now(),
      );

      // Save the workout data
      _workoutService.saveWorkoutHistory(workoutEntry);

      print(
        'WorkoutScreen: Saved workout data - Steps: $totalSteps, Avg HR: ${averageHeartRate.round()}, Max HR: $maxHeartRate, Min HR: $minHeartRate, HR Entries: ${heartRateData.length}, Calories: ${workoutEntry.calories}',
      );

      // Refresh the workout history display
      _loadWorkoutHistory();

      // Show success message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Workout data saved successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('WorkoutScreen: Error processing workout data: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving workout data: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadUserProfile() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user != null) {
        print('WorkoutScreen: Loading profile for user: ${user.uid}');
        _userProfile = await _workoutService.getUserProfile(user.uid);
        print('WorkoutScreen: Loaded user profile: $_userProfile');
        print(
          'WorkoutScreen: Profile weight: ${_userProfile?.weight}, height: ${_userProfile?.height}',
        );

        final hasComplete = _workoutService.hasCompleteProfile(_userProfile);
        print(
          'WorkoutScreen: Profile completeness check - hasComplete: $hasComplete',
        );

        _hasProfileWarning = !hasComplete;
        print('WorkoutScreen: Has profile warning: $_hasProfileWarning');

        // Update the UI if the widget is still mounted
        if (mounted) {
          setState(() {});
        }
      } else {
        print('WorkoutScreen: No user found in auth provider');
      }
    } catch (e) {
      print('Error loading user profile: $e');
    }
  }

  Future<void> _refreshProfile() async {
    await _loadUserProfile();
  }

  Future<void> _loadWorkoutHistory() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user != null) {
        print('WorkoutScreen: Loading workout history for user ${user.uid}');
        final history = await _workoutService.getRecentWorkoutHistory(user.uid);
        print(
          'WorkoutScreen: Loaded ${history.length} workout history entries',
        );
        setState(() {
          _workoutHistory = history;
        });
      }
    } catch (e) {
      print('Error loading workout history: $e');
    }
  }

  Future<void> _loadWorkoutState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isWorkoutActive = prefs.getBool('isWorkoutActive') ?? false;
      final elapsedSeconds = prefs.getInt('elapsedSeconds') ?? 0;
      final duration = prefs.getInt('duration') ?? 5;
      final selectedActivity = prefs.getString('selectedActivity') ?? 'running';
      final intensity = prefs.getInt('intensity') ?? 1;
      final workoutStartTimeStr = prefs.getString('workoutStartTime');

      // Only restore workout state if it's recent (within last 5 minutes)
      if (isWorkoutActive && workoutStartTimeStr != null) {
        final workoutStartTime = DateTime.parse(workoutStartTimeStr);
        final now = DateTime.now();
        final timeDiff = now.difference(workoutStartTime).inMinutes;

        if (timeDiff < 5) {
          setState(() {
            _isWorkoutActive = isWorkoutActive;
            _elapsedSeconds = elapsedSeconds;
            _duration = duration;
            _selectedActivity = selectedActivity;
            _intensity = intensity;
            _workoutStartTime = workoutStartTime;
          });

          if (_isWorkoutActive) {
            _startWorkoutTimer();
          }
        } else {
          // Clear expired workout state
          await _clearWorkoutState();
        }
      }
    } catch (e) {
      print('Error loading workout state: $e');
      // Clear corrupted state
      await _clearWorkoutState();
    }
  }

  Future<void> _saveWorkoutState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('workout_active', _isWorkoutActive);
      await prefs.setInt('workout_elapsed_seconds', _elapsedSeconds);

      if (_isWorkoutActive) {
        await prefs.setInt(
          'workout_start_time',
          DateTime.now().millisecondsSinceEpoch,
        );
      } else {
        await prefs.remove('workout_start_time');
      }
    } catch (e) {
      print('Error saving workout state: $e');
    }
  }

  Future<void> _clearWorkoutState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('workout_active');
      await prefs.remove('workout_elapsed_seconds');
      await prefs.remove('workout_start_time');
    } catch (e) {
      print('Error clearing workout state: $e');
    }
  }

  /// Check for and restore active workout on app start
  Future<void> _checkForActiveWorkout() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user == null) {
        print('WorkoutScreen: No user found, skipping active workout check');
        return;
      }

      print('WorkoutScreen: Checking for active workout for user ${user.uid}');
      final activeWorkout = await _workoutService.checkAndRestoreActiveWorkout(
        user.uid,
      );

      if (activeWorkout != null) {
        print(
          'WorkoutScreen: Found active workout - ${activeWorkout['workoutType']}',
        );

        // Calculate elapsed time since workout start
        final startTime = DateTime.fromMillisecondsSinceEpoch(
          activeWorkout['startTime'],
        );
        final now = DateTime.now();
        final elapsed = now.difference(startTime).inSeconds;

        // Check if workout is still within duration
        final durationSeconds = activeWorkout['durationMinutes'] * 60;

        if (elapsed < durationSeconds) {
          print(
            'WorkoutScreen: Restoring active workout - elapsed: ${elapsed}s, duration: ${durationSeconds}s',
          );

          setState(() {
            _isWorkoutActive = true;
            _elapsedSeconds = elapsed;
            _duration = activeWorkout['durationMinutes'];
            _selectedActivity = activeWorkout['workoutType'];
            _intensity = activeWorkout['intensity'];
            _interval = activeWorkout['intervalSeconds'];
            _workoutStartTime = startTime;
            _workoutStatus = 'Workout mode active (restored)';
          });

          _startWorkoutTimer();
          _showSuccessSnackBar('Active workout restored!');
        } else {
          print('WorkoutScreen: Active workout has expired, clearing state');
          await _workoutService.clearActiveWorkout(user.uid);
        }
      } else {
        print('WorkoutScreen: No active workout found');
      }
    } catch (e) {
      print('WorkoutScreen: Error checking for active workout: $e');
    }
  }

  void _startWorkoutTimer() {
    _workoutTimer?.cancel();
    _workoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      setState(() {
        _elapsedSeconds++;
      });

      // Check if workout duration has been reached
      final totalDurationSeconds = _duration * 60; // Convert minutes to seconds
      if (_elapsedSeconds >= totalDurationSeconds) {
        print(
          'WorkoutScreen: Duration reached, trying to load workout data (like demo app)',
        );
        timer.cancel();

        // Use demo app approach: try to load data when duration expires
        _loadWorkoutDataWhenDurationExpires();
      }
    });
  }

  Future<void> _checkWorkoutStatus() async {
    if (Platform.isIOS) {
      final iosProvider = Provider.of<IOSConnectionProvider>(
        context,
        listen: false,
      );

      print(
        'WorkoutScreen: _checkWorkoutStatus - isConnected: ${iosProvider.isConnected}, deviceId: ${iosProvider.connectedDeviceId}',
      );

      if (!iosProvider.isConnected) {
        print(
          'WorkoutScreen: _checkWorkoutStatus - Setting status to "No device connected"',
        );
        setState(() {
          _workoutStatus = 'No device connected';
        });
        return;
      }

      _currentDeviceId = iosProvider.connectedDeviceId;
      print(
        'WorkoutScreen: _checkWorkoutStatus - Setting status to "Ready to start workout"',
      );
      setState(() {
        _workoutStatus = 'Ready to start workout';
      });
    } else {
      final bluetoothProvider = Provider.of<BluetoothProvider>(
        context,
        listen: false,
      );

      if (!bluetoothProvider.isConnected) {
        setState(() {
          _workoutStatus = 'No device connected';
        });
        return;
      }

      _currentDeviceId = bluetoothProvider.connectedDeviceId;
      setState(() {
        _workoutStatus = 'Ready to start workout';
      });
    }
  }

  Future<void> _forceEndWorkout() async {
    try {
      print('Force ending any existing workout...');
      await _nexRingService.forceEndWorkoutMode();
      print('Force end workout completed');
    } catch (e) {
      print('Error force ending workout: $e');
    }
  }

  Future<void> _forceResetWorkoutState() async {
    try {
      print('WorkoutScreen: Force resetting workout state...');

      // Stop timer
      _workoutTimer?.cancel();
      _workoutTimer = null;

      // Reset state
      setState(() {
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
        _isLoading = false;
        _workoutStatus = 'Ready to start workout';
      });

      // Clear from storage
      await _clearWorkoutState();

      print('WorkoutScreen: Workout state reset successfully');
    } catch (e) {
      print('WorkoutScreen: Error resetting workout state: $e');
    }
  }

  Future<void> _startWorkout() async {
    // Remove the loading guard - always allow starting new workouts
    print(
      'WorkoutScreen: Starting workout - current state: _isLoading=$_isLoading, _isWorkoutActive=$_isWorkoutActive',
    );

    // Check if user has complete profile for accurate calculations
    if (_hasProfileWarning) {
      _showProfileWarning();
      return;
    }

    // Reset any existing workout state first
    setState(() {
      _isWorkoutActive = false;
      _elapsedSeconds = 0;
      _workoutStartTime = null;
      _isLoading = true;
      _workoutStatus = 'Preparing workout mode...';
    });

    try {
      // Force end any existing workout (non-blocking)
      try {
        print('Force ending any existing workout...');
        await _nexRingService.forceEndWorkoutMode().timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            print('Force end workout timed out, continuing...');
            return false;
          },
        );
        print('Force end workout completed');
      } catch (e) {
        print('Error force ending workout: $e');
        // Continue anyway - don't let this block new workout
      }

      setState(() {
        _workoutStatus = 'Starting workout mode...';
      });

      // Calculate interval based on intensity level
      final calculatedInterval = _calculateIntervalFromIntensity();
      print(
        'WorkoutScreen: Calling startWorkoutMode with calculated interval=$calculatedInterval (intensity=$_intensity), duration=$_duration, activity=$_selectedActivity',
      );

      // Determine if this is a running/walking workout for the SDK
      final isRunning =
          _selectedActivity == 'running' || _selectedActivity == 'walking';

      final success = await _nexRingService
          .startWorkoutMode(
            interval: calculatedInterval,
            duration: _duration,
            isRunning: isRunning,
          )
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print('WorkoutScreen: startWorkoutMode timed out');
              return false;
            },
          );

      print('WorkoutScreen: startWorkoutMode result: $success');

      if (success) {
        setState(() {
          _isWorkoutActive = true;
          _elapsedSeconds = 0;
          _workoutStatus = 'Workout mode active';
          _isLoading = false;
          _workoutStartTime = DateTime.now();
          // Store the exact start timestamp (rounded to nearest second like demo app)
          _workoutStartTimestamp =
              DateTime.now().millisecondsSinceEpoch ~/ 1000 * 1000;
        });

        _startWorkoutTimer();
        await _saveWorkoutState();

        // Save active workout state for app restart recovery
        if (_currentDeviceId != null) {
          final authProvider = context.read<AuthProvider>();
          await _workoutService.saveActiveWorkout(
            userId: authProvider.user!.uid,
            deviceId: _currentDeviceId!,
            workoutType: _selectedActivity,
            startTime: _workoutStartTime!,
            durationMinutes: _duration,
            intervalSeconds: calculatedInterval,
            intensity: _intensity,
          );
        }

        print('WorkoutScreen: Workout started successfully');
        _showSuccessSnackBar('Workout mode started successfully');
      } else {
        setState(() {
          _workoutStatus = 'Failed to start workout mode';
          _isLoading = false;
        });
        print('WorkoutScreen: Failed to start workout mode');
        _showErrorSnackBar('Failed to start workout mode');
      }
    } catch (e) {
      print('WorkoutScreen: Error in _startWorkout: $e');
      setState(() {
        _workoutStatus = 'Error: ${e.toString()}';
        _isLoading = false;
      });
      _showErrorSnackBar('Error starting workout mode: $e');
    }
  }

  Future<void> _loadWorkoutDataWhenDurationExpires() async {
    try {
      setState(() {
        _isLoading = true;
        _workoutStatus = 'Loading workout data...';
      });

      // Stop the timer
      _workoutTimer?.cancel();
      _workoutTimer = null;

      // First, end the workout mode to ensure data is finalized (per SDK guide)
      print('WorkoutScreen: Ending workout mode to finalize data...');
      bool endSuccess = false;
      try {
        endSuccess = await _nexRingService.endWorkoutMode().timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            print('End workout mode timed out, continuing...');
            return false;
          },
        );
      } catch (e) {
        print('WorkoutScreen: Error ending workout mode: $e');
        endSuccess = false;
      }

      if (endSuccess) {
        print('WorkoutScreen: Workout mode ended successfully');
      } else {
        print('WorkoutScreen: Failed to end workout mode, but continuing...');
      }

      // Wait a moment for device to process the end workout
      await Future.delayed(const Duration(seconds: 3));

      // Use demo app approach: just trigger sync and let native side handle data retrieval
      print('WorkoutScreen: Triggering sync (like demo app)');
      setState(() {
        _workoutStatus = 'Syncing data from device...';
      });

      try {
        final syncSuccess = await _nexRingService.syncWorkoutData().timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            print('Sync timed out');
            return false;
          },
        );

        if (syncSuccess) {
          print('WorkoutScreen: Sync completed successfully');
          // The native side will automatically send workout data via onWorkoutData callback
          // when sync completes (like demo app's DeviceManager.onSyncDataFromDevice)
        } else {
          print('WorkoutScreen: Sync failed');
        }
      } catch (e) {
        print('WorkoutScreen: Error during sync: $e');
      }

      // Fetch and process workout data from device
      try {
        print('WorkoutScreen: Fetching workout data from device...');
        final user = context.read<AuthProvider>().user;
        if (user != null &&
            _workoutStartTime != null &&
            _currentDeviceId != null) {
          final endTime = DateTime.now();
          final workout = await _workoutService.fetchAndProcessWorkoutData(
            userId: user.uid,
            deviceId: _currentDeviceId!,
            startTime: _workoutStartTime!,
            endTime: endTime,
            workoutType: _selectedActivity,
            userProfile: await _getUserProfile(),
            intensity: _intensity,
          );

          if (workout != null) {
            print('WorkoutScreen: ✅ Workout data processed successfully');
            print('  Duration: ${workout.durationMinutes} minutes');
            print(
              '  Heart Rate - Avg: ${workout.averageHeartRate}, Max: ${workout.maxHeartRate}, Min: ${workout.minHeartRate}',
            );
            print(
              '  Sport Mode HR Entries: ${workout.heartRateData?.length ?? 0}',
            );

            // Refresh workout history
            await _loadWorkoutHistory();
          } else {
            print('WorkoutScreen: ⚠️ No workout data found on device');
          }
        } else {
          print('WorkoutScreen: Missing user or workout session data');
        }
      } catch (e) {
        print('WorkoutScreen: Error fetching workout data: $e');
      }

      // Always reset workout state regardless of success/failure
      setState(() {
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
        _isLoading = false;
        _workoutStatus = 'Ready to start workout';
      });

      // Clear workout state from storage
      await _clearWorkoutState();
    } catch (e) {
      print('WorkoutScreen: Error loading workout data: $e');
      setState(() {
        _isLoading = false;
        _workoutStatus = 'Error loading workout data';
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
      });
      _showErrorSnackBar('Error loading workout data: $e');
    }
  }

  Future<void> _endWorkoutSimple() async {
    try {
      setState(() {
        _isLoading = true;
        _workoutStatus = 'Ending workout...';
      });

      // Stop the timer
      _workoutTimer?.cancel();
      _workoutTimer = null;

      // End workout mode on device (simple approach like demo app)
      bool success = false;
      try {
        success = await _nexRingService.endWorkoutMode().timeout(
          const Duration(seconds: 10), // Shorter timeout like demo app
          onTimeout: () {
            print('End workout mode timed out, continuing...');
            return false;
          },
        );
      } catch (e) {
        print('WorkoutScreen: Error ending workout mode: $e');
        success = false;
      }

      if (success) {
        print('WorkoutScreen: Workout ended successfully, loading data...');
        setState(() {
          _workoutStatus = 'Workout ended. Loading data...';
        });

        // Wait a moment for device to process (like demo app)
        await Future.delayed(const Duration(seconds: 2));

        // Use demo app approach: sync first, then get data
        print('WorkoutScreen: Starting sync to retrieve workout data...');
        setState(() {
          _workoutStatus = 'Syncing data from device...';
        });

        Map<String, dynamic>? rawData;
        try {
          // Trigger sync (like demo app's DeviceManager.onBleReady())
          final syncSuccess = await _nexRingService.syncWorkoutData().timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print('Sync timed out');
              return false;
            },
          );

          if (syncSuccess) {
            setState(() {
              _workoutStatus = 'Data synced. Loading workout data...';
            });

            // Wait for sync to complete (like demo app waits for LOAD_DATA_STATE_COMPLETED)
            await Future.delayed(const Duration(seconds: 5));

            // Now get workout data (like demo app's workoutDetailViewModel?.loadData())
            try {
              // Use exact timestamps like demo app
              final startTs =
                  _workoutStartTimestamp ??
                  _workoutStartTime?.millisecondsSinceEpoch ??
                  DateTime.now()
                      .subtract(Duration(minutes: _duration))
                      .millisecondsSinceEpoch;
              final endTs =
                  startTs +
                  (_duration * 60 * 1000); // startTs + duration in milliseconds

              print(
                'WorkoutScreen: Getting workout data from $startTs to $endTs',
              );
              rawData = await _nexRingService
                  .getWorkoutData(startTs: startTs, endTs: endTs)
                  .timeout(
                    const Duration(seconds: 10),
                    onTimeout: () {
                      print('Get workout data timed out after sync');
                      return null;
                    },
                  );
            } catch (e) {
              print('WorkoutScreen: Error getting workout data after sync: $e');
            }
          } else {
            print('WorkoutScreen: Sync failed');
          }
        } catch (e) {
          print('WorkoutScreen: Error during sync: $e');
        }

        // Create workout history entry with metadata (non-blocking)
        try {
          await _createWorkoutHistoryEntry(rawData);
        } catch (e) {
          print('WorkoutScreen: Error creating workout history: $e');
          // Continue anyway
        }
      } else {
        print('WorkoutScreen: Failed to end workout on device');
        setState(() {
          _workoutStatus = 'Failed to end workout';
        });
        _showErrorSnackBar('Failed to end workout');
      }

      // Always reset workout state regardless of success/failure
      setState(() {
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
        _isLoading = false;
        _workoutStatus = 'Ready to start workout';
      });

      // Clear workout state from storage
      await _clearWorkoutState();
    } catch (e) {
      print('WorkoutScreen: Error ending workout: $e');
      setState(() {
        _isLoading = false;
        _workoutStatus = 'Error ending workout';
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
      });
      _showErrorSnackBar('Error ending workout: $e');
    }
  }

  Future<void> _endWorkout() async {
    try {
      setState(() {
        _isLoading = true;
        _workoutStatus = 'Ending workout...';
      });

      // Stop the timer
      _workoutTimer?.cancel();
      _workoutTimer = null;

      // End workout mode on device (with timeout)
      bool success = false;
      try {
        success = await _nexRingService.endWorkoutMode().timeout(
          const Duration(seconds: 60), // Extended timeout for native callback
          onTimeout: () {
            print('End workout mode timed out, continuing...');
            return false;
          },
        );
      } catch (e) {
        print('WorkoutScreen: Error ending workout mode: $e');
        success = false;
      }

      if (success) {
        setState(() {
          _workoutStatus = 'Workout ended. Syncing data...';
        });

        // Wait a moment for device to process
        await Future.delayed(const Duration(seconds: 2));

        // Try to sync workout data from device (non-blocking with timeout)
        Map<String, dynamic>? rawData;
        try {
          final syncSuccess = await _nexRingService.syncWorkoutData().timeout(
            const Duration(seconds: 15),
            onTimeout: () {
              print('Sync timed out, continuing...');
              return false;
            },
          );

          if (syncSuccess) {
            setState(() {
              _workoutStatus = 'Data synced. Loading workout data...';
            });

            // Wait for sync to complete
            await Future.delayed(const Duration(seconds: 3));

            // Try to get workout data (non-blocking with timeout)
            try {
              final now = DateTime.now();
              final startTs = now
                  .subtract(const Duration(hours: 24))
                  .millisecondsSinceEpoch;
              final endTs = now.millisecondsSinceEpoch;

              rawData = await _nexRingService
                  .getWorkoutData(startTs: startTs, endTs: endTs)
                  .timeout(
                    const Duration(seconds: 5),
                    onTimeout: () {
                      print('Get workout data timed out');
                      return null;
                    },
                  );
            } catch (e) {
              print('WorkoutScreen: Error getting workout data: $e');
              // Continue anyway - workout is still completed
            }
          } else {
            print('WorkoutScreen: Sync failed, but workout is still completed');
            setState(() {
              _workoutStatus = 'Workout completed (sync failed)';
            });
          }
        } catch (e) {
          print('WorkoutScreen: Error during sync: $e');
          setState(() {
            _workoutStatus = 'Workout completed (sync error)';
          });
        }

        // Create workout history entry with metadata (non-blocking)
        try {
          await _createWorkoutHistoryEntry(rawData);
        } catch (e) {
          print('WorkoutScreen: Error creating workout history: $e');
          // Continue anyway
        }
      } else {
        print('WorkoutScreen: Failed to end workout on device');
        setState(() {
          _workoutStatus = 'Failed to end workout';
        });
        _showErrorSnackBar('Failed to end workout');
      }

      // Always reset workout state regardless of success/failure
      setState(() {
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
        _isLoading = false;
        _workoutStatus = 'Ready to start workout';
      });

      // Clear workout state from storage
      await _clearWorkoutState();

      // Clear active workout state
      final authProvider = context.read<AuthProvider>();
      if (authProvider.user != null) {
        await _workoutService.clearActiveWorkout(authProvider.user!.uid);
      }
    } catch (e) {
      print('WorkoutScreen: Error ending workout: $e');
      setState(() {
        _isLoading = false;
        _workoutStatus = 'Error ending workout';
        _isWorkoutActive = false;
        _elapsedSeconds = 0;
        _workoutStartTime = null;
      });
      _showErrorSnackBar('Error ending workout: $e');
    }
  }

  Future<void> _createWorkoutHistoryEntry(Map<String, dynamic>? rawData) async {
    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user == null ||
          _workoutStartTime == null ||
          _currentDeviceId == null) {
        print('WorkoutScreen: Missing user or workout session data');
        return;
      }

      final endTime = DateTime.now();
      final durationMinutes = endTime.difference(_workoutStartTime!).inMinutes;

      print(
        'WorkoutScreen: Creating workout history entry - Duration: ${durationMinutes}min, Activity: $_selectedActivity, Intensity: $_intensity',
      );

      // Store user profile data with the workout for later calculations
      final userProfileData = _userProfile?.toJson() ?? {};

      final workout = await _workoutService.createWorkoutHistoryWithMetadata(
        userId: user.uid,
        deviceId: _currentDeviceId!,
        startTime: _workoutStartTime!,
        endTime: endTime,
        workoutType: _selectedActivity,
        durationMinutes: durationMinutes,
        intensity: _intensity,
        userProfile: _userProfile ?? UserProfile(userId: user.uid),
        rawData: rawData != null
            ? {...rawData, 'userProfile': userProfileData}
            : {'userProfile': userProfileData},
      );

      if (workout != null) {
        print('WorkoutScreen: Created workout history entry successfully');
        await _loadWorkoutHistory();
        _showSuccessSnackBar(
          'Workout saved: ${workout.calories.toStringAsFixed(0)} calories burned',
        );
      } else {
        print('WorkoutScreen: Failed to create workout history entry');
        _showSuccessSnackBar('Workout completed successfully');
      }
    } catch (e) {
      print('WorkoutScreen: Error creating workout history entry: $e');
      _showSuccessSnackBar('Workout completed successfully');
    }
  }

  Future<void> _syncWorkoutData() async {
    try {
      setState(() {
        _workoutStatus = 'Syncing data from device...';
      });

      final success = await _nexRingService.syncWorkoutData();
      if (success) {
        setState(() {
          _workoutStatus = 'Data synced successfully. Loading workout data...';
        });

        await Future.delayed(const Duration(seconds: 2));
        await _getWorkoutData();
      } else {
        setState(() {
          _workoutStatus = 'Failed to sync data';
        });
      }
    } catch (e) {
      setState(() {
        _workoutStatus = 'Error syncing data: $e';
      });
    }
  }

  Future<void> _getWorkoutData() async {
    setState(() {
      _isLoading = true;
      _workoutStatus = 'Loading workout data...';
    });

    try {
      final now = DateTime.now();
      final startTs = now
          .subtract(const Duration(hours: 24))
          .millisecondsSinceEpoch;
      final endTs = now.millisecondsSinceEpoch;

      print('WorkoutScreen: Loading workout data from $startTs to $endTs');

      final data = await _nexRingService.getWorkoutData(
        startTs: startTs,
        endTs: endTs,
      );

      print('WorkoutScreen: Received workout data: $data');

      if (data != null) {
        // This method is now deprecated - workout history is created in _createWorkoutHistoryEntry
        print(
          'WorkoutScreen: Workout data received but processing is handled elsewhere',
        );
      } else {
        setState(() {
          _isLoading = false;
          _workoutStatus = 'No workout data found';
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _workoutStatus = 'Error loading workout data: $e';
      });
    }
  }

  Future<void> _syncPendingWorkouts() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final user = authProvider.user;

      if (user == null) {
        print('WorkoutScreen: No user found for pending workout sync');
        return;
      }

      final pendingWorkouts = await _workoutService.getPendingWorkoutSyncs(
        user.uid,
      );

      if (pendingWorkouts.isEmpty) {
        return;
      }

      for (final pendingWorkout in pendingWorkouts) {
        try {
          final workoutId = pendingWorkout['workoutId'] as String;
          final startTime = DateTime.fromMillisecondsSinceEpoch(
            pendingWorkout['startTime'] as int,
          );
          final endTime = DateTime.fromMillisecondsSinceEpoch(
            pendingWorkout['endTime'] as int,
          );

          // Get workout data from device for this time range
          final deviceData = await _nexRingService.getWorkoutData(
            startTs: startTime.millisecondsSinceEpoch,
            endTs: endTime.millisecondsSinceEpoch,
          );

          if (deviceData != null && deviceData.isNotEmpty) {
            // Update workout with device data
            await _workoutService.updateWorkoutWithDeviceData(
              userId: user.uid,
              workoutId: workoutId,
              deviceData: deviceData,
            );
          } else {
            // Remove from pending sync if no data found
            await _workoutService.removePendingWorkoutSync(user.uid, workoutId);
          }
        } catch (e) {
          print('WorkoutScreen: Error syncing pending workout: $e');
        }
      }

      // Refresh workout history after sync
      await _loadWorkoutHistory();
    } catch (e) {
      print('WorkoutScreen: Error in pending workout sync: $e');
    }
  }

  void _showProfileWarning() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Complete Your Profile',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'To calculate accurate distance and calories, please complete your profile with height and weight information.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Later',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const UserProfileScreen(),
                ),
              );
              // Refresh profile when returning from profile screen
              await _refreshProfile();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4ECDC4),
            ),
            child: const Text('Update Profile'),
          ),
        ],
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  String _formatRemainingTime(int totalSeconds, int elapsedSeconds) {
    final remainingSeconds = totalSeconds - elapsedSeconds;
    if (remainingSeconds <= 0) return '00:00';
    final minutes = remainingSeconds ~/ 60;
    final seconds = remainingSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Workout Mode',
          style: TextStyle(color: Colors.white),
        ),
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF4ECDC4),
          labelColor: const Color(0xFF4ECDC4),
          unselectedLabelColor: Colors.grey,
          tabs: const [
            Tab(text: 'Start Workout'),
            Tab(text: 'Workout History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildStartWorkoutTab(), _buildWorkoutHistoryTab()],
      ),
    );
  }

  Widget _buildStartWorkoutTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Device Status
          if (Platform.isIOS)
            Consumer<IOSConnectionProvider>(
              builder: (context, iosProvider, child) {
                if (!iosProvider.isConnected) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red, width: 1),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.error, color: Colors.red),
                        SizedBox(width: 8),
                        Text(
                          'No device connected',
                          style: TextStyle(color: Colors.red),
                        ),
                      ],
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            )
          else
            Consumer<BluetoothProvider>(
              builder: (context, bluetoothProvider, child) {
                if (!bluetoothProvider.isConnected) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red, width: 1),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.error, color: Colors.red),
                        SizedBox(width: 8),
                        Text(
                          'No device connected',
                          style: TextStyle(color: Colors.red),
                        ),
                      ],
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),

          const SizedBox(height: 20),

          // Activity Type and Intensity Selection (same row)
          Row(
            children: [
              // Activity Type Dropdown
              Expanded(
                flex:
                    _supportedWorkouts[_selectedActivity]?['intensity'] == true
                    ? 1
                    : 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Activity',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(255, 44, 44, 59),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.withOpacity(0.3)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedActivity,
                          isExpanded: true,
                          dropdownColor: const Color.fromARGB(255, 44, 44, 59),
                          style: const TextStyle(color: Colors.white),
                          items: _supportedWorkouts.keys.map((activityKey) {
                            final activity = _supportedWorkouts[activityKey]!;
                            return DropdownMenuItem<String>(
                              value: activityKey,
                              child: Row(
                                children: [
                                  Icon(
                                    activity['icon'],
                                    color: activity['color'],
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(activity['name']),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (String? newValue) {
                            if (newValue != null) {
                              setState(() {
                                _selectedActivity = newValue;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              // Intensity Selection (only show for workouts that support intensity)
              if (_supportedWorkouts[_selectedActivity]?['intensity'] ==
                  true) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Intensity',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildCompactIntensitySelector(),
                    ],
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 30),

          // Clickable Stopwatch-like Timer Display
          Center(
            child: GestureDetector(
              onTap: _isWorkoutActive ? _endWorkout : _startWorkout,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color.fromARGB(255, 44, 44, 59),
                  border: Border.all(
                    color: _isLoading
                        ? Colors.grey.withOpacity(0.5)
                        : const Color(0xFF4ECDC4),
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _isLoading
                          ? Colors.grey.withOpacity(0.1)
                          : const Color(0xFF4ECDC4).withOpacity(0.3),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_isLoading) ...[
                        const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFF4ECDC4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Loading...',
                          style: TextStyle(fontSize: 14, color: Colors.grey),
                        ),
                      ] else ...[
                        Text(
                          _isWorkoutActive
                              ? _formatRemainingTime(
                                  _duration * 60,
                                  _elapsedSeconds,
                                )
                              : '${_duration.toString().padLeft(2, '0')}:00',
                          style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.bold,
                            color:
                                _isWorkoutActive &&
                                    (_duration * 60 - _elapsedSeconds) <= 60
                                ? Colors.orange
                                : Colors.white,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _isWorkoutActive
                              ? (_duration * 60 - _elapsedSeconds) <= 60
                                    ? 'ALMOST DONE!'
                                    : 'TAP TO STOP'
                              : 'TAP TO START',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: _isWorkoutActive
                                ? const Color(0xFF4ECDC4)
                                : Colors.grey[400],
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Reset button (when stuck)
          if (_isLoading && _workoutStatus.contains('syncing')) ...[
            Center(
              child: ElevatedButton.icon(
                onPressed: () async {
                  await _forceResetWorkoutState();
                  _showSuccessSnackBar(
                    'Workout state reset. You can start a new workout now.',
                  );
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Reset & Start New'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Center(
              child: Text(
                'If stuck in syncing, click reset to start a new workout',
                style: TextStyle(color: Colors.orange, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          ],

          const SizedBox(height: 30),

          // Thick Duration Slider (only when not active)
          if (!_isWorkoutActive) ...[
            const Text(
              'Duration',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: const Color.fromARGB(255, 44, 44, 59),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.grey.withOpacity(0.3)),
              ),
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 8,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 12,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 20,
                  ),
                  activeTrackColor: const Color(0xFF4ECDC4),
                  inactiveTrackColor: Colors.grey[600],
                  thumbColor: const Color(0xFF4ECDC4),
                  overlayColor: const Color(0xFF4ECDC4).withOpacity(0.2),
                ),
                child: Slider(
                  value: _duration.toDouble(),
                  min: 5,
                  max: 180,
                  divisions: 35,
                  label: '${_duration} min',
                  onChanged: (value) {
                    setState(() {
                      _duration = value.round();
                    });
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Slide to adjust (5-180 mins)',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 20),
          ],

          // Status
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 44, 44, 59),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                if (_isLoading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color(0xFF4ECDC4),
                      ),
                    ),
                  ),
                if (_isLoading) const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _workoutStatus,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactIntensitySelector() {
    final intensities = [
      {'name': 'Easy', 'value': 0, 'color': Colors.green},
      {'name': 'Moderate', 'value': 1, 'color': Colors.orange},
      {'name': 'Hard', 'value': 2, 'color': Colors.red},
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.withOpacity(0.3)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _intensity,
          isExpanded: true,
          dropdownColor: const Color.fromARGB(255, 44, 44, 59),
          style: const TextStyle(color: Colors.white),
          items: intensities.map((intensity) {
            return DropdownMenuItem<int>(
              value: intensity['value'] as int,
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: intensity['color'] as Color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(intensity['name'] as String),
                ],
              ),
            );
          }).toList(),
          onChanged: (int? newValue) {
            if (newValue != null) {
              setState(() {
                _intensity = newValue;
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildWorkoutHistoryTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recent Workouts',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          if (_workoutHistory.isNotEmpty) ...[
            ..._workoutHistory.map(
              (workout) => _buildWorkoutHistoryCard(workout),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(40),
              decoration: BoxDecoration(
                color: const Color.fromARGB(255, 44, 44, 59),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF4ECDC4).withOpacity(0.3),
                  width: 1,
                ),
              ),
              child: const Column(
                children: [
                  Icon(Icons.fitness_center, color: Colors.grey, size: 48),
                  SizedBox(height: 16),
                  Text(
                    'No workout history yet',
                    style: TextStyle(color: Colors.grey, fontSize: 18),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Complete your first workout to see it here',
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showWorkoutDetails(WorkoutHistory workout) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Dialog(
          backgroundColor: const Color.fromARGB(255, 44, 44, 59),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Workout Details',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDetailRow(
                          'Activity',
                          workout.workoutType.toUpperCase(),
                        ),
                        _buildDetailRow('Duration', workout.formattedDuration),
                        _buildDetailRow('Date', workout.formattedDate),
                        _buildDetailRow(
                          'Start Time',
                          _formatTime(workout.startTime),
                        ),
                        _buildDetailRow(
                          'End Time',
                          _formatTime(workout.endTime),
                        ),
                        if (workout.totalSteps > 0)
                          _buildDetailRow('Steps', '${workout.totalSteps}'),
                        if (workout.distance > 0)
                          _buildDetailRow(
                            'Distance',
                            workout.formattedDistance,
                          ),
                        if (workout.calories > 0)
                          _buildDetailRow(
                            'Calories',
                            '${workout.calories.toStringAsFixed(1)}',
                          ),
                        if (workout.averageHeartRate > 0) ...[
                          _buildDetailRow(
                            'Avg Heart Rate',
                            '${workout.averageHeartRate.toStringAsFixed(0)} bpm',
                          ),
                          _buildDetailRow(
                            'Max Heart Rate',
                            '${workout.maxHeartRate.toStringAsFixed(0)} bpm',
                          ),
                          _buildDetailRow(
                            'Min Heart Rate',
                            '${workout.minHeartRate.toStringAsFixed(0)} bpm',
                          ),
                        ],
                        if (workout.intensity != null)
                          _buildDetailRow(
                            'Intensity',
                            _getIntensityName(workout.intensity!),
                          ),
                        if (workout.heartRateData != null &&
                            workout.heartRateData!.isNotEmpty) ...[
                          const SizedBox(height: 20),
                          const Text(
                            'Heart Rate Data',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Sport Mode Entries: ${workout.heartRateData!.length}',
                            style: const TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            height: 200,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color.fromARGB(255, 30, 30, 40),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: SizedBox(
                              height: 200, // Fixed height for scrolling
                              child: SingleChildScrollView(
                                child: Column(
                                  children: [
                                    // Show data source indicator
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      margin: const EdgeInsets.only(bottom: 8),
                                      decoration: BoxDecoration(
                                        color: workout.rawData != null 
                                          ? Colors.green.withValues(alpha: 0.2)
                                          : Colors.orange.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: workout.rawData != null 
                                            ? Colors.green
                                            : Colors.orange,
                                          width: 1,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            workout.rawData != null 
                                              ? Icons.bluetooth_connected
                                              : Icons.calculate,
                                            size: 12,
                                            color: workout.rawData != null 
                                              ? Colors.green
                                              : Colors.orange,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            workout.rawData != null 
                                              ? 'Device Data (${workout.heartRateData?.length ?? 0} readings)'
                                              : 'Estimated Data',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Heart rate progression chart
                                    if (workout.heartRateData!.length > 1) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        'Heart Rate Timeline',
                                        style: TextStyle(
                                          color: Colors.grey[300],
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      _buildHeartRateChart(workout.heartRateData!),
                                      const SizedBox(height: 12),
                                    ],
                                    // Show ALL heart rate data (not just first 10)
                                    ...workout.heartRateData!.map((
                                      entry,
                                    ) {
                                      final timestamp =
                                          DateTime.fromMillisecondsSinceEpoch(
                                            entry['timestamp'] as int,
                                          );
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 2,
                                        ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          _formatTime(timestamp),
                                          style: const TextStyle(
                                            color: Colors.grey,
                                            fontSize: 12,
                                          ),
                                        ),
                                        Text(
                                          '${entry['heartRate']} bpm',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 14)),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  Future<UserProfile> _getUserProfile() async {
    try {
      final user = context.read<AuthProvider>().user;
      if (user != null) {
        final profile = await _workoutService.getUserProfile(user.uid);
        return profile ??
            UserProfile(
              userId: user.uid,
              height: 170.0, // Default height
              weight: 70.0, // Default weight
              age: 30, // Default age
              gender: 'male', // Default gender
            );
      }
      return UserProfile(
        userId: 'default',
        height: 170.0,
        weight: 70.0,
        age: 30,
        gender: 'male',
      );
    } catch (e) {
      print('WorkoutScreen: Error getting user profile: $e');
      return UserProfile(
        userId: 'default',
        height: 170.0,
        weight: 70.0,
        age: 30,
        gender: 'male',
      );
    }
  }

  Widget _buildWorkoutHistoryCard(WorkoutHistory workout) {
    final activity =
        _supportedWorkouts[workout.workoutType] ??
        {
          'name': workout.workoutType,
          'icon': Icons.fitness_center,
          'color': Colors.grey as Color,
        };

    final activityColor = activity['color'] as Color;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF4ECDC4).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: activityColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(activity['icon'], color: activityColor, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity['name'].toUpperCase(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Duration: ${workout.formattedDuration}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                if (workout.totalSteps > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Steps: ${workout.totalSteps}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
                if (workout.distance > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Distance: ${workout.formattedDistance}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
                if (workout.averageHeartRate > 0) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        'HR: ${workout.averageHeartRate.toStringAsFixed(0)} bpm',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                      if (workout.maxHeartRate > workout.averageHeartRate) ...[
                        const SizedBox(width: 8),
                        Text(
                          'Max: ${workout.maxHeartRate.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                if (workout.intensity != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Intensity: ${_getIntensityName(workout.intensity!)}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  workout.formattedDate,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                workout.calories.toStringAsFixed(0),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Text(
                'Calories',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _getIntensityName(int intensity) {
    switch (intensity) {
      case 0:
        return 'Easy';
      case 1:
        return 'Moderate';
      case 2:
        return 'Hard';
      default:
        return 'Unknown';
    }
  }

  Future<void> _checkAndResetStuckWorkout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isWorkoutActive = prefs.getBool('workout_active') ?? false;
      final workoutStartTime = prefs.getInt('workout_start_time');

      if (isWorkoutActive && workoutStartTime != null) {
        final startTime = DateTime.fromMillisecondsSinceEpoch(workoutStartTime);
        final now = DateTime.now();
        final timeDiff = now.difference(startTime).inMinutes;

        // If workout has been "active" for more than 10 minutes, it's probably stuck
        if (timeDiff > 10) {
          print('WorkoutScreen: Detected stuck workout state, resetting...');
          await _forceResetWorkoutState();
          _showSuccessSnackBar(
            'Previous workout state cleared. Ready for new workout.',
          );
        }
      }
    } catch (e) {
      print('WorkoutScreen: Error checking stuck workout: $e');
    }
  }

  Widget _buildHeartRateChart(List<Map<String, dynamic>> heartRateData) {
    if (heartRateData.isEmpty) return const SizedBox();

    // Calculate chart dimensions and scaling
    final double chartWidth = 280;
    final double chartHeight = 60;
    final double padding = 10;

    // Find min/max heart rate for scaling
    final heartRates = heartRateData.map((e) => (e['heartRate'] as num).toDouble()).toList();
    final minHr = heartRates.reduce((a, b) => a < b ? a : b);
    final maxHr = heartRates.reduce((a, b) => a > b ? a : b);

    return Container(
      height: chartHeight + (padding * 2),
      width: chartWidth + (padding * 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[800]!, width: 1),
      ),
      child: CustomPaint(
        painter: _HeartRateChartPainter(
          heartRateData: heartRateData,
          minHr: minHr,
          maxHr: maxHr,
          chartWidth: chartWidth,
          chartHeight: chartHeight,
          padding: padding,
        ),
        child: Container(),
      ),
    );
  }
}

class _HeartRateChartPainter extends CustomPainter {
  final List<Map<String, dynamic>> heartRateData;
  final double minHr;
  final double maxHr;
  final double chartWidth;
  final double chartHeight;
  final double padding;

  _HeartRateChartPainter({
    required this.heartRateData,
    required this.minHr,
    required this.maxHr,
    required this.chartWidth,
    required this.chartHeight,
    required this.padding,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (heartRateData.isEmpty) return;

    final paint = Paint()
      ..color = Colors.red
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final pointPaint = Paint()
      ..color = Colors.red
      ..style = PaintingStyle.fill;

    final path = Path();
    final hrRange = maxHr - minHr > 0 ? maxHr - minHr : 1;

    for (int i = 0; i < heartRateData.length; i++) {
      final hr = (heartRateData[i]['heartRate'] as num).toDouble();
      final x = padding + (i / (heartRateData.length - 1)) * chartWidth;
      final y = padding + chartHeight - ((hr - minHr) / hrRange) * chartHeight;

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }

      // Draw point
      canvas.drawCircle(Offset(x, y), 2, pointPaint);
    }

    // Draw the heart rate line
    canvas.drawPath(path, paint);

    // Draw labels
    final textPainter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    );

    // Min HR label
    textPainter.text = TextSpan(
      text: '${minHr.round()}',
      style: const TextStyle(color: Colors.grey, fontSize: 10),
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(padding - 5, padding + chartHeight - 5));

    // Max HR label
    textPainter.text = TextSpan(
      text: '${maxHr.round()}',
      style: const TextStyle(color: Colors.grey, fontSize: 10),
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(padding - 5, padding - 5));
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
