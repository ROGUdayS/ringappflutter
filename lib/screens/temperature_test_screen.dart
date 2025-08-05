import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'dart:async';

import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import '../providers/health_provider.dart';
import '../widgets/health_chart_widget.dart';

class TemperatureTestScreen extends StatefulWidget {
  const TemperatureTestScreen({super.key});

  @override
  State<TemperatureTestScreen> createState() => _TemperatureTestScreenState();
}

class _TemperatureTestScreenState extends State<TemperatureTestScreen> {
  Timer? _batteryCheckTimer;
  Timer? _temperatureEventCheckTimer;

  @override
  void initState() {
    super.initState();
    // Initialize health provider when screen loads
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      healthProvider.initialize();

      // Refresh data from storage after sync
      await healthProvider.refreshDataAfterSync();

      // Set connection status and charging status based on platform
      if (Platform.isIOS) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        healthProvider.setConnectionStatus(iosProvider.isConnected);

        // Set charging status from battery info
        final batteryInfo = iosProvider.batteryInfo;
        if (batteryInfo != null) {
          final isCharging = batteryInfo['isCharging'] ?? false;
          healthProvider.setChargingStatus(isCharging);
        }

        // Start battery monitoring for real-time updates
        if (iosProvider.isConnected) {
          iosProvider.startBatteryMonitoring();
        }

        // Load temperature history from device if connected
        if (iosProvider.isConnected && iosProvider.connectedDeviceId != null) {
          await _loadTemperatureHistoryFromDevice(
            iosProvider.connectedDeviceId!,
          );
        }
      } else {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        healthProvider.setConnectionStatus(bluetoothProvider.isConnected);

        // Set charging status from device battery state
        // deviceBatteryState == 1 means charging
        final isCharging = bluetoothProvider.deviceBatteryState == 1;
        healthProvider.setChargingStatus(isCharging);

        // Start periodic battery status check for Android
        _startBatteryStatusCheck();

        // Load temperature history from device if connected
        if (bluetoothProvider.isConnected &&
            bluetoothProvider.connectedDeviceId != null) {
          await _loadTemperatureHistoryFromDevice(
            bluetoothProvider.connectedDeviceId!,
          );
        }
      }

