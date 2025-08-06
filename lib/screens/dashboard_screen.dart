import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import '../providers/auth_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import '../providers/health_provider.dart';
import '../services/health_service.dart';
import '../services/workout_service.dart';

import 'auth_screen.dart';
import 'connect_modal.dart';
import 'device_management_screen.dart';
import 'temperature_test_screen.dart';
import 'spo2_test_screen.dart';
import 'heart_rate_test_screen.dart';
import 'health_history_screen.dart';
import 'user_profile_screen.dart';
import 'workout_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class DurationSliderWidget extends StatefulWidget {
  final String title;
  final String description;
  final IconData icon;
  final int initialValue;
  final Function(int) onValueChanged;

  const DurationSliderWidget({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.initialValue,
    required this.onValueChanged,
  });

  // Add a static method to get current value from the widget
  static int? getCurrentValue(BuildContext context) {
    print('DurationSliderWidget: getCurrentValue called');
    final result = _DurationSliderWidgetState._currentStaticValue.round();
    print(
      'DurationSliderWidget: Returning value from static variable: $result',
    );
    return result;
  }

  @override
  State<DurationSliderWidget> createState() => _DurationSliderWidgetState();
}

class _DurationSliderWidgetState extends State<DurationSliderWidget> {
  // Static variable to store current value for easy access
  static double _currentStaticValue = 60.0;

  late double _currentValue;

  @override
  void initState() {
    super.initState();
    // Clamp the initial value to the valid range (10-180 seconds)
    final clampedValue = widget.initialValue.clamp(10, 180);
    _currentValue = clampedValue.toDouble();

    // Update static variable
    _currentStaticValue = clampedValue.toDouble();

    // If the value was clamped, log it for debugging
    if (widget.initialValue != clampedValue) {
      print(
        'DurationSliderWidget: Clamped initial value from ${widget.initialValue} to $clampedValue',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF4ECDC4).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF4ECDC4).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  widget.icon,
                  color: const Color(0xFF4ECDC4),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.description,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Current value display
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Current: ${_formatInterval(_currentValue.round())}',
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                '${_currentValue.round()}s',
                style: const TextStyle(
                  fontSize: 16,
                  color: Color(0xFF4ECDC4),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Slider
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: const Color(0xFF4ECDC4),
              inactiveTrackColor: const Color(0xFF4ECDC4).withOpacity(0.3),
              thumbColor: const Color(0xFF4ECDC4),
              overlayColor: const Color(0xFF4ECDC4).withOpacity(0.2),
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: _currentValue,
              min: 10.0,
              max: 180.0,
              divisions: 17, // Creates steps of 10 seconds
              onChanged: (value) {
                setState(() {
                  _currentValue = value;
                  _currentStaticValue = value; // Update static variable
                });
                // Don't call onValueChanged here - only update local state
                // The actual save will happen when user clicks "Save Changes"
              },
            ),
          ),

