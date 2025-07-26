import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import '../providers/bluetooth_provider.dart';
import '../providers/ios_connection_provider.dart';
import 'dart:io';
import 'dart:async';

class SpO2TestScreen extends StatefulWidget {
  const SpO2TestScreen({super.key});

  @override
  State<SpO2TestScreen> createState() => _SpO2TestScreenState();
}

class _SpO2TestScreenState extends State<SpO2TestScreen> {
  Timer? _batteryCheckTimer;
  Timer? _spo2EventCheckTimer;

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

      // Start periodic SpO2 event check for iOS
      if (Platform.isIOS) {
        _startSpO2EventCheck();
      }
    });
  }

  @override
  void dispose() {
    _batteryCheckTimer?.cancel();
    _spo2EventCheckTimer?.cancel();
    super.dispose();
  }

  void _startBatteryStatusCheck() {
    // Check battery status every 5 seconds
    _batteryCheckTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (mounted) {
        final bluetoothProvider = Provider.of<BluetoothProvider>(
          context,
          listen: false,
        );
        final healthProvider = Provider.of<HealthProvider>(
          context,
          listen: false,
        );

        // Manually request fresh battery status from device
        bluetoothProvider
            .requestBatteryStatus()
            .then((_) {
              // Update health provider with new charging status
              final isCharging = bluetoothProvider.deviceBatteryState == 1;
              healthProvider.setChargingStatus(isCharging);
              print(
                'SpO2TestScreen: Timer updated charging status to: $isCharging (battery state: ${bluetoothProvider.deviceBatteryState})',
              );
            })
            .catchError((error) {
              print('SpO2TestScreen: Error in battery status check: $error');
            });
      }
    });
  }

  void _startSpO2EventCheck() {
    // Check for SpO2 events every 500ms for faster response
    _spo2EventCheckTimer = Timer.periodic(const Duration(milliseconds: 500), (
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

        // Check for pending SpO2 events
        healthProvider.checkForSpO2Events(iosProvider);

        // Check for pending charging state events
        healthProvider.checkForChargingStateEvents(iosProvider);

        // Update connection status
        healthProvider.setConnectionStatus(iosProvider.isConnected);

        // Request fresh battery status every 2 seconds for faster charging state updates
        if (timer.tick % 4 == 0) {
          // Every 2 seconds (500ms * 4)
          iosProvider.requestBatteryStatus();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text(
          'Blood Oxygen',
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
                      _buildSpO2Section(healthProvider),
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
                // Update charging status when Bluetooth provider changes
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  final isCharging = bluetoothProvider.deviceBatteryState == 1;
                  healthProvider.setChargingStatus(isCharging);
                });

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSpO2Section(healthProvider),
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

  Widget _buildSpO2Section(HealthProvider healthProvider) {
    return Column(
      children: [
        // Current SpO2 Display
        if (healthProvider.isMeasuringSpO2) ...[
          const Center(
            child: Column(
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4ECDC4)),
                ),
                SizedBox(height: 12),
                Text(
                  'Measuring SpO2...',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ] else if (healthProvider.latestSpO2 != null) ...[
          Center(
            child: Column(
              children: [
                // SpO2 percentage
                Text(
                  '${healthProvider.latestSpO2}%',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                // SpO2 status
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _getSpO2StatusColor(healthProvider.latestSpO2!),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _getSpO2Status(healthProvider.latestSpO2!),
                      style: TextStyle(
                        color: _getSpO2StatusColor(healthProvider.latestSpO2!),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Last updated time
                if (healthProvider.spo2Timestamp != null) ...[
                  Text(
                    'Last updated: ${_formatTimestamp(healthProvider.spo2Timestamp!)}',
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
                  '--%',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'No SpO2 data available',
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
                ? () => healthProvider.measureSpO2()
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Today's Readings",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          height: 120,
          decoration: BoxDecoration(
            color: const Color(0xFF0F3460),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Center(
            child: Text(
              'Chart visualization coming soon',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRecentHistory(HealthProvider healthProvider) {
    if (healthProvider.spo2History.isEmpty) {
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
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0F3460),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(
              child: Text(
                'No recent SpO2 readings',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent History',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            TextButton(
              onPressed: () => healthProvider.clearSpO2History(),
              child: const Text(
                'Clear All',
                style: TextStyle(color: Color(0xFF4ECDC4)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0F3460),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: healthProvider.spo2History.length > 5
                ? 5
                : healthProvider.spo2History.length,
            separatorBuilder: (context, index) =>
                const Divider(color: Color(0xFF1A1A2E), height: 1),
            itemBuilder: (context, index) {
              final reading = healthProvider.spo2History[index];
              return ListTile(
                leading: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _getSpO2StatusColor(reading.spo2),
                    shape: BoxShape.circle,
                  ),
                ),
                title: Text(
                  '${reading.spo2}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  _formatTimestamp(reading.timestamp),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                trailing: Text(
                  _getSpO2Status(reading.spo2),
                  style: TextStyle(
                    color: _getSpO2StatusColor(reading.spo2),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHealthInsight() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Health Insight',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF0F3460),
            borderRadius: BorderRadius.circular(12),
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
                  const Expanded(
                    child: Text(
                      'About Blood Oxygen',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Blood oxygen saturation (SpO2) measures the percentage of oxygen-carrying red blood cells in your blood. Normal levels are typically 95-100%.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              const SizedBox(height: 8),
              const Text(
                '• Normal: 95-100%\n• Low: 90-94%\n• Very Low: Below 90%',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getSpO2Status(int spo2) {
    if (spo2 >= 95) {
      return 'Normal';
    } else if (spo2 >= 90) {
      return 'Low';
    } else {
      return 'Very Low';
    }
  }

  Color _getSpO2StatusColor(int spo2) {
    if (spo2 >= 95) {
      return Colors.green;
    } else if (spo2 >= 90) {
      return Colors.orange;
    } else {
      return Colors.red;
    }
  }

  IconData _getSpO2Icon(int spo2) {
    if (spo2 >= 95) {
      return Icons.check_circle;
    } else if (spo2 >= 90) {
      return Icons.warning;
    } else {
      return Icons.error;
    }
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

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

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  String _formatTimestamp(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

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
}