      // Start periodic temperature event check for iOS
      if (Platform.isIOS) {
        _startTemperatureEventCheck();
      }
    });
  }

  Future<void> _loadTemperatureHistoryFromDevice(String deviceMac) async {
    try {
      print(
        'TemperatureTestScreen: Loading temperature history from device...',
      );
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );

      // Load all available data from the last 7 days to ensure we get all readings
      final endTime = DateTime.now();
      final startTime = endTime.subtract(const Duration(days: 7));

      await healthProvider.loadTemperatureHistory(
        deviceMac: deviceMac,
        startTime: startTime,
        endTime: endTime,
      );

      print('TemperatureTestScreen: Temperature history loaded successfully');
    } catch (e) {
      print('TemperatureTestScreen: Error loading temperature history: $e');
    }
  }

  @override
  void dispose() {
    _batteryCheckTimer?.cancel();
    _temperatureEventCheckTimer?.cancel();
    super.dispose();
  }

  void _startBatteryStatusCheck() {
    // Force UI updates every 500ms to ensure charging status is reflected immediately
    _batteryCheckTimer = Timer.periodic(const Duration(milliseconds: 500), (
      timer,
    ) {
      if (mounted) {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        final healthProvider = Provider.of<HealthProvider>(
          context,
          listen: false,
        );

        // Force update charging status from Bluetooth provider
        final isCharging = bluetoothProvider.isCharging;
        if (healthProvider.isCharging != isCharging) {
          print(
            'TemperatureTestScreen: Timer forced charging status update to: $isCharging',
          );
          healthProvider.setChargingStatus(isCharging);
        }
      }
    });
  }

  void _startTemperatureEventCheck() {
    // Check for temperature events every 2 seconds
    _temperatureEventCheckTimer = Timer.periodic(const Duration(seconds: 2), (
      timer,
    ) {
      if (mounted) {
        final iosProvider = Provider.of<IOSConnectionProvider>(
          context,
          listen: false,
        );
        final healthProvider = Provider.of<HealthProvider>(
          context,
          listen: false,
        );

        // Check for temperature events from iOS connection provider
        healthProvider.checkForTemperatureEvents(iosProvider);

        // Check for charging state events from iOS connection provider
        healthProvider.checkForChargingStateEvents(iosProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text(
          'Temperature',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF1A1A2E),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Platform.isIOS
          ? Consumer<HealthProvider>(
              builder: (context, healthProvider, child) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTemperatureSection(healthProvider),
                      const SizedBox(height: 32),
                      _buildTodaysReadings(healthProvider),
                      const SizedBox(height: 32),
                      _buildRecentHistory(healthProvider),
                      const SizedBox(height: 32),
                      _buildHealthInsight(),
                    ],
                  ),
                );
              },
            )
          : Consumer2<HealthProvider, BluetoothProvider>(
              builder: (context, healthProvider, bluetoothProvider, child) {
                // Update charging status immediately when Bluetooth provider changes
                final isCharging = bluetoothProvider.isCharging;
                if (healthProvider.isCharging != isCharging) {
                  print(
                    'TemperatureTestScreen: Updating charging status to: $isCharging',
                  );
                  healthProvider.setChargingStatus(isCharging);
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTemperatureSection(healthProvider),
                      const SizedBox(height: 32),
                      _buildTodaysReadings(healthProvider),
                      const SizedBox(height: 32),
                      _buildRecentHistory(healthProvider),
                      const SizedBox(height: 32),
                      _buildHealthInsight(),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _buildTemperatureSection(HealthProvider healthProvider) {
    return Column(
      children: [
        // Current Temperature Display
        if (healthProvider.isMeasuringTemperature) ...[
          const Center(
            child: Column(
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                ),
                SizedBox(height: 12),
                Text(
                  'Measuring temperature...',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ] else if (healthProvider.latestTemperature != null) ...[
          Center(
            child: Column(
              children: [
                // Temperature in Fahrenheit (converted from Celsius)
                Text(
                  '${_celsiusToFahrenheit(healthProvider.latestTemperature!).toStringAsFixed(1)}°F',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                // Temperature in Celsius
                Text(
                  '${healthProvider.latestTemperature!.toStringAsFixed(1)}°C',
                  style: const TextStyle(fontSize: 16, color: Colors.white70),
                ),
                const SizedBox(height: 8),
                // Temperature status
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _getTemperatureStatusColor(
                          healthProvider.latestTemperature!,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _getTemperatureStatusText(
                        healthProvider.latestTemperature!,
                      ),
                      style: TextStyle(
                        color: _getTemperatureStatusColor(
                          healthProvider.latestTemperature!,
                        ),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Last updated time
                if (healthProvider.temperatureTimestamp != null) ...[
                  Text(
                    'Last updated: ${_formatTimestamp(healthProvider.temperatureTimestamp!)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ] else ...[
          Center(
            child: Column(
              children: [
                Text(
                  '--°F',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '--°C',
                  style: const TextStyle(fontSize: 16, color: Colors.white70),
                ),
                const SizedBox(height: 8),
                Text(
                  'No temperature data available',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 24),

        // Charging Warning
        if (healthProvider.isCharging) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C3E),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFFC107)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFFFC107),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Device is charging. Health measurements are disabled for safety.',
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Take New Reading Button
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: healthProvider.canPerformHealthMeasurement()
                ? () => healthProvider.getFingerTemperature()
                : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: healthProvider.canPerformHealthMeasurement()
                  ? const Color(0xFF4ECDC4)
                  : const Color(0xFF2C2C3E),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              healthProvider.isCharging
                  ? 'Device Charging'
                  : 'Take New Reading',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTodaysReadings(HealthProvider healthProvider) {
    return Consumer<HealthProvider>(
      builder: (context, healthProvider, child) {
        return HealthChartWidget(
          data: healthProvider.temperatureHistory,
          title: "",
          unit: '°C',
          lineColor: const Color(0xFF4ECDC4),
          minValue: 30,
          maxValue: 45,
          formatTimestamp: _formatTimestamp,
        );
      },
    );
  }

  Widget _buildRecentHistory(HealthProvider healthProvider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent History',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        if (healthProvider.temperatureHistory.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C3E),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Text(
                'No temperature history available',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
          ),
        ] else ...[
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2C2C3E),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: healthProvider.temperatureHistory.take(3).map((
                reading,
              ) {
                return Column(
                  children: [
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Text(
                        '${_celsiusToFahrenheit(reading.temperature).toStringAsFixed(1)}°F',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        _formatTimestamp(reading.timestamp),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                        ),
                      ),
                      trailing: Icon(
                        _getTemperatureStatusColor(reading.temperature) ==
                                Colors.green
                            ? Icons.trending_up
                            : Icons.trending_down,
                        color: _getTemperatureStatusColor(reading.temperature),
                        size: 20,
                      ),
                    ),
                    if (reading !=
                        healthProvider.temperatureHistory.take(3).last)
                      Divider(color: Colors.white.withOpacity(0.1), height: 1),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildHealthInsight() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF2C2C3E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF4ECDC4).withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: const Color(0xFF4ECDC4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Health Insight',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Normal body temperature varies by person, time of day, and activities. Stay hydrated and monitor any significant changes.',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  double _celsiusToFahrenheit(double celsius) {
    return (celsius * 9 / 5) + 32;
  }

  Color _getTemperatureStatusColor(double temperature) {
    if (temperature < 35.0) {
      return Colors.blue;
    } else if (temperature > 37.5) {
      return Colors.orange;
    } else {
      return Colors.green;
    }
  }

  String _getTemperatureStatusText(double temperature) {
    if (temperature < 35.0) {
      return 'Low';
    } else if (temperature > 37.5) {
      return 'Elevated';
    } else {
      return 'Normal';
    }
  }
}