          // Min/Max labels
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '10s',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.6),
                ),
              ),
              Text(
                '180s',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withOpacity(0.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatInterval(int seconds) {
    if (seconds < 60) {
      return '$seconds seconds';
    } else if (seconds == 60) {
      return '1 minute';
    } else {
      final minutes = seconds / 60;
      return '${minutes.toStringAsFixed(0)} minutes';
    }
  }
}

class SpO2MeasurementWidget extends StatefulWidget {
  final Function(bool enabled, int interval) onValueChanged;

  const SpO2MeasurementWidget({super.key, required this.onValueChanged});

  // Add a static method to get current values from the widget
  static (bool enabled, int interval)? getCurrentValues(BuildContext context) {
    print('SpO2MeasurementWidget: getCurrentValues called');

    // Use static variables to get current values
    // If enabled is false, return 0 for interval
    final enabled = _SpO2MeasurementWidgetState._currentEnabled;
    final interval = enabled
        ? _SpO2MeasurementWidgetState._currentIntervalMinutes.round()
        : 0;
    final result = (enabled, interval);
    print(
      'SpO2MeasurementWidget: Returning values from static variables: $result',
    );
    return result;
  }

  @override
  State<SpO2MeasurementWidget> createState() => _SpO2MeasurementWidgetState();
}

class _SpO2MeasurementWidgetState extends State<SpO2MeasurementWidget> {
  // Static variables to store current values for easy access
  static bool _currentEnabled = false;
  static double _currentIntervalMinutes = 60.0;

  bool _enabled = false;
  double _intervalMinutes = 60.0; // Default 60 minutes
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCurrentSettings();
  }

  Future<void> _loadCurrentSettings() async {
    try {
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      final parameters = await healthProvider.getSpOMeasurementParam();

      if (parameters != null) {
        final enabled = parameters['enabled'] as bool? ?? false;
        final interval = parameters['interval'] as int? ?? 60;

        setState(() {
          // If interval is 0, disable the feature regardless of the enabled flag
          _enabled = (interval > 0) ? enabled : false;
          // Use the actual interval from the device, only default to 60 if no valid interval
          _intervalMinutes = (interval > 0) ? interval.toDouble() : 60.0;
          _isLoading = false;
        });

        // Update static variables
        _currentEnabled = (interval > 0) ? enabled : false;
        _currentIntervalMinutes = (interval > 0) ? interval.toDouble() : 60.0;
      } else {
        setState(() {
          _enabled = false;
          _intervalMinutes = 60.0;
          _isLoading = false;
        });

        // Update static variables
        _currentEnabled = false;
        _currentIntervalMinutes = 60.0;
      }
    } catch (e) {
      print('Error loading SpO2 settings: $e');
      setState(() {
        _enabled = false;
        _intervalMinutes = 60.0;
        _isLoading = false;
      });

      // Update static variables
      _currentEnabled = false;
      _currentIntervalMinutes = 60.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF16213E),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            width: 1,
          ),
        ),
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFF4ECDC4)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF4ECDC4).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF4ECDC4).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.air,
                  color: Color(0xFF4ECDC4),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Blood Oxygen (SpO2)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Automatic SpO2 measurement',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _enabled,
                onChanged: (value) {
                  setState(() {
                    _enabled = value;
                    _currentEnabled = value; // Update static variable
                  });
                  // Don't call onValueChanged here - only update local state
                  // The actual save will happen when user clicks "Save Changes"
                },
                activeColor: const Color(0xFF4ECDC4),
                activeTrackColor: const Color(0xFF4ECDC4).withOpacity(0.3),
                inactiveThumbColor: Colors.grey,
                inactiveTrackColor: Colors.grey.withOpacity(0.3),
              ),
            ],
          ),

          if (_enabled) ...[
            const SizedBox(height: 20),

            // Current value display
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Current: ${_formatSpO2Interval(_intervalMinutes.round())}',
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${_intervalMinutes.round()} min',
                  style: const TextStyle(
                    fontSize: 16,
                    color: Color(0xFF4ECDC4),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Slider
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: const Color(0xFF4ECDC4),
                inactiveTrackColor: const Color(0xFF4ECDC4).withOpacity(0.3),
                thumbColor: const Color(0xFF4ECDC4),
                overlayColor: const Color(0xFF4ECDC4).withOpacity(0.2),
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                value: _intervalMinutes,
                min: 5.0,
                max: Platform.isIOS
                    ? 120.0
                    : 360.0, // 5-120 min for iOS, 5-360 min for Android
                divisions: Platform.isIOS
                    ? 23
                    : 71, // Creates steps of 5 minutes
                onChanged: (value) {
                  setState(() {
                    _intervalMinutes = value;
                    _currentIntervalMinutes = value; // Update static variable
                  });
                  // Don't call onValueChanged here - only update local state
                  // The actual save will happen when user clicks "Save Changes"
                },
              ),
            ),

            // Min/Max labels
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '5 min',
                  style: TextStyle(fontSize: 12, color: Colors.white54),
                ),
                Text(
                  '${Platform.isIOS ? 120 : 360} min',
                  style: const TextStyle(fontSize: 12, color: Colors.white54),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatSpO2Interval(int minutes) {
    if (minutes < 60) {
      return '$minutes minutes';
    } else if (minutes == 60) {
      return '1 hour';
    } else {
      final hours = minutes / 60;
      return '${hours.toStringAsFixed(1)} hours';
    }
  }
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  int _intervalRefreshKey = 0; // Add this to force FutureBuilder refresh
  int? _currentInterval; // Track current interval locally
  bool? _currentSpO2Enabled; // Track SpO2 enabled state
  int? _currentSpO2Interval; // Track SpO2 interval

  @override
  void initState() {
    super.initState();
    // Ensure iOS SDK is initialized when dashboard loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        // Ensure SDK is initialized
        if (!iosProvider.isInitialized) {
          print('DashboardScreen: Initializing iOS SDK');
          iosProvider.nexRingService.initialize();
        }
      }

      // Ensure health provider has the current user ID
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      final userId = authProvider.currentUserId;
      print('DashboardScreen: Ensuring health provider has user ID: $userId');
      if (userId != null) {
        healthProvider.setCurrentUser(userId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF1A1A2E),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          if (!authProvider.isAuthenticated) {
            return const AuthScreen();
          }

          return _buildDashboard(authProvider);
        },
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildDashboard(AuthProvider authProvider) {
    return SafeArea(
      child: Column(
        children: [
          if (_selectedIndex == 0) _buildHeader(authProvider),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                _buildHomeTab(),
                _buildHealthTab(),
                _buildWorkoutTab(),
                _buildSettingsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(AuthProvider authProvider) {
    final user = authProvider.user;
    final String userName = user?.displayName ?? 'User';

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hello, $userName',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          _buildRingStatus(),
        ],
      ),
    );
  }

  Widget _buildRingStatus() {
    if (Platform.isIOS) {
      return Consumer<IOSConnectionProvider>(
        builder: (context, iosProvider, child) {
          final isConnected = iosProvider.isConnected;
          final deviceName =
              iosProvider.connectedDeviceName ?? 'Smart Ring One';
          final batteryLevel = iosProvider.connectedDeviceBattery;
          final lastSync = 'Just now'; // iOS doesn't have last sync time yet

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 44, 44, 59),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                // Ring icon
                Container(
                  width: 48,
                  height: 48,
                  child: Image.asset(
                    'assets/icons/cyan-green.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                // Device info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deviceName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        isConnected ? 'Connected' : 'Not connected',
                        style: TextStyle(
                          fontSize: 14,
                          color: isConnected ? Colors.green : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        isConnected
                            ? 'Last synced: $lastSync'
                            : 'Tap to connect',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                // Battery indicator or Connect button
                if (isConnected && batteryLevel > 0) ...[
                  _buildCupertinoBatteryIndicator(
                    batteryLevel,
                    iosProvider.batteryInfo?['isCharging'] ?? false,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$batteryLevel%',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ] else ...[
                  ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const ConnectModal(),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Connect'),
                  ),
                ],
              ],
            ),
          );
        },
      );
    } else {
      return Consumer<BluetoothProvider>(
        builder: (context, bluetoothProvider, child) {
          final isConnected = bluetoothProvider.isConnected;
          final deviceName =
              bluetoothProvider.connectedDeviceName ?? 'Smart Ring One';
          final batteryLevel = bluetoothProvider.connectedDeviceBattery ?? 85;
          final lastSync = bluetoothProvider.getTimeSinceLastSync();

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color.fromARGB(255, 44, 44, 59),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                // Ring icon
                Container(
                  width: 48,
                  height: 48,
                  child: Image.asset(
                    'assets/icons/cyan-green.png',
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(width: 12),
                // Device info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        deviceName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        isConnected ? 'Connected' : 'Not connected',
                        style: TextStyle(
                          fontSize: 14,
                          color: isConnected ? Colors.green : Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        isConnected
                            ? 'Last synced: $lastSync'
                            : 'Tap to connect',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                // Battery indicator
                if (isConnected) ...[
                  _buildCupertinoBatteryIndicator(
                    batteryLevel,
                    bluetoothProvider.deviceBatteryState == 1,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$batteryLevel%',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ] else ...[
                  ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => const ConnectModal(),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text('Connect'),
                  ),
                ],
              ],
            ),
          );
        },
      );
    }
  }

  Widget _buildHomeTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildQuickActions(),
          const SizedBox(height: 30),
          _buildTodaysOverview(),
          const SizedBox(height: 30),
          _buildWellnessTip(),
          const SizedBox(height: 30),
          _buildRecentUpdates(),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Quick Actions',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildActionCard('Health Stats', Icons.favorite_outline),
            ),
            const SizedBox(width: 12),
            Expanded(child: _buildActionCard('Sleep Data', Icons.bedtime)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildActionCard('Activity', Icons.directions_run)),
            const SizedBox(width: 12),
            Expanded(child: _buildActionCard('Settings', Icons.settings)),
          ],
        ),
      ],
    );
  }

  Widget _buildActionCard(String title, IconData icon) {
    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 32),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTodaysOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today\'s Overview',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildOverviewCard('8,542', 'steps', Icons.directions_run),
            ),
            const SizedBox(width: 12),
            Expanded(child: _buildOverviewCard('72', 'bpm', Icons.favorite)),
            const SizedBox(width: 12),
            Expanded(
              child: _buildOverviewCard('7h 32m', 'sleep', Icons.bedtime),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOverviewCard(String value, String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(label, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
        ],
      ),
    );
  }

  Widget _buildWellnessTip() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.blue[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.lightbulb_outline,
              color: Colors.blue,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Wellness Tip',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Remember to move every hour to maintain good circulation',
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentUpdates() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent Updates',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        _buildUpdateItem(
          'New sleep analysis available',
          '2h ago',
          Icons.bedtime,
        ),
        const SizedBox(height: 12),
        _buildUpdateItem('Daily goal achieved', '4h ago', Icons.directions_run),
        const SizedBox(height: 12),
        _buildUpdateItem('Battery level: 85%', '5h ago', Icons.battery_full),
      ],
    );
  }

  Widget _buildUpdateItem(String title, String time, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
              Text(
                time,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHealthTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Health Analytics',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              IconButton(
                onPressed: () {
                  _showHealthSettingsModal(context);
                },
                icon: const Icon(Icons.settings, color: Colors.white, size: 24),
                tooltip: 'Health Settings',
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildHealthActions(),
          const SizedBox(height: 20),
          _buildHealthOverview(),
        ],
      ),
    );
  }

  Widget _buildHealthActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Health Testing',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            Expanded(
              child: _buildHealthActionCard(
                'Temperature',
                'Measure finger temperature',
                Icons.thermostat,
                () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const TemperatureTestScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildHealthActionCard(
                'Heart Rate',
                'Monitor heart rate',
                Icons.favorite,
                () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const HeartRateTestScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildHealthActionCard(
                'Blood Oxygen',
                'Check SpO2 levels',
                Icons.air,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SpO2TestScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildHealthActionCard(
                'Sleep Data',
                'View sleep analytics',
                Icons.bedtime,
                () {
                  // TODO: Implement sleep data viewing
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Sleep analytics coming soon!'),
                      backgroundColor: Colors.blue,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildHealthActionCard(
                'Sync Data',
                'Sync all data from device',
                Icons.sync,
                () async {
                  final healthService = HealthService();
                  final success = await healthService.syncAllDataFromDevice();
                  if (success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Data sync initiated successfully!'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Failed to sync data. Please try again.'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildHealthActionCard(
                'Health History',
                'View detailed health data',
                Icons.history,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const HealthHistoryScreen(),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHealthActionCard(
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color.fromARGB(255, 44, 44, 59),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: const Color(0xFF4ECDC4), size: 32),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: Colors.grey[400]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkoutTab() {
    return const WorkoutScreen();
  }

  Widget _buildHealthOverview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Today\'s Health Summary',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color.fromARGB(255, 44, 44, 59),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Last Temperature Reading',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Text(
                    '--°C',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Average Heart Rate',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Text(
                    '-- bpm',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Sleep Quality',
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  Text(
                    '--',
                    style: TextStyle(color: Colors.grey[400], fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Settings',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 20),
          _buildSettingsSection(),
          const SizedBox(height: 20),
          _buildSignOutButton(),
        ],
      ),
    );
  }

  Widget _buildSettingsSection() {
    return Container(
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 44, 44, 59),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          _buildSettingsItem('Profile', Icons.person, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const UserProfileScreen(),
              ),
            );
          }),
          _buildSettingsItem('Notifications', Icons.notifications, () {}),
          _buildSettingsItem('Privacy', Icons.security, () {}),
          _buildSettingsItem('Help & Support', Icons.help, () {}),
          _buildSettingsItem('Health History', Icons.history, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const HealthHistoryScreen(),
              ),
            );
          }),
          _buildSettingsItem('About', Icons.info, () {}),
          _buildClearDataItem(),
          _buildSettingsItem('Device Management', Icons.bluetooth, () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const DeviceManagementScreen(),
              ),
            );
          }),
          _buildSettingsItem('Debug Bluetooth', Icons.bluetooth, () async {
            final bluetoothProvider = context.read<BluetoothProvider>();
            final result = await bluetoothProvider.bluetoothService
                .testPlugin();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Plugin test result: $result'),
                  backgroundColor: result != null ? Colors.green : Colors.red,
                ),
              );
            }
          }),
        ],
      ),
    );
  }

  Widget _buildSettingsItem(String title, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: title == 'About'
          ? Container(
              width: 24,
              height: 24,
              child: ClipOval(
                child: Image.asset(
                  'assets/icons/cyan-green.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            )
          : Icon(icon, color: Colors.white),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
      trailing: const Icon(
        Icons.arrow_forward_ios,
        color: Colors.grey,
        size: 16,
      ),
      onTap: onTap,
    );
  }

  Widget _buildClearDataItem() {
    return Consumer<HealthProvider>(
      builder: (context, healthProvider, child) {
        // Check for health data
        final hasHealthData =
            healthProvider.temperatureHistory.isNotEmpty ||
            healthProvider.spo2History.isNotEmpty ||
            healthProvider.heartRateHistory.isNotEmpty;

        return FutureBuilder<bool>(
          future: _checkForWorkoutData(context),
          builder: (context, snapshot) {
            final hasWorkoutData = snapshot.data ?? false;
            final hasData = hasHealthData || hasWorkoutData;

            return ListTile(
              leading: Icon(
                Icons.delete_forever,
                color: hasData ? Colors.red : Colors.grey,
              ),
              title: Text(
                'Clear Data',
                style: TextStyle(
                  color: hasData ? Colors.white : Colors.grey,
                  fontSize: 16,
                ),
              ),
              subtitle: hasData
                  ? const Text(
                      'Tap to delete all health and workout data',
                      style: TextStyle(color: Colors.red, fontSize: 12),
                    )
                  : const Text(
                      'No data to clear',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
              trailing: hasData
                  ? const Icon(
                      Icons.arrow_forward_ios,
                      color: Colors.red,
                      size: 16,
                    )
                  : const Icon(
                      Icons.arrow_forward_ios,
                      color: Colors.grey,
                      size: 16,
                    ),
              onTap: hasData ? () => _showClearDataDialog() : null,
            );
          },
        );
      },
    );
  }

  Future<bool> _checkForWorkoutData(BuildContext context) async {
    try {
      final authProvider = context.read<AuthProvider>();
      final userId = authProvider.currentUserId;
      if (userId != null) {
        final workoutService = WorkoutService();
        final workoutHistory = await workoutService.getWorkoutHistory(userId);
        return workoutHistory.isNotEmpty;
      }
      return false;
    } catch (e) {
      print('DashboardScreen: Error checking workout data: $e');
      return false;
    }
  }

  Widget _buildSignOutButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => _showSignOutDialog(),
        icon: const Icon(Icons.logout),
        label: const Text('Sign Out'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.red,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        border: Border(
          top: BorderSide(
            color: const Color(0xFF4ECDC4).withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.transparent,
        selectedItemColor: const Color(0xFF4ECDC4),
        unselectedItemColor: Colors.white.withOpacity(0.5),
        elevation: 0,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          const BottomNavigationBarItem(
            icon: Icon(Icons.favorite),
            label: 'Health',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.fitness_center),
            label: 'Workout',
          ),
          BottomNavigationBarItem(
            icon: Container(
              width: 24,
              height: 24,
              child: ClipOval(
                child: Image.asset(
                  'assets/icons/cyan-green.png',
                  width: 24,
                  height: 24,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  void _showSignOutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('Sign Out', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Are you sure you want to sign out?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await context.read<AuthProvider>().signOut();
              if (mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (context) => const AuthScreen()),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text(
          'Clear Health Data',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'This will permanently delete all your stored health data (temperature, SpO2, and heart rate readings) from this app. Your device data will remain intact and can be re-synced.\n\nThis action cannot be undone.\n\nAre you sure you want to continue?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Color(0xFF4ECDC4)),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await _clearUserData();
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Clear Data'),
          ),
        ],
      ),
    );
  }

  Future<void> _clearUserData() async {
    try {
      final authProvider = context.read<AuthProvider>();
      final healthProvider = context.read<HealthProvider>();
      final userId = authProvider.currentUserId;

      if (userId != null) {
        // Show loading indicator
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => const AlertDialog(
            backgroundColor: Color(0xFF1A1A2E),
            content: Row(
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                ),
                SizedBox(width: 20),
                Text('Clearing data...', style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
        );

        // Clear all data from storage service
        await healthProvider.clearAllHealthData();

        // Close loading dialog
        if (mounted) {
          Navigator.of(context).pop();
        }

        // Show success message
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'All app health data has been cleared. Device data remains intact.',
              ),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      // Close loading dialog if still showing
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      // Show error message
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error clearing data: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Widget _buildCupertinoBatteryIndicator(int batteryLevel, bool isCharging) {
    final color = _getBatteryColor(batteryLevel, isCharging ? 1 : 0);
    final batteryWidth = 20.0;
    final batteryHeight = 10.0;
    final fillWidth =
        (batteryLevel / 100.0) * (batteryWidth - 2); // Account for border

    return Container(
      width: batteryWidth,
      height: batteryHeight,
      child: Stack(
        children: [
          // Battery outline
          Container(
            width: batteryWidth - 2,
            height: batteryHeight,
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 1),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Battery fill
          Positioned(
            left: 1,
            top: 1,
            child: Container(
              width: fillWidth,
              height: batteryHeight - 2,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          // Battery tip
          Positioned(
            right: 0,
            top: 2,
            child: Container(
              width: 2,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          // Charging lightning bolt
          if (isCharging)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: Icon(Icons.bolt, color: Colors.white, size: 6),
              ),
            ),
        ],
      ),
    );
  }

  Color _getBatteryColor(int batteryLevel, int? batteryState) {
    // If charging, show green regardless of battery level (except when 100%)
    if (batteryState == 1) {
      return Colors.green;
    }
    // If 100% charged, show green
    if (batteryLevel == 100) {
      return Colors.green;
    }
    // If less than 25%, show red
    else if (batteryLevel < 25) {
      return Colors.red;
    }
    // If between 25-99% and not charging, show white
    else {
      return Colors.white;
    }
  }

  void _showHealthSettingsModal(BuildContext context) async {
    // Initialize current interval when modal opens
    _currentInterval = await _getCurrentInterval();

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1A2E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (context) => _buildHealthSettingsContent(),
    );
  }

  Widget _buildHealthSettingsContent() {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Health Settings',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: Colors.white, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Heart Rate & Temperature Duration Slider
          DurationSliderWidget(
            title: 'Heart Rate & Temperature',
            description: 'Measurement duration (10-180 seconds)',
            icon: Icons.monitor_heart,
            initialValue: _currentInterval ?? 60,
            onValueChanged: (value) {
              // This callback is no longer used since we save only when user clicks "Save Changes"
              // Keeping it for compatibility but it won't be called
            },
          ),

          const SizedBox(height: 20),

          // Blood Oxygen (SpO2) Measurement Settings
          SpO2MeasurementWidget(
            onValueChanged: (enabled, interval) {
              // This callback is no longer used since we save only when user clicks "Save Changes"
              // Keeping it for compatibility but it won't be called
            },
          ),

          const SizedBox(height: 20),

          // Info Message
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF16213E).withOpacity(0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFF4ECDC4).withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: const Color(0xFF4ECDC4),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Shorter duration uses more battery but provides more frequent updates',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.8),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Action Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: const BorderSide(color: Color(0xFF4ECDC4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      color: Color(0xFF4ECDC4),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: () async {
                    print('DashboardScreen: Save button pressed!');

                    // Save duration changes
                    final durationValue = DurationSliderWidget.getCurrentValue(
                      context,
                    );
                    if (durationValue != null) {
                      print(
                        'DashboardScreen: Saving duration value: $durationValue',
                      );
                      await _setInterval(durationValue);
                    }

                    // Save SpO2 settings
                    final spo2Values = SpO2MeasurementWidget.getCurrentValues(
                      context,
                    );
                    print(
                      'DashboardScreen: SpO2 values from widget: $spo2Values',
                    );

                    if (spo2Values != null) {
                      try {
                        final healthProvider = Provider.of<HealthProvider>(
                          context,
                          listen: false,
                        );

                        final parameters = {
                          'enabled': spo2Values.$1,
                          'interval': spo2Values.$2,
                          'autoMeasure': spo2Values.$1,
                        };

                        print(
                          'DashboardScreen: Sending SpO2 parameters to Android: $parameters',
                        );

                        final success = await healthProvider
                            .setSpOMeasurementParam(parameters);

                        print('DashboardScreen: SpO2 save result: $success');

                        if (!success) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Failed to save SpO2 settings'),
                              backgroundColor: Colors.red,
                              duration: Duration(seconds: 2),
                            ),
                          );
                          return;
                        }
                      } catch (e) {
                        print(
                          'DashboardScreen: Error saving SpO2 settings: $e',
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Error saving SpO2 settings: $e'),
                            backgroundColor: Colors.red,
                            duration: const Duration(seconds: 2),
                          ),
                        );
                        return;
                      }
                    }

                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Settings saved successfully'),
                        backgroundColor: Colors.green,
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4ECDC4),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Save Changes',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<int?> _getCurrentInterval() async {
    try {
      int? duration;
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        duration = await iosProvider.getHealthMeasurementDuration();
      } else {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        duration = await bluetoothProvider.getHealthMeasurementDuration();
      }

      // Validate and clamp the duration to the expected range (10-180 seconds)
      if (duration != null) {
        final clampedDuration = duration.clamp(10, 180);
        if (duration != clampedDuration) {
          print(
            '_getCurrentInterval: Clamped duration from $duration to $clampedDuration',
          );
        }
        return clampedDuration;
      }

      return 60; // Default fallback
    } catch (e) {
      print('Error getting current interval: $e');
      return 60; // Default fallback
    }
  }

  Future<void> _setInterval(int newValue) async {
    try {
      bool success;
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        success = await iosProvider.setHealthMeasurementDuration(newValue);
      } else {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        success = await bluetoothProvider.setHealthMeasurementDuration(
          newValue,
        );
      }

      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Duration set to ${_formatInterval(newValue)}'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to set duration'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      print('Error setting duration: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  String _formatInterval(int seconds) {
    if (seconds < 60) {
      return '$seconds seconds';
    } else if (seconds == 60) {
      return '1 minute';
    } else {
      final minutes = seconds / 60;
      return '${minutes.toStringAsFixed(0)} minutes';
    }
  }
}
