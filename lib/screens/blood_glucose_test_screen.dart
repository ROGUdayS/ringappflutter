import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import 'dart:io';
import 'dart:async';

class BloodGlucoseTestScreen extends StatefulWidget {
  const BloodGlucoseTestScreen({super.key});

  @override
  State<BloodGlucoseTestScreen> createState() => _BloodGlucoseTestScreenState();
}

class _BloodGlucoseTestScreenState extends State<BloodGlucoseTestScreen> {
  Timer? _batteryCheckTimer;
  Timer? _bloodGlucoseEventCheckTimer;

  @override
  void initState() {
    super.initState();
    // Initialize health provider when screen loads
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final healthProvider = Provider.of<HealthProvider>(
        context,
        listen: false,
      );
      healthProvider.initialize();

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
      }

      // Start periodic blood glucose event check for iOS
      if (Platform.isIOS) {
        _startBloodGlucoseEventCheck();
      }
    });
  }

  @override
  void dispose() {
    _batteryCheckTimer?.cancel();
    _bloodGlucoseEventCheckTimer?.cancel();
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
            'BloodGlucoseTestScreen: Timer forced charging status update to: $isCharging',
          );
          healthProvider.setChargingStatus(isCharging);
        }

        // Update connection status
        final isConnected = bluetoothProvider.isConnected;
        if (healthProvider.isConnected != isConnected) {
          print(
            'BloodGlucoseTestScreen: Timer forced connection status update to: $isConnected',
          );
          healthProvider.setConnectionStatus(isConnected);
        }
      }
    });
  }

  void _startBloodGlucoseEventCheck() {
    // Check for blood glucose events every 2 seconds
    _bloodGlucoseEventCheckTimer = Timer.periodic(const Duration(seconds: 2), (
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

        // Check for blood glucose events from iOS connection provider
        healthProvider.checkForBloodGlucoseEvents(iosProvider);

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
          'Blood Glucose',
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
                      _buildBloodGlucoseSection(healthProvider),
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
                    'BloodGlucoseTestScreen: Updating charging status to: $isCharging',
                  );
                  healthProvider.setChargingStatus(isCharging);
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildBloodGlucoseSection(healthProvider),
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

  Widget _buildBloodGlucoseSection(HealthProvider healthProvider) {
    final hasValidReading =
        healthProvider.latestBloodGlucoseLower != null &&
        healthProvider.latestBloodGlucoseUpper != null;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF4A90E2), Color(0xFF357ABD)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4A90E2).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.bloodtype,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Text(
                  'Blood Glucose Range',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (hasValidReading) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${healthProvider.latestBloodGlucoseLower!.toStringAsFixed(1)} - ${healthProvider.latestBloodGlucoseUpper!.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'mmol/L',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Last measured: ${_formatTimestamp(healthProvider.bloodGlucoseTimestamp)}',
              style: TextStyle(
                color: Colors.white.withOpacity(0.8),
                fontSize: 14,
              ),
            ),
          ] else ...[
            const Text(
              '--',
              style: TextStyle(
                color: Colors.white,
                fontSize: 48,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'No recent measurements',
              style: TextStyle(
                color: Colors.white.withOpacity(0.8),
                fontSize: 14,
              ),
            ),
          ],
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: healthProvider.canPerformHealthMeasurement()
                  ? () => healthProvider.measureBloodGlucose()
                  : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF4A90E2),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: Text(
                healthProvider.isMeasuringBloodGlucose
                    ? 'Measuring... (5 min)'
                    : healthProvider.canPerformHealthMeasurement()
                    ? 'Take New Reading'
                    : healthProvider.getHealthMeasurementBlockReason() ??
                          'Cannot Measure',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTodaysReadings(HealthProvider healthProvider) {
    final todaysReadings = healthProvider.bloodGlucoseHistory
        .where(
          (reading) =>
              reading.timestamp.day == DateTime.now().day &&
              reading.timestamp.month == DateTime.now().month &&
              reading.timestamp.year == DateTime.now().year,
        )
        .toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Today\'s Readings',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          if (todaysReadings.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.white60, size: 20),
                  SizedBox(width: 12),
                  Text(
                    'No readings today',
                    style: TextStyle(color: Colors.white60, fontSize: 14),
                  ),
                ],
              ),
            )
          else
            ...todaysReadings
                .take(3)
                .map(
                  (reading) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: _getBloodGlucoseStatusColor(
                                reading.lowerBound,
                                reading.upperBound,
                              ),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${reading.lowerBound.toStringAsFixed(1)} - ${reading.upperBound.toStringAsFixed(1)} mmol/L',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _formatTimestamp(reading.timestamp),
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _getBloodGlucoseStatusText(
                              reading.lowerBound,
                              reading.upperBound,
                            ),
                            style: TextStyle(
                              color: _getBloodGlucoseStatusColor(
                                reading.lowerBound,
                                reading.upperBound,
                              ),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildRecentHistory(HealthProvider healthProvider) {
    final recentReadings = healthProvider.bloodGlucoseHistory.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recent History',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          if (recentReadings.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.history, color: Colors.white60, size: 20),
                  SizedBox(width: 12),
                  Text(
                    'No measurement history',
                    style: TextStyle(color: Colors.white60, fontSize: 14),
                  ),
                ],
              ),
            )
          else
            ...recentReadings.map(
              (reading) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        reading.upperBound > 7.0
                            ? Icons.trending_up
                            : Icons.trending_down,
                        color: _getBloodGlucoseStatusColor(
                          reading.lowerBound,
                          reading.upperBound,
                        ),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${reading.lowerBound.toStringAsFixed(1)} - ${reading.upperBound.toStringAsFixed(1)} mmol/L',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _formatTimestamp(reading.timestamp),
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _getBloodGlucoseStatusText(
                          reading.lowerBound,
                          reading.upperBound,
                        ),
                        style: TextStyle(
                          color: _getBloodGlucoseStatusColor(
                            reading.lowerBound,
                            reading.upperBound,
                          ),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHealthInsight() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.lightbulb_outline,
                  color: Colors.blue,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Health Insight',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Blood glucose monitoring helps assess diabetes risk. For best results:\n\n'
            '• Measure when fasting (before meals)\n'
            '• Take measurements at consistent times\n'
            '• Ensure 5+ minutes of stable measurement\n'
            '• Normal range: 4.0-7.0 mmol/L (fasting)',
            style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(DateTime? timestamp) {
    if (timestamp == null) return 'Unknown';

    final now = DateTime.now();
    final difference = now.difference(timestamp);

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else {
      return '${difference.inDays}d ago';
    }
  }

  Color _getBloodGlucoseStatusColor(double lower, double upper) {
    // Normal fasting range: 4.0-7.0 mmol/L
    if (upper > 11.0) {
      return Colors.red; // High
    } else if (upper > 7.0) {
      return Colors.orange; // Elevated
    } else if (lower >= 4.0) {
      return Colors.green; // Normal
    } else {
      return Colors.yellow; // Low
    }
  }

  String _getBloodGlucoseStatusText(double lower, double upper) {
    if (upper > 11.0) {
      return 'High';
    } else if (upper > 7.0) {
      return 'Elevated';
    } else if (lower >= 4.0) {
      return 'Normal';
    } else {
      return 'Low';
    }
  }
}
